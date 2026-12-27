import AppKit
import ApplicationServices
import Foundation

struct FocusedFieldSnapshot {
    var app: NSRunningApplication?
    var element: AXUIElement?
    var text: String?
    var isTextField: Bool
}

enum AccessibilityBridge {
    private static let textRoles: Set<String> = [
        kAXTextFieldRole as String,
        kAXTextAreaRole as String,
        kAXComboBoxRole as String,
        "AXSearchField"
    ]

    static func snapshotFocusedField() -> FocusedFieldSnapshot {
        let app = NSWorkspace.shared.frontmostApplication
        enableManualAccessibility(for: app)

        let system = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focusedRef)
        guard status == .success, let focusedRef else {
            return FocusedFieldSnapshot(app: app, element: nil, text: nil, isTextField: false)
        }
        let element = focusedRef as! AXUIElement
        let role = stringAttribute(element, kAXRoleAttribute as CFString)
        let editable = boolAttribute(element, "AXEditable" as CFString) ?? false
        let value = stringAttribute(element, kAXValueAttribute as CFString)
        let isText = (role.map { textRoles.contains($0) } ?? false) || editable || (value != nil && role != (kAXButtonRole as String))

        return FocusedFieldSnapshot(
            app: app,
            element: element,
            text: value,
            isTextField: isText
        )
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
            return snapshot.element == nil
        }
        return false
    }

    static func insert(_ text: String, into snapshot: FocusedFieldSnapshot) -> Bool {
        if let app = snapshot.app {
            app.activate()
        }

        if let element = snapshot.element, insertViaAccessibility(text, element: element, existing: snapshot.text) {
            return true
        }
        return insertViaPasteboard(text)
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
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true) // V
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            pasteboard.clearContents()
            if let previous {
                pasteboard.setString(previous, forType: .string)
            }
        }
        return true
    }

    private static func enableManualAccessibility(for app: NSRunningApplication?) {
        guard let pid = app?.processIdentifier else { return }
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetAttributeValue(axApp, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(axApp, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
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
