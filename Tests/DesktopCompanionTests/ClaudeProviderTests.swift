import AppKit
import Testing
@testable import DesktopCompanion

struct ClaudeProviderTests {
    // MARK: - ClaudeAssistantProvider args

    @Test
    func testClaudeStartArgumentsUsePrintStreamJSON() {
        let provider = ClaudeAssistantProvider()
        let args = provider.startArguments()

        #expect(args.contains("--print"))
        #expect(args.contains("--output-format"))
        #expect(args.contains("stream-json"))
        #expect(args.contains("--verbose"))
        #expect(args.contains("--include-partial-messages"))
        #expect(args.contains("--max-turns"))
        #expect(!args.contains("--resume"))
    }

    @Test
    func testClaudeResumeArgumentsIncludeSessionID() {
        let provider = ClaudeAssistantProvider()
        let args = provider.resumeArguments(sessionID: "abc-123")

        #expect(args.contains("--resume"))
        let resumeIdx = args.firstIndex(of: "--resume")
        let sessionIdx = args.firstIndex(of: "abc-123")
        #expect(resumeIdx != nil)
        #expect(sessionIdx != nil)
        if let ri = resumeIdx, let si = sessionIdx {
            #expect(si == args.index(after: ri))
        }
    }

    @Test
    func testClaudeStartRequestUsesStartOperation() {
        let provider = ClaudeAssistantProvider()
        let request = provider.makeRequest(
            executablePath: "/usr/local/bin/claude",
            question: "What is Swift?",
            session: nil,
            workingDirectory: URL(fileURLWithPath: "/tmp/work"),
            outputFile: URL(fileURLWithPath: "/tmp/out.txt")
        )

        #expect(request.operation == .start)
        #expect(request.prompt.contains("What is Swift?"))
        #expect(request.prompt.contains("concisely"))
    }

    @Test
    func testClaudeResumesWithMatchingProviderSession() {
        let provider = ClaudeAssistantProvider()
        let session = AssistantSession(providerID: "claude", rawSessionID: "session-xyz")
        let request = provider.makeRequest(
            executablePath: "/usr/local/bin/claude",
            question: "Follow up?",
            session: session,
            workingDirectory: URL(fileURLWithPath: "/tmp/work"),
            outputFile: URL(fileURLWithPath: "/tmp/out.txt")
        )

        #expect(request.operation == .resume)
        #expect(request.prompt == "Follow up?")
        #expect(request.arguments.contains("--resume"))
        #expect(request.arguments.contains("session-xyz"))
    }

    @Test
    func testClaudeFallsBackToStartWhenProviderMismatch() {
        let provider = ClaudeAssistantProvider()
        let session = AssistantSession(providerID: "codex", rawSessionID: "codex-session")
        let request = provider.makeRequest(
            executablePath: "/usr/local/bin/claude",
            question: "New question",
            session: session,
            workingDirectory: URL(fileURLWithPath: "/tmp/work"),
            outputFile: URL(fileURLWithPath: "/tmp/out.txt")
        )

        #expect(request.operation == .start)
        #expect(!request.arguments.contains("--resume"))
    }

    @Test
    func testClaudeFallsBackToStartWhenSessionEmpty() {
        let provider = ClaudeAssistantProvider()
        let session = AssistantSession(providerID: "claude", rawSessionID: "")
        let request = provider.makeRequest(
            executablePath: "/usr/local/bin/claude",
            question: "New question",
            session: session,
            workingDirectory: URL(fileURLWithPath: "/tmp/work"),
            outputFile: URL(fileURLWithPath: "/tmp/out.txt")
        )

        #expect(request.operation == .start)
    }

    @Test
    func testClaudeParsedResponseUsesStreamedText() {
        let provider = ClaudeAssistantProvider()
        #expect(provider.parsedResponse(outputText: "", streamedText: "Hello from Claude") == "Hello from Claude")
        #expect(provider.parsedResponse(outputText: "ignored", streamedText: "streamed") == "streamed")
        #expect(provider.parsedResponse(outputText: "", streamedText: "  \n\t  ") == nil)
    }

    // MARK: - ClaudeAssistantStreamParser

    @Test
    func testClaudeParserCapturesSessionIDFromSystemInit() {
        let parser = ClaudeAssistantStreamParser()
        let line = #"{"type":"system","subtype":"init","session_id":"my-session-id"}"#

        #expect(parser.consume(Data("\(line)\n".utf8)) == nil)
        #expect(parser.sessionID == "my-session-id")
    }

    @Test
    func testClaudeParserAccumulatesTextDeltas() {
        let parser = ClaudeAssistantStreamParser()
        let first = #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hel"}}}"#
        let second = #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"lo"}}}"#

        #expect(parser.consume(Data("\(first)\n".utf8)) == "Hel")
        #expect(parser.consume(Data("\(second)\n".utf8)) == "Hello")
        #expect(parser.streamedText == "Hello")
    }

    @Test
    func testClaudeParserUsesAssistantMessageSnapshot() {
        let parser = ClaudeAssistantStreamParser()
        let delta = #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"partial"}}}"#
        let snapshot = #"{"type":"assistant","message":{"content":[{"type":"text","text":"Full answer here."}]}}"#

        _ = parser.consume(Data("\(delta)\n".utf8))
        let result = parser.consume(Data("\(snapshot)\n".utf8))
        #expect(result == "Full answer here.")
        #expect(parser.streamedText == "Full answer here.")
    }

    @Test
    func testClaudeParserUsesResultEventForFinalText() {
        let parser = ClaudeAssistantStreamParser()
        let result = #"{"type":"result","subtype":"success","result":"Final answer.","session_id":"result-session"}"#

        #expect(parser.consume(Data("\(result)\n".utf8)) == "Final answer.")
        #expect(parser.sessionID == "result-session")
    }

    @Test
    func testClaudeParserCapturesSessionIDFromResultEvent() {
        let parser = ClaudeAssistantStreamParser()
        let result = #"{"type":"result","subtype":"success","result":"Answer","session_id":"res-123"}"#

        _ = parser.consume(Data("\(result)\n".utf8))
        #expect(parser.sessionID == "res-123")
    }

    @Test
    func testClaudeParserIgnoresGarbageLines() {
        let parser = ClaudeAssistantStreamParser()

        #expect(parser.consume(Data("not json\n".utf8)) == nil)
        #expect(parser.consume(Data("{\"type\":\"system\",\"subtype\":\"init\"}\n".utf8)) == nil)
        #expect(parser.streamedText.isEmpty)
    }

    @Test
    func testClaudeParserHandlesPartialLineAcrossChunks() throws {
        let parser = ClaudeAssistantStreamParser()
        let line = #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi 🌕"}}}"#
        let data = Data("\(line)\n".utf8)
        let emojiStart = try #require(data.firstIndex(of: 0xF0))
        let splitIndex = data.index(after: emojiStart)

        #expect(parser.consume(Data(data[..<splitIndex])) == nil)
        #expect(parser.consume(Data(data[splitIndex...])) == "Hi 🌕")
    }

    @Test
    func testClaudeParserDoesNotRepeatUnchangedSnapshot() {
        let parser = ClaudeAssistantStreamParser()
        let snapshot = #"{"type":"assistant","message":{"content":[{"type":"text","text":"Same text"}]}}"#

        let first = parser.consume(Data("\(snapshot)\n".utf8))
        #expect(first == "Same text")
        let second = parser.consume(Data("\(snapshot)\n".utf8))
        #expect(second == nil)
    }

    // MARK: - Locator

    @Test
    func testClaudeLocatorCandidateDirectoriesOrder() {
        let env = [
            "HOME": "/Users/example",
            "PATH": "/bin:/usr/bin"
        ]
        let dirs = ClaudeAssistantProvider.candidateDirectories(environment: env)

        // Home claude/local comes first
        #expect(dirs[0] == "/Users/example/.claude/local")
        // Then homebrew, then usr/local, then home .local/bin
        #expect(dirs.contains("/opt/homebrew/bin"))
        #expect(dirs.contains("/usr/local/bin"))
        #expect(dirs.contains("/Users/example/.local/bin"))
        // Homebrew before usr/local
        let homebrewIdx = dirs.firstIndex(of: "/opt/homebrew/bin")
        let usrLocalIdx = dirs.firstIndex(of: "/usr/local/bin")
        #expect(homebrewIdx != nil && usrLocalIdx != nil)
        if let h = homebrewIdx, let u = usrLocalIdx {
            #expect(h < u)
        }
    }

    @Test
    func testClaudeLocatorFindsExecutableFromCandidates() {
        let env = ["HOME": "/Users/example", "PATH": "/bin"]
        let locator = ClaudeAssistantProvider.makeLocator(
            environment: env,
            isExecutableFile: { $0 == "/opt/homebrew/bin/claude" }
        )

        #expect(locator.locate() == "/opt/homebrew/bin/claude")
    }

    @Test
    func testCodexLocatorBehaviorPreserved() {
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

    // MARK: - Registry

    @Test
    func testRegistryAllProvidersIncludesCodexAndClaude() {
        let providers = AssistantProviderRegistry.allProviders()
        let ids = providers.map(\.id)
        #expect(ids.contains("codex"))
        #expect(ids.contains("claude"))
    }

    @Test
    func testRegistryDefaultProviderIsCodex() {
        let provider = AssistantProviderRegistry.defaultProvider()
        #expect(provider.id == "codex")
    }

    @Test
    func testRegistrySelectedProviderPersists() throws {
        let suiteName = "com.test.registry-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        AssistantProviderRegistry.saveSelectedProviderID("claude", userDefaults: defaults)
        let selected = AssistantProviderRegistry.selectedProvider(userDefaults: defaults)
        #expect(selected.id == "claude")
    }

    @Test
    func testRegistryFallsBackToCodexForUnknownID() throws {
        let suiteName = "com.test.registry-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        AssistantProviderRegistry.saveSelectedProviderID("unknown-provider", userDefaults: defaults)
        let selected = AssistantProviderRegistry.selectedProvider(userDefaults: defaults)
        #expect(selected.id == "codex")
    }

    @Test
    func testRegistryDefaultsToCodexWhenNoPreference() throws {
        let suiteName = "com.test.registry-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let selected = AssistantProviderRegistry.selectedProvider(userDefaults: defaults)
        #expect(selected.id == "codex")
    }
}
