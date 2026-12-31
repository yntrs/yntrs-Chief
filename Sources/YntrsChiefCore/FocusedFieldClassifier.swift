import Foundation

public enum FieldPresence: Equatable {
    case text
    case notText
    case uncertain
}

public enum FocusedFieldClassifier {
    public static let textRoles: Set<String> = [
        "AXTextField",
        "AXTextArea",
        "AXComboBox",
        "AXSearchField",
        "AXSecureTextField"
    ]

    /// Controls that are clearly not a place to type.
    public static let rejectedRoles: Set<String> = [
        "AXButton",
        "AXCheckBox",
        "AXRadioButton",
        "AXMenu",
        "AXMenuItem",
        "AXMenuBar",
        "AXMenuBarItem",
        "AXToolbar",
        "AXSlider",
        "AXScrollBar",
        "AXImage",
        "AXStaticText",
        "AXLink",
        "AXPopUpButton",
        "AXDisclosureTriangle"
    ]

    public static func isTextInput(
        role: String?,
        subrole: String?,
        roleDescription: String?,
        editable: Bool?,
        hasSelectedTextRange: Bool,
        hasStringValue: Bool,
        hasInsertionPoint: Bool
    ) -> Bool {
        presence(
            role: role,
            subrole: subrole,
            roleDescription: roleDescription,
            editable: editable,
            hasSelectedTextRange: hasSelectedTextRange,
            hasStringValue: hasStringValue,
            hasInsertionPoint: hasInsertionPoint
        ) == .text
    }

    public static func presence(
        role: String?,
        subrole: String?,
        roleDescription: String?,
        editable: Bool?,
        hasSelectedTextRange: Bool,
        hasStringValue: Bool,
        hasInsertionPoint: Bool
    ) -> FieldPresence {
        if let role, textRoles.contains(role) { return .text }
        if let subrole, textRoles.contains(subrole) || subrole == "AXSecureTextField" || subrole == "AXSearchField" {
            return .text
        }
        if editable == true { return .text }
        if hasInsertionPoint { return .text }

        if let description = roleDescription?.lowercased() {
            let markers = [
                "text field",
                "text area",
                "text entry",
                "textarea",
                "search field",
                "secure text",
                "editable text",
                "πεδίο κειμένου",
                "περιοχή κειμένου",
                "combo box"
            ]
            if markers.contains(where: { description.contains($0) }) {
                return .text
            }
        }

        if hasSelectedTextRange && hasStringValue && editable != false {
            return .text
        }

        if let role, rejectedRoles.contains(role), editable != true, !hasInsertionPoint {
            return .notText
        }

        // Web areas, groups, windows, and missing roles are common for X, browsers, and chat apps.
        // Those are uncertain: the cursor can already be in a field the tree has not exposed yet.
        return .uncertain
    }
}
