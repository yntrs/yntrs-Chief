import AppKit
import SwiftUI

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private let settings = SettingsStore.shared
    private let hotKeyManager = HotKeyManager()
    private let panel = ListeningPanelController()
    private var pipeline: DictationPipeline?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        pipeline = DictationPipeline(settings: settings, panel: panel)
        hotKeyManager.onHotKey = { [weak self] in
            self?.pipeline?.handleHotKey()
        }
        hotKeyManager.register(settings.shortcut)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(shortcutChanged),
            name: .shortcutDidChange,
            object: nil
        )

        if Permissions.microphoneState() == .notDetermined {
            Task { _ = await Permissions.requestMicrophone() }
        }
        if !Permissions.accessibilityTrusted(prompt: false) {
            _ = Permissions.accessibilityTrusted(prompt: true)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    @objc private func shortcutChanged() {
        hotKeyManager.register(settings.shortcut)
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "waveform.circle", accessibilityDescription: L10n.appName)
            button.image?.isTemplate = true
            button.toolTip = L10n.appName
        }

        let menu = NSMenu()
        menu.addItem(withTitle: L10n.menuSettings, action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(withTitle: L10n.menuPermissions, action: #selector(openSettings), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.menuQuit, action: #selector(quit), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        item.menu = menu
        statusItem = item
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView(settings: settings)
            let hosting = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: hosting)
            window.title = L10n.settingsTitle
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 580, height: 680))
            window.center()
            settingsWindow = window
        }
        NSApp.setActivationPolicy(.accessory)
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
