import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A cloud of points gathered to tone (R10): each tone cell its nearest point's tone in that point's surface, the tone
/// the light the cloud's view gives the point plus its surface's gloss, the last points it draws a front lifted and
/// feeding the glow, and a point whose surface the theme lacks not gathered; a frame where no cloud in tone shows
/// gathers nothing, and a toned theme without one has nothing to gather into.
///
/// On the suites' common canvas (`GlyphToneTests`): 120 × 300 cells of 2 × 2 pt with a tone of 2, anchored top at the
/// window's right edge, so tone cell (c, r) is the 2 × 2 pixels at (1440 + 2c, 2r). The camera stands at (0, 0, −10)
/// looking at the origin over 90 degrees, the origin landing at the canvas's middle (120, 300) pt and its focal length
/// 300 pt, so a point is put in a tone cell by working back from the cell's centre at its depth (as
/// `GlyphCharCloudTests` places one in a cell). The fog starts past every point, so a point's light is its own and what
/// its normal takes of the cloud's light.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphToneCloudTests {
    typealias Scene = GlyphSceneTests
    typealias Tone = GlyphToneTests
    typealias Cloud = GlyphCloudSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    /// A point that lands in the middle of tone cell (`column`, `row`) at `z` from the plane the camera looks at, in
    /// surface `surface`.
    static func point(
        _ column: Int, _ row: Int, z: Double = 0, light: Int = 255, surface: Int = 0, ink: Int = Tone.whiteInk,
        normal: SIMD3<Double>? = nil
    ) -> GlyphCloudPoint {
        let x = Double(column) + 0.5, y = Double(row) + 0.5, depth = 10 + z
        var point = Cloud.point(
            (x - 120) * depth / 300, -(y - 300) * depth / 300, z, light: light, size: 1, ink: ink, normal: normal)
        point.material = surface
        return point
    }

    /// A point in each tone cell of `columns` × `rows`, a column at a time from the left.
    static func patch(
        columns: Range<Int>, rows: Range<Int>, light: Int = 255, surface: Int = 0, normal: SIMD3<Double>? = nil
    ) -> [GlyphCloudPoint] {
        columns.flatMap { c in rows.map { r in point(c, r, light: light, surface: surface, normal: normal) } }
    }

    /// A cloud in tone of `points`.
    static func cloud(
        _ points: [GlyphCloudPoint], when: [String] = [], light: [Double]? = nil, ambient: Double = 1,
        motion: GlyphCloudMotion? = nil, front: GlyphFront? = nil
    ) -> GlyphEntry {
        var model = Cloud.model(
            camera: GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [120, 300], motion: motion),
            fog: [1024, 1024], light: light, ambient: ambient)
        model.tone = true
        model.front = front
        var records = Data()
        for point in points { point.append(to: &records) }
        return Cloud.layer(records, puts: points.count, when: when, model: model)
    }

    static func theme(_ stack: [GlyphEntry], surfaces: [GlyphSurface], glow: GlyphGlow? = nil) -> GlyphTheme {
        var theme = Tone.theme(stack, surfaces: surfaces)
        theme.glow = glow
        return theme
    }

    func render(
        _ scene: GlyphScene, tick: Int = 0, signals: SceneSignals = SceneSignals()
    ) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        let image = try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720, tick: tick, signals: signals), scale: 2,
            renderer: renderer)
        return (image, try #require(scene.stats(view: 1)))
    }

    func render(_ theme: GlyphTheme, tick: Int = 0) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }), tick: tick)
    }

    // MARK: Pixels

    /// The pixels of the tone cells `columns` × `rows`.
    static func pixels(_ image: RGBAImage, columns: Range<Int>, rows: Range<Int>) -> [RGB] {
        Tone.pixels(
            image, x: 1440 + 2 * columns.lowerBound..<1440 + 2 * columns.upperBound,
            y: 2 * rows.lowerBound..<2 * rows.upperBound)
    }

    static func white(_ image: RGBAImage, columns: Range<Int>, rows: Range<Int>) -> Double {
        Tone.share(pixels(image, columns: columns, rows: rows), Tone.isWhite)
    }

    // MARK: Tests

    @Test func theNearestPointWinsTheToneCell() throws {
        let surfaces = [Tone.plain(Tone.red), Tone.plain(Tone.blueInk)]
        func cell(red: Double, blue: Double) throws -> Set<RGB> {
            let points = [Self.point(100, 100, z: red, surface: 0), Self.point(100, 100, z: blue, surface: 1)]
            let (image, _) = try render(Self.theme([Self.cloud(points)], surfaces: surfaces))
            return Set(Self.pixels(image, columns: 100..<101, rows: 100..<101))
        }
        #expect(try cell(red: -2, blue: 2) == [Scene.red])
        #expect(try cell(red: 2, blue: -2) == [Tone.blue])
    }

    @Test func aFacetTurnedTowardTheLightIsLighter() throws {
        // Two patches on the turn's axis, one over the other, so a half turn mirrors each in its own place and turns
        // its normals about: the upper one's toward the light, the lower one's away from it.
        let columns = 128..<160, upper = 100..<132, lower = 200..<232
        let points = Self.patch(columns: columns, rows: upper, normal: SIMD3(1, 0, 0))
            + Self.patch(columns: columns, rows: lower, normal: SIMD3(-1, 0, 0))
        // The axis through the patches' middle column, (144 − 120) × 10 / 300 world units right of the origin.
        let motion = GlyphCloudMotion.turn(ticks: Cloud.turn, pivot: [0.8, 0], reverse: false)
        let scene = GlyphScene(
            theme: Self.theme(
                [Self.cloud(points, light: [1, 0, 0], ambient: 0.25, motion: motion)],
                surfaces: [Tone.blackAndWhite()]),
            world: { WorldInputs() })
        let (first, _) = try render(scene, tick: 0)
        let toward = Self.white(first, columns: columns, rows: upper)
        let away = Self.white(first, columns: columns, rows: lower)
        #expect(toward > away + 0.5, "toward \(toward), away \(away)")
        let (half, _) = try render(scene, tick: Cloud.turn / 2)
        let turnedAway = Self.white(half, columns: columns, rows: upper)
        let turnedToward = Self.white(half, columns: columns, rows: lower)
        #expect(turnedToward > turnedAway + 0.5, "toward \(turnedToward), away \(turnedAway)")
    }

    @Test func aGlossySurfaceGlintsWhereItsNormalMirrorsTheLightToTheEye() throws {
        // The light from the right, the eye straight ahead: their half vector is (1, 0, −1) over √2. Patch A's normal
        // is that vector, patch B's that vector turned 40 degrees about the vertical axis; both near the view's middle,
        // so the eye stands straight ahead of each.
        let h = SIMD3<Double>(1, 0, -1) / 2.0.squareRoot()
        let a = 40 * Double.pi / 180
        let turned = SIMD3(h.x * cos(a) - h.z * sin(a), 0, h.x * sin(a) + h.z * cos(a))
        let columns = 104..<136, rowsA = 268..<300, rowsB = 300..<332
        let points = Self.patch(columns: columns, rows: rowsA, light: 128, normal: h)
            + Self.patch(columns: columns, rows: rowsB, light: 128, normal: turned)
        func shares(_ surface: GlyphSurface) throws -> (a: Double, b: Double) {
            let (image, _) = try render(Self.theme(
                [Self.cloud(points, light: [1, 0, 0], ambient: 0)], surfaces: [surface]))
            return (Self.white(image, columns: columns, rows: rowsA), Self.white(image, columns: columns, rows: rowsB))
        }
        var glossy = Tone.blackAndWhite()
        glossy.gloss = GlyphSurface.Gloss(strength: 1, tightness: 32)
        let with = try shares(glossy), without = try shares(Tone.blackAndWhite())
        #expect(with.a > without.a + 0.25, "with \(with.a), without \(without.a)")
        #expect(abs(with.b - without.b) <= 1.0 / 64, "with \(with.b), without \(without.b)")
    }

    @Test func aPointWhoseSurfaceTheThemeLacksIsNotGathered() throws {
        let surfaces = [Tone.blackAndWhite(), Tone.blackAndWhite()]
        let points = [
            Self.point(100, 100, surface: 9), Self.point(102, 100, surface: 1),
            // In one cell, the one of no surface nearer the eye than the fitting one.
            Self.point(110, 100, z: -2, surface: 9), Self.point(110, 100, z: 2, surface: 1),
        ]
        let (image, _) = try render(Self.theme([Self.cloud(points)], surfaces: surfaces))
        #expect(Self.pixels(image, columns: 100..<101, rows: 100..<101).allSatisfy { $0 == Scene.black })
        #expect(Self.pixels(image, columns: 102..<103, rows: 100..<101).allSatisfy(Tone.isWhite))
        #expect(Self.pixels(image, columns: 110..<111, rows: 100..<101).allSatisfy(Tone.isWhite))
    }

    @Test func theFrontIsLighterAndFeedsTheGlow() throws {
        // A sheet of a quarter's light, a column at a time from the left, so its last quarter is its right quarter.
        let columns = 32..<224, rows = 100..<132
        let sheet = Self.patch(columns: columns, rows: rows, light: 64)
        let frontColumns = 176..<224, firstColumns = 32..<80
        func cloud(_ emit: GlyphEmit?) -> GlyphEntry {
            Self.cloud(sheet, front: GlyphFront(points: sheet.count / 4, lift: 0.5, emit: emit))
        }
        let (lifted, _) = try render(Self.theme([cloud(nil)], surfaces: [Tone.blackAndWhite()]))
        let front = Self.white(lifted, columns: frontColumns, rows: rows)
        let first = Self.white(lifted, columns: firstColumns, rows: rows)
        #expect(front > first + 0.25, "front \(front), first \(first)")

        // Taking blocks of tone 64 a little below the sheet: one under the front, one under its first points.
        var taking = Tone.blackAndWhite()
        taking.takes = 2
        let blocks = Tone.toneStill(
            "taking",
            Tone.block(tone: 64, surface: 1, column: 176, row: 140, side: 32)
                + Tone.block(tone: 64, surface: 1, column: 32, row: 140, side: 32))
        let glow = GlyphGlow(near: .init(reach: 16, gain: 4))
        let (fed, stats) = try render(Self.theme(
            [cloud(GlyphEmit(strength: 1, reach: .near)), blocks], surfaces: [Tone.blackAndWhite(), taking],
            glow: glow))
        let nearFront = Self.white(fed, columns: 176..<208, rows: 140..<172)
        let nearFirst = Self.white(fed, columns: 32..<64, rows: 140..<172)
        #expect(nearFront > nearFirst, "beside the front \(nearFront), beside the first points \(nearFirst)")
        #expect(stats.glowPasses > 0)
    }

    /// F3: the front feeds the glow in its surface's ramp ink at its points' tone, as a surface that emits does (R9),
    /// not in the points' own ink. Its points are white and its surface runs from black to red; the glow, laid by the
    /// haze over a black block beside it, is red.
    @Test func aFrontsGlowTakesItsSurfacesColour() throws {
        let sheet = Self.patch(columns: 32..<224, rows: 100..<132, light: 64)
        #expect(sheet.allSatisfy { $0.ink == Tone.whiteInk })
        let front = Self.cloud(
            sheet, front: GlyphFront(points: sheet.count / 4, lift: 0.5, emit: GlyphEmit(strength: 1, reach: .near)))
        let ground = Tone.toneStill("ground", Tone.block(tone: 0, surface: 1, column: 176, row: 140, side: 32))
        let (image, stats) = try render(Self.theme(
            [front, ground], surfaces: [GlyphSurface(ramp: [Tone.black, Tone.red]), Tone.plain(Tone.black)],
            glow: GlyphGlow(near: .init(reach: 16, gain: 4), haze: 1)))
        #expect(stats.glowPasses > 0)
        let pixels = Self.pixels(image, columns: 176..<208, rows: 140..<172)
        func mean(_ channel: (RGB) -> UInt8) -> Double {
            Double(pixels.reduce(0) { $0 + Int(channel($1)) }) / Double(max(pixels.count, 1))
        }
        let (red, green, blue) = (mean(\.r), mean(\.g), mean(\.b))
        #expect(red > 8, "the glow beside the front: \(red), \(green), \(blue)")
        #expect(red > 4 * max(green, blue), "the glow beside the front: \(red), \(green), \(blue)")
    }

    @Test func aSceneWhereNoCloudInToneShowsGathersNothing() throws {
        let cloud = Self.cloud(Self.patch(columns: 100..<110, rows: 100..<110), when: ["asking"])
        let scene = GlyphScene(
            theme: Self.theme([cloud], surfaces: [Tone.blackAndWhite()]), world: { WorldInputs() })
        let (_, unasked) = try render(scene, tick: 0)
        #expect(unasked.toneGathers == 0)
        #expect(unasked.toneGatherTextures)
        let (asked, stats) = try render(scene, tick: 1, signals: Scene.asking)
        #expect(stats.toneGathers == 1)
        #expect(Self.pixels(asked, columns: 100..<110, rows: 100..<110).allSatisfy(Tone.isWhite))

        // A toned theme without a cloud in tone has nothing to gather into.
        let (_, still) = try render(Self.theme(
            [Tone.toneStill("tone", Tone.block(tone: 255))], surfaces: [Tone.blackAndWhite()]))
        #expect(still.toneGathers == 0)
        #expect(!still.toneGatherTextures)
        #expect(still.toneTextures)
    }
}
