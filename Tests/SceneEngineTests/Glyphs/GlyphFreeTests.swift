import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A glyph theme's free marks, drawn as the app draws them at 2 px/pt: they lie anywhere over the cells and over their
/// marks, an added one lightens and covers nothing, they thin out toward the text as the cells do and are kept or
/// dropped by their own number, the glow lights them, and a theme or a frame without them draws none. The themes are
/// anchored top at the window's right edge, so a point (x, y) of a canvas `w` points wide lies at pixel
/// (1920 − 2 (w − x), 2 y) in a 960 pt window.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphFreeTests {
    typealias Scene = GlyphSceneTests
    typealias Glow = GlyphGlowTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    func render(
        _ scene: GlyphScene, width: Int = 960, height: Int = 600, textRight: Double = 720, tick: Int = 0,
        signals: SceneSignals = SceneSignals()
    ) throws -> RGBAImage {
        try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(width, height, textRight: textRight, tick: tick, signals: signals),
            scale: 2, renderer: renderer)
    }

    func render(_ theme: GlyphTheme, textRight: Double = 720) throws -> RGBAImage {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }), textRight: textRight)
    }

    // MARK: Themes

    /// A mark at (x, y) points from the canvas's top-left, of a canvas `width` points wide.
    static func mark(
        _ x: Double, _ y: Double, width: Double = 60, size: Double, mark: GlyphMark = .dot, ink: Int, alpha: Double = 1,
        add: Bool = false
    ) -> GlyphFreeMark {
        GlyphFreeMark(
            fromRight: width - x, y: y, size: size, mark: mark, angle: 0, ink: ink, alpha: alpha, add: add, weight: 3)
    }

    static func records(_ marks: [GlyphFreeMark]) -> Data {
        var data = Data()
        for mark in marks { mark.append(to: &data) }
        return data
    }

    /// A free still of `marks`.
    static func free(_ name: String, _ marks: [GlyphFreeMark], when: [String] = []) -> GlyphEntry {
        .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: marks.count)],
            cells: records(marks), when: when, free: true))
    }

    /// A free loop of `frames`, each its marks.
    static func freeLoop(_ name: String, _ frames: [[GlyphFreeMark]]) -> GlyphEntry {
        var first = 0
        let made = frames.map { marks in
            defer { first += marks.count }
            return GlyphFrame(first: first, shades: 0, puts: marks.count)
        }
        return .layer(GlyphLayer(
            name: name, kind: .loop, every: 1, frames: made, cells: records(frames.flatMap { $0 }), free: true))
    }

    /// Pixel (x, y) of a canvas point, its top-left at the window's top-right minus `width` points.
    static func pixel(_ x: Double, _ y: Double, width: Double = 60, window: Int = 1920) -> (x: Int, y: Int) {
        (window - Int(2 * (width - x)), Int(2 * y))
    }

    static func isRed(_ c: RGB) -> Bool { c.r > 200 && c.g < 40 && c.b < 40 }
    static func isGreen(_ c: RGB) -> Bool { c.g > 200 && c.r < 40 && c.b < 40 }

    // MARK: Tests

    @Test func aFreeMarkLiesBetweenTheCells() throws {
        // The corner columns 17 and 18 and rows 0 and 1 share: 54 pt from the canvas's left edge, 3 pt down.
        let theme = Scene.theme(stack: [Self.free("motes", [Self.mark(54, 3, size: 2, ink: 1)])])
        let image = try render(theme)
        let corner = Self.pixel(54, 3)
        // The four pixels around the corner, one in each cell.
        for (dx, dy) in [(-1, -1), (0, -1), (-1, 0), (0, 0)] {
            #expect(Self.isRed(Scene.pixel(image, corner.x + dx, corner.y + dy)), "(\(dx), \(dy))")
        }
    }

    @Test func aFreeMarkGoesOverTheCells() throws {
        // A red dot in cell (19, 0), and over its centre (58.5 pt, 1.5 pt) a green square of a cell's size.
        let theme = Scene.theme(stack: [
            Scene.still("mark", [Scene.dot(19, 0, ink: 1)]),
            Self.free("over", [Self.mark(58.5, 1.5, size: 3, mark: .square, ink: 2)]),
        ])
        let image = try render(theme)
        #expect(Self.isGreen(Scene.middle(image, cellAt: 1914, 0)))
    }

    @Test func anAddedMarkLightensWhatIsUnderItAndCoversNothing() throws {
        // A grey dot filling cell (19, 0), and over its centre a red mark added at a quarter.
        let dot = GlyphCell.put(column: 19, row: 0, mark: .dot, size: 63, ink: 1, through: 0, ground: 1)
        func theme(_ marks: [GlyphFreeMark]) -> GlyphTheme {
            Glow.theme(columns: 20, stack: [Scene.still("grey", [dot]), Self.free("over", marks)], glow: nil)
        }
        let added = Self.mark(58.5, 1.5, size: 2, ink: 3, alpha: 0.25, add: true)
        let bare = Scene.middle(try render(theme([])), cellAt: 1914, 0)
        let lit = Scene.middle(try render(theme([added])), cellAt: 1914, 0)
        #expect(bare == Glow.grey)
        #expect(lit.r > bare.r + 40)
        #expect(lit.g == bare.g && lit.b == bare.b)
    }

    @Test func freeMarksThinOutTowardTheText() throws {
        // A 1 040 pt window with the text's edge at 800 pt: the fade runs from 640 to 800 pt. A row of red dots a point
        // apart from 576 pt to 960 pt, 30 pt down, laid 464 pt (to 960 pt) from the canvas's right edge and further.
        let width = 464.0
        let dots = (0...384).map { Self.mark(Double($0), 30, width: width, size: 0.75, ink: 1) }
        let theme = Scene.theme(
            canvas: GlyphCanvas(columns: 128, rows: 20, anchor: .top), stack: [Self.free("row", dots)])
        let image = try render(GlyphScene(theme: theme, world: { WorldInputs() }), width: 1040, textRight: 800)
        func red(_ from: Int, _ to: Int) -> Int {
            (from..<to).reduce(0) { sum, x in sum + (54..<66).reduce(0) { $0 + Int(Scene.pixel(image, x, $1).r) } }
        }
        #expect(!Scene.any(image, x: 0..<1280, y: 0..<1200) { $0 != Scene.black })
        // The fade's halves, 640 to 720 pt and 720 to 800 pt, and as wide again right of it.
        let left = red(1280, 1440), right = red(1440, 1600), beyond = red(1600, 1760)
        #expect(left < right && right < beyond, "\(left), \(right), \(beyond)")
        #expect(left > 0)
    }

    @Test func aLargeFreeMarkNearTheFadeDrawsNothingLeftOfIt() throws {
        // A 1 040 pt window with the text's edge at 800 pt: the fade begins at 640 pt. A column of red dots of 32 pt, a
        // point apart, centred 8 pt right of it (392 pt from the canvas's right edge): their weight is small, so a few
        // of them are kept, and each reaches 16 pt to either side of its centre.
        let width = 464.0
        let dots = (0...600).map { Self.mark(72, Double($0), width: width, size: 32, ink: 1) }
        let theme = Scene.theme(
            canvas: GlyphCanvas(columns: 128, rows: 200, anchor: .top), stack: [Self.free("column", dots)])
        let image = try render(GlyphScene(theme: theme, world: { WorldInputs() }), width: 1040, textRight: 800)
        #expect(Scene.any(image, x: 1280..<1330, y: 0..<1200) { $0 != Scene.black })
        #expect(!Scene.any(image, x: 0..<1280, y: 0..<1200) { $0 != Scene.black })
    }

    @Test func aFrameThatClaimsMoreMarksThanItsLayerHoldsDrawsOnlyThose() throws {
        // A free still made by hand whose frame claims two marks and holds one, then a free layer shown only when
        // asking, whose green square follows it in the free marks' buffer.
        let short = GlyphEntry.layer(GlyphLayer(
            name: "short", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 2)],
            cells: Self.records([Self.mark(30, 30, size: 3, ink: 1)]), free: true))
        let later = Self.free("later", [Self.mark(45, 45, size: 3, mark: .square, ink: 2)], when: ["asking"])
        let image = try render(Scene.theme(stack: [short, later]))
        let red = Self.pixel(30, 30), green = Self.pixel(45, 45)
        #expect(Self.isRed(Scene.pixel(image, red.x, red.y)))
        #expect(Scene.pixel(image, green.x, green.y) == Scene.black)
    }

    @Test func aWindowWithoutAStripDrawsNoFreeMarks() throws {
        let dots = (0..<20).flatMap { r in (0..<20).map { Self.mark(Double($0 * 3) + 1.5, Double(r * 3) + 1.5, size: 3, ink: 1) } }
        let scene = GlyphScene(theme: Scene.theme(stack: [Self.free("all", dots)]), world: { WorldInputs() })
        let image = try render(scene, width: 600, height: 400, textRight: 600)
        #expect(image.width == 1200 && image.height == 800)
        #expect(!Scene.any(image, x: 0..<1200, y: 0..<800) { $0 != Scene.black })
        #expect(scene.stats(view: 1)?.freeDraws == 0)
    }

    @Test func aFreeMarkBesideALightIsLitByIt() throws {
        // On the glow tests' 40 × 30 canvas (120 pt wide) the lamp is at (20, 15), its centre (61.5, 46.5) pt; a grey
        // square two cells right of it, a red added dot two cells left.
        func theme(_ glow: GlyphGlow?, _ marks: [GlyphFreeMark]) -> GlyphTheme {
            Glow.theme(stack: [Glow.lamp(20, 15), Self.free("near", marks)], glow: glow)
        }
        let square = Self.mark(67.5, 46.5, width: 120, size: 2, mark: .square, ink: 1)
        let added = Self.mark(55.5, 46.5, width: 120, size: 2, ink: 3, alpha: 0.5, add: true)
        let at = Self.pixel(67.5, 46.5, width: 120), left = Self.pixel(55.5, 46.5, width: 120)
        let bare = try render(theme(nil, [square, added])), lit = try render(theme(Glow.glow(), [square, added]))
        #expect(
            Glow.brightness(Scene.pixel(lit, at.x, at.y)) > Glow.brightness(Scene.pixel(bare, at.x, at.y)) + 30)
        // The added mark's own share is the same with the glow and without: only the ground under it is lit.
        let unmarkedBare = try render(theme(nil, [square])), unmarkedLit = try render(theme(Glow.glow(), [square]))
        func share(_ marked: RGBAImage, _ unmarked: RGBAImage) -> Int {
            Int(Scene.pixel(marked, left.x, left.y).r) - Int(Scene.pixel(unmarked, left.x, left.y).r)
        }
        #expect(share(bare, unmarkedBare) > 60)
        #expect(abs(share(lit, unmarkedLit) - share(bare, unmarkedBare)) <= 1)
        #expect(Scene.pixel(unmarkedLit, left.x, left.y) != Scene.pixel(unmarkedBare, left.x, left.y))
    }

    @Test func aThemeWithoutFreeLayersMakesNoFreeDraw() throws {
        let flat = GlyphScene(theme: Scene.flat(), world: { WorldInputs() })
        _ = try render(flat)
        #expect(flat.stats(view: 1)?.freeDraws == 0)
        let asking = Self.free("motes", [Self.mark(30, 30, size: 2, ink: 1)], when: ["asking"])
        let scene = GlyphScene(theme: Scene.flat(extra: [asking]), world: { WorldInputs() })
        _ = try render(scene)
        #expect(scene.stats(view: 1)?.freeDraws == 0)
        _ = try render(scene, tick: 1, signals: Scene.asking)
        #expect(scene.stats(view: 1)?.freeDraws == 1)
    }

    @Test func aMarkThatKeepsItsPlaceIsKeptOrDroppedInEveryFrameOfItsLoop() throws {
        // A 1 040 pt window with the text's edge at 800 pt: the fade runs from 64 to 224 pt of a row laid from 464 pt
        // left of the canvas's right edge. A free
        // still of one mark comes first, so the loop's marks lie past the start of the free marks' buffer; then a loop
        // of 24 frames, each the same row of 160 red dots through the fade, so a frame's marks lie at another place in
        // the buffer each frame.
        let width = 464.0
        let row = (0..<160).map { Self.mark(64 + Double($0), 30, width: width, size: 0.75, ink: 1) }
        let theme = Scene.theme(
            canvas: GlyphCanvas(columns: 128, rows: 20, anchor: .top),
            stack: [
                Self.free("first", [Self.mark(300, 10, width: width, size: 1, ink: 2)]),
                Self.freeLoop("row", Array(repeating: row, count: 24)),
            ])
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let frames = try [0, 7, 19].map { try render(scene, width: 1040, textRight: 800, tick: $0).pixels }
        #expect(frames[0] == frames[1])
        #expect(frames[0] == frames[2])
    }
}
