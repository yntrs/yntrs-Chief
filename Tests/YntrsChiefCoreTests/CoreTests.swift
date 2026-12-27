import XCTest
@testable import YntrsChiefCore

final class GrokUsageParserTests: XCTestCase {
    func testParsesPlanUsageJSON() {
        let json = """
        {
          "status": "ok",
          "plan": "Pro",
          "period": "weekly",
          "usedPercent": 42.5,
          "resetsAt": "2026-06-08T00:00:00Z",
          "payAsYouGo": { "mode": "disabled" },
          "partialFailure": null
        }
        """
        let usage = GrokUsageParser.parse(json: json)
        XCTAssertEqual(usage?.status, "ok")
        XCTAssertEqual(usage?.plan, "Pro")
        XCTAssertEqual(usage?.period, "weekly")
        XCTAssertEqual(usage?.usedPercent, 42.5)
        XCTAssertTrue(usage?.isOK == true)
        XCTAssertNotNil(usage?.resetsAt)

        let lines = GrokUsageParser.displayLines(for: usage!)
        XCTAssertTrue(lines.contains(where: { $0.contains("42,5%") || $0.contains("42.5%") }))
        XCTAssertTrue(lines.contains(where: { $0.contains("εβδομαδιαία") }))
    }

    func testRejectsNonJSON() {
        XCTAssertNil(GrokUsageParser.parse(json: "not json"))
    }
}

final class GrokOutputParserTests: XCTestCase {
    func testReadsJSONTextField() {
        let stdout = #"{"text":"Καλημέρα, θα είμαι εκεί στις πέντε.","sessionId":"abc"}"#
        XCTAssertEqual(
            GrokOutputParser.replyText(from: stdout),
            "Καλημέρα, θα είμαι εκεί στις πέντε."
        )
    }

    func testStripsMarkdownFence() {
        let stdout = """
        ```
        Το ραντεβού είναι αύριο.
        ```
        """
        XCTAssertEqual(GrokOutputParser.replyText(from: stdout), "Το ραντεβού είναι αύριο.")
    }

    func testEmptyReturnsNil() {
        XCTAssertNil(GrokOutputParser.replyText(from: "   \n"))
    }
}

final class PromptBuilderTests: XCTestCase {
    func testPromptAsksForGreekFieldTextOnly() {
        let prompt = PromptBuilder.composePrompt(
            transcript: "γράψε του ότι θα αργήσω",
            fieldText: "Πότε έρχεσαι;"
        )
        XCTAssertTrue(prompt.contains("Επίστρεψε ΜΟΝΟ το κείμενο"))
        XCTAssertTrue(prompt.contains("Μην αντιγράψεις αυτά που ειπώθηκαν"))
        XCTAssertTrue(prompt.contains("Πότε έρχεσαι;"))
        XCTAssertTrue(prompt.contains("γράψε του ότι θα αργήσω"))
        XCTAssertTrue(prompt.contains("Ελληνικά"))
    }
}

final class WhisperCommandTests: XCTestCase {
    func testWhisperCPPLocksGreek() {
        let invocation = WhisperCommand.invocation(
            engine: .whisperCPP,
            executable: "/opt/homebrew/bin/whisper-cli",
            modelPath: "/models/ggml-base.bin",
            audioPath: "/tmp/clip.wav",
            outputDirectory: "/tmp/out"
        )
        XCTAssertEqual(invocation.arguments.contains("-l"), true)
        XCTAssertEqual(invocation.arguments[invocation.arguments.firstIndex(of: "-l")! + 1], "el")
        XCTAssertEqual(invocation.outputTextFile, "/tmp/out/whisper-out.txt")
    }

    func testOpenAIWhisperLocksGreek() {
        let invocation = WhisperCommand.invocation(
            engine: .openaiWhisper,
            executable: "/usr/local/bin/whisper",
            modelPath: "base",
            audioPath: "/tmp/clip.wav",
            outputDirectory: "/tmp/out"
        )
        XCTAssertTrue(invocation.arguments.contains("--language"))
        XCTAssertEqual(invocation.arguments[invocation.arguments.firstIndex(of: "--language")! + 1], "el")
        XCTAssertEqual(invocation.outputTextFile, "/tmp/out/clip.txt")
    }

    func testSanitizeDropsBlankOutput() {
        XCTAssertNil(WhisperCommand.sanitize("\n\n"))
        XCTAssertEqual(WhisperCommand.sanitize("  Καλημέρα  "), "Καλημέρα")
    }
}
