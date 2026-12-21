import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// A theme's characters at the bake (R5, R11, R15): the source asks for them with `chars`, the bake draws their images
/// and runs it again with what they are, and a put, a tone's step and a grid particles field may be one. The fixture
/// `letters` (Fixtures/glyphs/letters: 4 × 6 pt cells, densities 1 and 1.5, `chars: " .|_#A'"`), and small sources
/// written here. The images are made by hand wherever what they look like matters, never by the font.
@Suite struct GlyphCharBakeTests {
    static let letters = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/letters")
    static let set = " .|_#A'"
    static let cell = GlyphCellSize(width: 4, height: 6)

    /// Images of `set`'s characters in `cell` whose pixels are `fill(character, level, column, row)`, laid as the block
    /// holds them: level 0 of every character in order, then level 1, 2 and 3, each row-major from the top-left.
    /// (This target's copy of the helper.)
    static func images(_ set: String, cell: GlyphCellSize, fill: (Int, Int, Int, Int) -> UInt8) -> Data {
        let count = set.unicodeScalars.count
        var images = Data()
        for level in 0..<GlyphChars.levels {
            let side = GlyphChars.side(of: cell, level: level)
            for i in 0..<count {
                for row in 0..<side.height {
                    for column in 0..<side.width { images.append(fill(i, level, column, row)) }
                }
            }
        }
        return images
    }

    /// Images of every character full at every level.
    static func full(_ set: String, _ cell: GlyphCellSize) -> Data { images(set, cell: cell) { _, _, _, _ in 255 } }

    /// A glyph theme of 4 × 6 pt cells whose `cozy.glyphs` gets `chars` (JavaScript, or nothing) and whose `body` runs
    /// after its inks; `white` is an ink.
    static func source(chars: String?, body: String) -> String {
        """
        function generate() {
          const g = cozy.glyphs({
            name: "t", title: "T", author: "cozydev", version: "1.0.0", license: "MIT",
            canvas: {columns: 40, rows: 100, anchor: "bottom", cell: [4, 6]},\(chars.map { " chars: \($0)," } ?? "")
          });
          g.rim([[-6, 0], [15, 0.9]]);
          g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
          g.ink("#000000");
          const white = g.ink("#ffffff");
          \(body)
          g.still("ask", (f) => f.put(0, 0, {mark: "dot", ink: white})).when("asking");
          g.still("hot", (f) => f.put(1, 0, {mark: "dot", ink: white})).when("urgent");
          return g.doc();
        }
        """
    }

    static func folder(chars: String?, body: String) throws -> ThemeFolder {
        try ThemeFolder(
            manifest: #"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#,
            files: ["t.js": source(chars: chars, body: body)])
    }

    /// A layer's cells in its first frame, in order: every theme here has one tile.
    static func cells(_ name: String, in theme: GlyphTheme) throws -> [GlyphCell] {
        let layer = try #require(theme.layers.first { $0.name == name })
        let frame = layer.frames[0]
        return (frame.first..<(frame.first + frame.shades + frame.puts)).map { GlyphCell.at($0, in: layer.cells) }
    }

    @Test func aBakedThemeHoldsItsCharactersAndReadsBackAtEveryDensity() throws {
        let out = try ThemeFolder(manifest: "{}", files: [:])
        let report = try GlyphBake.bake(
            folder: Self.letters, out: out.url.appendingPathComponent("letters.scene.bin"), draw: Self.full)
        let data = try Data(contentsOf: URL(fileURLWithPath: report.outputPath))
        for density in [1, 1.5] {
            let theme = try GlyphFile.read(data, density: density)
            let chars = try #require(theme.chars, "density \(density) has no characters")
            #expect(chars.set == Self.set)
            #expect(chars.images.count == GlyphChars.bytes(count: 7, cell: Self.cell))
            // The still puts character i at column 2 + i: its cell names i.
            let cells = try Self.cells("letters", in: theme)
            #expect(cells.count == 7)
            for cell in cells {
                #expect(cell.mark == .char && cell.size == cell.column - 2, "density \(density): \(cell)")
            }
        }
    }

    @Test func aSourceIsToldItsCharactersShapes() throws {
        // "A" (index 5) is full in the top third of its largest level and empty below; every other character is empty.
        let topThird = Int((Double(GlyphChars.side(of: Self.cell, level: 0).height) / 3 + 0.5).rounded(.down))
        let images = Self.images(Self.set, cell: Self.cell) { i, level, _, row in
            i == 5 && level == 0 && row < topThird ? 255 : 0
        }
        // Ink 1 + the shape's boxes read as bits (box k full adds 2^k), and ink 100 + the cover in hundredths.
        let folder = try Self.folder(chars: #"" .|_#A'""#, body: """
            for (let k = 2; k < 200; k++) g.ink("#" + k.toString(16).padStart(6, "0"));
            const shape = g.chars.shape("A"), cover = g.chars.cover("A");
            g.still("told", (f) => {
              f.put(0, 50, {mark: "dot", ink: 2 + shape.reduce((sum, v, k) => sum + Math.round(v) * (1 << k), 0)});
              f.put(1, 50, {mark: "dot", ink: 100 + Math.round(cover * 100)});
            });
            """)
        let theme = try GlyphBake.theme(folder: folder.url, draw: { _, _ in images })
        let told = try Self.cells("told", in: theme).sorted { $0.column < $1.column }
        // The top two boxes full (1 + 2), the four below empty; a third of the cell covered.
        #expect(told.map(\.ink) == [2 + 3, 100 + 33])
    }

    @Test(arguments: [
        (#"" .|_#A'""#, #"{mark: "char", char: "Z", ink: white}"#, #"which are " .|_#A'""#),
        (#"" .|_#A'""#, #"{mark: "char", char: "AB", ink: white}"#, #"which are " .|_#A'""#),
        (#"" .|_#A'""#, #"{mark: "char", char: "😀", ink: white}"#, #"which are " .|_#A'""#),
        (#"" .|_#A'""#, #"{mark: "char", char: "A", size: 0.5, ink: white}"#, "a character has no size"),
        (nil, #"{mark: "char", char: "A", ink: white}"#, "give the theme's characters as chars in cozy.glyphs"),
    ])
    func aPutThatIsNotOneOfTheThemesCharactersIsRefusedWithALine(chars: String?, put: String, says: String) throws {
        let folder = try Self.folder(chars: chars, body: #"g.still("words", (f) => f.put(3, 50, \#(put)));"#)
        do {
            _ = try GlyphBake.theme(folder: folder.url, draw: Self.full)
            Issue.record("\(put) was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains("\"words\"") && line.contains("put"), "\(line)")
            #expect(line.contains(says), "\(line)")
        }
    }

    @Test func aCharacterOutsideTheBasicPlaneIsOneCharacterOfTheSet() throws {
        // "😀" is two UTF-16 units in JavaScript and one code point in the set.
        let folder = try Self.folder(chars: #""a😀""#, body: #"g.still("words", (f) => f.put(3, 50, {mark: "char", char: "😀", ink: white}));"#)
        let theme = try GlyphBake.theme(folder: folder.url, draw: Self.full)
        #expect(theme.chars?.set == "a😀" && theme.chars?.count == 2)
        let cells = try Self.cells("words", in: theme)
        #expect(cells.map(\.mark) == [.char] && cells.map(\.size) == [1])
    }

    @Test(arguments: [
        (#""a\uD800""#, "half of a pair"),
        (#""abca""#, "twice"),
        (#""a\u0001""#, "control character"),
        (
            #"Array.from({length: \#(GlyphCaps.chars + 1)}, (_, k) => String.fromCodePoint(0x100 + k)).join("")"#,
            "\(GlyphCaps.chars + 1) characters"
        ),
    ])
    func charsPastTheirBoundsAreRefusedByCozyGlyphs(chars: String, says: String) throws {
        let folder = try Self.folder(chars: chars, body: "")
        var drawn = 0
        do {
            _ = try GlyphBake.theme(folder: folder.url, draw: { set, cell in
                drawn += 1
                return Self.full(set, cell)
            })
            Issue.record("chars \(chars) was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains("cozy.glyphs") && line.contains(says), "\(line)")
        }
        #expect(drawn == 0)
    }

    @Test func theStandardCharactersAreGivenToAThemeThatAsksForThem() throws {
        let folder = try Self.folder(chars: "true", body: "")
        let theme = try GlyphBake.theme(folder: folder.url, draw: Self.full)
        #expect(theme.chars?.set == GlyphCharDraw.standard)
    }

    @Test func aThemeThatAsksForOtherCharactersInItsSecondRunIsRefused() throws {
        let folder = try Self.folder(chars: #"globalThis.COZY_GLYPH_CHARS === undefined ? "ab" : "abc""#, body: "")
        var drawn = 0
        do {
            _ = try GlyphBake.theme(folder: folder.url, draw: { set, cell in
                drawn += 1
                return Self.full(set, cell)
            })
            Issue.record("a theme that asked twice was baked")
        } catch BakeError.glyphs(let line) {
            #expect(line.contains("asked") && line.contains("again"), "\(line)")
        }
        #expect(drawn == 1)
    }

    @Test(arguments: [
        (
            #"{set: Array.from({length: \#(GlyphCaps.chars + 1)}, (_, k) => String.fromCodePoint(0x100 + k)).join(""), cell: [4, 6]}"#,
            "\(GlyphCaps.chars + 1) characters"
        ),
        (#"{set: 5, cell: [4, 6]}"#, "set"),
        (
            "{set: \"ab\", cell: [\(GlyphCaps.cellSide.lowerBound - 1), \(GlyphCaps.cellSide.lowerBound - 1)]}",
            "\(GlyphCaps.cellSide.lowerBound) to \(GlyphCaps.cellSide.upperBound) pt"
        ),
        (
            "{set: \"ab\", cell: [\(GlyphCaps.cellSide.upperBound + 1), \(GlyphCaps.cellSide.upperBound + 1)]}",
            "\(GlyphCaps.cellSide.lowerBound) to \(GlyphCaps.cellSide.upperBound) pt"
        ),
    ])
    func anAskTheBakeDidNotMakeIsHeldToItsBounds(ask: String, says: String) throws {
        let folder = try ThemeFolder(
            manifest: #"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#,
            files: ["t.js": "function generate() { throw new Error(\"COZY_WANTS_CHARS \" + JSON.stringify(\(ask))); }"])
        var drawn = 0
        do {
            _ = try GlyphBake.theme(folder: folder.url, draw: { set, cell in
                drawn += 1
                return Self.full(set, cell)
            })
            Issue.record("\(ask) was drawn")
        } catch BakeError.glyphs(let line) {
            #expect(line.contains(says), "\(line)")
        }
        #expect(drawn == 0)
    }

    @Test func aShotOfAThemeWithCharactersDrawsThem() throws {
        // As `GlyphShot` bakes a theme for a picture: the ticks it shows, the density its window wants.
        let theme = try GlyphBake.theme(folder: Self.letters, loopTicks: 0...0, wanted: 1)
        #expect(theme.chars?.set == Self.set)
        #expect(theme.chars?.images.count == GlyphChars.bytes(count: 7, cell: Self.cell))
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func aShotAtOnePixelAPointShowsTheSmallestLevel() throws {
        // Every character full in its 1× level alone, empty in the larger three.
        let images = Self.images(Self.set, cell: Self.cell) { _, level, _, _ in level == GlyphChars.levels - 1 ? 255 : 0 }
        let renderer = try SceneRenderer.make()
        for pixels in [1, 2] {
            var options = try ShotOptions.parse(["--size", "960x600"])
            options.pixels = pixels
            let (window, wanted) = GlyphShot.window(options, forms: [.strip])
            let theme = try GlyphBake.theme(
                folder: Self.letters, loopTicks: GlyphShot.tick(of: window.seconds)...GlyphShot.tick(of: window.seconds),
                wanted: wanted, draw: { _, _ in images })
            let image = try GlyphShot.shot(theme: theme, options: window, signalsAt: 0, renderer: renderer).image
            #expect(image.width == 960 * pixels)
            // The centre of "A"'s cell (index 5), in the image's pixels, as the scene lays the grid.
            let a = try #require(try Self.cells("letters", in: theme).first { $0.size == 5 })
            let grid = GlyphShot.grid(theme: theme, options: window, scale: pixels)
            let k = Double(pixels) * grid.fit.scale
            let x = Int(((grid.left + (Double(grid.canvasColumn + a.column) + 0.5) * grid.cellWidth) * k).rounded(.down))
            let y = Int(((grid.top + (Double(grid.canvasRow + a.row) + 0.5) * grid.cellHeight) * k).rounded(.down))
            let i = 4 * (y * image.width + x)
            let white = image.pixels[i..<(i + 3)].allSatisfy { $0 > 200 }
            #expect(white == (pixels == 1), "at \(pixels) px a point the letter's cell is \(Array(image.pixels[i..<(i + 3)]))")
        }
    }
}
