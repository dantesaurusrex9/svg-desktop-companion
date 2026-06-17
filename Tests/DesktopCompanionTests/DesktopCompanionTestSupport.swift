import AppKit
import Testing
@testable import DesktopCompanion

func makeThemeFolder(
    manifest: String,
    bubbleSVG: String = #"<svg viewBox="0 0 420 300" xmlns="http://www.w3.org/2000/svg"></svg>"#
) throws -> ConversationTheme {
    let folderURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("desktop-companion-theme-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
    try manifest.write(to: folderURL.appendingPathComponent("theme.json"), atomically: true, encoding: .utf8)
    try bubbleSVG.write(to: folderURL.appendingPathComponent("bubble.svg"), atomically: true, encoding: .utf8)
    return try ConversationThemeLoader.loadTheme(from: folderURL)
}

func testMetrics() -> ConversationBubbleMetrics {
    ConversationBubbleMetrics(
        width: 520,
        minHeight: 300,
        maxVisibleHeightRatio: 0.5,
        contentInsets: NSEdgeInsets(top: 42, left: 42, bottom: 30, right: 42),
        inputHeight: 42,
        transcriptInputSpacing: 16,
        tailAnchor: NSPoint(x: 94, y: 0)
    )
}

func transcriptText(_ items: [ConversationTranscriptItem]) -> String {
    items.map { item in
        switch item {
        case .emptyPrompt(let text), .user(let text), .assistant(let text), .status(let text):
            text
        }
    }.joined(separator: "\n")
}

func makeCompanionPackage(
    manifest: String? = nil,
    svg: String = #"<svg viewBox="0 0 220 220" data-mouth-anchor="108 89" xmlns="http://www.w3.org/2000/svg"></svg>"#,
    includeThemes: Bool = false
) throws -> CompanionPackage {
    let folderURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("desktop-companion-package-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)

    let manifestText = manifest ?? """
    {
      "schemaVersion": 1,
      "id": "test-companion",
      "displayName": "Test Companion",
      "companionSVG": "companion.svg",
      \(includeThemes ? #""conversationThemesDirectory": "ConversationThemes","# : "")
      "speechAnchor": { "x": 108, "y": 89 },
      "bubblePlacement": "right",
      "animationPreset": "wholeObjectReaction"
    }
    """
    try manifestText.write(to: folderURL.appendingPathComponent("companion.json"), atomically: true, encoding: .utf8)
    try svg.write(to: folderURL.appendingPathComponent("companion.svg"), atomically: true, encoding: .utf8)

    if includeThemes {
        let themeFolderURL = folderURL
            .appendingPathComponent("ConversationThemes", isDirectory: true)
            .appendingPathComponent("package-cloud", isDirectory: true)
        try FileManager.default.createDirectory(at: themeFolderURL, withIntermediateDirectories: true)
        try """
        {
          "schemaVersion": 1,
          "id": "package-cloud",
          "displayName": "Package Cloud",
          "bubbleSVG": "bubble.svg",
          "width": 360,
          "minHeight": 190,
          "maxVisibleHeightRatio": 0.5,
          "contentInsets": { "top": 34, "left": 36, "bottom": 26, "right": 36 },
          "inputHeight": 34,
          "transcriptInputSpacing": 12,
          "tailAnchor": { "x": 72, "y": 0 }
        }
        """
            .write(to: themeFolderURL.appendingPathComponent("theme.json"), atomically: true, encoding: .utf8)
        try "<svg viewBox=\"0 0 360 190\" xmlns=\"http://www.w3.org/2000/svg\"></svg>"
            .write(to: themeFolderURL.appendingPathComponent("bubble.svg"), atomically: true, encoding: .utf8)
    }

    return try CompanionPackageLoader.loadPackage(from: folderURL)
}

func testPackage(id: String, displayName: String? = nil) -> CompanionPackage {
    CompanionPackage(
        id: id,
        displayName: displayName ?? id,
        folderURL: URL(fileURLWithPath: "/tmp/\(id)", isDirectory: true),
        svgURL: URL(fileURLWithPath: "/tmp/\(id)/companion.svg", isDirectory: false),
        conversationThemesDirectoryURL: nil,
        speechAnchor: NSPoint(x: 121, y: 94),
        bubblePlacement: .automatic,
        animationPreset: .wholeObjectReaction
    )
}

func testInstance(id: String, packageID: String) -> CompanionInstance {
    CompanionInstance(
        id: id,
        packageID: packageID,
        origin: CompanionAnchor(x: 10, y: 20),
        layerMode: .desktop,
        speechAnchor: CompanionAnchor(x: 121, y: 94),
        bubblePlacement: .automatic,
        animationPreset: .wholeObjectReaction
    )
}

@MainActor
func descendantViews<View: NSView>(ofType type: View.Type, in root: NSView) -> [View] {
    let matchingRoot = (root as? View).map { [$0] } ?? []
    return matchingRoot + root.subviews.flatMap { descendantViews(ofType: type, in: $0) }
}

@MainActor
func hasIdleAnimation(in root: NSView) -> Bool {
    descendantViews(ofType: NSView.self, in: root).contains {
        $0.layer?.animation(forKey: "desktopCompanionIdle") != nil
    }
}

func testCompanionFrame() -> NSRect {
    NSRect(x: 220, y: 100, width: 220, height: 220)
}

func bodyScreenRect(from layout: ConversationBubbleLayoutResult) -> NSRect {
    NSRect(
        x: layout.frame.minX + layout.bodyRect.minX,
        y: layout.frame.maxY - layout.bodyRect.maxY,
        width: layout.bodyRect.width,
        height: layout.bodyRect.height
    )
}

func rgbaComponents(_ color: NSColor) -> [CGFloat] {
    let color = color.usingColorSpace(.deviceRGB) ?? color
    return [
        color.redComponent,
        color.greenComponent,
        color.blueComponent,
        color.alphaComponent
    ]
}

@MainActor
func submittedConversationController() throws -> (
    controller: ConversationBubbleWindowController,
    runner: FakeAssistantConversationRunner,
    recorder: RunningStateRecorder
) {
    let runner = FakeAssistantConversationRunner()
    let recorder = RunningStateRecorder()
    let controller = ConversationBubbleWindowController(runner: runner)
    controller.onRunningStateChanged = { recorder.values.append($0) }

    try submitQuestion("What is Go?", in: controller)
    return (controller, runner, recorder)
}

@MainActor
func submitQuestion(_ question: String, in controller: ConversationBubbleWindowController) throws {
    let inputField = try #require(firstEditableTextField(in: controller.window?.contentView))
    inputField.stringValue = question
    guard let action = inputField.action else {
        Issue.record("Conversation input did not have a submit action")
        return
    }

    #expect(NSApp.sendAction(action, to: inputField.target, from: inputField))
}

@MainActor
func firstEditableTextField(in view: NSView?) -> NSTextField? {
    guard let view else {
        return nil
    }

    if let textField = view as? NSTextField,
       textField.isEditable {
        return textField
    }

    for subview in view.subviews {
        if let textField = firstEditableTextField(in: subview) {
            return textField
        }
    }

    return nil
}

@MainActor
func newConversationButton(in view: NSView?) -> NSButton? {
    guard let view else {
        return nil
    }

    return descendantViews(ofType: NSButton.self, in: view)
        .first { $0.toolTip == "New conversation" }
}

@MainActor
func conversationTranscriptText(in controller: ConversationBubbleWindowController) -> String {
    guard let contentView = controller.window?.contentView else {
        return ""
    }

    return descendantViews(ofType: NSTextView.self, in: contentView)
        .map(\.string)
        .joined(separator: "\n")
}

@discardableResult
@MainActor
func clickView(_ view: NSView, at point: NSPoint? = nil) throws -> NSView {
    let (hitView, mouseDown, mouseUp) = try mouseClickTarget(for: view, at: point)

    hitView.mouseDown(with: mouseDown)
    hitView.mouseUp(with: mouseUp)
    return hitView
}

@MainActor
func hitView(at view: NSView, point: NSPoint? = nil) throws -> NSView {
    let (hitView, _, _) = try mouseClickTarget(for: view, at: point)
    return hitView
}

@MainActor
private func mouseClickTarget(
    for view: NSView,
    at point: NSPoint? = nil
) throws -> (hitView: NSView, mouseDown: NSEvent, mouseUp: NSEvent) {
    let window = try #require(view.window)
    let contentView = try #require(window.contentView)
    let pointInView = point ?? NSPoint(x: view.bounds.midX, y: view.bounds.midY)
    let pointInWindow = view.convert(pointInView, to: nil)
    let pointInContent = contentView.convert(pointInWindow, from: nil)
    let hitView = try #require(contentView.hitTest(pointInContent))
    let windowNumber = window.windowNumber
    let mouseDown = try #require(NSEvent.mouseEvent(
        with: .leftMouseDown,
        location: pointInWindow,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: windowNumber,
        context: nil,
        eventNumber: 0,
        clickCount: 1,
        pressure: 1
    ))
    let mouseUp = try #require(NSEvent.mouseEvent(
        with: .leftMouseUp,
        location: pointInWindow,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: windowNumber,
        context: nil,
        eventNumber: 1,
        clickCount: 1,
        pressure: 0
    ))

    return (hitView, mouseDown, mouseUp)
}

@MainActor
func isConversationInputFocused(_ inputField: NSTextField) -> Bool {
    guard let window = inputField.window else {
        return false
    }

    if window.firstResponder === inputField {
        return true
    }

    guard let editor = inputField.currentEditor() else {
        return false
    }

    return window.firstResponder === editor
}

@MainActor
final class FakeAssistantConversationRunner: AssistantConversationRunning {
    struct Request: Equatable {
        let question: String
        let session: AssistantSession?
    }

    private var completion: ((Result<AssistantConversationResult, AssistantConversationError>) -> Void)?
    private(set) var didCancel = false
    private(set) var requests: [Request] = []

    func run(
        question: String,
        session: AssistantSession?,
        streamUpdate: ((String) -> Void)?,
        completion: @escaping (Result<AssistantConversationResult, AssistantConversationError>) -> Void
    ) {
        requests.append(Request(question: question, session: session))
        self.completion = completion
    }

    func cancel() {
        didCancel = true
    }

    func complete(_ result: Result<AssistantConversationResult, AssistantConversationError>) {
        let completion = completion
        self.completion = nil
        completion?(result)
    }

    func completeSuccess(answer: String, sessionID: String = "session-123") {
        complete(.success(AssistantConversationResult(
            answer: answer,
            session: AssistantSession(providerID: "codex", rawSessionID: sessionID)
        )))
    }
}

final class RunningStateRecorder {
    var values: [Bool] = []
}
