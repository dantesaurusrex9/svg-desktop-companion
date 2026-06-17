import AppKit
import Testing
@testable import DesktopCompanion

struct CompanionAnimationTests {
    @Test
    func testAnimationStatesAreSharedAcrossActivePresets() {
        #expect(CompanionAnimationClip.states(for: .wholeObjectReaction) == CompanionAnimationState.allCases)
        #expect(CompanionAnimationClip.states(for: .legoSmash) == CompanionAnimationState.allCases)
        #expect(CompanionAnimationClip.states(for: .goldenKingOfUwu) == CompanionAnimationState.allCases)
        #expect(CompanionAnimationClip.states(for: .serpentEmpress) == CompanionAnimationState.allCases)
        #expect(CompanionAnimationClip.states(for: .voidLich) == CompanionAnimationState.allCases)
        #expect(CompanionAnimationClip.states(for: .emberKitsune) == CompanionAnimationState.allCases)
        #expect(CompanionAnimationClip.states(for: .astroMech) == CompanionAnimationState.allCases)
        #expect(CompanionAnimationClip.states(for: .idleOnly).isEmpty)
    }

    @MainActor
    @Test
    func testAnimationClipsBuildTypingAndThinkingStates() throws {
        let markup = #"<svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg"><g class="lego-smash-arm"></g></svg>"#
        let renderer: (String) -> NSImage = { _ in NSImage(size: NSSize(width: 2, height: 2)) }

        let typing = try #require(CompanionAnimationClip.clip(
            markup: markup,
            preset: .legoSmash,
            state: .typing,
            renderer: renderer
        ))
        let thinking = try #require(CompanionAnimationClip.clip(
            markup: markup,
            preset: .legoSmash,
            state: .thinking,
            renderer: renderer
        ))

        #expect(typing.frames.count == 3)
        #expect(typing.duration == 0.34)
        // Dark Sentinel thinking now has a unique 2-frame shimmer sequence
        #expect(thinking.frames.count == 2)
        #expect(thinking.duration == 1.40)
    }

    @MainActor
    @Test
    func testAnimationClipPreservesSelfClosingHookGroups() throws {
        let markup = #"<svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg"><g class="lego-smash-arm"/></svg>"#
        var renderedMarkup: [String] = []
        let renderer: (String) -> NSImage = { markup in
            renderedMarkup.append(markup)
            return NSImage(size: NSSize(width: 2, height: 2))
        }

        _ = try #require(CompanionAnimationClip.clip(
            markup: markup,
            preset: .legoSmash,
            state: .typing,
            renderer: renderer
        ))

        // Resting markup must preserve the arm in its default position (self-closing tag)
        #expect(renderedMarkup.contains { $0.contains(#"<g class="lego-smash-arm" transform="rotate(-145 88 116)"/>"#) })
    }

    @MainActor
    @Test
    func testLegoSmashTypingClipFiresLasers() throws {
        let markup = """
        <svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg">
          <g class="lego-smash-arm" transform="rotate(-145 88 116)"></g>
          <g class="floor-crack" opacity="0"></g>
          <g class="impact-lines" opacity="0"></g>
          <g class="pixel-fire" opacity="0"></g>
          <g class="pixel-sparks" opacity="0"></g>
          <g class="laser-charge" opacity="0"></g>
          <g class="laser-beams" opacity="0"></g>
          <g class="laser-impact" opacity="0"></g>
        </svg>
        """
        var renderedMarkup: [String] = []
        let renderer: (String) -> NSImage = { markup in
            renderedMarkup.append(markup)
            return NSImage(size: NSSize(width: 2, height: 2))
        }

        let typing = try #require(CompanionAnimationClip.clip(
            markup: markup,
            preset: .legoSmash,
            state: .typing,
            renderer: renderer
        ))

        #expect(typing.frames.count == 3)
        #expect(typing.duration == 0.34)

        // Blast frame (frame 2) must have laser-beams and laser-impact at opacity 1
        #expect(renderedMarkup.contains { $0.contains(#"<g class="laser-beams" opacity="1">"#) })
        #expect(renderedMarkup.contains { $0.contains(#"<g class="laser-impact" opacity="1">"#) })
    }

    @MainActor
    @Test
    func testLegoSmashRestingMarkupZerosLaserGroups() {
        let markup = """
        <svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg">
          <g class="lego-smash-arm" transform="rotate(15 88 116)"></g>
          <g class="laser-charge" opacity="1"></g>
          <g class="laser-beams" opacity="1"></g>
          <g class="laser-impact" opacity="1"></g>
        </svg>
        """

        let resting = CompanionAnimationClip.restingMarkup(from: markup, preset: .legoSmash)

        #expect(resting.contains(#"<g class="laser-charge" opacity="0">"#))
        #expect(resting.contains(#"<g class="laser-beams" opacity="0">"#))
        #expect(resting.contains(#"<g class="laser-impact" opacity="0">"#))
        // Arm is returned to resting rotation
        #expect(resting.contains(#"rotate(-145 88 116)"#))
    }

    @MainActor
    @Test
    func testLegoSmashTypingClipUsesRealBundledSVG() throws {
        let svgURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/DesktopCompanion/Resources/Companions/default/companion.svg")
        let markup = try String(contentsOf: svgURL, encoding: .utf8)
        var renderedMarkup: [String] = []
        let renderer: (String) -> NSImage = { m in
            renderedMarkup.append(m)
            return NSImage(size: NSSize(width: 2, height: 2))
        }

        let typing = try #require(CompanionAnimationClip.clip(
            markup: markup,
            preset: .legoSmash,
            state: .typing,
            renderer: renderer
        ))

        #expect(typing.frames.count == 3)

        // Blast frame: laser-beams and laser-impact must be at opacity 1
        #expect(renderedMarkup.contains { $0.contains(#"class="laser-beams" opacity="1""#) })
        #expect(renderedMarkup.contains { $0.contains(#"class="laser-impact" opacity="1""#) })

        // Resting markup must zero all laser groups
        let restingMarkup = renderedMarkup[0]
        #expect(restingMarkup.contains(#"class="laser-charge" opacity="0""#))
        #expect(restingMarkup.contains(#"class="laser-beams" opacity="0""#))
        #expect(restingMarkup.contains(#"class="laser-impact" opacity="0""#))
    }

    @MainActor
    @Test
    func testIdleOnlyDoesNotBuildAnimationClips() {
        let renderer: (String) -> NSImage = { _ in NSImage(size: NSSize(width: 2, height: 2)) }

        let clip = CompanionAnimationClip.clip(
            markup: #"<svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg"></svg>"#,
            preset: .idleOnly,
            state: .typing,
            renderer: renderer
        )
        if clip != nil {
            Issue.record("Idle-only preset should not build animation clips")
        }
    }

    // MARK: - Dark Sentinel unique thinking

    @MainActor
    @Test
    func testLegoSmashThinkingIsUniqueFromShared() throws {
        let markup = """
        <svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg">
          <g class="laser-charge" opacity="0"></g>
          <g class="laser-beams" opacity="0"></g>
          <g class="laser-impact" opacity="0"></g>
        </svg>
        """
        let renderer: (String) -> NSImage = { _ in NSImage(size: NSSize(width: 2, height: 2)) }

        let thinking = try #require(CompanionAnimationClip.clip(
            markup: markup,
            preset: .legoSmash,
            state: .thinking,
            renderer: renderer
        ))
        let wholeThinking = try #require(CompanionAnimationClip.clip(
            markup: markup,
            preset: .wholeObjectReaction,
            state: .thinking,
            renderer: renderer
        ))

        // Dark Sentinel thinking: 2 frames (shimmer + resting), 1.40 duration
        #expect(thinking.frames.count == 2)
        #expect(thinking.duration == 1.40)
        // Shared thinking: 1 frame, 1.25 duration
        #expect(wholeThinking.frames.count == 1)
        #expect(wholeThinking.duration == 1.25)
        // Layer animations must differ in keyTimes
        let lsKeyTimes = thinking.layerAnimation?.keyTimes?.map(\.doubleValue) ?? []
        let woKeyTimes = wholeThinking.layerAnimation?.keyTimes?.map(\.doubleValue) ?? []
        #expect(lsKeyTimes != woKeyTimes)
    }

    @MainActor
    @Test
    func testLegoSmashThinkingShimmerFrame() throws {
        let markup = """
        <svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg">
          <g class="laser-charge" opacity="0"></g>
        </svg>
        """
        var renderedMarkup: [String] = []
        let renderer: (String) -> NSImage = { m in
            renderedMarkup.append(m)
            return NSImage(size: NSSize(width: 2, height: 2))
        }

        _ = try #require(CompanionAnimationClip.clip(
            markup: markup,
            preset: .legoSmash,
            state: .thinking,
            renderer: renderer
        ))

        // First frame must render the laser-charge shimmer at 0.3 opacity
        #expect(renderedMarkup.contains { $0.contains(#"class="laser-charge" opacity="0.3""#) })
    }

    // MARK: - New preset decode tests

    @Test
    func testNewPresetRawValuesDecode() throws {
        let cases: [(String, CompanionAnimationPreset)] = [
            ("serpentEmpress", .serpentEmpress),
            ("voidLich", .voidLich),
            ("emberKitsune", .emberKitsune),
            ("astroMech", .astroMech)
        ]
        for (raw, expected) in cases {
            let data = try #require("\"\(raw)\"".data(using: .utf8))
            let decoded = try JSONDecoder().decode(CompanionAnimationPreset.self, from: data)
            #expect(decoded == expected)
        }
    }

    @Test
    func testNewPresetsNotInImportableCases() {
        let importable = CompanionAnimationPreset.importableCases
        #expect(!importable.contains(.serpentEmpress))
        #expect(!importable.contains(.voidLich))
        #expect(!importable.contains(.emberKitsune))
        #expect(!importable.contains(.astroMech))
    }

    // MARK: - Serpent Empress

    private static let serpentFixtureSVG = """
    <svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg">
      <g class="se-serpent-rest" opacity="1"></g>
      <g class="se-serpent-strike" opacity="0"></g>
      <g class="se-glint" opacity="0"></g>
      <g class="se-hair-flair" opacity="0"></g>
      <g class="eye-glow" opacity="1"></g>
      <g class="fx-celebrate" opacity="0"></g>
      <g class="fx-rage" opacity="0"></g>
    </svg>
    """

    @MainActor
    @Test
    func testSerpentEmpressRestingMarkupZerosFXGroups() {
        let resting = CompanionAnimationClip.restingMarkup(from: Self.serpentFixtureSVG, preset: .serpentEmpress)
        #expect(resting.contains(#"class="se-serpent-rest" opacity="1""#))
        #expect(resting.contains(#"class="se-serpent-strike" opacity="0""#))
        #expect(resting.contains(#"class="se-glint" opacity="0""#))
        #expect(resting.contains(#"class="fx-celebrate" opacity="0""#))
        #expect(resting.contains(#"class="fx-rage" opacity="0""#))
    }

    @MainActor
    @Test
    func testSerpentEmpressTypingStrikeFrameSetsOpacity1() throws {
        var renderedMarkup: [String] = []
        let renderer: (String) -> NSImage = { m in
            renderedMarkup.append(m)
            return NSImage(size: NSSize(width: 2, height: 2))
        }
        let typing = try #require(CompanionAnimationClip.clip(
            markup: Self.serpentFixtureSVG,
            preset: .serpentEmpress,
            state: .typing,
            renderer: renderer
        ))
        #expect(typing.frames.count == 3)
        // Strike frame must set se-serpent-strike to opacity 1
        #expect(renderedMarkup.contains { $0.contains(#"class="se-serpent-strike" opacity="1""#) })
    }

    @MainActor
    @Test
    func testSerpentEmpressAllStatesProduceNonEmptyDistinctClips() throws {
        let renderer: (String) -> NSImage = { _ in NSImage(size: NSSize(width: 2, height: 2)) }
        let typing = try #require(CompanionAnimationClip.clip(markup: Self.serpentFixtureSVG, preset: .serpentEmpress, state: .typing, renderer: renderer))
        let thinking = try #require(CompanionAnimationClip.clip(markup: Self.serpentFixtureSVG, preset: .serpentEmpress, state: .thinking, renderer: renderer))
        let celebrating = try #require(CompanionAnimationClip.clip(markup: Self.serpentFixtureSVG, preset: .serpentEmpress, state: .celebrating, renderer: renderer))
        let raging = try #require(CompanionAnimationClip.clip(markup: Self.serpentFixtureSVG, preset: .serpentEmpress, state: .raging, renderer: renderer))

        #expect(!typing.isEmpty)
        #expect(!thinking.isEmpty)
        #expect(!celebrating.isEmpty)
        #expect(!raging.isEmpty)
        // Durations must be distinct from one another
        let durations = Set([typing.duration, thinking.duration, celebrating.duration, raging.duration])
        #expect(durations.count == 4)
    }

    // MARK: - Void Lich

    private static let voidLichFixtureSVG = """
    <svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg">
      <g class="vl-cast-bolts" opacity="0"></g>
      <g class="vl-rune-flare" opacity="0"></g>
      <g class="vl-eye-blaze" opacity="0"></g>
      <g class="eye-glow" opacity="1"></g>
      <g class="fx-celebrate" opacity="0"></g>
      <g class="fx-rage" opacity="0"></g>
    </svg>
    """

    @MainActor
    @Test
    func testVoidLichRestingMarkupZerosFXGroups() {
        let resting = CompanionAnimationClip.restingMarkup(from: Self.voidLichFixtureSVG, preset: .voidLich)
        #expect(resting.contains(#"class="vl-cast-bolts" opacity="0""#))
        #expect(resting.contains(#"class="vl-rune-flare" opacity="0""#))
        #expect(resting.contains(#"class="vl-eye-blaze" opacity="0""#))
        #expect(resting.contains(#"class="fx-celebrate" opacity="0""#))
        #expect(resting.contains(#"class="fx-rage" opacity="0""#))
    }

    @MainActor
    @Test
    func testVoidLichTypingBlastFrameSetsAttackGroupsOpacity1() throws {
        var renderedMarkup: [String] = []
        let renderer: (String) -> NSImage = { m in
            renderedMarkup.append(m)
            return NSImage(size: NSSize(width: 2, height: 2))
        }
        let typing = try #require(CompanionAnimationClip.clip(
            markup: Self.voidLichFixtureSVG,
            preset: .voidLich,
            state: .typing,
            renderer: renderer
        ))
        #expect(typing.frames.count == 3)
        #expect(renderedMarkup.contains { $0.contains(#"class="vl-cast-bolts" opacity="1""#) })
        #expect(renderedMarkup.contains { $0.contains(#"class="vl-eye-blaze" opacity="1""#) })
    }

    @MainActor
    @Test
    func testVoidLichAllStatesProduceNonEmptyDistinctClips() throws {
        let renderer: (String) -> NSImage = { _ in NSImage(size: NSSize(width: 2, height: 2)) }
        let typing = try #require(CompanionAnimationClip.clip(markup: Self.voidLichFixtureSVG, preset: .voidLich, state: .typing, renderer: renderer))
        let thinking = try #require(CompanionAnimationClip.clip(markup: Self.voidLichFixtureSVG, preset: .voidLich, state: .thinking, renderer: renderer))
        let celebrating = try #require(CompanionAnimationClip.clip(markup: Self.voidLichFixtureSVG, preset: .voidLich, state: .celebrating, renderer: renderer))
        let raging = try #require(CompanionAnimationClip.clip(markup: Self.voidLichFixtureSVG, preset: .voidLich, state: .raging, renderer: renderer))

        #expect(!typing.isEmpty)
        #expect(!thinking.isEmpty)
        #expect(!celebrating.isEmpty)
        #expect(!raging.isEmpty)
        let durations = Set([typing.duration, thinking.duration, celebrating.duration, raging.duration])
        #expect(durations.count == 4)
    }

    // MARK: - Ember Kitsune

    private static let emberKitsuneFixtureSVG = """
    <svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg">
      <g class="ek-flame-jets" opacity="0"></g>
      <g class="ek-tail-blaze" opacity="0"></g>
      <g class="ek-ember-motes" opacity="0"></g>
      <g class="eye-glow" opacity="1"></g>
      <g class="fx-celebrate" opacity="0"></g>
      <g class="fx-rage" opacity="0"></g>
    </svg>
    """

    @MainActor
    @Test
    func testEmberKitsuneRestingMarkupZerosFXGroups() {
        let resting = CompanionAnimationClip.restingMarkup(from: Self.emberKitsuneFixtureSVG, preset: .emberKitsune)
        #expect(resting.contains(#"class="ek-flame-jets" opacity="0""#))
        #expect(resting.contains(#"class="ek-tail-blaze" opacity="0""#))
        #expect(resting.contains(#"class="ek-ember-motes" opacity="0""#))
        #expect(resting.contains(#"class="fx-celebrate" opacity="0""#))
        #expect(resting.contains(#"class="fx-rage" opacity="0""#))
    }

    @MainActor
    @Test
    func testEmberKitsuneTypingPounceFrameSetsAttackGroupsOpacity1() throws {
        var renderedMarkup: [String] = []
        let renderer: (String) -> NSImage = { m in
            renderedMarkup.append(m)
            return NSImage(size: NSSize(width: 2, height: 2))
        }
        let typing = try #require(CompanionAnimationClip.clip(
            markup: Self.emberKitsuneFixtureSVG,
            preset: .emberKitsune,
            state: .typing,
            renderer: renderer
        ))
        #expect(typing.frames.count == 3)
        #expect(renderedMarkup.contains { $0.contains(#"class="ek-flame-jets" opacity="1""#) })
        #expect(renderedMarkup.contains { $0.contains(#"class="ek-tail-blaze" opacity="1""#) })
    }

    @MainActor
    @Test
    func testEmberKitsuneAllStatesProduceNonEmptyDistinctClips() throws {
        let renderer: (String) -> NSImage = { _ in NSImage(size: NSSize(width: 2, height: 2)) }
        let typing = try #require(CompanionAnimationClip.clip(markup: Self.emberKitsuneFixtureSVG, preset: .emberKitsune, state: .typing, renderer: renderer))
        let thinking = try #require(CompanionAnimationClip.clip(markup: Self.emberKitsuneFixtureSVG, preset: .emberKitsune, state: .thinking, renderer: renderer))
        let celebrating = try #require(CompanionAnimationClip.clip(markup: Self.emberKitsuneFixtureSVG, preset: .emberKitsune, state: .celebrating, renderer: renderer))
        let raging = try #require(CompanionAnimationClip.clip(markup: Self.emberKitsuneFixtureSVG, preset: .emberKitsune, state: .raging, renderer: renderer))

        #expect(!typing.isEmpty)
        #expect(!thinking.isEmpty)
        #expect(!celebrating.isEmpty)
        #expect(!raging.isEmpty)
        let durations = Set([typing.duration, thinking.duration, celebrating.duration, raging.duration])
        #expect(durations.count == 4)
    }

    // MARK: - Astro Mech

    private static let astroMechFixtureSVG = """
    <svg viewBox="0 0 220 220" xmlns="http://www.w3.org/2000/svg">
      <g class="am-cannon-bolts" opacity="0"></g>
      <g class="am-thruster-flare" opacity="0"></g>
      <g class="am-scan-beam" opacity="0"></g>
      <g class="eye-glow" opacity="1"></g>
      <g class="fx-celebrate" opacity="0"></g>
      <g class="fx-rage" opacity="0"></g>
    </svg>
    """

    @MainActor
    @Test
    func testAstroMechRestingMarkupZerosFXGroups() {
        let resting = CompanionAnimationClip.restingMarkup(from: Self.astroMechFixtureSVG, preset: .astroMech)
        #expect(resting.contains(#"class="am-cannon-bolts" opacity="0""#))
        #expect(resting.contains(#"class="am-thruster-flare" opacity="0""#))
        #expect(resting.contains(#"class="am-scan-beam" opacity="0""#))
        #expect(resting.contains(#"class="fx-celebrate" opacity="0""#))
        #expect(resting.contains(#"class="fx-rage" opacity="0""#))
    }

    @MainActor
    @Test
    func testAstroMechTypingFireFrameSetsAttackGroupsOpacity1() throws {
        var renderedMarkup: [String] = []
        let renderer: (String) -> NSImage = { m in
            renderedMarkup.append(m)
            return NSImage(size: NSSize(width: 2, height: 2))
        }
        let typing = try #require(CompanionAnimationClip.clip(
            markup: Self.astroMechFixtureSVG,
            preset: .astroMech,
            state: .typing,
            renderer: renderer
        ))
        #expect(typing.frames.count == 3)
        #expect(renderedMarkup.contains { $0.contains(#"class="am-cannon-bolts" opacity="1""#) })
        #expect(renderedMarkup.contains { $0.contains(#"class="am-thruster-flare" opacity="1""#) })
    }

    @MainActor
    @Test
    func testAstroMechAllStatesProduceNonEmptyDistinctClips() throws {
        let renderer: (String) -> NSImage = { _ in NSImage(size: NSSize(width: 2, height: 2)) }
        let typing = try #require(CompanionAnimationClip.clip(markup: Self.astroMechFixtureSVG, preset: .astroMech, state: .typing, renderer: renderer))
        let thinking = try #require(CompanionAnimationClip.clip(markup: Self.astroMechFixtureSVG, preset: .astroMech, state: .thinking, renderer: renderer))
        let celebrating = try #require(CompanionAnimationClip.clip(markup: Self.astroMechFixtureSVG, preset: .astroMech, state: .celebrating, renderer: renderer))
        let raging = try #require(CompanionAnimationClip.clip(markup: Self.astroMechFixtureSVG, preset: .astroMech, state: .raging, renderer: renderer))

        #expect(!typing.isEmpty)
        #expect(!thinking.isEmpty)
        #expect(!celebrating.isEmpty)
        #expect(!raging.isEmpty)
        let durations = Set([typing.duration, thinking.duration, celebrating.duration, raging.duration])
        #expect(durations.count == 4)
    }

    // MARK: - Typing layer animations differ between presets

    @MainActor
    @Test
    func testTypingLayerAnimationsDifferAcrossPresets() throws {
        let renderer: (String) -> NSImage = { _ in NSImage(size: NSSize(width: 2, height: 2)) }

        let seTyping = try #require(CompanionAnimationClip.clip(markup: Self.serpentFixtureSVG, preset: .serpentEmpress, state: .typing, renderer: renderer))
        let vlTyping = try #require(CompanionAnimationClip.clip(markup: Self.voidLichFixtureSVG, preset: .voidLich, state: .typing, renderer: renderer))
        let ekTyping = try #require(CompanionAnimationClip.clip(markup: Self.emberKitsuneFixtureSVG, preset: .emberKitsune, state: .typing, renderer: renderer))
        let amTyping = try #require(CompanionAnimationClip.clip(markup: Self.astroMechFixtureSVG, preset: .astroMech, state: .typing, renderer: renderer))

        let seKT = seTyping.layerAnimation?.keyTimes?.map(\.doubleValue) ?? []
        let vlKT = vlTyping.layerAnimation?.keyTimes?.map(\.doubleValue) ?? []
        let ekKT = ekTyping.layerAnimation?.keyTimes?.map(\.doubleValue) ?? []
        let amKT = amTyping.layerAnimation?.keyTimes?.map(\.doubleValue) ?? []

        // Each preset's typing layer animation must have a unique keyTimes signature
        #expect(seKT != vlKT)
        #expect(seKT != ekKT)
        #expect(seKT != amKT)
        #expect(vlKT != ekKT)
        #expect(vlKT != amKT)
        #expect(ekKT != amKT)
    }

    // MARK: - Manifest decode tests (reads real JSON files)

    @Test
    func testMarketplaceManifestsAstroMechDecodesPreset() throws {
        let jsonURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/DesktopCompanion/Resources/Marketplace/astro-mech/companion.json")
        let data = try Data(contentsOf: jsonURL)
        struct Manifest: Decodable { let animationPreset: CompanionAnimationPreset }
        let manifest = try JSONDecoder().decode(Manifest.self, from: data)
        #expect(manifest.animationPreset == .astroMech)
    }
}
