import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A cloud and the glow: its shining points feed the glow as lights do, and are drawn as lights; its other points take
/// the glow by its `lit`. The themes are the glow tests' 40 × 30 canvas (120 × 90 pt at the window's right edge and
/// top) with a cloud over it, seen from (0, 0, −10) toward the origin over 90 degrees, the origin landing at cell (20,
/// 15)'s centre, (61.5, 46.5) pt: a unit is 4.5 pt, a cell and a half, so world (a, 0, 0) lands in column 20 + 1.5 a.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphCloudGlowTests {
    typealias Scene = GlyphSceneTests
    typealias Glow = GlyphGlowTests
    typealias Cloud = GlyphCloudSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    func render(_ scene: GlyphScene, tick: Int = 0, still: Bool = false, signals: SceneSignals = SceneSignals())
        throws -> RGBAImage
    {
        try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720, tick: tick, still: still, signals: signals),
            scale: 2, renderer: renderer)
    }

    func render(_ theme: GlyphTheme, tick: Int = 0, still: Bool = false) throws -> RGBAImage {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }), tick: tick, still: still)
    }

    // MARK: Themes

    /// The camera over the glow tests' canvas.
    static func camera(motion: GlyphCloudMotion? = nil) -> GlyphCamera {
        GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [61.5, 46.5], motion: motion)
    }

    /// A white point at (a, b, 0), a point across, flat.
    static func point(_ a: Double, _ b: Double = 0, light: Int = 255, ink: Int = 2) -> GlyphCloudPoint {
        Cloud.point(a, b, 0, light: light, size: 1, ink: ink)
    }

    /// A cloud of `points` over the glow tests' canvas whose first `emitters` shine at `emit`.
    static func cloud(
        _ points: [GlyphCloudPoint], emitters: Int, emit: GlyphEmit = GlyphEmit(strength: 1, reach: .near),
        lit: Double = 0, motion: GlyphCloudMotion? = nil, when: [String] = []
    ) -> GlyphEntry {
        Cloud.cloud(
            points, fog: Cloud.clear, camera: camera(motion: motion), lit: lit, emitters: emitters, emit: emit,
            when: when)
    }

    /// The glow tests' field of dim dots over rows 10 to 20, with `cloud` over it.
    static func field(_ cloud: GlyphEntry, glow: GlyphGlow?) -> GlyphTheme {
        Glow.theme(stack: [Glow.dots(columns: 40, rows: 10..<21), cloud], glow: glow)
    }

    /// `entry`, a layer, under another name and as a loop of its one frame, which the emit pass draws from the cells'
    /// buffer as points (a still it draws from its plate).
    static func looped(_ entry: GlyphEntry, _ name: String) -> GlyphEntry {
        guard case .layer(var layer) = entry else { return entry }
        layer.name = name
        layer.kind = .loop
        return .layer(layer)
    }

    static func lit(_ image: RGBAImage, _ column: Int, _ row: Int) -> Int {
        Glow.brightness(Glow.centre(image, column, row))
    }

    // MARK: Tests

    @Test func aShiningPointLightsTheCellsAroundIt() throws {
        let shining = try render(Self.field(Self.cloud([Self.point(0)], emitters: 1), glow: Glow.glow()))
        let dim = try render(Self.field(Self.cloud([Self.point(0)], emitters: 0), glow: Glow.glow()))
        #expect(Self.lit(shining, 22, 15) > Self.lit(dim, 22, 15))
        #expect(Self.lit(shining, 20, 17) > Self.lit(dim, 20, 17))

        // Twelve cells away a wide emit reaches and a near one does not.
        let wide = try render(Self.field(
            Self.cloud([Self.point(0)], emitters: 1, emit: GlyphEmit(strength: 1, reach: .wide)),
            glow: Glow.glow(near: nil, wide: 60, gain: 16)))
        let near = try render(Self.field(Self.cloud([Self.point(0)], emitters: 1), glow: Glow.glow(near: 12, gain: 16)))
        #expect(Self.lit(wide, 32, 15) > Self.lit(dim, 32, 15))
        #expect(Self.lit(near, 32, 15) == Self.lit(dim, 32, 15))
    }

    @Test func aShiningPointLightsTheCloudsOtherPoints() throws {
        // A grey point two cells right of the shining one, at cell (22, 15)'s centre, (907.5, 46.5) pt in the window;
        // no dots, so nothing under it is near white.
        let place = (x: 1815, y: 93)
        func share(lit: Double, glow: GlyphGlow?) throws -> Int {
            func image(_ points: [GlyphCloudPoint]) throws -> RGBAImage {
                try render(Glow.theme(stack: [Self.cloud(points, emitters: 1, lit: lit)], glow: glow))
            }
            let with = try image([Self.point(0), Self.point(4.0 / 3, light: 60, ink: 1)])
            let without = try image([Self.point(0)])
            return Cloud.share(of: with, without: without, near: place, reach: 3).map(Glow.brightness).reduce(0, +)
        }
        let unlit = try share(lit: 0, glow: Glow.glow()), lit = try share(lit: 1, glow: Glow.glow())
        #expect(unlit > 0)
        #expect(lit > unlit)
        #expect(unlit == (try share(lit: 0, glow: nil)))
    }

    @Test func theGlowGoesWithItsPointAsTheCloudTurns() throws {
        // A point three cells right of the pivot, in column 23; half a turn on it stands three cells left, in column
        // 17, and its near reach lights columns 13 to 21, whose ground the marks smooth into column 22's. A lamp far
        // down in the corner runs the glow in both themes, so the cells the point left are lit alike.
        let turn = GlyphCloudMotion.turn(ticks: Cloud.turn, pivot: [0, 0], reverse: false)
        func image(emitters: Int) throws -> RGBAImage {
            let cloud = Self.cloud([Self.point(2)], emitters: emitters, motion: turn)
            return try render(
                Glow.theme(stack: [Glow.dots(columns: 40, rows: 10..<21), Glow.lamp(2, 28), cloud], glow: Glow.glow()),
                tick: Cloud.turn / 2)
        }
        let shining = try image(emitters: 1), dim = try image(emitters: 0)
        #expect(Self.lit(shining, 15, 15) > Self.lit(dim, 15, 15))
        #expect(Self.lit(shining, 17, 13) > Self.lit(dim, 17, 13))
        #expect(
            Glow.pixels(shining, columns: 23..<27, rows: 12..<19) == Glow.pixels(dim, columns: 23..<27, rows: 12..<19))
    }

    @Test func aShiningPointIsDrawnAsALight() throws {
        // On the cloud tests' canvas, without a glow: a cloud of forty points that do not shine, up and left, then a
        // cloud whose first point shines at the origin and whose second, 120 px right of it, does not; both 4 pt
        // across, a radius of 4 px.
        let crowd = Cloud.cloud((0..<40).map { _ in Cloud.point(-3, 3, 0, size: 4) }, name: "crowd", fog: Cloud.clear)
        let pair = Cloud.cloud(
            [Cloud.point(0, 0, 0, size: 4), Cloud.point(2, 0, 0, size: 4)], name: "pair", fog: Cloud.clear,
            emitters: 1)
        let image = try render(Cloud.theme(stack: [crowd, pair]))
        let radius = 4.0
        /// Each pixel within `reach` of `centre` with its distance from the centre.
        func around(_ centre: (x: Int, y: Int), reach: Int) -> [(distance: Double, pixel: RGB)] {
            (centre.y - reach...centre.y + reach).flatMap { y in
                (centre.x - reach...centre.x + reach).map { x in
                    let dx = Double(x) + 0.5 - Double(centre.x), dy = Double(y) + 0.5 - Double(centre.y)
                    return ((dx * dx + dy * dy).squareRoot(), Scene.pixel(image, x, y))
                }
            }
        }
        let light = around(Cloud.at(0, 0), reach: 20)
        let brightest = light.map { Glow.brightness($0.pixel) }.max() ?? 0
        #expect(brightest > 0)
        #expect(light.filter { $0.distance < 1 }.map { Glow.brightness($0.pixel) }.max() == brightest)
        #expect(light.filter { abs($0.distance - 2 * radius) <= 0.5 }.allSatisfy { $0.pixel != Scene.black })
        #expect(light.filter { $0.distance > 3 * radius + 1 }.allSatisfy { $0.pixel == Scene.black })

        let dot = around(Cloud.at(2, 0), reach: 20)
        #expect(dot.contains { $0.pixel != Scene.black })
        #expect(dot.filter { $0.distance > radius + 1 }.allSatisfy { $0.pixel == Scene.black })
    }

    @Test func aShiningPointIsSparedTheCloudsLight() throws {
        // Two points facing away from the cloud's light, with no ambient: the one that shines keeps its light, the
        // other is dark.
        let away = SIMD3<Double>(-1, 0, -1)
        let cloud = Cloud.cloud(
            [Cloud.point(0, 0, 0, size: 4, normal: away), Cloud.point(2, 0, 0, size: 4, normal: away)],
            fog: Cloud.clear, light: [1, 0, 0], ambient: 0, emitters: 1)
        let image = try render(Cloud.theme(stack: [cloud]))
        #expect(Cloud.brightest(image, near: Cloud.at(0, 0)) > 100)
        #expect(Cloud.brightest(image, near: Cloud.at(2, 0)) == 0)
    }

    @Test func aLampAboveAShiningCloudStillLightsItsCells() throws {
        // A lamp in column 8, the cloud's shining point in column 20 and a second lamp in column 32, in stack order,
        // the lamps loops whose cells the emit pass reads from the cells' buffer; the near reach goes four cells, so
        // the cells about each lamp see nothing of the point.
        let first = Self.looped(Glow.lamp(8, 15), "lamp"), second = Self.looped(Glow.lamp(32, 15), "lamp 2")
        let dots = Glow.dots(columns: 40, rows: 10..<21)
        let with = try render(Glow.theme(
            stack: [dots, first, Self.cloud([Self.point(0)], emitters: 1), second], glow: Glow.glow()))
        let without = try render(Glow.theme(stack: [dots, first, second], glow: Glow.glow()))
        #expect(Self.lit(with, 30, 15) > Self.lit(with, 30, 25))
        for columns in [5..<12, 29..<36] {
            let lamp = Glow.pixels(with, columns: columns, rows: 12..<19)
            #expect(lamp == Glow.pixels(without, columns: columns, rows: 12..<19), "columns \(columns)")
        }
    }

    @Test func aCloudWhoseShiningPointsAreHiddenCostsNoGlowPass() throws {
        let cloud = Self.cloud([Self.point(0)], emitters: 1, when: ["asking"])
        let scene = GlyphScene(theme: Self.field(cloud, glow: Glow.glow()), world: { WorldInputs() })
        let image = try render(scene)
        #expect(scene.stats(view: 1)?.glowPasses == 0)
        #expect(image.pixels == (try render(Self.field(cloud, glow: nil))).pixels)
        _ = try render(scene, signals: Scene.asking)
        #expect((scene.stats(view: 1)?.glowPasses ?? 0) > 0)
    }

    @Test func aCloudThatDoesNotShineMakesNoEmitPipeline() throws {
        func scene(emitters: Int) throws -> GlyphScene {
            let theme = Glow.theme(
                stack: [Glow.lamp(8, 15), Self.cloud([Self.point(0)], emitters: emitters)], glow: Glow.glow())
            let scene = GlyphScene(theme: theme, world: { WorldInputs() })
            _ = try render(scene)
            return scene
        }
        let dark = try scene(emitters: 0)
        #expect(dark.light != nil)
        #expect(dark.light?.emitClouds == nil)
        #expect((try scene(emitters: 1)).light?.emitClouds != nil)
    }

    @Test func aStillFrameShowsACloudsGlow() throws {
        let shining = try render(Self.field(Self.cloud([Self.point(0)], emitters: 1), glow: Glow.glow()), still: true)
        let dim = try render(Self.field(Self.cloud([Self.point(0)], emitters: 0), glow: Glow.glow()), still: true)
        #expect(Self.lit(shining, 22, 15) > Self.lit(dim, 22, 15))
    }
}
