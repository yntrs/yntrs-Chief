import Foundation

public enum PromptBuilder {
    public static func composePrompt(transcript: String, fieldText: String?) -> String {
        let spoken = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = fieldText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        var sections: [String] = [
            "Follow the user's spoken request exactly.",
            "The user may ask for anything: a translation, a calculation written into the field, a fact, English text, an answer, a continuation, or anything else.",
            "Do not limit yourself to composing a reply.",
            "",
            "Rules:",
            "- Return ONLY the text that should go into the focused field.",
            "- No quotes, no explanations, no markdown, no prefix.",
            "- If the user asked for a specific language or format, follow that. Otherwise answer in the language of the request.",
            "- If the field already has text, use it as context when that helps the request.",
            "- Finish with the field text. A translation, calculation, lookup, or English rewrite must end with the answer.",
            "- Do not reply with an error such as max turns reached.",
            ""
        ]

        if existing.isEmpty {
            sections.append("Text already in the field: (empty or unreadable)")
        } else {
            sections.append("Text already in the field:")
            sections.append(existing)
        }

        sections.append("")
        sections.append("Spoken request:")
        sections.append(spoken)
        return sections.joined(separator: "\n")
    }
}
