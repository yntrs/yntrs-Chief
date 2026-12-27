import AppKit
import Carbon
import Combine
import Foundation
import YntrsChiefCore

struct HotKeyShortcut: Equatable, Codable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    static let `default` = HotKeyShortcut(
        keyCode: UInt32(kVK_Space),
        carbonModifiers: UInt32(controlKey | optionKey)
    )

    var displayString: String {
        var parts: [String] = []
        if carbonModifiers & UInt32(controlKey) != 0 { parts.append("⌃") }
        if carbonModifiers & UInt32(optionKey) != 0 { parts.append("⌥") }
        if carbonModifiers & UInt32(shiftKey) != 0 { parts.append("⇧") }
        if carbonModifiers & UInt32(cmdKey) != 0 { parts.append("⌘") }
        parts.append(Self.keyName(for: keyCode))
        return parts.joined()
    }

    static func from(keyCode: UInt16, cocoaFlags: NSEvent.ModifierFlags, allowBareKey: Bool) -> HotKeyShortcut? {
        var carbon: UInt32 = 0
        if cocoaFlags.contains(.control) { carbon |= UInt32(controlKey) }
        if cocoaFlags.contains(.option) { carbon |= UInt32(optionKey) }
        if cocoaFlags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if cocoaFlags.contains(.command) { carbon |= UInt32(cmdKey) }
        if carbon == 0 && !allowBareKey { return nil }
        if keyCode == 53 { return nil } // Esc reserved for cancel
        return HotKeyShortcut(keyCode: UInt32(keyCode), carbonModifiers: carbon)
    }

    private static func keyName(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "Return"
        case kVK_Tab: return "Tab"
        case kVK_Escape: return "Esc"
        case kVK_Delete: return "Delete"
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        default: return "Key\(keyCode)"
        }
    }
}

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    @Published var shortcut: HotKeyShortcut {
        didSet { saveShortcut() }
    }
    @Published var triggerKind: TriggerKind {
        didSet {
            UserDefaults.standard.set(triggerKind.rawValue, forKey: Keys.triggerKind)
            NotificationCenter.default.post(name: .shortcutDidChange, object: nil)
        }
    }
    @Published var mouseButton: Int {
        didSet {
            UserDefaults.standard.set(mouseButton, forKey: Keys.mouseButton)
            NotificationCenter.default.post(name: .shortcutDidChange, object: nil)
        }
    }
    @Published var mouseClickCount: Int {
        didSet {
            UserDefaults.standard.set(mouseClickCount, forKey: Keys.mouseClickCount)
            NotificationCenter.default.post(name: .shortcutDidChange, object: nil)
        }
    }
    @Published var grokPath: String {
        didSet { UserDefaults.standard.set(grokPath, forKey: Keys.grokPath) }
    }
    @Published var whisperPath: String {
        didSet { UserDefaults.standard.set(whisperPath, forKey: Keys.whisperPath) }
    }
    @Published var whisperModelPath: String {
        didSet { UserDefaults.standard.set(whisperModelPath, forKey: Keys.whisperModelPath) }
    }
    @Published var whisperEngine: WhisperEngine {
        didSet { UserDefaults.standard.set(whisperEngine.rawValue, forKey: Keys.whisperEngine) }
    }

    private enum Keys {
        static let shortcut = "shortcut"
        static let triggerKind = "triggerKind"
        static let mouseButton = "mouseButton"
        static let mouseClickCount = "mouseClickCount"
        static let grokPath = "grokPath"
        static let whisperPath = "whisperPath"
        static let whisperModelPath = "whisperModelPath"
        static let whisperEngine = "whisperEngine"
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Keys.shortcut),
           let decoded = try? JSONDecoder().decode(HotKeyShortcut.self, from: data) {
            shortcut = decoded
        } else {
            shortcut = .default
        }
        if let raw = UserDefaults.standard.string(forKey: Keys.triggerKind),
           let kind = TriggerKind(rawValue: raw) {
            triggerKind = kind
        } else {
            triggerKind = .shortcut
        }
        let storedButton = UserDefaults.standard.object(forKey: Keys.mouseButton) as? Int
        mouseButton = storedButton ?? 2
        let storedClicks = UserDefaults.standard.integer(forKey: Keys.mouseClickCount)
        mouseClickCount = (1...3).contains(storedClicks) ? storedClicks : 2
        grokPath = UserDefaults.standard.string(forKey: Keys.grokPath) ?? ""
        whisperPath = UserDefaults.standard.string(forKey: Keys.whisperPath) ?? ""
        whisperModelPath = UserDefaults.standard.string(forKey: Keys.whisperModelPath) ?? ""
        if let raw = UserDefaults.standard.string(forKey: Keys.whisperEngine),
           let engine = WhisperEngine(rawValue: raw) {
            whisperEngine = engine
        } else if CLILocator.resolve(configuredPath: "", commandNames: ["whisper-cli", "whisper-cpp"]) != nil {
            whisperEngine = .whisperCPP
        } else if CLILocator.resolve(configuredPath: "", commandNames: ["whisper"]) != nil {
            whisperEngine = .openaiWhisper
        } else {
            whisperEngine = .whisperCPP
        }
    }

    private func saveShortcut() {
        if let data = try? JSONEncoder().encode(shortcut) {
            UserDefaults.standard.set(data, forKey: Keys.shortcut)
        }
        NotificationCenter.default.post(name: .shortcutDidChange, object: nil)
    }
}

extension SettingsStore {
    func resolvedGrokPath() -> String? {
        CLILocator.resolveGrok(configuredPath: grokPath)
    }

    func resolvedWhisperPath() -> String? {
        if let configured = CLILocator.resolve(
            configuredPath: whisperPath,
            commandNames: whisperCommandNames
        ) {
            return configured
        }
        return CLILocator.resolve(
            configuredPath: "",
            commandNames: ["whisper-cli", "whisper-cpp", "whisper"]
        )
    }

    func resolvedWhisperEngine() -> WhisperEngine {
        if let path = resolvedWhisperPath() {
            return CLILocator.detectWhisperEngine(executablePath: path)
        }
        return whisperEngine
    }

    func resolvedWhisperModelPath() -> String? {
        let engine = resolvedWhisperEngine()
        if engine == .openaiWhisper {
            let configured = whisperModelPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if !configured.isEmpty {
                return (configured as NSString).expandingTildeInPath
            }
            return CLILocator.resolveWhisperModel(configuredPath: "")
        }
        return CLILocator.resolveWhisperModel(configuredPath: whisperModelPath)
    }

    private var whisperCommandNames: [String] {
        switch whisperEngine {
        case .whisperCPP:
            return ["whisper-cli", "whisper-cpp", "whisper"]
        case .openaiWhisper:
            return ["whisper", "whisper-cli"]
        }
    }
}

enum TriggerKind: String, CaseIterable {
    case shortcut
    case mouse
}

extension Notification.Name {
    static let shortcutDidChange = Notification.Name("yntrs.shortcutDidChange")
}
