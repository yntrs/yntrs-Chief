import AppKit
import SwiftUI
import YntrsChiefCore

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @State private var capturingShortcut = false
    @State private var micState = Permissions.microphoneState()
    @State private var axTrusted = Permissions.accessibilityTrusted(prompt: false)
    @State private var detectedGrok = SettingsStore.shared.resolvedGrokPath()
    @State private var detectedWhisper = SettingsStore.shared.resolvedWhisperPath()
    @State private var detectedModel = SettingsStore.shared.resolvedWhisperModelPath()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(L10n.appName)
                    .font(.largeTitle.weight(.semibold))
                shortcutSection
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
    }

    private var shortcutSection: some View {
        GroupBox(L10n.shortcutSection) {
            VStack(alignment: .leading, spacing: 8) {
                Picker("", selection: $settings.triggerKind) {
                    Text(L10n.triggerShortcut).tag(TriggerKind.shortcut)
                    Text(L10n.triggerMouse).tag(TriggerKind.mouse)
                }
                .pickerStyle(.segmented)

                if settings.triggerKind == .shortcut {
                    HStack {
                        Text(settings.shortcut.displayString)
                            .font(.title2.monospaced())
                        Spacer()
                        Button(capturingShortcut ? L10n.shortcutListening : L10n.shortcutChange) {
                            capturingShortcut = true
                        }
                        .background(
                            ShortcutCaptureView(
                                isCapturing: $capturingShortcut,
                                allowBareKey: false
                            ) { shortcut in
                                settings.shortcut = shortcut
                                capturingShortcut = false
                            }
                        )
                    }
                    Text(L10n.shortcutHelp)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(L10n.shortcutDefaultHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Picker(L10n.mouseButtonLabel, selection: $settings.mouseButton) {
                        Text(L10n.mouseLeft).tag(0)
                        Text(L10n.mouseRight).tag(1)
                        Text(L10n.mouseMiddle).tag(2)
                        Text(L10n.mouseBack).tag(3)
                        Text(L10n.mouseForward).tag(4)
                    }
                    Picker(L10n.mouseClickLabel, selection: $settings.mouseClickCount) {
                        Text(L10n.mouseSingle).tag(1)
                        Text(L10n.mouseDouble).tag(2)
                        Text(L10n.mouseTriple).tag(3)
                    }
                    Text(L10n.mouseHelp)
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

private struct ShortcutCaptureView: NSViewRepresentable {
    @Binding var isCapturing: Bool
    var allowBareKey: Bool
    var onCapture: (HotKeyShortcut) -> Void

    func makeNSView(context: Context) -> CaptureNSView {
        let view = CaptureNSView()
        view.onCapture = onCapture
        view.allowBareKey = allowBareKey
        return view
    }

    func updateNSView(_ nsView: CaptureNSView, context: Context) {
        nsView.onCapture = onCapture
        nsView.allowBareKey = allowBareKey
        nsView.isCapturing = isCapturing
        if isCapturing {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    final class CaptureNSView: NSView {
        var isCapturing = false
        var allowBareKey = false
        var onCapture: ((HotKeyShortcut) -> Void)?

        override var acceptsFirstResponder: Bool { true }

        override func keyDown(with event: NSEvent) {
            guard isCapturing else {
                super.keyDown(with: event)
                return
            }
            if event.keyCode == 53 { // Escape
                isCapturing = false
                return
            }
            if let shortcut = HotKeyShortcut.from(
                keyCode: event.keyCode,
                cocoaFlags: event.modifierFlags,
                allowBareKey: allowBareKey
            ) {
                onCapture?(shortcut)
            }
        }
    }
}
