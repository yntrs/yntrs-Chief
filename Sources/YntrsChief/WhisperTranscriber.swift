import Foundation
import YntrsChiefCore

enum WhisperTranscriberError: LocalizedError {
    case missingBinary
    case missingModel
    case failed(String)
    case empty

    var errorDescription: String? {
        switch self {
        case .missingBinary, .missingModel: return L10n.panelNeedWhisper
        case .failed: return "Transcription failed."
        case .empty: return L10n.panelEmptyTranscript
        }
    }
}

enum WhisperTranscriber {
    static func transcribe(audioURL: URL, settings: SettingsStore) async throws -> String {
        guard let executable = settings.resolvedWhisperPath() else {
            throw WhisperTranscriberError.missingBinary
        }

        let engine = settings.resolvedWhisperEngine()
        let model = settings.resolvedWhisperModelPath() ?? ""
        if engine == .whisperCPP && model.isEmpty {
            throw WhisperTranscriberError.missingModel
        }

        let outputDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("yntrs-whisper-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outputDir) }

        if engine == .whisperCPP,
           let serverText = await WhisperServer.shared.transcribe(audioURL: audioURL, settings: settings),
           !WhisperCommand.isSilenceHallucination(serverText) {
            return serverText
        }

        let duration = WhisperAudioContext.durationSeconds(ofWAVFile: audioURL.path) ?? 0
        let invocation = WhisperCommand.invocation(
            engine: engine,
            executable: executable,
            modelPath: model,
            audioPath: audioURL.path,
            outputDirectory: outputDir.path,
            audioContext: WhisperAudioContext.frames(forDurationSeconds: duration)
        )

        var result = try await ProcessRunner.run(
            executable: invocation.executable,
            arguments: invocation.arguments,
            timeout: 180
        )

        if result.exitCode != 0, engine == .whisperCPP, Self.looksLikeUnknownFlag(result.stderr) {
            // Keep large-v3, Greek lock, and text output. Drop speed flags if this whisper-cli rejects them.
            let fallback = [
                "-m", model,
                "-l", WhisperCommand.language,
                "-f", audioURL.path,
                "-otxt",
                "-of", URL(fileURLWithPath: invocation.outputTextFile ?? "").deletingPathExtension().path,
                "-nt",
                "-np"
            ]
            result = try await ProcessRunner.run(
                executable: invocation.executable,
                arguments: fallback,
                timeout: 180
            )
        }

        if result.exitCode != 0 {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw WhisperTranscriberError.failed(detail.isEmpty ? L10n.panelNeedWhisper : detail)
        }

        guard let transcript = WhisperCommand.transcript(
            fromStdout: result.stdout,
            outputFile: invocation.outputTextFile
        ), !WhisperCommand.isSilenceHallucination(transcript) else {
            throw WhisperTranscriberError.empty
        }
        return transcript
    }

    private static func looksLikeUnknownFlag(_ stderr: String) -> Bool {
        let text = stderr.lowercased()
        return text.contains("unknown argument")
            || text.contains("unknown option")
            || text.contains("invalid argument")
            || text.contains("unrecognized")
    }
}
