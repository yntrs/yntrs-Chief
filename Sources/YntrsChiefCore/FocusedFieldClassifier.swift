import Foundation

public enum FocusedFieldClassifier {
    public static let textRoles: Set<String> = [
        "AXTextField",
        "AXTextArea",
        "AXComboBox",
        "AXSearchField",
        "AXSecureTextField"
    ]

    public static let rejectedRoles: Set<String> = [
        "AXButton",
        "AXCheckBox",
        "AXRadioButton",
        "AXMenu",
        "AXMenuItem",
        "AXMenuBar",
        "AXMenuBarItem",
        "AXWindow",
        "AXApplication",
        "AXToolbar",
        "AXSlider",
        "AXScrollBar",
        "AXImage",
        "AXStaticText",
        "AXLink",
        "AXTabGroup",
        "AXList",
        "AXTable",
        "AXOutline",
        "AXRow",
        "AXCell",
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
        if let role, textRoles.contains(role) { return true }
        if let subrole, textRoles.contains(subrole) || subrole == "AXSecureTextField" || subrole == "AXSearchField" {
            return true
        }
        if editable == true { return true }
        if hasInsertionPoint { return true }

        if let role, rejectedRoles.contains(role) {
            return false
        }

        if hasSelectedTextRange && hasStringValue {
            return true
        }

        if let description = roleDescription?.lowercased() {
            let markers = [
                "text field",
                "text area",
                "textarea",
                "search field",
                "secure text",
                "πεδίο κειμένου",
                "περιοχή κειμένου",
                "combo box"
            ]
            if markers.contains(where: { description.contains($0) }) {
                return true
            }
        }

        return false
    }
}
