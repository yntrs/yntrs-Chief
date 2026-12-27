import Foundation

public enum WhisperEngine: String, Codable, CaseIterable, Sendable {
    case openaiWhisper
    case whisperCPP

    public var displayNameGreek: String {
        switch self {
        case .openaiWhisper: return "openai-whisper"
        case .whisperCPP: return "whisper.cpp"
        }
    }
}

public struct WhisperInvocation: Equatable, Sendable {
    public var executable: String
    public var arguments: [String]
    public var outputTextFile: String?

    public init(executable: String, arguments: [String], outputTextFile: String? = nil) {
        self.executable = executable
        self.arguments = arguments
        self.outputTextFile = outputTextFile
    }
}

public enum WhisperCommand {
    public static let language = "el"

    public static func invocation(
        engine: WhisperEngine,
        executable: String,
        modelPath: String,
        audioPath: String,
        outputDirectory: String
    ) -> WhisperInvocation {
        switch engine {
        case .openaiWhisper:
            var args = [
                audioPath,
                "--language", language,
                "--task", "transcribe",
                "--output_dir", outputDirectory,
                "--output_format", "txt",
                "--verbose", "False"
            ]
            let model = modelPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if !model.isEmpty {
                args.append(contentsOf: ["--model", model])
            }
            let base = URL(fileURLWithPath: audioPath).deletingPathExtension().lastPathComponent
            let txt = URL(fileURLWithPath: outputDirectory).appendingPathComponent("\(base).txt").path
            return WhisperInvocation(executable: executable, arguments: args, outputTextFile: txt)

        case .whisperCPP:
            let prefix = URL(fileURLWithPath: outputDirectory)
                .appendingPathComponent("whisper-out")
                .path
            // Language locked to Greek. Do not pass -tr / --translate.
            let args = [
                "-m", modelPath,
                "-l", language,
                "-f", audioPath,
                "-otxt",
                "-of", prefix,
                "-nt",
                "-np"
            ]
            return WhisperInvocation(
                executable: executable,
                arguments: args,
                outputTextFile: prefix + ".txt"
            )
        }
    }

    public static func transcript(fromStdout stdout: String, outputFile: String?) -> String? {
        if let outputFile,
           let fileText = try? String(contentsOfFile: outputFile, encoding: .utf8) {
            let cleaned = sanitize(fileText)
            if let cleaned { return cleaned }
        }
        return sanitize(stdout)
    }

    public static func sanitize(_ raw: String) -> String? {
        let lines = raw
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                if line.isEmpty { return false }
                if line.hasPrefix("[") && line.hasSuffix("]") { return false }
                if line.lowercased().hasPrefix("whisper_") { return false }
                return true
            }
        let text = lines.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
