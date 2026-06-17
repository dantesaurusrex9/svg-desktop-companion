import AppKit
import Testing
@testable import DesktopCompanion

struct DesktopCompanionAppTests {
    @MainActor
    @Test
    func testCompanionContextMenuContainsConversate() {
        guard let event = NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 0
        ) else {
            Issue.record("Could not create right-click event")
            return
        }

        let view = CompanionContentView(frame: NSRect(origin: .zero, size: CompanionWindowMetrics.size))
        view.conversationThemes = [
            ConversationThemeSummary(id: "cloud-default", displayName: "Cloud Default")
        ]
        view.selectedConversationThemeID = "cloud-default"
        let menu = view.menu(for: event)

        #expect(menu?.items.contains { $0.title == "Animations" } == true)
        #expect(
            menu?.items.first(where: { $0.title == "Animations" })?.submenu?.items.map(\.title) ==
                CompanionAnimationState.allCases.map(\.title)
        )
        #expect(menu?.items.contains { $0.title == "Test Bash" } == false)
        #expect(menu?.items.contains { $0.title == "Chat" } == true)
        #expect(menu?.items.contains { $0.title == "Reload Overlay Theme" } == true)
        #expect(menu?.items.contains { $0.title == "Companion Package" } == false)
        #expect(menu?.items.first(where: { $0.title == "Overlay Theme" })?.submenu?.items.count == 1)
        // Header item is the first item and is disabled
        #expect(menu?.items.first?.isEnabled == false)
        // Remove Companion item has red attributed title
        let removeItem = menu?.items.first(where: { $0.title == "Remove Companion" })
        #expect(removeItem != nil)
        let removeColor = removeItem?.attributedTitle?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        #expect(removeColor?.usingColorSpace(.deviceRGB)?.redComponent ?? 0 > 0.5)
        // Animations submenu has 4 items with correct enablement (all supported for default preset)
        let animationsItems = menu?.items.first(where: { $0.title == "Animations" })?.submenu?.items ?? []
        #expect(animationsItems.count == CompanionAnimationState.allCases.count)
    }

    @MainActor
    @Test
    func testLibraryCardsShowActiveCountsAndSpawnPackages() throws {
        let firstPackage = testPackage(id: "first-package", displayName: "LEGO Vader")
        let secondPackage = testPackage(id: "second-package", displayName: "Tiny Bot")
        let legacyPackage = testPackage(id: CompanionPackageLoader.legacyUserPackageID, displayName: "User SVG Override")
        let controller = CompanionLibraryWindowController()
        var spawnedPackageIDs: [String] = []
        var didRequestSettings = false
        controller.onSpawnPackage = { package in
            spawnedPackageIDs.append(package.id)
        }
        controller.onOpenSettings = {
            didRequestSettings = true
        }

        controller.reload(
            packages: [legacyPackage, firstPackage, secondPackage],
            instances: [
                testInstance(id: "legacy", packageID: legacyPackage.id),
                testInstance(id: "one", packageID: firstPackage.id),
                testInstance(id: "two", packageID: firstPackage.id),
                testInstance(id: "three", packageID: secondPackage.id)
            ]
        )

        let contentView = try #require(controller.window?.contentView)
        let labels = descendantViews(ofType: NSTextField.self, in: contentView)
        let labelTexts = labels.map(\.stringValue)
        let buttons = descendantViews(ofType: NSButton.self, in: contentView)
        let buttonTitles = buttons.map(\.title)
        let spawnButtons = buttons.filter { $0.title == AppCopy.spawnAction }
        let browseButton = try #require(buttons.first { $0.title == AppCopy.browseAction })
        let accountButton = try #require(buttons.first { $0.title == AppCopy.accountAction })
        let settingsButton = try #require(buttons.first { $0.title == AppCopy.settingsAction })
        let previewButtons = buttons.filter { button in
            guard let rawValue = button.identifier?.rawValue else {
                return false
            }

            return CompanionAnimationState(rawValue: rawValue) != nil
        }
        let sharedButtonTitles = Set([
            AppCopy.companionsTitle,
            AppCopy.uploadAction,
            AppCopy.browseAction,
            AppCopy.accountAction,
            AppCopy.settingsAction
        ])
        let sharedButtons = buttons.filter { sharedButtonTitles.contains($0.title) }
        let cardActiveLabels = labels.filter { [AppCopy.activeCount(2), AppCopy.activeCount(1)].contains($0.stringValue) }
        let previewViews = descendantViews(ofType: SVGCompanionView.self, in: contentView)

        #expect(labelTexts.contains(AppCopy.libraryTitle))
        #expect(labelTexts.contains(AppCopy.activeCount(3)))
        #expect(labelTexts.contains(AppCopy.activeCount(2)))
        #expect(labelTexts.contains(AppCopy.activeCount(1)))
        #expect(labelTexts.contains(AppCopy.marketplaceTitle))
        #expect(!labelTexts.contains("Desktop Companion"))
        #expect(controller.window?.title == AppCopy.libraryTitle)
        #expect(labelTexts.contains(firstPackage.displayName))
        #expect(labelTexts.contains(secondPackage.displayName))
        #expect(!labelTexts.contains(firstPackage.displayName.uppercased()))
        #expect(!labelTexts.contains(secondPackage.displayName.uppercased()))
        #expect(!labelTexts.contains(legacyPackage.displayName))
        #expect(buttonTitles.contains(AppCopy.uploadAction))
        #expect(buttonTitles.contains(AppCopy.browseAction))
        #expect(buttonTitles.contains(AppCopy.accountAction))
        #expect(buttonTitles.contains(AppCopy.settingsAction))
        #expect(!browseButton.isEnabled)
        #expect(browseButton.toolTip == AppCopy.marketplaceComingSoonTooltip)
        #expect(!accountButton.isEnabled)
        #expect(accountButton.toolTip == AppCopy.accountComingSoonTooltip)
        #expect(spawnButtons.count == 2)
        #expect(sharedButtons.count == sharedButtonTitles.count)
        #expect(sharedButtons.allSatisfy { $0.identifier == AppTheme.roundedButtonIdentifier })
        #expect(spawnButtons.allSatisfy { $0.identifier == AppTheme.roundedButtonIdentifier })
        #expect(spawnButtons.allSatisfy { $0.alignment == .center })
        #expect(sharedButtons.allSatisfy { !$0.isBordered })
        #expect(previewButtons.count == CompanionAnimationState.allCases.count * 2)
        #expect(previewButtons.allSatisfy { $0.image?.isValid == true })
        #expect(previewButtons.allSatisfy { $0.toolTip?.hasPrefix("Preview ") == true })
        #expect(previewButtons.allSatisfy { button in
            button.constraints.contains {
                $0.firstAttribute == .width && $0.constant == AppLayout.actionControlWidth
            }
        })
        #expect(spawnButtons.allSatisfy { button in
            button.constraints.contains {
                $0.firstAttribute == .width && $0.constant == AppLayout.actionControlWidth
            }
        })
        #expect(cardActiveLabels.allSatisfy { label in
            label.superview?.constraints.contains {
                $0.firstAttribute == .width && $0.constant == AppLayout.actionControlWidth
            } == true
        })
        #expect(cardActiveLabels.allSatisfy { label in
            label.superview?.constraints.contains {
                $0.firstAttribute == .height && $0.constant == AppLayout.buttonHeight
            } == true
        })
        #expect(cardActiveLabels.count == 2)
        #expect(cardActiveLabels.allSatisfy { $0.alignment == .center })
        #expect(previewViews.count == 2)
        #expect(previewViews.allSatisfy { hasIdleAnimation(in: $0) })

        settingsButton.performClick(nil)
        spawnButtons.forEach { $0.performClick(nil) }

        #expect(didRequestSettings)
        #expect(spawnedPackageIDs.count == 2)
        #expect(Set(spawnedPackageIDs) == Set([firstPackage.id, secondPackage.id]))
        controller.close()
    }

    @MainActor
    @Test
    func testCompanionDragOriginTracksScreenDelta() {
        let origin = CompanionContentView.draggedWindowOrigin(
            dragStartScreenPoint: NSPoint(x: 100, y: 200),
            currentScreenPoint: NSPoint(x: 125, y: 178),
            dragStartWindowOrigin: NSPoint(x: 40, y: 90)
        )

        #expect(origin == NSPoint(x: 65, y: 68))
    }

    @MainActor
    @Test
    func testIdleOnlyContextMenuDisablesUnsupportedAnimationStates() {
        guard let event = NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 0
        ) else {
            Issue.record("Could not create right-click event")
            return
        }

        let view = CompanionContentView(
            frame: NSRect(origin: .zero, size: CompanionWindowMetrics.size),
            package: nil,
            animationPreset: .idleOnly
        )
        let previewItems = view.menu(for: event)?
            .items
            .first(where: { $0.title == "Animations" })?
            .submenu?
            .items ?? []

        #expect(previewItems.count == CompanionAnimationState.allCases.count)
        #expect(previewItems.allSatisfy { !$0.isEnabled })
    }

    @MainActor
    @Test
    func testConversationRunningStateMapsToThinkingAnimation() {
        #expect(CompanionWindowController.animationState(forConversationRunning: true) == .thinking)
        #expect(CompanionWindowController.animationState(forConversationRunning: false) == nil)
    }

    @MainActor
    @Test
    func testConversationRunningStateNotifiesOnSuccess() throws {
        let submitted = try submittedConversationController()

        #expect(submitted.recorder.values == [true])
        submitted.runner.completeSuccess(answer: "Done")
        #expect(submitted.recorder.values == [true, false])
    }

    @MainActor
    @Test
    func testConversationRunningStateNotifiesOnFailure() throws {
        let submitted = try submittedConversationController()

        #expect(submitted.recorder.values == [true])
        submitted.runner.complete(.failure(.missingResponse))
        #expect(submitted.recorder.values == [true, false])
    }

    @MainActor
    @Test
    func testConversationRunningStateNotifiesOnCancel() throws {
        let submitted = try submittedConversationController()

        #expect(submitted.recorder.values == [true])
        submitted.controller.closeBubble()
        #expect(submitted.runner.didCancel)
        #expect(submitted.recorder.values == [true, false])
    }

    @MainActor
    @Test
    func testConversationResumesWithReturnedAssistantSession() throws {
        let runner = FakeAssistantConversationRunner()
        let controller = ConversationBubbleWindowController(runner: runner)

        try submitQuestion("What is Go?", in: controller)
        #expect(runner.requests == [.init(question: "What is Go?", session: nil)])

        runner.completeSuccess(answer: "Go is a programming language.", sessionID: "session-1")
        try submitQuestion("What did I ask?", in: controller)

        #expect(runner.requests == [
            .init(question: "What is Go?", session: nil),
            .init(
                question: "What did I ask?",
                session: AssistantSession(providerID: "codex", rawSessionID: "session-1")
            )
        ])
    }

    @MainActor
    @Test
    func testNewConversationClearsHistoryAndStartsFreshSession() throws {
        let runner = FakeAssistantConversationRunner()
        let controller = ConversationBubbleWindowController(runner: runner)

        try submitQuestion("What is Go?", in: controller)
        runner.completeSuccess(answer: "Go is a programming language.", sessionID: "session-1")

        let newButton = try #require(newConversationButton(in: controller.window?.contentView))
        newButton.performClick(nil)

        #expect(conversationTranscriptText(in: controller).contains("Ask me anything."))
        #expect(!conversationTranscriptText(in: controller).contains("What is Go?"))

        try submitQuestion("Fresh question?", in: controller)
        #expect(runner.requests.last == .init(question: "Fresh question?", session: nil))
    }

    @MainActor
    @Test
    func testNewConversationIgnoresLateCompletionAfterCancel() throws {
        let runner = FakeAssistantConversationRunner()
        let controller = ConversationBubbleWindowController(runner: runner)

        try submitQuestion("Keep this?", in: controller)
        let newButton = try #require(newConversationButton(in: controller.window?.contentView))
        newButton.performClick(nil)
        runner.completeSuccess(answer: "Late answer", sessionID: "session-1")

        let transcript = conversationTranscriptText(in: controller)
        #expect(runner.didCancel)
        #expect(transcript.contains("Ask me anything."))
        #expect(!transcript.contains("Keep this?"))
        #expect(!transcript.contains("Late answer"))
    }

    @MainActor
    @Test
    func testConversationInputCanBeClickedWhenLongTranscriptIsScrolledUp() throws {
        let runner = FakeAssistantConversationRunner()
        let controller = ConversationBubbleWindowController(
            package: testPackage(id: "conversation-input-smoke"),
            runner: runner
        )
        controller.show(
            anchoredAt: NSPoint(x: 330, y: 210),
            companionFrame: testCompanionFrame(),
            level: .floating
        )
        controller.window?.orderOut(nil)
        defer {
            controller.closeBubble()
            controller.close()
        }

        let longAnswer = Array(repeating: "This answer is long enough to make the transcript overflow.", count: 10)
            .joined(separator: " ")
        for index in 0..<6 {
            try submitQuestion("Question \(index)?", in: controller)
            runner.completeSuccess(answer: longAnswer, sessionID: "session-\(index)")
        }

        let contentView = try #require(controller.window?.contentView)
        contentView.layoutSubtreeIfNeeded()
        let scrollView = try #require(descendantViews(ofType: NSScrollView.self, in: contentView).first)
        let inputField = try #require(firstEditableTextField(in: contentView))
        let inputContainer = try #require(inputField.superview)
        let documentHeight = try #require(scrollView.documentView?.frame.height)
        let scrollTop = NSPoint(x: 0, y: 0)
        let scrollBottomY = documentHeight - scrollView.contentView.bounds.height

        #expect(scrollBottomY > 0)
        scrollView.contentView.scroll(to: scrollTop)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        controller.window?.makeFirstResponder(nil)

        let fieldHitView = try hitView(at: inputField)
        #expect(fieldHitView === inputField)
        #expect(inputField.acceptsFirstMouse(for: nil))
        #expect(abs(scrollView.contentView.bounds.origin.y - scrollTop.y) < 0.001)

        controller.window?.makeFirstResponder(nil)
        let containerHitView = try clickView(
            inputContainer,
            at: NSPoint(x: 4, y: inputContainer.bounds.midY)
        )
        #expect(containerHitView === inputContainer)
        #expect(isConversationInputFocused(inputField))
        #expect(abs(scrollView.contentView.bounds.origin.y - scrollTop.y) < 0.001)

        inputField.stringValue = "Can I ask while scrolled up?"
        let action = try #require(inputField.action)
        #expect(NSApp.sendAction(action, to: inputField.target, from: inputField))
        #expect(runner.requests.last == .init(
            question: "Can I ask while scrolled up?",
            session: AssistantSession(providerID: "codex", rawSessionID: "session-5")
        ))
    }

    @MainActor
    @Test
    func testSettingsThemeSelectionPersistsAndNotifies() throws {
        let suiteName = "DesktopCompanionSettings-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let controller = CompanionSettingsWindowController(userDefaults: defaults)
        var selectedPreset: AppThemePreset?
        controller.onThemeSelected = { preset in
            selectedPreset = preset
        }

        let contentView = try #require(controller.window?.contentView)
        let themePopup = try #require(descendantViews(ofType: NSPopUpButton.self, in: contentView).first)
        themePopup.selectItem(withTitle: AppThemePreset.graphiteDark.title)
        let action = try #require(themePopup.action)
        NSApplication.shared.sendAction(action, to: themePopup.target, from: themePopup)

        #expect(AppThemeStore.selectedPreset(userDefaults: defaults) == .graphiteDark)
        #expect(selectedPreset == .graphiteDark)
        controller.close()
    }
}
