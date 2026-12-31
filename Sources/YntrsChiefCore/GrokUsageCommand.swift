import Foundation

public enum GrokUsageCommand {
    /// Prefer JSON plan limits, then the plain `usage` command the installed CLI supports.
    public static let attempts: [[String]] = [
        ["usage", "--json"],
        ["usage"]
    ]

    public static func displayLines(fromPlainOutput stdout: String, stderr: String) -> [String] {
        let text = [stdout, stderr]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        guard !text.isEmpty else { return [] }
        return text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
