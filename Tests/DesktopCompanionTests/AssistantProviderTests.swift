import AppKit
import Testing
@testable import DesktopCompanion

struct AssistantProviderTests {
    @Test
    func testCodexStartArgumentsRunPersistentSessionInReadOnlyGeneralMode() {
        let provider = CodexAssistantProvider()

        #expect(
            provider.startArguments(workingDirectory: "/tmp/work", outputFile: "/tmp/answer.txt") ==
            [
                "exec",
                "--skip-git-repo-check",
                "--sandbox", "read-only",
                "--cd", "/tmp/work",
                "--output-last-message", "/tmp/answer.txt",
                "--color", "never",
                "--json",
                "-"
            ]
        )
    }

    @Test
    func testCodexResumeArgumentsUseExistingSession() {
        let provider = CodexAssistantProvider()

        #expect(
            provider.resumeArguments(sessionID: "session-123", outputFile: "/tmp/answer.txt") ==
            [
                "exec",
                "resume",
                "--skip-git-repo-check",
                "--output-last-message", "/tmp/answer.txt",
                "--json",
                "session-123",
                "-"
            ]
        )
    }

    @Test
    func testCodexStartPromptDoesNotReplayHistory() {
        let provider = CodexAssistantProvider()
        let request = provider.makeRequest(
            executablePath: "/bin/codex",
            question: "What is the moon?",
            session: nil,
            workingDirectory: URL(fileURLWithPath: "/tmp/work", isDirectory: true),
            outputFile: URL(fileURLWithPath: "/tmp/answer.txt")
        )

        #expect(request.operation == .start)
        #expect(request.prompt.contains("Do not inspect, modify, or rely on local files."))
        #expect(request.prompt.contains("User: What is the moon?"))
        #expect(!request.prompt.contains("Conversation so far:"))
    }

    @Test
    func testCodexResumePromptSendsOnlyNewQuestion() {
        let provider = CodexAssistantProvider()
        let request = provider.makeRequest(
            executablePath: "/bin/codex",
            question: "Follow up?",
            session: AssistantSession(providerID: provider.id, rawSessionID: "session-123"),
            workingDirectory: URL(fileURLWithPath: "/tmp/work", isDirectory: true),
            outputFile: URL(fileURLWithPath: "/tmp/answer.txt")
        )

        #expect(request.operation == .resume)
        #expect(request.prompt == "Follow up?")
    }

    @Test
    func testCodexParsedResponseTrimsBlankSpace() {
        let provider = CodexAssistantProvider()

        #expect(provider.parsedResponse(outputText: "\n  Answer. \n", streamedText: "") == "Answer.")
        #expect(provider.parsedResponse(outputText: "\n \t", streamedText: "") == nil)
    }

    @Test
    func testStreamingParserAccumulatesDeltaEvents() {
        let parser = CodexAssistantStreamParser()
        let first = #"{"type":"response.output_text.delta","delta":"Hel"}"#
        let second = #"{"type":"response.output_text.delta","delta":"lo"}"#

        #expect(parser.consume(Data("\(first)\n".utf8)) == "Hel")
        #expect(parser.consume(Data("\(second)\n".utf8)) == "Hello")
    }

    @Test
    func testStreamingParserHandlesMultibyteCharactersSplitAcrossChunks() throws {
        let parser = CodexAssistantStreamParser()
        let line = #"{"type":"response.output_text.delta","delta":"Hi 🌕"}"#
        let data = Data("\(line)\n".utf8)
        let emojiStart = try #require(data.firstIndex(of: 0xF0))
        let splitIndex = data.index(after: emojiStart)

        #expect(parser.consume(Data(data[..<splitIndex])) == nil)
        #expect(parser.consume(Data(data[splitIndex...])) == "Hi 🌕")
    }

    @Test
    func testStreamingParserIgnoresNonAnswerOutput() {
        let parser = CodexAssistantStreamParser()
        let progress = #"{"type":"response.reasoning_text.delta","delta":"internal thought"}"#
        let status = #"{"type":"turn.status.delta","delta":"working"}"#
        let answer = #"{"type":"response.output_text.delta","delta":"Answer"}"#

        #expect(parser.consume(Data("plain stdout warning\n".utf8)) == nil)
        #expect(parser.consume(Data("\(progress)\n".utf8)) == nil)
        #expect(parser.consume(Data("\(status)\n".utf8)) == nil)
        #expect(parser.consume(Data("\(answer)\n".utf8)) == "Answer")
    }

    @Test
    func testStreamingParserUsesAssistantMessageEvents() {
        let parser = CodexAssistantStreamParser()
        let line = """
        {"type":"response_item","item":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Complete answer"}]}}
        """

        #expect(parser.consume(Data("\(line)\n".utf8)) == "Complete answer")
    }

    @Test
    func testStreamingParserUsesLiveCodexItemCompletedEvents() {
        let parser = CodexAssistantStreamParser()
        let line = #"{"type":"item.completed","item":{"id":"item_0","type":"agent_message","text":"desktop-smoke"}}"#

        #expect(parser.consume(Data("\(line)\n".utf8)) == "desktop-smoke")
    }

    @Test
    func testStreamingParserCapturesSessionMetadata() {
        let parser = CodexAssistantStreamParser()
        let line = #"{"type":"session_meta","payload":{"id":"019ea0-session"}}"#

        #expect(parser.consume(Data("\(line)\n".utf8)) == nil)
        #expect(parser.sessionID == "019ea0-session")
    }

    @Test
    func testStreamingParserCapturesLiveCodexThreadStartedID() {
        let parser = CodexAssistantStreamParser()
        let line = #"{"type":"thread.started","thread_id":"019ea28e-2bb2-76d0-98a6-03b4465cf782"}"#

        #expect(parser.consume(Data("\(line)\n".utf8)) == nil)
        #expect(parser.sessionID == "019ea28e-2bb2-76d0-98a6-03b4465cf782")
    }

    @Test
    func testConversationErrorMessagesAvoidCodexLabel() {
        #expect(!AssistantConversationError.assistantNotFound.userMessage.contains("Codex"))
        #expect(!AssistantConversationError.launchFailed("boom").userMessage.contains("Codex"))
    }

    @Test
    func testExecutableLocatorPrefersKnownCodexLocationsThenPath() {
        let locator = CodexExecutableLocator(
            environment: [
                "HOME": "/Users/example",
                "PATH": "/bin:/custom/bin:/bin"
            ],
            isExecutableFile: { $0 == "/custom/bin/codex" }
        )

        #expect(locator.locate() == "/custom/bin/codex")
        #expect(
            CodexExecutableLocator.candidatePaths(environment: [
                "HOME": "/Users/example",
                "PATH": "/bin:/custom/bin:/bin"
            ]) ==
            [
                "/Users/example/.local/bin/codex",
                "/opt/homebrew/bin/codex",
                "/usr/local/bin/codex",
                "/bin/codex",
                "/custom/bin/codex"
            ]
        )
    }
}
