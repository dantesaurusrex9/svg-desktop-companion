import Foundation
import Testing
@testable import DesktopCompanion

struct LiveClaudeConversationSmokeTests {
    @MainActor
    @Test
    func testLiveClaudeStartAndResumeConversation() async throws {
        guard ProcessInfo.processInfo.environment["DESKTOP_COMPANION_LIVE_CLAUDE_TEST"] == "1" else {
            return
        }

        let provider = ClaudeAssistantProvider()
        _ = try #require(provider.executablePath(), "claude CLI not found — set DESKTOP_COMPANION_LIVE_CLAUDE_TEST=1 only when claude is available")
        let runner = AssistantConversationRunner(provider: provider)

        let start = try await runLiveClaude(
            runner: runner,
            question: "Reply with exactly: desktop-live-start",
            session: nil
        )
        #expect(!start.answer.isEmpty)
        #expect(!start.session.rawSessionID.isEmpty)
        #expect(start.session.providerID == "claude")

        let resume = try await runLiveClaude(
            runner: runner,
            question: "Reply with exactly: desktop-live-resume",
            session: start.session
        )
        #expect(!resume.answer.isEmpty)
        #expect(resume.session.providerID == "claude")
    }

    @MainActor
    private func runLiveClaude(
        runner: AssistantConversationRunner,
        question: String,
        session: AssistantSession?
    ) async throws -> AssistantConversationResult {
        try await withCheckedThrowingContinuation { continuation in
            runner.run(question: question, session: session, streamUpdate: nil) { result in
                continuation.resume(with: result)
            }
        }
    }
}
