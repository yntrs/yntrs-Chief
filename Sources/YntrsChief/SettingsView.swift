import AppKit
import SwiftUI
import YntrsChiefCore

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @State private var capturingTrigger = false
    @State private var micState = Permissions.microphoneState()
    @State private var axTrusted = Permissions.accessibilityTrusted(prompt: false)
    @State private var detectedGrok = SettingsStore.shared.resolvedGrokPath()
    @State private var detectedWhisper = SettingsStore.shared.resolvedWhisperPath()
    @State private var detectedModel = SettingsStore.shared.resolvedWhisperModelPath()
    @State private var loginError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(L10n.appName)
                    .font(.largeTitle.weight(.semibold))
                shortcutSection
                launchSection
                toolsSection
                permissionsSection
                howToSection
            }
            .padding(24)
        }
        .frame(minWidth: 560, minHeight: 640)
        .onAppear(perform: refreshStatus)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshStatus()
        }
        .onDisappear {
            capturingTrigger = false
            NotificationCenter.default.post(name: .triggerCaptureDidEnd, object: nil)
        }
    }

    private var shortcutSection: some View {
        GroupBox(L10n.shortcutSection) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(settings.trigger.displayString)
                        .font(.title2.monospaced())
                    Spacer()
                    Button(capturingTrigger ? L10n.shortcutListening : L10n.shortcutChange) {
                        capturingTrigger = true
                        NotificationCenter.default.post(name: .triggerCaptureDidBegin, object: nil)
                    }
                }
                Text(capturingTrigger ? L10n.triggerCaptureHelp : L10n.shortcutHelp)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if settings.trigger == .keyboard(.default) {
                    Text(L10n.shortcutDefaultHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TriggerCaptureView(isCapturing: $capturingTrigger) { trigger in
                    settings.trigger = trigger
                    capturingTrigger = false
                    NotificationCenter.default.post(name: .triggerCaptureDidEnd, object: nil)
                } onCancel: {
                    capturingTrigger = false
                    NotificationCenter.default.post(name: .triggerCaptureDidEnd, object: nil)
                }
                .frame(width: 1, height: 1)
            }
            .padding(8)
        }
    }

    private var launchSection: some View {
        GroupBox(L10n.launchSection) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(L10n.launchAtLogin, isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { newValue in
                        do {
                            try LoginItem.setEnabled(newValue)
                            settings.launchAtLogin = LoginItem.isEnabled
                            loginError = nil
                        } catch {
                            settings.launchAtLogin = LoginItem.isEnabled
                            loginError = L10n.launchAtLoginFailed
                        }
                    }
                ))
                Text(L10n.launchAtLoginHelp)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let loginError {
                    Text(loginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding(8)
        }
    }

    private var toolsSection: some View {
        GroupBox(L10n.toolsSection) {
            VStack(alignment: .leading, spacing: 10) {
                labeledField(L10n.grokPath, text: $settings.grokPath)
                detectedLine(detectedGrok)
                Text(L10n.grokPathHelp)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker(L10n.whisperEngine, selection: $settings.whisperEngine) {
                    ForEach(WhisperEngine.allCases, id: \.self) { engine in
                        Text(engine.displayNameGreek).tag(engine)
                    }
                }

                labeledField(L10n.whisperPath, text: $settings.whisperPath)
                detectedLine(detectedWhisper)
                HStack {
                    labeledField(L10n.whisperModel, text: $settings.whisperModelPath)
                    Button(L10n.browse) { browseModel() }
                }
                detectedLine(detectedModel)
                Text(L10n.whisperHelp)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(8)
        }
    }

    private var permissionsSection: some View {
        GroupBox(L10n.permissionsSection) {
            VStack(alignment: .leading, spacing: 14) {
                permissionRow(
                    title: L10n.microphoneTitle,
                    granted: micState == .granted,
                    explain: L10n.microphoneExplain,
                    requestTitle: L10n.requestMicrophone,
                    settingsTitle: L10n.openMicSettings,
                    request: {
                        Task {
                            _ = await Permissions.requestMicrophone()
                            await MainActor.run { refreshPermissions() }
                        }
                    },
                    openSettings: Permissions.openMicrophoneSettings
                )

                permissionRow(
                    title: L10n.accessibilityTitle,
                    granted: axTrusted,
                    explain: L10n.accessibilityExplain,
                    requestTitle: L10n.requestAccessibility,
                    settingsTitle: L10n.openAXSettings,
                    request: {
                        _ = Permissions.accessibilityTrusted(prompt: true)
                        refreshPermissions()
                    },
                    openSettings: Permissions.openAccessibilitySettings
                )
            }
            .padding(8)
        }
    }

    private var howToSection: some View {
        GroupBox(L10n.howToSection) {
            Text(L10n.howToBody)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
        }
    }

    private func labeledField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(title, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func permissionRow(
        title: String,
        granted: Bool,
        explain: String,
        requestTitle: String,
        settingsTitle: String,
        request: @escaping () -> Void,
        openSettings: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(granted ? L10n.granted : L10n.notGranted)
                    .foregroundStyle(granted ? Color.green : Color.orange)
            }
            Text(explain)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button(requestTitle, action: request)
                Button(settingsTitle, action: openSettings)
            }
        }
    }

    private func detectedLine(_ path: String?) -> some View {
        Text(path.map { "\(L10n.detectedPrefix) \($0)" } ?? L10n.detectedMissing)
            .font(.caption)
            .foregroundStyle(path == nil ? Color.orange : Color.secondary)
    }

    private func refreshStatus() {
        refreshPermissions()
        detectedGrok = settings.resolvedGrokPath()
        detectedWhisper = settings.resolvedWhisperPath()
        detectedModel = settings.resolvedWhisperModelPath()
        settings.launchAtLogin = LoginItem.isEnabled
    }

    private func refreshPermissions() {
        micState = Permissions.microphoneState()
        axTrusted = Permissions.accessibilityTrusted(prompt: false)
    }

    private func browseModel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            settings.whisperModelPath = url.path
            refreshStatus()
        }
    }
}

private struct TriggerCaptureView: NSViewRepresentable {
    @Binding var isCapturing: Bool
    var onCapture: (CapturedTrigger) -> Void
    var onCancel: () -> Void

    func makeNSView(context: Context) -> CaptureNSView {
        let view = CaptureNSView()
        view.onCapture = onCapture
        view.onCancel = onCancel
        return view
    }

    func updateNSView(_ nsView: CaptureNSView, context: Context) {
        nsView.onCapture = onCapture
        nsView.onCancel = onCancel
        nsView.setCapturing(isCapturing)
        if isCapturing {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    final class CaptureNSView: NSView {
        var onCapture: ((CapturedTrigger) -> Void)?
        var onCancel: (() -> Void)?
        private var capturing = false
        private var localMonitor: Any?
        private var globalMonitor: Any?
        private var pendingButton: Int?
        private var pendingClicks = 1
        private var clickTimer: Timer?
        private var ignoreUntil = Date.distantPast

        override var acceptsFirstResponder: Bool { true }

        func setCapturing(_ value: Bool) {
            if value == capturing { return }
            capturing = value
            if value {
                pendingClicks = 0
                pendingButton = nil
                // The Change click must not become the trigger.
                ignoreUntil = Date().addingTimeInterval(0.25)
                startMonitors()
            } else {
                stopMonitors()
            }
        }

        override func keyDown(with event: NSEvent) {
            guard capturing else {
                super.keyDown(with: event)
                return
            }
            handleKey(event)
        }

        private func startMonitors() {
            stopMonitors()
            let mask: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
                guard let self, self.capturing else { return event }
                if Date() < self.ignoreUntil { return event }
                if event.type == .keyDown {
                    self.handleKey(event)
                    return nil
                }
                self.handleMouse(event)
                return nil
            }
            // A press outside the settings window never reaches the local monitor.
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
                guard let self, self.capturing, Date() >= self.ignoreUntil else { return }
                if event.type == .keyDown {
                    self.handleKey(event)
                } else {
                    self.handleMouse(event)
                }
            }
        }

        private func stopMonitors() {
            clickTimer?.invalidate()
            clickTimer = nil
            pendingButton = nil
            if let localMonitor {
                NSEvent.removeMonitor(localMonitor)
                self.localMonitor = nil
            }
            if let globalMonitor {
                NSEvent.removeMonitor(globalMonitor)
                self.globalMonitor = nil
            }
        }

        private func handleKey(_ event: NSEvent) {
            if event.keyCode == 53 {
                capturing = false
                stopMonitors()
                onCancel?()
                return
            }
            if let shortcut = HotKeyShortcut.from(
                keyCode: event.keyCode,
                cocoaFlags: event.modifierFlags,
                allowBareKey: true
            ) {
                capturing = false
                stopMonitors()
                onCapture?(.keyboard(shortcut))
            }
        }

        private func handleMouse(_ event: NSEvent) {
            if pendingButton != event.buttonNumber {
                pendingClicks = 0
            }
            pendingButton = event.buttonNumber
            pendingClicks = max(pendingClicks, max(1, event.clickCount))
            clickTimer?.invalidate()
            let interval = max(0.22, NSEvent.doubleClickInterval)
            clickTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
                guard let self, let button = self.pendingButton else { return }
                let clicks = min(3, max(1, self.pendingClicks))
                self.capturing = false
                self.stopMonitors()
                self.onCapture?(.mouse(button: button, clickCount: clicks))
            }
        }
    }
}
