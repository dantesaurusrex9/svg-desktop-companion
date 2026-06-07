import Foundation
import Testing
@testable import DesktopCompanion

struct AssistantConversationRunnerTests {
    @MainActor
    @Test
    func testRunnerConsumesStdoutSessionBeforeFinishing() async throws {
        let runner = AssistantConversationRunner(provider: ShellAssistantProvider())

        let result = try await runAssistant(runner, question: "stdout-session").get()

        #expect(result == AssistantConversationResult(
            answer: "stdout-drain-answer",
            session: AssistantSession(providerID: "test-shell", rawSessionID: "stdout-session-id")
        ))
    }

    @MainActor
    @Test
    func testRunnerAllowsImmediateRetryAfterCancel() async throws {
        let runner = AssistantConversationRunner(provider: ShellAssistantProvider())
        var cancelledResult: Result<AssistantConversationResult, AssistantConversationError>?

        runner.run(question: "slow", session: nil, streamUpdate: nil) { result in
            cancelledResult = result
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        runner.cancel()

        if case .failure(.cancelled)? = cancelledResult {
        } else {
            Issue.record("Expected cancelled result before retry")
        }

        let retryResult = try await runAssistant(runner, question: "retry").get()
        #expect(retryResult == AssistantConversationResult(
            answer: "retry-answer",
            session: AssistantSession(providerID: "test-shell", rawSessionID: "retry-session-id")
        ))
    }

    @MainActor
    private func runAssistant(
        _ runner: AssistantConversationRunner,
        question: String,
        session: AssistantSession? = nil
    ) async -> Result<AssistantConversationResult, AssistantConversationError> {
        await withCheckedContinuation { continuation in
            runner.run(question: question, session: session, streamUpdate: nil) { result in
                continuation.resume(returning: result)
            }
        }
    }
}

private struct ShellAssistantProvider: AssistantProvider {
    let id = "test-shell"
    let displayName = "Test Shell"

    func executablePath() -> String? {
        "/bin/sh"
    }

    func makeRequest(
        executablePath: String,
        question: String,
        session: AssistantSession?,
        workingDirectory: URL,
        outputFile: URL
    ) -> AssistantProviderRequest {
        AssistantProviderRequest(
            executablePath: executablePath,
            arguments: ["-c", script(for: question), "desktop-companion-test-shell", outputFile.path],
            currentDirectoryURL: workingDirectory,
            prompt: question,
            operation: session == nil ? .start : .resume
        )
    }

    func makeStreamParser() -> AssistantStreamParsing {
        CodexAssistantStreamParser()
    }

    func parsedResponse(outputText: String, streamedText: String) -> String? {
        let trimmed = outputText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func script(for question: String) -> String {
        switch question {
        case "slow":
            """
            cat >/dev/null
            sleep 5
            """
        case "retry":
            """
            cat >/dev/null
            printf '%s\\n' '{"type":"thread.started","thread_id":"retry-session-id"}'
            printf '%s' 'retry-answer' > "$1"
            """
        default:
            """
            cat >/dev/null
            printf '%s\\n' '{"type":"thread.started","thread_id":"stdout-session-id"}'
            printf '%s' 'stdout-drain-answer' > "$1"
            """
        }
    }
}
