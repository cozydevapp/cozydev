import Foundation
import QuartzCore
import Testing
import CozyCore
@testable import SceneEngine

@Suite(.serialized) struct FireflyLayerTests {
    static let start = Date(timeIntervalSince1970: 1_800_000_000)
    static let size = CGSize(width: 800, height: 500)
    static let hat = SIMD2<Double>(100, 400)
    static let tab = (x: 600.0, top: 33.0)

    static func cue(still: Bool = false, kind: LightCue.Kind = .swarm) -> LightCue {
        LightCue(tab: UUID(), kind: kind, start: start, light: .asking, still: still)
    }

    /// The gesture's, the flight's, the tail's and the answer's seconds.
    static let g = LightTimeline.gestureSeconds, f = LightTimeline.flightSeconds
    static let tail = LightTimeline.tailSeconds, answer = LightTimeline.answerSeconds

    /// Seconds after the gesture's start of a moving swarm cued at `start`, past its lead.
    static func at(_ t: TimeInterval) -> Date { LightTimeline.gestureStart(cue()).addingTimeInterval(t) }

    static func show(
        _ layer: FireflyLayer, _ cue: LightCue?, at t: TimeInterval, hat: SIMD2<Double> = hat,
        tab: (x: Double, top: Double) = tab, textRight: Double? = 500
    ) {
        layer.show(cue: cue, tab: tab, hat: hat, textRight: textRight, size: size, now: at(t))
    }

    static func flyCount(_ layer: FireflyLayer) -> Int { layer.flies.sublayers?.count ?? 0 }

    /// Each fly's place: its glow's position, the even sublayers.
    static func places(_ layer: FireflyLayer) -> [CGPoint] {
        (layer.flies.sublayers ?? []).enumerated().filter { $0.offset % 2 == 0 }.map(\.element.position)
    }

    static func farthest(_ a: [CGPoint], _ b: [CGPoint]) -> Double {
        zip(a, b).map { hypot(Double($0.x - $1.x), Double($0.y - $1.y)) }.max() ?? .infinity
    }

    @Test func flightHasSixteenFlies() {
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: 0.2)
        #expect(layer.wantsFrames)
        Self.show(layer, cue, at: Self.g + 1)
        #expect(Self.flyCount(layer) == 32)
        #expect(layer.wantsFrames)
    }

    @Test func nothingAfterTheFlight() {
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: 2)
        Self.show(layer, cue, at: Self.g + Self.f + 0.3)
        #expect(Self.flyCount(layer) == 32, "the tail")
        #expect(layer.wantsFrames)
        Self.show(layer, cue, at: Self.g + Self.f + Self.tail + 0.01)
        #expect(Self.flyCount(layer) == 0)
        #expect((layer.gesture.sublayers ?? []).isEmpty)
        #expect(!layer.wantsFrames)
    }

    @Test func answerGlowHasNoLink() {
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: 3)
        Self.show(layer, cue, at: Self.g + Self.f + 2)
        #expect(!layer.wantsFrames)
        #expect(layer.answer.sublayers?.count == 6)
        #expect(layer.answer.animation(forKey: "strength") != nil)
    }

    /// The answer's glow outlasts the answer until the tab's still glow is placed. The cue starts in the real past,
    /// since `setFaintGlows` reads the phase from the clock.
    @Test func answerGlowStaysUntilTheStillGlowIsPlaced() {
        let layer = FireflyLayer()
        let began = Date().addingTimeInterval(-20)
        let cue = LightCue(tab: UUID(), kind: .swarm, start: began, light: .asking, still: false)
        func show(_ t: TimeInterval) {
            layer.show(cue: cue, tab: Self.tab, hat: Self.hat, textRight: 500, size: Self.size,
                       now: LightTimeline.gestureStart(cue).addingTimeInterval(t))
        }
        show(Self.g + Self.f + 2)
        #expect(layer.answer.sublayers?.count == 6)
        // Past the answer's end, with no still glow, it stays.
        show(Self.g + Self.f + Self.answer + 0.05)
        #expect(layer.answer.sublayers?.count == 6)
        show(Self.g + Self.f + Self.answer + 3)
        #expect(layer.answer.sublayers?.count == 6)
        #expect(!layer.wantsFrames)
        // The tab's still glow takes over, and the answer's goes.
        layer.setFaintGlows([FaintGlow(tab: cue.tab, x: Self.tab.x, top: Self.tab.top, light: .asking)])
        #expect((layer.answer.sublayers ?? []).isEmpty)
        #expect(layer.faintLayer.sublayers?.count == 1)
    }

    @Test func noCueRemovesTheAnswerGlow() {
        let before = FireflyLayer.reduceMotion
        defer { FireflyLayer.reduceMotion = before }
        FireflyLayer.reduceMotion = { false }
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: Self.g + Self.f + 2)
        #expect(layer.answer.sublayers?.count == 6)
        Self.show(layer, nil, at: Self.g + Self.f + 2.1)
        #expect(layer.wantsFrames, "it fades")
        Self.show(layer, nil, at: Self.g + Self.f + 2.1 + 0.4)
        #expect((layer.answer.sublayers ?? []).isEmpty)
        #expect(!layer.wantsFrames)
    }

    @Test func stillCueDrawsNoFlies() {
        let layer = FireflyLayer()
        let cue = Self.cue(still: true)
        for t in [0.1, 0.5, 2, 4.9] {
            Self.show(layer, cue, at: t)
            #expect(Self.flyCount(layer) == 0)
            #expect((layer.gesture.sublayers ?? []).isEmpty)
            #expect(!layer.wantsFrames)
        }
    }

    @Test func goneCueFadesOut() {
        let before = FireflyLayer.reduceMotion
        defer { FireflyLayer.reduceMotion = before }
        FireflyLayer.reduceMotion = { false }
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: 2)
        #expect(Self.flyCount(layer) == 32)
        Self.show(layer, nil, at: 2.1)
        #expect(layer.wantsFrames, "it fades")
        Self.show(layer, nil, at: 2.25)
        #expect(Self.flyCount(layer) == 32)
        #expect(layer.flies.opacity < 1 && layer.flies.opacity > 0)
        Self.show(layer, nil, at: 2.1 + 0.3)
        #expect(Self.flyCount(layer) == 0)
        #expect((layer.gesture.sublayers ?? []).isEmpty)
        #expect((layer.answer.sublayers ?? []).isEmpty)
        #expect(!layer.wantsFrames)
    }

    @Test func goneCueGoesAtOnceWithReduceMotion() {
        let before = FireflyLayer.reduceMotion
        defer { FireflyLayer.reduceMotion = before }
        FireflyLayer.reduceMotion = { true }
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: 2)
        #expect(Self.flyCount(layer) == 32)
        Self.show(layer, nil, at: 2.1)
        #expect(Self.flyCount(layer) == 0)
        #expect((layer.gesture.sublayers ?? []).isEmpty)
        #expect((layer.answer.sublayers ?? []).isEmpty)
        #expect(!layer.wantsFrames)
    }

    @Test func theClimbIsFixedAtTheStart() {
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: Self.g + 0.5)
        let before = Self.places(layer)
        // The column moves from right of the text (516) to the hat, were it taken afresh.
        Self.show(layer, cue, at: Self.g + 0.5 + 1.0 / 60, hat: Self.hat + SIMD2(30, 0), textRight: 790)
        let after = Self.places(layer)
        #expect(before.count == 16 && after.count == 16)
        #expect(Self.farthest(before, after) <= 6)
    }

    @Test func aJumpOfTheTabIsEasedTo() {
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: Self.g + 3.5)
        let before = Self.places(layer)
        Self.show(layer, cue, at: Self.g + 3.5 + 1.0 / 60, tab: (Self.tab.x + 40, Self.tab.top))
        let after = Self.places(layer)
        #expect(before.count == 16 && after.count == 16)
        #expect(Self.farthest(before, after) <= 6)
    }

    /// Urgency during the flight colours the same swarm afresh: the flies fly on from where they are, in the same
    /// layers, in the urgent light.
    @Test func urgencyRecoloursTheSwarmWithoutAJump() throws {
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: Self.g + 1.5)
        let before = Self.places(layer)
        let parts = (layer.flies.sublayers ?? []).map(ObjectIdentifier.init)
        let builds = layer.pathBuilds
        var urgent = cue
        urgent.light = .urgent
        // He has walked on meanwhile; a swarm started afresh would leave from his cap now.
        Self.show(layer, urgent, at: Self.g + 1.5 + 1.0 / 24, hat: Self.hat + SIMD2(40, 0))
        let after = Self.places(layer)
        // Where the same swarm would be without the urgency, in a layer of its own: exactly there.
        let control = FireflyLayer()
        Self.show(control, cue, at: Self.g + 1.5)
        Self.show(control, cue, at: Self.g + 1.5 + 1.0 / 24)
        #expect(before.count == 16 && after.count == 16)
        #expect(Self.farthest(Self.places(control), after) < 1e-9)
        #expect((layer.flies.sublayers ?? []).map(ObjectIdentifier.init) == parts, "the same fly layers")
        #expect(layer.pathBuilds == builds + 1, "the path again, in the new colours, from the same course")
        let glow = try #require(layer.flies.sublayers?.first as? CAGradientLayer)
        let first = try #require(glow.colors?.first)
        let rgb = (first as! CGColor).components ?? []
        let urgentHues = (0...100).map { LightColors.hue(LightColors.colors(.urgent), Double($0) / 100) }
        let near = urgentHues.contains { hue in
            abs(Double(hue >> 16 & 0xFF) / 255 - Double(rgb[0])) < 0.02
                && abs(Double(hue >> 8 & 0xFF) / 255 - Double(rgb[1])) < 0.02
                && abs(Double(hue & 0xFF) / 255 - Double(rgb[2])) < 0.02
        }
        #expect(near, "the fly's glow is in the urgent light: \(rgb)")
        #expect(layer.wantsFrames)
    }

    /// A cue that goes during its answer fades out over 0.3 s, whatever the scene's motion: the layer shows and the
    /// link runs in a still scene for the fade, and the layer keeps no cue once it is out.
    @Test func aGoneCueFadesInAStillScene() {
        let before = FireflyLayer.reduceMotion
        defer { FireflyLayer.reduceMotion = before }
        FireflyLayer.reduceMotion = { false }
        #expect(FireflyLayer.shows(in: .still))
        #expect(FireflyLayer.shows(in: .alarm) && FireflyLayer.shows(in: .moving(light: false)))
        #expect(!FireflyLayer.shows(in: .hidden))

        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: Self.g + Self.f + 1)
        #expect(layer.answer.sublayers?.count == 6)
        #expect(!FireflyLayer.linkRuns(in: .still, wantsFrames: layer.wantsFrames, cueStill: false), "the answer needs no link")
        Self.show(layer, nil, at: Self.g + Self.f + 1.1)
        #expect(layer.wantsFrames, "it fades")
        #expect(FireflyLayer.linkRuns(in: .still, wantsFrames: layer.wantsFrames, cueStill: false))
        #expect(!FireflyLayer.linkRuns(in: .hidden, wantsFrames: layer.wantsFrames, cueStill: false))
        Self.show(layer, nil, at: Self.g + Self.f + 1.25)
        #expect(layer.answer.opacity > 0 && layer.answer.opacity < 1)
        Self.show(layer, nil, at: Self.g + Self.f + 1.1 + 0.3)
        #expect((layer.answer.sublayers ?? []).isEmpty)
        #expect(!layer.wantsFrames)
        // A new cue after it starts afresh, with no fade left over.
        let next = LightCue(tab: UUID(), kind: .swarm, start: Self.at(20), light: .asking, still: false)
        Self.show(layer, next, at: 20 + LightTimeline.leadSeconds + 0.2)
        #expect(layer.wantsFrames)
        #expect(layer.flies.opacity == 1 && layer.gesture.opacity == 1)
    }

    /// The cap's glow and the spark follow him while he moves in the gesture; the flight then leaves from where the
    /// cap was when it started.
    @Test func theGestureFollowsTheCap() throws {
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: 0.2)
        let moved = Self.hat + SIMD2(30, -5)
        Self.show(layer, cue, at: 0.5, hat: moved)
        let glow = try #require(layer.gesture.sublayers?.first)
        #expect(glow.position == CGPoint(x: moved.x, y: moved.y))
        // At the flight's start the cap is fixed: a later move of his leaves the swarm's start where it was.
        Self.show(layer, cue, at: Self.g + 0.01, hat: moved)
        let before = Self.places(layer)
        Self.show(layer, cue, at: Self.g + 0.01 + 1.0 / 24, hat: moved + SIMD2(40, 0))
        let after = Self.places(layer)
        #expect(before.count == 16 && after.count == 16)
        #expect(Self.farthest(before, after) <= 6)
        // The flies leave from near the moved cap, not the first one.
        let middle = before.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x / 16, y: $0.y + $1.y / 16) }
        #expect(hypot(Double(middle.x) - moved.x, Double(middle.y) - moved.y)
            < hypot(Double(middle.x) - Self.hat.x, Double(middle.y) - Self.hat.y))
    }

    /// The spark leaves the cap halfway through the gesture, which waits out the lead: not before, counted from the
    /// cue's start.
    @Test func theSparkLeavesTheCapOnlyAfterTheLead() {
        let tick = 1.0 / 24
        let cue = Self.cue()
        let leaves = LightTimeline.leadSeconds + Self.g / 2
        func sparkShown(at t: TimeInterval) -> Bool {
            let layer = FireflyLayer()
            layer.show(cue: cue, tab: Self.tab, hat: Self.hat, textRight: 500, size: Self.size,
                       now: cue.start.addingTimeInterval(t))
            // In the gesture its layer holds the cap's glow, and the spark beside it once it shows.
            return layer.gesture.sublayers?.count == 2
        }
        #expect(!sparkShown(at: leaves - tick))
        #expect(sparkShown(at: leaves + tick))
    }

    /// The gesture leaves from his cap when his frame reaches outside his box: the cap's middle in the frame's own
    /// pixels, moved by where the frame starts in his box, and mirrored about his box's middle.
    @Test func hatPointFollowsALargeFrame() throws {
        let stand = ManSprites.frames(.stand)[0]
        let s = stand.sprite
        var pixels = [UInt8](repeating: 0, count: 29 * 30)
        for y in 0..<s.height { for x in 0..<s.width { pixels[(y + 8) * 29 + x + 3] = s.pixels[y * s.width + x] } }
        let sprite = IndexedSprite(width: 29, height: 30, pixels: pixels)
        let large = ManFrame(sprite: sprite, face: stand.face, origin: (-3, -8))
        for mirrored in [false, true] {
            let own = try #require(DocScene.capMiddle(sprite, mirrored: mirrored))
            let cap = try #require(DocScene.capMiddle(large, mirrored: mirrored))
            #expect(cap == own + SIMD2(-3, -8), "mirrored \(mirrored)")
            let standing = try #require(DocScene.capMiddle(stand, mirrored: mirrored))
            #expect(abs(cap.x - standing.x) < 1e-9 && abs(cap.y - standing.y) < 1e-9, "mirrored \(mirrored)")
        }
    }

    /// Lifted up the UFO's beam, his cap is as many points higher as he is, where his box is drawn, and his x is kept;
    /// so is the box's middle a frame without a cap gives.
    @Test func hatPointRisesWithTheLift() throws {
        let ground = ManPlacement(x: 100, feetRow: 400, pose: .blown, frame: 0, facingRight: true, hidden: false)
        var lifted = ground
        lifted.lift = 46
        let low = try #require(DocScene.hatPoint(of: ground))
        let high = try #require(DocScene.hatPoint(of: lifted))
        #expect(high == low - SIMD2(0, 46))
    }

    /// While he sends the light, the cap the spark leaves from is the gesture's: read from the moment's frame, the
    /// cap lifted like a lid, and back on the pose's frame once the gesture is over.
    @Test func hatPointFollowsTheSendGesture() throws {
        let renderer = try SceneRenderer.make()
        let scene = DocScene(doc: try DocSceneTests.validated(DocSceneTests.doc()), world: { WorldInputs() })
        try scene.prepare(renderer)
        var signals = SceneSignals()
        _ = scene.revision(layer: DocSceneTests.man, frame: DocSceneTests.frame(0))
        let standing = try #require(scene.hatPoint(view: 1))
        signals.beckon = Beckon(x: 600, light: .asking, since: DocSceneTests.day, moving: true)
        signals.beckon!.cue = LightCue(
            tab: UUID(), kind: .swarm, start: DocSceneTests.day, light: .asking, still: false)
        // The director first sees the cue at 0.1 s and begins the gesture when the lead is out.
        let seen = 0.1, begun = seen + LightTimeline.leadSeconds
        _ = scene.revision(layer: DocSceneTests.man, frame: DocSceneTests.frame(seen, signals: signals))
        _ = scene.revision(layer: DocSceneTests.man, frame: DocSceneTests.frame(begun, signals: signals))
        _ = scene.revision(layer: DocSceneTests.man, frame: DocSceneTests.frame(begun + 0.45, signals: signals))
        let man = try #require(scene.directorOutput(view: 1)).man
        let moment = try #require(man.moment)
        #expect(moment.moment == .send && moment.frame == 2)
        let lifted = ManSprites.moment(.send)[moment.frame]
        let cap = try #require(DocScene.capMiddle(lifted, mirrored: !man.facingRight))
        let hat = try #require(scene.hatPoint(view: 1))
        #expect(hat == SIMD2(Double(man.x) + cap.x, Double(man.feetRow - DocScene.manBox.height) + cap.y))
        #expect(hat.y < standing.y, "the cap is lifted")
        let length = (ManSprites.momentHolds[ManMoment.send.rawValue] ?? []).reduce(0, +)
        _ = scene.revision(layer: DocSceneTests.man, frame: DocSceneTests.frame(begun + length + 0.5, signals: signals))
        #expect(scene.directorOutput(view: 1)?.man.moment == nil)
        #expect(scene.hatPoint(view: 1) == standing)
    }

    /// The swarm's path is built once for a course that does not change, and again when the tab moves.
    @Test func thePathIsBuiltOnceForAStillCourse() {
        let layer = FireflyLayer()
        let cue = Self.cue()
        for k in 0..<48 {
            Self.show(layer, cue, at: Self.g + 0.5 + Double(k) / 24)
        }
        #expect(layer.pathBuilds == 1)
        Self.show(layer, cue, at: Self.g + 0.5 + 2 + 1.0 / 24, tab: (Self.tab.x + 40, Self.tab.top))
        #expect(layer.pathBuilds == 2)
    }

    /// A faint tab's still glow whose fade is interrupted still goes: nothing would ever show it again.
    @Test func anInterruptedFadeStillTakesTheGlowAway() async throws {
        let before = FireflyLayer.reduceMotion
        defer { FireflyLayer.reduceMotion = before }
        FireflyLayer.reduceMotion = { false }
        let layer = FireflyLayer()
        let tab = UUID()
        layer.setFaintGlows([FaintGlow(tab: tab, x: 300, top: 33, light: .asking)])
        let group = try #require(layer.faintLayer.sublayers?.first)
        layer.setFaintGlows([])
        #expect(group.animation(forKey: "fade") != nil, "it fades")
        #expect(layer.faintLayer.sublayers?.count == 1)
        // Interrupted: the animation is taken off before it ends.
        group.removeAnimation(forKey: "fade")
        CATransaction.flush()
        for _ in 0..<50 where layer.faintLayer.sublayers?.isEmpty == false {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect((layer.faintLayer.sublayers ?? []).isEmpty)
    }

    /// A cue that goes and comes back within the fade stands at full again, and a later fade runs its whole 0.3 s.
    @Test func aCueThatComesBackDuringItsFadeStandsAtFull() {
        let before = FireflyLayer.reduceMotion
        defer { FireflyLayer.reduceMotion = before }
        FireflyLayer.reduceMotion = { false }
        let layer = FireflyLayer()
        let cue = Self.cue()
        Self.show(layer, cue, at: 2)
        Self.show(layer, nil, at: 2.1)
        Self.show(layer, nil, at: 2.25)
        #expect(layer.flies.opacity < 1)
        // Back, in the urgent light as well.
        var urgent = cue
        urgent.light = .urgent
        Self.show(layer, urgent, at: 2.3)
        #expect(layer.flies.opacity == 1 && layer.gesture.opacity == 1)
        #expect(Self.flyCount(layer) == 32)
        #expect(layer.wantsFrames)
        // The next fade starts afresh: halfway through it the flies still show.
        Self.show(layer, nil, at: 3)
        Self.show(layer, nil, at: 3.15)
        #expect(layer.flies.opacity > 0.3 && layer.flies.opacity < 0.7)
        #expect(Self.flyCount(layer) == 32)

        // In the answer the glow behind the tab gets its keyframes back.
        let answering = FireflyLayer()
        Self.show(answering, cue, at: Self.g + Self.f + 1)
        Self.show(answering, nil, at: Self.g + Self.f + 1.1)
        #expect(answering.answer.animation(forKey: "strength") == nil)
        Self.show(answering, cue, at: Self.g + Self.f + 1.2)
        #expect(answering.answer.animation(forKey: "strength") != nil)
        #expect(answering.answer.opacity == Float(FireflyLayer.faintGlow))
        #expect(answering.answer.sublayers?.count == 6)
    }
}
