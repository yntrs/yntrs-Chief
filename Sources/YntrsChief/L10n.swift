import Foundation

enum L10n {
    static let appName = "yntrs Chief"
    static let menuSettings = "Ρυθμίσεις…"
    static let menuQuit = "Έξοδος"
    static let menuPermissions = "Άδειες…"

    static let settingsTitle = "Ρυθμίσεις yntrs Chief"
    static let shortcutSection = "Καθολική συντόμευση"
    static let shortcutHelp = "Πατήστε «Αλλαγή» και μετά τον συνδυασμό πλήκτρων. Η ίδια συντόμευση ξεκινά και σταματά την ακρόαση."
    static let shortcutChange = "Αλλαγή"
    static let shortcutListening = "Πατήστε τώρα τον συνδυασμό…"
    static let shortcutDefaultHint = "Προεπιλογή: Control + Option + Space"

    static let toolsSection = "Τοπικά εργαλεία"
    static let grokPath = "Διαδρομή grok"
    static let whisperEngine = "Μηχανή Whisper"
    static let whisperPath = "Διαδρομή Whisper"
    static let whisperModel = "Αρχείο ή όνομα μοντέλου Whisper"
    static let grokPathHelp = "Προαιρετικό. Αν μείνει κενό, η εφαρμογή βρίσκει το grok στο PATH, στο Homebrew και στο ~/.grok/bin. Πρέπει να είστε συνδεδεμένοι με `grok login`. Δεν αποθηκεύονται κλειδιά."
    static let whisperHelp = "Προαιρετικό. Αν μείνουν κενά, βρίσκει το whisper-cli στο Homebrew και το μοντέλο στο ~/whisper, π.χ. ggml-large-v3.bin. Η γλώσσα είναι κλειδωμένη στα Ελληνικά (el)."
    static let detectedPrefix = "Βρέθηκε:"
    static let detectedMissing = "Δεν βρέθηκε αυτόματα"
    static let browse = "Επιλογή…"

    static let permissionsSection = "Άδειες"
    static let microphoneTitle = "Μικρόφωνο"
    static let microphoneExplain = "Το μικρόφωνο χρειάζεται για να καταγράψει την οδηγία σας. Η ηχογράφηση μένει σε αυτόν τον Mac και μεταγράφεται τοπικά με Whisper. Δεν στέλνεται σε πληρωμένο API μεταγραφής."
    static let accessibilityTitle = "Προσβασιμότητα"
    static let accessibilityExplain = "Η Προσβασιμότητα χρειάζεται για να διαβάσει το κείμενο του εστιασμένου πεδίου και να εισαγάγει μόνο την απάντηση του Grok. Χωρίς αυτή την άδεια η εφαρμογή δεν μπορεί να γράψει στο πεδίο."
    static let requestMicrophone = "Αίτημα μικροφώνου"
    static let requestAccessibility = "Αίτημα Προσβασιμότητας"
    static let openMicSettings = "Ρυθμίσεις μικροφώνου"
    static let openAXSettings = "Ρυθμίσεις Προσβασιμότητας"
    static let granted = "Χορηγήθηκε"
    static let notGranted = "Δεν έχει χορηγηθεί"

    static let howToSection = "Χρήση"
    static let howToBody = """
    1. Τοποθετήστε τον δρομέα σε ένα πεδίο κειμένου.
    2. Πατήστε τη συντόμευση. Εμφανίζεται ένα μικρό πάνελ που λέει ότι ακούει.
    3. Μιλήστε την οδηγία στα Ελληνικά.
    4. Πατήστε ξανά τη συντόμευση για να σταματήσει.
    5. Η εφαρμογή μεταγράφει τοπικά, ρωτά το grok και εισάγει μόνο την απάντηση. Η μεταγραφή δεν επικολλάται.
    """

    static let panelListening = "Ακούω…"
    static let panelStopHint = "Πατήστε ξανά τη συντόμευση για διακοπή"
    static let panelTranscribing = "Μεταγραφή στα Ελληνικά…"
    static let panelAsking = "Ρωτάω το Grok…"
    static let panelInserting = "Εισαγωγή απάντησης…"
    static let panelDone = "Η απάντηση εισήχθη."
    static let panelNeedField = "Τοποθετήστε τον δρομέα σε πεδίο κειμένου."
    static let panelNeedMic = "Χρειάζεται άδεια μικροφώνου."
    static let panelNeedAX = "Χρειάζεται άδεια Προσβασιμότητας."
    static let panelNeedWhisper = "Δεν βρέθηκε το Whisper ή το μοντέλο."
    static let panelNeedGrok = "Δεν βρέθηκε το grok CLI."
    static let panelEmptyTranscript = "Δεν αναγνωρίστηκε ομιλία."
    static let panelGrokFailed = "Το Grok απέτυχε. Δεν επικολλήθηκε η μεταγραφή."
    static let panelInsertFailed = "Δεν ήταν δυνατή η εισαγωγή στο πεδίο."
    static let panelUsageUnavailable = "Η χρήση Grok δεν είναι διαθέσιμη."
    static let panelUsageLoading = "Ανάγνωση χρήσης Grok…"
    static let panelCancel = "Ακύρωση"
    static let panelStop = "Διακοπή"

    static let statusIdle = "yntrs Chief"
}
