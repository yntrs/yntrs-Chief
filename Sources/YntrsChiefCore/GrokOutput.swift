import Foundation

public enum GrokOutputParser {
    /// Extracts the assistant text from `grok --output-format json` or plain stdout.
    public static func replyText(from stdout: String) -> String? {
        let trimmed = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let data = trimmed.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let text = stringField(object["text"]) ?? stringField(object["result"]) {
                return cleaned(text)
            }
            if let message = object["message"] as? [String: Any],
               let text = stringField(message["text"]) ?? stringField(message["content"]) {
                return cleaned(text)
            }
        }

        // Some CLI versions print JSON on the last line after logs.
        if let lastJSON = lastJSONObject(in: trimmed) {
            if let text = stringField(lastJSON["text"]) ?? stringField(lastJSON["result"]) {
                return cleaned(text)
            }
        }

        return cleaned(trimmed)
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
