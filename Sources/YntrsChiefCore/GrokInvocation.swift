import Foundation

public enum GrokInvocation {
    /// Field replies should finish well before this. A stuck CLI is stopped here.
    public static let timeout: TimeInterval = 60

    /// `--max-turns 1` stops a normal spoken request before the answer.
    /// A translate, calculation, lookup, or English rewrite can take several model rounds.
    public static let maxTurns = 8

    public static let disallowedTools = "run_terminal_cmd,read_file,grep,list_dir,search_replace,write,web_search,web_fetch,Agent"

    public static func strictArguments(promptFile: String, workDirectory: String) -> [String] {
        [
            "--no-auto-update",
            "--cwd", workDirectory,
            "--prompt-file", promptFile,
            "--output-format", "json",
            "--max-turns", "\(maxTurns)",
            "--disable-web-search",
            "--no-plan",
            "--no-subagents",
            "--permission-mode", "dontAsk",
            "--effort", "low",
            "--disallowed-tools", disallowedTools
        ]
    }

    /// Same headless reply, without flags an older CLI may reject.
    public static func compatibleArguments(promptFile: String) -> [String] {
        [
            "--no-auto-update",
            "--prompt-file", promptFile,
            "--output-format", "json",
            "--max-turns", "\(maxTurns)",
            "--permission-mode", "dontAsk",
            "--disallowed-tools", disallowedTools
        ]
    }

    public static func looksLikeUnknownFlag(_ text: String) -> Bool {
        let lowered = text.lowercased()
        return lowered.contains("unknown argument")
            || lowered.contains("unknown option")
            || lowered.contains("unexpected argument")
            || lowered.contains("unrecognized")
            || lowered.contains("invalid argument")
            || lowered.contains("found argument")
    }
}
