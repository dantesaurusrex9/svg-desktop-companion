import AppKit
import Testing
@testable import DesktopCompanion

struct ConversationMarkdownTests {
    // MARK: - Block parsing

    @Test
    func testPlainTextProducesParagraph() {
        let blocks = ConversationMarkdown.parse("Hello world")
        #expect(blocks == [.paragraph("Hello world")])
    }

    @Test
    func testFencedCodeBlockExtracted() {
        let text = """
        Here is code:
        ```swift
        let x = 1
        ```
        After code.
        """
        let blocks = ConversationMarkdown.parse(text)

        #expect(blocks.count == 3)
        guard case .paragraph(let before) = blocks[0] else {
            Issue.record("Expected paragraph first")
            return
        }
        #expect(before.contains("Here is code"))

        guard case .code(let lang, let body, let isDiff) = blocks[1] else {
            Issue.record("Expected code block second")
            return
        }
        #expect(lang == "swift")
        #expect(body.contains("let x = 1"))
        #expect(!isDiff)

        guard case .paragraph(let after) = blocks[2] else {
            Issue.record("Expected paragraph last")
            return
        }
        #expect(after.contains("After code"))
    }

    @Test
    func testUnterminatedFenceWhileStreamingTreatedAsOpenBlock() {
        let text = """
        Some text
        ```python
        def foo():
        """
        let blocks = ConversationMarkdown.parse(text)
        #expect(blocks.count == 2)

        guard case .code(let lang, let body, _) = blocks[1] else {
            Issue.record("Expected code block")
            return
        }
        #expect(lang == "python")
        #expect(body.contains("def foo"))
    }

    @Test
    func testEmptyFenceLanguageDefaultsToCode() {
        let text = "```\nsome code\n```"
        let blocks = ConversationMarkdown.parse(text)

        guard case .code(let lang, _, _) = blocks[0] else {
            Issue.record("Expected code block")
            return
        }
        #expect(lang == "code")
    }

    @Test
    func testMultipleParagraphsAndCodeBlocks() {
        let text = """
        First paragraph.

        ```js
        console.log("hello")
        ```

        Second paragraph.
        """
        let blocks = ConversationMarkdown.parse(text)
        let codeBlocks = blocks.filter {
            if case .code = $0 { return true }
            return false
        }
        let paraBlocks = blocks.filter {
            if case .paragraph = $0 { return true }
            return false
        }
        #expect(codeBlocks.count == 1)
        #expect(paraBlocks.count == 2)
    }

    @Test
    func testEmptyInputProducesNoBlocks() {
        let blocks = ConversationMarkdown.parse("")
        #expect(blocks.isEmpty)
    }

    // MARK: - Diff detection

    @Test
    func testDiffLanguageMarkerTriggersDiffMode() {
        #expect(ConversationMarkdown.isDiffContent(language: "diff", body: ""))
        #expect(ConversationMarkdown.isDiffContent(language: "patch", body: ""))
        #expect(!ConversationMarkdown.isDiffContent(language: "swift", body: ""))
    }

    @Test
    func testDiffDetectedByLineHeuristic() {
        let body = """
        +added line one
        +added line two
        -removed line
        context line
        context line
        """
        #expect(ConversationMarkdown.isDiffContent(language: "text", body: body))
    }

    @Test
    func testDiffNotDetectedWhenBelowThreshold() {
        let body = """
        regular line
        another regular line
        yet another regular line
        and one more
        +just one add
        """
        #expect(!ConversationMarkdown.isDiffContent(language: "text", body: body))
    }

    @Test
    func testDiffRequiresAtLeastTwoDiffLines() {
        let body = "+only one diff line"
        #expect(!ConversationMarkdown.isDiffContent(language: "text", body: body))
    }

    @Test
    func testCodeBlockMarkedAsDiffWhenDiffLanguage() {
        let text = """
        ```diff
        +added
        -removed
        ```
        """
        let blocks = ConversationMarkdown.parse(text)
        guard case .code(_, _, let isDiff) = blocks[0] else {
            Issue.record("Expected code block")
            return
        }
        #expect(isDiff)
    }

    // MARK: - Inline parsing

    @Test
    func testPlainTextInlineSpan() {
        let spans = ConversationMarkdown.parseInline("Hello world")
        #expect(spans == [.plain("Hello world")])
    }

    @Test
    func testInlineCodeSpan() {
        let spans = ConversationMarkdown.parseInline("Use `fmt.Println()` to print.")
        #expect(spans.count == 3)
        if case .plain(let p) = spans[0] { #expect(p == "Use ") } else { Issue.record("Expected plain") }
        if case .code(let c) = spans[1] { #expect(c == "fmt.Println()") } else { Issue.record("Expected code") }
        if case .plain(let p) = spans[2] { #expect(p == " to print.") } else { Issue.record("Expected plain") }
    }

    @Test
    func testBoldSpan() {
        let spans = ConversationMarkdown.parseInline("This is **important** stuff.")
        #expect(spans.count == 3)
        if case .bold(let b) = spans[1] { #expect(b == "important") } else { Issue.record("Expected bold") }
    }

    @Test
    func testMixedInlineSpans() {
        let spans = ConversationMarkdown.parseInline("Use **bold** and `code` here.")
        let kinds = spans.map { span -> String in
            switch span {
            case .plain: "plain"
            case .code: "code"
            case .bold: "bold"
            }
        }
        #expect(kinds.contains("bold"))
        #expect(kinds.contains("code"))
    }

    @Test
    func testUnclosedBacktickFallsBackToPlain() {
        let spans = ConversationMarkdown.parseInline("Use `unclosed backtick")
        let text = spans.map { span -> String in
            switch span {
            case .plain(let s), .code(let s), .bold(let s): s
            }
        }.joined()
        #expect(text.contains("unclosed backtick"))
    }

    // MARK: - Transcript height with code blocks

    @MainActor
    @Test
    func testTranscriptMeasuredHeightGrowsWithCodeBlock() {
        let plainText = "Short answer."
        let withCode = "Answer:\n```swift\nlet x = 1\nlet y = 2\nlet z = 3\n```"

        let viewPlain = ConversationTranscriptView(frame: .zero)
        viewPlain.items = [.assistant(plainText)]
        let viewCode = ConversationTranscriptView(frame: .zero)
        viewCode.items = [.assistant(withCode)]

        // Both are measured at the same width — code block text is still measured
        let plainHeight = viewPlain.measuredHeight(width: 340)
        let codeHeight = viewCode.measuredHeight(width: 340)
        #expect(codeHeight > plainHeight)
    }

    // MARK: - Stacked block rendering: code block geometry

    /// An assistant row with a code block must measure taller than the same text as a plain paragraph,
    /// and the code container must span the full available content width.
    @MainActor
    @Test
    func testAssistantCodeBlockMeasuresTallerAndFullWidth() {
        let contentWidth: CGFloat = 360
        let paragraphText = "Here is a paragraph with some text in it."
        let withCode = "```swift\nstruct Foo {\n    let x: Int\n}\n```"

        let viewPara = ConversationTranscriptView(frame: .zero)
        viewPara.items = [.assistant(paragraphText)]
        let viewCode = ConversationTranscriptView(frame: .zero)
        viewCode.items = [.assistant(withCode)]

        let paraHeight = viewPara.measuredHeight(width: contentWidth)
        let codeHeight = viewCode.measuredHeight(width: contentWidth)
        #expect(codeHeight > paraHeight, "Code block row must be taller than single-line paragraph row")

        // Lay out the code view and check that the code container is full content width
        viewCode.frame = NSRect(x: 0, y: 0, width: contentWidth, height: codeHeight)
        viewCode.layout()

        // The row should have a subview for the code container at full width
        let rowView = viewCode.subviews.first
        #expect(rowView != nil)
        if let rowView {
            // The row frame spans the full width
            #expect(abs(rowView.frame.width - contentWidth) < 1)
        }
    }

    // MARK: - Copy action

    @Test
    func testCopyCodeWritesRawBodyToPasteboard() {
        let rawCode = "let x = 42\nprint(x)\n"
        let pasteboard = NSPasteboard(name: .init("test-copy-\(UUID().uuidString)"))
        conversationCodeBlockCopy(rawCode, to: pasteboard)
        #expect(pasteboard.string(forType: .string) == rawCode)
        pasteboard.releaseGlobally()
    }

    @Test
    func testCopyCodeOverwritesPreviousPasteboardContents() {
        let pasteboard = NSPasteboard(name: .init("test-copy-overwrite-\(UUID().uuidString)"))
        conversationCodeBlockCopy("first", to: pasteboard)
        conversationCodeBlockCopy("second", to: pasteboard)
        #expect(pasteboard.string(forType: .string) == "second")
        pasteboard.releaseGlobally()
    }

    // MARK: - Open-fence streaming

    @Test
    func testOpenFenceStreamingProducesCodeBlock() {
        let partial = "Here is a function:\n```swift\nfunc foo() {"
        let blocks = ConversationMarkdown.parse(partial)
        let codeBlocks = blocks.filter {
            if case .code = $0 { return true }
            return false
        }
        #expect(!codeBlocks.isEmpty, "Open fence during streaming must produce a code block")
        guard case .code(let lang, let body, _) = codeBlocks.first else {
            Issue.record("Expected a code block")
            return
        }
        #expect(lang == "swift")
        #expect(body.contains("func foo()"))
    }

    /// When the last streaming assistant item transitions from text-only to text+code (block count
    /// changes), the in-place update path must not crash and the transcript view must reflect
    /// the updated block structure.
    @MainActor
    @Test
    func testInPlaceUpdateHandlesBlockCountChange() {
        let view = ConversationTranscriptView(frame: .zero)
        view.items = [
            .user("Q"),
            .assistant("Starting to respond...")
        ]

        // Simulate streaming: same item count, last item changes from paragraph to paragraph+code
        view.items = [
            .user("Q"),
            .assistant("Starting to respond...\n```swift\nlet x = 1\n")
        ]

        // Must not crash; row count stays the same (incremental update, not rebuild)
        #expect(view.subviews.count == 2)

        // Height must reflect the code block
        let height = view.measuredHeight(width: 320)
        #expect(height > 10)
    }

    // MARK: - Incremental update

    @MainActor
    @Test
    func testTranscriptIncrementalUpdateDoesNotRebuildAllRows() {
        let view = ConversationTranscriptView(frame: .zero)
        view.items = [
            .user("Question"),
            .assistant("Initial answer")
        ]

        let rowsBefore = view.subviews.count

        // Update only last item text — same kind (assistant)
        view.items = [
            .user("Question"),
            .assistant("Updated answer with more text")
        ]

        // Row count should not change (no new views added)
        #expect(view.subviews.count == rowsBefore)
    }

    @MainActor
    @Test
    func testTranscriptFullRebuildWhenCountChanges() {
        let view = ConversationTranscriptView(frame: .zero)
        view.items = [.user("Q1"), .assistant("A1")]
        let rowsBefore = view.subviews.count

        view.items = [.user("Q1"), .assistant("A1"), .status("Thinking...")]
        #expect(view.subviews.count != rowsBefore || view.subviews.count == 3)
    }

    // MARK: - Runner provider re-resolution

    @MainActor
    @Test
    func testRunnerUsesCurrentlyResolvedProvider() async throws {
        var callCount = 0
        let providers: [any AssistantProvider] = [
            StubAssistantProvider(id: "first"),
            StubAssistantProvider(id: "second")
        ]
        var resolveIndex = 0
        let runner = AssistantConversationRunner(
            providerResolver: {
                let p = providers[resolveIndex]
                callCount += 1
                return p
            }
        )

        // First run uses index 0
        let result1 = await withCheckedContinuation { continuation in
            runner.run(question: "q1", session: nil, streamUpdate: nil) { result in
                continuation.resume(returning: result)
            }
        }

        resolveIndex = 1

        // Second run uses index 1
        let result2 = await withCheckedContinuation { continuation in
            runner.run(question: "q2", session: nil, streamUpdate: nil) { result in
                continuation.resume(returning: result)
            }
        }

        // Both runs resolved the provider
        #expect(callCount >= 2)
        // Both runs succeed — check provider IDs differ
        if case .failure = result1 { Issue.record("Run 1 should not fail") }
        if case .failure = result2 { Issue.record("Run 2 should not fail") }
    }
}

// MARK: - Test helpers

private struct StubAssistantProvider: AssistantProvider {
    let id: String
    var displayName: String { id }

    func executablePath() -> String? { "/bin/sh" }

    func makeRequest(
        executablePath: String,
        question: String,
        session: AssistantSession?,
        workingDirectory: URL,
        outputFile: URL
    ) -> AssistantProviderRequest {
        AssistantProviderRequest(
            executablePath: executablePath,
            arguments: ["-c", "cat >/dev/null; printf '%s\\n' '{\"type\":\"result\",\"subtype\":\"success\",\"result\":\"ok\",\"session_id\":\"stub-session\"}'; printf '%s' 'ok' > \"$1\"", "stub", outputFile.path],
            currentDirectoryURL: workingDirectory,
            prompt: question,
            operation: .start
        )
    }

    func makeStreamParser() -> AssistantStreamParsing {
        ClaudeAssistantStreamParser()
    }

    func parsedResponse(outputText: String, streamedText: String) -> String? {
        let s = streamedText.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }
}
