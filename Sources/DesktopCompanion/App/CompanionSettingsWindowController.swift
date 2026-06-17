import AppKit

final class CompanionSettingsWindowController: NSWindowController {
    var onThemeSelected: ((AppThemePreset) -> Void)?

    private let themePopup = NSPopUpButton()
    private let providerPopup = NSPopUpButton()
    private let providerStatusLabel = NSTextField()
    private let textSizePopup = NSPopUpButton()
    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 400),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.title = AppCopy.settingsAction
        window.isReleasedWhenClosed = false

        super.init(window: window)

        window.contentView = makeContentView()
    }

    required init?(coder: NSCoder) {
        nil
    }

    func beginSheet(parentWindow: NSWindow, completion: @escaping () -> Void) {
        guard let window else {
            completion()
            return
        }

        parentWindow.beginSheet(window) { _ in
            completion()
        }
    }

    private func makeContentView() -> NSView {
        let root = NSView()
        root.wantsLayer = true
        root.layer?.backgroundColor = AppTheme.background.cgColor

        // MARK: Appearance section

        let appearanceTitle = AppTheme.label(AppCopy.appearanceTitle, font: AppTypography.modalTitle)
        appearanceTitle.translatesAutoresizingMaskIntoConstraints = false

        let themeLabel = AppTheme.label(AppCopy.themeLabel, font: AppTypography.formLabel, color: AppTheme.secondaryText)
        themeLabel.translatesAutoresizingMaskIntoConstraints = false

        configureThemePopup()
        themePopup.translatesAutoresizingMaskIntoConstraints = false

        let themeRow = rowStack(label: themeLabel, control: themePopup)

        // MARK: Assistant section

        let assistantTitle = AppTheme.label("ASSISTANT", font: AppTypography.modalTitle)
        assistantTitle.translatesAutoresizingMaskIntoConstraints = false

        let providerLabel = AppTheme.label("PROVIDER", font: AppTypography.formLabel, color: AppTheme.secondaryText)
        providerLabel.translatesAutoresizingMaskIntoConstraints = false

        configureProviderPopup()
        providerPopup.translatesAutoresizingMaskIntoConstraints = false

        let providerRow = rowStack(label: providerLabel, control: providerPopup)

        providerStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        providerStatusLabel.isEditable = false
        providerStatusLabel.isBezeled = false
        providerStatusLabel.isBordered = false
        providerStatusLabel.drawsBackground = false
        providerStatusLabel.font = AppTypography.smallLabel
        providerStatusLabel.lineBreakMode = .byTruncatingTail
        refreshProviderStatus()

        // MARK: Chat section

        let chatTitle = AppTheme.label("CHAT", font: AppTypography.modalTitle)
        chatTitle.translatesAutoresizingMaskIntoConstraints = false

        let textSizeLabel = AppTheme.label("TEXT SIZE", font: AppTypography.formLabel, color: AppTheme.secondaryText)
        textSizeLabel.translatesAutoresizingMaskIntoConstraints = false

        configureTextSizePopup()
        textSizePopup.translatesAutoresizingMaskIntoConstraints = false

        let textSizeRow = rowStack(label: textSizeLabel, control: textSizePopup)

        // MARK: Done button

        let doneButton = AppTheme.primaryButton(AppCopy.doneAction, target: self, action: #selector(doneRequested))
        doneButton.translatesAutoresizingMaskIntoConstraints = false

        // MARK: Assemble

        root.addSubview(appearanceTitle)
        root.addSubview(themeRow)
        root.addSubview(assistantTitle)
        root.addSubview(providerRow)
        root.addSubview(providerStatusLabel)
        root.addSubview(chatTitle)
        root.addSubview(textSizeRow)
        root.addSubview(doneButton)

        NSLayoutConstraint.activate([
            appearanceTitle.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            appearanceTitle.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -24),
            appearanceTitle.topAnchor.constraint(equalTo: root.topAnchor, constant: 24),

            themeRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            themeRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            themeRow.topAnchor.constraint(equalTo: appearanceTitle.bottomAnchor, constant: 16),

            assistantTitle.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            assistantTitle.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -24),
            assistantTitle.topAnchor.constraint(equalTo: themeRow.bottomAnchor, constant: 28),

            providerRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            providerRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            providerRow.topAnchor.constraint(equalTo: assistantTitle.bottomAnchor, constant: 16),

            providerStatusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            providerStatusLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            providerStatusLabel.topAnchor.constraint(equalTo: providerRow.bottomAnchor, constant: 6),

            chatTitle.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            chatTitle.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -24),
            chatTitle.topAnchor.constraint(equalTo: providerStatusLabel.bottomAnchor, constant: 28),

            textSizeRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            textSizeRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            textSizeRow.topAnchor.constraint(equalTo: chatTitle.bottomAnchor, constant: 16),

            doneButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            doneButton.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),
            doneButton.widthAnchor.constraint(equalToConstant: 82)
        ])

        return root
    }

    private func rowStack(label: NSTextField, control: NSView) -> NSStackView {
        label.widthAnchor.constraint(equalToConstant: 88).isActive = true
        let stack = NSStackView(views: [label, control])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    // MARK: - Theme

    private func configureThemePopup() {
        themePopup.removeAllItems()
        for preset in AppThemePreset.allCases {
            themePopup.addItem(withTitle: preset.title)
            themePopup.lastItem?.representedObject = preset.rawValue
        }
        themePopup.selectItem(withTitle: AppThemeStore.selectedPreset(userDefaults: userDefaults).title)
        themePopup.font = AppTypography.field
        themePopup.target = self
        themePopup.action = #selector(themeSelected(_:))
        themePopup.heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    @objc private func themeSelected(_ sender: NSPopUpButton) {
        guard let rawValue = sender.selectedItem?.representedObject as? String,
              let preset = AppThemePreset(rawValue: rawValue) else {
            return
        }

        AppThemeStore.save(preset, userDefaults: userDefaults)
        onThemeSelected?(preset)
        window?.contentView?.layer?.backgroundColor = AppTheme.background.cgColor
    }

    // MARK: - Provider

    private func configureProviderPopup() {
        providerPopup.removeAllItems()
        for provider in AssistantProviderRegistry.allProviders() {
            providerPopup.addItem(withTitle: provider.displayName)
            providerPopup.lastItem?.representedObject = provider.id
        }
        let selectedID = userDefaults.string(forKey: AssistantProviderRegistry.selectedProviderIDKey) ?? "codex"
        if let item = providerPopup.itemArray.first(where: { $0.representedObject as? String == selectedID }) {
            providerPopup.select(item)
        }
        providerPopup.font = AppTypography.field
        providerPopup.target = self
        providerPopup.action = #selector(providerSelected(_:))
        providerPopup.heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    @objc private func providerSelected(_ sender: NSPopUpButton) {
        guard let id = sender.selectedItem?.representedObject as? String else {
            return
        }

        AssistantProviderRegistry.saveSelectedProviderID(id, userDefaults: userDefaults)
        refreshProviderStatus()
        NotificationCenter.default.post(name: .conversationPreferencesChanged, object: nil)
    }

    private func refreshProviderStatus() {
        let id = userDefaults.string(forKey: AssistantProviderRegistry.selectedProviderIDKey) ?? "codex"
        guard let provider = AssistantProviderRegistry.allProviders().first(where: { $0.id == id }) else {
            providerStatusLabel.stringValue = ""
            return
        }

        if let path = provider.executablePath() {
            providerStatusLabel.stringValue = "✓ Found at \(path)"
            providerStatusLabel.textColor = AppTheme.secondaryText
        } else {
            let installName = provider.id == "claude" ? "claude" : "codex"
            providerStatusLabel.stringValue = "Not found — install \(installName) CLI"
            providerStatusLabel.textColor = .systemOrange
        }
    }

    // MARK: - Text size

    private func configureTextSizePopup() {
        textSizePopup.removeAllItems()
        for scale in ConversationTextScale.allCases {
            textSizePopup.addItem(withTitle: scale.displayName)
            textSizePopup.lastItem?.representedObject = scale.rawValue
        }
        let current = ConversationTextScaleStore.selectedTextScale(userDefaults: userDefaults)
        if let item = textSizePopup.itemArray.first(where: { $0.representedObject as? String == current.rawValue }) {
            textSizePopup.select(item)
        }
        textSizePopup.font = AppTypography.field
        textSizePopup.target = self
        textSizePopup.action = #selector(textSizeSelected(_:))
        textSizePopup.heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    @objc private func textSizeSelected(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String,
              let scale = ConversationTextScale(rawValue: raw) else {
            return
        }

        ConversationTextScaleStore.save(scale, userDefaults: userDefaults)
        NotificationCenter.default.post(name: .conversationPreferencesChanged, object: nil)
    }

    // MARK: - Done

    @objc private func doneRequested() {
        guard let window else {
            return
        }

        window.sheetParent?.endSheet(window)
    }
}
