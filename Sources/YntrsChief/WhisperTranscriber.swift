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
        case .failed(let message): return message
        case .empty: return L10n.panelEmptyTranscript
        }
    }
}

enum WhisperTranscriber {
    static func transcribe(audioURL: URL, settings: SettingsStore) async throws -> String {
        guard let executable = settings.resolvedWhisperPath() else {
            throw WhisperTranscriberError.missingBinary
        }

        let engine = settings.whisperEngine
        let model = settings.whisperModelPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if engine == .whisperCPP && model.isEmpty {
            throw WhisperTranscriberError.missingModel
        }

        let outputDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("yntrs-whisper-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outputDir) }

        let invocation = WhisperCommand.invocation(
            engine: engine,
            executable: executable,
            modelPath: (model as NSString).expandingTildeInPath,
            audioPath: audioURL.path,
            outputDirectory: outputDir.path
        )

        let result = try await ProcessRunner.run(
            executable: invocation.executable,
            arguments: invocation.arguments,
            timeout: 180
        )

        if result.exitCode != 0 {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw WhisperTranscriberError.failed(detail.isEmpty ? L10n.panelNeedWhisper : detail)
        }

        guard let transcript = WhisperCommand.transcript(
            fromStdout: result.stdout,
            outputFile: invocation.outputTextFile
        ) else {
            throw WhisperTranscriberError.empty
        }
        return transcript
    }
}
