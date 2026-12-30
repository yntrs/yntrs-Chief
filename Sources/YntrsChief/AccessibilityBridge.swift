import AppKit
import ApplicationServices
import Foundation
import YntrsChiefCore

struct FocusedFieldSnapshot {
    var app: NSRunningApplication?
    var element: AXUIElement?
    var text: String?
    var isTextField: Bool
}

enum AccessibilityBridge {
    static func snapshotFocusedField() -> FocusedFieldSnapshot {
        let app = targetApplication()
        enableManualAccessibility(for: app)

        if let snapshot = snapshot(in: app), snapshot.isTextField {
            return snapshot
        }

        // Electron and web views often publish the tree only after accessibility is enabled.
        enableManualAccessibility(for: app)
        usleep(40_000)
        if let snapshot = snapshot(in: app), snapshot.isTextField {
            return snapshot
        }

        return snapshot(in: app) ?? FocusedFieldSnapshot(app: app, element: nil, text: nil, isTextField: false)
    }

    static func isOriginalFieldStillFocused(_ snapshot: FocusedFieldSnapshot) -> Bool {
        let current = snapshotFocusedField()
        if let original = snapshot.element, let focused = current.element, CFEqual(original, focused) {
            return current.isTextField
        }
        if let originalApp = snapshot.app,
           let currentApp = current.app,
           originalApp.processIdentifier == currentApp.processIdentifier,
           current.isTextField {
            return true
        }
        return false
    }

    static func insert(_ text: String, into snapshot: FocusedFieldSnapshot) -> Bool {
        if let app = snapshot.app {
            app.activate()
        }

        let before = snapshot.element.flatMap { stringAttribute($0, kAXValueAttribute as CFString) } ?? snapshot.text
        if let element = snapshot.element, insertViaAccessibility(text, element: element, existing: before) {
            return true
        }
        // Some fields apply the Accessibility write and still report failure. Pasting again would duplicate the reply.
        if fieldAlreadyContains(text, element: snapshot.element, before: before) {
            return true
        }

        guard insertViaPasteboard(text) else { return false }

        usleep(180_000)
        if let element = snapshot.element,
           let after = stringAttribute(element, kAXValueAttribute as CFString) {
            if after != before { return true }
            if after.contains(text) { return true }
            return false
        }

        // Secure or web fields may not expose a value. If the original app is frontmost, keep the paste.
        if let app = snapshot.app, app.isActive || NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier {
            return true
        }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == snapshot.app?.processIdentifier
    }

    private static func snapshot(in app: NSRunningApplication?) -> FocusedFieldSnapshot? {
        var focused: AXUIElement?
        if let pid = app?.processIdentifier {
            focused = focusedElement(of: AXUIElementCreateApplication(pid))
        }
        if focused == nil {
            focused = focusedElement(of: AXUIElementCreateSystemWide())
        }
        guard let start = focused else { return nil }
        let element = deepestTextElement(from: start) ?? start
        let role = stringAttribute(element, kAXRoleAttribute as CFString)
        let subrole = stringAttribute(element, kAXSubroleAttribute as CFString)
        let roleDescription = stringAttribute(element, kAXRoleDescriptionAttribute as CFString)
        let editable = boolAttribute(element, "AXEditable" as CFString)
        let value = stringAttribute(element, kAXValueAttribute as CFString)
        let isText = FocusedFieldClassifier.isTextInput(
            role: role,
            subrole: subrole,
            roleDescription: roleDescription,
            editable: editable,
            hasSelectedTextRange: hasAttribute(element, kAXSelectedTextRangeAttribute as CFString),
            hasStringValue: value != nil,
            hasInsertionPoint: hasAttribute(element, "AXInsertionPointLineNumber" as CFString)
        )
        return FocusedFieldSnapshot(app: app, element: element, text: value, isTextField: isText)
    }

    private static func deepestTextElement(from element: AXUIElement) -> AXUIElement? {
        if isTextElement(element) { return element }
        if let focused = focusedElement(of: element), !CFEqual(focused, element) {
            if let nested = deepestTextElement(from: focused) {
                return nested
            }
        }
        return nil
    }

    private static func isTextElement(_ element: AXUIElement) -> Bool {
        let value = stringAttribute(element, kAXValueAttribute as CFString)
        return FocusedFieldClassifier.isTextInput(
            role: stringAttribute(element, kAXRoleAttribute as CFString),
            subrole: stringAttribute(element, kAXSubroleAttribute as CFString),
            roleDescription: stringAttribute(element, kAXRoleDescriptionAttribute as CFString),
            editable: boolAttribute(element, "AXEditable" as CFString),
            hasSelectedTextRange: hasAttribute(element, kAXSelectedTextRangeAttribute as CFString),
            hasStringValue: value != nil,
            hasInsertionPoint: hasAttribute(element, "AXInsertionPointLineNumber" as CFString)
        )
    }

    private static func focusedElement(of root: AXUIElement) -> AXUIElement? {
        var focusedRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &focusedRef)
        guard status == .success, let focusedRef else { return nil }
        return (focusedRef as! AXUIElement)
    }

    private static func targetApplication() -> NSRunningApplication? {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.bundleIdentifier == Bundle.main.bundleIdentifier {
            return NSWorkspace.shared.runningApplications.first {
                $0.isActive == false && $0.activationPolicy == .regular && $0.processIdentifier != front?.processIdentifier
            } ?? front
        }
        return front
    }

    private static func fieldAlreadyContains(_ text: String, element: AXUIElement?, before: String?) -> Bool {
        guard let element, let after = stringAttribute(element, kAXValueAttribute as CFString) else { return false }
        if after == before { return false }
        if after.contains(text) { return true }
        if let before, after == before + text { return true }
        return false
    }

    private static func insertViaAccessibility(_ text: String, element: AXUIElement, existing: String?) -> Bool {
        var selectedRef: CFTypeRef?
        let selectedStatus = AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &selectedRef)

        if selectedStatus == .success,
           let selectedRef,
           let current = existing ?? stringAttribute(element, kAXValueAttribute as CFString) {
            var range = CFRange()
            if AXValueGetValue(selectedRef as! AXValue, .cfRange, &range) {
                let nsCurrent = current as NSString
                let location = max(0, min(range.location, nsCurrent.length))
                let length = max(0, min(range.length, nsCurrent.length - location))
                let replaced = nsCurrent.replacingCharacters(in: NSRange(location: location, length: length), with: text)
                let setStatus = AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, replaced as CFTypeRef)
                if setStatus == .success {
                    var newRange = CFRange(location: location + (text as NSString).length, length: 0)
                    if let axRange = AXValueCreate(.cfRange, &newRange) {
                        AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, axRange)
                    }
                    return true
                }
            }
        }

        if let current = existing ?? stringAttribute(element, kAXValueAttribute as CFString), !current.isEmpty {
            let combined = current + text
            if AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, combined as CFTypeRef) == .success {
                return true
            }
        } else if AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, text as CFTypeRef) == .success {
            return true
        }

        return false
    }

    private static func insertViaPasteboard(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        let previous = pasteboard.string(forType: .string)
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        let source = CGEventSource(stateID: .hidSystemState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            pasteboard.clearContents()
            if let previous {
                pasteboard.setString(previous, forType: .string)
            }
        }
        return keyDown != nil && keyUp != nil
    }

    private static func enableManualAccessibility(for app: NSRunningApplication?) {
        guard let pid = app?.processIdentifier else { return }
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetAttributeValue(axApp, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(axApp, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
    }

    private static func hasAttribute(_ element: AXUIElement, _ attribute: CFString) -> Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute, &value) == .success && value != nil
    }

    private static func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard status == .success else { return nil }
        return value as? String
    }

    private static func boolAttribute(_ element: AXUIElement, _ attribute: CFString) -> Bool? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard status == .success else { return nil }
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        return nil
    }
}
