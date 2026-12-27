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

    init(settings: SettingsStore, panel: ListeningPanelController) {
        self.settings = settings
        self.panel = panel
        panel.onStop = { [weak self] in
            Task { @MainActor in
                self?.stopListening()
            }
        }
        panel.onCancel = { [weak self] in
            Task { @MainActor in
                self?.cancel()
            }
        }
    }

    func handleHotKey() {
        switch phase {
        case .idle:
            startListening()
        case .listening:
            stopListening()
        case .working:
            break
        }
    }

    func cancel() {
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
        panel.show()
        usageTask = Task { @MainActor in
            let usage = await GrokClient.fetchUsage(settings: settings)
            guard !Task.isCancelled else { return }
            if let usage, usage.isOK {
                self.panel.updateUsage(GrokUsageParser.displayLines(for: usage))
            } else if self.settings.resolvedGrokPath() == nil {
                self.panel.updateUsage([L10n.panelNeedGrok])
            } else {
                self.panel.updateUsage([L10n.panelUsageUnavailable])
            }
        }
    }

    private func stopListening() {
        guard phase == .listening else { return }
        phase = .working
        panel.update(status: L10n.panelTranscribing, showsStop: false)

        let recorded: URL
        do {
            recorded = try recorder.stop()
        } catch {
            fail(error.localizedDescription)
            return
        }
        audioURL = recorded
        let field = snapshot

        workTask = Task { @MainActor in
            defer {
                try? FileManager.default.removeItem(at: recorded)
            }
            do {
                let transcript = try await WhisperTranscriber.transcribe(audioURL: recorded, settings: settings)
                guard !Task.isCancelled else { return }

                self.panel.update(status: L10n.panelAsking)
                let reply = try await GrokClient.composeReply(
                    transcript: transcript,
                    fieldText: field?.text,
                    settings: settings
                )
                guard !Task.isCancelled else { return }

                self.panel.update(status: L10n.panelInserting)
                let inserted = AccessibilityBridge.insert(reply, into: field ?? FocusedFieldSnapshot(app: nil, element: nil, text: nil, isTextField: false))
                if inserted {
                    self.panel.update(status: L10n.panelDone)
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    self.finishIdle()
                } else {
                    self.fail(L10n.panelInsertFailed)
                }
            } catch is CancellationError {
                self.finishIdle()
            } catch {
                // Never paste the transcript if Grok or an earlier step fails.
                self.fail(error.localizedDescription)
            }
        }
    }

    private func showTransientError(_ message: String) {
        panel.show()
        panel.update(status: message, isError: true, showsStop: false)
        panel.updateUsage([])
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self.phase == .idle {
                self.panel.hide()
            }
        }
    }

    private func fail(_ message: String) {
        panel.update(status: message, isError: true, showsStop: false)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            self.finishIdle()
        }
    }

    private func finishIdle() {
        usageTask?.cancel()
        workTask = nil
        usageTask = nil
        snapshot = nil
        audioURL = nil
        phase = .idle
        panel.hide()
    }
}
