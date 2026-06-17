import AppKit
import QuartzCore

// MARK: - Ember Kitsune choreography
// Hook groups: ek-flame-jets, ek-tail-blaze, ek-ember-motes
// Plus shared: eye-glow (visible), fx-celebrate (0), fx-rage (0)

struct EmberKitsuneChoreography: CompanionPresetChoreography {
    func restingMarkup(from markup: String) -> String {
        SVGFrameBuilder(markup: markup)
            .set(class: "ek-flame-jets", attr: "opacity", value: "0")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "0")
            .set(class: "ek-ember-motes", attr: "opacity", value: "0")
            .set(class: "fx-celebrate", attr: "opacity", value: "0")
            .set(class: "fx-rage", attr: "opacity", value: "0")
            .markup
    }

    // Typing: flame lash — crouch → ek-flame-jets 1 + ek-tail-blaze 1 → embers decay
    // Layer: pounce-dip
    func typingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)

        // Frame 1: crouch — tail blaze low, no jets yet
        let crouch = SVGFrameBuilder(markup: resting)
            .set(class: "ek-tail-blaze", attr: "opacity", value: "0.4")
            .set(class: "ek-flame-jets", attr: "opacity", value: "0")
            .markup

        // Frame 2: pounce — full flame jets + tail blaze
        let pounce = SVGFrameBuilder(markup: resting)
            .set(class: "ek-flame-jets", attr: "opacity", value: "1")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "1")
            .markup

        // Frame 3: ember decay — jets fade, ember motes linger
        let emberDecay = SVGFrameBuilder(markup: resting)
            .set(class: "ek-flame-jets", attr: "opacity", value: "0.3")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "0.5")
            .set(class: "ek-ember-motes", attr: "opacity", value: "0.8")
            .markup

        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(crouch), delay: 0),
                .init(image: renderer(pounce), delay: 0.09),
                .init(image: renderer(emberDecay), delay: 0.20)
            ],
            duration: 0.38,
            layerAnimation: pounceDipLayerAnimation()
        )
    }

    // Thinking: looping ek-ember-motes + gentle tail-sway tilt
    func thinkingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let motes = SVGFrameBuilder(markup: resting)
            .set(class: "ek-ember-motes", attr: "opacity", value: "0.6")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(motes), delay: 0),
                .init(image: renderer(resting), delay: 0.5)
            ],
            duration: 1.30,
            layerAnimation: tailSwayLayerAnimation()
        )
    }

    // Celebrating: fx-celebrate + ek-tail-blaze, joyful double-hop
    func celebratingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let hop1 = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "1")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "1")
            .markup
        let land1 = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.7")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "0.7")
            .markup
        let settle = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.2")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "0.2")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(hop1), delay: 0),
                .init(image: renderer(land1), delay: 0.13),
                .init(image: renderer(settle), delay: 0.32)
            ],
            duration: 0.58,
            layerAnimation: doubleHopLayerAnimation()
        )
    }

    // Raging: fx-rage + ek-flame-jets + ek-tail-blaze, low predatory shake
    func ragingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let rageOn = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "1")
            .set(class: "ek-flame-jets", attr: "opacity", value: "1")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "1")
            .markup
        let ragePulse = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.85")
            .set(class: "ek-flame-jets", attr: "opacity", value: "0.9")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "0.85")
            .markup
        let rageSettle = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.55")
            .set(class: "ek-flame-jets", attr: "opacity", value: "0.5")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "0.55")
            .markup
        let rageFade = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.15")
            .set(class: "ek-flame-jets", attr: "opacity", value: "0.1")
            .set(class: "ek-tail-blaze", attr: "opacity", value: "0.1")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(rageOn), delay: 0),
                .init(image: renderer(ragePulse), delay: 0.07),
                .init(image: renderer(rageSettle), delay: 0.18),
                .init(image: renderer(rageFade), delay: 0.36)
            ],
            duration: 0.62,
            layerAnimation: predatoryShakeLayerAnimation()
        )
    }

    // MARK: - Layer animations

    // Pounce-dip: dip down then spring forward, snapping back
    private func pounceDipLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: 8, rotation: 3, scaleY: 0.93),
            AnimationTransform.make(y: -6, rotation: -4, scaleY: 1.04),
            AnimationTransform.make(y: 2, rotation: 1, scaleY: 0.99),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.18, 0.42, 0.68, 1]
        a.duration = 0.38
        a.timingFunctions = [
            CAMediaTimingFunction(name: .easeIn),
            CAMediaTimingFunction(controlPoints: 0.15, 0.9, 0.25, 1.05),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    // Tail sway: loose side-to-side tilt, playful
    private func tailSwayLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -3, rotation: -4, scaleY: 1.01),
            AnimationTransform.make(y: -1, rotation: 4, scaleY: 0.99),
            AnimationTransform.make(y: -4, rotation: -3, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.26, 0.50, 0.76, 1]
        a.duration = 1.30
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 4)
        return a
    }

    // Double-hop: two quick vertical bounces
    private func doubleHopLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -16, rotation: -3, scaleY: 1.04),
            AnimationTransform.make(y: 0, rotation: 2, scaleY: 0.97),
            AnimationTransform.make(y: -10, rotation: -2, scaleY: 1.02),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.22, 0.40, 0.60, 1]
        a.duration = 0.58
        a.timingFunctions = [
            CAMediaTimingFunction(controlPoints: 0.12, 0.9, 0.3, 1.1),
            CAMediaTimingFunction(name: .easeIn),
            CAMediaTimingFunction(controlPoints: 0.12, 0.9, 0.3, 1.05),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    // Predatory shake: low-amplitude, rapid, horizontal-biased tremor
    private func predatoryShakeLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: 2, rotation: -3, scaleY: 1.02),
            AnimationTransform.make(y: 1, rotation: 3.5, scaleY: 0.98),
            AnimationTransform.make(y: 3, rotation: -2.5, scaleY: 1.01),
            AnimationTransform.make(y: 1, rotation: 2, scaleY: 0.99),
            AnimationTransform.make(y: 2, rotation: -1, scaleY: 1.005),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.10, 0.22, 0.36, 0.52, 0.72, 1]
        a.duration = 0.62
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 6)
        return a
    }
}
