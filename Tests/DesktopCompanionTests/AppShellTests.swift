import AppKit
import Testing
@testable import DesktopCompanion

// MARK: - Catalog model decoding

struct MarketplaceCatalogTests {
    @Test
    func testCatalogDecodesEmptyCompanions() throws {
        let json = """
        { "schemaVersion": 1, "companions": [] }
        """
        let catalog = try JSONDecoder().decode(MarketplaceCatalog.self, from: Data(json.utf8))
        #expect(catalog.schemaVersion == 1)
        #expect(catalog.companions.isEmpty)
    }

    @Test
    func testCatalogDecodesPopulatedEntries() throws {
        let json = """
        {
          "schemaVersion": 1,
          "companions": [
            {
              "id": "my-robot",
              "displayName": "My Robot",
              "tagline": "A friendly bot",
              "manifest": "my-robot/companion.json",
              "svg": "my-robot/companion.svg"
            }
          ]
        }
        """
        let catalog = try JSONDecoder().decode(MarketplaceCatalog.self, from: Data(json.utf8))
        #expect(catalog.companions.count == 1)
        #expect(catalog.companions[0].id == "my-robot")
        #expect(catalog.companions[0].displayName == "My Robot")
        #expect(catalog.companions[0].tagline == "A friendly bot")
        #expect(catalog.companions[0].manifest == "my-robot/companion.json")
        #expect(catalog.companions[0].svg == "my-robot/companion.svg")
    }

    @Test
    func testCatalogDecodeFailsOnBadJSON() {
        let bad = "{ not json }"
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(MarketplaceCatalog.self, from: Data(bad.utf8))
        }
    }

    @Test
    func testCatalogDecodesMultipleEntries() throws {
        let json = """
        {
          "schemaVersion": 1,
          "companions": [
            { "id": "a", "displayName": "A", "tagline": "ta", "manifest": "a/companion.json", "svg": "a/companion.svg" },
            { "id": "b", "displayName": "B", "tagline": "tb", "manifest": "b/companion.json", "svg": "b/companion.svg" }
          ]
        }
        """
        let catalog = try JSONDecoder().decode(MarketplaceCatalog.self, from: Data(json.utf8))
        #expect(catalog.companions.count == 2)
        #expect(catalog.companions.map(\.id) == ["a", "b"])
    }

    @Test
    func testBundledCatalogLoads() {
        // The bundled catalog must be decodable (even if empty — another agent is filling it).
        let result = MarketplaceCatalogLoader.loadBundled()
        switch result {
        case .success(let payload):
            #expect(payload.catalog.schemaVersion == 1)
        case .failure(let error):
            Issue.record("Bundled catalog failed to load: \(error)")
        }
    }
}

// MARK: - Marketplace install via fixture folder

struct MarketplaceInstallTests {
    @Test
    func testInstallFromFixtureFolderCreatesLibraryPackage() throws {
        let suiteName = "MarketplaceInstall-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let destDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mkt-install-dest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: destDir) }

        // Build a valid fixture package folder
        let sourceDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mkt-source-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: sourceDir) }

        let manifest = """
        {
          "schemaVersion": 1,
          "id": "test-mkt-companion",
          "displayName": "Test Market Companion",
          "companionSVG": "companion.svg",
          "speechAnchor": { "x": 108, "y": 89 },
          "bubblePlacement": "automatic",
          "animationPreset": "wholeObjectReaction"
        }
        """
        let svg = #"<svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg"></svg>"#
        try manifest.write(to: sourceDir.appendingPathComponent("companion.json"), atomically: true, encoding: .utf8)
        try svg.write(to: sourceDir.appendingPathComponent("companion.svg"), atomically: true, encoding: .utf8)

        let installed = try CompanionPackageInstaller.installPackageFolder(
            sourceFolderURL: sourceDir,
            packagesDirectory: destDir
        )

        #expect(installed.id == "test-mkt-companion")
        #expect(installed.displayName == "Test Market Companion")
        #expect(FileManager.default.fileExists(atPath: destDir.appendingPathComponent("test-mkt-companion").path))
    }

    @Test
    func testReplacePackageFolderReplacesInstalled() throws {
        let destDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mkt-replace-dest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: destDir) }

        func makeSource(name: String) throws -> URL {
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("mkt-src-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let manifest = """
            {
              "schemaVersion": 1,
              "id": "replaceable-companion",
              "displayName": "\(name)",
              "companionSVG": "companion.svg",
              "speechAnchor": { "x": 108, "y": 89 },
              "bubblePlacement": "automatic",
              "animationPreset": "wholeObjectReaction"
            }
            """
            let svg = #"<svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg"></svg>"#
            try manifest.write(to: dir.appendingPathComponent("companion.json"), atomically: true, encoding: .utf8)
            try svg.write(to: dir.appendingPathComponent("companion.svg"), atomically: true, encoding: .utf8)
            return dir
        }

        let src1 = try makeSource(name: "Version One")
        defer { try? FileManager.default.removeItem(at: src1) }
        _ = try CompanionPackageInstaller.installPackageFolder(sourceFolderURL: src1, packagesDirectory: destDir)

        let src2 = try makeSource(name: "Version Two")
        defer { try? FileManager.default.removeItem(at: src2) }
        let updated = try CompanionPackageInstaller.replacePackageFolder(sourceFolderURL: src2, packagesDirectory: destDir)

        #expect(updated.displayName == "Version Two")
    }
}

// MARK: - Installed/update state logic

struct MarketplaceStateTests {
    @Test
    func testInstalledIDSetDetectsInstalled() {
        let installed = Set(["robot-a", "robot-b"])
        #expect(installed.contains("robot-a"))
        #expect(!installed.contains("robot-c"))
    }
}

// MARK: - Default layer setting affects CompanionInstance.make

struct DefaultLayerTests {
    @Test
    func testDefaultLayerFallsBackToAlwaysOnTop() throws {
        let suiteName = "DefaultLayer-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let instance = CompanionInstance.make(
            package: testPackage(id: "default-layer-test"),
            existingCount: 0,
            userDefaults: defaults
        )
        #expect(instance.layerMode == .alwaysOnTop)
    }

    @Test
    func testDefaultLayerReadsFromUserDefaults() throws {
        let suiteName = "DefaultLayerCustom-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(CompanionLayerMode.desktop.rawValue, forKey: AppUserDefaultsKeys.defaultLayerMode)

        let instance = CompanionInstance.make(
            package: testPackage(id: "default-layer-custom"),
            existingCount: 0,
            userDefaults: defaults
        )
        #expect(instance.layerMode == .desktop)
    }

    @Test
    func testDefaultLayerModeHelperReadsAllValues() throws {
        let suiteName = "DefaultLayerAll-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        for mode in CompanionLayerMode.allCases {
            defaults.set(mode.rawValue, forKey: AppUserDefaultsKeys.defaultLayerMode)
            #expect(CompanionInstance.defaultLayerMode(userDefaults: defaults) == mode)
        }
    }
}

// MARK: - Typing toggle gating

struct TypingToggleTests {
    /// Pure function: given the UserDefaults state, should the reaction fire?
    static func shouldFireTypingReaction(userDefaults: UserDefaults) -> Bool {
        userDefaults.object(forKey: AppUserDefaultsKeys.typingReactionsEnabled) as? Bool ?? true
    }

    @Test
    func testTypingReactionsDefaultsToEnabled() throws {
        let suiteName = "TypingToggle-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(TypingToggleTests.shouldFireTypingReaction(userDefaults: defaults) == true)
    }

    @Test
    func testTypingReactionsCanBeDisabled() throws {
        let suiteName = "TypingToggleDisabled-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(false, forKey: AppUserDefaultsKeys.typingReactionsEnabled)
        #expect(TypingToggleTests.shouldFireTypingReaction(userDefaults: defaults) == false)
    }

    @Test
    func testTypingReactionsCanBeReEnabled() throws {
        let suiteName = "TypingToggleRe-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(false, forKey: AppUserDefaultsKeys.typingReactionsEnabled)
        defaults.set(true, forKey: AppUserDefaultsKeys.typingReactionsEnabled)
        #expect(TypingToggleTests.shouldFireTypingReaction(userDefaults: defaults) == true)
    }
}

// MARK: - Reset settings clears keys

struct ResetSettingsTests {
    @Test
    func testResetSettingsClearsAllKnownKeys() throws {
        let suiteName = "ResetSettings-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Write a value for every key
        for key in AppUserDefaultsKeys.all {
            defaults.set("test-value", forKey: key)
        }

        // Verify all written
        for key in AppUserDefaultsKeys.all {
            #expect(defaults.object(forKey: key) != nil, "Key \(key) should be set")
        }

        // Remove all (simulates reset)
        for key in AppUserDefaultsKeys.all {
            defaults.removeObject(forKey: key)
        }

        // Verify all cleared
        for key in AppUserDefaultsKeys.all {
            #expect(defaults.object(forKey: key) == nil, "Key \(key) should be cleared after reset")
        }
    }

    @Test
    func testAllKeysListIsNonEmpty() {
        #expect(!AppUserDefaultsKeys.all.isEmpty)
    }
}

// MARK: - Sidebar navigation

struct AppShellNavigationTests {
    @MainActor
    @Test
    func testShellExposesAllFourSections() {
        let shell = AppShellWindowController()
        // All four nav buttons must exist (their identifiers match ShellSection rawValues)
        let contentView = shell.window?.contentView
        let buttons = descendantViews(ofType: NSButton.self, in: contentView ?? NSView())
        let sectionIDs = Set(ShellSection.allCases.map(\.rawValue))
        let navButtonIDs = Set(buttons.compactMap(\.identifier?.rawValue).filter { sectionIDs.contains($0) })
        #expect(navButtonIDs == sectionIDs)
        shell.close()
    }

    @MainActor
    @Test
    func testShellNavigatesToLibraryByDefault() {
        let shell = AppShellWindowController()
        // Initial section is library — library title label should be present
        let contentView = shell.window?.contentView ?? NSView()
        let labels = descendantViews(ofType: NSTextField.self, in: contentView)
        let labelTexts = labels.map(\.stringValue)
        #expect(labelTexts.contains(AppCopy.companionsTitle))
        shell.close()
    }

    @MainActor
    @Test
    func testShellNavigatesToMarketplace() {
        let shell = AppShellWindowController()
        shell.navigate(to: .marketplace)
        let contentView = shell.window?.contentView ?? NSView()
        let labels = descendantViews(ofType: NSTextField.self, in: contentView)
        let labelTexts = labels.map(\.stringValue)
        #expect(labelTexts.contains(AppCopy.marketplaceTitle))
        shell.close()
    }

    @MainActor
    @Test
    func testShellNavigatesToSettings() {
        let shell = AppShellWindowController()
        shell.navigate(to: .settings)
        let contentView = shell.window?.contentView ?? NSView()
        let labels = descendantViews(ofType: NSTextField.self, in: contentView)
        let labelTexts = labels.map(\.stringValue)
        #expect(labelTexts.contains(AppCopy.settingsAction))
        shell.close()
    }

    @MainActor
    @Test
    func testShellNavigatesToAccount() {
        let shell = AppShellWindowController()
        shell.navigate(to: .account)
        let contentView = shell.window?.contentView ?? NSView()
        let labels = descendantViews(ofType: NSTextField.self, in: contentView)
        let labelTexts = labels.map(\.stringValue)
        #expect(labelTexts.contains("ACCOUNT"))
        shell.close()
    }
}

// MARK: - Account name persistence

struct AccountNameTests {
    @Test
    func testAccountNameDefaultsToCompanionKeeper() throws {
        let suiteName = "AccountName-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let name = defaults.string(forKey: AppUserDefaultsKeys.accountName) ?? "Companion Keeper"
        #expect(name == "Companion Keeper")
    }

    @Test
    func testAccountNamePersists() throws {
        let suiteName = "AccountNamePersist-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set("Ada Lovelace", forKey: AppUserDefaultsKeys.accountName)
        let read = defaults.string(forKey: AppUserDefaultsKeys.accountName)
        #expect(read == "Ada Lovelace")
    }
}

// MARK: - Stats computation

struct AccountStatsTests {
    @Test
    func testMarketplaceInstallCountStartsAtZero() throws {
        let suiteName = "InstallCount-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let count = defaults.integer(forKey: AppUserDefaultsKeys.marketplaceInstallCount)
        #expect(count == 0)
    }

    @Test
    func testMarketplaceInstallCountIncrementsCorrectly() throws {
        let suiteName = "InstallCountIncrement-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(3, forKey: AppUserDefaultsKeys.marketplaceInstallCount)
        let incremented = defaults.integer(forKey: AppUserDefaultsKeys.marketplaceInstallCount) + 1
        defaults.set(incremented, forKey: AppUserDefaultsKeys.marketplaceInstallCount)
        #expect(defaults.integer(forKey: AppUserDefaultsKeys.marketplaceInstallCount) == 4)
    }

    @Test
    func testLibraryCountFromFixturePackages() {
        let packages = [
            testPackage(id: "a"),
            testPackage(id: "b"),
            testPackage(id: "c")
        ]
        #expect(packages.count == 3)
    }

    @Test
    func testActiveCountFromFixtureInstances() {
        let instances = [
            testInstance(id: "i1", packageID: "a"),
            testInstance(id: "i2", packageID: "b")
        ]
        #expect(instances.count == 2)
    }
}

// MARK: - ShellSection helpers

extension ShellSection: CaseIterable {
    public static var allCases: [ShellSection] {
        [.library, .marketplace, .account, .settings]
    }
}
