import Foundation
import Testing
@testable import CozyCore

/// A theme's characters in the model and the file: their set in the head and their images in a block of their own,
/// read back at every density, refused where they do not hold together, and their shapes and covers worked out from
/// the images.
@Suite struct GlyphCharsFileTests {
    // MARK: Helpers

    /// Characters whose images are `fill(character, level, column, row)`, laid as the block holds them: level 0 of every
    /// character in order, then level 1, 2 and 3, each row-major from the top-left.
    static func chars(_ set: String, cell: GlyphCellSize, fill: (Int, Int, Int, Int) -> UInt8) -> GlyphChars {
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

    static let cell = GlyphCellSize(width: 4, height: 6)

    /// The pair of `GlyphDensityFileTests` (densities 1 and 1.5, or the ones given) in 4 × 6 cells, with `chars`, and
    /// with a still of a put of each of `letters` when there are any.
    static func themes(
        chars: GlyphChars?, letters: [Int] = [], densities: [Double] = [1, 1.5]
    ) -> [GlyphTheme] {
        GlyphDensityFileTests.pair(densities: densities).map { theme in
            var theme = theme
            theme.canvas.cell = cell
            theme.chars = chars
            if !letters.isEmpty {
                theme.stack.append(GlyphDensityFileTests.cellLayer(
                    "letters", kind: .still, frames: 1, when: [], columns: theme.columns, rows: theme.rows
                ) { _, _, _ in
                    letters.enumerated().map { .put(column: $0.offset, row: 2, mark: .char, size: $0.element, ink: 1, through: 0, ground: 0) }
                })
            }
            return theme
        }
    }

    /// Images that tell each character and level apart.
    static let abc = chars("ab~", cell: cell) { i, level, column, row in UInt8((i * 64 + level * 16 + column + row) % 256) }

    private func refusal(_ data: Data, density: Double = 1) -> String? {
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(data, density: density) }
        return error?.description
    }

    // MARK: In the file

    @Test func aThemeWithCharactersReadsBackWithItsImages() throws {
        let themes = Self.themes(chars: Self.abc, letters: [0, 1, 2])
        let file = try GlyphDensityFileTests.write(themes)
        for theme in themes {
            let read = try GlyphFile.read(file, density: theme.density)
            #expect(read.chars == Self.abc, "at \(theme.density)")
            #expect(read == theme, "at \(theme.density)")
        }
        // The file holds the characters' block once, beside the layers' blocks for both densities.
        let without = try GlyphDensityFileTests.write(Self.themes(chars: nil, letters: [0, 1, 2]))
        let blocks = GlyphDensityFileTests.Parts(file).blocks, layers = GlyphDensityFileTests.Parts(without).blocks
        #expect(blocks.count == layers.count + 1)
        #expect(blocks.last?.unpacked == Self.abc.images.count)
    }

    @Test func densitiesThatDifferInTheirCharactersAreNotWritten() throws {
        var themes = Self.themes(chars: Self.abc)
        themes[1].chars = Self.chars("ab~", cell: Self.cell) { _, _, _, _ in 1 }
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphDensityFileTests.write(themes) }
        #expect(error?.description.contains("the characters") == true, "\(error?.description ?? "written")")
    }

    @Test func theCapsCountACharactersImagesAndHowManyThereAre() throws {
        let theme = Self.themes(chars: Self.abc, densities: [1])[0]
        var bare = theme
        bare.chars = nil
        func used(_ theme: GlyphTheme, _ name: String) -> Int? {
            GlyphCaps.use(of: theme, fileBytes: 0).first { $0.name == name }?.used
        }
        #expect(used(theme, "decoded bytes") == used(bare, "decoded bytes").map { $0 + Self.abc.images.count })
        #expect(used(theme, "characters") == 3)
        #expect(used(bare, "characters") == 0)
    }

    enum Holder: CaseIterable {
        case put, step, field
    }

    /// The pair's density-1 theme with `holder` naming character `size`.
    static func holding(_ holder: Holder, size: Int, chars: GlyphChars?) -> GlyphTheme {
        var theme = themes(chars: chars, letters: holder == .put ? [size] : [], densities: [1])[0]
        switch holder {
        case .put: break
        case .step:
            theme.stack.append(.field(name: "letters", .tone(GlyphTone(from: .top, length: 40, ramp: [
                .init(at: 0, ink: 0, mark: .dot, size: 2), .init(at: 1, ink: 1, mark: .char, size: size),
            ])), when: [], follows: []))
        case .field:
            theme.stack.append(.field(name: "letters", .particles(GlyphParticles(
                count: 10, area: nil, velocity: [0, 1], spread: 0, life: 2, mark: .char, size: size, ink: 1, over: false
            )), when: [], follows: []))
        }
        return theme
    }

    @Test(arguments: Holder.allCases) func aCharacterInAThemeWithoutCharactersIsRefused(_ holder: Holder) throws {
        let line = refusal(try GlyphFile.write(Self.holding(holder, size: 0, chars: nil)))
        #expect(line?.hasPrefix("letters") == true, "\(line ?? "read")")
        #expect(line?.contains("has no chars") == true, "\(line ?? "read")")
    }

    @Test(arguments: Holder.allCases) func aCellNamingACharacterTheThemeDoesNotHaveIsRefused(_ holder: Holder) throws {
        let nine = Self.chars("abcdefghi", cell: Self.cell) { _, _, _, _ in 255 }
        // The last of them is the set's own.
        _ = try GlyphFile.read(try GlyphFile.write(Self.holding(holder, size: 8, chars: nine)))
        let line = refusal(try GlyphFile.write(Self.holding(holder, size: 9, chars: nine)))
        #expect(line?.hasPrefix("letters") == true, "\(line ?? "read")")
        #expect(line?.contains("names character 9, the theme has 9") == true, "\(line ?? "read")")
    }

    enum Misfit: CaseIterable {
        case short, long, otherCell
    }

    @Test(arguments: Misfit.allCases) func imagesThatDoNotFitTheirCellsAreRefused(_ misfit: Misfit) throws {
        var chars = Self.abc
        switch misfit {
        case .short: chars.images.removeLast()
        case .long: chars.images.append(7)
        case .otherCell: chars = Self.chars("ab~", cell: GlyphCellSize(width: 4, height: 8)) { _, _, _, _ in 9 }
        }
        let file = try GlyphDensityFileTests.write(Self.themes(chars: chars))
        for density in [1, 1.5] {
            let line = refusal(file, density: density)
            #expect(
                line?.hasPrefix("chars: the images are \(chars.images.count) bytes; 3 characters in a cell of 4 × 6 pt take ")
                    == true, "\(line ?? "read")")
        }
    }

    enum Bound: CaseIterable {
        case none, over, twice, control
    }

    @Test(arguments: Bound.allCases) func aSetOfCharactersOutsideItsBoundsIsRefused(_ bound: Bound) throws {
        let set: String
        let says: String
        switch bound {
        case .none: (set, says) = ("", "no character")
        case .over:
            set = String(String.UnicodeScalarView((0..<(GlyphCaps.chars + 1)).map { Unicode.Scalar(0x21 + $0)! }))
            says = "\(GlyphCaps.chars + 1) characters, over the \(GlyphCaps.chars)"
        case .twice: (set, says) = ("ab~b", "twice")
        case .control: (set, says) = ("a\tb", "control character")
        }
        let chars = Self.chars(set, cell: Self.cell) { _, _, _, _ in 255 }
        let line = refusal(try GlyphDensityFileTests.write(Self.themes(chars: chars)))
        #expect(line?.hasPrefix("chars:") == true, "\(line ?? "read")")
        #expect(line?.contains(says) == true, "\(line ?? "read")")
    }

    @Test(arguments: [true, false]) func aFileWhoseHeadAndBlocksDisagreeAboutCharactersIsRefused(_ hasBlock: Bool) throws {
        var parts = GlyphDensityFileTests.Parts(try GlyphDensityFileTests.write(Self.themes(chars: hasBlock ? Self.abc : nil)))
        if hasBlock { parts.head["chars"] = nil } else { parts.head["chars"] = "ab~" }
        for density in [1, 1.5] {
            let line = refusal(parts.file, density: density)
            #expect(line?.contains("chars") == true, "\(line ?? "read")")
            #expect(line?.contains("block") == true, "\(line ?? "read")")
        }
    }

    @Test func aThemeMadeFromARunTakesItsCharactersImagesBesideItsCells() throws {
        let theme = Self.themes(chars: Self.abc, letters: [2], densities: [1])[0]
        let parts = GlyphDensityFileTests.Parts(try GlyphFile.write(theme))
        let head = try JSONSerialization.data(withJSONObject: parts.head, options: [.sortedKeys])
        let cells = theme.layers.map(\.cells)
        #expect(try GlyphFile.theme(head: head, cells: cells, chars: Self.abc.images) == theme)
        #expect(throws: GlyphFileError.self) { _ = try GlyphFile.theme(head: head, cells: cells) }
    }

    // MARK: The images

    @Test func eachLevelOfACharacterIsReadFromItsOwnPlace() throws {
        let chars = Self.abc
        for i in 0..<3 {
            for level in 0..<4 {
                let side = GlyphChars.side(of: Self.cell, level: level)
                let image = [UInt8](chars.image(i, level: level, cell: Self.cell))
                #expect(image.count == side.width * side.height, "\(i) at \(level)")
                let want = (0..<side.height).flatMap { row in
                    (0..<side.width).map { UInt8((i * 64 + level * 16 + $0 + row) % 256) }
                }
                #expect(image == want, "\(i) at \(level)")
            }
        }
        // Nothing for a character, a level or a cell it does not have.
        #expect(chars.image(3, level: 0, cell: Self.cell).isEmpty)
        #expect(chars.image(0, level: 4, cell: Self.cell).isEmpty)
        #expect(chars.image(0, level: 0, cell: GlyphCellSize(width: 4, height: 8)).isEmpty)
        #expect(chars.shapes(cell: GlyphCellSize(width: 4, height: 8)).isEmpty)
        #expect(chars.covers(cell: GlyphCellSize(width: 4, height: 8)).isEmpty)
    }

    @Test func aCharactersShapeSaysWhereItsInkLies() throws {
        // 4 × 6 cells: the largest level is 32 × 48, its thirds whole rows.
        let chars = Self.chars("._^|#", cell: Self.cell) { i, level, column, row in
            let width = 4 * (8 >> level), height = 6 * (8 >> level)
            let ink = switch i {
            case 1: row < height / 3
            case 2: row >= 2 * height / 3
            case 3: column < width / 2
            case 4: true
            default: false
            }
            return ink ? 255 : 0
        }
        let shapes = chars.shapes(cell: Self.cell)
        try #require(shapes.count == 5)
        #expect(shapes[0] == [0, 0, 0, 0, 0, 0])
        #expect(shapes[1] == [1, 1, 0, 0, 0, 0])
        #expect(shapes[2] == [0, 0, 0, 0, 1, 1])
        #expect(shapes[3] == [1, 0, 1, 0, 1, 0])
        #expect(shapes[4] == [1, 1, 1, 1, 1, 1])
        let covers = chars.covers(cell: Self.cell)
        try #require(covers.count == 5)
        for (got, want) in zip(covers, [0, 1.0 / 3, 1.0 / 3, 0.5, 1]) { #expect(abs(got - want) < 1e-9, "\(covers)") }
    }

    @Test func shapesAreMeasuredAgainstTheFullestCharacterInEachBox() throws {
        // The first covers half of each box, the second a quarter.
        let chars = Self.chars(":.", cell: Self.cell) { i, _, column, row in
            (i == 0 ? (column + row) % 2 == 0 : column % 2 == 0 && row % 2 == 0) ? 255 : 0
        }
        let shapes = chars.shapes(cell: Self.cell)
        try #require(shapes.count == 2)
        #expect(shapes[0] == [1, 1, 1, 1, 1, 1])
        #expect(shapes[1] == [0.5, 0.5, 0.5, 0.5, 0.5, 0.5])
    }

    @Test func aCellWhoseHeightIsNotDivisibleByThreeSplitsItsRowsAtTheNearest() throws {
        // A 4 × 4 cell's largest level is 32 rows: its thirds are split at rows 11 and 21.
        let cell = GlyphCellSize(width: 4, height: 4)
        let chars = Self.chars("-#", cell: cell) { i, level, _, row in
            i == 1 || (level == 0 && (11...20).contains(row)) ? 255 : 0
        }
        let shapes = chars.shapes(cell: cell)
        try #require(shapes.count == 2)
        #expect(shapes[0] == [0, 0, 1, 1, 0, 0])
    }
}
