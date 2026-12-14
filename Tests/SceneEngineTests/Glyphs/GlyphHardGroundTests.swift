import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A glyph theme of hard ground, drawn as the app draws it: each cell's ground is its own colour from edge to edge, at
/// every step of the scale and under the glow's light, where a soft ground flows from cell to cell. Every canvas is
/// 20 × 20 cells of 2 × 2 pt anchored top at the window's right edge, within the core's 240 pt, so the fade mixes
/// nothing into it; cell (c, r) of it has its top-left pixel at (W − s (20 − c), s r) for a window W pixels wide and a
/// cell s pixels on the screen.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphHardGroundTests {
    typealias Scene = GlyphSceneTests

    /// Ink 0 black, 1 red, 2 blue, 3 white.
    static let blue = RGB(r: 0, g: 0, b: 255), white = RGB(r: 255, g: 255, b: 255)
    static let inks = [GlyphInks.Stop(elevation: 0, side: .both, colours: [Scene.black, Scene.red, blue, white])]
    static let cell = GlyphCellSize(width: 2, height: 2), columns = 20, rows = 20

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    func render(
        _ theme: GlyphTheme, width: Int = 960, height: Int = 600, textRight: Double = 720, pixelsPerPoint: Int = 2
    ) throws -> RGBAImage {
        try OffscreenRender.render(
            glyphs: GlyphScene(theme: theme, world: { WorldInputs() }),
            frame: Scene.frame(width, height, textRight: textRight), scale: pixelsPerPoint, renderer: renderer)
    }

    // MARK: Themes

    /// A cell of no visible mark whose ground is its whole ink: a dot of size 0 in the ground's own colour.
    static func ground(_ column: Int, _ row: Int, ink: Int) -> GlyphCell {
        .put(column: column, row: row, mark: .dot, size: 0, ink: ink, through: 0, ground: 7)
    }

    static func theme(_ ground: GlyphCanvas.Ground, stack: [GlyphEntry], glow: GlyphGlow? = nil) -> GlyphTheme {
        var theme = Scene.theme(
            canvas: GlyphCanvas(columns: columns, rows: rows, anchor: .top, cell: cell, ground: ground), stops: inks,
            stack: stack)
        theme.glow = glow
        return theme
    }

    /// A red column at column 8 and a blue one beside it at column 9, the canvas's whole height.
    static func twoColumns() -> GlyphEntry {
        Scene.still("columns", (0..<rows).flatMap { [ground(8, $0, ink: 1), ground(9, $0, ink: 2)] })
    }

    /// Every cell of the canvas red or blue, as a checkerboard.
    static func checker() -> GlyphEntry {
        Scene.still("checker", (0..<rows).flatMap { r in
            (0..<columns).map { c in ground(c, r, ink: (c + r) % 2 == 0 ? 1 : 2) }
        })
    }

    // MARK: Pixels

    /// Every pixel of cell (c, r), in an image `width` pixels wide with cells `side` pixels on the screen.
    static func pixels(_ image: RGBAImage, _ column: Int, _ row: Int, side: Int = 4) -> [RGB] {
        let x = image.width - side * (columns - column), y = side * row
        return (0..<(side * side)).map { Scene.pixel(image, x + $0 % side, y + $0 / side) }
    }

    static func brightness(_ c: RGB) -> Int { Int(c.r) + Int(c.g) + Int(c.b) }

    // MARK: Tests

    @Test func aCellsGroundDoesNotReachIntoItsNeighbour() throws {
        let image = try render(Self.theme(.hard, stack: [Self.twoColumns()]))
        let red = Set((0..<Self.rows).flatMap { Self.pixels(image, 8, $0) })
        let blue = Set((0..<Self.rows).flatMap { Self.pixels(image, 9, $0) })
        #expect(red.count == 1 && blue.count == 1, "the red column's colours \(red), the blue column's \(blue)")
        #expect(red.allSatisfy(Scene.isRed), "\(red)")
        #expect(blue.allSatisfy { $0.b > 200 && $0.r < 40 && $0.g < 40 }, "\(blue)")

        // The same theme with a soft ground flows between the two: its columns hold colours that are neither.
        let soft = try render(Self.theme(.soft, stack: [Self.twoColumns()]))
        let between = Set((0..<Self.rows).flatMap { Self.pixels(soft, 8, $0) + Self.pixels(soft, 9, $0) })
        #expect(between.subtracting(red.union(blue)).count > 0, "the soft columns' colours \(between)")
    }

    /// The window of each scale (its strip and height the core's 240 × 600 pt times the scale), the screen's pixels a
    /// point, and a cell's side on the screen in pixels.
    @Test(arguments: [
        (1.0, 960, 600, 2, 4), (1.25, 1200, 750, 2, 5), (1.75, 1680, 1050, 2, 7), (1.5, 1440, 900, 1, 3),
    ])
    func aCheckerOfTwoGroundsKeepsItsTwoColoursAtEveryScale(
        _ scale: Double, _ width: Int, _ height: Int, _ pixelsPerPoint: Int, _ side: Int
    ) throws {
        let image = try render(
            Self.theme(.hard, stack: [Self.checker()]), width: width, height: height,
            textRight: Double(width) - 240 * scale, pixelsPerPoint: pixelsPerPoint)
        let colours = Set((0..<Self.rows).flatMap { r in
            (0..<Self.columns).flatMap { Self.pixels(image, $0, r, side: side) }
        })
        #expect(colours.count == 2, "scale \(scale): \(colours.count) colours inside the canvas")
        #expect(colours.contains(where: Scene.isRed), "scale \(scale): \(colours)")
    }

    @Test func theGlowLightsAHardGroundByTheCell() throws {
        // A white light at column 10, row 10, beside the blue column, that feeds the near reach and lays nothing.
        let light = GlyphCell.light(column: 10, row: 10, ink: 3, strength: 255, lays: false, feeds: .near)
        let lamp = GlyphEntry.layer(GlyphLayer(
            name: "lamp", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 1, puts: 0)],
            cells: Scene.cells([light])))
        let glow = GlyphGlow(near: .init(reach: 12, gain: 8))
        let image = try render(Self.theme(.hard, stack: [Self.twoColumns(), lamp], glow: glow))
        for column in [8, 9] {
            for row in 0..<Self.rows {
                let colours = Set(Self.pixels(image, column, row))
                #expect(colours.count == 1, "cell (\(column), \(row)) holds \(colours.count) colours: \(colours)")
            }
            let near = Self.pixels(image, column, 10)[0], far = Self.pixels(image, column, 1)[0]
            #expect(
                Self.brightness(near) > Self.brightness(far),
                "column \(column): the cell beside the light \(near), the one far from it \(far)")
        }
    }
}
