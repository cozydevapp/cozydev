import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A moving scene in which nothing moves by the clock rests (R8): its revision is the still frame's, so the app draws
/// it again only when something changed: the question, a followed number past a step, the sun over the inks. A loop, a
/// clip in play, particles, waves, a camera in motion, a pulse over nought and a follow on its way keep it going, each
/// alone; a tone field does not. What a resting scene keeps showing is the frame it would draw, and a view that rests
/// keeps its revision beside another view of the same scene that moves.
///
/// Every frame here moves (`still: false`), 960 × 600 with the text to 720, at noon unless it says otherwise.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphRestTests {
    typealias Scene = GlyphSceneTests
    typealias Tone = GlyphToneTests
    typealias Cloud = GlyphToneCloudTests
    typealias Pose = GlyphCloudPoseTests
    typealias Follow = GlyphFollowSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    /// A clip of ten frames that opens the question: a dot walking left along row 3.
    static let opens = GlyphEntry.layer(GlyphLayer(
        name: "opens", kind: .clip, every: 1, frames: (0..<10).map { GlyphFrame(first: $0, shades: 0, puts: 1) },
        cells: Scene.cells((0..<10).map { Scene.dot(19 - $0, 3, ink: 1) })))

    /// The flat theme whose question opens with `opens`.
    static var asked: GlyphTheme { Scene.flat(enter: "opens", extra: [opens]) }

    /// A layer of `frames` frames of `kind`, each a dot in its own column of row 5, shown by `when` and played on `on`.
    static func dots(_ name: String, _ kind: GlyphLayer.Kind, frames: Int, on: String? = nil) -> GlyphEntry {
        .layer(GlyphLayer(
            name: name, kind: kind, every: 1, frames: (0..<frames).map { GlyphFrame(first: $0, shades: 0, puts: 1) },
            cells: Scene.cells((0..<frames).map { Scene.dot(19 - $0 % 20, 5, ink: 1) }), on: on))
    }

    /// A tone block in surface 0 whose cover follows `of` through `line`.
    static func covered(_ of: GlyphSource, _ line: [(Double, Double)], inertia: Double = 0) -> GlyphTheme {
        Tone.theme(
            [Follow.following(Tone.toneStill("block", Tone.block(tone: 255)), .cover, of, line, inertia: inertia)],
            surfaces: [Tone.blackAndWhite()])
    }

    /// The pose suite's block of points turned by `moonBearing`, in one red surface.
    static var turned: GlyphTheme {
        Pose.red([Pose.posed(Cloud.cloud(Pose.block, light: [1, 0.5, -1], ambient: 0.3), turn: true)])
    }

    // MARK: Revisions

    static func frame(
        tick: Int, date: Date = Scene.noon, signals: SceneSignals = SceneSignals(), view: Int = 1
    ) -> SceneFrame {
        Scene.frame(960, 600, textRight: 720, tick: tick, date: date, signals: signals, view: view)
    }

    /// The revisions of `scene`'s moving frames over `ticks`, each with the signals `signals` gives its tick.
    static func revisions(
        _ scene: GlyphScene, ticks: ClosedRange<Int> = 0...47, signals: (Int) -> SceneSignals = { _ in SceneSignals() }
    ) -> [Int?] {
        ticks.map { scene.revision(layer: 0, frame: frame(tick: $0, signals: signals($0))) }
    }

    static func revisions(_ theme: GlyphTheme, signals: (Int) -> SceneSignals = { _ in SceneSignals() }) -> [Int?] {
        revisions(GlyphScene(theme: theme, world: { WorldInputs() }), signals: signals)
    }

    /// Whether each revision of ticks 0... is its own tick.
    static func everyTick(_ revisions: [Int?], from first: Int = 0) -> Bool {
        revisions.enumerated().allSatisfy { $0.offset < first || $0.element == $0.offset }
    }

    // MARK: Resting

    @Test func aSceneOfStillsHasOneRevisionTickAfterTick() {
        let revisions = Self.revisions(Scene.flat())
        #expect(revisions.first! != nil)
        #expect(Set(revisions).count == 1, "\(Set(revisions).count) revisions over 48 ticks")
    }

    @Test func aRestingSceneIsDrawnAgainWhenTheQuestionComes() {
        // The question comes on tick 20; its clip plays on ticks 20...29, and the lit question rests from tick 30.
        let revisions = Self.revisions(Self.asked) { $0 < 20 ? SceneSignals() : Scene.asking }
        let calm = revisions[0]
        #expect(revisions[0..<20].allSatisfy { $0 == calm }, "calm before the question")
        #expect(revisions[20] != calm, "the tick the question comes")
        #expect((20...29).allSatisfy { revisions[$0] == $0 }, "while the clip plays: \(Array(revisions[20...29]))")
        let lit = revisions[30]
        #expect(lit != calm && lit != 30)
        #expect(revisions[30...].allSatisfy { $0 == lit }, "the lit question rests")
    }

    @Test func aRestingSceneIsDrawnAgainWhenAFollowedNumberPassesAStep() {
        let scene = GlyphScene(theme: Self.turned, world: { WorldInputs() })
        let revisions = [10.0, 10.03, 10.07].enumerated().map { tick, bearing in
            scene.revision(layer: 0, frame: Self.frame(tick: tick, signals: Pose.signals(bearing: bearing)))
        }
        #expect(revisions[0] == revisions[1], "10.03 stands on 10's sixteenth")
        #expect(revisions[2] != revisions[1], "10.07 is the next sixteenth")
        #expect(revisions[2] != 2)
    }

    @Test func aRestingSceneIsDrawnAgainWhenTheSunMovesTheInks() {
        // Ink 1 is dark red with the sun below −12° and red from the horizon up.
        let stops = [
            GlyphInks.Stop(elevation: -12, side: .both, colours: [Scene.black, RGB(r: 60, g: 0, b: 0), Scene.green]),
            GlyphInks.Stop(elevation: 0, side: .both, colours: [Scene.black, Scene.red, Scene.green]),
        ]
        let scene = GlyphScene(theme: Scene.flat(stops: stops), world: { WorldInputs() })
        let late = Scene.midnight.addingTimeInterval(2 * 3600)
        let revisions = [Scene.noon, Scene.noon, Scene.midnight, late].enumerated().map { tick, date in
            scene.revision(layer: 0, frame: Self.frame(tick: tick, date: date))
        }
        #expect(revisions[1] == revisions[0])
        #expect(revisions[2] != revisions[1], "midnight's inks")
        #expect(revisions[3] == revisions[2], "two hours later the inks are midnight's again")
    }

    // MARK: What keeps a scene going

    @Test func aLoopKeepsTheSceneGoing() {
        let revisions = Self.revisions(Scene.flat(extra: [Self.dots("blink", .loop, frames: 2)]))
        #expect(Self.everyTick(revisions), "\(revisions)")
    }

    @Test func aClipKeepsTheSceneGoing() {
        // A commit on tick 1 plays the splash of sixty frames through tick 47.
        let theme = Scene.flat(extra: [Self.dots("splash", .clip, frames: 60, on: "commit")])
        let revisions = Self.revisions(theme) { tick in
            var signals = SceneSignals()
            signals.commitAt = tick < 1 ? nil : Scene.noon
            return signals
        }
        #expect(Self.everyTick(revisions, from: 1), "\(revisions)")
    }

    @Test func particlesKeepTheSceneGoing() {
        let drops = GlyphEntry.field(
            name: "drops",
            .particles(GlyphParticles(
                count: 300, area: nil, velocity: [0, 20], spread: 2, life: 1.5, mark: .dot, size: 63, ink: 2,
                over: true)),
            when: [], follows: [])
        let revisions = Self.revisions(Scene.flat(extra: [drops]))
        #expect(Self.everyTick(revisions), "\(revisions)")
    }

    @Test func wavesKeepTheSceneGoing() {
        let revisions = Self.revisions(GlyphWavesTests.theme())
        #expect(Self.everyTick(revisions), "\(revisions)")
    }

    @Test func aCameraInMotionKeepsTheSceneGoing() {
        let theme = Pose.red([Cloud.cloud(Pose.block, light: [1, 0.5, -1], motion: GlyphCharCloudTests.turn)])
        let revisions = Self.revisions(theme)
        #expect(Self.everyTick(revisions), "\(revisions)")
    }

    @Test func aPulseOverNoughtKeepsTheSceneGoing() {
        // A commit a second before noon: the pulse of five seconds reads 0.8 on every tick, the frame's day being noon.
        let theme = Self.covered(.pulse(event: "commit", seconds: 5), [(0, 0), (1, 1)])
        let revisions = Self.revisions(theme) { _ in
            var signals = SceneSignals()
            signals.commitAt = Scene.noon.addingTimeInterval(-1)
            return signals
        }
        #expect(Self.everyTick(revisions), "\(revisions)")
    }

    @Test func aFollowOnItsWayKeepsTheSceneGoing() {
        // The hours worked go from 0 to 6 on tick 1; with an inertia of ten seconds the cover is a fifth of the way
        // there by tick 47.
        let theme = Self.covered(.number(.worked), [(0, 0), (6, 1)], inertia: 10)
        let revisions = Self.revisions(theme) { Follow.pinned([.worked: $0 < 1 ? 0 : 6]) }
        #expect(Self.everyTick(revisions, from: 1), "\(revisions)")
    }

    @Test func aFollowThatHasArrivedLetsTheSceneRest() {
        // The same change with an inertia of one second: within half a 255th of its target after some six seconds.
        let theme = Self.covered(.number(.worked), [(0, 0), (6, 1)], inertia: 1)
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let revisions = Self.revisions(scene, ticks: 0...500) { Follow.pinned([.worked: $0 < 1 ? 0 : 6]) }
        #expect(revisions[24] == 24, "a second in, on its way")
        let arrived = revisions[480]
        #expect(arrived != 480)
        #expect(revisions[480...].allSatisfy { $0 == arrived }, "by second 20 the revision stands")
    }

    @Test func aToneFieldDoesNotKeepTheSceneGoing() {
        let dusk = GlyphEntry.field(
            name: "dusk",
            .tone(GlyphTone(
                from: .top, length: 200, ramp: [],
                toned: GlyphTone.Toned(surface: 0, steps: [.init(at: 0, tone: 0), .init(at: 1, tone: 1)]))),
            when: [], follows: [])
        let revisions = Self.revisions(Tone.theme([dusk], surfaces: [Tone.blackAndWhite()]))
        #expect(Set(revisions).count == 1, "\(Set(revisions).count) revisions over 48 ticks")
    }

    // MARK: What a resting scene shows

    @Test func aRestingFrameIsTheFrameItWouldDraw() throws {
        let scene = GlyphScene(theme: Self.turned, world: { WorldInputs() })
        func image(_ tick: Int) throws -> RGBAImage {
            try OffscreenRender.render(
                glyphs: scene, frame: Self.frame(tick: tick, signals: Pose.signals(bearing: 30)), scale: 2,
                renderer: renderer)
        }
        let first = try image(0)
        #expect(scene.revision(layer: 0, frame: Self.frame(tick: 40, signals: Pose.signals(bearing: 30))) != 40)
        let later = try image(40)
        #expect(first.pixels == later.pixels, "the frame at tick 40 is the one shown since tick 0")
    }

    @Test func aViewThatRestsBesideOneThatMovesKeepsItsRevision() {
        // Two windows on one scene; the question comes on tick 10 in view 2 only.
        let scene = GlyphScene(theme: Self.asked, world: { WorldInputs() })
        var one: [Int?] = [], two: [Int?] = []
        for tick in 0...47 {
            one.append(scene.revision(layer: 0, frame: Self.frame(tick: tick, view: 1)))
            two.append(scene.revision(
                layer: 0, frame: Self.frame(tick: tick, signals: tick < 10 ? SceneSignals() : Scene.asking, view: 2)))
        }
        #expect(Set(one).count == 1, "view 1 rests: \(Set(one).count) revisions")
        #expect((10...19).allSatisfy { two[$0] == $0 }, "view 2 moves while its clip plays: \(Array(two[10...19]))")
        #expect(two[20] != 20 && two[20...].allSatisfy { $0 == two[20] }, "and rests after")
    }
}
