import Foundation

struct AssistantConversationTurn: Equatable {
    let question: String
    let answer: String
}

struct AssistantSession: Equatable {
    let providerID: String
    let rawSessionID: String
}

struct AssistantConversationResult: Equatable {
    let answer: String
    let session: AssistantSession
}

enum AssistantConversationOperation: String {
    case start
    case resume
}

struct AssistantProviderRequest {
    let executablePath: String
    let arguments: [String]
    let currentDirectoryURL: URL
    let prompt: String
    let operation: AssistantConversationOperation
}

protocol AssistantStreamParsing: AnyObject {
    var streamedText: String { get }
    var sessionID: String? { get }

    func consume(_ data: Data) -> String?
    func finish() -> String?
}

protocol AssistantProvider {
    var id: String { get }
    var displayName: String { get }

    func executablePath() -> String?
    func makeRequest(
        executablePath: String,
        question: String,
        session: AssistantSession?,
        workingDirectory: URL,
        outputFile: URL
    ) -> AssistantProviderRequest
    func makeStreamParser() -> AssistantStreamParsing
    func parsedResponse(outputText: String, streamedText: String) -> String?
}

enum AssistantProviderRegistry {
    static func defaultProvider() -> any AssistantProvider {
        CodexAssistantProvider()
    }
}

struct CodexAssistantProvider: AssistantProvider {
    let id = "codex"
    let displayName = "Codex"

    private let locator: CodexExecutableLocator

    init(locator: CodexExecutableLocator = CodexExecutableLocator()) {
        self.locator = locator
    }

    func executablePath() -> String? {
        locator.locate()
    }

    func makeRequest(
        executablePath: String,
        question: String,
        session: AssistantSession?,
        workingDirectory: URL,
        outputFile: URL
    ) -> AssistantProviderRequest {
        if let session, session.providerID == id, !session.rawSessionID.isEmpty {
            return AssistantProviderRequest(
                executablePath: executablePath,
                arguments: resumeArguments(sessionID: session.rawSessionID, outputFile: outputFile.path),
                currentDirectoryURL: workingDirectory,
                prompt: question,
                operation: .resume
            )
        }

        return AssistantProviderRequest(
            executablePath: executablePath,
            arguments: startArguments(workingDirectory: workingDirectory.path, outputFile: outputFile.path),
            currentDirectoryURL: workingDirectory,
            prompt: initialPrompt(question: question),
            operation: .start
        )
    }

    func makeStreamParser() -> AssistantStreamParsing {
        CodexAssistantStreamParser()
    }

    func parsedResponse(outputText: String, streamedText: String) -> String? {
        parsedResponse(from: outputText) ?? parsedResponse(from: streamedText)
    }

    func startArguments(workingDirectory: String, outputFile: String) -> [String] {
        [
            "exec",
            "--skip-git-repo-check",
            "--sandbox", "read-only",
            "--cd", workingDirectory,
            "--output-last-message", outputFile,
            "--color", "never",
            "--json",
            "-"
        ]
    }

    func resumeArguments(sessionID: String, outputFile: String) -> [String] {
        [
            "exec",
            "resume",
            "--skip-git-repo-check",
            "--output-last-message", outputFile,
            "--json",
            sessionID,
            "-"
        ]
    }

    func initialPrompt(question: String) -> String {
        [
            "You are answering from a small transparent macOS desktop companion overlay.",
            "Answer the user's general question directly and concisely.",
            "Do not inspect, modify, or rely on local files.",
            """
            User: \(question)
            Assistant:
            """
        ].joined(separator: "\n\n")
    }

    func parsedResponse(from contents: String) -> String? {
        let trimmed = contents.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

final class CodexAssistantStreamParser: AssistantStreamParsing {
    private var lineBuffer = Data()
    private(set) var streamedText = ""
    private(set) var sessionID: String?

    func consume(_ data: Data) -> String? {
        guard !data.isEmpty else {
            return nil
        }

        lineBuffer.append(data)
        var didUpdate = false
        while let newlineIndex = lineBuffer.firstIndex(of: 0x0A) {
            let lineData = Data(lineBuffer[..<newlineIndex])
            lineBuffer.removeSubrange(...newlineIndex)
            didUpdate = processLine(lineData) || didUpdate
        }

        return didUpdate ? streamedText : nil
    }

    func finish() -> String? {
        let lineData = lineBuffer
        lineBuffer.removeAll()
        return processLine(lineData) ? streamedText : nil
    }

    private func processLine(_ data: Data) -> Bool {
        guard let line = String(data: data, encoding: .utf8) else {
            return false
        }

        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }

        guard let data = trimmed.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            return false
        }

        if let sessionID = Self.sessionID(in: json), !sessionID.isEmpty {
            self.sessionID = sessionID
        }

        if let delta = Self.outputTextDelta(in: json), !delta.isEmpty {
            streamedText += delta
            return true
        }

        if let text = Self.assistantTextEvent(in: json),
           !text.isEmpty,
           text != streamedText {
            streamedText = text
            return true
        }

        return false
    }

    private static func sessionID(in json: Any) -> String? {
        guard let dictionary = json as? [String: Any] else {
            return nil
        }

        switch eventType(in: dictionary) {
        case "thread.started":
            return dictionary["thread_id"] as? String
        case "session_meta":
            guard let payload = dictionary["payload"] as? [String: Any] else {
                return nil
            }
            return payload["id"] as? String
        default:
            return nil
        }
    }

    private static func outputTextDelta(in json: Any) -> String? {
        if let dictionary = json as? [String: Any],
           eventType(in: dictionary) == "response.output_text.delta",
           let delta = dictionary["delta"] as? String {
            return delta
        }

        return nil
    }

    private static func assistantTextEvent(in json: Any) -> String? {
        guard let dictionary = json as? [String: Any],
              let type = eventType(in: dictionary) else {
            return nil
        }

        switch type {
        case "response.output_text.done":
            return dictionary["text"] as? String
        case "item.completed", "response_item", "response.output_item.done", "response.completed", "response.done":
            return assistantText(in: dictionary)
        default:
            return nil
        }
    }

    private static func assistantText(in json: Any) -> String? {
        guard let dictionary = json as? [String: Any] else {
            if let values = json as? [Any] {
                return values.compactMap(assistantText(in:)).joinedNonEmpty()
            }
            return nil
        }

        if dictionary["role"] as? String == "assistant" {
            return textContent(in: dictionary["content"]) ?? dictionary["text"] as? String
        }

        if dictionary["type"] as? String == "agent_message" {
            return dictionary["text"] as? String
        }

        if let type = dictionary["type"] as? String,
           type.localizedCaseInsensitiveContains("output_text"),
           let text = dictionary["text"] as? String {
            return text
        }

        for value in dictionary.values {
            if let text = assistantText(in: value), !text.isEmpty {
                return text
            }
        }

        return nil
    }

    private static func eventType(in dictionary: [String: Any]) -> String? {
        (dictionary["type"] as? String)?.lowercased()
    }

    private static func textContent(in value: Any?) -> String? {
        if let text = value as? String {
            return text
        }

        if let values = value as? [Any] {
            return values.compactMap { nestedValue in
                if let dictionary = nestedValue as? [String: Any] {
                    return dictionary["text"] as? String
                }
                return textContent(in: nestedValue)
            }.joinedNonEmpty()
        }

        if let dictionary = value as? [String: Any] {
            return dictionary["text"] as? String ?? textContent(in: dictionary["content"])
        }

        return nil
    }
}

private extension Array where Element == String {
    func joinedNonEmpty() -> String? {
        let value = joined()
        return value.isEmpty ? nil : value
    }
}
