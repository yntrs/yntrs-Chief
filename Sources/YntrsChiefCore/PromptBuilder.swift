import Foundation

public enum PromptBuilder {
    public static func composePrompt(transcript: String, fieldText: String?) -> String {
        let spoken = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = fieldText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        var sections: [String] = [
            "Ακολούθησε ακριβώς το προφορικό αίτημα του χρήστη.",
            "Ο χρήστης μπορεί να ζητήσει οτιδήποτε: μετάφραση, υπολογισμό και να γραφτεί το αποτέλεσμα, αναζήτηση πληροφορίας και να γραφτεί, να γραφτεί αυτό που είπε στα Αγγλικά, απάντηση, συνέχιση κειμένου, ή οτιδήποτε άλλο.",
            "Μην περιορίζεσαι σε σύνθεση απάντησης.",
            "",
            "Κανόνες:",
            "- Επίστρεψε ΜΟΝΟ το κείμενο που πρέπει να μπει στο εστιασμένο πεδίο.",
            "- Χωρίς εισαγωγικά, χωρίς επεξηγήσεις, χωρίς markdown, χωρίς πρόθεμα.",
            "- Αν ο χρήστης ζήτησε συγκεκριμένη γλώσσα ή μορφή, ακολούθησέ την. Αλλιώς γράψε στα Ελληνικά.",
            "- Αν το πεδίο έχει ήδη κείμενο, χρησιμοποίησέ το ως πλαίσιο όταν αυτό βοηθά το αίτημα.",
            ""
        ]

        if existing.isEmpty {
            sections.append("Κείμενο ήδη στο πεδίο: (κενό ή μη αναγνώσιμο)")
        } else {
            sections.append("Κείμενο ήδη στο πεδίο:")
            sections.append(existing)
        }

        sections.append("")
        sections.append("Προφορικό αίτημα χρήστη:")
        sections.append(spoken)
        return sections.joined(separator: "\n")
    }
}
