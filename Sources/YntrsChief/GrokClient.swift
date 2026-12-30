import Foundation
import YntrsChiefCore

enum GrokClientError: LocalizedError {
    case missingBinary
    case failed(String)
    case emptyReply

    var errorDescription: String? {
        switch self {
        case .missingBinary: return L10n.panelNeedGrok
        case .failed(let message):
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? L10n.panelGrokFailed : trimmed
        case .emptyReply: return L10n.panelGrokFailed
        }
    }
}

enum GrokClient {
    private static let invocationLock = NSLock()
    private static var preferredComposeStyle: ComposeStyle = .strict

    private enum ComposeStyle {
        case strict
        case compatible
    }

    static func composeReply(transcript: String, fieldText: String?, settings: SettingsStore) async throws -> String {
        guard let executable = settings.resolvedGrokPath() else {
            throw GrokClientError.missingBinary
        }

        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("yntrs-grok-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workDir) }

        let prompt = PromptBuilder.composePrompt(transcript: transcript, fieldText: fieldText)
        let promptFile = workDir.appendingPathComponent("prompt.txt")
        try prompt.write(to: promptFile, atomically: true, encoding: .utf8)

        let strictArgs = [
            "--no-auto-update",
            "--cwd", workDir.path,
            "--prompt-file", promptFile.path,
            "--output-format", "json",
            "--max-turns", "1",
            "--disable-web-search",
            "--no-memory",
            "--no-plan",
            "--no-subagents",
            "--effort", "low",
            "--disallowed-tools", "run_terminal_cmd,read_file,grep,list_dir,search_replace,write,web_search,web_fetch,Agent"
        ]

        let fallbackArgs = [
            "--no-auto-update",
            "--prompt-file", promptFile.path,
            "--output-format", "json"
        ]
        let firstArgs = currentComposeStyle() == .compatible ? fallbackArgs : strictArgs
        var result = try await ProcessRunner.run(
            executable: executable,
            arguments: firstArgs,
            currentDirectory: workDir.path,
            extraEnvironment: grokEnvironment(),
            timeout: 120
        )

        if result.exitCode != 0, firstArgs != fallbackArgs {
            result = try await ProcessRunner.run(
                executable: executable,
                arguments: fallbackArgs,
                currentDirectory: workDir.path,
                extraEnvironment: grokEnvironment(),
                timeout: 120
            )
            if result.exitCode == 0 {
                setComposeStyle(.compatible)
            }
        } else if result.exitCode == 0 {
            setComposeStyle(firstArgs == fallbackArgs ? .compatible : .strict)
        }

        guard result.exitCode == 0 else {
            throw GrokClientError.failed(firstNonEmpty(result.stderr, result.stdout) ?? L10n.panelGrokFailed)
        }
        guard let reply = GrokOutputParser.replyText(from: result.stdout) else {
            throw GrokClientError.emptyReply
        }
        return reply
    }

    private static func currentComposeStyle() -> ComposeStyle {
        invocationLock.lock()
        defer { invocationLock.unlock() }
        return preferredComposeStyle
    }

    private static func setComposeStyle(_ style: ComposeStyle) {
        invocationLock.lock()
        preferredComposeStyle = style
        invocationLock.unlock()
    }

    private static func grokEnvironment() -> [String: String] {
        let home = CLILocator.realHomeDirectory()
        return [
            "GROK_DISABLE_AUTOUPDATER": "1",
            "HOME": home,
            "GROK_HOME": (home as NSString).appendingPathComponent(".grok")
        ]
    }

    private static func firstNonEmpty(_ values: String...) -> String? {
        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }
}
