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
        XCTAssertTrue(prompt.contains("Ακολούθησε ακριβώς το προφορικό αίτημα"))
        XCTAssertTrue(prompt.contains("μετάφραση"))
        XCTAssertTrue(prompt.contains("Πότε έρχεσαι;"))
        XCTAssertTrue(prompt.contains("γράψε του ότι θα αργήσω"))
        XCTAssertFalse(prompt.contains("Μην αντιγράψεις αυτά που ειπώθηκαν"))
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
        XCTAssertFalse(invocation.arguments.contains("-tr"))
        XCTAssertFalse(invocation.arguments.contains("--translate"))
        XCTAssertEqual(invocation.arguments[invocation.arguments.firstIndex(of: "-bs")! + 1], "1")
        XCTAssertEqual(invocation.arguments[invocation.arguments.firstIndex(of: "-bo")! + 1], "1")
        XCTAssertTrue(invocation.arguments.contains("-nf"))
        XCTAssertTrue(invocation.arguments.contains("-t"))
        XCTAssertTrue(invocation.arguments.contains("-mc"))
        XCTAssertEqual(invocation.outputTextFile, "/tmp/out/whisper-out.txt")
        XCTAssertFalse(invocation.arguments.contains("-tr"))
    }

    func testServerKeepsGreekAndDoesNotTranslate() {
        let args = WhisperCommand.serverArguments(modelPath: "/models/ggml-large-v3.bin", port: 18080)
        XCTAssertEqual(args[args.firstIndex(of: "-l")! + 1], "el")
        XCTAssertFalse(args.contains("-tr"))
        XCTAssertFalse(args.contains("--translate"))
        XCTAssertTrue(args.contains("ggml-large-v3.bin") || args.contains("/models/ggml-large-v3.bin"))
    }

    func testAudioContextShrinksForShortClips() {
        XCTAssertEqual(WhisperAudioContext.frames(forDurationSeconds: 0), 0)
        let short = WhisperAudioContext.frames(forDurationSeconds: 2)
        XCTAssertGreaterThanOrEqual(short, 128)
        XCTAssertLessThan(short, 1500)
        XCTAssertEqual(WhisperAudioContext.frames(forDurationSeconds: 40), 1500)
    }

    func testAcceptsEditableAndWebTextFields() {
        XCTAssertTrue(FocusedFieldClassifier.isTextInput(
            role: "AXTextArea",
            subrole: nil,
            roleDescription: nil,
            editable: false,
            hasSelectedTextRange: false,
            hasStringValue: true,
            hasInsertionPoint: false
        ))
        XCTAssertTrue(FocusedFieldClassifier.isTextInput(
            role: "AXGroup",
            subrole: nil,
            roleDescription: "text field",
            editable: true,
            hasSelectedTextRange: true,
            hasStringValue: true,
            hasInsertionPoint: false
        ))
        XCTAssertTrue(FocusedFieldClassifier.isTextInput(
            role: "AXSecureTextField",
            subrole: nil,
            roleDescription: nil,
            editable: nil,
            hasSelectedTextRange: false,
            hasStringValue: false,
            hasInsertionPoint: false
        ))
        XCTAssertFalse(FocusedFieldClassifier.isTextInput(
            role: "AXButton",
            subrole: nil,
            roleDescription: "button",
            editable: false,
            hasSelectedTextRange: false,
            hasStringValue: false,
            hasInsertionPoint: false
        ))
    }

    func testPanelFallsBackWhenSavedSpotIsOffScreen() {
        let screens = [(x: 0.0, y: 0.0, width: 1000.0, height: 800.0)]
        let kept = PanelPlacement.restoredOrigin(
            savedX: 120, savedY: 80, width: 368, height: 64,
            screens: screens, fallbackX: 300, fallbackY: 64
        )
        XCTAssertEqual(kept.x, 120)
        XCTAssertEqual(kept.y, 80)

        let fallback = PanelPlacement.restoredOrigin(
            savedX: 4000, savedY: 80, width: 368, height: 64,
            screens: screens, fallbackX: 300, fallbackY: 64
        )
        XCTAssertEqual(fallback.x, 300)
        XCTAssertEqual(fallback.y, 64)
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
        XCTAssertTrue(invocation.arguments.contains("transcribe"))
        XCTAssertFalse(invocation.arguments.contains("translate"))
        XCTAssertEqual(invocation.outputTextFile, "/tmp/out/clip.txt")
    }

    func testSanitizeDropsBlankOutput() {
        XCTAssertNil(WhisperCommand.sanitize("\n\n"))
        XCTAssertEqual(WhisperCommand.sanitize("  Καλημέρα  "), "Καλημέρα")
        XCTAssertNil(WhisperCommand.sanitize("Υπότιτλοι AUTHORWAVE"))
        XCTAssertTrue(WhisperCommand.isSilenceHallucination("Υπότιτλοι AUTHORWAVE"))
        XCTAssertFalse(WhisperCommand.isSilenceHallucination("γράψε ότι θα αργήσω"))
    }
}

final class GrokUsageCommandTests: XCTestCase {
    func testTriesJSONThenPlainUsage() {
        XCTAssertEqual(GrokUsageCommand.attempts.first, ["usage", "--json"])
        XCTAssertEqual(GrokUsageCommand.attempts.last, ["usage"])
    }

    func testPlainUsageKeepsRealCLILines() {
        let lines = GrokUsageCommand.displayLines(
            fromPlainOutput: "Plan: Pro\nUsed: 42%\n",
            stderr: ""
        )
        XCTAssertEqual(lines, ["Plan: Pro", "Used: 42%"])
    }
}

final class CLILocatorTests: XCTestCase {
    func testFindsCommandsOnLoginPathAndHomeGrokBin() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("yntrs-locator-\(UUID().uuidString)")
        let customBin = root.appendingPathComponent("custom-bin")
        let grokBin = root.appendingPathComponent(".grok/bin")
        try FileManager.default.createDirectory(at: customBin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: grokBin, withIntermediateDirectories: true)
        let whisper = customBin.appendingPathComponent("yntrs-test-whisper-cli")
        let grok = grokBin.appendingPathComponent("yntrs-test-grok")
        try makeExecutable(whisper)
        try makeExecutable(grok)
        defer { try? FileManager.default.removeItem(at: root) }

        XCTAssertEqual(
            CLILocator.findOnPath(
                commandNames: ["yntrs-test-whisper-cli"],
                home: root.path,
                environmentPATH: "/usr/bin",
                loginShellPATH: customBin.path,
                consultLoginShell: false
            ),
            whisper.path
        )
        XCTAssertEqual(
            CLILocator.findOnPath(
                commandNames: ["yntrs-test-grok"],
                home: root.path,
                environmentPATH: "/usr/bin",
                loginShellPATH: nil,
                consultLoginShell: false
            ),
            grok.path
        )
    }

    func testPrefersLargeV3ModelInHomeWhisperFolder() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("yntrs-model-\(UUID().uuidString)")
        let whisperDir = home.appendingPathComponent("whisper")
        try FileManager.default.createDirectory(at: whisperDir, withIntermediateDirectories: true)
        try Data("base".utf8).write(to: whisperDir.appendingPathComponent("ggml-base.bin"))
        try Data("large".utf8).write(to: whisperDir.appendingPathComponent("ggml-large-v3.bin"))
        defer { try? FileManager.default.removeItem(at: home) }

        XCTAssertEqual(
            CLILocator.findWhisperModel(home: home.path),
            whisperDir.appendingPathComponent("ggml-large-v3.bin").path
        )
        XCTAssertEqual(
            CLILocator.resolveWhisperModel(configuredPath: "", home: home.path),
            whisperDir.appendingPathComponent("ggml-large-v3.bin").path
        )
    }

    func testAlwaysLooksInDotGrokBin() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("yntrs-grok-home-\(UUID().uuidString)")
        let grokBin = home.appendingPathComponent(".grok/bin")
        try FileManager.default.createDirectory(at: grokBin, withIntermediateDirectories: true)
        let grok = grokBin.appendingPathComponent("grok")
        try makeExecutable(grok)
        defer { try? FileManager.default.removeItem(at: home) }

        XCTAssertEqual(CLILocator.grokHomeBinary(home: home.path), grok.path)
        XCTAssertEqual(CLILocator.resolveGrok(configuredPath: "", home: home.path), grok.path)
        XCTAssertFalse(CLILocator.realHomeDirectory().isEmpty)
    }

    private func makeExecutable(_ url: URL) throws {
        try Data("#!/bin/sh\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }
}
