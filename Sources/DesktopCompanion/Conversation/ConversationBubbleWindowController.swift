import AppKit
import QuartzCore

extension Notification.Name {
    static let conversationPreferencesChanged = Notification.Name("desktopCompanion.conversationPreferencesChanged")
}

final class ConversationBubbleWindowController: NSWindowController, NSWindowDelegate {
    private let runner: AssistantConversationRunning
    private let rootView = NSView()
    private let hoverView = NSView()
    private let bubbleView = ConversationBubbleBodyView()
    private let scrollView = NSScrollView()
    private let transcriptView = ConversationTranscriptView()
    private let inputField = ConversationInputTextField()
    private lazy var inputContainerView = ConversationInputContainerView(inputField: inputField)
    private let sendStopButton = NSButton()
    private let providerHintLabel = NSTextField()
    private let newConversationButton = NSButton()
    private let closeButton = NSButton()
    private let dragHandleView = ConversationDragHandleView()
    private let resizeGripView = ConversationResizeGripView()
    private let package: CompanionPackage?
    private let bubblePlacement: CompanionBubblePlacement
    private var theme: ConversationTheme
    private var preferredBodySize: NSSize?
    private var bodyOffset: NSPoint?
    private var themeConstraints: [NSLayoutConstraint] = []
    private var lastAnchor: NSPoint?
    private var lastCompanionFrame: NSRect?
    private var currentLayout: ConversationBubbleLayoutResult?
    private var moveStartScreenPoint: NSPoint?
    private var moveStartBodyOffset: NSPoint?
    private var resizeStartScreenPoint: NSPoint?
    private var resizeStartBodySize: NSSize?
    private var resizeStartBodyFrame: NSRect?
    private var history: [AssistantConversationTurn] = []
    private var activeSession: AssistantSession?
    private var pendingQuestion: String?
    private var streamingAnswer: String?
    private var typewriterTarget: String?
    private var typewriterTimer: Timer?
    private var isRunning = false
    private var requestGeneration = 0
    private var preferencesObserver: Any?
    private let hoverAnimationKey = "desktopCompanionConversationHover"
    var onBodySizeChanged: ((NSSize) -> Void)?
    var onBodyOffsetChanged: ((NSPoint?) -> Void)?
    var onRunningStateChanged: ((Bool) -> Void)?
    var onConversationOutcome: ((Bool) -> Void)?

    init(
        package: CompanionPackage? = CompanionPackageLoader.selectedPackage(),
        bubblePlacement: CompanionBubblePlacement = .automatic,
        preferredBodySize: NSSize? = nil,
        bodyOffset: NSPoint? = nil,
        runner: AssistantConversationRunning = AssistantConversationRunner()
    ) {
        self.package = package
        self.bubblePlacement = bubblePlacement
        self.preferredBodySize = preferredBodySize
        self.bodyOffset = bodyOffset
        self.runner = runner
        self.theme = ConversationThemeLoader.selectedTheme(package: package)

        let panel = ConversationBubblePanel(
            contentRect: NSRect(
                origin: .zero,
                size: NSSize(width: theme.metrics.width, height: theme.metrics.minHeight)
            ),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.canJoinAllSpaces, .transient]

        super.init(window: panel)

        panel.delegate = self
        applyTextScaleFromDefaults()
        setupViews()
    }

    required init?(coder: NSCoder) {
        nil
    }

    func show(anchoredAt mouthScreenPoint: NSPoint, companionFrame: NSRect, level: NSWindow.Level) {
        guard let window else {
            return
        }

        setCompanionLevel(level)
        lastAnchor = mouthScreenPoint
        lastCompanionFrame = companionFrame
        applyLayout(companionFrame: companionFrame)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        startHoverAnimation()
        focusInputField()
        updateProviderHint()
        registerPreferencesObserverIfNeeded()
    }

    func move(anchoredAt mouthScreenPoint: NSPoint, companionFrame: NSRect) {
        lastAnchor = mouthScreenPoint
        lastCompanionFrame = companionFrame
        guard let window, window.isVisible else {
            return
        }

        applyLayout(companionFrame: companionFrame)
        window.orderFrontRegardless()
    }

    func closeBubble() {
        stopTypewriter()
        runner.cancel()
        setRunning(false)
        stopHoverAnimation()
        window?.orderOut(nil)
    }

    func setCompanionLevel(_ companionLevel: NSWindow.Level) {
        guard let window else {
            return
        }

        window.level = Self.bubbleLevel(for: companionLevel)
        if window.isVisible {
            window.orderFrontRegardless()
        }
    }

    func reloadTheme() {
        theme = ConversationThemeLoader.selectedTheme(package: package)
        applyTheme()
    }

    func selectTheme(id themeID: String) {
        ConversationThemeLoader.saveSelectedThemeID(themeID, package: package)
        reloadTheme()
    }

    var selectedThemeID: String {
        theme.id
    }

    var availableThemes: [ConversationThemeSummary] {
        ConversationThemeLoader.availableThemeSummaries(package: package)
    }

    var conversationTextStyle: ConversationTranscriptStyle {
        transcriptView.textStyle
    }

    func updateConversationTextStyle(_ style: ConversationTranscriptStyle) {
        transcriptView.updateTextStyle(style)
        applyLayout()
        scrollTranscriptToBottom()
    }

    func windowWillClose(_ notification: Notification) {
        stopTypewriter()
        runner.cancel()
        setRunning(false)
        stopHoverAnimation()
        if let obs = preferencesObserver {
            NotificationCenter.default.removeObserver(obs)
            preferencesObserver = nil
        }
    }

    static func frame(
        anchoredAt mouthScreenPoint: NSPoint,
        theme: ConversationTheme,
        companionFrame: NSRect,
        visibleFrame: NSRect? = nil
    ) -> NSRect {
        let frameToUse = visibleFrame ?? NSScreen.screens
            .first(where: { $0.visibleFrame.contains(mouthScreenPoint) })?
            .visibleFrame ?? NSScreen.main?.visibleFrame

        guard let frameToUse else {
            return NSRect(
                x: mouthScreenPoint.x - theme.metrics.tailAnchor.x,
                y: mouthScreenPoint.y - theme.metrics.tailAnchor.y,
                width: theme.metrics.width,
                height: theme.metrics.minHeight
            )
        }

        return ConversationBubbleLayout.layout(
            metrics: theme.metrics,
            transcriptHeight: 1,
            anchoredAt: mouthScreenPoint,
            companionFrame: companionFrame,
            visibleFrame: frameToUse
        ).frame
    }

    private func setupViews() {
        guard let window else {
            return
        }

        hoverView.translatesAutoresizingMaskIntoConstraints = false
        bubbleView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        transcriptView.translatesAutoresizingMaskIntoConstraints = true
        inputContainerView.translatesAutoresizingMaskIntoConstraints = false
        inputField.translatesAutoresizingMaskIntoConstraints = false
        newConversationButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        dragHandleView.translatesAutoresizingMaskIntoConstraints = false
        resizeGripView.translatesAutoresizingMaskIntoConstraints = false

        rootView.wantsLayer = true
        rootView.layer?.backgroundColor = NSColor.clear.cgColor
        hoverView.wantsLayer = true
        hoverView.layer?.backgroundColor = NSColor.clear.cgColor
        bubbleView.wantsLayer = true
        bubbleView.layer?.backgroundColor = NSColor.clear.cgColor
        bubbleView.layer?.borderColor = NSColor.clear.cgColor
        bubbleView.layer?.borderWidth = 0
        bubbleView.layer?.cornerRadius = 0
        bubbleView.layer?.masksToBounds = true
        transcriptView.items = ConversationTranscriptViewModel(
            history: [],
            pendingQuestion: nil,
            streamingAnswer: nil,
            status: nil
        ).items

        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.documentView = transcriptView

        inputContainerView.wantsLayer = true
        inputContainerView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.24).cgColor
        inputContainerView.layer?.borderColor = NSColor.white.withAlphaComponent(0.24).cgColor
        inputContainerView.layer?.borderWidth = 1
        inputContainerView.layer?.cornerRadius = 19

        inputField.font = NSFont.systemFont(ofSize: 15)
        inputField.placeholderAttributedString = NSAttributedString(
            string: "Ask anything",
            attributes: [
                .foregroundColor: NSColor.white.withAlphaComponent(0.68),
                .font: NSFont.systemFont(ofSize: 15)
            ]
        )
        inputField.textColor = NSColor.white.withAlphaComponent(0.94)
        inputField.isBezeled = false
        inputField.isBordered = false
        inputField.drawsBackground = false
        inputField.focusRingType = .none
        inputField.target = self
        inputField.action = #selector(submitRequested)
        inputField.cell?.wraps = false
        inputField.cell?.isScrollable = true

        sendStopButton.translatesAutoresizingMaskIntoConstraints = false
        sendStopButton.isBordered = false
        sendStopButton.image = NSImage(
            systemSymbolName: "arrow.up.circle.fill",
            accessibilityDescription: "Send"
        )
        sendStopButton.imageScaling = .scaleProportionallyUpOrDown
        sendStopButton.contentTintColor = AppTheme.accent
        sendStopButton.target = self
        sendStopButton.action = #selector(sendStopRequested)

        providerHintLabel.translatesAutoresizingMaskIntoConstraints = false
        providerHintLabel.isEditable = false
        providerHintLabel.isBezeled = false
        providerHintLabel.isBordered = false
        providerHintLabel.drawsBackground = false
        providerHintLabel.font = NSFont.systemFont(ofSize: 10)
        providerHintLabel.textColor = NSColor.white.withAlphaComponent(0.45)
        providerHintLabel.alignment = .left

        newConversationButton.isBordered = false
        newConversationButton.image = NSImage(
            systemSymbolName: "arrow.clockwise.circle.fill",
            accessibilityDescription: "New conversation"
        )
        newConversationButton.imageScaling = .scaleProportionallyUpOrDown
        newConversationButton.contentTintColor = NSColor.white.withAlphaComponent(0.62)
        newConversationButton.toolTip = "New conversation"
        newConversationButton.target = self
        newConversationButton.action = #selector(newConversationRequested)

        closeButton.isBordered = false
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")
        closeButton.imageScaling = .scaleProportionallyUpOrDown
        closeButton.contentTintColor = NSColor.white.withAlphaComponent(0.62)
        closeButton.toolTip = "Close"
        closeButton.target = self
        closeButton.action = #selector(closeRequested)

        dragHandleView.onMoveBegan = { [weak self] point in
            self?.beginMove(at: point)
        }
        dragHandleView.onMoveChanged = { [weak self] point in
            self?.move(to: point)
        }
        dragHandleView.onMoveEnded = { [weak self] in
            self?.finishMove()
        }
        resizeGripView.onResizeBegan = { [weak self] point in
            self?.beginResize(at: point)
        }
        resizeGripView.onResizeChanged = { [weak self] point in
            self?.resize(to: point)
        }
        resizeGripView.onResizeEnded = { [weak self] in
            self?.finishResize()
        }
        bubbleView.onMoveBegan = { [weak self] point in
            self?.beginMove(at: point)
        }
        bubbleView.onMoveChanged = { [weak self] point in
            self?.move(to: point)
        }
        bubbleView.onMoveEnded = { [weak self] in
            self?.finishMove()
        }

        rootView.addSubview(hoverView)
        hoverView.addSubview(bubbleView)
        bubbleView.addSubview(scrollView)
        bubbleView.addSubview(inputContainerView)
        inputContainerView.addSubview(inputField)
        inputContainerView.addSubview(sendStopButton)
        bubbleView.addSubview(providerHintLabel)
        bubbleView.addSubview(dragHandleView)
        bubbleView.addSubview(newConversationButton)
        bubbleView.addSubview(closeButton)
        bubbleView.addSubview(resizeGripView)
        window.contentView = rootView

        NSLayoutConstraint.activate([
            hoverView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            hoverView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            hoverView.topAnchor.constraint(equalTo: rootView.topAnchor),
            hoverView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),

            closeButton.topAnchor.constraint(equalTo: bubbleView.topAnchor, constant: 20),
            closeButton.trailingAnchor.constraint(equalTo: bubbleView.trailingAnchor, constant: -28),
            closeButton.widthAnchor.constraint(equalToConstant: 22),
            closeButton.heightAnchor.constraint(equalToConstant: 22),

            newConversationButton.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
            newConversationButton.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -8),
            newConversationButton.widthAnchor.constraint(equalToConstant: 22),
            newConversationButton.heightAnchor.constraint(equalToConstant: 22),

            dragHandleView.centerXAnchor.constraint(equalTo: bubbleView.centerXAnchor),
            dragHandleView.topAnchor.constraint(equalTo: bubbleView.topAnchor, constant: 6),
            dragHandleView.widthAnchor.constraint(equalToConstant: 116),
            dragHandleView.heightAnchor.constraint(equalToConstant: 28),

            resizeGripView.trailingAnchor.constraint(equalTo: bubbleView.trailingAnchor, constant: -6),
            resizeGripView.bottomAnchor.constraint(equalTo: bubbleView.bottomAnchor, constant: -4),
            resizeGripView.widthAnchor.constraint(equalToConstant: 44),
            resizeGripView.heightAnchor.constraint(equalToConstant: 44),

            sendStopButton.trailingAnchor.constraint(equalTo: inputContainerView.trailingAnchor, constant: -8),
            sendStopButton.centerYAnchor.constraint(equalTo: inputContainerView.centerYAnchor),
            sendStopButton.widthAnchor.constraint(equalToConstant: 26),
            sendStopButton.heightAnchor.constraint(equalToConstant: 26),

            inputField.leadingAnchor.constraint(equalTo: inputContainerView.leadingAnchor, constant: 14),
            inputField.trailingAnchor.constraint(equalTo: sendStopButton.leadingAnchor, constant: -6),
            inputField.centerYAnchor.constraint(equalTo: inputContainerView.centerYAnchor),
            inputField.heightAnchor.constraint(equalToConstant: 22)
        ])

        applyTheme()
    }

    @objc private func submitRequested() {
        let question = inputField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isRunning else {
            return
        }

        pendingQuestion = question
        streamingAnswer = nil
        stopTypewriter()
        typewriterTarget = nil
        setRunning(true)
        updateSendStopButton()
        inputField.stringValue = ""
        inputField.isEnabled = false
        renderTranscript(status: "Thinking...")

        requestGeneration += 1
        let generation = requestGeneration
        let session = activeSession
        runner.run(question: question, session: session) { [weak self] streamedText in
            guard let self else {
                return
            }
            guard self.requestGeneration == generation else {
                return
            }

            self.typewriterTarget = streamedText
            self.startTypewriterIfNeeded()
        } completion: { [weak self] result in
            guard let self else {
                return
            }
            guard self.requestGeneration == generation else {
                return
            }

            self.setRunning(false)
            self.updateSendStopButton()
            self.inputField.isEnabled = true
            self.focusInputField()
            self.updateProviderHint()

            switch result {
            case .success(let completionResult):
                let previousProviderID = self.activeSession?.providerID
                self.activeSession = completionResult.session
                if let pendingQuestion = self.pendingQuestion {
                    self.history.append(AssistantConversationTurn(question: pendingQuestion, answer: completionResult.answer))
                }
                self.pendingQuestion = nil
                // Snap typewriter to final answer
                self.typewriterTarget = completionResult.answer
                self.finishTypewriter(answer: completionResult.answer)
                self.renderTranscript()
                if let prev = previousProviderID, prev != completionResult.session.providerID {
                    let name = AssistantProviderRegistry.allProviders()
                        .first(where: { $0.id == completionResult.session.providerID })?
                        .displayName ?? completionResult.session.providerID
                    self.renderTranscript(status: "Switched to \(name) — new session.")
                }
                self.onConversationOutcome?(true)
            case .failure(let error):
                self.streamingAnswer = nil
                self.typewriterTarget = nil
                self.stopTypewriter()
                if error == .cancelled {
                    self.renderTranscript(status: "Stopped.")
                } else {
                    self.renderTranscript(status: error.userMessage)
                    self.onConversationOutcome?(false)
                }
            }
        }
    }

    @objc private func sendStopRequested() {
        if isRunning {
            requestGeneration += 1
            runner.cancel()
            stopTypewriter()
            streamingAnswer = nil
            typewriterTarget = nil
            setRunning(false)
            updateSendStopButton()
            inputField.isEnabled = true
            focusInputField()
            renderTranscript(status: "Stopped.")
        } else {
            submitRequested()
        }
    }

    @objc private func newConversationRequested() {
        requestGeneration += 1
        stopTypewriter()
        runner.cancel()
        history.removeAll()
        activeSession = nil
        pendingQuestion = nil
        streamingAnswer = nil
        typewriterTarget = nil
        inputField.stringValue = ""
        inputField.isEnabled = true
        setRunning(false)
        updateSendStopButton()
        renderTranscript()
        focusInputField()
        updateProviderHint()
    }

    private func setRunning(_ isRunning: Bool) {
        guard self.isRunning != isRunning else {
            return
        }

        self.isRunning = isRunning
        onRunningStateChanged?(isRunning)
    }

    private func focusInputField() {
        guard inputField.isEnabled else {
            return
        }

        window?.makeFirstResponder(inputField)
    }

    @objc private func closeRequested() {
        closeBubble()
    }

    private func renderTranscript(status: String? = nil) {
        let model = ConversationTranscriptViewModel(
            history: history,
            pendingQuestion: pendingQuestion,
            streamingAnswer: streamingAnswer,
            status: status
        )
        transcriptView.items = model.items
        applyLayout()
        scrollTranscriptToBottom()
    }

    static func bubbleLevel(for companionLevel: NSWindow.Level) -> NSWindow.Level {
        NSWindow.Level(rawValue: max(companionLevel.rawValue, NSWindow.Level.floating.rawValue) + 1)
    }

    nonisolated static func bodyOffsetForBottomRightResize(
        startBodyFrame: NSRect,
        automaticBodyFrame: NSRect
    ) -> NSPoint {
        NSPoint(
            x: startBodyFrame.minX - automaticBodyFrame.minX,
            y: startBodyFrame.maxY - automaticBodyFrame.height - automaticBodyFrame.minY
        )
    }

    private func applyTheme() {
        applyLayout()
    }

    private func applyLayout(companionFrame: NSRect? = nil) {
        let anchor = lastAnchor ?? NSPoint(x: theme.metrics.tailAnchor.x, y: theme.metrics.tailAnchor.y)
        let companionFrame = companionFrame ?? lastCompanionFrame ?? NSRect(
            x: anchor.x - 1,
            y: anchor.y - 1,
            width: 2,
            height: 2
        )
        let visibleFrame = visibleFrame(containing: anchor)
        let transcriptHeight = measuredTranscriptHeight(
            width: ConversationBubbleLayout.contentWidth(
                metrics: theme.metrics,
                visibleFrame: visibleFrame,
                preferredBodySize: preferredBodySize
            )
        )
        let layout = ConversationBubbleLayout.layout(
            metrics: theme.metrics,
            transcriptHeight: transcriptHeight,
            anchoredAt: anchor,
            companionFrame: companionFrame,
            visibleFrame: visibleFrame,
            placement: bubblePlacement,
            preferredBodySize: preferredBodySize,
            bodyOffset: bodyOffset
        )
        currentLayout = layout
        bodyOffset = normalizedOffset(layout.bodyOffset)

        scrollView.hasVerticalScroller = layout.isTranscriptScrollable
        inputContainerView.layer?.cornerRadius = layout.inputRect.height / 2
        transcriptView.frame = NSRect(
            origin: .zero,
            size: NSSize(
                width: layout.transcriptRect.width,
                height: max(layout.transcriptRect.height, transcriptHeight)
            )
        )
        transcriptView.needsLayout = true

        NSLayoutConstraint.deactivate(themeConstraints)
        themeConstraints = [
            bubbleView.leadingAnchor.constraint(equalTo: hoverView.leadingAnchor, constant: layout.bodyRect.minX),
            bubbleView.topAnchor.constraint(equalTo: hoverView.topAnchor, constant: layout.bodyRect.minY),
            bubbleView.widthAnchor.constraint(equalToConstant: layout.bodyRect.width),
            bubbleView.heightAnchor.constraint(equalToConstant: layout.bodyRect.height),

            scrollView.leadingAnchor.constraint(
                equalTo: bubbleView.leadingAnchor,
                constant: layout.transcriptRect.minX - layout.bodyRect.minX
            ),
            scrollView.topAnchor.constraint(
                equalTo: bubbleView.topAnchor,
                constant: layout.transcriptRect.minY - layout.bodyRect.minY
            ),
            scrollView.widthAnchor.constraint(equalToConstant: layout.transcriptRect.width),
            scrollView.heightAnchor.constraint(equalToConstant: layout.transcriptRect.height),

            inputContainerView.leadingAnchor.constraint(
                equalTo: bubbleView.leadingAnchor,
                constant: layout.inputRect.minX - layout.bodyRect.minX
            ),
            inputContainerView.topAnchor.constraint(
                equalTo: bubbleView.topAnchor,
                constant: layout.inputRect.minY - layout.bodyRect.minY
            ),
            inputContainerView.widthAnchor.constraint(equalToConstant: layout.inputRect.width),
            inputContainerView.heightAnchor.constraint(equalToConstant: layout.inputRect.height),

            providerHintLabel.leadingAnchor.constraint(
                equalTo: bubbleView.leadingAnchor,
                constant: layout.inputRect.minX - layout.bodyRect.minX
            ),
            providerHintLabel.topAnchor.constraint(equalTo: inputContainerView.bottomAnchor, constant: 3),
            providerHintLabel.widthAnchor.constraint(equalToConstant: layout.inputRect.width),
            providerHintLabel.heightAnchor.constraint(equalToConstant: 13)
        ]
        NSLayoutConstraint.activate(themeConstraints)

        providerHintLabel.isHidden = !conversationProviderHintShouldBeVisible(
            bodyMaxY: layout.bodyRect.maxY,
            inputMaxY: layout.inputRect.maxY
        )

        guard let window else {
            return
        }

        if window.frame != layout.frame {
            window.setFrame(layout.frame, display: true)
        }
    }

    private func measuredTranscriptHeight(width: CGFloat) -> CGFloat {
        transcriptView.measuredHeight(width: width)
    }

    private func scrollTranscriptToBottom() {
        let visibleHeight = scrollView.contentView.bounds.height
        let nextY = max(transcriptView.frame.height - visibleHeight, 0)
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: nextY))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func visibleFrame(containing point: NSPoint) -> NSRect {
        NSScreen.screens
            .first(where: { $0.visibleFrame.contains(point) })?
            .visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func beginResize(at screenPoint: NSPoint) {
        guard let layout = currentLayout else {
            return
        }

        let bodyScreenRect = bodyScreenRect(from: layout)
        resizeStartScreenPoint = screenPoint
        resizeStartBodySize = layout.size
        resizeStartBodyFrame = bodyScreenRect
    }

    private func beginMove(at screenPoint: NSPoint) {
        moveStartScreenPoint = screenPoint
        moveStartBodyOffset = bodyOffset ?? .zero
    }

    private func move(to screenPoint: NSPoint) {
        guard let moveStartScreenPoint,
              let moveStartBodyOffset else {
            return
        }

        let delta = NSPoint(
            x: screenPoint.x - moveStartScreenPoint.x,
            y: screenPoint.y - moveStartScreenPoint.y
        )
        bodyOffset = NSPoint(
            x: moveStartBodyOffset.x + delta.x,
            y: moveStartBodyOffset.y + delta.y
        )
        applyLayout()
    }

    private func finishMove() {
        defer {
            moveStartScreenPoint = nil
            moveStartBodyOffset = nil
        }

        guard let layout = currentLayout else {
            return
        }

        bodyOffset = normalizedOffset(layout.bodyOffset)
        onBodyOffsetChanged?(bodyOffset)
    }

    private func resize(to screenPoint: NSPoint) {
        guard let resizeStartScreenPoint,
              let resizeStartBodySize,
              let resizeStartBodyFrame else {
            return
        }

        let delta = NSPoint(
            x: screenPoint.x - resizeStartScreenPoint.x,
            y: screenPoint.y - resizeStartScreenPoint.y
        )
        let nextPreferredBodySize = NSSize(
            width: max(resizeStartBodySize.width + delta.x, 1),
            height: max(resizeStartBodySize.height - delta.y, 1)
        )
        preferredBodySize = nextPreferredBodySize
        if let automaticBodyFrame = automaticBodyScreenRect(preferredBodySize: nextPreferredBodySize) {
            bodyOffset = Self.bodyOffsetForBottomRightResize(
                startBodyFrame: resizeStartBodyFrame,
                automaticBodyFrame: automaticBodyFrame
            )
        }
        applyLayout()
    }

    private func finishResize() {
        defer {
            resizeStartScreenPoint = nil
            resizeStartBodySize = nil
            resizeStartBodyFrame = nil
        }

        guard let layout = currentLayout else {
            return
        }

        preferredBodySize = layout.size
        bodyOffset = normalizedOffset(layout.bodyOffset)
        onBodySizeChanged?(layout.size)
        onBodyOffsetChanged?(bodyOffset)
    }

    private func automaticBodyScreenRect(preferredBodySize: NSSize) -> NSRect? {
        let anchor = lastAnchor ?? NSPoint(x: theme.metrics.tailAnchor.x, y: theme.metrics.tailAnchor.y)
        let companionFrame = lastCompanionFrame ?? NSRect(
            x: anchor.x - 1,
            y: anchor.y - 1,
            width: 2,
            height: 2
        )
        let visibleFrame = visibleFrame(containing: anchor)
        let transcriptHeight = measuredTranscriptHeight(
            width: ConversationBubbleLayout.contentWidth(
                metrics: theme.metrics,
                visibleFrame: visibleFrame,
                preferredBodySize: preferredBodySize
            )
        )
        let layout = ConversationBubbleLayout.layout(
            metrics: theme.metrics,
            transcriptHeight: transcriptHeight,
            anchoredAt: anchor,
            companionFrame: companionFrame,
            visibleFrame: visibleFrame,
            placement: bubblePlacement,
            preferredBodySize: preferredBodySize
        )

        return bodyScreenRect(from: layout)
    }

    private func bodyScreenRect(from layout: ConversationBubbleLayoutResult) -> NSRect {
        NSRect(
            x: layout.frame.minX + layout.bodyRect.minX,
            y: layout.frame.maxY - layout.bodyRect.maxY,
            width: layout.bodyRect.width,
            height: layout.bodyRect.height
        )
    }

    private func normalizedOffset(_ offset: NSPoint) -> NSPoint? {
        guard offset.x.isFinite,
              offset.y.isFinite,
              abs(offset.x) >= 0.5 || abs(offset.y) >= 0.5 else {
            return nil
        }

        return offset
    }

    private func updateSendStopButton() {
        if isRunning {
            sendStopButton.image = NSImage(
                systemSymbolName: "stop.circle.fill",
                accessibilityDescription: "Stop"
            )
            sendStopButton.toolTip = "Stop"
        } else {
            sendStopButton.image = NSImage(
                systemSymbolName: "arrow.up.circle.fill",
                accessibilityDescription: "Send"
            )
            sendStopButton.toolTip = "Send"
        }
    }

    private func updateProviderHint() {
        let name = AssistantProviderRegistry.selectedProvider().displayName
        providerHintLabel.stringValue = "via \(name)"
    }

    private func registerPreferencesObserverIfNeeded() {
        guard preferencesObserver == nil else {
            return
        }

        preferencesObserver = NotificationCenter.default.addObserver(
            forName: .conversationPreferencesChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.applyTextScaleFromDefaults()
                self?.updateProviderHint()
            }
        }
    }

    private func applyTextScaleFromDefaults() {
        let scale = ConversationTextScaleStore.selectedScale()
        var style = ConversationTranscriptStyle.defaultStyle
        style.user.font = NSFont.systemFont(ofSize: 14 * scale, weight: .medium)
        style.assistant.font = NSFont.systemFont(ofSize: 16 * scale)
        style.status.font = NSFont.systemFont(ofSize: 13 * scale)
        style.emptyPrompt.font = NSFont.systemFont(ofSize: 16 * scale, weight: .medium)
        transcriptView.updateTextStyle(style)
    }

    // MARK: - Typewriter

    private func startTypewriterIfNeeded() {
        guard typewriterTimer == nil else {
            return
        }

        typewriterTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.typewriterTick()
            }
        }
    }

    private func typewriterTick() {
        guard let target = typewriterTarget else {
            stopTypewriter()
            return
        }

        let current = streamingAnswer ?? ""
        guard current.count < target.count else {
            streamingAnswer = target
            renderTranscript()
            return
        }

        let remaining = target.count - current.count
        let step = max(6, remaining / 20)
        let targetIndex = target.index(target.startIndex, offsetBy: min(current.count + step, target.count))
        streamingAnswer = String(target[..<targetIndex])
        renderTranscript()
    }

    private func finishTypewriter(answer: String) {
        stopTypewriter()
        streamingAnswer = nil
    }

    private func stopTypewriter() {
        typewriterTimer?.invalidate()
        typewriterTimer = nil
    }

    private func startHoverAnimation() {
        guard let layer = hoverView.layer,
              layer.animation(forKey: hoverAnimationKey) == nil else {
            return
        }

        let animation = CAKeyframeAnimation(keyPath: "transform.translation.y")
        animation.values = [0, -4, 0, 3, 0]
        animation.keyTimes = [0, 0.25, 0.5, 0.75, 1]
        animation.duration = 3.8
        animation.repeatCount = .infinity
        animation.timingFunctions = [
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut)
        ]
        layer.add(animation, forKey: hoverAnimationKey)
    }

    private func stopHoverAnimation() {
        hoverView.layer?.removeAnimation(forKey: hoverAnimationKey)
    }
}

private final class ConversationInputContainerView: NSView {
    private weak var inputField: NSTextField?

    init(inputField: NSTextField) {
        self.inputField = inputField
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        focusInputField()
    }

    private func focusInputField() {
        guard let inputField,
              inputField.isEnabled else {
            return
        }

        window?.makeFirstResponder(inputField)
    }
}

private final class ConversationInputTextField: NSTextField {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        if isEnabled {
            window?.makeFirstResponder(self)
        }

        super.mouseDown(with: event)
    }
}

private final class ConversationResizeGripView: NSView {
    var onResizeBegan: ((NSPoint) -> Void)?
    var onResizeChanged: ((NSPoint) -> Void)?
    var onResizeEnded: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        toolTip = "Resize conversation"
        setAccessibilityLabel("Resize conversation bubble")
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        NSCursor.closedHand.set()
        onResizeBegan?(screenPoint(for: event))
    }

    override func mouseDragged(with event: NSEvent) {
        NSCursor.closedHand.set()
        onResizeChanged?(screenPoint(for: event))
    }

    override func mouseUp(with event: NSEvent) {
        onResizeEnded?()
        NSCursor.openHand.set()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let guideRect = NSRect(x: bounds.maxX - 31, y: bounds.minY + 7, width: 24, height: 24)
        NSColor.black.withAlphaComponent(0.18).setFill()
        NSBezierPath(roundedRect: guideRect.insetBy(dx: -2, dy: -2), xRadius: 6, yRadius: 6).fill()

        NSColor.white.withAlphaComponent(0.68).setStroke()
        for offset in [10.0, 16.0, 22.0] {
            let path = NSBezierPath()
            path.move(to: NSPoint(x: bounds.maxX - CGFloat(offset), y: bounds.minY + 8))
            path.line(to: NSPoint(x: bounds.maxX - 8, y: bounds.minY + CGFloat(offset)))
            path.lineWidth = 1.6
            path.stroke()
        }
    }

    private func screenPoint(for event: NSEvent) -> NSPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? .zero
    }
}

private final class ConversationBubbleBodyView: NSView {
    var onMoveBegan: ((NSPoint) -> Void)?
    var onMoveChanged: ((NSPoint) -> Void)?
    var onMoveEnded: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = 0
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateLayerChrome()
    }

    override func mouseDown(with event: NSEvent) {
        onMoveBegan?(screenPoint(for: event))
    }

    override func mouseDragged(with event: NSEvent) {
        onMoveChanged?(screenPoint(for: event))
    }

    override func mouseUp(with event: NSEvent) {
        onMoveEnded?()
    }

    private func screenPoint(for event: NSEvent) -> NSPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? .zero
    }

    private func updateLayerChrome() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.borderColor = NSColor.clear.cgColor
        layer?.borderWidth = 0
        layer?.masksToBounds = true
    }
}

private final class ConversationDragHandleView: NSView {
    var onMoveBegan: ((NSPoint) -> Void)?
    var onMoveChanged: ((NSPoint) -> Void)?
    var onMoveEnded: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        toolTip = "Move conversation"
        setAccessibilityLabel("Move conversation bubble")
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        NSCursor.closedHand.set()
        onMoveBegan?(screenPoint(for: event))
    }

    override func mouseDragged(with event: NSEvent) {
        NSCursor.closedHand.set()
        onMoveChanged?(screenPoint(for: event))
    }

    override func mouseUp(with event: NSEvent) {
        onMoveEnded?()
        NSCursor.openHand.set()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let hitHint = NSBezierPath(
            roundedRect: NSRect(x: 9, y: 4, width: bounds.width - 18, height: 16),
            xRadius: 8,
            yRadius: 8
        )
        NSColor.black.withAlphaComponent(0.14).setFill()
        hitHint.fill()

        NSColor.white.withAlphaComponent(0.62).setFill()
        let handle = NSBezierPath(
            roundedRect: NSRect(x: 22, y: 9, width: bounds.width - 44, height: 5),
            xRadius: 2.5,
            yRadius: 2.5
        )
        handle.fill()
    }

    private func screenPoint(for event: NSEvent) -> NSPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? .zero
    }
}

private final class ConversationBubblePanel: NSPanel {
    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }
}

final class ConversationTranscriptView: NSView {
    var items: [ConversationTranscriptItem] = [.emptyPrompt("Ask me anything.")] {
        didSet {
            if canIncrementallyUpdate(from: oldValue, to: items) {
                updateLastRow()
            } else {
                rebuildRows()
            }
        }
    }
    private(set) var textStyle = ConversationTranscriptStyle.defaultStyle
    private var rowViews: [TranscriptRowView] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupView()
        rebuildRows()
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        true
    }

    func measuredHeight(width: CGFloat) -> CGFloat {
        let rows = rowLayouts(width: width)
        guard let lastRow = rows.last else {
            return 1
        }

        return ceil(lastRow.frame.maxY)
    }

    func updateTextStyle(_ style: ConversationTranscriptStyle) {
        textStyle = style
        rebuildRows()
    }

    override func layout() {
        super.layout()
        layoutRows(width: bounds.width)
    }

    private func setupView() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    private func canIncrementallyUpdate(
        from old: [ConversationTranscriptItem],
        to new: [ConversationTranscriptItem]
    ) -> Bool {
        guard old.count == new.count, old.count > 0 else {
            return false
        }

        // Only the last item may differ, and must be the same kind
        for i in 0 ..< old.count - 1 {
            guard old[i] == new[i] else {
                return false
            }
        }

        let oldLast = old[old.count - 1]
        let newLast = new[new.count - 1]
        return itemKind(oldLast) == itemKind(newLast)
    }

    private func itemKind(_ item: ConversationTranscriptItem) -> String {
        switch item {
        case .emptyPrompt: "emptyPrompt"
        case .user: "user"
        case .assistant: "assistant"
        case .status: "status"
        }
    }

    private func updateLastRow() {
        guard let lastItem = items.last,
              let lastRow = rowViews.last else {
            rebuildRows()
            return
        }

        let style = textStyle.itemStyle(for: lastItem)
        lastRow.updateContent(item: lastItem, style: style)
        needsLayout = true
    }

    private func rebuildRows() {
        for rowView in rowViews {
            rowView.removeFromSuperview()
        }

        rowViews = items.map {
            TranscriptRowView(item: $0, style: textStyle.itemStyle(for: $0))
        }
        for rowView in rowViews {
            addSubview(rowView)
        }
        needsLayout = true
    }

    private func layoutRows(width: CGFloat) {
        let rows = rowLayouts(width: width)
        for (rowView, row) in zip(rowViews, rows) {
            rowView.apply(row: row)
        }
    }

    private func rowLayouts(width: CGFloat) -> [RowLayout] {
        let width = max(width, 1)
        var rows: [RowLayout] = []
        var y: CGFloat = 0

        for item in items {
            let style = textStyle.itemStyle(for: item)

            if case .assistant(let text) = item {
                let blocks = ConversationMarkdown.parse(text)
                if !blocks.isEmpty {
                    let blockLayouts = measureAssistantBlocks(blocks, contentWidth: width, style: style)
                    let totalHeight = blockLayouts.last.map { $0.frame.maxY } ?? 0
                    let chipHeight = style.contentInsets.top + totalHeight + style.contentInsets.bottom
                    let rowRect = NSRect(x: 0, y: y, width: width, height: chipHeight)
                    let backgroundRect = NSRect(x: 0, y: 0, width: width, height: chipHeight)
                    rows.append(RowLayout(
                        item: item,
                        frame: rowRect,
                        backgroundRect: backgroundRect,
                        textRect: .zero,
                        style: style,
                        blockLayouts: blockLayouts
                    ))
                    y += chipHeight + style.rowSpacing
                    continue
                }
            }

            // Non-assistant (or empty-block assistant): single chip
            let maxTextWidth = max(width - style.contentInsets.left - style.contentInsets.right, 1)
            let attributedText = item.attributedString(style: style)
            let textBounds = attributedText.boundingRect(
                with: NSSize(width: maxTextWidth, height: CGFloat.greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading]
            )
            let textSize = NSSize(width: ceil(textBounds.width), height: ceil(textBounds.height))
            let chipWidth = min(width, textSize.width + style.contentInsets.left + style.contentInsets.right)
            let chipHeight = textSize.height + style.contentInsets.top + style.contentInsets.bottom
            let rowRect = NSRect(x: 0, y: y, width: width, height: chipHeight)
            let backgroundRect = NSRect(x: 0, y: 0, width: chipWidth, height: chipHeight)
            let textRect = NSRect(
                x: style.contentInsets.left,
                y: style.contentInsets.top,
                width: max(chipWidth - style.contentInsets.left - style.contentInsets.right, 1),
                height: textSize.height
            )
            rows.append(RowLayout(
                item: item,
                frame: rowRect,
                backgroundRect: backgroundRect,
                textRect: textRect,
                style: style,
                blockLayouts: nil
            ))
            y += chipHeight + style.rowSpacing
        }

        return rows
    }

    // MARK: - Block measuring (shared between measuredHeight and apply)

    private static let blockSpacing: CGFloat = 8
    private static let codeHeaderHeight: CGFloat = 22
    private static let codeBodyPadding: CGFloat = 10

    private func measureAssistantBlocks(
        _ blocks: [ConversationMarkdownBlock],
        contentWidth: CGFloat,
        style: ConversationTranscriptItemStyle
    ) -> [BlockLayout] {
        var result: [BlockLayout] = []
        var blockY: CGFloat = 0

        for (idx, block) in blocks.enumerated() {
            let blockFrame: NSRect
            switch block {
            case .paragraph(let text):
                let maxW = max(contentWidth - style.contentInsets.left - style.contentInsets.right, 1)
                let attrText = ConversationMarkdownRenderer.attributedParagraph(
                    text,
                    font: style.font,
                    textColor: style.textColor
                )
                let bounds = attrText.boundingRect(
                    with: NSSize(width: maxW, height: CGFloat.greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading]
                )
                let h = ceil(bounds.height)
                blockFrame = NSRect(
                    x: style.contentInsets.left,
                    y: style.contentInsets.top + blockY,
                    width: max(ceil(bounds.width), 1),
                    height: h
                )

            case .code(let lang, let body, let isDiff):
                let codeTextWidth = max(
                    contentWidth - 2 * Self.codeBodyPadding,
                    1
                )
                let attrBody = ConversationMarkdownRenderer.attributedCodeBody(
                    body,
                    isDiff: isDiff,
                    width: codeTextWidth
                )
                let bodyBounds = attrBody.boundingRect(
                    with: NSSize(width: codeTextWidth, height: CGFloat.greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading]
                )
                let codeBodyHeight = max(ceil(bodyBounds.height), 1)
                let containerHeight = Self.codeHeaderHeight
                    + Self.codeBodyPadding
                    + codeBodyHeight
                    + Self.codeBodyPadding
                _ = lang
                blockFrame = NSRect(
                    x: 0,
                    y: style.contentInsets.top + blockY,
                    width: contentWidth,
                    height: containerHeight
                )
            }

            result.append(BlockLayout(block: block, frame: blockFrame))
            blockY += blockFrame.height
            if idx < blocks.count - 1 {
                blockY += Self.blockSpacing
            }
        }

        return result
    }
}

// MARK: - Block layout types

private struct BlockLayout {
    let block: ConversationMarkdownBlock
    let frame: NSRect
}

// MARK: - TranscriptRowView

private final class TranscriptRowView: NSView {
    private var item: ConversationTranscriptItem
    private var style: ConversationTranscriptItemStyle
    private let backgroundView = NSView()
    // Single-text mode
    private var textView: NSTextView?
    // Block-stack mode
    private var blockViews: [NSView] = []

    init(item: ConversationTranscriptItem, style: ConversationTranscriptItemStyle) {
        self.item = item
        self.style = style
        super.init(frame: .zero)
        setupChrome()
        buildContent()
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        true
    }

    func apply(row: RowLayout) {
        frame = row.frame
        backgroundView.frame = row.backgroundRect
        backgroundView.layer?.backgroundColor = row.style.backgroundColor.cgColor
        backgroundView.layer?.cornerRadius = row.style.cornerRadius

        if let layouts = row.blockLayouts {
            applyBlockLayouts(layouts)
        } else if let tv = textView {
            tv.frame = row.textRect
            tv.textContainer?.containerSize = NSSize(
                width: max(tv.frame.width, 1),
                height: CGFloat.greatestFiniteMagnitude
            )
        }
    }

    /// Called for the incremental streaming path (last row in place).
    func updateContent(item: ConversationTranscriptItem, style: ConversationTranscriptItemStyle) {
        self.item = item
        self.style = style

        if case .assistant(let text) = item {
            let blocks = ConversationMarkdown.parse(text)
            if !blocks.isEmpty {
                rebuildBlockViews(blocks: blocks)
                textView?.removeFromSuperview()
                textView = nil
                setAccessibilityLabel(item.text)
                return
            }
        }

        // Single-text mode
        clearBlockViews()
        if textView == nil {
            let tv = makeTextView()
            addSubview(tv)
            textView = tv
        }
        textView?.textStorage?.setAttributedString(item.attributedString(style: style))
        textView?.setAccessibilityLabel(item.text)
    }

    // MARK: - Setup

    private func setupChrome() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.borderColor = NSColor.clear.cgColor
        layer?.borderWidth = 0
        layer?.cornerRadius = 0

        backgroundView.wantsLayer = true
        backgroundView.layer?.backgroundColor = style.backgroundColor.cgColor
        backgroundView.layer?.cornerRadius = style.cornerRadius
        backgroundView.layer?.masksToBounds = true

        addSubview(backgroundView)
    }

    private func buildContent() {
        if case .assistant(let text) = item {
            let blocks = ConversationMarkdown.parse(text)
            if !blocks.isEmpty {
                rebuildBlockViews(blocks: blocks)
                setAccessibilityLabel(item.text)
                return
            }
        }

        let tv = makeTextView()
        tv.textStorage?.setAttributedString(item.attributedString(style: style))
        tv.setAccessibilityLabel(item.text)
        addSubview(tv)
        textView = tv
    }

    // MARK: - Single-text helpers

    private func makeTextView() -> NSTextView {
        let tv = NSTextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.lineBreakMode = .byWordWrapping
        tv.isHorizontallyResizable = false
        tv.isVerticallyResizable = false
        return tv
    }

    // MARK: - Block-stack helpers

    private func clearBlockViews() {
        for v in blockViews {
            v.removeFromSuperview()
        }
        blockViews = []
    }

    private func rebuildBlockViews(blocks: [ConversationMarkdownBlock]) {
        clearBlockViews()
        for block in blocks {
            let view = makeBlockView(for: block)
            addSubview(view)
            blockViews.append(view)
        }
    }

    private func makeBlockView(for block: ConversationMarkdownBlock) -> NSView {
        switch block {
        case .paragraph(let text):
            let tv = makeTextView()
            tv.textStorage?.setAttributedString(
                ConversationMarkdownRenderer.attributedParagraph(
                    text,
                    font: style.font,
                    textColor: style.textColor
                )
            )
            return tv

        case .code(let lang, let body, let isDiff):
            return CodeBlockView(language: lang, body: body, isDiff: isDiff)
        }
    }

    private func applyBlockLayouts(_ layouts: [BlockLayout]) {
        // If block count changed during streaming, rebuild views
        guard blockViews.count == layouts.count else {
            let blocks = layouts.map(\.block)
            rebuildBlockViews(blocks: blocks)
            textView?.removeFromSuperview()
            textView = nil
            applyBlockLayoutsToExistingViews(layouts)
            return
        }
        applyBlockLayoutsToExistingViews(layouts)
    }

    private func applyBlockLayoutsToExistingViews(_ layouts: [BlockLayout]) {
        for (view, layout) in zip(blockViews, layouts) {
            view.frame = layout.frame
            if let tv = view as? NSTextView {
                tv.textContainer?.containerSize = NSSize(
                    width: max(layout.frame.width, 1),
                    height: CGFloat.greatestFiniteMagnitude
                )
            }
        }
    }
}

// MARK: - CodeBlockView

private final class CodeBlockView: NSView {
    private let language: String
    private let body: String
    private let isDiff: Bool
    private let headerView = NSView()
    private let languageLabel = NSTextField()
    private let copyButton = NSButton()
    private let codeTextView = NSTextView()

    static let headerHeight: CGFloat = 22
    static let bodyPadding: CGFloat = 10

    init(language: String, body: String, isDiff: Bool) {
        self.language = language
        self.body = body
        self.isDiff = isDiff
        super.init(frame: .zero)
        setupView()
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        // Consume mouseDown so it doesn't bubble to the bubble body drag handler
    }

    override func layout() {
        super.layout()
        headerView.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Self.headerHeight)
        languageLabel.frame = NSRect(
            x: Self.bodyPadding,
            y: 0,
            width: bounds.width - 60,
            height: Self.headerHeight
        )
        copyButton.frame = NSRect(
            x: bounds.width - 36,
            y: (Self.headerHeight - 18) / 2,
            width: 26,
            height: 18
        )
        let codeY = Self.headerHeight + Self.bodyPadding
        let codeH = max(bounds.height - codeY - Self.bodyPadding, 1)
        codeTextView.frame = NSRect(
            x: Self.bodyPadding,
            y: codeY,
            width: max(bounds.width - 2 * Self.bodyPadding, 1),
            height: codeH
        )
        codeTextView.textContainer?.containerSize = NSSize(
            width: max(codeTextView.frame.width, 1),
            height: CGFloat.greatestFiniteMagnitude
        )
    }

    // MARK: - Setup

    private func setupView() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.5).cgColor
        layer?.borderColor = NSColor.white.withAlphaComponent(0.08).cgColor
        layer?.borderWidth = 1
        layer?.cornerRadius = 8
        layer?.masksToBounds = true

        headerView.wantsLayer = true
        headerView.layer?.backgroundColor = NSColor.clear.cgColor

        languageLabel.isEditable = false
        languageLabel.isBezeled = false
        languageLabel.isBordered = false
        languageLabel.drawsBackground = false
        languageLabel.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        languageLabel.textColor = NSColor.white.withAlphaComponent(0.55)
        languageLabel.alignment = .left
        let displayLang = isDiff ? "diff" : language
        languageLabel.stringValue = displayLang

        copyButton.isBordered = false
        copyButton.image = NSImage(
            systemSymbolName: "doc.on.doc",
            accessibilityDescription: "Copy code"
        )
        copyButton.imageScaling = .scaleProportionallyDown
        if let img = copyButton.image {
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
            copyButton.image = img.withSymbolConfiguration(symbolConfig)
        }
        copyButton.contentTintColor = NSColor.white.withAlphaComponent(0.6)
        copyButton.toolTip = "Copy code"
        copyButton.target = self
        copyButton.action = #selector(copyCodeAction)

        codeTextView.isEditable = false
        codeTextView.isSelectable = true
        codeTextView.drawsBackground = false
        codeTextView.textContainerInset = .zero
        codeTextView.textContainer?.lineFragmentPadding = 0
        codeTextView.textContainer?.widthTracksTextView = true
        codeTextView.textContainer?.lineBreakMode = .byWordWrapping
        codeTextView.isHorizontallyResizable = false
        codeTextView.isVerticallyResizable = false
        codeTextView.textStorage?.setAttributedString(
            ConversationMarkdownRenderer.attributedCodeBody(body, isDiff: isDiff, width: 9999)
        )

        addSubview(headerView)
        headerView.addSubview(languageLabel)
        headerView.addSubview(copyButton)
        addSubview(codeTextView)
    }

    @objc private func copyCodeAction() {
        conversationCodeBlockCopy(body, to: .general)
    }
}

/// Writes raw code text to a pasteboard. Extracted at module scope so tests can call it directly.
func conversationCodeBlockCopy(_ rawBody: String, to pasteboard: NSPasteboard) {
    pasteboard.clearContents()
    pasteboard.setString(rawBody, forType: .string)
}

/// Returns whether the provider hint label should be visible given the layout geometry.
/// The label needs at least 16pt of space below the input container inside the body rect.
func conversationProviderHintShouldBeVisible(bodyMaxY: CGFloat, inputMaxY: CGFloat) -> Bool {
    bodyMaxY - inputMaxY >= 16
}

private struct RowLayout {
    let item: ConversationTranscriptItem
    let frame: NSRect
    let backgroundRect: NSRect
    let textRect: NSRect
    let style: ConversationTranscriptItemStyle
    let blockLayouts: [BlockLayout]?
}

struct ConversationTranscriptStyle {
    var user: ConversationTranscriptItemStyle
    var assistant: ConversationTranscriptItemStyle
    var status: ConversationTranscriptItemStyle
    var emptyPrompt: ConversationTranscriptItemStyle

    @MainActor static let defaultStyle = ConversationTranscriptStyle(
        user: ConversationTranscriptItemStyle(
            font: NSFont.systemFont(ofSize: 14, weight: .medium),
            textColor: NSColor.white.withAlphaComponent(0.9),
            backgroundColor: NSColor(calibratedRed: 0.99, green: 0.73, blue: 0.01, alpha: 0.22),
            rowSpacing: 8
        ),
        assistant: ConversationTranscriptItemStyle(
            font: NSFont.systemFont(ofSize: 16),
            textColor: NSColor.white.withAlphaComponent(0.96),
            backgroundColor: NSColor.black.withAlphaComponent(0.24),
            rowSpacing: 12
        ),
        status: ConversationTranscriptItemStyle(
            font: NSFont.systemFont(ofSize: 13),
            textColor: NSColor.white.withAlphaComponent(0.72),
            backgroundColor: NSColor.black.withAlphaComponent(0.14),
            rowSpacing: 12
        ),
        emptyPrompt: ConversationTranscriptItemStyle(
            font: NSFont.systemFont(ofSize: 16, weight: .medium),
            textColor: NSColor.white.withAlphaComponent(0.96),
            backgroundColor: NSColor.black.withAlphaComponent(0.18),
            rowSpacing: 12
        )
    )

    func itemStyle(for item: ConversationTranscriptItem) -> ConversationTranscriptItemStyle {
        switch item {
        case .user:
            user
        case .assistant:
            assistant
        case .status:
            status
        case .emptyPrompt:
            emptyPrompt
        }
    }
}

struct ConversationTranscriptItemStyle {
    var font: NSFont
    var textColor: NSColor
    var backgroundColor: NSColor
    var cornerRadius: CGFloat
    var contentInsets: NSEdgeInsets
    var rowSpacing: CGFloat

    init(
        font: NSFont,
        textColor: NSColor,
        backgroundColor: NSColor,
        cornerRadius: CGFloat = 8,
        contentInsets: NSEdgeInsets = NSEdgeInsets(top: 5, left: 8, bottom: 5, right: 8),
        rowSpacing: CGFloat
    ) {
        self.font = font
        self.textColor = textColor
        self.backgroundColor = backgroundColor
        self.cornerRadius = cornerRadius
        self.contentInsets = contentInsets
        self.rowSpacing = rowSpacing
    }
}

enum ConversationTextScale: String, CaseIterable {
    case small = "small"
    case medium = "medium"
    case large = "large"

    var displayName: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }

    var fontScale: CGFloat {
        switch self {
        case .small: 0.85
        case .medium: 1.0
        case .large: 1.15
        }
    }
}

enum ConversationTextScaleStore {
    static let defaultsKey = "desktopCompanion.conversationTextScale"

    static func selectedScale(userDefaults: UserDefaults = .standard) -> CGFloat {
        guard let raw = userDefaults.string(forKey: defaultsKey),
              let scale = ConversationTextScale(rawValue: raw) else {
            return 1.0
        }

        return scale.fontScale
    }

    static func selectedTextScale(userDefaults: UserDefaults = .standard) -> ConversationTextScale {
        guard let raw = userDefaults.string(forKey: defaultsKey),
              let scale = ConversationTextScale(rawValue: raw) else {
            return .medium
        }

        return scale
    }

    static func save(_ scale: ConversationTextScale, userDefaults: UserDefaults = .standard) {
        userDefaults.set(scale.rawValue, forKey: defaultsKey)
    }
}

extension ConversationTranscriptItem {
    var text: String {
        switch self {
        case .emptyPrompt(let text), .user(let text), .assistant(let text), .status(let text):
            text
        }
    }

    func attributedString(style: ConversationTranscriptItemStyle) -> NSAttributedString {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byWordWrapping

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.72)
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = NSSize(width: 0, height: -1)

        return NSAttributedString(
            string: text,
            attributes: [
                .font: style.font,
                .foregroundColor: style.textColor,
                .paragraphStyle: paragraphStyle,
                .shadow: shadow
            ]
        )
    }
}
