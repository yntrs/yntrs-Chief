import AppKit
import ApplicationServices
import Foundation
import YntrsChiefCore

struct FocusedFieldSnapshot {
    var app: NSRunningApplication?
    var element: AXUIElement?
    var text: String?
    var isTextField: Bool
    var presence: FieldPresence

    init(
        app: NSRunningApplication?,
        element: AXUIElement?,
        text: String?,
        isTextField: Bool,
        presence: FieldPresence? = nil
    ) {
        self.app = app
        self.element = element
        self.text = text
        self.isTextField = isTextField
        self.presence = presence ?? (isTextField ? .text : .uncertain)
    }
}

enum AccessibilityBridge {
    static func snapshotFocusedField() -> FocusedFieldSnapshot {
        let app = targetApplication()
        var last = FocusedFieldSnapshot(app: app, element: nil, text: nil, isTextField: false, presence: .uncertain)

        // Electron, Chrome, and X often publish the field only after accessibility is enabled.
        for attempt in 0..<4 {
            enableManualAccessibility(for: app)
            if attempt > 0 {
                usleep(50_000)
            }
            if let snapshot = snapshot(in: app) {
                last = snapshot
                if snapshot.presence == .text {
                    return snapshot
                }
            }
        }
        return last
    }

    static func isOriginalFieldStillFocused(_ snapshot: FocusedFieldSnapshot) -> Bool {
        let current = snapshotFocusedField()
        if let original = snapshot.element, let focused = current.element, CFEqual(original, focused) {
            return current.presence != .notText
        }
        if let originalApp = snapshot.app,
           let currentApp = current.app,
           originalApp.processIdentifier == currentApp.processIdentifier,
           current.presence != .notText {
            return true
        }
        return false
    }

    static func insert(_ text: String, into snapshot: FocusedFieldSnapshot) -> Bool {
        if let app = snapshot.app {
            app.activate()
        }

        var target = snapshot
        if target.element == nil || target.presence != .text {
            let refreshed = snapshotFocusedField()
            if refreshed.presence != .notText {
                target = refreshed
            }
        }

        let before = target.element.flatMap { stringAttribute($0, kAXValueAttribute as CFString) } ?? target.text
        if let element = target.element, insertViaAccessibility(text, element: element, existing: before) {
            return true
        }
        // Some fields apply the Accessibility write and still report failure. Pasting again would duplicate the reply.
        if fieldAlreadyContains(text, element: target.element, before: before) {
            return true
        }

        guard insertViaPasteboard(text) else { return false }

        usleep(180_000)
        if let element = target.element,
           let after = stringAttribute(element, kAXValueAttribute as CFString) {
            if after != before { return true }
            if after.contains(text) { return true }
            return false
        }

        // Secure or web fields may not expose a value. If the original app is frontmost, keep the paste.
        let app = target.app ?? snapshot.app
        if let app, app.isActive || NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier {
            return true
        }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == app?.processIdentifier
    }

    private static func snapshot(in app: NSRunningApplication?) -> FocusedFieldSnapshot? {
        var focused: AXUIElement?
        let axApp = app.map { AXUIElementCreateApplication($0.processIdentifier) }
        if let axApp {
            focused = focusedElement(of: axApp)
        }
        if focused == nil {
            focused = focusedElement(of: AXUIElementCreateSystemWide())
        }

        let start = focused
        var element = start.flatMap { deepestTextElement(from: $0) }
            ?? start.flatMap { enclosingTextElement(from: $0) }
        if element == nil, let start, presence(of: start) == .notText {
            element = start
        }
        if element == nil {
            let searchRoot = axApp.flatMap { focusedWindow(of: $0) } ?? axApp ?? start
            element = searchRoot.flatMap { focusedTextDescendant(in: $0) } ?? start
        }
        guard let element else { return nil }

        let role = stringAttribute(element, kAXRoleAttribute as CFString)
        let subrole = stringAttribute(element, kAXSubroleAttribute as CFString)
        let roleDescription = stringAttribute(element, kAXRoleDescriptionAttribute as CFString)
        let editable = boolAttribute(element, "AXEditable" as CFString)
        let value = stringAttribute(element, kAXValueAttribute as CFString)
        let presence = FocusedFieldClassifier.presence(
            role: role,
            subrole: subrole,
            roleDescription: roleDescription,
            editable: editable,
            hasSelectedTextRange: hasAttribute(element, kAXSelectedTextRangeAttribute as CFString),
            hasStringValue: value != nil,
            hasInsertionPoint: hasAttribute(element, "AXInsertionPointLineNumber" as CFString)
        )
        return FocusedFieldSnapshot(
            app: app,
            element: element,
            text: value,
            isTextField: presence == .text,
            presence: presence
        )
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

    private static func enclosingTextElement(from element: AXUIElement) -> AXUIElement? {
        var current = element
        for _ in 0..<8 {
            if isTextElement(current) { return current }
            guard let parent = parentElement(of: current) else { return nil }
            current = parent
        }
        return nil
    }

    private static func focusedTextDescendant(in root: AXUIElement) -> AXUIElement? {
        var queue: [(AXUIElement, Int)] = [(root, 0)]
        var seen = 0
        var fallback: AXUIElement?
        while !queue.isEmpty, seen < 350 {
            let (element, depth) = queue.removeFirst()
            seen += 1
            if depth > 0, isTextElement(element) {
                if boolAttribute(element, kAXFocusedAttribute as CFString) == true {
                    return element
                }
                if fallback == nil, hasAttribute(element, kAXSelectedTextRangeAttribute as CFString) {
                    fallback = element
                }
            }
            guard depth < 10 else { continue }
            for child in childElements(of: element) {
                queue.append((child, depth + 1))
            }
        }
        return fallback
    }

    private static func parentElement(of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &value)
        guard status == .success, let value else { return nil }
        return (value as! AXUIElement)
    }

    private static func childElements(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
        guard status == .success, let children = value as? [AXUIElement] else { return [] }
        return children
    }

    private static func isTextElement(_ element: AXUIElement) -> Bool {
        presence(of: element) == .text
    }

    private static func presence(of element: AXUIElement) -> FieldPresence {
        let value = stringAttribute(element, kAXValueAttribute as CFString)
        return FocusedFieldClassifier.presence(
            role: stringAttribute(element, kAXRoleAttribute as CFString),
            subrole: stringAttribute(element, kAXSubroleAttribute as CFString),
            roleDescription: stringAttribute(element, kAXRoleDescriptionAttribute as CFString),
            editable: boolAttribute(element, "AXEditable" as CFString),
            hasSelectedTextRange: hasAttribute(element, kAXSelectedTextRangeAttribute as CFString),
            hasStringValue: value != nil,
            hasInsertionPoint: hasAttribute(element, "AXInsertionPointLineNumber" as CFString)
        )
    }

    private static func focusedWindow(of app: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value)
        guard status == .success, let value else { return nil }
        return (value as! AXUIElement)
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
