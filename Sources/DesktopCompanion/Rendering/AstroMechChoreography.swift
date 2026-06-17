import AppKit
import QuartzCore

// MARK: - Astro Mech choreography
// Hook groups: am-cannon-bolts, am-thruster-flare, am-scan-beam
// Plus shared: eye-glow (visible), fx-celebrate (0), fx-rage (0)

struct AstroMechChoreography: CompanionPresetChoreography {
    func restingMarkup(from markup: String) -> String {
        SVGFrameBuilder(markup: markup)
            .set(class: "am-cannon-bolts", attr: "opacity", value: "0")
            .set(class: "am-thruster-flare", attr: "opacity", value: "0")
            .set(class: "am-scan-beam", attr: "opacity", value: "0")
            .set(class: "fx-celebrate", attr: "opacity", value: "0")
            .set(class: "fx-rage", attr: "opacity", value: "0")
            .markup
    }

    // Typing: cannon volley — target: am-scan-beam brief → fire: am-cannon-bolts + am-thruster-flare → vent decay
    // Layer: hard mechanical recoil with stepped timing
    func typingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)

        // Frame 1: targeting — scan beam sweeps
        let target = SVGFrameBuilder(markup: resting)
            .set(class: "am-scan-beam", attr: "opacity", value: "1")
            .set(class: "am-cannon-bolts", attr: "opacity", value: "0")
            .set(class: "am-thruster-flare", attr: "opacity", value: "0")
            .markup

        // Frame 2: fire — cannon + thruster at full
        let fire = SVGFrameBuilder(markup: resting)
            .set(class: "am-scan-beam", attr: "opacity", value: "0.2")
            .set(class: "am-cannon-bolts", attr: "opacity", value: "1")
            .set(class: "am-thruster-flare", attr: "opacity", value: "1")
            .markup

        // Frame 3: vent decay — bolts fade, thruster lingers
        let vent = SVGFrameBuilder(markup: resting)
            .set(class: "am-scan-beam", attr: "opacity", value: "0")
            .set(class: "am-cannon-bolts", attr: "opacity", value: "0.3")
            .set(class: "am-thruster-flare", attr: "opacity", value: "0.6")
            .markup

        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(target), delay: 0),
                .init(image: renderer(fire), delay: 0.08),
                .init(image: renderer(vent), delay: 0.17)
            ],
            duration: 0.32,
            layerAnimation: mechanicalRecoilLayerAnimation()
        )
    }

    // Thinking: looping am-scan-beam sweep pulse + minimal hover
    func thinkingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let sweep = SVGFrameBuilder(markup: resting)
            .set(class: "am-scan-beam", attr: "opacity", value: "0.75")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(sweep), delay: 0),
                .init(image: renderer(resting), delay: 0.45)
            ],
            duration: 1.20,
            layerAnimation: minimalHoverLayerAnimation()
        )
    }

    // Celebrating: fx-celebrate + am-thruster-flare, hover boost rise
    func celebratingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let boost = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "1")
            .set(class: "am-thruster-flare", attr: "opacity", value: "1")
            .markup
        let fade = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.7")
            .set(class: "am-thruster-flare", attr: "opacity", value: "0.75")
            .markup
        let settle = SVGFrameBuilder(markup: resting)
            .set(class: "fx-celebrate", attr: "opacity", value: "0.2")
            .set(class: "am-thruster-flare", attr: "opacity", value: "0.2")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(boost), delay: 0),
                .init(image: renderer(fade), delay: 0.14),
                .init(image: renderer(settle), delay: 0.34)
            ],
            duration: 0.56,
            layerAnimation: hoverBoostRiseLayerAnimation()
        )
    }

    // Raging: fx-rage + am-cannon-bolts flicker, overheat shudder
    func ragingClip(markup: String, renderer: (String) -> NSImage) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup)
        let flicker1 = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "1")
            .set(class: "am-cannon-bolts", attr: "opacity", value: "1")
            .markup
        let flicker2 = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.8")
            .set(class: "am-cannon-bolts", attr: "opacity", value: "0.4")
            .markup
        let flicker3 = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.9")
            .set(class: "am-cannon-bolts", attr: "opacity", value: "0.9")
            .markup
        let flickerFade = SVGFrameBuilder(markup: resting)
            .set(class: "fx-rage", attr: "opacity", value: "0.2")
            .set(class: "am-cannon-bolts", attr: "opacity", value: "0.1")
            .markup
        return CompanionAnimationClip(
            resting: renderer(resting),
            frames: [
                .init(image: renderer(flicker1), delay: 0),
                .init(image: renderer(flicker2), delay: 0.06),
                .init(image: renderer(flicker3), delay: 0.14),
                .init(image: renderer(flickerFade), delay: 0.30)
            ],
            duration: 0.60,
            layerAnimation: overheatShudderLayerAnimation()
        )
    }

    // MARK: - Layer animations

    // Hard mechanical recoil: sharp translate spikes, stepped (discrete-style) timing
    private func mechanicalRecoilLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -2, rotation: -1, scaleY: 1.005),
            AnimationTransform.make(y: 5, rotation: 2, scaleY: 0.96),
            AnimationTransform.make(y: -3, rotation: -1, scaleY: 1.02),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.15, 0.35, 0.60, 1]
        a.duration = 0.32
        // Stepped-style: fast in, linear hold, snap back
        a.timingFunctions = [
            CAMediaTimingFunction(name: .easeIn),
            CAMediaTimingFunction(name: .linear),
            CAMediaTimingFunction(controlPoints: 0.3, 0.9, 0.1, 1),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    // Minimal hover: tight up-down oscillation, machines don't breathe
    private func minimalHoverLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -4, rotation: 0, scaleY: 1.005),
            AnimationTransform.make(y: -2, rotation: 0, scaleY: 1.002),
            AnimationTransform.make(y: -4, rotation: 0, scaleY: 1.005),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.25, 0.50, 0.75, 1]
        a.duration = 1.20
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 4)
        return a
    }

    // Hover boost rise: rapid ascent on thruster fire, controlled descent
    private func hoverBoostRiseLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -20, rotation: 0, scaleY: 1.03),
            AnimationTransform.make(y: -14, rotation: 0, scaleY: 1.01),
            AnimationTransform.make(y: -18, rotation: 0, scaleY: 1.02),
            AnimationTransform.make(y: -8, rotation: 0, scaleY: 1.005),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.18, 0.34, 0.50, 0.74, 1]
        a.duration = 0.56
        a.timingFunctions = [
            CAMediaTimingFunction(name: .easeIn),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return a
    }

    // Overheat shudder: rapid symmetric small shakes, purely translational
    private func overheatShudderLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -3, rotation: -2, scaleY: 1.01),
            AnimationTransform.make(y: 3, rotation: 2, scaleY: 0.99),
            AnimationTransform.make(y: -4, rotation: -1.5, scaleY: 1.01),
            AnimationTransform.make(y: 2, rotation: 1.5, scaleY: 0.99),
            AnimationTransform.make(y: -2, rotation: -1, scaleY: 1.005),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.09, 0.20, 0.33, 0.50, 0.72, 1]
        a.duration = 0.60
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 6)
        return a
    }
}
