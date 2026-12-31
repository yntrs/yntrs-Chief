import AppKit
import SwiftUI
import YntrsChiefCore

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
        if quitIfAlreadyRunning() {
            return
        }
        NSApp.applicationIconImage = AppIcons.applicationIcon()
        setupStatusItem()
        // Two copies can start together from different folders. Keep the earlier process.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            _ = self?.quitIfAlreadyRunning()
        }
        CLILocator.warmUp()
        pipeline = DictationPipeline(settings: settings, panel: panel)
        hotKeyManager.onHotKey = { [weak self] in
            self?.pipeline?.handleHotKey()
        }
        hotKeyManager.register(settings: settings)
        WhisperServer.shared.warmUp(settings: settings)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(shortcutChanged),
            name: .shortcutDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(triggerCaptureBegan),
            name: .triggerCaptureDidBegin,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(shortcutChanged),
            name: .triggerCaptureDidEnd,
            object: nil
        )

        if Permissions.microphoneState() == .notDetermined {
            Task { _ = await Permissions.requestMicrophone() }
        }
        if !Permissions.accessibilityTrusted(prompt: false) {
            _ = Permissions.accessibilityTrusted(prompt: true)
        }
        askAboutLaunchAtLoginIfNeeded()
    }

    func applicationWillTerminate(_ notification: Notification) {
        WhisperServer.shared.stop()
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    /// A second copy, including one opened from another folder, would add another identical menu bar icon.
    @discardableResult
    private func quitIfAlreadyRunning() -> Bool {
        let me = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: "com.yntrs.chief")
            .filter { $0.processIdentifier != me && !$0.isTerminated }
        guard let existing = others.min(by: { $0.processIdentifier < $1.processIdentifier }) else {
            return false
        }
        let iAmNewer = others.contains { $0.processIdentifier < me } || statusItem == nil
        guard iAmNewer else { return false }
        existing.activate()
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
        NSApp.terminate(nil)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    @objc private func shortcutChanged() {
        hotKeyManager.register(settings: settings)
        WhisperServer.shared.warmUp(settings: settings)
    }

    @objc private func triggerCaptureBegan() {
        hotKeyManager.unregister()
    }

    private func askAboutLaunchAtLoginIfNeeded() {
        guard !settings.loginItemAsked else { return }
        settings.loginItemAsked = true
        let alert = NSAlert()
        alert.messageText = L10n.launchAskTitle
        alert.informativeText = L10n.launchAskBody
        alert.addButton(withTitle: L10n.launchAskYes)
        alert.addButton(withTitle: L10n.launchAskNo)
        NSApp.activate()
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            do {
                try LoginItem.setEnabled(true)
                settings.launchAtLogin = LoginItem.isEnabled
            } catch {
                settings.launchAtLogin = false
            }
        } else {
            settings.launchAtLogin = false
        }
    }

    private func setupStatusItem() {
        if statusItem != nil { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = AppIcons.menuBarIcon()
            button.image?.isTemplate = true
            button.imagePosition = .imageOnly
            button.title = ""
            button.toolTip = L10n.appName
            button.setAccessibilityTitle(L10n.appName)
        }

        let menu = NSMenu()
        let nameItem = NSMenuItem(title: L10n.appName, action: nil, keyEquivalent: "")
        nameItem.isEnabled = false
        menu.addItem(nameItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.menuSettings, action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(withTitle: L10n.menuPermissions, action: #selector(openSettings), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.menuQuit, action: #selector(quit), keyEquivalent: "q")
        menu.items.forEach { item in
            if item.action != nil {
                item.target = self
            }
        }
        item.menu = menu
        statusItem = item
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView(settings: settings)
            let hosting = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: hosting)
            window.title = L10n.appName
            window.titleVisibility = .visible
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

enum AppIcons {
    static func applicationIcon() -> NSImage? {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns") {
            return NSImage(contentsOf: url)
        }
        return NSImage(named: "AppIcon")
    }

    static func menuBarIcon() -> NSImage {
        let retinaURL = Bundle.main.url(forResource: "MenuBarIcon@2x", withExtension: "png")
        let standardURL = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png")
        if let url = retinaURL ?? standardURL, let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            return image
        }
        let fallback = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            NSColor.black.setFill()
            let heights: [CGFloat] = [6, 11, 16, 11, 6]
            for (index, height) in heights.enumerated() {
                let x = 1.5 + CGFloat(index) * 3.2
                let y = (rect.height - height) / 2
                NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 2.2, height: height), xRadius: 1, yRadius: 1).fill()
            }
            return true
        }
        fallback.isTemplate = true
        return fallback
    }
}
