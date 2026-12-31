import Foundation

public enum PasteConfirmation {
    /// Success only when the field can be read and the reply is actually in it.
    /// A changed value, an Accessibility success, or the original app staying frontmost is not enough.
    public static func fieldContainsReply(after: String?, reply: String) -> Bool {
        let needle = normalized(reply)
        guard !needle.isEmpty, let after else { return false }
        return normalized(after).contains(needle)
    }

    public static func normalized(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
