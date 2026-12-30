import AppKit
import Carbon
import Foundation

final class HotKeyManager {
    var onHotKey: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var mouseMonitors: [Any] = []
    private var bareKeyCode: UInt32?
    private var mouseButton: Int?
    private var mouseClickCount = 2
    private let hotKeyID = EventHotKeyID(signature: OSType(0x594E5452), id: 1)

    init() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData else { return noErr }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                var receivedID = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &receivedID
                )
                if receivedID.id == manager.hotKeyID.id {
                    DispatchQueue.main.async {
                        manager.onHotKey?()
                    }
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &handlerRef
        )
    }

    deinit {
        unregister()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
        }
    }

    func register(settings: SettingsStore) {
        unregister()
        switch settings.trigger {
        case .mouse(let button, let clickCount):
            registerMouse(button: button, clickCount: clickCount)
        case .keyboard(let shortcut):
            register(shortcut)
        }
    }

    func register(_ shortcut: HotKeyShortcut) {
        unregister()
        if shortcut.carbonModifiers == 0 {
            registerBareKey(shortcut.keyCode)
            return
        }

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr {
            hotKeyRef = ref
        }
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
            self.runLoopSource = nil
        }
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            self.eventTap = nil
        }
        mouseMonitors.forEach { NSEvent.removeMonitor($0) }
        mouseMonitors.removeAll()
        bareKeyCode = nil
        mouseButton = nil
    }

    private func registerMouse(button: Int, clickCount: Int) {
        mouseButton = button
        mouseClickCount = max(1, min(3, clickCount))
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard let self else { return }
            guard event.buttonNumber == self.mouseButton, event.clickCount == self.mouseClickCount else { return }
            DispatchQueue.main.async {
                self.onHotKey?()
            }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handler) {
            mouseMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { event in
            handler(event)
            return event
        }) {
            mouseMonitors.append(local)
        }
    }

    private func registerBareKey(_ keyCode: UInt32) {
        bareKeyCode = keyCode
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let userData = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userData -> Unmanaged<CGEvent>? in
                guard let userData else { return Unmanaged.passUnretained(event) }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = manager.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                    return Unmanaged.passUnretained(event)
                }
                let code = UInt32(event.getIntegerValueField(.keyboardEventKeycode))
                let flags = event.flags
                let blocked: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]
                if code == manager.bareKeyCode && flags.intersection(blocked).isEmpty {
                    DispatchQueue.main.async {
                        manager.onHotKey?()
                    }
                    return nil
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: userData
        ) else {
            registerBareKeyMonitor(keyCode)
            return
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func registerBareKeyMonitor(_ keyCode: UInt32) {
        bareKeyCode = keyCode
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard let self, event.keyCode == UInt16(keyCode) else { return }
            let blocked: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
            guard event.modifierFlags.intersection(blocked).isEmpty else { return }
            DispatchQueue.main.async {
                self.onHotKey?()
            }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: handler) {
            mouseMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { event in
            handler(event)
            return event
        }) {
            mouseMonitors.append(local)
        }
    }
}
