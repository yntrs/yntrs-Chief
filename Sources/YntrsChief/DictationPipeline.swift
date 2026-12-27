import AppKit
import Foundation
import YntrsChiefCore

enum PipelinePhase {
    case idle
    case listening
    case working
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

    init(settings: SettingsStore, panel: ListeningPanelController) {
        self.settings = settings
        self.panel = panel
    }

    func handleHotKey() {
        switch phase {
        case .idle:
            startListening()
        case .listening:
            finishAndSend()
        case .working:
            break
        }
    }

    func cancel() {
        stopMeters()
        stopKeyMonitor()
        workTask?.cancel()
        usageTask?.cancel()
        workTask = nil
        usageTask = nil
        recorder.cancel()
        audioURL = nil
        snapshot = nil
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
        panel.showListening()
        startMeters()
        startKeyMonitor()

        usageTask = Task { @MainActor in
            let result = await GrokClient.fetchUsage(settings: settings)
            guard !Task.isCancelled else { return }
            switch result {
            case .usage(let usage):
                self.panel.updateUsage(GrokUsageParser.displayLines(for: usage))
            case .failure(let message):
                self.panel.updateUsage([message])
            }
        }
    }

    private func finishAndSend() {
        guard phase == .listening else { return }
        stopMeters()
        stopKeyMonitor()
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
                let transcript = try await WhisperTranscriber.transcribe(audioURL: recorded, settings: settings)
                guard !Task.isCancelled else { return }

                let reply = try await GrokClient.composeReply(
                    transcript: transcript,
                    fieldText: field?.text,
                    settings: settings
                )
                guard !Task.isCancelled else { return }

                let inserted = AccessibilityBridge.insert(
                    reply,
                    into: field ?? FocusedFieldSnapshot(app: nil, element: nil, text: nil, isTextField: false)
                )
                if inserted {
                    self.panel.update(status: L10n.panelDone)
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    self.finishIdle()
                } else {
                    self.fail(L10n.panelInsertFailed)
                }
            } catch is CancellationError {
                self.finishIdle()
            } catch {
                self.fail(Self.safeErrorMessage(error))
            }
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

        if heardSpeech, now.timeIntervalSince(lastSpeechAt) >= 1.15 {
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
                self?.handleListeningKey(event)
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleListeningKey(event)
            if event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 53 {
                return nil
            }
            return event
        }
    }

    private func handleListeningKey(_ event: NSEvent) {
        guard phase == .listening else { return }
        if event.keyCode == 53 {
            cancel()
        } else if event.keyCode == 36 || event.keyCode == 76 {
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
        panel.updateUsage([])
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
        usageTask?.cancel()
        workTask = nil
        usageTask = nil
        snapshot = nil
        audioURL = nil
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
