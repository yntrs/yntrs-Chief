import AppKit
import Foundation
import YntrsChiefCore

enum PipelinePhase {
    case idle
    case listening
    case working
    case awaitingCopy
}

@MainActor
final class DictationPipeline {
    private let settings: SettingsStore
    private let panel: ListeningPanelController
    private let recorder = AudioRecorder()
    private var phase: PipelinePhase = .idle
    private var snapshot: FocusedFieldSnapshot?
    private var audioURL: URL?
    private var workTask: Task<Void, Never>?
    private var usageTask: Task<Void, Never>?
    private var meterTimer: Timer?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var heardSpeech = false
    private var lastSpeechAt = Date()
    private var recordingStartedAt = Date()
    private var pendingCopyText: String?

    init(settings: SettingsStore, panel: ListeningPanelController) {
        self.settings = settings
        self.panel = panel
        self.panel.model.onCopy = { [weak self] in
            self?.copyPendingReply()
        }
    }

    func prefetchUsage() {
        usageTask?.cancel()
        usageTask = Task { @MainActor in
            await self.refreshUsage()
        }
    }

    func handleHotKey() {
        switch phase {
        case .idle:
            startListening()
        case .listening:
            finishAndSend()
        case .working, .awaitingCopy:
            break
        }
    }

    func cancel() {
        stopMeters()
        stopKeyMonitor()
        workTask?.cancel()
        workTask = nil
        recorder.cancel()
        audioURL = nil
        snapshot = nil
        pendingCopyText = nil
        phase = .idle
        panel.hide()
    }

    private func startListening() {
        if Permissions.microphoneState() == .denied {
            showTransientError(L10n.panelNeedMic)
            return
        }
        if !Permissions.accessibilityTrusted(prompt: false) {
            _ = Permissions.accessibilityTrusted(prompt: true)
            showTransientError(L10n.panelNeedAX)
            return
        }

        let field = AccessibilityBridge.snapshotFocusedField()
        guard field.isTextField else {
            showTransientError(L10n.panelNeedField)
            return
        }
        snapshot = field

        Task { @MainActor in
            if Permissions.microphoneState() == .notDetermined {
                let granted = await Permissions.requestMicrophone()
                if !granted {
                    self.showTransientError(L10n.panelNeedMic)
                    return
                }
            }
            self.beginRecording()
        }
    }

    private func beginRecording() {
        do {
            audioURL = try recorder.start()
        } catch {
            showTransientError(error.localizedDescription)
            return
        }

        phase = .listening
        heardSpeech = false
        lastSpeechAt = Date()
        recordingStartedAt = Date()
        pendingCopyText = nil
        panel.showListening()
        startMeters()
        startKeyMonitor()
        prefetchUsage()
    }

    private func finishAndSend() {
        guard phase == .listening else { return }
        stopMeters()
        phase = .working
        panel.update(status: L10n.panelWorking, listening: false)

        let recorded: URL
        do {
            recorded = try recorder.stop()
        } catch {
            fail(L10n.panelNeedMic)
            return
        }
        audioURL = recorded
        let field = snapshot

        workTask = Task { @MainActor in
            defer { try? FileManager.default.removeItem(at: recorded) }
            do {
                self.panel.update(status: L10n.panelWorkingWhisper, listening: false)
                let transcript = try await WhisperTranscriber.transcribe(audioURL: recorded, settings: settings)
                guard !Task.isCancelled else { return }

                self.panel.update(status: L10n.panelWorkingGrok, listening: false)
                let reply = try await GrokClient.composeReply(
                    transcript: transcript,
                    fieldText: field?.text,
                    settings: settings
                )
                guard !Task.isCancelled else { return }

                let original = field ?? FocusedFieldSnapshot(app: nil, element: nil, text: nil, isTextField: false)
                if AccessibilityBridge.isOriginalFieldStillFocused(original),
                   AccessibilityBridge.insert(reply, into: original) {
                    self.panel.update(status: L10n.panelDone)
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    self.finishIdle()
                } else {
                    self.showCopyFallback(reply)
                }
            } catch is CancellationError {
                self.finishIdle()
            } catch {
                self.fail(Self.safeErrorMessage(error))
            }
        }
    }

    private func showCopyFallback(_ reply: String) {
        pendingCopyText = reply
        phase = .awaitingCopy
        panel.showCopyableReply(reply)
        startKeyMonitor()
    }

    private func copyPendingReply() {
        guard let pendingCopyText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pendingCopyText, forType: .string)
        panel.markCopied()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            if self.phase == .awaitingCopy {
                self.finishIdle()
            }
        }
    }

    private func refreshUsage() async {
        let result = await GrokClient.fetchUsage(settings: settings)
        guard !Task.isCancelled else { return }
        switch result {
        case .usage(let usage):
            panel.updateUsage(GrokUsageParser.displayLines(for: usage))
        case .text(let lines):
            panel.updateUsage(lines)
        case .failure(let message):
            panel.updateUsage([message])
        }
    }

    private func startMeters() {
        stopMeters()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickMeter()
            }
        }
    }

    private func tickMeter() {
        guard phase == .listening else { return }
        let level = recorder.currentLevel()
        panel.pushLevel(level)

        let power = recorder.averagePower()
        let now = Date()
        if power > -32 {
            heardSpeech = true
            lastSpeechAt = now
        }

        if heardSpeech, now.timeIntervalSince(lastSpeechAt) >= 3.0 {
            finishAndSend()
            return
        }
        if now.timeIntervalSince(recordingStartedAt) >= 45 {
            finishAndSend()
        }
    }

    private func stopMeters() {
        meterTimer?.invalidate()
        meterTimer = nil
    }

    private func startKeyMonitor() {
        stopKeyMonitor()
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            Task { @MainActor in
                self?.handleKey(event)
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event)
            if event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 53 {
                return nil
            }
            return event
        }
    }

    private func handleKey(_ event: NSEvent) {
        if event.keyCode == 53 {
            if phase == .listening || phase == .working || phase == .awaitingCopy {
                cancel()
            }
            return
        }
        guard phase == .listening else { return }
        if event.keyCode == 36 || event.keyCode == 76 {
            finishAndSend()
        }
    }

    private func stopKeyMonitor() {
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private func showTransientError(_ message: String) {
        panel.showListening()
        panel.update(status: message, isError: true, listening: false)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self.phase == .idle {
                self.panel.hide()
            }
        }
    }

    private func fail(_ message: String) {
        panel.update(status: message, isError: true, listening: false)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            self.finishIdle()
        }
    }

    private func finishIdle() {
        stopMeters()
        stopKeyMonitor()
        workTask = nil
        snapshot = nil
        audioURL = nil
        pendingCopyText = nil
        phase = .idle
        panel.hide()
    }

    /// Never surface Whisper stdout/transcript text on the panel.
    private static func safeErrorMessage(_ error: Error) -> String {
        if let whisper = error as? WhisperTranscriberError {
            return whisper.errorDescription ?? L10n.panelNeedWhisper
        }
        if let grok = error as? GrokClientError {
            return grok.errorDescription ?? L10n.panelGrokFailed
        }
        return error.localizedDescription
    }
}
