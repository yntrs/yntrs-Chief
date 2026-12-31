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
        outputDirectory: String,
        audioContext: Int = 0
    ) -> WhisperInvocation {
        switch engine {
        case .openaiWhisper:
            var args = [
                audioPath,
                "--language", language,
                "--task", "transcribe",
                "--output_dir", outputDirectory,
                "--output_format", "txt",
                "--verbose", "False",
                "--threads", "\(whisperThreadCount())",
                "--fp16", "False"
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
            // Greedy decode, no temperature fallback, and all CPU cores keep large-v3
            // while dropping the default beam search of 5.
            let args = [
                "-m", modelPath,
                "-l", language,
                "-f", audioPath,
                "-t", "\(whisperThreadCount())",
                "-bs", "1",
                "-bo", "1",
                "-nf",
                "-sns",
                "-fa",
                "-mc", "0",
                "-otxt",
                "-of", prefix,
                "-nt",
                "-np"
            ]
            var tuned = args
            if audioContext > 0 {
                tuned.append(contentsOf: ["-ac", "\(audioContext)"])
            }
            return WhisperInvocation(
                executable: executable,
                arguments: tuned,
                outputTextFile: prefix + ".txt"
            )
        }
    }

    public static func serverArguments(
        modelPath: String,
        port: Int
    ) -> [String] {
        [
            "-m", modelPath,
            "-l", language,
            "-t", "\(whisperThreadCount())",
            "-bs", "1",
            "-bo", "1",
            "-nf",
            "-sns",
            "-fa",
            "-mc", "0",
            "-nt",
            "--host", "127.0.0.1",
            "--port", "\(port)"
        ]
    }

    public static func whisperThreadCount() -> Int {
        max(4, ProcessInfo.processInfo.activeProcessorCount)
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
        guard !text.isEmpty, !isSilenceHallucination(text) else { return nil }
        return text
    }

    public static func isSilenceHallucination(_ raw: String) -> Bool {
        let text = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: "!", with: "")
        guard !text.isEmpty else { return true }

        let markers = [
            "υπότιτλοι authorwave",
            "υποτιτλοι authorwave",
            "authorwave",
            "υπότιτλοι από την amara",
            "υποτιτλοι απο την amara",
            "amara.org",
            "υπότιτλοι από",
            "subtitles by",
            "thanks for watching",
            "σας ευχαριστώ που παρακολουθήσατε"
        ]
        if markers.contains(where: { text.contains($0) }) {
            return true
        }

        let words = text.split{ $0.isWhitespace || $0.isPunctuation }
        return words.isEmpty
    }
}
