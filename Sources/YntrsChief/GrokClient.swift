import Foundation
import YntrsChiefCore

enum GrokClientError: LocalizedError {
    case missingBinary
    case failed(String)
    case emptyReply
    case timedOut

    var errorDescription: String? {
        switch self {
        case .missingBinary: return L10n.panelNeedGrok
        case .failed:
            return L10n.panelGrokFailed
        case .emptyReply: return L10n.panelGrokFailed
        case .timedOut: return L10n.panelGrokTimeout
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

        let strictArgs = GrokInvocation.strictArguments(promptFile: promptFile.path, workDirectory: workDir.path)
        let fallbackArgs = GrokInvocation.compatibleArguments(promptFile: promptFile.path)
        let firstArgs = currentComposeStyle() == .compatible ? fallbackArgs : strictArgs
        var usedArgs = firstArgs
        var result = try await runGrok(
            executable: executable,
            arguments: firstArgs,
            workDirectory: workDir.path
        )

        if result.exitCode != 0,
           firstArgs != fallbackArgs,
           GrokInvocation.looksLikeUnknownFlag(result.stderr + "\n" + result.stdout) {
            usedArgs = fallbackArgs
            result = try await runGrok(
                executable: executable,
                arguments: fallbackArgs,
                workDirectory: workDir.path
            )
            if result.exitCode == 0 {
                setComposeStyle(.compatible)
            }
        } else if result.exitCode == 0 {
            setComposeStyle(firstArgs == fallbackArgs ? .compatible : .strict)
        }

        // A turn-cap failure can still leave the answer on stdout. Retry once, then keep a real reply.
        if isMaxTurnsFailure(result) {
            let retry = try await runGrok(
                executable: executable,
                arguments: usedArgs,
                workDirectory: workDir.path
            )
            if let reply = acceptedReply(from: retry) {
                return reply
            }
            if let reply = GrokOutputParser.replyText(from: result.stdout) {
                return reply
            }
            throw GrokClientError.failed(L10n.panelGrokFailed)
        }

        if let reply = acceptedReply(from: result) {
            return reply
        }

        guard result.exitCode == 0 else {
            throw GrokClientError.failed(L10n.panelGrokFailed)
        }
        throw GrokClientError.emptyReply
    }

    private static func acceptedReply(from result: ProcessResult) -> String? {
        guard let reply = GrokOutputParser.replyText(from: result.stdout) else { return nil }
        if result.exitCode == 0 { return reply }
        // Max-turns can exit 1 while stdout still holds the field text.
        if isMaxTurnsFailure(result) { return reply }
        return nil
    }

    private static func isMaxTurnsFailure(_ result: ProcessResult) -> Bool {
        GrokOutputParser.isMaxTurnsFailure(stdout: result.stdout, stderr: result.stderr)
    }

    private static func runGrok(executable: String, arguments: [String], workDirectory: String) async throws -> ProcessResult {
        do {
            return try await ProcessRunner.run(
                executable: executable,
                arguments: arguments,
                currentDirectory: workDirectory,
                extraEnvironment: grokEnvironment(),
                timeout: GrokInvocation.timeout
            )
        } catch let error as ProcessRunnerError {
            switch error {
            case .timedOut:
                throw GrokClientError.timedOut
            case .cancelled:
                throw CancellationError()
            case .launchFailed(let message):
                throw GrokClientError.failed(message)
            }
        }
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
            "GROK_MEMORY": "0",
            "HOME": home,
            "GROK_HOME": (home as NSString).appendingPathComponent(".grok")
        ]
    }
}
