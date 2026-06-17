import AppKit
import QuartzCore

// MARK: - Void Lich choreography
// Hook groups: vl-cast-bolts, vl-rune-flare, vl-eye-blaze
// Plus shared: eye-glow (visible), fx-celebrate (0), fx-rage (0)

struct VoidLichChoreography: CompanionPresetChoreography {
    func restingMarkup(from markup: String) -> String {
        SVGFrameBuilder(markup: markup)
            .set(class: "vl-cast-bolts", attr: "opacity", value: "0")
            .set(class: "vl-rune-flare", attr: "opacity", value: "0")
            .set(class: "vl-eye-blaze", attr: "opacity", value: "0")
            .set(class: "fx-celebrate", attr: "opacity", value: "0")
            .set(class: "fx-rage", attr: "opacity", value: "0")
            .markup
    }

    // Typing: void bolt cast — charge: vl-rune-flare 1 → blast: vl-cast-bolts 1 + vl-eye-blaze 1 → decay
    // Layer: rising-float-and-drop
    func typingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)

        // Frame 1: charge — rune glows
        let charge = SVGFrameBuilder(markup: resting)
            .set(class: "vl-rune-flare", attr: "opacity", value: "1")
            .set(class: "vl-cast-bolts", attr: "opacity", value: "0")
            .set(class: "vl-eye-blaze", attr: "opacity", value: "0.3")
            .markup

        // Frame 2: blast — bolts + eye at full
        let blast = SVGFrameBuilder(markup: resting)
            .set(class: "vl-rune-flare", attr: "opacity", value: "0.8")
            .set(class: "vl-cast-bolts", attr: "opacity", value: "1")
            .set(class: "vl-eye-blaze", attr: "opacity", value: "1")
            .markup

        // Frame 3: decay
        let decay = SVGFrameBuilder(markup: resting)
            .set(class: "vl-rune-flare", attr: "opacity", value: "0.3")
            .set(class: "vl-cast-bolts", attr: "opacity", value: "0.4")
            .set(class: "vl-eye-blaze", attr: "opacity", value: "0.2")
            .markup

        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(charge), delay: 0),
                .init(image: renderer(blast), delay: 0.10),
                .init(image: renderer(decay), delay: 0.22)
            ],
            duration: 0.40,
            layerAnimation: risingFloatDropLayerAnimation()
        )
    }

    // Thinking: looping vl-rune-flare slow pulse + levitation bob
    func thinkingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let pulse = SVGFrameBuilder(markup: resting)
            .set(class: "vl-rune-flare", attr: "opacity", value: "0.5")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(pulse), delay: 0),
                .init(image: renderer(resting), delay: 0.55)
            ],
            duration: 1.60,
            layerAnimation: levitationBobLayerAnimation()
        )
    }

    // Celebrating: fx-celebrate + vl-rune-flare, swelling rise
    func celebratingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let swell = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "1")
            .set(class: "vl-rune-flare", attr: "opacity", value: "1")
            .markup
        let fade = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.65")
            .set(class: "vl-rune-flare", attr: "opacity", value: "0.7")
            .markup
        let settle = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.2")
            .set(class: "vl-rune-flare", attr: "opacity", value: "0.1")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(swell), delay: 0),
                .init(image: renderer(fade), delay: 0.16),
                .init(image: renderer(settle), delay: 0.38)
            ],
            duration: 0.65,
            layerAnimation: swellingRiseLayerAnimation()
        )
    }

    // Raging: fx-rage + vl-eye-blaze, violent tremor with scale swell
    func ragingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let blazeOn = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "1")
            .set(class: "vl-eye-blaze", attr: "opacity", value: "1")
            .markup
        let blazePulse = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.9")
            .set(class: "vl-eye-blaze", attr: "opacity", value: "0.85")
            .markup
        let blazeSettle = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.65")
            .set(class: "vl-eye-blaze", attr: "opacity", value: "0.5")
            .markup
        let blazeFade = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.15")
            .set(class: "vl-eye-blaze", attr: "opacity", value: "0.1")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(blazeOn), delay: 0),
                .init(image: renderer(blazePulse), delay: 0.07),
                .init(image: renderer(blazeSettle), delay: 0.18),
                .init(image: renderer(blazeFade), delay: 0.36)
            ],
            duration: 0.62,
            layerAnimation: violentTremorLayerAnimation()
        )
    }

    // MARK: - Layer animations

    // Rising float then sharp drop — builds upward as charge gathers, drops on blast
    private func risingFloatDropLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -12, rotation: -1, scaleY: 1.03),
            AnimationTransform.make(y: -8, rotation: 1, scaleY: 1.01),
            AnimationTransform.make(y: 4, rotation: 0, scaleY: 0.97),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.25, 0.50, 0.72, 1]
        a.duration = 0.40
        a.timingFunctions = [
            CAMediaTimingFunction(name: .easeIn),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(controlPoints: 0.3, 0.8, 0.2, 1),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    // Levitation bob — slow rhythmic float, minimal rotation
    private func levitationBobLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -9, rotation: -1, scaleY: 1.015),
            AnimationTransform.make(y: -4, rotation: 0.5, scaleY: 1.005),
            AnimationTransform.make(y: -8, rotation: -0.5, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.28, 0.52, 0.76, 1]
        a.duration = 1.60
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 4)
        return a
    }

    // Swelling rise — ascends dramatically during celebration
    private func swellingRiseLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -22, rotation: -2, scaleY: 1.08),
            AnimationTransform.make(y: -16, rotation: 1, scaleY: 1.04),
            AnimationTransform.make(y: -20, rotation: -1, scaleY: 1.06),
            AnimationTransform.make(y: -8, rotation: 0, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.20, 0.36, 0.52, 0.76, 1]
        a.duration = 0.65
        a.timingFunctions = [
            CAMediaTimingFunction(controlPoints: 0.1, 0.9, 0.2, 1.1),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    // Violent tremor with scale swell — rapid shakes + slight scale pulse
    private func violentTremorLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -5, rotation: -4, scaleY: 1.05),
            AnimationTransform.make(y: 4, rotation: 5, scaleY: 0.96),
            AnimationTransform.make(y: -6, rotation: -3, scaleY: 1.04),
            AnimationTransform.make(y: 3, rotation: 3, scaleY: 0.97),
            AnimationTransform.make(y: -2, rotation: -1.5, scaleY: 1.02),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.09, 0.20, 0.32, 0.48, 0.70, 1]
        a.duration = 0.62
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 6)
        return a
    }
}
