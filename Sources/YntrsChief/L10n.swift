import Foundation

enum L10n {
    static let appName = "yntrs Chief"
    static let menuSettings = "Ρυθμίσεις…"
    static let menuQuit = "Έξοδος"
    static let menuPermissions = "Άδειες…"

    static let settingsTitle = "yntrs Chief"
    static let shortcutSection = "Ενεργοποίηση"
    static let shortcutHelp = "Πατήστε «Αλλαγή» και μετά το πλήκτρο ή το κουμπί που θέλετε. Καταγράφεται ακριβώς αυτό που πατήσατε."
    static let shortcutChange = "Αλλαγή"
    static let shortcutListening = "Πατήστε τώρα…"
    static let shortcutDefaultHint = "Προεπιλογή: Control + Option + Space"
    static let triggerCaptureHelp = "Πατήστε το πλήκτρο ή το κουμπί ποντικιού. Το Esc ακυρώνει."
    static let launchSection = "Εκκίνηση"
    static let launchAtLogin = "Άνοιγμα όταν ξεκινά ο Mac"
    static let launchAtLoginHelp = "Μπορείτε να το αλλάξετε όποτε θέλετε. Η εφαρμογή δεν ανοίγει μόνη της στην εκκίνηση αν δεν το ζητήσετε."
    static let launchAtLoginFailed = "Δεν ήταν δυνατή η αλλαγή της εκκίνησης."
    static let launchAskTitle = "Άνοιγμα στην εκκίνηση"
    static let launchAskBody = "Θέλετε το yntrs Chief να ανοίγει όταν ξεκινά ο Mac;"
    static let launchAskYes = "Ναι"
    static let launchAskNo = "Όχι"

    static let toolsSection = "Τοπικά εργαλεία"
    static let grokPath = "Διαδρομή grok"
    static let whisperEngine = "Μηχανή Whisper"
    static let whisperPath = "Διαδρομή Whisper"
    static let whisperModel = "Αρχείο ή όνομα μοντέλου Whisper"
    static let grokPathHelp = "Προαιρετικό. Αν μείνει κενό, η εφαρμογή ανοίγει το ~/.grok/bin/grok από τον πραγματικό φάκελο χρήστη. Πρέπει να είστε συνδεδεμένοι με `grok login`."
    static let whisperHelp = "Προαιρετικό. Αν μείνουν κενά, βρίσκει το whisper-cli και το ~/whisper/ggml-large-v3.bin. Η γλώσσα είναι κλειδωμένη στα Ελληνικά (el), χωρίς μετάφραση."
    static let detectedPrefix = "Βρέθηκε:"
    static let detectedMissing = "Δεν βρέθηκε αυτόματα"
    static let browse = "Επιλογή…"

    static let permissionsSection = "Άδειες"
    static let microphoneTitle = "Μικρόφωνο"
    static let microphoneExplain = "Το μικρόφωνο χρειάζεται για να καταγράψει το αίτημά σας. Η ηχογράφηση μένει σε αυτόν τον Mac και μεταγράφεται τοπικά με Whisper."
    static let accessibilityTitle = "Προσβασιμότητα"
    static let accessibilityExplain = "Η Προσβασιμότητα χρειάζεται για να διαβάσει το εστιασμένο πεδίο, να πιάσει Enter/Esc, το κουμπί ποντικιού και να εισαγάγει μόνο το κείμενο του Grok."
    static let requestMicrophone = "Αίτημα μικροφώνου"
    static let requestAccessibility = "Αίτημα Προσβασιμότητας"
    static let openMicSettings = "Ρυθμίσεις μικροφώνου"
    static let openAXSettings = "Ρυθμίσεις Προσβασιμότητας"
    static let granted = "Χορηγήθηκε"
    static let notGranted = "Δεν έχει χορηγηθεί"

    static let howToSection = "Οδηγίες"
    static let howToBody = """
    1. Τοποθετήστε τον δρομέα σε ένα πεδίο κειμένου.
    2. Πατήστε το πλήκτρο ή το κουμπί που ορίσατε. Εμφανίζεται το παράθυρο ακρόασης με κύμα ήχου.
    3. Πείτε ό,τι θέλετε: μετάφραση, υπολογισμό, πληροφορία, αγγλικό κείμενο ή οτιδήποτε άλλο.
    4. Σταματήστε να μιλάτε. Μετά από 3 δευτερόλεπτα σιωπής γίνεται αποστολή. Το Enter στέλνει αμέσως. Το Esc ακυρώνει.
    5. Αν το αρχικό πεδίο είναι ακόμα ενεργό, μπαίνει μόνο το κείμενο του Grok. Αλλιώς το κείμενο μένει στο παράθυρο με κουμπί Αντιγραφή.
    """

    static let panelListening = "Ακούω…"
    static let panelHint = "Enter: αποστολή   Esc: ακύρωση"
    static let panelWorking = "Επεξεργασία…"
    static let panelDone = "Το κείμενο εισήχθη."
    static let panelNeedField = "Τοποθετήστε τον δρομέα σε πεδίο κειμένου."
    static let panelNeedMic = "Χρειάζεται άδεια μικροφώνου."
    static let panelNeedAX = "Χρειάζεται άδεια Προσβασιμότητας."
    static let panelNeedWhisper = "Δεν βρέθηκε το Whisper ή το μοντέλο."
    static let panelNeedGrok = "Δεν βρέθηκε το grok CLI."
    static let panelEmptyTranscript = "Δεν ακούστηκε ομιλία."
    static let panelGrokFailed = "Το Grok απέτυχε. Δεν επικολλήθηκε μεταγραφή."
    static let panelGrokTimeout = "Το Grok δεν απάντησε."
    static let panelInsertFailed = "Δεν ήταν δυνατή η εισαγωγή στο πεδίο."
    static let panelCopy = "Αντιγραφή"
    static let panelCopied = "Αντιγράφηκε."
    static let panelCopyHint = "Το αρχικό πεδίο δεν είναι ενεργό. Αντιγράψτε το κείμενο."
    static let panelWorkingWhisper = "Μεταγραφή…"
    static let panelWorkingGrok = "Grok…"

    static let statusIdle = "yntrs Chief"
}
