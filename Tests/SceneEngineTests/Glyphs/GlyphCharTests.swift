import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A cell of mark `char` drawn from the theme's character images, as the app draws it: the file's image and nothing
/// else, each of its four levels as the file has it, the level nearest the cell's pixels at every step of the scale and
/// on both screens, kept to its own cell, from a put, a particle and a tone's step alike, the same in a density made
/// later, and nothing bound or drawn for a theme without characters or with characters that do not fit. Every canvas
/// is 60 × 100 cells of 4 × 6 pt (the core's 240 × 600 pt) anchored top at the window's right edge, so at scale s
/// on a screen of p pixels a point cell (c, r) has its top-left pixel at (W − 4sp (60 − c), 6sp r) for a window W
/// pixels wide.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphCharTests {
    typealias Scene = GlyphSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// The theme drawn at `scale` in a window of the core times the scale, the text at its strip's edge, on a screen of
    /// `pixelsPerPoint`.
    func render(_ theme: GlyphTheme, scale: Double = 1, pixelsPerPoint: Int = 2, tick: Int = 0) throws -> (
        image: RGBAImage, stats: GlyphFrameStats?
    ) {
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let width = Int((960 * scale).rounded()), height = Int((600 * scale).rounded())
        let image = try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(width, height, textRight: Double(width) - 240 * scale, tick: tick),
            scale: pixelsPerPoint, renderer: renderer)
        return (image, scene.stats(view: 1))
    }

    // MARK: Themes

    static let cell = GlyphCellSize(width: 4, height: 6), columns = 60, rows = 100

    /// Characters whose images are `fill(character, level, column, row)`, laid as the block holds them: level 0 of
    /// every character in order, then level 1, 2 and 3, each row-major from the top-left. (`GlyphCharsFileTests`'
    /// helper.)
    static func chars(_ set: String, cell: GlyphCellSize = cell, fill: (Int, Int, Int, Int) -> UInt8) -> GlyphChars {
        let count = set.unicodeScalars.count
        var images = Data()
        for level in 0..<4 {
            let width = cell.width * (8 >> level), height = cell.height * (8 >> level)
            for i in 0..<count {
                for row in 0..<height {
                    for column in 0..<width { images.append(fill(i, level, column, row)) }
                }
            }
        }
        return GlyphChars(set: set, images: images)
    }

    /// Ink 0 black, 1 red, 2 green.
    static func theme(
        _ stack: [GlyphEntry], chars: GlyphChars?, ground: GlyphCanvas.Ground = .soft, densities: [Double] = [1]
    ) -> GlyphTheme {
        var theme = Scene.theme(
            canvas: GlyphCanvas(
                columns: columns, rows: rows, anchor: .top, cell: cell, densities: densities, ground: ground),
            stack: stack)
        theme.chars = chars
        return theme
    }

    /// A put of character `index` in red, on a ground of `ground` sevenths of it.
    static func letter(_ column: Int, _ row: Int, _ index: Int, ground: Int = 0) -> GlyphCell {
        .put(column: column, row: row, mark: .char, size: index, ink: 1, through: 0, ground: ground)
    }

    // MARK: Pixels

    /// Cell (c, r)'s top-left pixel and its sides in pixels, at `scale` on a screen of `p` pixels a point.
    static func box(_ column: Int, _ row: Int, scale: Double = 1, p: Int = 2) -> (x: Int, y: Int, w: Int, h: Int) {
        let w = Int((4 * scale * Double(p)).rounded()), h = Int((6 * scale * Double(p)).rounded())
        let width = Int((960 * scale).rounded()) * p
        return (width - w * (columns - column), h * row, w, h)
    }

    /// The cell's pixels, row by row.
    static func pixels(_ image: RGBAImage, _ b: (x: Int, y: Int, w: Int, h: Int)) -> [[RGB]] {
        (0..<b.h).map { y in (0..<b.w).map { x in Scene.pixel(image, b.x + x, b.y + y) } }
    }

    static let red = RGB(r: 255, g: 0, b: 0), black = RGB(r: 0, g: 0, b: 0)

    // MARK: Tests

    @Test func aCharacterIsDrawnFromTheFilesImage() throws {
        // A is full in every level and B empty: no font draws an A as a full block.
        let set = Self.chars("AB") { i, _, _, _ in i == 0 ? 255 : 0 }
        let drawn = try render(Self.theme(
            [Scene.still("letters", [Self.letter(30, 20, 0, ground: 2), Self.letter(34, 20, 1, ground: 2)])],
            chars: set)).image
        // The same cells with no mark: each one's ground alone.
        let bare = try render(Self.theme(
            [Scene.still("grounds", [30, 34].map {
                .put(column: $0, row: 20, mark: .none, size: 0, ink: 1, through: 0, ground: 2)
            })],
            chars: set)).image
        let a = Self.pixels(drawn, Self.box(30, 20)).joined()
        #expect(a.allSatisfy { $0 == Self.red }, "A's cell holds \(Set(a))")
        let b = Self.pixels(drawn, Self.box(34, 20)), ground = Self.pixels(bare, Self.box(34, 20))
        #expect(b == ground, "B's cell is not its ground alone: \(Set(b.joined())) against \(Set(ground.joined()))")
    }

    @Test func theTexturesLevelsAreTheFilesLevels() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let set = Self.chars("abc") { i, level, column, row in
            UInt8((i * 71 + level * 37 + column * 3 + row * 5) % 256)
        }
        let texture = try #require(GlyphCharAtlas.texture(of: set, cell: Self.cell, device: device), "no texture made")
        #expect(texture.arrayLength == 3 && texture.mipmapLevelCount == 4)
        for i in 0..<3 {
            for level in 0..<4 {
                let side = GlyphChars.side(of: Self.cell, level: level)
                var read = [UInt8](repeating: 0, count: side.width * side.height)
                read.withUnsafeMutableBytes {
                    texture.getBytes(
                        $0.baseAddress!, bytesPerRow: side.width, bytesPerImage: side.width * side.height,
                        from: MTLRegionMake2D(0, 0, side.width, side.height), mipmapLevel: level, slice: i)
                }
                #expect(Data(read) == set.image(i, level: level, cell: Self.cell), "character \(i), level \(level)")
            }
        }
    }

    @Test func atAScaleThatIsALevelsOwnTheScreenShowsThatLevelsPixels() throws {
        // Level 1 (4×) full in its top half, level 2 (2×) in its left half, level 3 (1×) in its bottom half; level 0
        // empty.
        let set = Self.chars("x") { _, level, column, row in
            let side = GlyphChars.side(of: Self.cell, level: level)
            switch level {
            case 1: return row < side.height / 2 ? 255 : 0
            case 2: return column < side.width / 2 ? 255 : 0
            case 3: return row >= side.height / 2 ? 255 : 0
            default: return 0
            }
        }
        let theme = Self.theme([Scene.still("letter", [Self.letter(50, 20, 0)])], chars: set)
        // Which pixels of the cell are ink, as a function of column and row of its pixels.
        let cases: [(scale: Double, p: Int, ink: (Int, Int, Int, Int) -> Bool)] = [
            (1, 2, { x, _, w, _ in x < w / 2 }),
            (2, 2, { _, y, _, h in y < h / 2 }),
            (1, 1, { _, y, _, h in y >= h / 2 }),
        ]
        for c in cases {
            let image = try render(theme, scale: c.scale, pixelsPerPoint: c.p).image
            let b = Self.box(50, 20, scale: c.scale, p: c.p)
            let got = Self.pixels(image, b)
            var wrong: [(Int, Int, RGB)] = []
            for y in 0..<b.h {
                for x in 0..<b.w where got[y][x] != (c.ink(x, y, b.w, b.h) ? Self.red : Self.black) {
                    wrong.append((x, y, got[y][x]))
                }
            }
            #expect(
                wrong.isEmpty,
                "scale \(c.scale) on \(c.p) px/pt: \(wrong.count) pixels wrong, the first \(wrong.prefix(4))")
        }
    }

    @Test func aCharacterKeepsToItsCellAtEveryScale() throws {
        // Character 0: its left quarter of columns full in every level. Character 1: in every level one full row,
        // the fourth sixth of its rows.
        let set = Self.chars("|-") { i, level, column, row in
            let side = GlyphChars.side(of: Self.cell, level: level)
            if i == 0 { return column < side.width / 4 ? 255 : 0 }
            return row >= side.height / 2 && row < side.height * 2 / 3 ? 255 : 0
        }
        let places = [(column: 30, row: 20), (column: 50, row: 40)]
        let theme = Self.theme(
            [Scene.still("letters", [Self.letter(30, 20, 0), Self.letter(50, 40, 1)])], chars: set)
        for p in [2, 1] {
            let floor = GlyphFit.floor(cell: Self.cell, density: 1, pixelsPerPoint: Double(p))
            let step = GlyphFit.step(cell: Self.cell, density: 1, pixelsPerPoint: Double(p))
            for scale in stride(from: floor, through: 2 + 1e-9, by: step) {
                let image = try render(theme, scale: scale, pixelsPerPoint: p).image
                let at = "scale \(scale) on \(p) px/pt"
                let bar = Self.box(30, 20, scale: scale, p: p), rule = Self.box(50, 40, scale: scale, p: p)
                let barPixels = Self.pixels(image, bar)
                #expect(barPixels.contains { $0[0].r > 0 }, "\(at): no ink in the bar's leftmost column")
                #expect(
                    barPixels.allSatisfy { $0[(bar.w / 2)...].allSatisfy { $0 == Self.black } },
                    "\(at): ink in the bar's right half")
                #expect(Self.pixels(image, rule).joined().contains { $0.r > 0 }, "\(at): the rule is gone")
                for place in places {
                    for (dc, dr) in [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)] {
                        let n = Self.box(place.column + dc, place.row + dr, scale: scale, p: p)
                        let off = Self.pixels(image, n).joined().filter { $0 != Self.black }
                        #expect(off.isEmpty, "\(at): the neighbour (\(dc), \(dr)) of \(place) holds \(Set(off))")
                    }
                }
            }
        }
    }

    @Test func aParticleAndATonesStepCanBeCharacters() throws {
        let set = Self.chars("._") { i, _, _, _ in i == 1 ? 255 : 0 }
        let field = GlyphParticles(
            count: 12, area: .init(column: 10, row: 10, columns: 40, rows: 80), velocity: [0, 4], spread: 0, life: 1000,
            mark: .char, size: 1, ink: 1, over: false)
        let tick = 30
        let drawn = try render(
            Self.theme([.field(name: "rain", .particles(field), when: [], follows: [])], chars: set), tick: tick).image
        let grid = GlyphGrid(
            width: 960, height: 600, textRight: 720,
            canvas: GlyphCanvas(columns: Self.columns, rows: Self.rows, anchor: .top, cell: Self.cell),
            fit: GlyphFit(desired: 1, cell: Self.cell))
        var places: [UInt32] = []
        GlyphFields.particles(field, count: 12, speed: 1, salt: 0, tick: tick, grid: grid, into: &places)
        #expect(!places.isEmpty, "no particle on the grid")
        for place in places {
            let column = Int(place & 0xffff), row = Int(place >> 16)
            let x = Int(((grid.left + Double(column) * grid.cellWidth) * 2).rounded())
            let y = Int(((grid.top + Double(row) * grid.cellHeight) * 2).rounded())
            let cell = Self.pixels(drawn, (x, y, 8, 12)).joined()
            #expect(cell.allSatisfy { $0 == Self.red }, "the particle's cell (\(column), \(row)) holds \(Set(cell))")
        }

        let tone = GlyphTone(from: .top, length: 30, ramp: [.init(at: 0, ink: 1, mark: .char, size: 1)])
        let toned = try render(
            Self.theme([.field(name: "tone", .tone(tone), when: [], follows: [])], chars: set)).image
        for (column, row) in [(0, 0), (59, 0), (30, 50), (0, 99), (59, 99)] {
            let cell = Self.pixels(toned, Self.box(column, row)).joined()
            #expect(cell.allSatisfy { $0 == Self.red }, "the tone's cell (\(column), \(row)) holds \(Set(cell))")
        }
    }

    @Test func aDenserDensityDrawsTheSameLetters() throws {
        // A pattern that differs in every level, in the cell at the canvas's top-right on a hard ground of three
        // sevenths of its ink; density 1.5 is read and made after the scene, as a window grows into it.
        let set = Self.chars("#") { _, level, column, row in UInt8((level * 61 + column * 29 + row * 47) % 256) }
        @Sendable func make(_ d: Double) -> GlyphTheme {
            let columns = Int(Double(Self.columns) * d)
            var theme = Self.theme(
                [Scene.still("letter", [Self.letter(columns - 1, 0, 0, ground: 3)])], chars: set, ground: .hard,
                densities: [1, 1.5])
            theme.density = d
            return theme
        }
        let one = try render(make(1)).image
        let reader = GlyphDensityTests.Reader(make: make)
        let scene = GlyphScene(theme: make(1), world: { WorldInputs() }, denser: { try reader.read($0) })
        let frame = Scene.frame(1440, 900, textRight: 1080)
        _ = try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
        scene.densities.settle()
        let dense = try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
        #expect(scene.stats(view: 1)?.density == 1.5 && scene.stats(view: 1)?.scale == 1.5)
        let a = Self.pixels(one, (1920 - 8, 0, 8, 12)), b = Self.pixels(dense, (2880 - 8, 0, 8, 12))
        #expect(a == b, "density 1.5's cell \(b) is not density 1's \(a)")
        #expect(Set(a.joined()).count > 2, "the pattern is not drawn: \(Set(a.joined()))")
    }

    @Test func aThemeWithoutCharactersBindsNoCharacterTexture() throws {
        let lens = GlyphCell.put(
            column: 19, row: 0, mark: .lens, size: GlyphMark.lensSize(angle: 0, weight: 2), ink: 1, through: 0,
            ground: 0)
        let plain = try render(Scene.flat()).stats
        let rich = try render(Scene.theme(stack: [Scene.still("lens", [lens])])).stats
        #expect(plain?.characters == false && plain?.richMarks == false)
        #expect(rich?.characters == false && rich?.richMarks == true)
        let set = Self.chars("o") { _, _, _, _ in 255 }
        let lettered = try render(Self.theme([Scene.still("letter", [Self.letter(50, 20, 0)])], chars: set)).stats
        #expect(lettered?.characters == true)
    }

    @Test func aHandMadeThemeWhoseCharactersDoNotFitIsDrawnWithoutThem() throws {
        // Both characters full, so a character drawn from anywhere shows.
        let two = Self.chars("ab") { _, _, _, _ in 255 }
        var short = two
        short.images.removeLast()
        let models: [(String, GlyphChars?, Int)] = [
            ("a char put with no characters", nil, 0),
            ("character 63 in a set of two", two, 63),
            ("images a byte short", short, 0),
        ]
        for (name, chars, index) in models {
            let drawn = try render(Self.theme(
                [Scene.still("letter", [Self.letter(50, 20, index, ground: 2)])], chars: chars)).image
            let bare = try render(Self.theme(
                [Scene.still("ground", [
                    .put(column: 50, row: 20, mark: .none, size: 0, ink: 1, through: 0, ground: 2),
                ])],
                chars: chars)).image
            #expect(
                Self.pixels(drawn, Self.box(50, 20)) == Self.pixels(bare, Self.box(50, 20)),
                "\(name): the cell is not its ground alone")
        }
    }
}
