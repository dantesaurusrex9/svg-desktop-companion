import AppKit
import Foundation
import QuartzCore

struct CompanionAnimationFrame {
    let image: NSImage
    let delay: TimeInterval
}

struct CompanionAnimationClip {
    let resting: NSImage
    let frames: [CompanionAnimationFrame]
    let duration: TimeInterval
    let layerAnimation: CAKeyframeAnimation?

    var isEmpty: Bool {
        frames.isEmpty && layerAnimation == nil
    }

    static func states(for preset: CompanionAnimationPreset) -> [CompanionAnimationState] {
        switch preset {
        case .idleOnly:
            []
        case .wholeObjectReaction, .legoSmash, .goldenKingOfUwu,
             .serpentEmpress, .voidLich, .emberKitsune, .astroMech:
            CompanionAnimationState.allCases
        }
    }

    static func clip(
        markup: String,
        preset: CompanionAnimationPreset,
        state: CompanionAnimationState,
        renderer: (String) -> NSImage
    ) -> CompanionAnimationClip? {
        guard states(for: preset).contains(state) else {
            return nil
        }

        // Character-specific presets dispatch to their choreography handler.
        if let handler = choreography(for: preset) {
            let resting = handler.restingMarkup(from: markup)
            switch state {
            case .typing:
                return handler.typingClip(markup: resting, renderer: renderer)
            case .thinking:
                return handler.thinkingClip(markup: resting, renderer: renderer)
            case .celebrating:
                return handler.celebratingClip(markup: resting, renderer: renderer)
            case .raging:
                return handler.ragingClip(markup: resting, renderer: renderer)
            }
        }

        switch state {
        case .typing:
            return typingClip(markup: markup, preset: preset, renderer: renderer)
        case .thinking:
            return thinkingClip(markup: markup, preset: preset, renderer: renderer)
        case .celebrating:
            return celebratingClip(markup: markup, preset: preset, renderer: renderer)
        case .raging:
            return ragingClip(markup: markup, preset: preset, renderer: renderer)
        }
    }

    // MARK: - Resting state

    static func restingMarkup(from markup: String, preset: CompanionAnimationPreset) -> String {
        if let handler = choreography(for: preset) {
            return handler.restingMarkup(from: markup)
        }
        switch preset {
        case .idleOnly, .wholeObjectReaction, .goldenKingOfUwu:
            return markup
        case .legoSmash:
            return legoRestingMarkup(from: markup)
        default:
            return markup
        }
    }

    // MARK: - Clip builders (legacy presets)

    private static func typingClip(
        markup: String,
        preset: CompanionAnimationPreset,
        renderer: (String) -> NSImage
    ) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup, preset: preset)

        switch preset {
        case .idleOnly, .wholeObjectReaction, .goldenKingOfUwu:
            return CompanionAnimationClip(
                resting: renderer(resting),
                frames: [CompanionAnimationFrame(image: renderer(markup), delay: 0)],
                duration: 0.30,
                layerAnimation: typingLayerAnimation()
            )

        case .legoSmash:
            // Frame 1: charge-up — laser-charge builds at visor
            let chargeUp = SVGFrameBuilder(markup: resting)
                .set(class: "laser-charge", attr: "opacity", value: "1")
                .set(class: "laser-beams", attr: "opacity", value: "0")
                .set(class: "laser-impact", attr: "opacity", value: "0")
                .markup

            // Frame 2: full blast — beams + impact explode
            let blast = SVGFrameBuilder(markup: resting)
                .set(class: "laser-charge", attr: "opacity", value: "0.45")
                .set(class: "laser-beams", attr: "opacity", value: "1")
                .set(class: "laser-impact", attr: "opacity", value: "1")
                .set(class: "floor-crack", attr: "opacity", value: "1")
                .markup

            // Frame 3: decay — beams fade, impact lingers
            let decay = SVGFrameBuilder(markup: resting)
                .set(class: "laser-charge", attr: "opacity", value: "0")
                .set(class: "laser-beams", attr: "opacity", value: "0.5")
                .set(class: "laser-impact", attr: "opacity", value: "1")
                .markup

            return CompanionAnimationClip(
                resting: renderer(resting),
                frames: [
                    .init(image: renderer(chargeUp), delay: 0),
                    .init(image: renderer(blast), delay: 0.08),
                    .init(image: renderer(decay), delay: 0.19)
                ],
                duration: 0.34,
                layerAnimation: laserFiringLayerAnimation()
            )

        default:
            return CompanionAnimationClip(
                resting: renderer(resting),
                frames: [CompanionAnimationFrame(image: renderer(markup), delay: 0)],
                duration: 0.30,
                layerAnimation: typingLayerAnimation()
            )
        }
    }

    private static func thinkingClip(
        markup: String,
        preset: CompanionAnimationPreset,
        renderer: (String) -> NSImage
    ) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup, preset: preset)

        switch preset {
        case .legoSmash:
            // Dark Sentinel: brooding laser-charge visor shimmer at low opacity,
            // slow forward-lean loop — distinct from the shared thinkingLayerAnimation.
            let shimmer = SVGFrameBuilder(markup: resting)
                .set(class: "laser-charge", attr: "opacity", value: "0.3")
                .markup
            return CompanionAnimationClip(
                resting: renderer(resting),
                frames: [
                    .init(image: renderer(shimmer), delay: 0),
                    .init(image: renderer(resting), delay: 0.5)
                ],
                duration: 1.40,
                layerAnimation: darkSentinelThinkingLayerAnimation()
            )
        default:
            return CompanionAnimationClip(
                resting: renderer(resting),
                frames: [.init(image: renderer(resting), delay: 0)],
                duration: 1.25,
                layerAnimation: thinkingLayerAnimation()
            )
        }
    }

    private static func celebratingClip(
        markup: String,
        preset: CompanionAnimationPreset,
        renderer: (String) -> NSImage
    ) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup, preset: preset)
        return SharedFrameBuilders.celebratingClip(restingMarkup: resting, renderer: renderer)
    }

    private static func ragingClip(
        markup: String,
        preset: CompanionAnimationPreset,
        renderer: (String) -> NSImage
    ) -> CompanionAnimationClip {
        let resting = restingMarkup(from: markup, preset: preset)
        return SharedFrameBuilders.ragingClip(restingMarkup: resting, renderer: renderer)
    }

    // MARK: - Per-preset markup helpers

    private static func legoRestingMarkup(from markup: String) -> String {
        SVGFrameBuilder(markup: markup)
            .set(class: "lego-smash-arm", attr: "transform", value: "rotate(-145 88 116)")
            .set(class: "floor-crack", attr: "opacity", value: "0")
            .set(class: "impact-lines", attr: "opacity", value: "0")
            .set(class: "pixel-fire", attr: "opacity", value: "0")
            .set(class: "pixel-sparks", attr: "opacity", value: "0")
            .set(class: "laser-charge", attr: "opacity", value: "0")
            .set(class: "laser-beams", attr: "opacity", value: "0")
            .set(class: "laser-impact", attr: "opacity", value: "0")
            .markup
    }

    // MARK: - Layer animations (legacy presets)

    private static func typingLayerAnimation() -> CAKeyframeAnimation {
        SharedLayerAnimations.typing()
    }

    private static func laserFiringLayerAnimation() -> CAKeyframeAnimation {
        // Firing recoil: slight rise and backward tilt as charge builds,
        // then a sharp settle with tiny forward lean on blast, returning to identity.
        let animation = CAKeyframeAnimation(keyPath: "transform")
        animation.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -3, rotation: -2, scaleY: 1.01),
            AnimationTransform.make(y: -1, rotation: 1.5, scaleY: 0.99),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        animation.keyTimes = [0, 0.24, 0.56, 1]
        animation.duration = 0.34
        animation.timingFunctions = [
            CAMediaTimingFunction(name: .easeIn),
            CAMediaTimingFunction(controlPoints: 0.18, 0.9, 0.28, 1),
            CAMediaTimingFunction(name: .easeOut)
        ]
        return animation
    }

    private static func thinkingLayerAnimation() -> CAKeyframeAnimation {
        SharedLayerAnimations.thinking()
    }

    // Dark Sentinel brooding forward-lean thinking — slow, heavy, menacing
    private static func darkSentinelThinkingLayerAnimation() -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1),
            AnimationTransform.make(y: -3, rotation: -4, scaleY: 1.01),
            AnimationTransform.make(y: -1, rotation: 1, scaleY: 1.0),
            AnimationTransform.make(y: -4, rotation: -3, scaleY: 1.01),
            AnimationTransform.make(y: 0, rotation: 0, scaleY: 1)
        ]
        a.keyTimes = [0, 0.28, 0.54, 0.78, 1]
        a.duration = 1.40
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 4)
        return a
    }
}

// MARK: - SVGFrameBuilder

/// Chains SVG attribute mutations on `<g class="…">` tags for animation frame construction.
struct SVGFrameBuilder {
    private(set) var markup: String

    init(markup: String) {
        self.markup = markup
    }

    @discardableResult
    func set(class className: String, attr attributeName: String, value: String) -> SVGFrameBuilder {
        SVGFrameBuilder(markup: Self.applyMutation(
            to: markup,
            className: className,
            attributeName: attributeName,
            value: value
        ))
    }

    private static func applyMutation(
        to markup: String,
        className: String,
        attributeName: String,
        value: String
    ) -> String {
        let escapedClass = NSRegularExpression.escapedPattern(for: className)
        let groupPattern = #"<g\b(?=[^>]*\bclass=["'][^"']*\b"# + escapedClass + #"\b[^"']*["'])[^>]*>"#

        guard let groupRegex = try? NSRegularExpression(pattern: groupPattern) else {
            return markup
        }

        let matches = groupRegex.matches(
            in: markup,
            range: NSRange(markup.startIndex..<markup.endIndex, in: markup)
        )
        guard !matches.isEmpty else {
            return markup
        }

        let attrPattern = #"\s+"# + NSRegularExpression.escapedPattern(for: attributeName) + #"=["'][^"']*["']"#
        var result = markup
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            let originalTag = String(result[range])
            let isSelfClosing = originalTag.hasSuffix("/>")
            let trimmed = String(originalTag.dropLast(isSelfClosing ? 2 : 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: attrPattern, with: "", options: .regularExpression)
            let closing = isSelfClosing ? "/>" : ">"
            result.replaceSubrange(range, with: #"\#(trimmed) \#(attributeName)="\#(value)"\#(closing)"#)
        }
        return result
    }
}

// MARK: - AnimationTransform

/// Builds CATransform3D values for layer animations.
enum AnimationTransform {
    static func make(y: CGFloat, rotation degrees: CGFloat, scaleY: CGFloat) -> CATransform3D {
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, 0, y, 0)
        t = CATransform3DRotate(t, degrees * .pi / 180, 0, 0, 1)
        t = CATransform3DScale(t, 1, scaleY, 1)
        return t
    }
}
