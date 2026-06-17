import AppKit
import QuartzCore

/// Internal protocol each character-specific choreography type conforms to.
/// All methods receive the original SVG markup and a renderer closure.
/// `restingMarkup` must zero all FX groups for this preset.
protocol CompanionPresetChoreography {
    /// Return SVG markup with all FX/attack groups zeroed for the idle frame.
    func restingMarkup(from markup: String) -> String

    func typingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip
    func thinkingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip
    func celebratingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip
    func ragingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip
}

// MARK: - Registry

extension CompanionPresetChoreography where Self == DefaultChoreography {
    static var `default`: DefaultChoreography { DefaultChoreography() }
}

/// Returns the choreography handler for a given preset, or nil for presets
/// handled directly by CompanionAnimationClip (idleOnly, wholeObjectReaction, legoSmash, goldenKingOfUwu).
func choreography(for preset: CompanionAnimationPreset) -> (any CompanionPresetChoreography)? {
    switch preset {
    case .serpentEmpress:
        return SerpentEmpressChoreography()
    case .voidLich:
        return VoidLichChoreography()
    case .emberKitsune:
        return EmberKitsuneChoreography()
    case .astroMech:
        return AstroMechChoreography()
    default:
        return nil
    }
}

// MARK: - Shared helpers used by choreography files

/// Build a single-frame clip (resting image) with a layer animation.
func singleFrameClip(
    restingMarkup: String,
    renderer: (String) -> NSImage,
    duration: TimeInterval,
    layerAnimation: CAKeyframeAnimation?
) -> CompanionAnimationClip {
    let img = renderer(restingMarkup)
    return CompanionAnimationClip(
        resting: img,
        frames: [.init(image: img, delay: 0)],
        duration: duration,
        layerAnimation: layerAnimation
    )
}

// MARK: - DefaultChoreography (pass-through for generic presets)

struct DefaultChoreography: CompanionPresetChoreography {
    func restingMarkup(from markup: String) -> String { markup }

    func typingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        CompanionAnimationClip(
            resting: renderer(markup),
            frames: [.init(image: renderer(markup), delay: 0)],
            duration: 0.30,
            layerAnimation: SharedLayerAnimations.typing()
        )
    }

    func thinkingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        singleFrameClip(
            restingMarkup: markup,
            renderer: renderer,
            duration: 1.25,
            layerAnimation: SharedLayerAnimations.thinking()
        )
    }

    func celebratingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        SharedFrameBuilders.celebratingClip(restingMarkup: markup, renderer: renderer)
    }

    func ragingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        SharedFrameBuilders.ragingClip(restingMarkup: markup, renderer: renderer)
    }
}

// MARK: - Shared layer animations referenced by multiple choreographies

enum SharedLayerAnimations {
    static func typing() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -10, rotation: 3, scaleY: 1),
            AnimationTransform.make(y: 19, rotation: -5, scaleY: 0.94),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.2, 0.48, 1]
        a.duration = 0.30
        a.timingFunctions = [
            CAMediaTimingFunction(controlPoints: 0.18, 0.9, 0.28, 1),
            CAMediaTimingFunction(controlPoints: 0.22, 0.84, 0.26, 1),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    static func thinking() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -7, rotation: -2, scaleY: 1.02),
            AnimationTransform.make(y: -2, rotation: 2, scaleY: 0.99),
            AnimationTransform.make(y: -5, rotation: -1, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.24, 0.52, 0.76, 1]
        a.duration = 1.25
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 4)
        return a
    }

    static func celebrating() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -18, rotation: -4, scaleY: 1.06),
            AnimationTransform.make(y: -12, rotation: 5, scaleY: 0.97),
            AnimationTransform.make(y: -16, rotation: -2, scaleY: 1.03),
            AnimationTransform.make(y: -6, rotation: 1, scaleY: 0.99),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.18, 0.34, 0.50, 0.74, 1]
        a.duration = 0.55
        a.timingFunctions = [
            CAMediaTimingFunction(controlPoints: 0.12, 0.9, 0.3, 1.1),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    static func raging() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -4, rotation: -3.5, scaleY: 1.03),
            AnimationTransform.make(y: 3, rotation: 4, scaleY: 0.97),
            AnimationTransform.make(y: -5, rotation: -2.5, scaleY: 1.02),
            AnimationTransform.make(y: 2, rotation: 2, scaleY: 0.98),
            AnimationTransform.make(y: -2, rotation: -1, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.10, 0.22, 0.34, 0.50, 0.72, 1]
        a.duration = 0.60
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 6)
        return a
    }
}

// MARK: - Shared fx frame builders used by multiple choreographies

enum SharedFrameBuilders {
    static func celebratingClip(restingMarkup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let burst = SVGFrameBuilder(markup: restingMarkup)
            .set(class: "fx-celebrate", attr: "opacity", value: "1")
            .set(class: "fx-rage", attr: "opacity", value: "0")
            .markup
        let burstFade = SVGFrameBuilder(markup: restingMarkup)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.7")
            .markup
        let fadeOut = SVGFrameBuilder(markup: restingMarkup)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.2")
            .markup
        return CompanionAnimationClip(
            resting: renderer(restingMarkup),
            frames: [
                .init(image: renderer(burst), delay: 0),
                .init(image: renderer(burstFade), delay: 0.12),
                .init(image: renderer(fadeOut), delay: 0.32)
            ],
            duration: 0.55,
            layerAnimation: SharedLayerAnimations.celebrating()
        )
    }

    static func ragingClip(restingMarkup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let rageOn = SVGFrameBuilder(markup: restingMarkup)
            .set(class: "fx-rage", attr: "opacity", value: "1")
            .set(class: "fx-celebrate", attr: "opacity", value: "0")
            .markup
        let ragePulse = SVGFrameBuilder(markup: restingMarkup)
            .set(class: "fx-rage", attr: "opacity", value: "0.8")
            .markup
        let rageSettle = SVGFrameBuilder(markup: restingMarkup)
            .set(class: "fx-rage", attr: "opacity", value: "0.6")
            .markup
        let rageFade = SVGFrameBuilder(markup: restingMarkup)
            .set(class: "fx-rage", attr: "opacity", value: "0.15")
            .markup
        return CompanionAnimationClip(
            resting: renderer(restingMarkup),
            frames: [
                .init(image: renderer(rageOn), delay: 0),
                .init(image: renderer(ragePulse), delay: 0.08),
                .init(image: renderer(rageSettle), delay: 0.20),
                .init(image: renderer(rageFade), delay: 0.38)
            ],
            duration: 0.60,
            layerAnimation: SharedLayerAnimations.raging()
        )
    }
}
