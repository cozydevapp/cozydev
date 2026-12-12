import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A glyph theme's clouds in the scene: a cloud's points are kept apart from the cells and never drawn as cells, a
/// theme without a cloud, or with a cloud of no points, makes nothing for one, and a cloud's view is bounded again
/// whatever its numbers. The helpers make clouds by hand on a canvas of 80 × 200 cells anchored top (240 × 600 pt),
/// seen from (0, 0, −10) toward the origin, which lands at the canvas's middle.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphCloudSceneTests {
    typealias Scene = GlyphSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    func render(_ scene: GlyphScene, tick: Int = 0) throws -> RGBAImage {
        try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720, tick: tick), scale: 2, renderer: renderer)
    }

    func render(_ theme: GlyphTheme) throws -> RGBAImage {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }))
    }

    // MARK: Clouds

    /// The canvas the clouds stand on: 240 × 600 pt, at the window's right edge and top.
    static let canvas = GlyphCanvas(columns: 80, rows: 200, anchor: .top)

    /// A point's step at the helpers' unit, in world units.
    static let unit = 1.0 / 1024

    /// The camera: the eye at (0, 0, −10) looking at the origin over 90 degrees, the origin landing at (120, 300) pt,
    /// the canvas's middle.
    static func camera(motion: GlyphCloudMotion? = nil) -> GlyphCamera {
        GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [120, 300], motion: motion)
    }

    /// A cloud through `camera`, at a point's step of `unit`.
    static func model(
        camera: GlyphCamera = camera(), unit: Double = unit, sizeAt: Double = 10, fog: [Double] = [0, 10],
        light: [Double]? = nil, ambient: Double = 1, back: Double = 1, lit: Double = 0, emitters: Int = 0
    ) -> GlyphCloud {
        GlyphCloud(
            camera: camera, unit: unit, fog: fog, sizeAt: sizeAt, light: light, ambient: ambient, back: back, lit: lit,
            emitters: emitters)
    }

    /// A cloud layer of `points` seen as `model` says.
    static func cloud(
        _ points: [GlyphCloudPoint], name: String = "cloud", sizeAt: Double = 10, fog: [Double] = [0, 10],
        camera: GlyphCamera = camera(), light: [Double]? = nil, ambient: Double = 1, back: Double = 1,
        lit: Double = 0, emitters: Int = 0, emit: GlyphEmit? = nil, when: [String] = []
    ) -> GlyphEntry {
        var records = Data()
        for point in points { point.append(to: &records) }
        return layer(
            records, puts: points.count, name: name, when: when, emit: emit,
            model: model(
                camera: camera, sizeAt: sizeAt, fog: fog, light: light, ambient: ambient, back: back, lit: lit,
                emitters: emitters))
    }

    /// A cloud layer of the bytes `records`, its one frame claiming `puts` points.
    static func layer(
        _ records: Data, puts: Int, name: String = "cloud", when: [String] = [], emit: GlyphEmit? = nil,
        model: GlyphCloud = model()
    ) -> GlyphEntry {
        .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: puts)], cells: records,
            when: when, emit: emit, cloud: model))
    }

    /// A point at (x, y, z) in world units, at the helpers' unit; `size` in points, `normal` nil for a flat point.
    static func point(
        _ x: Double, _ y: Double, _ z: Double, light: Int = 255, size: Double = 1, ink: Int = 1,
        normal: SIMD3<Double>? = nil
    ) -> GlyphCloudPoint {
        func step(_ value: Double) -> Int { Int((value / unit).rounded()) }
        return GlyphCloudPoint(
            x: step(x), y: step(y), z: step(z), light: light, size: Int((size * 8).rounded()), ink: ink,
            normal: normal.map { GlyphCloudPoint.code(of: $0) })
    }

    /// A theme of `stack` on the clouds' canvas, its inks black, red and green.
    static func theme(stack: [GlyphEntry]) -> GlyphTheme {
        Scene.theme(canvas: canvas, stack: stack)
    }

    // MARK: Tests

    @Test func aCloudsBytesAreNotDrawnAsCells() throws {
        // Each point's twelve bytes, read as two cells of six, are two full red dots on the 20 × 20 canvas: the first
        // at (column, row) from x, its y a dot of size 63 in ink 1 and its z's low bits clear; the second at the column
        // its light names and the row its size doubles, its ink a dot of size 63 and its flat bit ink 1. Every point
        // stands 32 units behind the eye, where nothing of the cloud can be drawn.
        let points = (0..<100).map { i in
            GlyphCloudPoint(
                x: i % 10 + (i / 10 * 2) * 128, y: 1 << 12 | 63 << 6 | 1 << 1, z: -32768, light: 10 + i % 7,
                size: 1 + i % 9, ink: 63 << 6 | 1 << 1)
        }
        var records = Data()
        for point in points { point.append(to: &records) }
        #expect(GlyphCell.at(0, in: records).markNumber == GlyphMark.dot.rawValue)
        #expect(GlyphCell.at(1, in: records).ink == 1)
        let bare = try render(Scene.flat())
        let scene = GlyphScene(
            theme: Scene.flat(extra: [Self.layer(records, puts: points.count)]), world: { WorldInputs() })
        #expect(try render(scene) == bare)
    }

    @Test func aThemeWithoutACloudMakesNothingForOne() throws {
        let scene = GlyphScene(theme: Scene.flat(), world: { WorldInputs() })
        _ = try render(scene)
        #expect(scene.clouds == nil)
    }

    @Test func aCloudOfNoPointsIsPassedBy() throws {
        let bare = try render(Scene.flat())
        let scene = GlyphScene(theme: Scene.flat(extra: [Self.cloud([])]), world: { WorldInputs() })
        #expect(try render(scene) == bare)
        #expect(scene.clouds == nil)
    }

    /// A cloud with one number no file could hold, and the same cloud with that number at its bound.
    enum Hostile: String, CaseIterable, Sendable {
        case fovNaN, fovZero, fovHuge, eyeOnLook, straightDown, unitHuge, sizeAtZero, fogLengthZero, lightOfNoLength,
            emittersOverPoints, centreInfinite

        var clouds: (hostile: GlyphCloud, bounded: GlyphCloud) {
            typealias T = GlyphCloudSceneTests
            var hostile = T.model(), bounded = T.model()
            switch self {
            case .fovNaN:
                hostile.camera.fov = .nan
                bounded.camera.fov = GlyphCaps.cloudFov.lowerBound
            case .fovZero:
                hostile.camera.fov = 0
                bounded.camera.fov = GlyphCaps.cloudFov.lowerBound
            case .fovHuge:
                hostile.camera.fov = 1e9
                bounded.camera.fov = GlyphCaps.cloudFov.upperBound
            case .eyeOnLook:
                hostile.camera.eye = hostile.camera.look
                bounded.camera.eye = [0, 0, -GlyphCaps.cloudLookDistance]
            case .straightDown:
                hostile.camera.eye = [0, 10, 0]
                // Levelled to the steepest a view may be, toward +z, at the same distance.
                let steep = GlyphCaps.cloudSteep
                bounded.camera.eye = [0, 10 * steep, -10 * (1 - steep * steep).squareRoot()]
            case .unitHuge:
                hostile.unit = 1e300
                bounded.unit = GlyphCaps.cloudUnit.upperBound
            case .sizeAtZero:
                hostile.sizeAt = 0
                bounded.sizeAt = GlyphCaps.cloudSizeAt.lowerBound
            case .fogLengthZero:
                hostile.fog = [0, 0]
                bounded.fog = [0, GlyphCaps.cloudFogLength.lowerBound]
            case .lightOfNoLength:
                hostile.light = [0, 0, 0]
                bounded.light = nil
            case .emittersOverPoints:
                hostile.emitters = GlyphCaps.cloudPoints + 1
                bounded.emitters = GlyphCaps.cloudPoints
            case .centreInfinite:
                hostile.camera.centre = [.infinity, .infinity]
                bounded.camera.centre = [0, 0]
            }
            return (hostile, bounded)
        }
    }

    @Test(arguments: Hostile.allCases)
    func theViewOfACloudNoFileCouldHoldIsTheViewOfItsNumbersAtTheirBounds(_ hostile: Hostile) {
        let (made, bounded) = hostile.clouds
        let view = GlyphClouds.view(of: made, canvas: Self.canvas, first: 0, tick: 0, still: false)
        let held = GlyphClouds.view(of: bounded, canvas: Self.canvas, first: 0, tick: 0, still: false)
        for (i, row) in view.rows.enumerated() {
            #expect((0..<4).allSatisfy { row[$0].isFinite }, "row \(i): \(row)")
        }
        for (i, (row, at)) in zip(view.rows, held.rows).enumerated() {
            #expect(row == at, "row \(i): \(row), at its bound \(at)")
        }
    }
}
