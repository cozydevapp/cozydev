import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// The toned image in the stack (R8): it stands where the first tone entry that shows this frame does; what stands
/// before it is hidden where it shows tone and seen where it shows none, and what stands after it, cells and free draws
/// alike, lies over it.
///
/// The canvas is the tone suites' (`GlyphToneTests`): 120 × 300 cells of 2 × 2 pt with a tone of 2, anchored top at
/// the window's right edge, so it begins at pixel 1440 and a tone cell is 2 × 2 pixels. A is the block of 64 × 64 tone
/// cells at tone cell (128, 128), the cells (64…95, 64…95); B is the block below it, at tone cell (128, 192). A mark is
/// a green square of full size on no ground, so a cell's other pixels are ink 0, black.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphToneStackTests {
    typealias Scene = GlyphSceneTests
    typealias Tone = GlyphToneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    /// The surfaces: black, blue.
    static let surfaces = [Tone.plain(Tone.black), Tone.plain(Tone.blueInk)]
    static let blackSurface = 0, blueSurface = 1

    /// The cells of a block of tone cells at (`column`, `row`), 64 a side: 32 cells of 2 pt a side.
    static func blockCells(column: Int = 128, row: Int = 128) -> [(column: Int, row: Int)] {
        (row / 2..<row / 2 + 32).flatMap { r in (column / 2..<column / 2 + 32).map { c in (c, r) } }
    }

    static func marks(_ name: String, rows: [Int] = [128], when: [String] = []) -> GlyphEntry {
        let list = rows.flatMap { blockCells(row: $0) }.map {
            GlyphCell.put(
                column: $0.column, row: $0.row, mark: .square, size: 63, ink: Tone.greenInk, through: 0, ground: 0)
        }
        return Scene.still(name, list, when: when)
    }

    /// A tone still of `surface` over A, or over the block at tone cell (`column`, `row`).
    static func tone(
        _ name: String, surface: Int = blackSurface, column: Int = 128, row: Int = 128,
        coverage: Int = GlyphToneCell.full, when: [String] = []
    ) -> GlyphEntry {
        Tone.toneStill(
            name, Tone.block(tone: 255, surface: surface, column: column, row: row, coverage: coverage), when: when)
    }

    /// A free dot 8 pt across in the middle of A, at (160, 160) pt of the canvas.
    static func freeDot(_ name: String) -> GlyphEntry {
        GlyphFreeTests.free(name, [
            GlyphFreeTests.mark(160, 160, width: 240, size: 8, ink: Tone.greenInk)
        ])
    }

    static func theme(_ stack: [GlyphEntry]) -> GlyphTheme { Tone.theme(stack, surfaces: surfaces) }

    func render(
        _ scene: GlyphScene, tick: Int = 0, signals: SceneSignals = SceneSignals()
    ) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        let image = try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720, tick: tick, signals: signals), scale: 2,
            renderer: renderer)
        return (image, try #require(scene.stats(view: 1)))
    }

    func render(_ theme: GlyphTheme) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }))
    }

    // MARK: Pixels

    static let a = Tone.region(left: 1440), b = Tone.region(left: 1440, row: 192)

    static func pixels(_ image: RGBAImage, _ region: (x: Range<Int>, y: Range<Int>)) -> [RGB] {
        Tone.pixels(image, x: region.x, y: region.y)
    }

    static func isGreen(_ c: RGB) -> Bool { c.g > 200 && c.r < 40 && c.b < 40 }
    static func holdsGreen(_ image: RGBAImage, _ region: (x: Range<Int>, y: Range<Int>)) -> Bool {
        pixels(image, region).contains(where: isGreen)
    }

    // MARK: Tests

    @Test func aMarkBeforeTheTonedImageIsHiddenWhereToneCoversAndSeenBesideIt() throws {
        let (image, stats) = try render(Self.theme([Self.marks("marks", rows: [128, 192]), Self.tone("tone")]))
        #expect(!Self.holdsGreen(image, Self.a))
        #expect(Self.holdsGreen(image, Self.b))
        // Every cell stands before the tone: no second marks' draw, and no texture that says before or after.
        #expect(stats.marksAfter == 0)
        #expect(!stats.afterTexture)
    }

    @Test func aMarkAfterTheTonedImageLiesOverIt() throws {
        let (image, stats) = try render(Self.theme([Self.tone("tone"), Self.marks("marks", rows: [128, 192])]))
        #expect(Self.holdsGreen(image, Self.a))
        #expect(Self.holdsGreen(image, Self.b))
        let others = Self.pixels(image, Self.a).filter { !Self.isGreen($0) && $0 != Scene.black }
        // A's pixels are the marks' and the tone's, black; a square's edge blends the two.
        #expect(others.allSatisfy { $0.r == 0 && $0.b == 0 }, "\(Set(others).prefix(4))")
        #expect(stats.marksAfter == 1)
        #expect(stats.afterTexture)
    }

    @Test func aShadeAndAFieldOfMarksAfterTheTonedImageLieOverIt() throws {
        let dots = GlyphTone(from: .top, length: 1000, ramp: [
            GlyphTone.Step(at: 0, ink: Tone.greenInk, mark: .dot, size: 63)
        ])
        let field = GlyphEntry.field(name: "dots", .tone(dots), when: [], follows: [])
        let (fielded, _) = try render(Self.theme([Self.tone("tone"), field]))
        #expect(Self.holdsGreen(fielded, Self.a))

        let shade = Scene.still(
            "shade", Self.blockCells().map { GlyphCell.shade(column: $0.column, row: $0.row, factor: 128) })
        let (shaded, _) = try render(Self.theme([Self.marks("marks"), Self.tone("tone"), shade]))
        let half = Self.pixels(shaded, Self.a).filter { $0.r == 0 && $0.b == 0 && (126...130).contains($0.g) }
        #expect(!half.isEmpty, "the shaded mark does not show over the tone")
        #expect(!Self.holdsGreen(shaded, Self.a))
    }

    @Test func aCloudInCharactersAfterTheTonedImageLiesOverItAndOneBeforeIsHidden() throws {
        // `GlyphCharCloudTests`' canvas of 60 × 100 cells of 4 × 6 pt with a tone of 2, a black still over all of it,
        // and a red point of full light gathered into cell (20, 30).
        typealias Chars = GlyphCharCloudTests
        let cloud = Chars.cloud([Chars.point(20, 30, light: 255, ink: Tone.red)])
        let still = Tone.toneStill("tone", Tone.block(tone: 255, column: 0, row: 0, side: 120, rows: 200))
        func drawn(_ stack: [GlyphEntry]) throws -> Set<RGB> {
            var theme = Chars.theme(stack)
            theme.canvas.tone = 2
            theme.surfaces = [Tone.plain(Tone.black)]
            return Set(Chars.pixels(try render(theme).image, 20, 30).joined())
        }
        #expect(try drawn([still, cloud]).contains(Scene.red))
        #expect(try drawn([cloud, still]) == [Scene.black])
    }

    @Test func aSinkingCellOverNothingShowsTheMarkBehindIt() throws {
        let (image, _) = try render(Self.theme([
            Self.marks("marks"), Self.tone("sinking", surface: Self.blueSurface, coverage: 8),
        ]))
        let list = Self.pixels(image, Self.a)
        let blue = Tone.share(list) { $0 == Tone.blue }
        #expect(abs(blue - 8.0 / 15) <= 0.05, "\(blue)")
        #expect(list.contains(where: Self.isGreen))
    }

    @Test func aFreeMarkBeforeTheTonedImageIsHiddenAndOneAfterIsNot() throws {
        let (before, _) = try render(Self.theme([Self.freeDot("dot"), Self.tone("tone")]))
        #expect(!Self.holdsGreen(before, Self.a))
        let (after, stats) = try render(Self.theme([Self.tone("tone"), Self.freeDot("dot")]))
        #expect(Self.holdsGreen(after, Self.a))
        #expect(stats.freeDraws == 1)
    }

    @Test func theTonedImageStandsWhereItsFirstShowingEntryDoes() throws {
        let theme = Self.theme([
            Self.tone("asked", column: 0, row: 0, when: ["asking"]), Self.marks("marks"), Self.tone("tone"),
        ])
        let (unasked, _) = try render(GlyphScene(theme: theme, world: { WorldInputs() }))
        #expect(!Self.holdsGreen(unasked, Self.a))
        let (asked, stats) = try render(GlyphScene(theme: theme, world: { WorldInputs() }), signals: Scene.asking)
        #expect(Self.holdsGreen(asked, Self.a))
        #expect(stats.marksAfter == 1)
    }

    @Test func whenNoToneEntryShowsNothingIsHidden() throws {
        let scene = GlyphScene(
            theme: Self.theme([Self.marks("marks"), Self.tone("tone", when: ["asking"])]), world: { WorldInputs() })
        let (asked, _) = try render(scene, tick: 0, signals: Scene.asking)
        #expect(!Self.holdsGreen(asked, Self.a))
        let (image, stats) = try render(scene, tick: 1)
        #expect(Self.holdsGreen(image, Self.a))
        #expect(stats.tonePasses == 0)
    }

    @Test func aLiftedLayerOverTheFortiethSurfaceKeepsItsStep() throws {
        // As `GlyphToneTests.aLiftOfStepFourIsSoft`, the still under the lift in surface 39 of 40, black to white and
        // smooth; every other surface is red, as surface 7, which its low five bits name. The lift of step 4 is read
        // soft between its two cells, so the row between their centres rises through greys.
        let still = Tone.toneStill("still", Tone.block(tone: 64, surface: 39, column: 152, row: 152, side: 24))
        let lift = Tone.toneStill(
            "lift",
            [
                GlyphToneCell(column: 40, row: 40, tone: 0, surface: 0),
                GlyphToneCell(column: 41, row: 40, tone: 128, surface: 0),
            ], step: 4, lift: true)
        var surfaces = [GlyphSurface](repeating: Tone.plain(Tone.red), count: 40)
        surfaces[39] = Tone.blackAndWhite(dither: 0)
        let (image, _) = try render(Tone.theme([still, lift], surfaces: surfaces))
        let between = Array(Tone.greys(image)[4...12])
        #expect(Tone.rises(between), "\(between)")
        #expect(Set(between).count >= 4, "\(between)")
        let row = Tone.stepRow.x.map { Scene.pixel(image, $0, Tone.stepRow.y) }
        #expect(row.allSatisfy { $0.r == $0.g && $0.g == $0.b }, "\(row.prefix(4))")
    }
}
