import Darwin
import Foundation

public enum CLILocator {
    public static let preferredWhisperModelNames: [String] = [
        "ggml-large-v3.bin",
        "ggml-large-v3-turbo.bin",
        "ggml-large-v3-q5_0.bin",
        "ggml-large.bin",
        "ggml-medium.bin",
        "ggml-small.bin",
        "ggml-base.bin",
        "ggml-tiny.bin"
    ]

    /// Real account home directory, even when a Finder-launched app has a stripped environment.
    public static func realHomeDirectory() -> String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            let path = String(cString: dir)
            if !path.isEmpty { return path }
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if !home.isEmpty { return home }
        return NSHomeDirectory()
    }

    public static func grokHomeBinary(home: String = realHomeDirectory()) -> String {
        (home as NSString).appendingPathComponent(".grok/bin/grok")
    }

    public static func extraSearchPaths(home: String = realHomeDirectory()) -> [String] {
        [
            home + "/.grok/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            home + "/.local/bin",
            home + "/bin",
            home + "/.cargo/bin",
            home + "/.bun/bin",
            "/opt/homebrew/opt/whisper-cpp/bin",
            "/usr/local/opt/whisper-cpp/bin"
        ]
    }

    public static func whisperModelSearchDirectories(home: String = realHomeDirectory()) -> [String] {
        [
            home + "/whisper",
            home + "/whisper/models",
            home + "/.whisper",
            home + "/models",
            home + "/Documents/whisper",
            home + "/Library/Application Support/whisper",
            home + "/Library/Application Support/whisper.cpp",
            home + "/.cache/whisper",
            "/opt/homebrew/share/whisper-cpp",
            "/opt/homebrew/share/whisper-cpp/models",
            "/opt/homebrew/opt/whisper-cpp/share/whisper-cpp",
            "/usr/local/share/whisper-cpp",
            "/usr/local/share/whisper-cpp/models"
        ]
    }

    public static func resolveGrok(configuredPath: String, home: String = realHomeDirectory()) -> String? {
        let configured = configuredPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty {
            let expanded = expandHome(configured, home: home)
            if isRunnable(expanded) { return expanded }
        }

        let explicit = grokHomeBinary(home: home)
        if isRunnable(explicit) { return explicit }

        return resolve(
            configuredPath: "",
            commandNames: ["grok"],
            home: home
        )
    }

    public static func resolveWhisperServer(whisperCLIPath: String?, home: String = realHomeDirectory()) -> String? {
        if let whisperCLIPath, !whisperCLIPath.isEmpty {
            let sibling = URL(fileURLWithPath: whisperCLIPath)
                .deletingLastPathComponent()
                .appendingPathComponent("whisper-server")
                .path
            if isRunnable(sibling) { return sibling }
        }
        return resolve(configuredPath: "", commandNames: ["whisper-server"], home: home)
    }

    public static func resolve(
        configuredPath: String,
        commandNames: [String],
        home: String = realHomeDirectory(),
        environmentPATH: String? = ProcessInfo.processInfo.environment["PATH"],
        loginShellPATH: String? = LoginShellEnvironment.path,
        consultLoginShell: Bool = true
    ) -> String? {
        let configured = configuredPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty {
            let expanded = expandHome(configured, home: home)
            if isRunnable(expanded) {
                return expanded
            }
        }
        return findOnPath(
            commandNames: commandNames,
            home: home,
            environmentPATH: environmentPATH,
            loginShellPATH: loginShellPATH,
            consultLoginShell: consultLoginShell
        )
    }

    public static func findOnPath(
        commandNames: [String],
        home: String = realHomeDirectory(),
        environmentPATH: String? = ProcessInfo.processInfo.environment["PATH"],
        loginShellPATH: String? = LoginShellEnvironment.path,
        consultLoginShell: Bool = true
    ) -> String? {
        var directories = extraSearchPaths(home: home)
        if let loginShellPATH, !loginShellPATH.isEmpty {
            directories.append(contentsOf: loginShellPATH.split(separator: ":").map(String.init))
        }
        if let environmentPATH, !environmentPATH.isEmpty {
            directories.append(contentsOf: environmentPATH.split(separator: ":").map(String.init))
        }

        var seen = Set<String>()
        for directory in directories {
            if directory.isEmpty || seen.contains(directory) { continue }
            seen.insert(directory)
            for name in commandNames {
                let candidate = (directory as NSString).appendingPathComponent(name)
                if isRunnable(candidate) {
                    return candidate
                }
            }
        }

        if consultLoginShell {
            for name in commandNames {
                if let found = LoginShellEnvironment.commandPath(name) {
                    return found
                }
            }
        }
        return nil
    }

    public static func resolveWhisperModel(
        configuredPath: String,
        home: String = realHomeDirectory()
    ) -> String? {
        let configured = configuredPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty {
            let expanded = expandHome(configured, home: home)
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory) {
                if isDirectory.boolValue {
                    return firstModel(in: expanded)
                }
                return expanded
            }
        }
        return findWhisperModel(home: home)
    }

    public static func findWhisperModel(home: String = realHomeDirectory()) -> String? {
        let directories = whisperModelSearchDirectories(home: home)
        for name in preferredWhisperModelNames {
            for directory in directories {
                let candidate = (directory as NSString).appendingPathComponent(name)
                if FileManager.default.isReadableFile(atPath: candidate) {
                    return candidate
                }
            }
        }
        for directory in directories {
            if let found = firstModel(in: directory) {
                return found
            }
        }
        return nil
    }

    public static func detectWhisperEngine(executablePath: String) -> WhisperEngine {
        let name = URL(fileURLWithPath: executablePath).lastPathComponent.lowercased()
        if name.contains("whisper-cli") || name == "main" || name.contains("whisper.cpp") || name.contains("whisper-cpp") {
            return .whisperCPP
        }
        return .openaiWhisper
    }

    public static func warmUp(home: String = realHomeDirectory()) {
        LoginShellEnvironment.prefetch()
        _ = grokHomeBinary(home: home)
        _ = extraSearchPaths(home: home)
    }

    public static func combinedPATH(
        home: String = realHomeDirectory(),
        environmentPATH: String? = ProcessInfo.processInfo.environment["PATH"],
        loginShellPATH: String? = LoginShellEnvironment.path
    ) -> String {
        var parts: [String] = extraSearchPaths(home: home)
        if let loginShellPATH, !loginShellPATH.isEmpty {
            parts.append(contentsOf: loginShellPATH.split(separator: ":").map(String.init))
        }
        if let environmentPATH, !environmentPATH.isEmpty {
            parts.append(contentsOf: environmentPATH.split(separator: ":").map(String.init))
        }
        var seen = Set<String>()
        var unique: [String] = []
        for part in parts where !part.isEmpty && !seen.contains(part) {
            seen.insert(part)
            unique.append(part)
        }
        return unique.joined(separator: ":")
    }

    public static func isRunnable(_ path: String) -> Bool {
        let expanded = (path as NSString).expandingTildeInPath
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory), !isDirectory.boolValue else {
            return false
        }
        return FileManager.default.isExecutableFile(atPath: expanded) || access(expanded, X_OK) == 0
    }

    private static func expandHome(_ path: String, home: String) -> String {
        if path == "~" { return home }
        if path.hasPrefix("~/") {
            return (home as NSString).appendingPathComponent(String(path.dropFirst(2)))
        }
        return (path as NSString).expandingTildeInPath
    }

    private static func firstModel(in directory: String) -> String? {
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: directory) else {
            return nil
        }
        let models = items
            .filter { name in
                let lower = name.lowercased()
                return lower.hasSuffix(".bin") && (lower.contains("ggml") || lower.contains("whisper"))
            }
            .sorted()
        for name in preferredWhisperModelNames {
            if models.contains(name) {
                return (directory as NSString).appendingPathComponent(name)
            }
        }
        if let first = models.first {
            return (directory as NSString).appendingPathComponent(first)
        }
        return nil
    }
}

public enum LoginShellEnvironment {
    private static let lock = NSLock()
    private static var cachedPATH: String?
    private static var cachedCommands: [String: String] = [:]
    private static var didLoadPATH = false
    private static var isLoadingPATH = false

    public static var path: String? {
        lock.lock()
        if didLoadPATH {
            let value = cachedPATH
            lock.unlock()
            return value
        }
        lock.unlock()
        prefetch()
        lock.lock()
        let value = cachedPATH
        lock.unlock()
        return value
    }

    public static func prefetch() {
        lock.lock()
        if didLoadPATH || isLoadingPATH {
            lock.unlock()
            return
        }
        isLoadingPATH = true
        lock.unlock()

        DispatchQueue.global(qos: .utility).async {
            let captured = capturePATH()
            lock.lock()
            cachedPATH = captured
            didLoadPATH = true
            isLoadingPATH = false
            lock.unlock()
        }
    }

    public static func commandPath(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.range(of: #"^[A-Za-z0-9._+-]+$"#, options: .regularExpression) != nil else {
            return nil
        }

        lock.lock()
        if let cached = cachedCommands[trimmed] {
            lock.unlock()
            return cached.isEmpty ? nil : cached
        }
        lock.unlock()

        let found = captureCommand(trimmed) ?? ""
        lock.lock()
        cachedCommands[trimmed] = found
        lock.unlock()
        return found.isEmpty ? nil : found
    }

    private static func capturePATH() -> String? {
        runLoginShell("printf %s \"$PATH\"")
    }

    private static func captureCommand(_ name: String) -> String? {
        guard let output = runLoginShell("command -v \(name)") else { return nil }
        let path = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard path.hasPrefix("/"), CLILocator.isRunnable(path) else {
            return nil
        }
        return path
    }

    private static func runLoginShell(_ command: String) -> String? {
        let shell = ProcessInfo.processInfo.environment["SHELL"].flatMap { value -> String? in
            FileManager.default.isExecutableFile(atPath: value) ? value : nil
        } ?? "/bin/zsh"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-lc", command]
        var environment = ProcessInfo.processInfo.environment
        environment["HOME"] = CLILocator.realHomeDirectory()
        process.environment = environment
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        let deadline = Date().addingTimeInterval(3)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            return nil
        }

        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let text, !text.isEmpty else { return nil }
        return text
    }
}
