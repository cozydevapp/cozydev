import AppKit
import CozyCore
import SceneEngine

/// The light a waiting tab shows under its name: a tint across the glass and
/// a bright arc that runs round its edge. Both follow `LightTimeline`: in an
/// answer the arc turns and their strength rises, holds and settles over 5 s,
/// all as Core Animation keyframes timed from the answer's start, so a tab
/// that answers late joins at the right moment and the app does no work per
/// frame. Afterwards, or as `.faint`, they stand still at `faintStrength`.
///
/// The arc is a conic gradient larger than the tab that turns inside a
/// container the size of the tab; the container carries the mask, a 1.5 pt
/// ring along the tab's rounded edge, so the ring stays put while the light
/// runs along it.
final class TabLightLayer: CALayer {
    private static let ringWidth: CGFloat = 1.5
    private static let tintAlpha: CGFloat = 0.22

    /// How many frames a second the answer's animations ask for: the tint, the
    /// arc, their strength, the heartbeat and the fade. It is one value with
    /// the glows behind the tab, `FireflyLayer.answerFrameRate`.
    static var answerFrameRate: Float {
        get { FireflyLayer.answerFrameRate }
        set { FireflyLayer.answerFrameRate = newValue }
    }

    static var answerFrameRange: CAFrameRateRange { FireflyLayer.answerFrameRange }

    private let tint = CAGradientLayer()
    private let arc = CALayer()
    private let ring = CALayer()
    private let conic = CAGradientLayer()

    init(cornerRadius: CGFloat) {
        super.init()
        opacity = 0
        isHidden = true

        tint.startPoint = CGPoint(x: 0, y: 0.5)
        tint.endPoint = CGPoint(x: 1, y: 0.5)
        tint.cornerRadius = cornerRadius
        tint.cornerCurve = .continuous
        tint.masksToBounds = true
        addSublayer(tint)

        // The ring's own border is the mask: it has the tab's continuous
        // corners exactly, which a path would not.
        ring.borderWidth = Self.ringWidth
        ring.borderColor = NSColor.black.cgColor
        ring.cornerRadius = cornerRadius
        ring.cornerCurve = .continuous
        arc.mask = ring
        // Flipped, so the conic's angles and its turn run clockwise from the
        // top, as in the sketch.
        arc.isGeometryFlipped = true
        conic.type = .conic
        conic.startPoint = CGPoint(x: 0.5, y: 0.5)
        conic.endPoint = CGPoint(x: 0.5, y: 0)
        arc.addSublayer(conic)
        addSublayer(arc)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Fits the light to the tab. Only sizes change here, never animations.
    func fit(_ bounds: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame = bounds
        tint.frame = bounds
        arc.frame = bounds
        ring.frame = bounds
        // A square that covers the tab whichever way it is turned.
        let side = (bounds.width * bounds.width + bounds.height * bounds.height).squareRoot()
        conic.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        conic.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    private static func color(_ rgb: UInt32, _ alpha: CGFloat) -> CGColor { LightPaint.color(rgb, alpha: alpha) }

    /// The colours of one alarm light, at full strength; strength is the
    /// layers' opacity.
    private func paint(_ light: AlarmLight) {
        let colors = LightColors.colors(light)
        let c1 = LightColors.hue(colors, 0), c2 = LightColors.hue(colors, 0.4)
        let bright = LightColors.mix(c1, 0xFFFFFF, 0.3)
        tint.colors = [Self.color(c1, Self.tintAlpha), Self.color(c2, Self.tintAlpha)]
        let dim = Self.color(c1, 0.12)
        conic.colors = [dim, Self.color(bright, 0.95), Self.color(c2, 0.9), dim, dim]
        conic.locations = [0, 50.0 / 360, 100.0 / 360, 160.0 / 360, 1].map { NSNumber(value: $0) }
    }

    private static let animationKeys = ["strength", "turn"]

    private func removeLightAnimations() {
        for key in Self.animationKeys {
            tint.removeAnimation(forKey: key)
            arc.removeAnimation(forKey: key)
            conic.removeAnimation(forKey: key)
        }
        removeAnimation(forKey: "fade")
    }

    /// Shows the light standing still at this strength, the arc where the
    /// answer leaves it.
    func showStill(_ light: AlarmLight, strength: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        removeLightAnimations()
        paint(light)
        isHidden = false
        opacity = 1
        tint.opacity = Float(strength)
        arc.opacity = Float(strength)
        conic.setAffineTransform(Self.restingTurn)
        CATransaction.commit()
    }

    /// Settles the light to stand still at this strength, easing from wherever it is shown now over `fadeSeconds`:
    /// its strength, the arc to where it rests by the shorter way round, and a light caught fading out back to
    /// full. Each ease whose value is already at its target is left out, so a light that is already there, as at an
    /// answer's natural end, takes none. Without `animated`, or from a light that was hidden, it stands there at
    /// once. Returns whether any ease was added.
    @discardableResult
    func settle(_ light: AlarmLight, strength: Double, animated: Bool) -> Bool {
        guard animated, !isHidden else {
            showStill(light, strength: strength)
            return false
        }
        let tintFrom = tint.presentation()?.opacity ?? tint.opacity
        let arcFrom = arc.presentation()?.opacity ?? arc.opacity
        let shown = conic.presentation()?.affineTransform() ?? conic.affineTransform()
        let layerFrom = presentation()?.opacity ?? opacity
        showStill(light, strength: strength)
        let resting = Self.restingTurn
        var turn = atan2(Double(shown.b), Double(shown.a)) - atan2(Double(resting.b), Double(resting.a))
        turn -= (turn / (2 * .pi)).rounded() * 2 * .pi
        var eased = false
        func ease(_ target: CALayer, _ keyPath: String, key: String, from: Double, to: Double, additive: Bool = false) {
            guard abs(from - to) > 1e-3 else { return }
            let move = CABasicAnimation(keyPath: keyPath)
            move.fromValue = from
            move.toValue = to
            move.isAdditive = additive
            move.duration = LightTimeline.fadeSeconds
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)
            move.preferredFrameRateRange = Self.answerFrameRange
            target.add(move, forKey: key)
            eased = true
        }
        ease(tint, "opacity", key: "strength", from: Double(tintFrom), to: strength)
        ease(arc, "opacity", key: "strength", from: Double(arcFrom), to: strength)
        // The turn is added to the resting one, from the angle shown back to none.
        ease(conic, "transform.rotation.z", key: "turn", from: turn, to: 0, additive: true)
        // A light that was fading out comes back from where the fade had it.
        ease(self, "opacity", key: "fade", from: Double(layerFrom), to: 1)
        return eased
    }

    /// Where the arc rests after an answer: `arcTurns(5)` mod 1.
    private static var restingTurn: CGAffineTransform {
        let turns = LightTimeline.arcTurns(LightTimeline.answerSeconds)
        return CGAffineTransform(rotationAngle: (turns - turns.rounded(.down)) * 2 * .pi)
    }

    /// Runs the 5 s answer from `begin`, a time in this layer's time space
    /// that may lie in the past, and leaves the model on the faint values the
    /// answer ends on.
    func showAnswer(_ light: AlarmLight, begin: CFTimeInterval) {
        showStill(light, strength: LightTimeline.faintStrength)
        let seconds = LightTimeline.answerSeconds

        // The strength sampled 30 times a second, close enough to follow
        // the settle's smoothstep (`LightTimeline.strength`).
        let steps = Int(seconds * 30)
        let strength = CAKeyframeAnimation(keyPath: "opacity")
        strength.values = (0...steps).map { LightTimeline.strength(seconds * Double($0) / Double(steps)) }
        strength.keyTimes = (0...steps).map { NSNumber(value: Double($0) / Double(steps)) }
        strength.calculationMode = .linear
        strength.duration = seconds
        strength.beginTime = begin
        strength.fillMode = .backwards
        strength.preferredFrameRateRange = Self.answerFrameRange
        tint.add(strength, forKey: "strength")
        arc.add(strength, forKey: "strength")

        // The arc turns at a steady 240 degrees a second and ends where the
        // model rests, a whole number of turns away.
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = 0
        turn.toValue = LightTimeline.arcTurns(seconds) * 2 * .pi
        turn.duration = seconds
        turn.beginTime = begin
        turn.fillMode = .backwards
        turn.preferredFrameRateRange = Self.answerFrameRange
        conic.add(turn, forKey: "turn")
    }

    /// Fades the light out over `fadeSeconds`, or at once.
    func hide(animated: Bool) {
        guard !isHidden else { return }
        let from = presentation()?.opacity ?? opacity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        opacity = 0
        CATransaction.commit()
        guard animated else {
            removeLightAnimations()
            isHidden = true
            return
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.toValue = 0
        fade.duration = LightTimeline.fadeSeconds
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        fade.preferredFrameRateRange = Self.answerFrameRange
        fade.delegate = FadeEnd { [weak self] finished in
            // A light shown again during the fade has opacity 1 by now.
            guard finished, let self, self.opacity == 0 else { return }
            self.removeLightAnimations()
            self.isHidden = true
        }
        add(fade, forKey: "fade")
    }
}
