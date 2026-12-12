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

    func render(_ scene: GlyphScene, _ frame: SceneFrame) throws -> RGBAImage {
        try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
    }

    func render(_ theme: GlyphTheme, textRight: Double) throws -> RGBAImage {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }), Scene.frame(960, 600, textRight: textRight))
    }

    // MARK: Pixels

    /// The pixel at 2 px/pt where world (a, b, 0) lands, seen at depth 10 from the helpers' camera: 30 pt a unit right
    /// and up from where `look` lands, (840, 300) pt in a 960 × 600 window with the text to 720; `origin` is where
    /// `look` lands in pixels in another window or camera.
    static func at(_ a: Double, _ b: Double, origin: (x: Int, y: Int) = (1680, 600)) -> (x: Int, y: Int) {
        (origin.x + Int((60 * a).rounded()), origin.y - Int((60 * b).rounded()))
    }

    /// The cloud's own pixels within `reach` of `place`: `image` less `bare`, the frame of the theme without the
    /// cloud, channel by channel.
    static func share(of image: RGBAImage, without bare: RGBAImage, near place: (x: Int, y: Int), reach: Int = 6)
        -> [RGB]
    {
        func less(_ a: UInt8, _ b: UInt8) -> UInt8 { a > b ? a - b : 0 }
        return zip(box(image, near: place, reach: reach), box(bare, near: place, reach: reach)).map {
            RGB(r: less($0.r, $1.r), g: less($0.g, $1.g), b: less($0.b, $1.b))
        }
    }

    /// How many of `pixels` are not black.
    static func lit(_ pixels: [RGB]) -> Int { pixels.filter { $0 != Scene.black }.count }

    static func brightness(_ c: RGB) -> Int { Int(c.r) + Int(c.g) + Int(c.b) }

    /// The pixels within `reach` of `place` each way.
    static func box(_ image: RGBAImage, near place: (x: Int, y: Int), reach: Int) -> [RGB] {
        let ys = max(place.y - reach, 0)..<min(place.y + reach + 1, image.height)
        let xs = max(place.x - reach, 0)..<min(place.x + reach + 1, image.width)
        return ys.flatMap { y in xs.map { x in Scene.pixel(image, x, y) } }
    }

    /// The brightest pixel's brightness within `reach` of `place`.
    static func brightest(_ image: RGBAImage, near place: (x: Int, y: Int), reach: Int = 6) -> Int {
        box(image, near: place, reach: reach).map(brightness).max() ?? 0
    }

    /// How many pixels within `reach` of `place` are not black.
    static func count(_ image: RGBAImage, near place: (x: Int, y: Int), reach: Int = 6) -> Int {
        box(image, near: place, reach: reach).filter { $0 != Scene.black }.count
    }

    /// Whether `a` and `b` hold the same pixels left of pixel column `x`.
    static func sameLeft(of x: Int, _ a: RGBAImage, _ b: RGBAImage) -> Bool {
        (0..<a.height).allSatisfy { y in
            let row = y * a.width * 4
            return a.pixels[row..<row + 4 * x] == b.pixels[row..<row + 4 * x]
        }
    }

    /// The fog that dims nothing seen at these distances.
    static let clear = [0.0, 1024]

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

    // MARK: Drawn, standing

    @Test func aPointStandsWhereTheCameraSeesIt() throws {
        let points = [Self.point(0, 0, 0, ink: 2), Self.point(2, 0, 0, ink: 2), Self.point(0, 3, 0, ink: 2)]
        let bare = try render(Self.theme(stack: []))
        let image = try render(Self.theme(stack: [Self.cloud(points, fog: Self.clear)]))
        for place in [Self.at(0, 0), Self.at(2, 0), Self.at(0, 3)] {
            let pixels = Self.share(of: image, without: bare, near: place, reach: 2)
            #expect(pixels.contains { $0.g > 100 }, "\(place)")
            #expect(pixels.allSatisfy { $0.r == 0 && $0.b == 0 }, "\(place)")
        }
        for place in [Self.at(1, 0), Self.at(0, 1.5), Self.at(1, 1.5)] {
            #expect(Self.lit(Self.share(of: image, without: bare, near: place)) == 0, "\(place)")
        }
    }

    @Test func aFarPointIsSmallerAndDarkerThanANearOne() throws {
        // Depth 5, 60 pt left of the middle, and depth 20, 60 pt right of it.
        let near = Self.point(-1, 0, -5, size: 2), far = Self.point(4, 0, 10, size: 2)
        let image = try render(Self.theme(stack: [Self.cloud([near, far])]))
        let left = Self.at(-2, 0), right = Self.at(2, 0)
        #expect(Self.count(image, near: right, reach: 20) < Self.count(image, near: left, reach: 20))
        #expect(Self.brightest(image, near: right, reach: 20) < Self.brightest(image, near: left, reach: 20))
        #expect(Self.brightest(image, near: right, reach: 20) > 0)
    }

    @Test func aPointFacingTheLightIsBrighterThanOneFacingAway() throws {
        // The light from above; one point faces up, one down, a flat one between them.
        func image(ambient: Double, light: [Double]? = [0, 1, 0]) throws -> RGBAImage {
            try render(Self.theme(stack: [Self.cloud([
                Self.point(-2, 0, 0, light: 160, normal: SIMD3(0, 1, 0)),
                Self.point(2, 0, 0, light: 160, normal: SIMD3(0, -1, 0)),
                Self.point(0, 0, 0, light: 160),
            ], fog: Self.clear, light: light, ambient: ambient)]))
        }
        let up = Self.at(-2, 0), down = Self.at(2, 0), flat = Self.at(0, 0)
        let some = try image(ambient: 0.3), none = try image(ambient: 0), unlit = try image(ambient: 0.3, light: nil)
        #expect(Self.brightest(some, near: up) > Self.brightest(some, near: down))
        #expect(Self.brightest(some, near: down) > 0)
        #expect(Self.count(none, near: down) == 0)
        #expect(Self.brightest(none, near: up) == Self.brightest(some, near: up))
        #expect(Self.brightest(some, near: flat) == Self.brightest(unlit, near: flat))
        #expect(Self.brightest(none, near: flat) == Self.brightest(unlit, near: flat))
    }

    @Test func aPointFacingAwayFromTheEyeIsDimmedByBack() throws {
        // The eye is at −z: one point faces it, one faces away, symmetric about the middle; a flat one between them.
        func image(back: Double) throws -> RGBAImage {
            try render(Self.theme(stack: [Self.cloud([
                Self.point(-2, 0, 0, light: 160, normal: SIMD3(0, 0, -1)),
                Self.point(2, 0, 0, light: 160, normal: SIMD3(0, 0, 1)),
                Self.point(0, 0, 0, light: 160),
            ], fog: Self.clear, back: back)]))
        }
        let toward = Self.at(-2, 0), away = Self.at(2, 0), flat = Self.at(0, 0)
        let dim = try image(back: 0.2), whole = try image(back: 1)
        #expect(Self.brightest(dim, near: away) < Self.brightest(dim, near: toward))
        #expect(Self.brightest(dim, near: away) > 0)
        #expect(Self.brightest(whole, near: away) == Self.brightest(whole, near: toward))
        #expect(Self.brightest(dim, near: toward) == Self.brightest(whole, near: toward))
        #expect(Self.brightest(dim, near: flat) == Self.brightest(whole, near: flat))
    }

    @Test func twoPointsOnOnePlaceAddTheirLight() throws {
        let one = Self.point(0, 0, 0, light: 80)
        let single = try render(Self.theme(stack: [Self.cloud([one], fog: Self.clear)]))
        let double = try render(Self.theme(stack: [Self.cloud([one, one], fog: Self.clear)]))
        #expect(Self.brightest(double, near: Self.at(0, 0)) > Self.brightest(single, near: Self.at(0, 0)) + 40)
    }

    @Test func aPointAddsToTheCellUnderIt() throws {
        // A red dot in the cell whose top-left is where `look` lands, and a green point of 6 pt there: the cell's
        // middle pixel, 3.5 pixels each way from the point's centre, is under the point.
        let cell = Scene.still("cell", [Scene.dot(40, 100, ink: 1)])
        let point = Self.cloud([Self.point(0, 0, 0, light: 128, size: 6, ink: 2)], fog: Self.clear)
        let alone = try render(Self.theme(stack: [cell])), under = try render(Self.theme(stack: [cell, point]))
        let middle = Scene.middle(alone, cellAt: 1680, 600), lit = Scene.middle(under, cellAt: 1680, 600)
        #expect(Scene.isRed(middle))
        #expect(lit.r == middle.r && lit.g > middle.g + 60)
    }

    @Test func thePictureDoesNotDependOnThePointsOrder() throws {
        let points = (0..<12).flatMap { i in
            (0..<8).map { j in Self.point(Double(i) * 0.5 - 3, Double(j) * 0.5 - 2, Double(i % 3) - 1, ink: 1 + (i + j) % 2) }
        }
        let forward = try render(Self.theme(stack: [Self.cloud(points)]))
        let backward = try render(Self.theme(stack: [Self.cloud(points.reversed())]))
        #expect(forward == backward)
        #expect(forward != (try render(Self.theme(stack: []))))
    }

    @Test func aPointSmallerThanAPixelDimsAndDoesNotVanish() throws {
        func brightest(_ size: Double) throws -> Int {
            let image = try render(Self.theme(stack: [Self.cloud([Self.point(0, 0, 0, size: size)], fog: Self.clear)]))
            return Self.brightest(image, near: Self.at(0, 0), reach: 3)
        }
        let quarter = try brightest(0.25), half = try brightest(0.5)
        #expect(quarter > 0)
        #expect(quarter < half)
    }

    @Test func aPointOutsideTheCanvasIsNotDrawn() throws {
        // A canvas of 80 × 100 cells anchored bottom, 240 × 300 pt from 300 pt down; the camera's middle lands at its
        // middle, (120, 150) pt, and its focal length is 150 pt, half the canvas's height at 90 degrees, so a point 11
        // units up lands 15 pt above its top and one 9 up 15 pt below it.
        let canvas = GlyphCanvas(columns: 80, rows: 100, anchor: .bottom)
        let camera = GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [120, 150])
        func image(_ points: [GlyphCloudPoint]) throws -> RGBAImage {
            try render(Scene.theme(
                canvas: canvas, stack: points.isEmpty ? [] : [Self.cloud(points, fog: Self.clear, camera: camera)]))
        }
        let bare = try image([])
        #expect(try image([Self.point(0, 11, 0, size: 4)]) == bare)
        let inside = try image([Self.point(0, 9, 0, size: 4)])
        #expect(Self.lit(Self.share(of: inside, without: bare, near: (1680, 630))) > 0)
    }

    /// A canvas of 128 columns (384 pt, from 576 pt in a 960 pt window), the camera's middle landing at its middle,
    /// (768, 300) pt, and a grid of alike points across it a little over 4 pt apart; with each point's pixel.
    static let wide = GlyphCanvas(columns: 128, rows: 200, anchor: .top)
    static let wideCamera = GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [192, 300])
    static var grid: [(point: GlyphCloudPoint, pixel: (x: Int, y: Int))] {
        (0..<85).flatMap { i in
            (0..<40).map { j in
                let x = Double(i) * 0.15 - 6.3, y = Double(j) * 0.15 - 3
                return (Self.point(x, y, 0, light: 200), Self.at(x, y, origin: (1536, 600)))
            }
        }
    }

    /// The points of `grid` that show in `image`, each with the brightest pixel about it.
    static func shown(_ image: RGBAImage) -> [(x: Int, brightest: Int)] {
        grid.compactMap { item in
            let b = brightest(image, near: item.pixel, reach: 1)
            return b > 0 ? (item.pixel.x, b) : nil
        }
    }

    @Test func aCloudThinsTowardTheText() throws {
        let image = try render(Scene.theme(
            canvas: Self.wide, stack: [Self.cloud(Self.grid.map(\.point), fog: Self.clear, camera: Self.wideCamera)]))
        let shown = Self.shown(image)
        // The canvas's leftmost quarter, 576 to 672 pt, all right of where the fade begins at 560 pt; its rightmost,
        // 864 to 960 pt.
        let left = shown.filter { (1152..<1344).contains($0.x) }.count
        let right = shown.filter { (1728..<1920).contains($0.x) }.count
        let inLeft = Self.grid.filter { (1152..<1344).contains($0.pixel.x) }.count
        let inRight = Self.grid.filter { (1728..<1920).contains($0.pixel.x) }.count
        #expect(inLeft == inRight)
        #expect(left < right, "\(left) of \(inLeft), \(right) of \(inRight)")
        #expect(left > 0)
    }

    @Test func aKeptPointDarkensTowardTheText() throws {
        let image = try render(Scene.theme(
            canvas: Self.wide, stack: [Self.cloud(Self.grid.map(\.point), fog: Self.clear, camera: Self.wideCamera)]))
        let shown = Self.shown(image)
        // Near where the canvas begins, 576 to 600 pt, and in the strip right of 720 pt.
        let nearFade = shown.filter { $0.x < 1200 }.map(\.brightest).max() ?? 0
        let inStrip = shown.filter { $0.x >= 1440 }.map(\.brightest).min() ?? 0
        #expect(nearFade > 0)
        #expect(nearFade < inStrip, "\(nearFade), \(inStrip)")
    }

    @Test func nothingOfACloudIsDrawnLeftOfTheFade() throws {
        // At scale 2, where a canvas can reach past the fade: in a 1 920 × 1 200 window with the text to 1 408 the
        // canvas reaches from 1 152 pt and the fade begins at 1 248 pt, 48 of the theme's points into the canvas:
        // forty points of the largest size, their centres within 8 of the theme's points right of it, spread down the
        // canvas.
        let points = (0..<40).map { i in
            Self.point(-144.0 / 30 + Double(i % 9) / 30, Double(i) * 0.48 - 9.5, 0, size: 31.875)
        }
        let theme = Scene.theme(
            canvas: Self.wide, stack: [Self.cloud(points, fog: Self.clear, camera: Self.wideCamera)])
        let window = Scene.frame(1920, 1200, textRight: 1408)
        let bare = try render(GlyphScene(theme: Scene.theme(canvas: Self.wide, stack: []), world: { WorldInputs() }), window)
        let image = try render(GlyphScene(theme: theme, world: { WorldInputs() }), window)
        #expect(Scene.any(image, x: 2496..<2596, y: 0..<2400) { $0 != Scene.black })
        #expect(Self.sameLeft(of: 2496, image, bare))
    }

    @Test func aHiddenCloudIsNotDrawn() throws {
        let theme = Self.theme(stack: [Self.cloud([Self.point(0, 0, 0, size: 4)], fog: Self.clear, when: ["asking"])])
        let bare = try render(Self.theme(stack: []))
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        #expect(try render(scene) == bare)
        #expect(scene.stats(view: 1)?.cloudDraws == 0)
        let asked = try render(scene, Scene.frame(960, 600, textRight: 720, tick: 1, signals: Scene.asking))
        #expect(scene.stats(view: 1)?.cloudDraws == 1)
        #expect(Self.lit(Self.share(of: asked, without: bare, near: Self.at(0, 0))) > 0)
        let still = GlyphScene(theme: theme, world: { WorldInputs() })
        let shot = try render(still, Scene.frame(960, 600, textRight: 720, still: true, signals: Scene.asking))
        #expect(Self.lit(Self.share(of: shot, without: bare, near: Self.at(0, 0))) > 0)
    }

    @Test func aCloudAmongFreeMarksLeavesThemAsTheyWere() throws {
        typealias Free = GlyphFreeTests
        let under = Free.free("under", [Free.mark(30, 30, width: 240, size: 6, ink: 1)])
        let over = Free.free("over", [Free.mark(30, 90, width: 240, size: 6, mark: .square, ink: 2)])
        let points = (0..<16).map { Self.point(Double($0 % 4) * 0.3, Double($0 / 4) * 0.3, 0, size: 2) }
        let cloud = Self.cloud(points, fog: Self.clear)
        let bare = try render(Self.theme(stack: [under, over]))
        let image = try render(Self.theme(stack: [under, cloud, over]))
        for place in [Free.pixel(30, 30, width: 240), Free.pixel(30, 90, width: 240)] {
            #expect(Self.box(image, near: place, reach: 10) == Self.box(bare, near: place, reach: 10), "\(place)")
            #expect(Self.count(bare, near: place) > 0)
        }
        #expect(image != bare)
    }

    @Test func aResizedWindowKeepsItsCloudOnItsCanvas() throws {
        // A row of points across the canvas, large ones at its left edge; `look` lands at the canvas's (120, 300) pt.
        let points = [Self.point(0, 0, 0, size: 3)] + (0..<9).map { Self.point(Double($0) - 4, -2, 0, size: 16) }
        let theme = Self.theme(stack: [Self.cloud(points, fog: Self.clear)])
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let bare = GlyphScene(theme: Self.theme(stack: []), world: { WorldInputs() })
        for (width, height, text) in [(960, 600, 720.0), (1440, 900, 1200.0)] {
            let frame = Scene.frame(width, height, textRight: text)
            let image = try render(scene, frame), without = try render(bare, frame)
            let look = (2 * (width - 240 + 120), 600)
            #expect(Self.lit(Self.share(of: image, without: without, near: look, reach: 3)) > 0, "\(width)")
            let fade = 2 * Int(text - GlyphGrid.fade)
            #expect(Self.sameLeft(of: fade, image, without), "\(width)")
        }
    }

    // MARK: Moving

    /// The light's centre of mass in pixels within `reach` of `place`, each pixel weighed by its brightness; not a
    /// number when nothing there is lit.
    static func centroid(of image: RGBAImage, near place: (x: Int, y: Int), reach: Int = 12) -> (x: Double, y: Double) {
        var sx = 0.0, sy = 0.0, sw = 0.0
        for y in max(place.y - reach, 0)..<min(place.y + reach + 1, image.height) {
            for x in max(place.x - reach, 0)..<min(place.x + reach + 1, image.width) {
                let w = Double(brightness(Scene.pixel(image, x, y)))
                sx += w * Double(x)
                sy += w * Double(y)
                sw += w
            }
        }
        return sw > 0 ? (sx / sw, sy / sw) : (.nan, .nan)
    }

    /// The shortest turn and the shortest sway or drift the calm lets a camera take.
    static let turn = GlyphCaps.turnTicks.lowerBound
    static let swing = GlyphCaps.swingTicks.lowerBound

    /// Thirty points about the origin with normals, placed by a fixed seed, each at its own height a quarter of a unit
    /// from the next, so none stands on another.
    static var turning: [GlyphCloudPoint] {
        var seed: UInt64 = 0x2545_F491_4F6C_DD1D
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(UInt64(1) << 53)
        }
        return (0..<30).map { i in
            let x = next() * 4 - 2, z = next() * 4 - 2
            let normal = SIMD3(next() * 2 - 1, next() * 2 - 1, next() * 2 - 1)
            return point(x, Double(i) * 0.25 - 3.6, z, light: 200, size: 2, ink: 2, normal: normal)
        }
    }

    /// A theme of `points` seen by the helpers' camera moving as `motion` says, lit from the right and above.
    static func moving(_ points: [GlyphCloudPoint], _ motion: GlyphCloudMotion?, name: String = "cloud") -> GlyphEntry {
        cloud(points, name: name, fog: clear, camera: camera(motion: motion), light: [1, 0.5, -1], ambient: 0.3)
    }

    static func scene(_ stack: [GlyphEntry]) -> GlyphScene {
        GlyphScene(theme: theme(stack: stack), world: { WorldInputs() })
    }

    static func turning(reverse: Bool = false) -> GlyphCloudMotion {
        .turn(ticks: turn, pivot: [0, 0], reverse: reverse)
    }

    @Test func aTurnComesRoundWithoutAJump() throws {
        // A point three units in front of the pivot, crossing the view as the turn begins.
        let scene = Self.scene([Self.moving([Self.point(0, 0, -3, size: 3)], Self.turning())])
        let place = Self.at(0, 0)
        let first = try render(scene, tick: 0), second = try render(scene, tick: 1)
        let last = try render(scene, tick: Self.turn - 1), round = try render(scene, tick: Self.turn)
        let c0 = Self.centroid(of: first, near: place), c1 = Self.centroid(of: second, near: place)
        let cLast = Self.centroid(of: last, near: place), cRound = Self.centroid(of: round, near: place)
        let begins = (x: c1.x - c0.x, y: c1.y - c0.y), ends = (x: cRound.x - cLast.x, y: cRound.y - cLast.y)
        #expect(abs(begins.x) > 0.5, "\(begins)")
        #expect(abs(ends.x - begins.x) < 0.1 && abs(ends.y - begins.y) < 0.1, "\(ends), \(begins)")
        #expect(round == first)
    }

    @Test func aCloudIsTheSameAMillionTurnsOn() throws {
        let scene = Self.scene([Self.moving(Self.turning, Self.turning())])
        let far = try render(scene, tick: 1_000_000 * Self.turn + 7)
        #expect(far == (try render(scene, tick: 7)))
        #expect(far != (try render(scene, tick: 0)))
    }

    @Test func halfATurnOnAPointStandsOnTheOtherSideOfItsAxis() throws {
        let scene = Self.scene([
            Self.moving([Self.point(2, 0, 0, size: 3), Self.point(0, 1, 0, size: 3)], Self.turning())
        ])
        let bare = try render(Self.theme(stack: []))
        let start = try render(scene, tick: 0), half = try render(scene, tick: Self.turn / 2)
        #expect(Self.at(-2, 0) == (1560, 600))
        #expect(Self.lit(Self.share(of: start, without: bare, near: Self.at(2, 0))) > 0)
        #expect(Self.lit(Self.share(of: half, without: bare, near: Self.at(-2, 0))) > 0)
        #expect(Self.lit(Self.share(of: half, without: bare, near: Self.at(2, 0))) == 0)
        let onAxis = Self.centroid(of: start, near: Self.at(0, 1)), after = Self.centroid(of: half, near: Self.at(0, 1))
        #expect(abs(onAxis.x - after.x) < 0.05 && abs(onAxis.y - after.y) < 0.05, "\(onAxis), \(after)")
    }

    @Test func aReversedTurnIsTheTurnPlayedBackwards() throws {
        let forward = Self.scene([Self.moving(Self.turning, Self.turning())])
        let backward = Self.scene([Self.moving(Self.turning, Self.turning(reverse: true))])
        for t in [100, 250, 500] {
            let reversed = try render(backward, tick: t)
            #expect(reversed == (try render(forward, tick: Self.turn - t)), "\(t)")
            #expect(reversed != (try render(forward, tick: t)), "\(t)")
        }
    }

    @Test func theLitSideStaysWhereTheLightIsAsTheCloudTurns() throws {
        // A green point on the right facing right and a red one on the left facing left, the light from the right.
        let points = [
            Self.point(2, 0, 0, size: 3, ink: 2, normal: SIMD3(1, 0, 0)),
            Self.point(-2, 0, 0, size: 3, ink: 1, normal: SIMD3(-1, 0, 0)),
        ]
        let scene = Self.scene([
            Self.cloud(
                points, fog: Self.clear, camera: Self.camera(motion: Self.turning()), light: [1, 0, 0], ambient: 0,
                back: 1)
        ])
        let bare = try render(Self.theme(stack: []))
        let right = Self.at(2, 0), left = Self.at(-2, 0)
        let start = try render(scene, tick: 0), half = try render(scene, tick: Self.turn / 2)
        let startRight = Self.share(of: start, without: bare, near: right)
        #expect(startRight.contains { $0.g > 50 } && startRight.allSatisfy { $0.r == 0 })
        #expect(Self.lit(Self.share(of: start, without: bare, near: left)) == 0)
        // Half a turn on, the red one stands on the right, facing right, and is lit; the green one on the left is not.
        let halfRight = Self.share(of: half, without: bare, near: right)
        #expect(halfRight.contains { $0.r > 50 } && halfRight.allSatisfy { $0.g == 0 })
        #expect(Self.lit(Self.share(of: half, without: bare, near: left)) == 0)
    }

    @Test func aSwaySwingsToBothSidesAndComesBack() throws {
        // A point at `look`, and a nearer one at depth 5, two units down: 120 pt under the middle.
        let sway = GlyphCloudMotion.sway(ticks: Self.swing, degrees: GlyphCaps.swayDegrees)
        let scene = Self.scene([Self.moving([Self.point(0, 0, 0, size: 3), Self.point(0, -2, -5, size: 3)], sway)])
        let look = Self.at(0, 0), nearer = (x: 1680, y: 840)
        let start = try render(scene, tick: 0)
        let still = Self.centroid(of: start, near: look), from = Self.centroid(of: start, near: nearer, reach: 100)
        for t in [Self.swing / 8, Self.swing / 4, Self.swing / 2, 3 * Self.swing / 4] {
            let c = Self.centroid(of: try render(scene, tick: t), near: look)
            #expect(abs(c.x - still.x) < 0.05 && abs(c.y - still.y) < 0.05, "\(t): \(c), \(still)")
        }
        let quarter = Self.centroid(of: try render(scene, tick: Self.swing / 4), near: nearer, reach: 100)
        let threeQuarters = Self.centroid(of: try render(scene, tick: 3 * Self.swing / 4), near: nearer, reach: 100)
        let one = quarter.x - from.x, other = threeQuarters.x - from.x
        #expect(abs(one) > 10 && abs(other) > 10 && one * other < 0, "\(one), \(other)")
        #expect(try render(scene, tick: Self.swing / 2) == start)
        #expect(try render(scene, tick: Self.swing) == start)
    }

    @Test func aDriftGoesOutAndBackGentlyAtItsEnds() throws {
        let drift = GlyphCloudMotion.drift(ticks: Self.swing, along: [GlyphCaps.driftShare * 10, 0, 0])
        let scene = Self.scene([Self.moving([Self.point(0, 0, 0, size: 3)], drift)])
        let place = Self.at(0, 0)
        func x(_ tick: Int) throws -> Double { Self.centroid(of: try render(scene, tick: tick), near: place, reach: 80).x }
        let start = try render(scene, tick: 0)
        #expect(try render(scene, tick: Self.swing) == start)
        let x0 = try x(0)
        #expect(abs(try x(Self.swing / 2) - x0) > 10)
        let atFirst = abs(try x(Self.swing / 12) - x0)
        let aboutAQuarter = abs(try x(Self.swing / 4 + Self.swing / 24) - x(Self.swing / 4 - Self.swing / 24))
        #expect(atFirst < aboutAQuarter, "\(atFirst), \(aboutAQuarter)")
    }

    @Test func aStillFrameShowsTheCloudAsItWasWritten() throws {
        let scene = Self.scene([Self.moving(Self.turning, Self.turning())])
        func still(_ tick: Int) throws -> RGBAImage {
            try render(Self.scene([Self.moving(Self.turning, Self.turning())]),
                Scene.frame(960, 600, textRight: 720, tick: tick, still: true))
        }
        let atStart = try still(0)
        #expect(try still(500) == atStart)
        #expect(atStart == (try render(scene, tick: 0)))
        #expect(atStart != (try render(scene, tick: 500)))
    }

    @Test func atTheGuardsCoarseLevelACloudHoldsItsPoseForTwoTicks() throws {
        let scene = Self.scene([Self.moving(Self.turning, Self.turning())])
        func frame(_ tick: Int, light: Bool, coarse: Bool) -> SceneFrame {
            SceneFrame(
                width: 960, height: 600, time: Double(tick) / 24, date: Scene.noon, still: false, light: light,
                view: 1, coarse: coarse, textRight: 720)
        }
        let coarse = try [100, 101, 102].map { try render(scene, frame($0, light: false, coarse: true)) }
        #expect(coarse[0] == coarse[1])
        #expect(coarse[1] != coarse[2])
        let light = try [100, 101].map { try render(scene, frame($0, light: true, coarse: false)) }
        #expect(light[0] != light[1])
    }

    @Test func aCloudsPoseDependsOnTheTickAlone() throws {
        let entry = Self.moving(Self.turning, Self.turning())
        let drawn = Self.scene([entry])
        var last = try render(drawn, tick: 0)
        for tick in 1...100 { last = try render(drawn, tick: tick) }
        let apart = Self.scene([entry])
        #expect(last == (try render(apart, tick: 100)))
        #expect(last != (try render(Self.scene([entry]), tick: 0)))
    }

    @Test func twoCloudsWithOneCameraMoveAsOne() throws {
        let points = Self.turning
        let one = Self.scene([Self.moving(points, Self.turning())])
        let two = Self.scene([
            Self.moving(Array(points[..<15]), Self.turning(), name: "a"),
            Self.moving(Array(points[15...]), Self.turning(), name: "b"),
        ])
        let start = try render(one, tick: 0), third = try render(one, tick: Self.turn / 3)
        #expect(try render(two, tick: 0) == start)
        #expect(try render(two, tick: Self.turn / 3) == third)
        #expect(start != third)
    }

    /// A moving cloud with one number of its motion no file could hold, and the same cloud with that number at its
    /// bound.
    enum HostileMotion: String, CaseIterable, Sendable {
        case turnTicksZero, turnTicksLeast, turnTicksMost, swayDegreesNaN, swayDegreesHuge, driftAlongHuge

        var motions: (hostile: GlyphCloudMotion, bounded: GlyphCloudMotion) {
            let turns = GlyphCaps.turnTicks, swing = GlyphCaps.swingTicks.lowerBound
            switch self {
            case .turnTicksZero:
                return (.turn(ticks: 0, pivot: [1, 2], reverse: false),
                    .turn(ticks: turns.lowerBound, pivot: [1, 2], reverse: false))
            case .turnTicksLeast:
                return (.turn(ticks: .min, pivot: [1, 2], reverse: true),
                    .turn(ticks: turns.lowerBound, pivot: [1, 2], reverse: true))
            case .turnTicksMost:
                return (.turn(ticks: .max, pivot: [1, 2], reverse: false),
                    .turn(ticks: turns.upperBound, pivot: [1, 2], reverse: false))
            case .swayDegreesNaN:
                return (.sway(ticks: swing, degrees: .nan), .sway(ticks: swing, degrees: 0))
            case .swayDegreesHuge:
                return (.sway(ticks: swing, degrees: 1e9), .sway(ticks: swing, degrees: GlyphCaps.swayDegrees))
            case .driftAlongHuge:
                // The helpers' camera stands 10 from what it looks at.
                return (.drift(ticks: swing, along: [1e300, 0, 0]),
                    .drift(ticks: swing, along: [GlyphCaps.driftShare * 10, 0, 0]))
            }
        }
    }

    @Test(arguments: HostileMotion.allCases)
    func aMotionNoFileCouldHoldIsHeldToItsBounds(_ hostile: HostileMotion) {
        let (made, bounded) = hostile.motions
        let tick = Int.max / 2
        let view = GlyphClouds.view(
            of: Self.model(camera: Self.camera(motion: made)), canvas: Self.canvas, first: 0, tick: tick, still: false)
        let held = GlyphClouds.view(
            of: Self.model(camera: Self.camera(motion: bounded)), canvas: Self.canvas, first: 0, tick: tick,
            still: false)
        for (i, row) in view.rows.enumerated() {
            #expect((0..<4).allSatisfy { row[$0].isFinite }, "row \(i): \(row)")
        }
        for (i, (row, at)) in zip(view.rows, held.rows).enumerated() {
            #expect(row == at, "row \(i): \(row), at its bound \(at)")
        }
    }
}
