import Foundation

public enum GrokOutputParser {
    /// Extracts the assistant text from `grok --output-format json` or plain stdout.
    /// CLI errors such as "max turns reached" are not a field reply.
    public static func replyText(from stdout: String) -> String? {
        let trimmed = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let data = trimmed.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return usableReply(from: object)
        }

        // Some CLI versions print JSON on the last line after logs.
        if let lastJSON = lastJSONObject(in: trimmed) {
            if let reply = usableReply(from: lastJSON) {
                return reply
            }
            if isCLIErrorObject(lastJSON) {
                return nil
            }
        }

        guard let text = cleaned(trimmed), !isMaxTurnsFailure(text) else { return nil }
        return text
    }

    public static func isMaxTurnsFailure(_ text: String) -> Bool {
        let lowered = text.lowercased()
        if lowered.contains("max_turns_reached") || lowered.contains("error_max_turns") {
            return true
        }
        let lines = lowered
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.contains { line in
            let stripped = line
                .replacingOccurrences(of: "error:", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            return stripped == "max turns reached"
        }
    }

    public static func isMaxTurnsFailure(stdout: String, stderr: String) -> Bool {
        isMaxTurnsFailure(stdout) || isMaxTurnsFailure(stderr)
    }

    public static func cleaned(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            if lines.count >= 2 {
                var body = Array(lines.dropFirst())
                if let last = body.last, last.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    body.removeLast()
                }
                text = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        if (text.hasPrefix("\"") && text.hasSuffix("\"") && text.count >= 2)
            || (text.hasPrefix("«") && text.hasSuffix("»") && text.count >= 2) {
            text = String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.isEmpty ? nil : text
    }

    private static func usableReply(from object: [String: Any]) -> String? {
        if isCLIErrorObject(object), stringField(object["text"]) == nil, stringField(object["result"]) == nil {
            return nil
        }
        let raw = stringField(object["text"])
            ?? stringField(object["result"])
            ?? (object["message"] as? [String: Any]).flatMap { stringField($0["text"]) ?? stringField($0["content"]) }
        guard let raw, let text = cleaned(raw), !isMaxTurnsFailure(text) else { return nil }
        return text
    }

    private static func isCLIErrorObject(_ object: [String: Any]) -> Bool {
        if let type = stringField(object["type"]), type == "error" || type == "max_turns_reached" {
            return true
        }
        if let subtype = stringField(object["subtype"]), subtype == "error_max_turns" {
            return true
        }
        if let message = stringField(object["message"]), isMaxTurnsFailure(message) {
            return true
        }
        return false
    }

    private static func stringField(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        return nil
    }

    private static func lastJSONObject(in text: String) -> [String: Any]? {
        let lines = text.split(whereSeparator: \.isNewline)
        for line in lines.reversed() {
            let candidate = line.trimmingCharacters(in: .whitespaces)
            guard candidate.hasPrefix("{"), candidate.hasSuffix("}"),
                  let data = candidate.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }
            return object
        }
        return nil
    }
}
