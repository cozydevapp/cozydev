import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A cloud turned and tilted about its pivot by a followed number (R2, R3, R5): a turn by a number stands where the
/// camera's turn stands at the same phase, a number that wraps at half a turn draws the same picture, the tilt lifts a
/// point about the x axis before the turn swings it about the vertical one, a pivot of its own swings a point from
/// behind the eye into view, the picture moves only at a sixteenth of a degree, the light does not tilt with the cloud,
/// and dots, written cells and tone cells tilt alike. A light's elevation follows a number on its written bearing (R6),
/// straight up at 90 to the bit, and may come through an inertia.
///
/// On the suites' common canvas (`GlyphToneCloudTests`): the camera at (0, 0, −10) looking at the origin, its focal
/// length 300 pt and the origin landing at (120, 300) pt of a 240 × 600 pt canvas at the window's right edge, so a
/// point at (x, y, z) lands at (120 + 300 x / (10 + z), 300 − 300 y / (10 + z)) pt: in tone cell (⌊that⌋), each tone
/// cell 1 pt and the 2 × 2 pixels at (1440 + 2c, 2r). The followed numbers are pinned in the frame's signals:
/// `moonBearing` for a turn and `moonElevation` for a tilt, each through the line from (−180, −180) to (180, 180).
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphCloudPoseTests {
    typealias Scene = GlyphSceneTests
    typealias Tone = GlyphToneTests
    typealias Cloud = GlyphToneCloudTests
    typealias Dots = GlyphCloudSceneTests
    typealias Chars = GlyphCharCloudTests
    typealias Follow = GlyphFollowSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    /// The line every follow here takes its number through: the number itself, in degrees.
    static let same: [(Double, Double)] = [(-180, -180), (180, 180)]

    /// `entry` turned by `moonBearing` and tilted by `moonElevation`, as asked.
    static func posed(_ entry: GlyphEntry, turn: Bool = false, tilt: Bool = false) -> GlyphEntry {
        var entry = entry
        if turn { entry = Follow.following(entry, .turn, .number(.moonBearing), same) }
        if tilt { entry = Follow.following(entry, .tilt, .number(.moonElevation), same) }
        return entry
    }

    /// Signals with the bearing and the elevation pinned, each only when given.
    static func signals(bearing: Double? = nil, elevation: Double? = nil) -> SceneSignals {
        var numbers: [GlyphNumber: Double] = [:]
        numbers[.moonBearing] = bearing
        numbers[.moonElevation] = elevation
        return Follow.pinned(numbers)
    }

    /// A tone theme of `stack` in one red surface.
    static func red(_ stack: [GlyphEntry]) -> GlyphTheme {
        Cloud.theme(stack, surfaces: [Tone.plain(Tone.red)])
    }

    /// A block of points with normals over four units each way about the origin, at heights a quarter unit apart, so
    /// that a turn moves every one of them across the canvas and none stands on another.
    static var block: [GlyphCloudPoint] {
        (0..<64).map { i in
            let x = Double(i % 8) / 2 - 1.75, z = Double(i / 8) / 2 - 1.75
            let normal = SIMD3(x, 0.5, z)
            return Dots.point(x, Double(i) * 0.05 - 1.6, z, light: 220, size: 1, ink: Tone.whiteInk, normal: normal)
        }
    }

    /// The point a quarter tilt lifts to stand straight over the origin, a third of a tone cell right of the middle.
    static let lifted = Dots.point(1.0 / 60, 0, -(2 + 1.0 / 60), ink: Tone.whiteInk)

    /// `entry` named `name`, riding `rides`, shown while `when` holds and a member of the group `either`.
    static func named(
        _ entry: GlyphEntry, _ name: String, rides: String? = nil, when: [String] = [], either: String? = nil
    ) -> GlyphEntry {
        guard case .layer(var layer) = entry else { return entry }
        layer.name = name
        layer.when = when
        layer.either = either
        layer.cloud?.rides = rides
        return .layer(layer)
    }

    /// The ridden: a block turned by `moonBearing`, not shown (its `when` asks for a question none of these frames
    /// has) unless `shown`.
    static func ridden(shown: Bool = false, either: String? = nil) -> GlyphEntry {
        named(
            posed(Cloud.cloud(block, light: [1, 0.5, -1], ambient: 0.3), turn: true), "globe",
            when: shown ? [] : ["asking"], either: either)
    }

    /// The rider: the block riding the globe and, when `turns`, turned by `moonElevation` of its own.
    static func rider(turns: Bool = true) -> GlyphEntry {
        var entry = Cloud.cloud(block, light: [1, 0.5, -1], ambient: 0.3)
        if turns { entry = Follow.following(entry, .turn, .number(.moonElevation), same) }
        return named(entry, "mark", rides: "globe")
    }

    /// The block alone, turned by `moonBearing`.
    static var lone: GlyphEntry { posed(Cloud.cloud(block, light: [1, 0.5, -1], ambient: 0.3), turn: true) }

    func render(_ scene: GlyphScene, tick: Int = 0, signals: SceneSignals) throws -> RGBAImage {
        try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720, tick: tick, signals: signals), scale: 2,
            renderer: renderer)
    }

    func render(_ theme: GlyphTheme, tick: Int = 0, signals: SceneSignals = SceneSignals()) throws -> RGBAImage {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }), tick: tick, signals: signals)
    }

    // MARK: Pixels

    /// The tone cells whose pixels differ from `bare`'s, as [column, row].
    static func cells(_ image: RGBAImage, over bare: RGBAImage) -> Set<[Int]> {
        var found = Set<[Int]>()
        for y in 0..<image.height {
            for x in 1440..<image.width where Scene.pixel(image, x, y) != Scene.pixel(bare, x, y) {
                found.insert([(x - 1440) / 2, y / 2])
            }
        }
        return found
    }

    // MARK: Tests

    @Test func aCloudTurnedByANumberStandsWhereItsMotionStandsAtTheSamePhase() throws {
        let motion = GlyphCloudMotion.turn(ticks: 720, pivot: [0, 0], reverse: false)
        let still = Self.red([Cloud.cloud(Self.block, light: [1, 0.5, -1], ambient: 0.3)])
        let turning = Self.red([Cloud.cloud(Self.block, light: [1, 0.5, -1], ambient: 0.3, motion: motion)])
        let byNumber = try render(
            Self.red([Self.posed(Cloud.cloud(Self.block, light: [1, 0.5, -1], ambient: 0.3), turn: true)]), tick: 180,
            signals: Self.signals(bearing: 90))
        let byMotion = try render(turning, tick: 180)
        #expect(byNumber.pixels == byMotion.pixels)
        #expect(byNumber.pixels != (try render(still, tick: 180)).pixels, "a quarter turn moves the block")
    }

    @Test func aNumberThatWrapsAtHalfATurnDoesNotMoveThePicture() throws {
        let theme = Self.red([Self.posed(Cloud.cloud(Self.block, light: [1, 0.5, -1], ambient: 0.3), turn: true)])
        let half = try render(theme, signals: Self.signals(bearing: 180))
        let back = try render(theme, signals: Self.signals(bearing: -180))
        #expect(half.pixels == back.pixels)
        #expect(half.pixels != (try render(theme, signals: Self.signals(bearing: 0))).pixels, "a half turn shows")
    }

    @Test func aPointTiltedAQuarterTurnStandsStraightOverThePivot() throws {
        let theme = Self.red([Self.posed(Cloud.cloud([Self.lifted]), tilt: true)])
        let bare = try render(Self.red([]))
        #expect(Self.cells(try render(theme, signals: Self.signals(elevation: 90)), over: bare) == [[120, 239]])
        #expect(Self.cells(try render(theme, signals: Self.signals(elevation: -90)), over: bare) == [[120, 360]])
    }

    @Test func tiltThenTurnAreLatitudeAndLongitude() throws {
        // Tilted 30 it stands at (0.0166, 1.0083, −1.7464); turned 90 after, at (1.7464, 1.0083, 0.0166). Turned
        // first, it would stand at (2.0166, 0, 0.0166) and then lift to (2.0166, −0.0083, 0.0144): on the middle row.
        let theme = Self.red([Self.posed(Cloud.cloud([Self.lifted]), turn: true, tilt: true)])
        let bare = try render(Self.red([]))
        let image = try render(theme, signals: Self.signals(bearing: 90, elevation: 30))
        #expect(Self.cells(image, over: bare) == [[172, 269]])
    }

    @Test func aPointSwungOverAPivotOfItsOwnComesIntoView() throws {
        // At a unit of 1/64 the point is (76, −76, −19 200) steps: (1.1875, −1.1875, −300), 290 behind the eye. Tilted
        // a half turn about (0, 0, 200) it stands at (1.1875, 1.1875, 700), 710 from the eye. The elevation is held to
        // ±90, so the half turn follows it through a line that doubles it.
        var model = Dots.model(
            camera: GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [120, 300]), unit: 1.0 / 64,
            fog: [1024, 1024])
        model.tone = true
        model.pivot = [0, 0, 200]
        var records = Data()
        GlyphCloudPoint(x: 76, y: -76, z: -19_200, light: 255, size: 8, ink: Tone.whiteInk, normal: nil)
            .append(to: &records)
        let cloud = Follow.following(
            Dots.layer(records, puts: 1, model: model), .tilt, .number(.moonElevation), [(-90, -180), (90, 180)])
        let bare = try render(Self.red([]))
        #expect(Self.cells(try render(Self.red([cloud]), signals: Self.signals(elevation: 0)), over: bare).isEmpty)
        let swung = Self.cells(try render(Self.red([cloud]), signals: Self.signals(elevation: 90)), over: bare)
        #expect(swung == [[120, 299]], "\(swung)")
    }

    @Test func aTurnStandsStillWithinAStepAndMovesAtTheNext() throws {
        let theme = Self.red([Self.posed(Cloud.cloud(Self.block, light: [1, 0.5, -1], ambient: 0.3), turn: true)])
        #expect(
            try render(theme, signals: Self.signals(bearing: 10)).pixels
                == render(theme, signals: Self.signals(bearing: 10.03)).pixels)
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        _ = try render(scene, signals: Self.signals(bearing: 10))
        var tick = 0
        func revision(_ bearing: Double) -> Int? {
            tick += 1
            return scene.revision(
                layer: 0,
                frame: Scene.frame(
                    960, 600, textRight: 720, tick: tick, still: true, signals: Self.signals(bearing: bearing)))
        }
        let at10 = revision(10)
        #expect(revision(10.03) == at10)
        #expect(revision(10.04) != at10)
    }

    @Test func aTiltedFacetIsLitByALightThatDoesNotTilt() throws {
        // Normals toward the camera, a light from straight above: untilted the facet takes only the ambient quarter,
        // tilted 60 its normals lean up to (0, 0.87, −0.5) and take most of the light.
        let patch = Cloud.patch(columns: 100..<140, rows: 280..<320, normal: SIMD3(0, 0, -1))
        let theme = Cloud.theme(
            [Self.posed(Cloud.cloud(patch, light: [0, 1, 0], ambient: 0.25), tilt: true)],
            surfaces: [Tone.blackAndWhite()])
        let flat = Cloud.white(try render(theme, signals: Self.signals(elevation: 0)), columns: 108..<132, rows: 296..<304)
        let tilted = Cloud.white(
            try render(theme, signals: Self.signals(elevation: 60)), columns: 108..<132, rows: 296..<304)
        #expect(tilted > flat + 0.4, "flat \(flat), tilted \(tilted)")
    }

    @Test func aCloudOfDotsAndOneInCharactersTiltAsOneInToneDoes() throws {
        // (1/16, 0, −2.9) at a unit of 1/1024 is (64, 0, −2 970) steps; tilted a quarter turn it stands at (0.0625,
        // 2.9004, 0) and lands at (121.875, 212.988) pt: tone cell (121, 212), written cell (30, 35) of 4 × 6 pt, and a
        // dot about pixel (1683.75, 425.98).
        let point = Dots.point(1.0 / 16, 0, -2.9, light: 255, size: 1, ink: Tone.whiteInk)
        let toneBare = try render(Self.red([]))
        let tone = try render(Self.red([Self.posed(Cloud.cloud([point]), tilt: true)]), signals: Self.signals(elevation: 90))
        #expect(Self.cells(tone, over: toneBare) == [[121, 212]])

        var dot = point
        dot.ink = 2
        let dots = Dots.theme(stack: [Self.posed(Chars.dots([dot]), tilt: true)])
        let drawn = try render(dots, signals: Self.signals(elevation: 90))
        let place = Dots.centroid(of: drawn, near: (1684, 426), reach: 8)
        #expect(abs(place.x - 1683.25) <= 1 && abs(place.y - 425.5) <= 1, "the dot's light centres at \(place)")

        var written = point
        written.ink = 1
        let chars = Chars.theme([Self.posed(Chars.cloud([written]), tilt: true)])
        let charsBare = try render(Chars.theme([]))
        let shown = try render(chars, signals: Self.signals(elevation: 90))
        #expect(Chars.shows(shown, over: charsBare, 30, 35).character == 4)
        #expect(Chars.lit(shown, rows: Array(0..<100)) == [[30, 35]])
    }

    // MARK: The light's elevation (R6)

    /// Three patches of a cloud lit by `[1, 0, −1]` with no ambient, its light's elevation following `moonElevation`
    /// with `inertia`: normals up in columns 100–119, along −x in 140–159 and along +x in 60–79, rows 280–299.
    static func raised(inertia: Double = 0) -> GlyphTheme {
        let points = Cloud.patch(columns: 100..<120, rows: 280..<300, normal: SIMD3(0, 1, 0))
            + Cloud.patch(columns: 140..<160, rows: 280..<300, normal: SIMD3(-1, 0, 0))
            + Cloud.patch(columns: 60..<80, rows: 280..<300, normal: SIMD3(1, 0, 0))
        let cloud = Follow.following(
            Cloud.cloud(points, light: [1, 0, -1], ambient: 0), .lightElevation, .number(.moonElevation), same,
            inertia: inertia)
        return Cloud.theme([cloud], surfaces: [Tone.blackAndWhite()])
    }

    @Test func aLightsElevationFollowsANumberAndKeepsItsBearing() throws {
        let theme = Self.raised()
        let low = try render(theme, signals: Self.signals(elevation: 10))
        let high = try render(theme, signals: Self.signals(elevation: 60))
        let up = (Cloud.white(low, columns: 100..<120, rows: 280..<300),
            Cloud.white(high, columns: 100..<120, rows: 280..<300))
        #expect(up.0 < up.1, "up-facing at 10: \(up.0), at 60: \(up.1)")
        #expect(Cloud.white(low, columns: 140..<160, rows: 280..<300) == 0)
        #expect(Cloud.white(high, columns: 140..<160, rows: 280..<300) == 0)
        #expect(Cloud.white(low, columns: 60..<80, rows: 280..<300) > 0)
    }

    @Test func aLightStraightUpAtNinetyDegrees() throws {
        let patch = Cloud.patch(columns: 100..<140, rows: 280..<320, normal: SIMD3(0.6, 0.8, 0))
            + Cloud.patch(columns: 60..<80, rows: 280..<320, normal: SIMD3(-0.6, 0.8, 0))
        let raised = Follow.following(
            Cloud.cloud(patch, light: [1, 0, -1], ambient: 0), .lightElevation, .number(.moonElevation), Self.same)
        let written = Cloud.cloud(patch, light: [0, 1, 0], ambient: 0)
        let followed = try render(
            Cloud.theme([raised], surfaces: [Tone.blackAndWhite()]), signals: Self.signals(elevation: 90))
        let still = try render(Cloud.theme([written], surfaces: [Tone.blackAndWhite()]))
        #expect(followed.pixels == still.pixels)
    }

    @Test func aLightsElevationMayComeThroughAnInertia() throws {
        func up(_ image: RGBAImage) -> Double { Cloud.white(image, columns: 100..<120, rows: 280..<300) }
        let scene = GlyphScene(theme: Self.raised(inertia: 4), world: { WorldInputs() })
        let atNothing = up(try render(scene, tick: 0, signals: Self.signals(elevation: 0)))
        let aSecondOn = up(try render(scene, tick: 24, signals: Self.signals(elevation: 60)))
        let at60 = up(try render(Self.raised(), signals: Self.signals(elevation: 60)))
        #expect(atNothing < aSecondOn && aSecondOn < at60, "at 0 \(atNothing), a second on \(aSecondOn), at 60 \(at60)")
    }

    // MARK: Riders (R4)

    @Test func aRiderStandsWhereItsPointStandsAtTheSumOfTheTurns() throws {
        let riding = try render(
            Self.red([Self.ridden(), Self.rider()]), signals: Self.signals(bearing: 40, elevation: 25))
        let lone = try render(Self.red([Self.lone]), signals: Self.signals(bearing: 65))
        #expect(riding.pixels == lone.pixels)
        #expect(lone.pixels != (try render(Self.red([Self.lone]), signals: Self.signals(bearing: 25))).pixels)
    }

    @Test func aRiderWithoutATurnOfItsOwnGoesWithItsRidden() throws {
        let riding = try render(Self.red([Self.ridden(), Self.rider(turns: false)]), signals: Self.signals(bearing: 40))
        let lone = try render(Self.red([Self.lone]), signals: Self.signals(bearing: 40))
        #expect(riding.pixels == lone.pixels)
    }

    @Test func aRiderNearlyInStepWithItsRiddenStandsStill() throws {
        // The ridden's number passes a step of its own, 10.03 (step 160) to 10.05 (161), while the sum stays at step
        // 0 (0.03, then 0.02): stepped apart and added, the rider would move a sixteenth of a degree.
        let theme = Self.red([Self.ridden(), Self.rider()])
        let first = try render(theme, signals: Self.signals(bearing: 10.03, elevation: -10))
        let second = try render(theme, signals: Self.signals(bearing: 10.05, elevation: -10.03))
        #expect(first.pixels == second.pixels)
        #expect(first.pixels == (try render(Self.red([Self.lone]), signals: Self.signals(bearing: 0))).pixels)
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        _ = try render(scene, signals: Self.signals(bearing: 10.03, elevation: -10))
        var tick = 0
        func revision(_ bearing: Double, _ elevation: Double) -> Int? {
            tick += 1
            return scene.revision(
                layer: 0,
                frame: Scene.frame(
                    960, 600, textRight: 720, tick: tick, still: true,
                    signals: Self.signals(bearing: bearing, elevation: elevation)))
        }
        let before = revision(10.03, -10)
        #expect(revision(10.05, -10.03) == before)
        #expect(revision(10.05, -10) != before, "a step of the sum is a new revision")
    }

    @Test func aRiderOnATurningCameraGoesRoundWithIt() throws {
        // A quarter turn of the camera's motion at tick 180 and 25 of the rider's own: (1.5, 0.4, 0) turned 115 stands
        // at (−0.634, 0.4, 1.359) and lands at (103.25, 289.44) pt.
        let motion = GlyphCloudMotion.turn(ticks: 720, pivot: [0, 0], reverse: false)
        let point = Dots.point(1.5, 0.4, 0, ink: Tone.whiteInk)
        let ridden = Self.named(Cloud.cloud([], when: ["asking"], motion: motion), "globe")
        let rider = Self.named(
            Follow.following(Cloud.cloud([point], motion: motion), .turn, .number(.moonElevation), Self.same), "mark",
            rides: "globe")
        let bare = try render(Self.red([]))
        let riding = Self.cells(
            try render(Self.red([ridden, rider]), tick: 180, signals: Self.signals(elevation: 25)), over: bare)
        let lone = Self.cells(
            try render(Self.red([Self.posed(Cloud.cloud([point]), turn: true)]), signals: Self.signals(bearing: 115)),
            over: bare)
        #expect(lone == [[103, 289]])
        #expect(riding == lone)
    }

    @Test func aRiderOfAnEitherMemberNotShownStillTurns() throws {
        // The group shows its member whose `when` holds: the empty "day", not the globe.
        let day = Self.named(Cloud.cloud([]), "day", either: "sky")
        let theme = Self.red([Self.ridden(either: "sky"), day, Self.rider()])
        let riding = try render(theme, signals: Self.signals(bearing: 40, elevation: 25))
        let lone = try render(Self.red([Self.lone]), signals: Self.signals(bearing: 65))
        #expect(riding.pixels == lone.pixels)
    }
}
