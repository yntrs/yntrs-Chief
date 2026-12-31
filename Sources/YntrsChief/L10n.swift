import Foundation

enum L10n {
    static let appName = "yntrs Chief"
    static let menuSettings = "Settings…"
    static let menuQuit = "Quit"
    static let menuPermissions = "Permissions…"

    static let settingsTitle = "yntrs Chief"
    static let shortcutSection = "Trigger"
    static let shortcutHelp = "Click Change, then press the key or mouse button you want. The app saves exactly that press."
    static let shortcutChange = "Change"
    static let shortcutListening = "Press now…"
    static let shortcutDefaultHint = "Default: Control + Option + Space"
    static let triggerCaptureHelp = "Press the key or mouse button now. Esc cancels."
    static let launchSection = "Startup"
    static let launchAtLogin = "Open when the Mac starts"
    static let launchAtLoginHelp = "You can change this later. The app does not open at login unless you ask it to."
    static let launchAtLoginFailed = "Could not change the startup setting."
    static let launchAskTitle = "Open at login"
    static let launchAskBody = "Do you want yntrs Chief to open when the Mac starts?"
    static let launchAskYes = "Yes"
    static let launchAskNo = "No"

    static let toolsSection = "Local tools"
    static let grokPath = "grok path"
    static let whisperEngine = "Whisper engine"
    static let whisperPath = "Whisper path"
    static let whisperModel = "Whisper model file or name"
    static let grokPathHelp = "Optional. If empty, the app opens ~/.grok/bin/grok from the real home folder. You must be signed in with grok login."
    static let whisperHelp = "Optional. If empty, the app finds whisper-cli and ~/whisper/ggml-large-v3.bin. Recognition stays Greek (el), with translation off."
    static let detectedPrefix = "Found:"
    static let detectedMissing = "Not found automatically"
    static let browse = "Choose…"

    static let permissionsSection = "Permissions"
    static let microphoneTitle = "Microphone"
    static let microphoneExplain = "The microphone records your request. Audio stays on this Mac and is transcribed locally with Whisper."
    static let accessibilityTitle = "Accessibility"
    static let accessibilityExplain = "Accessibility lets the app read the focused field, catch Enter and Esc, hear the mouse button, and insert only the Grok reply."
    static let requestMicrophone = "Request Microphone"
    static let requestAccessibility = "Request Accessibility"
    static let openMicSettings = "Microphone Settings"
    static let openAXSettings = "Accessibility Settings"
    static let granted = "Granted"
    static let notGranted = "Not granted"

    static let howToSection = "How to use"
    static let howToBody = """
    1. Put the cursor in a text field.
    2. Press the key or mouse button you saved. A listening panel with a sound wave appears.
    3. Say what you want: a translation, a calculation, a fact, English text, or anything else.
    4. Speak. A short pause does not stop listening. When you finish, the app waits 3 seconds and sends. Enter sends immediately. Esc cancels.
    5. A click outside does not close the panel while it is listening or working. Esc cancels. The panel says the text was inserted only after the focused field contains the reply. If the cursor is not in a text field, the reply stays in the panel with a Copy button.
    """

    static let panelListening = "Listening…"
    static let panelHint = "Enter: send   Esc: cancel"
    static let panelWorking = "Working…"
    static let panelDone = "Text inserted."
    static let panelNeedField = "Place the cursor in a text field."
    static let panelNeedMic = "Microphone permission is required."
    static let panelNeedAX = "Accessibility permission is required."
    static let panelNeedWhisper = "Whisper or the model was not found."
    static let panelNeedGrok = "The grok CLI was not found."
    static let panelEmptyTranscript = "No speech was heard."
    static let panelGrokFailed = "Grok failed. Nothing was pasted."
    static let panelGrokTimeout = "Grok did not answer."
    static let panelInsertFailed = "Could not insert the text into the field."
    static let panelCopy = "Copy"
    static let panelCopied = "Copied."
    static let panelCopyHint = "The original field is not focused. Copy the text."
    static let panelWorkingWhisper = "Transcribing…"
    static let panelWorkingGrok = "Grok…"

    static let statusIdle = "yntrs Chief"
}
