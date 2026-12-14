import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// Light that stands before the written in the stack is hidden by it (R8): a free mark's, a grain's or a cloud's point's
/// light is hidden wholly in a cell a point of a cloud in characters won and less and less out to half a cell from it,
/// where nothing of it is hidden; light after the written lies over it; the written's place is that of the frame's
/// first showing cloud in characters, and a frame where none shows hides nothing; what hides follows the cells of the
/// grid drawn, and hidden light still feeds the glow.
///
/// On `GlyphCharCloudTests`' canvas: 60 × 100 cells of 4 × 6 pt at the window's right edge, at 2 px/pt, so cell (c, r)
/// has its top-left pixel at (1920 − 8 (60 − c), 12 r) and its centre at (4 c + 2, 6 r + 3) of the canvas's points.
/// Material E is of character 0, empty, and has no ground, so a cell it wins shows nothing of its own.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphBehindTests {
    typealias Scene = GlyphSceneTests
    typealias Chars = GlyphCharCloudTests
    typealias Free = GlyphFreeTests
    typealias Cloud = GlyphCloudSceneTests
    typealias Glow = GlyphGlowTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    func render(
        _ scene: GlyphScene, tick: Int = 0, signals: SceneSignals = SceneSignals()
    ) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        let image = try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720, tick: tick, signals: signals), scale: 2,
            renderer: renderer)
        return (image, try #require(scene.stats(view: 1)))
    }

    func render(_ stack: [GlyphEntry], glow: GlyphGlow? = nil) throws -> RGBAImage {
        try render(GlyphScene(theme: Self.theme(stack, glow: glow), world: { WorldInputs() })).image
    }

    // MARK: Themes

    /// Material E: character 0, which is empty, and no ground.
    static let e = Chars.material(among: [0])

    static func theme(_ stack: [GlyphEntry], glow: GlyphGlow? = nil) -> GlyphTheme {
        Chars.theme(stack, glow: glow, materials: [e])
    }

    /// A cloud in characters of a point of E in each of `cells`.
    static func written(_ cells: [(Int, Int)], name: String = "written", when: [String] = []) -> GlyphEntry {
        Chars.cloud(cells.map { Chars.point($0.0, $0.1) }, name: name, when: when)
    }

    /// The block: a point of E in each of the cells (29…31, 39…41).
    static let block = written((29...31).flatMap { c in (39...41).map { (c, $0) } }, name: "block")

    /// The centre of cell (c, r) in the canvas's points.
    static func centre(_ column: Int, _ row: Int) -> (x: Double, y: Double) {
        (4 * Double(column) + 2, 6 * Double(row) + 3)
    }

    /// A red free dot 2 pt across at the centre of each of `cells`.
    static func light(_ cells: [(Int, Int)]) -> GlyphEntry {
        Free.free("light", cells.map { cell in
            let at = centre(cell.0, cell.1)
            return Free.mark(at.x, at.y, width: 240, size: 2, ink: 1)
        })
    }

    /// A red free square 12 pt across centred at (x, y) of the canvas's points.
    static func square(_ x: Double, _ y: Double) -> GlyphEntry {
        Free.free("square", [Free.mark(x, y, width: 240, size: 12, mark: .square, ink: 1)])
    }

    /// A cloud of dots on the characters' camera, its points 2 pt across at the centres of `cells`, its first
    /// `emitters` shining into the near glow.
    static func dots(_ cells: [(Int, Int)], emitters: Int = 0) -> GlyphEntry {
        var records = Data()
        for cell in cells {
            var point = Chars.point(cell.0, cell.1)
            point.size = 16
            point.append(to: &records)
        }
        let model = Cloud.model(
            camera: GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [120, 300]), fog: [1024, 1024],
            emitters: emitters)
        return Cloud.layer(
            records, puts: cells.count, name: "dots",
            emit: emitters > 0 ? GlyphEmit(strength: 1, reach: .near) : nil, model: model)
    }

    static func cell(_ image: RGBAImage, _ column: Int, _ row: Int) -> [[RGB]] { Chars.pixels(image, column, row) }

    static func lit(_ pixels: [[RGB]]) -> Bool { pixels.joined().contains { $0 != Scene.black } }

    // MARK: Tests

    @Test func lightBeforeTheWrittenIsHiddenWhereAPointWon() throws {
        let light = Self.light([(30, 40), (40, 40)])
        let image = try render([light, Self.block])
        let bare = try render([])
        let alone = try render([light])
        #expect(Self.lit(Self.cell(alone, 30, 40)), "the light draws nothing to hide")
        #expect(Self.cell(image, 30, 40) == Self.cell(bare, 30, 40), "the light in a won cell is not hidden")
        #expect(Self.cell(image, 40, 40) == Self.cell(alone, 40, 40), "the light far from the written is touched")
    }

    @Test func lightAfterTheWrittenLiesOverIt() throws {
        let light = Self.light([(30, 40), (40, 40)])
        let image = try render([Self.block, light])
        let alone = try render([light])
        #expect(Self.cell(image, 30, 40) == Self.cell(alone, 30, 40), "the light after the written is hidden")
        #expect(Self.cell(image, 40, 40) == Self.cell(alone, 40, 40))
    }

    @Test func theEdgeOfWhatHidesIsSoft() throws {
        // The edge between cells (31, 40) and (32, 40) is 128 pt from the canvas's left, pixel 1 696.
        let square = Self.square(128, Self.centre(31, 40).y)
        let image = try render([square, Self.block])
        let alone = try render([square])
        let bare = try render([])
        // From the last pixel of (31, 40) to the first right of (32, 40)'s centre, along row 40's middle.
        let y = 12 * 40 + 6
        let reds = (1695...1700).map { Int(Scene.pixel(image, $0, y).r) }
        #expect(reds.first == Int(Scene.pixel(bare, 1695, y).r), "the won cell keeps some of the light: \(reds)")
        #expect(reds.last == Int(Scene.pixel(alone, 1700, y).r), "half a cell out the light is not whole: \(reds)")
        #expect(zip(reds, reds.dropFirst()).allSatisfy { $0 <= $1 }, "the light falls toward the edge: \(reds)")
        let between = reds.dropFirst().dropLast().filter { $0 > reds.first! && $0 < reds.last! }
        #expect(Set(between).count >= 3, "the edge is not soft: \(reds)")
    }

    @Test func aLoneWrittenCellHidesLightWhollyInItsCell() throws {
        let at = Self.centre(30, 40)
        let square = Self.square(at.x, at.y)
        let image = try render([square, Self.written([(30, 40)])])
        let alone = try render([square])
        let bare = try render([])
        #expect(Self.lit(Self.cell(alone, 30, 40)))
        #expect(Self.cell(image, 30, 40) == Self.cell(bare, 30, 40), "light shows in the lone written cell")
        // Left of (29, 40)'s centre, 2.25 pt, over half a cell, from (30, 40).
        let y = 12 * 40 + 6
        let out = Scene.pixel(image, 1675, y), whole = Scene.pixel(alone, 1675, y)
        #expect(Free.isRed(whole))
        #expect(out == whole, "the light over half a cell out is hidden: \(out) against \(whole)")
    }

    @Test func grainsBeforeTheWrittenAreHiddenWhereAPointWon() throws {
        let field = GlyphParticles(
            count: GlyphCaps.grains, area: nil, velocity: [0, 0], spread: 0, life: 1000, mark: .dot, size: 63, ink: 1,
            over: false, free: .init(size: 2))
        let grains = GlyphEntry.field(name: "grains", .particles(field), when: [], follows: [])
        let cells = (20...39).flatMap { c in (30...59).map { (c, $0) } }
        let image = try render([grains, Self.written(cells)])
        let bare = try render([])
        let showing = cells.filter { Self.cell(image, $0.0, $0.1) != Self.cell(bare, $0.0, $0.1) }
        #expect(showing.isEmpty, "grains show in \(showing.count) written cells, the first \(showing.prefix(3))")
        #expect(image != bare, "no grain is drawn outside the written")
    }

    @Test func aCloudOfDotsBeforeTheWrittenIsHiddenByIt() throws {
        let image = try render([Self.dots([(30, 40), (40, 40)]), Self.block])
        let bare = try render([])
        #expect(Self.cell(image, 30, 40) == Self.cell(bare, 30, 40), "the dot in a won cell is not hidden")
        #expect(Self.lit(Self.cell(image, 40, 40)), "the dot far from the written is not drawn")
    }

    @Test func theWrittensPlaceIsTheFramesFirstShowingCloud() throws {
        let a = Self.written([(10, 20)], name: "a", when: ["asking"])
        let scene = GlyphScene(
            theme: Self.theme([a, Self.light([(30, 40)]), Self.block]), world: { WorldInputs() })
        let bare = try render([])
        let quiet = try render(scene).image
        #expect(Self.cell(quiet, 30, 40) == Self.cell(bare, 30, 40), "the light before the block is not hidden")
        let asking = try render(scene, tick: 1, signals: Scene.asking).image
        #expect(Self.lit(Self.cell(asking, 30, 40)), "the light after cloud a is hidden")
    }

    @Test func whenNoCloudInCharactersShowsNothingIsHidden() throws {
        let light = Self.light([(30, 40)])
        let scene = GlyphScene(
            theme: Self.theme([light, Self.written([(30, 40)], when: ["asking"])]), world: { WorldInputs() })
        let asking = try render(scene, signals: Scene.asking)
        #expect(asking.stats.gathers == 1)
        #expect(!Self.lit(Self.cell(asking.image, 30, 40)), "the light is not hidden while the written shows")
        let quiet = try render(scene, tick: 1)
        let alone = try render([light])
        #expect(quiet.stats.gathers == 0)
        #expect(Self.cell(quiet.image, 30, 40) == Self.cell(alone, 30, 40), "an earlier frame's written hides")
    }

    @Test func whatHidesFollowsTheCellsOfTheGridDrawn() throws {
        // At scale 2 a cell is 8 × 12 screen points, 16 × 24 pixels, the canvas at the window's right edge.
        let scene = GlyphScene(
            theme: Self.theme([Self.light([(30, 40), (40, 40)]), Self.block]), world: { WorldInputs() })
        let image = try OffscreenRender.render(
            glyphs: scene, frame: GlyphScaleTests.frame(GlyphScaleTests.double), scale: 2, renderer: renderer)
        let bare = try OffscreenRender.render(
            glyphs: GlyphScene(theme: Self.theme([]), world: { WorldInputs() }),
            frame: GlyphScaleTests.frame(GlyphScaleTests.double), scale: 2, renderer: renderer)
        func cell(_ image: RGBAImage, _ column: Int, _ row: Int) -> [RGB] {
            let x = 3840 - 16 * (60 - column), y = 24 * row
            return (0..<24).flatMap { dy in (0..<16).map { dx in Scene.pixel(image, x + dx, y + dy) } }
        }
        #expect(cell(image, 30, 40) == cell(bare, 30, 40), "the light in a won cell shows at scale 2")
        #expect(cell(image, 40, 40) != cell(bare, 40, 40), "the light far from the written is hidden at scale 2")
    }

    @Test func hiddenLightStillFeedsTheGlow() throws {
        // A dim grey-green dot two cells right of the shining point, outside the block.
        let dot = Scene.still("dot", [.put(column: 32, row: 40, mark: .dot, size: 63, ink: 2, through: 0, ground: 1)])
        func centre(emitters: Int) throws -> Int {
            let image = try render([dot, Self.dots([(30, 40)], emitters: emitters), Self.block], glow: Glow.glow())
            return Chars.brightness(Self.cell(image, 32, 40)[6][4])
        }
        let shining = try centre(emitters: 1), dim = try centre(emitters: 0)
        #expect(shining > dim, "\(shining) against \(dim)")
    }
}
