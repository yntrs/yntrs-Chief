import Foundation

public enum CLILocator {
    public static let extraSearchPaths: [String] = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
        NSHomeDirectory() + "/.grok/bin",
        NSHomeDirectory() + "/.local/bin",
        NSHomeDirectory() + "/bin"
    ]

    public static func resolve(configuredPath: String, commandNames: [String]) -> String? {
        let configured = configuredPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty {
            let expanded = (configured as NSString).expandingTildeInPath
            if FileManager.default.isExecutableFile(atPath: expanded) {
                return expanded
            }
        }
        return findOnPath(commandNames: commandNames)
    }

    public static func findOnPath(commandNames: [String]) -> String? {
        var directories = extraSearchPaths
        if let path = ProcessInfo.processInfo.environment["PATH"] {
            directories.append(contentsOf: path.split(separator: ":").map(String.init))
        }
        var seen = Set<String>()
        for directory in directories {
            if seen.contains(directory) { continue }
            seen.insert(directory)
            for name in commandNames {
                let candidate = (directory as NSString).appendingPathComponent(name)
                if FileManager.default.isExecutableFile(atPath: candidate) {
                    return candidate
                }
            }
        }
        return nil
    }

    public static func detectWhisperEngine(executablePath: String) -> WhisperEngine {
        let name = URL(fileURLWithPath: executablePath).lastPathComponent.lowercased()
        if name.contains("whisper-cli") || name == "main" || name.contains("whisper.cpp") {
            return .whisperCPP
        }
        return .openaiWhisper
    }
}
