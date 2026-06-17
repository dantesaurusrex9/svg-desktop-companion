import AppKit
import ServiceManagement

// MARK: - Shell

/// Top-level window with a navigation sidebar and swappable content sections.
@MainActor
final class AppShellWindowController: NSWindowController {
    // Callbacks wired from AppDelegate
    var onSpawnPackage: ((CompanionPackage) -> Void)?
    var onImportSVG: (() -> Void)?
    var onImportPackage: (() -> Void)?
    /// Called when shell wants to know current active-instance count.
    var activeInstanceCount: (() -> Int)?

    private var section: ShellSection = .library
    private let sidebarView = NSView()
    private let contentContainer = NSView()
    private var currentSectionView: NSView?
    private var navButtons: [ShellSection: NSButton] = [:]

    // Section state shared across reloads
    private var packages: [CompanionPackage] = []
    private var instances: [CompanionInstance] = []

    // Child section view controllers (kept alive)
    private let librarySection = LibrarySectionView()
    private let marketplaceSection = MarketplaceSectionView()
    private let accountSection = AccountSectionView()
    private let settingsSection = SettingsSectionView()

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 580),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = AppCopy.libraryTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.minSize = NSSize(width: 720, height: 460)
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.backgroundColor = AppTheme.background

        super.init(window: window)

        window.contentView = buildContentView()
        window.center()
        wireCallbacks()
    }

    required init?(coder: NSCoder) { nil }

    func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func reload(packages: [CompanionPackage], instances: [CompanionInstance]) {
        self.packages = packages.filter { $0.id != CompanionPackageLoader.legacyUserPackageID }
        self.instances = instances.filter { $0.packageID != CompanionPackageLoader.legacyUserPackageID }
        librarySection.reload(packages: self.packages, instances: self.instances)
        marketplaceSection.reloadInstallStates(libraryPackages: self.packages)
        accountSection.reload(
            libraryCount: self.packages.count,
            activeCount: self.instances.count
        )
    }

    func reloadTheme() {
        window?.backgroundColor = AppTheme.background
        window?.contentView = buildContentView()
        wireCallbacks()
        reload(packages: packages, instances: instances)
        navigate(to: section)
    }

    /// Select the Settings section from outside (e.g. AppDelegate.openSettings).
    func selectSettings() {
        navigate(to: .settings)
    }

    // MARK: - Build

    private func buildContentView() -> NSView {
        let root = NSView()
        root.wantsLayer = true
        root.layer?.backgroundColor = AppTheme.background.cgColor

        sidebarView.wantsLayer = true
        sidebarView.layer?.backgroundColor = AppTheme.backgroundDark.cgColor
        sidebarView.translatesAutoresizingMaskIntoConstraints = false

        contentContainer.wantsLayer = true
        contentContainer.layer?.backgroundColor = AppTheme.background.cgColor
        contentContainer.translatesAutoresizingMaskIntoConstraints = false

        let separator = NSView()
        separator.wantsLayer = true
        separator.layer?.backgroundColor = AppTheme.border.cgColor
        separator.translatesAutoresizingMaskIntoConstraints = false

        buildSidebar(in: sidebarView)

        root.addSubview(sidebarView)
        root.addSubview(separator)
        root.addSubview(contentContainer)

        NSLayoutConstraint.activate([
            sidebarView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sidebarView.topAnchor.constraint(equalTo: root.topAnchor),
            sidebarView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebarView.widthAnchor.constraint(equalToConstant: AppLayout.sidebarWidth),

            separator.leadingAnchor.constraint(equalTo: sidebarView.trailingAnchor),
            separator.topAnchor.constraint(equalTo: root.topAnchor),
            separator.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            separator.widthAnchor.constraint(equalToConstant: 1),

            contentContainer.leadingAnchor.constraint(equalTo: separator.trailingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            contentContainer.topAnchor.constraint(equalTo: root.topAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])

        return root
    }

    private func buildSidebar(in sidebar: NSView) {
        navButtons.removeAll()

        // Navigation items in display order
        let navItems: [(ShellSection, String, String)] = [
            (.library,     AppCopy.companionsTitle, "square.grid.2x2"),
            (.marketplace, AppCopy.marketplaceTitle, "bag.fill"),
            (.account,     AppCopy.accountAction,   "person.crop.circle"),
            (.settings,    AppCopy.settingsAction,  "gearshape.fill")
        ]

        var buttons: [NSButton] = []
        for (sec, title, icon) in navItems {
            let btn = makeSidebarNavButton(title: title, icon: icon, section: sec)
            navButtons[sec] = btn
            buttons.append(btn)
        }

        let navStack = NSStackView(views: buttons)
        navStack.orientation = .vertical
        navStack.alignment = .centerX
        navStack.spacing = AppLayout.sidebarStackSpacing
        navStack.translatesAutoresizingMaskIntoConstraints = false

        sidebar.addSubview(navStack)

        var constraints: [NSLayoutConstraint] = [
            navStack.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: AppLayout.sidebarHorizontalInset),
            navStack.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -AppLayout.sidebarHorizontalInset),
            navStack.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: AppLayout.sidebarTopInset)
        ]
        for btn in buttons {
            constraints.append(btn.widthAnchor.constraint(equalTo: navStack.widthAnchor))
        }
        NSLayoutConstraint.activate(constraints)

        // Set initial active state
        updateNavHighlight(selected: section)
    }

    private func makeSidebarNavButton(title: String, icon: String, section: ShellSection) -> NSButton {
        let btn = AppTheme.sidebarButton(
            title: title,
            systemSymbolName: icon,
            target: self,
            action: #selector(navButtonTapped(_:)),
            fillColor: AppTheme.backgroundDark,
            contentAlignment: .center,
            iconOnly: true
        )
        btn.identifier = NSUserInterfaceItemIdentifier(section.rawValue)
        return btn
    }

    // MARK: - Navigation

    @objc private func navButtonTapped(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue,
              let sec = ShellSection(rawValue: raw) else { return }
        navigate(to: sec)
    }

    func navigate(to newSection: ShellSection) {
        section = newSection
        updateNavHighlight(selected: newSection)
        swapContent(to: view(for: newSection))
    }

    private func updateNavHighlight(selected: ShellSection) {
        for (sec, btn) in navButtons {
            let isSelected = sec == selected
            let tint = isSelected ? AppTheme.accent : AppTheme.secondaryText
            if let cell = btn.cell as? AppRoundedButtonCell {
                cell.fillColor = isSelected ? AppTheme.row : AppTheme.backgroundDark
                cell.borderColor = isSelected ? AppTheme.border : AppTheme.backgroundDark
                cell.titleColor = tint
                cell.disabledTitleColor = AppTheme.secondaryText
            }
            btn.contentTintColor = tint
            btn.needsDisplay = true
        }
    }

    private func swapContent(to newView: NSView) {
        guard newView !== currentSectionView else { return }

        if let old = currentSectionView {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.15
                old.animator().alphaValue = 0
            }, completionHandler: {
                old.removeFromSuperview()
            })
        }

        newView.alphaValue = 0
        newView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(newView)
        NSLayoutConstraint.activate([
            newView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            newView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            newView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            newView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor)
        ])

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            newView.animator().alphaValue = 1
        }
        currentSectionView = newView
    }

    private func view(for section: ShellSection) -> NSView {
        switch section {
        case .library:     return librarySection
        case .marketplace: return marketplaceSection
        case .account:     return accountSection
        case .settings:    return settingsSection
        }
    }

    // MARK: - Wire callbacks

    private func wireCallbacks() {
        librarySection.onSpawnPackage = { [weak self] package in
            self?.onSpawnPackage?(package)
        }
        librarySection.onImportSVG = { [weak self] in
            self?.onImportSVG?()
        }
        librarySection.onImportPackage = { [weak self] in
            self?.onImportPackage?()
        }

        marketplaceSection.libraryPackages = { [weak self] in
            self?.packages ?? []
        }
        marketplaceSection.onInstallComplete = { [weak self] in
            self?.refreshLibraryFromDisk()
        }

        accountSection.libraryCount = { [weak self] in
            self?.packages.count ?? 0
        }
        accountSection.activeCount = { [weak self] in
            self?.instances.count ?? 0
        }
        accountSection.onImportPackage = { [weak self] in
            self?.onImportPackage?()
        }
        accountSection.onExportLibrary = { [weak self] in
            self?.exportLibrary()
        }

        settingsSection.onThemeSelected = { [weak self] _ in
            self?.reloadTheme()
        }
        settingsSection.onSettingsReset = { [weak self] in
            self?.handleSettingsReset()
        }

        // Show initial section
        navigate(to: section)
    }

    // MARK: - Helpers

    private func refreshLibraryFromDisk() {
        let fresh = CompanionPackageLoader.libraryPackages()
        self.packages = fresh
        librarySection.reload(packages: fresh, instances: instances)
        marketplaceSection.reloadInstallStates(libraryPackages: fresh)
        accountSection.reload(libraryCount: fresh.count, activeCount: instances.count)
    }

    private func exportLibrary() {
        guard let parentWindow = window else { return }

        guard let companionsDir = CompanionPackageLoader.userPackagesDirectory else {
            showError("Could not locate Companions folder.")
            return
        }

        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "CompanionsExport"
        panel.prompt = "Export"

        panel.beginSheetModal(for: parentWindow) { [weak self] response in
            guard response == .OK, let dest = panel.url else { return }
            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.copyItem(at: companionsDir, to: dest)
                AppLogger.packages.info("Exported library to \(dest.path, privacy: .public)")
                self?.showInfo("Library exported successfully.")
            } catch {
                AppLogger.packages.error("Library export failed: \(error.localizedDescription, privacy: .public)")
                self?.showError("Export failed: \(error.localizedDescription)")
            }
        }
    }

    private func handleSettingsReset() {
        reloadTheme()
        NotificationCenter.default.post(name: .conversationPreferencesChanged, object: nil)
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.alertStyle = .warning
        if let w = window {
            alert.beginSheetModal(for: w)
        } else {
            alert.runModal()
        }
    }

    private func showInfo(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.alertStyle = .informational
        if let w = window {
            alert.beginSheetModal(for: w)
        } else {
            alert.runModal()
        }
    }
}

// MARK: - Shell sections enum

enum ShellSection: String {
    case library
    case marketplace
    case account
    case settings
}

// MARK: - Section hero header

@MainActor
final class SectionHeroHeaderView: NSView {
    private let gradientLayer = CAGradientLayer()
    private let contentView: NSView

    convenience init(title: String) {
        let titleLabel = AppTheme.label(title, font: AppTypography.pageTitle)
        self.init(contentView: titleLabel)
    }

    init(contentView: NSView) {
        self.contentView = contentView
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        gradientLayer.frame = bounds
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = AppTheme.backgroundDark.cgColor
        gradientLayer.colors = [
            AppTheme.accent.withAlphaComponent(0.15).cgColor,
            NSColor.clear.cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
        layer?.insertSublayer(gradientLayer, at: 0)

        translatesAutoresizingMaskIntoConstraints = false
        contentView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(contentView)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: AppLayout.heroHeaderHeight),
            contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppLayout.contentHorizontalInset),
            contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppLayout.contentHorizontalInset),
            contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ])
    }
}

// MARK: - Library section

/// Adapts the existing package-card grid into a standalone NSView.
@MainActor
final class LibrarySectionView: NSView {
    var onSpawnPackage: ((CompanionPackage) -> Void)?
    var onImportSVG: (() -> Void)?
    var onImportPackage: (() -> Void)?

    private let packageStack = NSStackView()
    private var packages: [CompanionPackage] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) { nil }

    func reload(packages: [CompanionPackage], instances: [CompanionInstance]) {
        self.packages = packages
        rebuildPackageRows(instances: instances)
    }

    // MARK: - Setup

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = AppTheme.background.cgColor
        translatesAutoresizingMaskIntoConstraints = false

        let heroHeader = SectionHeroHeaderView(contentView: buildHeader())

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder

        packageStack.orientation = .vertical
        packageStack.alignment = .leading
        packageStack.spacing = AppLayout.cardStackSpacing
        packageStack.translatesAutoresizingMaskIntoConstraints = false

        let documentView = FlippedDocView()
        documentView.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(packageStack)
        scrollView.documentView = documentView

        addSubview(heroHeader)
        addSubview(scrollView)

        NSLayoutConstraint.activate([
            heroHeader.leadingAnchor.constraint(equalTo: leadingAnchor),
            heroHeader.trailingAnchor.constraint(equalTo: trailingAnchor),
            heroHeader.topAnchor.constraint(equalTo: topAnchor),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppLayout.contentHorizontalInset),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppLayout.contentHorizontalInset),
            scrollView.topAnchor.constraint(equalTo: heroHeader.bottomAnchor, constant: AppLayout.titleToListSpacing),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -AppLayout.contentBottomInset),

            documentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            documentView.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.contentView.heightAnchor),

            packageStack.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            packageStack.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            packageStack.topAnchor.constraint(equalTo: documentView.topAnchor),
            packageStack.bottomAnchor.constraint(lessThanOrEqualTo: documentView.bottomAnchor),
            packageStack.widthAnchor.constraint(equalTo: documentView.widthAnchor)
        ])
    }

    private func buildHeader() -> NSStackView {
        let titleLabel = AppTheme.label(AppCopy.companionsTitle, font: AppTypography.pageTitle)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)

        let importSVGBtn = AppTheme.button(
            AppCopy.importSVGAction,
            systemSymbolName: "square.and.arrow.up",
            target: self,
            action: #selector(importSVGTapped)
        )
        let importPkgBtn = AppTheme.button(
            AppCopy.importPackageAction,
            systemSymbolName: "folder.badge.plus",
            target: self,
            action: #selector(importPackageTapped)
        )
        importSVGBtn.translatesAutoresizingMaskIntoConstraints = false
        importPkgBtn.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [titleLabel, NSView(), importSVGBtn, importPkgBtn])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        // The spacer expands to push buttons right
        if let spacer = stack.arrangedSubviews.first(where: { !($0 is NSButton) && !($0 is NSTextField) }) {
            stack.setCustomSpacing(0, after: titleLabel)
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        }
        return stack
    }

    // MARK: - Actions

    @objc private func importSVGTapped() { onImportSVG?() }
    @objc private func importPackageTapped() { onImportPackage?() }

    // MARK: - Cards

    private func rebuildPackageRows(instances: [CompanionInstance]) {
        packageStack.arrangedSubviews.forEach {
            packageStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        if packages.isEmpty {
            packageStack.addArrangedSubview(makeEmptyState())
            return
        }

        let activeCounts = Dictionary(grouping: instances, by: \.packageID).mapValues { $0.count }
        for package in packages {
            let card = CompanionPackageCardView(
                package: package,
                activeCount: activeCounts[package.id, default: 0]
            )
            card.onSpawn = { [weak self] pkg in self?.onSpawnPackage?(pkg) }
            packageStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: packageStack.widthAnchor).isActive = true
        }
    }

    private func makeEmptyState() -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let msg = AppTheme.label(AppCopy.emptyLibrary, font: AppTypography.sidebarHeader, color: AppTheme.secondaryText)
        msg.alignment = .center
        msg.translatesAutoresizingMaskIntoConstraints = false

        let hint = AppTheme.label(AppCopy.emptyLibraryHint, font: AppTypography.cardDetail, color: AppTheme.secondaryText)
        hint.alignment = .center
        hint.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(msg)
        container.addSubview(hint)
        NSLayoutConstraint.activate([
            msg.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            msg.topAnchor.constraint(equalTo: container.topAnchor, constant: AppLayout.emptyStateTopInset),
            hint.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            hint.topAnchor.constraint(equalTo: msg.bottomAnchor, constant: AppLayout.emptyStateHintSpacing),
            hint.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }
}

// MARK: - Marketplace section

@MainActor
final class MarketplaceSectionView: NSView {
    var libraryPackages: (() -> [CompanionPackage])?
    var onInstallComplete: (() -> Void)?

    private let cardStack = NSStackView()
    private var entries: [MarketplaceCatalogEntry] = []
    private var catalogBaseURL: URL?
    private var isLoading = false
    private let loadingIndicator = NSProgressIndicator()
    private let errorLabel = AppTheme.label("", font: AppTypography.cardDetail, color: .systemOrange)
    private let retryButton = AppTheme.button(AppCopy.retryAction, target: nil, action: nil)

    override init(frame: NSRect) {
        super.init(frame: frame)
        setup()
        loadCatalog()
    }

    required init?(coder: NSCoder) { nil }

    func reloadInstallStates(libraryPackages: [CompanionPackage]) {
        let installedIDs = Set(libraryPackages.map(\.id))
        for case let card as MarketplaceCardView in cardStack.arrangedSubviews {
            card.refreshInstallState(installedIDs: installedIDs)
        }
    }

    // MARK: - Setup

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = AppTheme.background.cgColor
        translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = AppTheme.label(AppCopy.marketplaceTitle, font: AppTypography.pageTitle)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)

        loadingIndicator.style = .spinning
        loadingIndicator.controlSize = .small
        loadingIndicator.isHidden = true
        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false

        errorLabel.translatesAutoresizingMaskIntoConstraints = false
        errorLabel.isHidden = true

        retryButton.target = self
        retryButton.action = #selector(retryTapped)
        retryButton.translatesAutoresizingMaskIntoConstraints = false
        retryButton.isHidden = true

        let heroStack = NSStackView(views: [titleLabel, loadingIndicator])
        heroStack.orientation = .horizontal
        heroStack.alignment = .centerY
        heroStack.spacing = 12
        let heroHeader = SectionHeroHeaderView(contentView: heroStack)

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder

        cardStack.orientation = .vertical
        cardStack.alignment = .leading
        cardStack.spacing = AppLayout.cardStackSpacing
        cardStack.translatesAutoresizingMaskIntoConstraints = false

        let documentView = FlippedDocView()
        documentView.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(cardStack)
        scrollView.documentView = documentView

        addSubview(heroHeader)
        addSubview(errorLabel)
        addSubview(retryButton)
        addSubview(scrollView)

        NSLayoutConstraint.activate([
            heroHeader.leadingAnchor.constraint(equalTo: leadingAnchor),
            heroHeader.trailingAnchor.constraint(equalTo: trailingAnchor),
            heroHeader.topAnchor.constraint(equalTo: topAnchor),

            errorLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppLayout.contentHorizontalInset),
            errorLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -AppLayout.contentHorizontalInset),
            errorLabel.topAnchor.constraint(equalTo: heroHeader.bottomAnchor, constant: 8),

            retryButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppLayout.contentHorizontalInset),
            retryButton.topAnchor.constraint(equalTo: errorLabel.bottomAnchor, constant: 8),
            retryButton.widthAnchor.constraint(equalToConstant: 72),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppLayout.contentHorizontalInset),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppLayout.contentHorizontalInset),
            scrollView.topAnchor.constraint(equalTo: heroHeader.bottomAnchor, constant: AppLayout.titleToListSpacing),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -AppLayout.contentBottomInset),

            documentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            documentView.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.contentView.heightAnchor),

            cardStack.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            cardStack.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            cardStack.topAnchor.constraint(equalTo: documentView.topAnchor),
            cardStack.bottomAnchor.constraint(lessThanOrEqualTo: documentView.bottomAnchor),
            cardStack.widthAnchor.constraint(equalTo: documentView.widthAnchor)
        ])
    }

    // MARK: - Load catalog

    private func loadCatalog() {
        isLoading = true
        loadingIndicator.startAnimation(nil)
        loadingIndicator.isHidden = false
        errorLabel.isHidden = true
        retryButton.isHidden = true

        MarketplaceCatalogLoader.load { [weak self] result in
            guard let self else { return }
            self.isLoading = false
            self.loadingIndicator.stopAnimation(nil)
            self.loadingIndicator.isHidden = true

            switch result {
            case .success(let payload):
                self.entries = payload.catalog.companions
                self.catalogBaseURL = payload.baseURL
                self.rebuildCards()
            case .failure(let error):
                AppLogger.marketplace.error("Catalog load error: \(error.localizedDescription, privacy: .public)")
                self.entries = []
                self.catalogBaseURL = nil
                self.errorLabel.stringValue = AppCopy.marketplaceErrorHint
                self.errorLabel.isHidden = false
                self.retryButton.isHidden = false
                self.rebuildCards()
            }
        }
    }

    @objc private func retryTapped() { loadCatalog() }

    private func rebuildCards() {
        cardStack.arrangedSubviews.forEach {
            cardStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        if entries.isEmpty {
            let emptyLabel = AppTheme.label(AppCopy.emptyMarketplace, font: AppTypography.cardDetail, color: AppTheme.secondaryText)
            emptyLabel.alignment = .center
            emptyLabel.translatesAutoresizingMaskIntoConstraints = false
            let container = NSView()
            container.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(emptyLabel)
            NSLayoutConstraint.activate([
                emptyLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                emptyLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: AppLayout.emptyStateTopInset),
                emptyLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
            cardStack.addArrangedSubview(container)
            return
        }

        let installedIDs = Set((libraryPackages?() ?? []).map(\.id))
        for entry in entries {
            guard let baseURL = catalogBaseURL else { continue }
            let card = MarketplaceCardView(
                entry: entry,
                baseURL: baseURL,
                installedIDs: installedIDs
            )
            card.onInstallComplete = { [weak self] in
                self?.onInstallComplete?()
            }
            cardStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: cardStack.widthAnchor).isActive = true
        }
    }
}

// MARK: - Marketplace card

@MainActor
private final class MarketplaceCardView: RoundedPanelView {
    var onInstallComplete: (() -> Void)?

    private let entry: MarketplaceCatalogEntry
    private let baseURL: URL
    private let installButton: NSButton
    private var trackingArea: NSTrackingArea?

    private enum InstallState {
        case available, installing, installed, update
    }
    private var installState: InstallState = .available

    init(entry: MarketplaceCatalogEntry, baseURL: URL, installedIDs: Set<String>) {
        self.entry = entry
        self.baseURL = baseURL
        self.installButton = AppTheme.primaryButton(AppCopy.installAction, target: nil, action: nil)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        fillColor = AppTheme.row
        build()
        refreshInstallState(installedIDs: installedIDs)
    }

    required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        if let t = trackingArea { removeTrackingArea(t) }
        let t = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self, userInfo: nil
        )
        addTrackingArea(t)
        trackingArea = t
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    func refreshInstallState(installedIDs: Set<String>) {
        let isInstalled = installedIDs.contains(entry.id)
        installState = isInstalled ? .installed : .available
        applyInstallButton()
    }

    private func build() {
        let nameLabel = AppTheme.label(entry.displayName, font: AppTypography.cardTitle)
        let taglineLabel = AppTheme.label(entry.tagline, font: AppTypography.cardDetail, color: AppTheme.secondaryText)

        let textStack = NSStackView(views: [nameLabel, taglineLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = AppLayout.cardTextSpacing
        textStack.translatesAutoresizingMaskIntoConstraints = false

        // SVG preview — load safely
        let previewContainer = NSView()
        previewContainer.translatesAutoresizingMaskIntoConstraints = false

        installButton.target = self
        installButton.action = #selector(installTapped)
        installButton.translatesAutoresizingMaskIntoConstraints = false

        addSubview(textStack)
        addSubview(previewContainer)
        addSubview(installButton)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: AppLayout.cardMinimumHeight),

            previewContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppLayout.cardPreviewSpacing),
            previewContainer.centerYAnchor.constraint(equalTo: centerYAnchor),
            previewContainer.widthAnchor.constraint(equalToConstant: AppLayout.cardPreviewSize),
            previewContainer.heightAnchor.constraint(equalToConstant: AppLayout.cardPreviewSize),

            textStack.leadingAnchor.constraint(equalTo: previewContainer.trailingAnchor, constant: AppLayout.cardPreviewSpacing),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: installButton.leadingAnchor, constant: -AppLayout.cardActionSpacing),

            installButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppLayout.cardActionTrailingInset),
            installButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            installButton.widthAnchor.constraint(equalToConstant: AppLayout.actionControlWidth),
            installButton.heightAnchor.constraint(equalToConstant: AppLayout.buttonHeight)
        ])

        // Async SVG load
        loadPreview(into: previewContainer)
    }

    private func loadPreview(into container: NSView) {
        let svgURL = baseURL.appendingPathComponent(entry.svg)
        guard let markup = try? CompanionAsset.safeSVGMarkup(from: svgURL),
              CompanionAsset.isUsableCompanionSVG(markup) else {
            return
        }

        // Build a temporary package-like view using a CompanionPackage stub
        let tempFolder = svgURL.deletingLastPathComponent()
        guard let pkg = try? CompanionPackageLoader.loadPackage(from: tempFolder) else {
            return
        }

        let preview = SVGCompanionView(package: pkg, animationPreset: pkg.animationPreset)
        preview.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(preview)
        NSLayoutConstraint.activate([
            preview.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            preview.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            preview.topAnchor.constraint(equalTo: container.topAnchor),
            preview.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }

    private func applyInstallButton() {
        switch installState {
        case .available:
            installButton.title = AppCopy.installAction
            installButton.isEnabled = true
        case .installing:
            installButton.title = "…"
            installButton.isEnabled = false
        case .installed:
            installButton.title = AppCopy.installedAction
            installButton.isEnabled = false
        case .update:
            installButton.title = AppCopy.updateAction
            installButton.isEnabled = true
        }
    }

    @objc private func installTapped() {
        switch installState {
        case .available:
            performInstall(replacing: false)
        case .update:
            performInstall(replacing: true)
        default:
            break
        }
    }

    private func performInstall(replacing: Bool) {
        installState = .installing
        applyInstallButton()

        let svgURL = baseURL.appendingPathComponent(entry.svg)
        let manifestURL = baseURL.appendingPathComponent(entry.manifest)
        let entryID = entry.id

        AppLogger.marketplace.info("Starting install: \(entryID, privacy: .public)")

        Task.detached(priority: .userInitiated) {
            do {
                // Build a temp folder with companion.json + companion.svg.
                // Both file:// and https:// baseURLs are supported.
                let tempDir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("marketplace-\(entryID)-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: tempDir) }

                let destSVG = tempDir.appendingPathComponent("companion.svg")
                let destManifest = tempDir.appendingPathComponent("companion.json")
                try await fetchFileData(from: svgURL).write(to: destSVG)
                try await fetchFileData(from: manifestURL).write(to: destManifest)

                if replacing {
                    _ = try CompanionPackageInstaller.replacePackageFolder(sourceFolderURL: tempDir)
                } else {
                    _ = try CompanionPackageInstaller.installPackageFolder(sourceFolderURL: tempDir)
                }

                let installCount = UserDefaults.standard.integer(forKey: AppUserDefaultsKeys.marketplaceInstallCount)
                UserDefaults.standard.set(installCount + 1, forKey: AppUserDefaultsKeys.marketplaceInstallCount)

                AppLogger.marketplace.info("Install complete: \(entryID, privacy: .public)")

                await MainActor.run { [weak self] in
                    self?.installState = .installed
                    self?.applyInstallButton()
                    self?.onInstallComplete?()
                }
            } catch CompanionPackageError.packageAlreadyInstalled {
                AppLogger.marketplace.info("Package already installed: \(entryID, privacy: .public)")
                await MainActor.run { [weak self] in
                    self?.installState = .installed
                    self?.applyInstallButton()
                }
            } catch {
                AppLogger.marketplace.error("Install failed \(entryID, privacy: .public): \(error.localizedDescription, privacy: .public)")
                await MainActor.run { [weak self] in
                    self?.installState = .available
                    self?.applyInstallButton()
                }
            }
        }
    }
}

// MARK: - Account section

@MainActor
final class AccountSectionView: NSView {
    var libraryCount: (() -> Int)?
    var activeCount: (() -> Int)?
    var onImportPackage: (() -> Void)?
    var onExportLibrary: (() -> Void)?

    private var nameField = NSTextField()
    private let libraryCountLabel = AppTheme.label("0", font: AppTypography.cardTitle)
    private let activeCountLabel = AppTheme.label("0", font: AppTypography.cardTitle)
    private let marketplaceCountLabel = AppTheme.label("0", font: AppTypography.cardTitle)
    private let avatarView = AvatarDiscView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) { nil }

    func reload(libraryCount: Int, activeCount: Int) {
        libraryCountLabel.stringValue = "\(libraryCount)"
        activeCountLabel.stringValue = "\(activeCount)"
        let mkt = UserDefaults.standard.integer(forKey: AppUserDefaultsKeys.marketplaceInstallCount)
        marketplaceCountLabel.stringValue = "\(mkt)"
        // Refresh avatar initials
        let name = UserDefaults.standard.string(forKey: AppUserDefaultsKeys.accountName) ?? "Companion Keeper"
        avatarView.name = name
    }

    // MARK: - Setup

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = AppTheme.background.cgColor
        translatesAutoresizingMaskIntoConstraints = false

        let heroHeader = SectionHeroHeaderView(title: "ACCOUNT")

        // Avatar + name row
        let savedName = UserDefaults.standard.string(forKey: AppUserDefaultsKeys.accountName) ?? "Companion Keeper"
        avatarView.name = savedName
        avatarView.translatesAutoresizingMaskIntoConstraints = false

        let namePill = AppTheme.pillField(placeholder: "Your name")
        nameField = namePill.field
        nameField.stringValue = savedName
        nameField.isEditable = true
        nameField.target = self
        nameField.action = #selector(nameSaved)
        namePill.container.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let nameLabel = AppTheme.label("NAME", font: AppTypography.formLabel, color: AppTheme.secondaryText)
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        let profileCard = buildProfileCard(avatar: avatarView, label: nameLabel, field: namePill.container)
        profileCard.translatesAutoresizingMaskIntoConstraints = false

        // Stats row
        let statsCard = buildStatsCard()
        statsCard.translatesAutoresizingMaskIntoConstraints = false

        // Actions
        let actionsCard = buildActionsCard()
        actionsCard.translatesAutoresizingMaskIntoConstraints = false

        let contentStack = NSStackView(views: [profileCard, statsCard, actionsCard])
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 20
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(heroHeader)
        addSubview(contentStack)
        NSLayoutConstraint.activate([
            heroHeader.leadingAnchor.constraint(equalTo: leadingAnchor),
            heroHeader.trailingAnchor.constraint(equalTo: trailingAnchor),
            heroHeader.topAnchor.constraint(equalTo: topAnchor),

            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppLayout.contentHorizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppLayout.contentHorizontalInset),
            contentStack.topAnchor.constraint(equalTo: heroHeader.bottomAnchor, constant: AppLayout.titleToListSpacing),

            profileCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor),
            statsCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor),
            actionsCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor)
        ])

        reload(libraryCount: 0, activeCount: 0)
    }

    private func buildProfileCard(avatar: NSView, label: NSTextField, field: NSView) -> NSView {
        let card = RoundedPanelView()
        card.fillColor = AppTheme.row
        card.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [avatar, label, field])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(row)
        NSLayoutConstraint.activate([
            avatar.widthAnchor.constraint(equalToConstant: 40),
            avatar.heightAnchor.constraint(equalToConstant: 40),

            row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            row.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            row.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
        ])
        return card
    }

    private func buildStatsCard() -> NSView {
        let card = RoundedPanelView()
        card.fillColor = AppTheme.row
        card.translatesAutoresizingMaskIntoConstraints = false

        let sectionLabel = AppTheme.label("STATS", font: AppTypography.sectionLabel, color: AppTheme.secondaryText)
        sectionLabel.translatesAutoresizingMaskIntoConstraints = false

        func statView(label: String, valueLabel: NSTextField) -> NSView {
            let lbl = AppTheme.label(label, font: AppTypography.formLabel, color: AppTheme.secondaryText)
            valueLabel.translatesAutoresizingMaskIntoConstraints = false
            let stack = NSStackView(views: [lbl, valueLabel])
            stack.orientation = .horizontal
            stack.alignment = .centerY
            stack.spacing = 8
            return stack
        }

        libraryCountLabel.translatesAutoresizingMaskIntoConstraints = false
        activeCountLabel.translatesAutoresizingMaskIntoConstraints = false
        marketplaceCountLabel.translatesAutoresizingMaskIntoConstraints = false

        let installed = statView(label: "Installed", valueLabel: libraryCountLabel)
        let active = statView(label: "Active", valueLabel: activeCountLabel)
        let marketInstalls = statView(label: "Marketplace Installs", valueLabel: marketplaceCountLabel)

        let statsStack = NSStackView(views: [installed, active, marketInstalls])
        statsStack.orientation = .vertical
        statsStack.alignment = .leading
        statsStack.spacing = 8
        statsStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(sectionLabel)
        card.addSubview(statsStack)

        NSLayoutConstraint.activate([
            sectionLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            sectionLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),

            statsStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            statsStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            statsStack.topAnchor.constraint(equalTo: sectionLabel.bottomAnchor, constant: 8),
            statsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
        ])
        return card
    }

    private func buildActionsCard() -> NSView {
        let card = RoundedPanelView()
        card.fillColor = AppTheme.row
        card.translatesAutoresizingMaskIntoConstraints = false

        let sectionLabel = AppTheme.label("DATA", font: AppTypography.sectionLabel, color: AppTheme.secondaryText)
        sectionLabel.translatesAutoresizingMaskIntoConstraints = false

        let openFolderBtn = AppTheme.button(AppCopy.openSupportFolderAction, target: self, action: #selector(openSupportFolder))
        openFolderBtn.translatesAutoresizingMaskIntoConstraints = false

        let exportBtn = AppTheme.button(AppCopy.exportLibraryAction, target: self, action: #selector(exportLibrary))
        exportBtn.translatesAutoresizingMaskIntoConstraints = false

        let importBtn = AppTheme.button(AppCopy.importPackageShortAction, target: self, action: #selector(importPackage))
        importBtn.translatesAutoresizingMaskIntoConstraints = false

        let btnStack = NSStackView(views: [openFolderBtn, exportBtn, importBtn])
        btnStack.orientation = .horizontal
        btnStack.alignment = .centerY
        btnStack.spacing = 8
        btnStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(sectionLabel)
        card.addSubview(btnStack)

        NSLayoutConstraint.activate([
            sectionLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            sectionLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),

            btnStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            btnStack.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -16),
            btnStack.topAnchor.constraint(equalTo: sectionLabel.bottomAnchor, constant: 8),
            btnStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
        ])
        return card
    }

    // MARK: - Actions

    @objc private func nameSaved() {
        let name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let final = name.isEmpty ? "Companion Keeper" : name
        UserDefaults.standard.set(final, forKey: AppUserDefaultsKeys.accountName)
        avatarView.name = final
    }

    @objc private func openSupportFolder() {
        guard let url = DesktopCompanionPaths.applicationSupportDirectoryURL else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func exportLibrary() {
        onExportLibrary?()
    }

    @objc private func importPackage() {
        onImportPackage?()
    }
}

// MARK: - Avatar disc

@MainActor
final class AvatarDiscView: NSView {
    var name: String = "" {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = min(bounds.width, bounds.height) / 2
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let path = NSBezierPath(ovalIn: NSRect(
            x: center.x - radius, y: center.y - radius,
            width: radius * 2, height: radius * 2
        ))
        AppTheme.accent.setFill()
        path.fill()

        let initials = avatarInitials(from: name)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: radius * 0.55, weight: .semibold),
            .foregroundColor: NSColor.black
        ]
        let str = NSAttributedString(string: initials, attributes: attrs)
        let size = str.size()
        str.draw(at: NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
    }

    private func avatarInitials(from name: String) -> String {
        let words = name.split(separator: " ").map(String.init)
        let letters = words.prefix(2).compactMap(\.first).map(String.init)
        return letters.joined().uppercased()
    }
}

// MARK: - Settings section

@MainActor
final class SettingsSectionView: NSView {
    var onThemeSelected: ((AppThemePreset) -> Void)?
    var onSettingsReset: (() -> Void)?

    private let themePopup = NSPopUpButton()
    private let providerPopup = NSPopUpButton()
    private let providerStatusLabel = NSTextField()
    private let textSizePopup = NSPopUpButton()
    private let launchAtLoginCheckbox = NSButton(checkboxWithTitle: "Launch at Login", target: nil, action: nil)
    private let typingReactionsCheckbox = NSButton(checkboxWithTitle: "Typing Reactions", target: nil, action: nil)
    private let defaultLayerPopup = NSPopUpButton()
    private var catalogURLField = NSTextField()
    private let catalogURLErrorLabel = AppTheme.label("", font: AppTypography.cardDetail, color: .systemOrange)
    private var userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Setup

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = AppTheme.background.cgColor
        translatesAutoresizingMaskIntoConstraints = false

        let heroHeader = SectionHeroHeaderView(title: AppCopy.settingsAction)

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let documentView = FlippedDocView()
        documentView.translatesAutoresizingMaskIntoConstraints = false

        let content = buildContent()
        content.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(content)
        scrollView.documentView = documentView

        addSubview(heroHeader)
        addSubview(scrollView)

        NSLayoutConstraint.activate([
            heroHeader.leadingAnchor.constraint(equalTo: leadingAnchor),
            heroHeader.trailingAnchor.constraint(equalTo: trailingAnchor),
            heroHeader.topAnchor.constraint(equalTo: topAnchor),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: heroHeader.bottomAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            documentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            documentView.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.contentView.heightAnchor),

            content.leadingAnchor.constraint(equalTo: documentView.leadingAnchor, constant: AppLayout.contentHorizontalInset),
            content.trailingAnchor.constraint(equalTo: documentView.trailingAnchor, constant: -AppLayout.contentHorizontalInset),
            content.topAnchor.constraint(equalTo: documentView.topAnchor, constant: AppLayout.titleToListSpacing),
            content.bottomAnchor.constraint(lessThanOrEqualTo: documentView.bottomAnchor, constant: -AppLayout.contentBottomInset)
        ])
    }

    private func buildContent() -> NSView {
        // MARK: Appearance
        let appearanceHeader = sectionHeader("APPEARANCE")
        configureThemePopup()
        let themeRow = formRow(label: "THEME", control: themePopup)

        // MARK: Assistant
        let assistantHeader = sectionHeader("ASSISTANT")
        configureProviderPopup()
        let providerRow = formRow(label: "PROVIDER", control: providerPopup)
        providerStatusLabel.isEditable = false
        providerStatusLabel.isBezeled = false
        providerStatusLabel.isBordered = false
        providerStatusLabel.drawsBackground = false
        providerStatusLabel.font = AppTypography.smallLabel
        providerStatusLabel.lineBreakMode = .byTruncatingTail
        providerStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        refreshProviderStatus()

        // MARK: Chat
        let chatHeader = sectionHeader("CHAT")
        configureTextSizePopup()
        let textSizeRow = formRow(label: "TEXT SIZE", control: textSizePopup)

        // MARK: Behaviour
        let behaviourHeader = sectionHeader("BEHAVIOUR")

        launchAtLoginCheckbox.target = self
        launchAtLoginCheckbox.action = #selector(launchAtLoginToggled)
        launchAtLoginCheckbox.font = AppTypography.formLabel
        launchAtLoginCheckbox.contentTintColor = AppTheme.text
        refreshLaunchAtLogin()

        typingReactionsCheckbox.target = self
        typingReactionsCheckbox.action = #selector(typingReactionsToggled)
        typingReactionsCheckbox.font = AppTypography.formLabel
        typingReactionsCheckbox.contentTintColor = AppTheme.text
        let typingOn = userDefaults.object(forKey: AppUserDefaultsKeys.typingReactionsEnabled) as? Bool ?? true
        typingReactionsCheckbox.state = typingOn ? .on : .off

        configureDefaultLayerPopup()
        let defaultLayerRow = formRow(label: "DEFAULT LAYER", control: defaultLayerPopup)

        // MARK: Marketplace
        let marketplaceHeader = sectionHeader("MARKETPLACE")
        let catalogURLPill = AppTheme.pillField(placeholder: "https://... (leave blank for bundled)")
        catalogURLField = catalogURLPill.field
        catalogURLField.isEditable = true
        catalogURLField.stringValue = userDefaults.string(forKey: AppUserDefaultsKeys.marketplaceCatalogURL) ?? ""
        catalogURLField.target = self
        catalogURLField.action = #selector(catalogURLChanged)
        catalogURLPill.container.setContentHuggingPriority(.defaultLow, for: .horizontal)

        catalogURLErrorLabel.isHidden = true
        catalogURLErrorLabel.translatesAutoresizingMaskIntoConstraints = false

        let catalogURLRow = formRow(label: "CATALOG URL", control: catalogURLPill.container)

        // MARK: Reset
        let resetButton = AppTheme.button(AppCopy.resetSettingsAction, target: self, action: #selector(resetAllSettings))
        resetButton.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [
            appearanceHeader, themeRow,
            assistantHeader, providerRow, providerStatusLabel,
            chatHeader, textSizeRow,
            behaviourHeader,
            launchAtLoginCheckbox,
            typingReactionsCheckbox,
            defaultLayerRow,
            marketplaceHeader, catalogURLRow, catalogURLErrorLabel,
            resetButton
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.setCustomSpacing(20, after: themeRow)
        stack.setCustomSpacing(20, after: providerStatusLabel)
        stack.setCustomSpacing(20, after: textSizeRow)
        stack.setCustomSpacing(20, after: defaultLayerRow)
        stack.setCustomSpacing(20, after: catalogURLErrorLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false

        for view in [themeRow, providerRow, textSizeRow, defaultLayerRow, catalogURLRow] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        return stack
    }

    private func sectionHeader(_ text: String) -> NSTextField {
        let lbl = AppTheme.label(text, font: AppTypography.sectionLabel, color: AppTheme.secondaryText)
        lbl.translatesAutoresizingMaskIntoConstraints = false
        return lbl
    }

    private func formRow(label: String, control: NSView) -> NSStackView {
        let lbl = AppTheme.label(label, font: AppTypography.formLabel, color: AppTheme.secondaryText)
        lbl.widthAnchor.constraint(equalToConstant: 120).isActive = true
        let stack = NSStackView(views: [lbl, control])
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
              let preset = AppThemePreset(rawValue: rawValue) else { return }
        AppThemeStore.save(preset, userDefaults: userDefaults)
        onThemeSelected?(preset)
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
        guard let id = sender.selectedItem?.representedObject as? String else { return }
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
            providerStatusLabel.stringValue = "Found at \(path)"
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
              let scale = ConversationTextScale(rawValue: raw) else { return }
        ConversationTextScaleStore.save(scale, userDefaults: userDefaults)
        NotificationCenter.default.post(name: .conversationPreferencesChanged, object: nil)
    }

    // MARK: - Launch at Login

    private func refreshLaunchAtLogin() {
        if #available(macOS 13, *) {
            let status = SMAppService.mainApp.status
            launchAtLoginCheckbox.state = (status == .enabled) ? .on : .off
        }
    }

    @objc private func launchAtLoginToggled() {
        if #available(macOS 13, *) {
            let enable = launchAtLoginCheckbox.state == .on
            do {
                if enable {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                refreshLaunchAtLogin()
            } catch {
                AppLogger.packages.error("Launch-at-login toggle failed: \(error.localizedDescription, privacy: .public)")
                // Show error inline and revert
                launchAtLoginCheckbox.state = enable ? .off : .on
                // Note: SMAppService may fail when running as a bare binary (not .app bundle);
                // the checkbox reverts to prevent a misleading state.
            }
        }
    }

    // MARK: - Typing reactions

    @objc private func typingReactionsToggled() {
        let enabled = typingReactionsCheckbox.state == .on
        userDefaults.set(enabled, forKey: AppUserDefaultsKeys.typingReactionsEnabled)
    }

    // MARK: - Default layer

    private func configureDefaultLayerPopup() {
        defaultLayerPopup.removeAllItems()
        for mode in CompanionLayerMode.allCases {
            defaultLayerPopup.addItem(withTitle: mode.title)
            defaultLayerPopup.lastItem?.representedObject = mode.rawValue
        }
        let current = userDefaults.string(forKey: AppUserDefaultsKeys.defaultLayerMode) ?? CompanionLayerMode.alwaysOnTop.rawValue
        if let item = defaultLayerPopup.itemArray.first(where: { $0.representedObject as? String == current }) {
            defaultLayerPopup.select(item)
        }
        defaultLayerPopup.font = AppTypography.field
        defaultLayerPopup.target = self
        defaultLayerPopup.action = #selector(defaultLayerSelected(_:))
        defaultLayerPopup.heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    @objc private func defaultLayerSelected(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String else { return }
        userDefaults.set(raw, forKey: AppUserDefaultsKeys.defaultLayerMode)
    }

    // MARK: - Catalog URL

    @objc private func catalogURLChanged() {
        let value = catalogURLField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty {
            userDefaults.removeObject(forKey: AppUserDefaultsKeys.marketplaceCatalogURL)
            catalogURLErrorLabel.isHidden = true
        } else if URL(string: value)?.scheme?.hasPrefix("http") == true {
            userDefaults.set(value, forKey: AppUserDefaultsKeys.marketplaceCatalogURL)
            catalogURLErrorLabel.isHidden = true
        } else {
            catalogURLErrorLabel.stringValue = "Invalid URL — must start with http(s)://"
            catalogURLErrorLabel.isHidden = false
        }
    }

    // MARK: - Reset

    @objc private func resetAllSettings() {
        let alert = NSAlert()
        alert.messageText = "Reset All Settings?"
        alert.informativeText = "This will restore all app settings to defaults. Active companions will not be affected."
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning

        let response: NSApplication.ModalResponse
        if let window = self.window {
            response = alert.runModal()
            _ = window  // suppress warning
        } else {
            response = alert.runModal()
        }

        guard response == .alertFirstButtonReturn else { return }

        for key in AppUserDefaultsKeys.all {
            userDefaults.removeObject(forKey: key)
        }

        // Refresh own UI to reflect defaults
        configureThemePopup()
        configureProviderPopup()
        configureTextSizePopup()
        configureDefaultLayerPopup()
        refreshProviderStatus()
        refreshLaunchAtLogin()
        typingReactionsCheckbox.state = .on
        catalogURLField.stringValue = ""
        catalogURLErrorLabel.isHidden = true

        onSettingsReset?()
    }
}

// MARK: - CompanionPackageCardView (moved from CompanionLibraryWindowController)
// Kept as a local type in this file for the library section.

@MainActor
final class CompanionPackageCardView: RoundedPanelView {
    var onSpawn: ((CompanionPackage) -> Void)?
    private let package: CompanionPackage
    private let previewView: SVGCompanionView
    private var cardTrackingArea: NSTrackingArea?

    init(package: CompanionPackage, activeCount: Int) {
        self.package = package
        self.previewView = SVGCompanionView(package: package, animationPreset: package.animationPreset)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setup(activeCount: activeCount)
    }

    required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        if let cardTrackingArea { removeTrackingArea(cardTrackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self, userInfo: nil
        )
        addTrackingArea(area)
        cardTrackingArea = area
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    private func setup(activeCount: Int) {
        fillColor = AppTheme.row

        let nameLabel = AppTheme.label(package.displayName, font: AppTypography.cardTitle)
        let detailLabel = AppTheme.label(detailText, font: AppTypography.cardDetail, color: AppTheme.secondaryText)
        let activeBadge = badge(text: AppCopy.activeCount(activeCount))
        let previewView = self.previewView

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = AppLayout.cardTextSpacing
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(nameLabel)
        textStack.addArrangedSubview(detailLabel)

        let actionStack = NSStackView()
        actionStack.orientation = .horizontal
        actionStack.alignment = .centerY
        actionStack.spacing = AppLayout.actionStackSpacing
        actionStack.translatesAutoresizingMaskIntoConstraints = false
        actionStack.addArrangedSubview(activeBadge)

        let supportedStates = previewView.supportedAnimationStates
        for state in CompanionAnimationState.allCases {
            let isSupported = supportedStates.contains(state)
            let button = AppTheme.previewButton(
                state.title,
                systemSymbolName: previewSymbolName(for: state),
                target: self,
                action: #selector(previewRequested(_:))
            )
            button.identifier = NSUserInterfaceItemIdentifier(state.rawValue)
            button.isEnabled = isSupported
            button.toolTip = previewTooltip(for: state, isSupported: isSupported)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.widthAnchor.constraint(equalToConstant: AppLayout.actionControlWidth).isActive = true
            actionStack.addArrangedSubview(button)
        }

        let spawnButton = AppTheme.primaryButton(AppCopy.spawnAction, target: self, action: #selector(spawnRequested))
        spawnButton.translatesAutoresizingMaskIntoConstraints = false
        previewView.translatesAutoresizingMaskIntoConstraints = false
        actionStack.addArrangedSubview(spawnButton)

        addSubview(textStack)
        addSubview(previewView)
        addSubview(actionStack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: AppLayout.cardMinimumHeight),

            textStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppLayout.cardTextLeadingInset),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: previewView.leadingAnchor, constant: -AppLayout.cardPreviewSpacing),

            previewView.trailingAnchor.constraint(equalTo: actionStack.leadingAnchor, constant: -AppLayout.cardActionSpacing),
            previewView.centerYAnchor.constraint(equalTo: centerYAnchor),
            previewView.widthAnchor.constraint(equalToConstant: AppLayout.cardPreviewSize),
            previewView.heightAnchor.constraint(equalToConstant: AppLayout.cardPreviewSize),

            actionStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppLayout.cardActionTrailingInset),
            actionStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            spawnButton.widthAnchor.constraint(equalToConstant: AppLayout.actionControlWidth),
            spawnButton.heightAnchor.constraint(equalToConstant: AppLayout.buttonHeight)
        ])
    }

    private var detailText: String {
        "\(sourceText) - \(package.animationPreset.title)"
    }

    private func previewSymbolName(for state: CompanionAnimationState) -> String {
        switch state {
        case .typing: "keyboard.fill"
        case .thinking: "brain.head.profile"
        case .celebrating: "star.fill"
        case .raging: "bolt.fill"
        }
    }

    private func previewTooltip(for state: CompanionAnimationState, isSupported: Bool) -> String {
        isSupported
            ? "Preview \(state.title.lowercased()) animation"
            : "\(package.animationPreset.title) does not support \(state.title.lowercased()) animation"
    }

    private func badge(text: String) -> NSView {
        let badge = RoundedPanelView()
        badge.fillColor = AppTheme.rowSecondary
        badge.translatesAutoresizingMaskIntoConstraints = false
        let label = AppTheme.label(text, font: AppTypography.badge, color: AppTheme.secondaryText)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(label)
        NSLayoutConstraint.activate([
            badge.heightAnchor.constraint(equalToConstant: AppLayout.buttonHeight),
            badge.widthAnchor.constraint(equalToConstant: AppLayout.actionControlWidth),
            label.leadingAnchor.constraint(equalTo: badge.leadingAnchor, constant: AppLayout.activeBadgeHorizontalInset),
            label.trailingAnchor.constraint(equalTo: badge.trailingAnchor, constant: -AppLayout.activeBadgeHorizontalInset),
            label.centerYAnchor.constraint(equalTo: badge.centerYAnchor)
        ])
        return badge
    }

    private var sourceText: String {
        if package.id == CompanionPackageLoader.legacyUserPackageID { return "Legacy Override" }
        if package.folderURL.path.contains("/Application Support/") { return "Installed" }
        return "Bundled"
    }

    @objc private func spawnRequested() { onSpawn?(package) }

    @objc private func previewRequested(_ sender: NSButton) {
        guard let rawValue = sender.identifier?.rawValue,
              let state = CompanionAnimationState(rawValue: rawValue) else { return }
        previewView.playAnimation(state)
    }
}

// MARK: - Shared utilities

/// Flipped document view for scroll views
final class FlippedDocView: NSView {
    override var isFlipped: Bool { true }
}

/// Download data from a URL, handling both file:// and https:// schemes.
private func fetchFileData(from url: URL) async throws -> Data {
    if url.isFileURL {
        return try Data(contentsOf: url)
    }

    let (data, response) = try await URLSession.shared.data(from: url)
    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
        throw URLError(.badServerResponse)
    }
    return data
}
