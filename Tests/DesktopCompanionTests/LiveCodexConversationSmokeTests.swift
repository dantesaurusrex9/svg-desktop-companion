import Foundation
import Testing
@testable import DesktopCompanion

struct LiveCodexConversationSmokeTests {
    @MainActor
    @Test
    func testLiveCodexStartAndResumeConversation() async throws {
        guard ProcessInfo.processInfo.environment["DESKTOP_COMPANION_LIVE_CODEX_TEST"] == "1" else {
            return
        }

        let provider = CodexAssistantProvider()
        _ = try #require(provider.executablePath())
        let runner = AssistantConversationRunner(provider: provider)

        let start = try await runLiveCodex(
            runner: runner,
            question: "Reply with exactly: desktop-live-start",
            session: nil
        )
        #expect(start.answer == "desktop-live-start")
        #expect(!start.session.rawSessionID.isEmpty)

        let resume = try await runLiveCodex(
            runner: runner,
            question: "Reply with exactly: desktop-live-resume",
            session: start.session
        )
        #expect(resume.answer == "desktop-live-resume")
        #expect(resume.session == start.session)
    }

    @MainActor
    private func runLiveCodex(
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
