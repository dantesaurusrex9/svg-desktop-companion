import AppKit
import QuartzCore

// MARK: - Serpent Empress choreography
// Hook groups: se-serpent-rest (VISIBLE at rest), se-serpent-strike, se-glint, se-hair-flair
// Plus shared: eye-glow (visible), fx-celebrate (0), fx-rage (0)

struct SerpentEmpressChoreography: CompanionPresetChoreography {
    func restingMarkup(from markup: String) -> String {
        SVGFrameBuilder(markup: markup)
            .set(class: "se-serpent-rest", attr: "opacity", value: "1")
            .set(class: "se-serpent-strike", attr: "opacity", value: "0")
            .set(class: "se-glint", attr: "opacity", value: "0")
            .set(class: "se-hair-flair", attr: "opacity", value: "0")
            .set(class: "fx-celebrate", attr: "opacity", value: "0")
            .set(class: "fx-rage", attr: "opacity", value: "0")
            .markup
    }

    // Typing: serpent strike — coil/anticipate → se-serpent-rest fades, strike appears → linger-decay
    // Layer: elegant whip-crack sway
    func typingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)

        // Frame 1: coil / anticipate — serpent compresses, eye-glow brightens
        let coil = SVGFrameBuilder(markup: resting)
            .set(class: "se-serpent-rest", attr: "opacity", value: "0.6")
            .set(class: "se-serpent-strike", attr: "opacity", value: "0")
            .markup

        // Frame 2: full strike — resting gone, strike revealed
        let strike = SVGFrameBuilder(markup: resting)
            .set(class: "se-serpent-rest", attr: "opacity", value: "0")
            .set(class: "se-serpent-strike", attr: "opacity", value: "1")
            .markup

        // Frame 3: linger decay — strike fades, rest returns
        let decay = SVGFrameBuilder(markup: resting)
            .set(class: "se-serpent-rest", attr: "opacity", value: "0.4")
            .set(class: "se-serpent-strike", attr: "opacity", value: "0.5")
            .markup

        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(coil), delay: 0),
                .init(image: renderer(strike), delay: 0.07),
                .init(image: renderer(decay), delay: 0.18)
            ],
            duration: 0.36,
            layerAnimation: whipCrackLayerAnimation()
        )
    }

    // Thinking: looping se-glint shimmer + slow regal sway
    func thinkingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let shimmer = SVGFrameBuilder(markup: resting)
            .set(class: "se-glint", attr: "opacity", value: "0.7")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(shimmer), delay: 0),
                .init(image: renderer(resting), delay: 0.4)
            ],
            duration: 1.40,
            layerAnimation: regalSwayLayerAnimation()
        )
    }

    // Celebrating: fx-celebrate + se-hair-flair with graceful twirl-like tilt
    func celebratingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let burst = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "1")
            .set(class: "se-hair-flair", attr: "opacity", value: "1")
            .markup
        let fade = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.6")
            .set(class: "se-hair-flair", attr: "opacity", value: "0.8")
            .markup
        let settle = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.15")
            .set(class: "se-hair-flair", attr: "opacity", value: "0.3")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(burst), delay: 0),
                .init(image: renderer(fade), delay: 0.14),
                .init(image: renderer(settle), delay: 0.35)
            ],
            duration: 0.60,
            layerAnimation: twirlingTiltLayerAnimation()
        )
    }

    // Raging: fx-rage + se-serpent-strike held + sharp imperious snap
    func ragingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let snapOn = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "1")
            .set(class: "se-serpent-strike", attr: "opacity", value: "1")
            .set(class: "se-serpent-rest", attr: "opacity", value: "0")
            .markup
        let snapHold = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.85")
            .set(class: "se-serpent-strike", attr: "opacity", value: "0.9")
            .set(class: "se-serpent-rest", attr: "opacity", value: "0")
            .markup
        let snapFade = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.4")
            .set(class: "se-serpent-strike", attr: "opacity", value: "0.4")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(snapOn), delay: 0),
                .init(image: renderer(snapHold), delay: 0.06),
                .init(image: renderer(snapFade), delay: 0.28)
            ],
            duration: 0.55,
            layerAnimation: imperiousSnapLayerAnimation()
        )
    }

    // MARK: - Layer animations

    // Elegant whip-crack: swift lateral-tilt lean forward then recoil
    private func whipCrackLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -4, rotation: -6, scaleY: 1.02),
            AnimationTransform.make(y: 3, rotation: 8, scaleY: 0.96),
            AnimationTransform.make(y: -1, rotation: -2, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.14, 0.36, 0.62, 1]
        a.duration = 0.36
        a.timingFunctions = [
            CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.1, 1),
            CAMediaTimingFunction(controlPoints: 0.1, 0.8, 0.3, 1),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    // Slow regal sway: gentle continuous tilt, stately
    private func regalSwayLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -5, rotation: -3, scaleY: 1.01),
            AnimationTransform.make(y: -3, rotation: 2, scaleY: 1.0),
            AnimationTransform.make(y: -6, rotation: -2, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.25, 0.50, 0.75, 1]
        a.duration = 1.40
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 4)
        return a
    }

    // Graceful twirl tilt: sweeping arc rotation
    private func twirlingTiltLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -14, rotation: -8, scaleY: 1.05),
            AnimationTransform.make(y: -10, rotation: 6, scaleY: 1.02),
            AnimationTransform.make(y: -5, rotation: -3, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.22, 0.46, 0.72, 1]
        a.duration = 0.60
        a.timingFunctions = [
            CAMediaTimingFunction(controlPoints: 0.1, 0.9, 0.2, 1.08),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    // Imperious snap: sharp jolt left then composed stillness
    private func imperiousSnapLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -2, rotation: -8, scaleY: 1.02),
            AnimationTransform.make(y: 1, rotation: 4, scaleY: 0.98),
            AnimationTransform.make(y: -3, rotation: -3, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.08, 0.20, 0.45, 1]
        a.duration = 0.55
        a.timingFunctions = [
            CAMediaTimingFunction(name: .easeIn),
            CAMediaTimingFunction(controlPoints: 0.1, 0.8, 0.3, 1),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }
}
