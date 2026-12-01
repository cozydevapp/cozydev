import AppKit
import QuartzCore
import CozyCore

/// A tab whose wait still stands after its answer, and where it is: its middle and its bottom edge, in the scene
/// view's points, as the event's tab is given.
public struct FaintGlow: Equatable {
    public var tab: UUID
    public var x: Double
    public var top: Double
    public var light: AlarmLight

    public init(tab: UUID, x: Double, top: Double, light: AlarmLight) {
        self.tab = tab
        self.x = x
        self.top = top
        self.light = light
    }
}

/// The light of one event over the scene: the glow on the man's cap and the spark that comes loose, the 16
/// fireflies that fly from there to the waiting tab, and the soft glow behind the tab while it answers. Apart from
/// the event, a still glow stands behind every tab whose wait is faint, in its own root (`faintLayer`), where the
/// answer's glow settles to.
///
/// Plain Core Animation layers over the scene's own, so the scene's Metal drawing never redraws for them. The
/// owner calls `show` with each tick of its own display link while `wantsFrames` holds, and whenever anything it
/// passes changes; the glow behind the tab follows its keyframes with no link at all. Points are the view's, x from
/// the left and y down from the top: the root layer flips its geometry to match whatever its superlayer does.
public final class FireflyLayer {
    /// The root, framed to the view by the owner.
    public let layer = CALayer()
    /// The still glows behind faint tabs, framed with `layer` and placed just under it by the owner. Unlike the
    /// event they show in a still scene too, and hide only with the view.
    public let faintLayer = CALayer()
    /// How strong the still glow behind a faint tab stands, as a share of the answer's full glow. The answer's glow
    /// settles to it. It is set once, at launch (`COZYDEV_FAINT_GLOW`).
    public static var faintGlow = 1.0
    /// How often the owner's link ticks while the flies move: the scene's own 24, since at 60 the flies had
    /// WindowServer compositing a full screen in storm about 36 ms/s over the scene alone, and at 24 about 7
    /// (Task 8's measurement).
    public static var frameRate: Float = 24
    /// How many frames a second the tab's answer animates at: the glows behind the tab here, and the tab's light
    /// and heartbeat in the app (`TabLightLayer.answerFrameRate` reads this one value). With no rate of their own,
    /// Core Animation had WindowServer composite the window at the display's full 120 Hz for the answer's 5 s:
    /// about 148 ms/s in a full screen in storm, against 37 at rest. At 60 it is about 94, at 30 and 24 about 85
    /// (Task 8's follow-up); 24 is the scene's own rate, and below 30 buys nothing more.
    public static var answerFrameRate: Float = 24
    /// `answerFrameRate` as a range Core Animation takes, the same at both ends.
    public static var answerFrameRange: CAFrameRateRange {
        CAFrameRateRange(minimum: answerFrameRate, maximum: answerFrameRate, preferred: answerFrameRate)
    }
    /// Whether the glows add up where they overlap and over the scene, as light does, or are laid over each other.
    /// Read when a glow is made.
    public static var additive = true
    /// Whether macOS asks for less motion: a cue that goes is put out at once.
    static var reduceMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The tab's width, as the sketch draws it: the glows behind it stand from 10 pt inside one edge to 10 pt inside
    /// the other.
    static let tabWidth = 150.0
    static let flyGlowRadius = 7.0
    static let flyCoreRadius = 1.8
    static let flyCoreColor: UInt32 = 0xfffff0
    static let answerGlowRadius = 36.0
    static let answerGlowAlpha = 0.16
    static let sparkRadius = 4.0
    static let sparkRise = 14.0
    /// The time constant with which the swarm's end follows the tab.
    static let endEase = 0.25

    /// The glows behind the tab, the flies, and the cap's glow with its spark, from the back.
    let answer = CALayer()
    let flies = CALayer()
    let gesture = CALayer()

    /// What the current cue takes from the cap, which follows him through the gesture and is fixed when the flight
    /// starts, and where its end has eased to. The path is built from it once, and again only when the end, the
    /// corridor or the width changed, or the swarm took a new colour.
    private struct Course {
        var hat: SIMD2<Double>
        var column: Double
        var end: SIMD2<Double>
        var corridor: Double
        var textRight: Double?
        var width: Double
        var path: SwarmPath?
    }

    private var cue: LightCue?
    private var course: Course?
    private var lastNow: Date?
    private var colors: [UInt32] = []
    private var capGlow: CAGradientLayer?
    private var spark: CAGradientLayer?
    /// When the cue that went started to fade, and when it is put out.
    private var fadeStart: Date?
    /// The glow behind the tab's strength when the fade began.
    private var answerFade: Float = 1

    public private(set) var wantsFrames = false
    /// How many times a swarm's path has been built, for the tests.
    private(set) var pathBuilds = 0

    /// The still glow behind each faint tab, by tab, with the light it was coloured for.
    private var faintGroups: [UUID: (layer: CALayer, light: AlarmLight)] = [:]

    public init() {
        layer.anchorPoint = .zero
        layer.masksToBounds = false
        faintLayer.anchorPoint = .zero
        faintLayer.masksToBounds = false
        for part in [answer, flies, gesture] {
            part.anchorPoint = .zero
            layer.addSublayer(part)
        }
        Self.withoutActions { self.removeAll() }
    }

    /// Core Animation's own additive blend, `plusL`: the layer's light is added to what lies under it. It is set on
    /// each glow, not on the containers: on a container that draws nothing itself it changes nothing on screen.
    static let addition = "plusL"

    /// Whether the event and the still glows show in a scene with this motion: unless it is hidden. A still scene
    /// shows them too, so the answer's glow plays there and a cue that goes fades instead of vanishing.
    static func shows(in motion: SceneMotion) -> Bool { motion != .hidden }

    /// Whether the owner's link ticks: while the layer shows, it wants frames (the flies, or a fade) and the cue
    /// is not a still one.
    static func linkRuns(in motion: SceneMotion, wantsFrames: Bool, cueStill: Bool) -> Bool {
        shows(in: motion) && wantsFrames && !cueStill
    }

    /// Frames the root to the view's size, its sublayers' y running down whatever its superlayer's does.
    func frame(to size: CGSize, superlayerFlipped: Bool) {
        Self.withoutActions {
            layer.isGeometryFlipped = !superlayerFlipped
            layer.frame = CGRect(origin: .zero, size: size)
            for part in [answer, flies, gesture] { part.frame = layer.bounds }
            faintLayer.isGeometryFlipped = !superlayerFlipped
            faintLayer.frame = layer.frame
            for (group, _) in faintGroups.values { group.frame = faintLayer.bounds }
        }
    }

    /// Draws the cue at `now`. `tab` is the waiting tab's middle and bottom edge, `hat` the man's cap, `textRight`
    /// where the text ends on the right, all in the view's points. A nil cue puts out whatever shows, over
    /// `fadeSeconds`, or at once with Reduce Motion.
    public func show(
        cue next: LightCue?, tab: (x: Double, top: Double)?, hat: SIMD2<Double>?, textRight: Double?, size: CGSize,
        now: Date
    ) {
        Self.withoutActions {
            if let next {
                if fadeStart != nil, let cue, cue == next || Self.onlyRecoloured(cue, next) {
                    resume(now: now)
                }
                if let cue, Self.onlyRecoloured(cue, next) {
                    recolour(next)
                } else if next != cue {
                    start(next)
                }
                draw(next, tab: tab, hat: hat, textRight: textRight, size: size, now: now)
            } else {
                fade(now: now)
            }
            lastNow = now
        }
    }

    private func start(_ next: LightCue) {
        removeAll()
        cue = next
        course = nil
        fadeStart = nil
        colors = LightColors.colors(next.light)
    }

    /// The cue that was fading came back: the fade is called off, and everything stands at full again, the glow
    /// behind the tab with its keyframes timed from the answer's start as before.
    private func resume(now: Date) {
        fadeStart = nil
        flies.opacity = 1
        gesture.opacity = 1
        answer.opacity = Float(Self.faintGlow)
        if let cue, answer.sublayers != nil {
            answer.add(Self.strengthKeyframes(cue, at: now, in: answer), forKey: "strength")
        }
    }

    /// The same event in another light: urgency came during its gesture or its flight.
    private static func onlyRecoloured(_ a: LightCue, _ b: LightCue) -> Bool {
        a.light != b.light && a.tab == b.tab && a.start == b.start && a.kind == b.kind && a.still == b.still
    }

    /// Takes the new light's colours and keeps the course and the flies where they are: the path is built again in
    /// the new colours from the same course, so the swarm flies on without a jump. The glows behind the tab, if
    /// they show, are coloured afresh in place.
    private func recolour(_ next: LightCue) {
        cue = next
        colors = LightColors.colors(next.light)
        course?.path = nil
        recolourFlies = true
        if let glows = answer.sublayers {
            for (i, glow) in glows.enumerated() {
                guard let dot = glow as? CAGradientLayer else { continue }
                Self.setRadial(dot, color: LightColors.hue(colors, Double(i) / 6), alpha: Self.answerGlowAlpha)
            }
        }
    }

    /// Set when the swarm took a new colour, so the next frame paints its flies again.
    private var recolourFlies = false

    private func removeAll() {
        for part in [answer, flies, gesture] {
            part.sublayers = nil
            part.removeAllAnimations()
            part.opacity = 1
        }
        capGlow = nil
        spark = nil
        wantsFrames = false
    }

    // MARK: The event

    private func draw(_ cue: LightCue, tab: (x: Double, top: Double)?, hat: SIMD2<Double>?, textRight: Double?,
                      size: CGSize, now: Date) {
        let width = Double(size.width)
        let phase = LightTimeline.phase(cue, at: now)
        // A still cue stands still: the tab answers it by itself, and the scene shows nothing.
        guard !cue.still, !colors.isEmpty else {
            removeAll()
            return
        }

        // The event's clock counts from the gesture's start: through the lead before it nothing of the event shows,
        // but the frames go on, so the gesture begins on time.
        let t = now.timeIntervalSince(LightTimeline.gestureStart(cue))
        if t < 0 {
            removeAll()
            wantsFrames = cue.kind == .swarm
            return
        }
        var flight: TimeInterval?
        switch phase {
        case .gesture: break
        case .flight(let s): flight = s
        case .answer(let a): if cue.kind == .swarm, a < LightTimeline.tailSeconds { flight = LightTimeline.flightSeconds + a }
        case .faint: break
        }
        let gestureEnd = LightTimeline.gestureSeconds
        let sparkShows = cue.kind == .swarm && t >= gestureEnd / 2 && t < gestureEnd + LightTimeline.fadeSeconds

        if cue.kind == .swarm, let tab {
            var follows = false
            if case .gesture = phase { follows = true }
            fixCourse(tab: tab, hat: hat, textRight: textRight, width: width, follows: follows, now: now)
        }

        drawGesture(cue, phase: phase, t: t, sparkShows: sparkShows)
        if let flight, course != nil {
            drawFlies(cue, at: flight)
        } else if flies.sublayers != nil {
            flies.sublayers = nil
        }
        drawAnswer(cue, phase: phase, tab: tab, now: now)

        // The link moves the cap's glow, the spark and the flies; the answer moves by itself.
        let moving: Bool
        switch phase {
        case .gesture: moving = true
        case .flight: moving = true
        case .answer: moving = flight != nil || sparkShows
        case .faint: moving = false
        }
        wantsFrames = moving && cue.kind == .swarm
    }

    /// The cap and the column, taken afresh from his cap through the gesture (`follows`) and fixed from the
    /// flight's start, and the end eased toward the tab. An end within a hundredth of a point of the tab is at it,
    /// so a tab that stands still leaves the course, and so the path, unchanged.
    private func fixCourse(tab: (x: Double, top: Double), hat: SIMD2<Double>?, textRight: Double?, width: Double,
                           follows: Bool, now: Date) {
        let target = SwarmPath.end(tabMiddle: tab.x, tabBottom: tab.top, width: width)
        if var course {
            let dt = max(0, lastNow.map { now.timeIntervalSince($0) } ?? 0)
            let k = 1 - exp(-dt / Self.endEase)
            var end = course.end + (target - course.end) * k
            let left = target - end
            if (left.x * left.x + left.y * left.y).squareRoot() < 0.01 { end = target }
            let corridor = SwarmPath.corridor(tabBottom: tab.top)
            if end != course.end || corridor != course.corridor || width != course.width { course.path = nil }
            course.end = end
            course.corridor = corridor
            course.width = width
            if follows, let hat, hat != course.hat || textRight != course.textRight {
                course.hat = hat
                course.column = SwarmPath.column(hatX: hat.x, textRight: textRight, width: width)
                course.textRight = textRight
                course.path = nil
            }
            self.course = course
        } else if let hat {
            course = Course(
                hat: hat, column: SwarmPath.column(hatX: hat.x, textRight: textRight, width: width), end: target,
                corridor: SwarmPath.corridor(tabBottom: tab.top), textRight: textRight, width: width)
        }
    }

    private func drawGesture(_ cue: LightCue, phase: LightPhase, t: TimeInterval, sparkShows: Bool) {
        guard cue.kind == .swarm, let hat = course?.hat else {
            if gesture.sublayers != nil { gesture.sublayers = nil; capGlow = nil; spark = nil }
            return
        }
        if case .gesture(let progress) = phase {
            let g = sin(progress * .pi)
            let glow = capGlow ?? Self.radial(color: 0, alpha: 1)
            if capGlow == nil {
                capGlow = glow
                gesture.addSublayer(glow)
            }
            Self.setRadial(glow, color: LightColors.hue(colors, t * 0.4), alpha: 0.55 * g)
            Self.place(glow, at: hat, radius: 10 + 10 * g)
        } else if let glow = capGlow {
            glow.removeFromSuperlayer()
            capGlow = nil
        }

        if sparkShows {
            let made = spark ?? Self.radial(color: 0xffffff, alpha: 1)
            if spark == nil {
                spark = made
                gesture.addSublayer(made)
            }
            let rise = (t - LightTimeline.gestureSeconds / 2) * Self.sparkRise
            Self.place(made, at: hat + SIMD2(2, -4 - rise), radius: Self.sparkRadius)
            let after = t - LightTimeline.gestureSeconds
            made.opacity = Float(after > 0 ? max(0, 1 - after / LightTimeline.fadeSeconds) : 1)
        } else if let made = spark {
            made.removeFromSuperlayer()
            spark = nil
        }
    }

    private func drawFlies(_ cue: LightCue, at flight: TimeInterval) {
        guard var course else { return }
        let path: SwarmPath
        if let built = course.path {
            path = built
        } else {
            path = SwarmPath(
                hat: course.hat, column: course.column, end: course.end, corridor: course.corridor,
                textRight: course.textRight, width: course.width, colors: colors, seed: Self.seed(cue))
            pathBuilds += 1
            course.path = path
            self.course = course
        }
        let swarm = path.flies(at: flight)
        if flies.sublayers?.count != swarm.count * 2 {
            flies.sublayers = swarm.flatMap { fly in
                [Self.radial(color: fly.color, alpha: 0.35), Self.radial(color: Self.flyCoreColor, alpha: 0.9)]
            }
            recolourFlies = false
        }
        let parts = flies.sublayers ?? []
        if recolourFlies {
            for (i, fly) in swarm.enumerated() {
                if let glow = parts[2 * i] as? CAGradientLayer { Self.setRadial(glow, color: fly.color, alpha: 0.35) }
            }
            recolourFlies = false
        }
        for (i, fly) in swarm.enumerated() {
            let at = SIMD2(fly.x, fly.y)
            let glow = parts[2 * i], core = parts[2 * i + 1]
            Self.place(glow, at: at, radius: Self.flyGlowRadius)
            Self.place(core, at: at, radius: Self.flyCoreRadius)
            glow.opacity = Float(fly.alpha)
            core.opacity = Float(fly.alpha)
        }
    }

    /// The six glows behind the tab from the answer's start, their strength in keyframes over the 5 s that settle
    /// on `faintGlow`. After the answer they stand there until the tab's still glow is in place, then go at once:
    /// both are the same glow at the same strength, so nothing moves on screen.
    private func drawAnswer(_ cue: LightCue, phase: LightPhase, tab: (x: Double, top: Double)?, now: Date) {
        let shows: Bool
        switch phase {
        case .answer: shows = tab != nil
        case .faint: shows = tab != nil && answer.sublayers != nil && faintGroups[cue.tab] == nil
        case .gesture, .flight: shows = false
        }
        guard shows, let tab else {
            if answer.sublayers != nil {
                answer.sublayers = nil
                answer.removeAllAnimations()
                answer.opacity = 1
            }
            return
        }
        if answer.sublayers == nil {
            answer.sublayers = Self.glows(colors)
            answer.add(Self.strengthKeyframes(cue, at: now, in: answer), forKey: "strength")
            answer.opacity = Float(Self.faintGlow)
        }
        Self.placeGlows(answer, tab: tab)
    }

    /// The answer's strength over its 5 s as keyframes on `layer`'s clock, timed so that `now` is as far into them
    /// as it is into the cue's answer.
    private static func strengthKeyframes(_ cue: LightCue, at now: Date, in layer: CALayer) -> CAKeyframeAnimation {
        let steps = 50
        let keyframes = CAKeyframeAnimation(keyPath: "opacity")
        keyframes.values = (0...steps).map {
            LightTimeline.strength(LightTimeline.answerSeconds * Double($0) / Double(steps), faint: faintGlow)
        }
        keyframes.keyTimes = (0...steps).map { NSNumber(value: Double($0) / Double(steps)) }
        keyframes.duration = LightTimeline.answerSeconds
        let behind = now.timeIntervalSince(LightTimeline.answerStart(cue))
        keyframes.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - behind
        keyframes.fillMode = .both
        keyframes.isRemovedOnCompletion = false
        keyframes.preferredFrameRateRange = answerFrameRange
        return keyframes
    }

    /// The six glows behind a tab, in the light's colours along it, at the answer's full alpha.
    private static func glows(_ colors: [UInt32]) -> [CALayer] {
        (0..<6).map { i in radial(color: LightColors.hue(colors, Double(i) / 6), alpha: answerGlowAlpha) }
    }

    /// Lays a group's six glows along the tab, from 10 pt inside one edge to 10 pt inside the other, a little
    /// above its bottom edge.
    private static func placeGlows(_ group: CALayer, tab: (x: Double, top: Double)) {
        let y = tab.top - 13
        for (i, glow) in (group.sublayers ?? []).enumerated() {
            let x = tab.x - tabWidth / 2 + 10 + Double(i) * (tabWidth - 20) / 5
            place(glow, at: SIMD2(x, y), radius: answerGlowRadius)
        }
    }

    // MARK: Faint glows

    /// Stands a still glow behind each of these tabs, at `faintGlow`, and puts out those of tabs no longer among
    /// them over `fadeSeconds`, or at once with Reduce Motion. Placing, adding and colouring take no animation and
    /// no link, so a glow that stands costs no frames.
    public func setFaintGlows(_ glows: [FaintGlow]) {
        Self.withoutActions {
            var kept: Set<UUID> = []
            for glow in glows {
                kept.insert(glow.tab)
                let group: CALayer
                if let existing = faintGroups[glow.tab], existing.light == glow.light {
                    group = existing.layer
                } else {
                    if let existing = faintGroups[glow.tab] { existing.layer.removeFromSuperlayer() }
                    group = CALayer()
                    group.anchorPoint = .zero
                    group.frame = faintLayer.bounds
                    group.sublayers = Self.glows(LightColors.colors(glow.light))
                    group.opacity = Float(Self.faintGlow)
                    faintLayer.addSublayer(group)
                    faintGroups[glow.tab] = (group, glow.light)
                }
                group.frame = faintLayer.bounds
                Self.placeGlows(group, tab: (glow.x, glow.top))
            }
            for (tab, gone) in faintGroups where !kept.contains(tab) {
                faintGroups[tab] = nil
                Self.putOut(gone.layer)
            }
        }
        // The answer's glow, standing in for a glow that is now in place, goes.
        if let cue, case .faint = LightTimeline.phase(cue, at: Date()), faintGroups[cue.tab] != nil,
           answer.sublayers != nil {
            Self.withoutActions {
                answer.sublayers = nil
                answer.removeAllAnimations()
                answer.opacity = 1
            }
        }
    }

    private static func putOut(_ group: CALayer) {
        let from = group.presentation()?.opacity ?? group.opacity
        group.opacity = 0
        guard !reduceMotion() else {
            group.removeFromSuperlayer()
            return
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.toValue = 0
        fade.duration = LightTimeline.fadeSeconds
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        fade.preferredFrameRateRange = answerFrameRange
        // The group has left `faintGroups`, so nothing shows it again: it goes when its fade ends, finished or
        // interrupted, rather than stand in `faintLayer` unseen.
        fade.delegate = FadeEnd { [weak group] _ in group?.removeFromSuperlayer() }
        group.add(fade, forKey: "fade")
    }

    // MARK: Going

    /// The cue went: everything fades over `fadeSeconds` from the first `show` without it, then goes. The glow
    /// behind the tab fades from the strength it had then.
    private func fade(now: Date) {
        guard let gone = cue else {
            wantsFrames = false
            return
        }
        if fadeStart == nil {
            fadeStart = now
            let standing = answer.presentation()?.opacity ?? answer.opacity
            answer.removeAllAnimations()
            switch LightTimeline.phase(gone, at: now) {
            case .answer(let a):
                answerFade = Float(LightTimeline.strength(a, faint: Self.faintGlow))
            case .faint:
                // A tab still faint has its still glow by now, which takes over at once; otherwise the answer's
                // glow fades from where it settled.
                if faintGroups[gone.tab] != nil { answer.sublayers = nil }
                answerFade = standing
            case .gesture, .flight:
                answerFade = 1
            }
        }
        let left = 1 - now.timeIntervalSince(fadeStart ?? now) / LightTimeline.fadeSeconds
        if Self.reduceMotion() || left <= 1e-6 {
            removeAll()
            cue = nil
            course = nil
            fadeStart = nil
            return
        }
        flies.opacity = Float(left)
        gesture.opacity = Float(left)
        answer.opacity = answerFade * Float(left)
        wantsFrames = true
    }

    // MARK: Layers

    private static func withoutActions(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    /// The sketch's soft dot: `alpha` at the middle, 0.45 of it at 0.4 of the radius, nothing at the rim.
    static func radial(color: UInt32, alpha: Double) -> CAGradientLayer {
        let dot = CAGradientLayer()
        dot.type = .radial
        dot.startPoint = CGPoint(x: 0.5, y: 0.5)
        dot.endPoint = CGPoint(x: 1, y: 1)
        dot.locations = [0, 0.4, 1]
        if additive { dot.compositingFilter = addition }
        setRadial(dot, color: color, alpha: alpha)
        return dot
    }

    static func setRadial(_ dot: CAGradientLayer, color: UInt32, alpha: Double) {
        dot.colors = [alpha, alpha * 0.45, 0].map { LightPaint.color(color, alpha: CGFloat($0)) }
    }

    static func place(_ dot: CALayer, at point: SIMD2<Double>, radius: Double) {
        dot.bounds = CGRect(x: 0, y: 0, width: 2 * radius, height: 2 * radius)
        dot.position = CGPoint(x: point.x, y: point.y)
    }

    /// The same swarm for the same cue.
    static func seed(_ cue: LightCue) -> UInt64 {
        var seed = UInt64(bitPattern: Int64((cue.start.timeIntervalSince1970 * 1000).rounded()))
        // Bounded by the type: a UUID's 16 bytes, read only; no theme data reaches it.
        withUnsafeBytes(of: cue.tab.uuid) { bytes in
            for (i, byte) in bytes.enumerated() { seed ^= UInt64(byte) << (UInt64(i % 8) * 8) }
        }
        return seed
    }
}

/// Calls back when an animation stops, saying whether it ran to its end: a fade that was interrupted must leave
/// what it faded. Core Animation holds its delegate strongly, so this small object, not the layer, is the delegate.
public final class FadeEnd: NSObject, CAAnimationDelegate {
    private let done: (Bool) -> Void
    public init(_ done: @escaping (Bool) -> Void) { self.done = done }
    public func animationDidStop(_ animation: CAAnimation, finished: Bool) { done(finished) }
}

/// The lights' colours, given as 0xRRGGBB, as Core Graphics takes them.
public enum LightPaint {
    public static func color(_ rgb: UInt32, alpha: CGFloat) -> CGColor {
        CGColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
}
