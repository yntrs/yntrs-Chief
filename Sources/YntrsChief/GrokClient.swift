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

enum GrokUsageResult {
    case usage(GrokUsage)
    case text([String])
    case failure(String)
}

enum GrokClient {
    private static let invocationLock = NSLock()
    private static var preferredComposeStyle: ComposeStyle = .strict

    private enum ComposeStyle {
        case strict
        case compatible
    }

    static func fetchUsage(settings: SettingsStore) async -> GrokUsageResult {
        guard let executable = settings.resolvedGrokPath() else {
            return .failure("Δεν βρέθηκε το grok. Ελέγχθηκε το \(CLILocator.grokHomeBinary()).")
        }

        var lastFailure = "Το grok usage δεν επέστρεψε αποτέλεσμα."
        for arguments in GrokUsageCommand.attempts {
            do {
                let result = try await ProcessRunner.run(
                    executable: executable,
                    arguments: arguments,
                    extraEnvironment: grokEnvironment(),
                    timeout: 20
                )
                if result.exitCode != 0 {
                    lastFailure = firstNonEmpty(result.stderr, result.stdout)
                        ?? "Το grok \(arguments.joined(separator: " ")) απέτυχε (κωδικός \(result.exitCode))."
                    continue
                }

                if let payload = extractJSON(from: result.stdout),
                   let data = payload.data(using: .utf8),
                   let usage = GrokUsageParser.parse(data: data) {
                    if usage.isOK {
                        return .usage(usage)
                    }
                    let parsed = GrokUsageParser.displayLines(for: usage)
                    if !parsed.isEmpty {
                        return .text(parsed)
                    }
                    lastFailure = firstNonEmpty(result.stdout, result.stderr)
                        ?? "Το grok usage επέστρεψε κατάσταση \(usage.status)."
                    continue
                }

                let plain = GrokUsageCommand.displayLines(fromPlainOutput: result.stdout, stderr: result.stderr)
                if !plain.isEmpty {
                    return .text(plain)
                }
                lastFailure = firstNonEmpty(result.stdout, result.stderr) ?? lastFailure
            } catch {
                lastFailure = error.localizedDescription
            }
        }
        return .failure(lastFailure)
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

    private static func extractJSON(from stdout: String) -> String? {
        let trimmed = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{") { return trimmed }
        if let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}") {
            return String(trimmed[start...end])
        }
        return nil
    }

    private static func firstNonEmpty(_ values: String...) -> String? {
        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }
}
