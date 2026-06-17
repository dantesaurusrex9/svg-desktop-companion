import Foundation

enum AssistantConversationError: Error, Equatable {
    case alreadyRunning
    case assistantNotFound
    case launchFailed(String)
    case failed(Int32, String)
    case missingResponse
    case missingSession
    case timedOut
    case cancelled

    var userMessage: String {
        switch self {
        case .alreadyRunning:
            "Assistant is already thinking."
        case .assistantNotFound:
            "Could not find the assistant CLI. Install it or make sure it is available on PATH."
        case .launchFailed(let message):
            "Could not start assistant: \(message)"
        case .failed(_, let message):
            message.isEmpty ? "Assistant exited without an answer." : message
        case .missingResponse:
            "Assistant finished without an answer."
        case .missingSession:
            "Assistant started without a resumable conversation session."
        case .timedOut:
            "Assistant took too long to answer."
        case .cancelled:
            "Assistant request cancelled."
        }
    }
}

@MainActor
protocol AssistantConversationRunning: AnyObject {
    func run(
        question: String,
        session: AssistantSession?,
        streamUpdate: ((String) -> Void)?,
        completion: @escaping (Result<AssistantConversationResult, AssistantConversationError>) -> Void
    )
    func cancel()
}

@MainActor
final class AssistantConversationRunner: AssistantConversationRunning {
    private let providerResolver: () -> any AssistantProvider
    private let fileManager: FileManager
    private var process: Process?
    private var completion: ((Result<AssistantConversationResult, AssistantConversationError>) -> Void)?
    private var streamUpdate: ((String) -> Void)?
    private var streamParser: AssistantStreamParsing?
    private var latestStreamText = ""
    private var activeOperation: AssistantConversationOperation?
    private var activeSession: AssistantSession?
    private var activeProvider: (any AssistantProvider)?
    private var outputReadHandle: FileHandle?
    private var outputBuffer: AssistantProcessOutputBuffer?
    private var timeoutTimer: Timer?
    private var didCancel = false
    private var didTimeOut = false
    private let timeout: TimeInterval = 120

    /// Initializes the runner with a fixed concrete provider (used by tests and legacy call sites).
    init(
        provider: any AssistantProvider,
        fileManager: FileManager = .default
    ) {
        self.providerResolver = { provider }
        self.fileManager = fileManager
    }

    /// Initializes the runner resolving the provider from the registry on each `run()` call.
    init(
        providerResolver: @escaping () -> any AssistantProvider = { AssistantProviderRegistry.selectedProvider() },
        fileManager: FileManager = .default
    ) {
        self.providerResolver = providerResolver
        self.fileManager = fileManager
    }

    func run(
        question: String,
        session: AssistantSession?,
        streamUpdate: ((String) -> Void)? = nil,
        completion: @escaping (Result<AssistantConversationResult, AssistantConversationError>) -> Void
    ) {
        guard process == nil else {
            completion(.failure(.alreadyRunning))
            return
        }

        let provider = providerResolver()

        guard let executablePath = provider.executablePath() else {
            AppLogger.conversation.error("Assistant CLI executable not found provider_id=\(provider.id, privacy: .public)")
            completion(.failure(.assistantNotFound))
            return
        }

        do {
            let workspaceURL = try conversationWorkspaceURL(providerID: provider.id)
            let outputURL = fileManager.temporaryDirectory
                .appendingPathComponent("desktop-companion-\(provider.id)-\(UUID().uuidString).txt")
            let request = provider.makeRequest(
                executablePath: executablePath,
                question: question,
                session: session,
                workingDirectory: workspaceURL,
                outputFile: outputURL
            )

            let process = Process()
            process.executableURL = URL(fileURLWithPath: request.executablePath)
            process.arguments = request.arguments
            process.currentDirectoryURL = request.currentDirectoryURL
            process.environment = enrichedEnvironment()

            let inputPipe = Pipe()
            let outputPipe = Pipe()
            let errorPipe = Pipe()
            process.standardInput = inputPipe
            process.standardError = errorPipe
            process.standardOutput = outputPipe

            let startedAt = Date()
            let outputBuffer = AssistantProcessOutputBuffer()
            process.terminationHandler = { [weak self] terminatedProcess in
                let errorText = String(
                    data: errorPipe.fileHandleForReading.readDataToEndOfFile(),
                    encoding: .utf8
                ) ?? ""
                outputBuffer.append(outputPipe.fileHandleForReading.readDataToEndOfFile())
                let outputText = (try? String(contentsOf: outputURL, encoding: .utf8)) ?? ""
                try? FileManager.default.removeItem(at: outputURL)

                Task { @MainActor [weak self] in
                    self?.finish(
                        terminatedProcess,
                        outputText: outputText,
                        errorText: errorText,
                        startedAt: startedAt
                    )
                }
            }

            self.process = process
            self.completion = completion
            self.streamUpdate = streamUpdate
            streamParser = provider.makeStreamParser()
            latestStreamText = ""
            activeOperation = request.operation
            activeSession = session
            activeProvider = provider
            outputReadHandle = outputPipe.fileHandleForReading
            self.outputBuffer = outputBuffer
            didCancel = false
            didTimeOut = false
            outputPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard !data.isEmpty else {
                    return
                }

                outputBuffer.append(data)
                Task { @MainActor [weak self] in
                    self?.consumeBufferedStreamData()
                }
            }
            try process.run()
            timeoutTimer = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.timeOutCurrentProcess()
                }
            }

            let promptData = Data(request.prompt.utf8)
            DispatchQueue.global(qos: .userInitiated).async {
                inputPipe.fileHandleForWriting.write(promptData)
                inputPipe.fileHandleForWriting.closeFile()
            }
        } catch {
            self.process = nil
            self.completion = nil
            self.streamUpdate = nil
            self.streamParser = nil
            self.activeOperation = nil
            self.activeSession = nil
            self.activeProvider = nil
            outputReadHandle?.readabilityHandler = nil
            outputReadHandle = nil
            outputBuffer = nil
            let providerID = provider.id
            AppLogger.conversation.error("Assistant launch failed provider_id=\(providerID, privacy: .public) error=\(error.localizedDescription, privacy: .public)")
            completion(.failure(.launchFailed(error.localizedDescription)))
        }
    }

    func cancel() {
        guard let process else {
            return
        }

        timeoutTimer?.invalidate()
        timeoutTimer = nil
        outputReadHandle?.readabilityHandler = nil
        outputReadHandle = nil
        outputBuffer = nil
        streamParser = nil
        activeOperation = nil
        activeSession = nil
        activeProvider = nil
        self.process = nil
        let completion = completion
        self.completion = nil
        streamUpdate = nil

        process.terminate()
        completion?(.failure(.cancelled))
    }

    private func finish(
        _ terminatedProcess: Process,
        outputText: String,
        errorText: String,
        startedAt: Date
    ) {
        guard process === terminatedProcess else {
            return
        }

        timeoutTimer?.invalidate()
        timeoutTimer = nil
        outputReadHandle?.readabilityHandler = nil
        outputReadHandle = nil
        let parser = streamParser
        let operation = activeOperation ?? .start
        let priorSession = activeSession
        let provider = activeProvider ?? providerResolver()
        consumeBufferedStreamData()
        if let streamedText = parser?.finish(), !streamedText.isEmpty {
            latestStreamText = streamedText
            streamUpdate?(streamedText)
        }
        process = nil
        let completion = completion
        self.completion = nil
        streamUpdate = nil
        streamParser = nil
        activeOperation = nil
        activeSession = nil
        activeProvider = nil
        outputBuffer = nil

        let durationMs = Int(Date().timeIntervalSince(startedAt) * 1000)
        if didCancel {
            AppLogger.conversation.info("Assistant request cancelled provider_id=\(provider.id, privacy: .public) operation=\(operation.rawValue, privacy: .public) duration_ms=\(durationMs)")
            completion?(.failure(.cancelled))
            return
        }

        if didTimeOut {
            AppLogger.conversation.error("Assistant request timed out provider_id=\(provider.id, privacy: .public) operation=\(operation.rawValue, privacy: .public) duration_ms=\(durationMs)")
            completion?(.failure(.timedOut))
            return
        }

        guard terminatedProcess.terminationStatus == 0 else {
            AppLogger.conversation.error("Assistant request failed provider_id=\(provider.id, privacy: .public) operation=\(operation.rawValue, privacy: .public) status=\(terminatedProcess.terminationStatus) duration_ms=\(durationMs)")
            completion?(.failure(.failed(terminatedProcess.terminationStatus, sanitizedError(errorText))))
            return
        }

        let responseText = provider.parsedResponse(outputText: outputText, streamedText: latestStreamText)
        guard let response = responseText else {
            AppLogger.conversation.error("Assistant response file was empty provider_id=\(provider.id, privacy: .public) operation=\(operation.rawValue, privacy: .public) duration_ms=\(durationMs)")
            completion?(.failure(.missingResponse))
            return
        }

        let rawSessionID = parser?.sessionID ?? (operation == .resume ? priorSession?.rawSessionID : nil)
        guard let rawSessionID, !rawSessionID.isEmpty else {
            AppLogger.conversation.error("Assistant session missing provider_id=\(provider.id, privacy: .public) operation=\(operation.rawValue, privacy: .public) duration_ms=\(durationMs)")
            completion?(.failure(.missingSession))
            return
        }

        AppLogger.conversation.info("Assistant request succeeded provider_id=\(provider.id, privacy: .public) operation=\(operation.rawValue, privacy: .public) duration_ms=\(durationMs)")
        completion?(.success(AssistantConversationResult(
            answer: response,
            session: AssistantSession(providerID: provider.id, rawSessionID: rawSessionID)
        )))
    }

    private func consumeBufferedStreamData() {
        guard process != nil, !didCancel, !didTimeOut else {
            _ = outputBuffer?.drain()
            return
        }

        let data = outputBuffer?.drain() ?? Data()
        guard !data.isEmpty else {
            return
        }

        if let streamedText = streamParser?.consume(data), !streamedText.isEmpty {
            latestStreamText = streamedText
            streamUpdate?(streamedText)
        }
    }

    private func timeOutCurrentProcess() {
        guard let process else {
            return
        }

        didTimeOut = true
        process.terminate()
    }

    private func conversationWorkspaceURL(providerID: String) throws -> URL {
        let appSupport = try DesktopCompanionPaths.applicationSupportDirectory(
            fileManager: fileManager,
            create: true
        )
        let workspaceURL = appSupport
            .appendingPathComponent("AssistantConversation", isDirectory: true)
            .appendingPathComponent(providerID, isDirectory: true)

        try fileManager.createDirectory(at: workspaceURL, withIntermediateDirectories: true)
        return workspaceURL
    }

    private func sanitizedError(_ errorText: String) -> String {
        let trimmed = errorText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ""
        }

        return String(trimmed.prefix(600))
    }

    private func enrichedEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let inject = "/opt/homebrew/bin:/usr/local/bin:\(ProcessInfo.processInfo.environment["HOME"].map { "\($0)/.local/bin" } ?? "")"
        if let existing = env["PATH"] {
            env["PATH"] = "\(inject):\(existing)"
        } else {
            env["PATH"] = inject
        }

        return env
    }
}

private final class AssistantProcessOutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func append(_ newData: Data) {
        guard !newData.isEmpty else {
            return
        }

        lock.lock()
        data.append(newData)
        lock.unlock()
    }

    func drain() -> Data {
        lock.lock()
        defer {
            lock.unlock()
        }

        let drainedData = data
        data.removeAll()
        return drainedData
    }
}
