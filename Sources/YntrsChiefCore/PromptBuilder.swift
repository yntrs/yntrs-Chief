import Foundation

public enum PromptBuilder {
    public static func composePrompt(transcript: String, fieldText: String?) -> String {
        let spoken = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = fieldText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        var sections: [String] = [
            "Είσαι βοηθός που γράφει κείμενο μέσα σε ένα πεδίο κειμένου άλλου προγράμματος.",
            "",
            "Κανόνες:",
            "- Επίστρεψε ΜΟΝΟ το κείμενο που πρέπει να γραφτεί στο πεδίο.",
            "- Χωρίς εισαγωγικά, χωρίς επεξηγήσεις, χωρίς markdown, χωρίς πρόθεμα.",
            "- Γράψε στα Ελληνικά, εκτός αν ο χρήστης ζήτησε ρητά άλλη γλώσσα.",
            "- Μην αντιγράψεις αυτά που ειπώθηκαν. Σύνθεσε το κείμενο που ζήτησε ο χρήστης.",
            "- Αν το πεδίο έχει ήδη κείμενο, χρησιμοποίησέ το ως πλαίσιο (π.χ. απάντηση σε μήνυμα ή συνέχιση).",
            "- Μην εκτελέσεις εργαλεία και μην αλλάξεις αρχεία.",
            ""
        ]

        if existing.isEmpty {
            sections.append("Κείμενο ήδη στο πεδίο: (κενό ή μη αναγνώσιμο)")
        } else {
            sections.append("Κείμενο ήδη στο πεδίο:")
            sections.append(existing)
        }

        sections.append("")
        sections.append("Οδηγία χρήστη (τοπική μεταγραφή ομιλίας, μην την επικολλήσεις αυτούσια):")
        sections.append(spoken)
        return sections.joined(separator: "\n")
    }
}
