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
    private var meterTimer: Timer?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var escapeTap: CFMachPort?
    private var escapeTapSource: CFRunLoopSource?
    private var speechEnd = SpeechEndDetector()
    private var recordingStartedAt = Date()
    private var pendingCopyText: String?
    private var sessionID = UUID()
    private var lastTriggerAt = Date.distantPast
    private var pasteCommitted = false
    private let keyStateLock = NSLock()
    private var swallowEnter = false
    private var swallowedEnterDown = false
    private var swallowedEscapeDown = false

    init(settings: SettingsStore, panel: ListeningPanelController) {
        self.settings = settings
        self.panel = panel
        self.panel.model.onCopy = { [weak self] in
            self?.copyPendingReply()
        }
    }

    func handleHotKey() {
        let now = Date()
        if now.timeIntervalSince(lastTriggerAt) < 0.45 { return }
        lastTriggerAt = now
        // The saved trigger can be a mouse click. A click outside the panel is that
        // same click, and it must not send, cancel, or hide a job that is already running.
        if case .mouse = settings.trigger, phase != .idle {
            return
        }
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
        sessionID = UUID()
        pasteCommitted = false
        stopMeters()
        stopKeyMonitor()
        workTask?.cancel()
        workTask = nil
        recorder.cancel()
        audioURL = nil
        snapshot = nil
        pendingCopyText = nil
        phase = .idle
        setSwallowEnter(false)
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
        // Refuse only when the focused control is clearly not a text field.
        // Web and Electron fields are often uncertain, and the cursor is already there.
        guard field.presence != .notText else {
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
        setSwallowEnter(true)
        speechEnd.reset()
        recordingStartedAt = Date()
        pendingCopyText = nil
        panel.showListening()
        startMeters()
        startKeyMonitor()
    }

    private func finishAndSend() {
        guard phase == .listening else { return }
        stopMeters()

        if !speechEnd.heardSpeech {
            recorder.cancel()
            showNothingHeard()
            return
        }

        phase = .working
        setSwallowEnter(true)
        pasteCommitted = false
        let session = UUID()
        sessionID = session
        panel.update(status: L10n.panelWorking, listening: false)
        startKeyMonitor()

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
                if WhisperCommand.isSilenceHallucination(transcript) {
                    self.showNothingHeard()
                    return
                }

                self.panel.update(status: L10n.panelWorkingGrok, listening: false)
                let reply = try await GrokClient.composeReply(
                    transcript: transcript,
                    fieldText: field?.text,
                    settings: settings
                )
                guard !Task.isCancelled, self.sessionID == session, self.phase == .working else { return }

                self.panel.update(status: L10n.panelWorking, listening: false)
                let cleaned = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleaned.isEmpty, !WhisperCommand.isSilenceHallucination(cleaned) else {
                    self.showNothingHeard()
                    return
                }
                if GrokOutputParser.isMaxTurnsFailure(cleaned) {
                    self.fail(L10n.panelGrokFailed)
                    return
                }

                guard !self.pasteCommitted else { return }
                self.pasteCommitted = true
                self.panel.relinquishKey()
                let current = AccessibilityBridge.snapshotFocusedField()
                // A click outside can leave the cursor off the field. Keep the reply for Copy.
                if current.presence == .notText {
                    self.showCopyFallback(cleaned, fieldMissing: true)
                    return
                }
                if AccessibilityBridge.insert(cleaned, into: current) {
                    self.panel.update(status: L10n.panelDone)
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    guard self.sessionID == session else { return }
                    self.finishIdle()
                } else {
                    self.showCopyFallback(cleaned)
                }
            } catch is CancellationError {
                if self.phase == .working {
                    self.finishIdle()
                }
            } catch let error as WhisperTranscriberError where error.isEmptyCapture {
                self.showNothingHeard()
            } catch {
                if Task.isCancelled || self.phase != .working { return }
                self.fail(Self.safeErrorMessage(error))
            }
        }
    }

    private func showNothingHeard() {
        stopMeters()
        stopKeyMonitor()
        workTask = nil
        recorder.cancel()
        snapshot = nil
        audioURL = nil
        pendingCopyText = nil
        phase = .idle
        setSwallowEnter(false)
        panel.showNotice(L10n.panelEmptyTranscript)
        startKeyMonitor()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if self.phase == .idle {
                self.stopKeyMonitor()
                self.panel.hide()
            }
        }
    }

    private func showCopyFallback(_ reply: String, fieldMissing: Bool = false) {
        let cleaned = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            showNothingHeard()
            return
        }
        pendingCopyText = cleaned
        phase = .awaitingCopy
        setSwallowEnter(false)
        panel.showCopyableReply(cleaned, fieldMissing: fieldMissing)
        startKeyMonitor()
    }

    private func copyPendingReply() {
        guard let pendingCopyText, !pendingCopyText.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pendingCopyText, forType: .string)
        panel.markCopied()
    }

    private func startMeters() {
        stopMeters()
        // Default-mode timers pause while a menu is open or the run loop is tracking events.
        // Common modes keep the wave moving for the whole listen.
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated {
                self.tickMeter()
            }
        }
        timer.tolerance = 0.01
        RunLoop.main.add(timer, forMode: .common)
        meterTimer = timer
    }

    private func tickMeter() {
        guard phase == .listening else { return }
        let sample = recorder.sample()
        panel.pushLevel(sample.level)

        let now = Date()
        speechEnd.observe(average: sample.average, peak: sample.peak, at: now)

        if speechEnd.shouldSend(at: now, startedAt: recordingStartedAt) {
            finishAndSend()
            return
        }
        if speechEnd.shouldGiveUpNoSpeech(at: now, startedAt: recordingStartedAt) {
            recorder.cancel()
            showNothingHeard()
        }
    }

    private func stopMeters() {
        meterTimer?.invalidate()
        meterTimer = nil
    }

    private func startKeyMonitor() {
        stopKeyMonitor()
        startEscapeTap()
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
            if phase == .listening || phase == .working || phase == .awaitingCopy || phase == .idle {
                cancel()
            }
            return
        }
        guard phase == .listening else { return }
        if event.keyCode == 36 || event.keyCode == 76 {
            finishAndSend()
        }
    }

    private func handleSwallowedEnter() {
        guard phase == .listening else { return }
        finishAndSend()
    }

    private func setSwallowEnter(_ swallow: Bool) {
        keyStateLock.lock()
        swallowEnter = swallow
        keyStateLock.unlock()
    }

    private func shouldSwallowEnter() -> Bool {
        keyStateLock.lock()
        defer { keyStateLock.unlock() }
        return swallowEnter
    }

    private func markSwallowed(enter: Bool, escape: Bool, down: Bool) {
        keyStateLock.lock()
        if enter { swallowedEnterDown = down }
        if escape { swallowedEscapeDown = down }
        keyStateLock.unlock()
    }

    private func wasSwallowed(enter: Bool) -> Bool {
        keyStateLock.lock()
        defer { keyStateLock.unlock() }
        return enter ? swallowedEnterDown : swallowedEscapeDown
    }

    private func stopKeyMonitor() {
        stopEscapeTap()
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private func startEscapeTap() {
        stopEscapeTap()
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
        let userData = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userData -> Unmanaged<CGEvent>? in
                guard let userData else { return Unmanaged.passUnretained(event) }
                let pipeline = Unmanaged<DictationPipeline>.fromOpaque(userData).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = pipeline.escapeTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                    return Unmanaged.passUnretained(event)
                }
                let code = event.getIntegerValueField(.keyboardEventKeycode)
                let isEnter = code == 36 || code == 76
                let isEscape = code == 53
                guard isEnter || isEscape else {
                    return Unmanaged.passUnretained(event)
                }
                let isDown = type == .keyDown
                if isEscape {
                    if isDown {
                        pipeline.markSwallowed(enter: false, escape: true, down: true)
                        DispatchQueue.main.async {
                            pipeline.cancel()
                        }
                    } else {
                        pipeline.markSwallowed(enter: false, escape: true, down: false)
                    }
                    return nil
                }
                // Enter must not reach the app being typed in. Swallow key-up too,
                // including the key-up that arrives after listening has already ended.
                if isDown {
                    guard pipeline.shouldSwallowEnter() else {
                        return Unmanaged.passUnretained(event)
                    }
                    pipeline.markSwallowed(enter: true, escape: false, down: true)
                    DispatchQueue.main.async {
                        pipeline.handleSwallowedEnter()
                    }
                    return nil
                }
                if pipeline.wasSwallowed(enter: true) {
                    pipeline.markSwallowed(enter: true, escape: false, down: false)
                    return nil
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: userData
        ) else {
            return
        }
        escapeTap = tap
        escapeTapSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let escapeTapSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), escapeTapSource, .commonModes)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func stopEscapeTap() {
        if let escapeTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), escapeTapSource, .commonModes)
            self.escapeTapSource = nil
        }
        if let escapeTap {
            CGEvent.tapEnable(tap: escapeTap, enable: false)
            self.escapeTap = nil
        }
    }

    private func showTransientError(_ message: String) {
        panel.showNotice(message)
        startKeyMonitor()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self.phase == .idle {
                self.stopKeyMonitor()
                self.panel.hide()
            }
        }
    }

    private func fail(_ message: String) {
        panel.update(status: message, isError: true, listening: false)
        panel.model.showsCopy = false
        panel.model.replyText = ""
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
        setSwallowEnter(false)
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

private extension WhisperTranscriberError {
    var isEmptyCapture: Bool {
        if case .empty = self { return true }
        return false
    }
}
