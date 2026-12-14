import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A theme's characters drawn from the tool's font. The one suite that leans on the real font, and only on where a
/// letter's ink lies: CoreText's pixels belong to the macOS that drew them, so nothing here compares bytes kept in the
/// repository.
@Suite struct GlyphCharDrawTests {
    static let small = GlyphCellSize(width: 4, height: 6)
    static let wide = GlyphCellSize(width: 6, height: 8)

    static func drawn(_ set: String, cell: GlyphCellSize) throws -> GlyphChars {
        GlyphChars(set: set, images: try GlyphCharDraw.images(of: set, cell: cell))
    }

    /// A level's mean coverage of one character, 0…1.
    static func cover(_ chars: GlyphChars, _ index: Int, level: Int, cell: GlyphCellSize) -> Double {
        let image = chars.image(index, level: level, cell: cell)
        return image.isEmpty ? 0 : Double(image.reduce(0) { $0 + Int($1) }) / (255 * Double(image.count))
    }

    @Test func aLettersImageHasItsInkWhereTheLetterDoes() throws {
        let cell = Self.small
        let chars = try Self.drawn(" .|_#'", cell: cell)
        let shapes = chars.shapes(cell: cell), covers = chars.covers(cell: cell)
        try #require(shapes.count == 6 && covers.count == 6)

        for level in 0..<GlyphChars.levels {
            #expect(chars.image(0, level: level, cell: cell).allSatisfy { $0 == 0 }, "the space has ink at level \(level)")
        }
        let underscore = shapes[3]
        #expect(underscore[0...3].allSatisfy { $0 == 0 }, "\"_\" has ink in its top four boxes: \(underscore)")
        #expect(underscore[4...5].contains { $0 > 0 }, "\"_\" has no ink in its bottom two boxes: \(underscore)")
        let quote = shapes[5]
        #expect(quote[0...1].contains { $0 > 0 }, "\"'\" has no ink in its top two boxes: \(quote)")
        #expect(quote[4...5].allSatisfy { $0 == 0 }, "\"'\" has ink in its bottom two boxes: \(quote)")

        let bar = chars.image(2, level: 0, cell: cell)
        let side = GlyphChars.side(of: cell, level: 0)
        func column(_ x: Int) -> Int { (0..<side.height).reduce(0) { $0 + Int(bar[$1 * side.width + x]) } }
        #expect(column(side.width / 2 - 1) + column(side.width / 2) > 0, "\"|\" has no ink in the middle columns")
        #expect(column(0) == 0, "\"|\" has ink in the leftmost column")
        #expect(column(side.width - 1) == 0, "\"|\" has ink in the rightmost column")

        #expect(covers[4] > covers[1], "\"#\" covers \(covers[4]), \".\" \(covers[1])")
    }

    @Test func theLevelsShowTheSameLetter() throws {
        for cell in [Self.small, Self.wide] {
            let chars = try Self.drawn("#A", cell: cell)
            for index in 0..<2 {
                let largest = Self.cover(chars, index, level: 0, cell: cell)
                #expect(largest > 0)
                for level in 1..<GlyphChars.levels {
                    let mine = Self.cover(chars, index, level: level, cell: cell)
                    #expect(
                        abs(mine - largest) <= largest / 4,
                        "character \(index) in \(cell.width) × \(cell.height): level \(level) covers \(mine), level 0 \(largest)")
                }
            }
        }
    }

    @Test(arguments: ["漢", "😀"])
    func aCharacterTheFontDoesNotHaveIsRefused(_ missing: String) {
        do {
            _ = try GlyphCharDraw.images(of: " " + missing, cell: Self.small)
            Issue.record("\(missing) was drawn")
        } catch BakeError.glyphs(let line) {
            #expect(line.contains(missing), "the refusal does not name \(missing): \(line)")
        } catch {
            Issue.record("another error: \(error)")
        }
    }

    @Test func theStandardCharactersCanAllBeDrawn() throws {
        let cell = Self.small
        let images = try GlyphCharDraw.images(of: GlyphCharDraw.standard, cell: cell)
        #expect(images.count == GlyphChars.bytes(count: GlyphCaps.chars, cell: cell))
        let covers = GlyphChars(set: GlyphCharDraw.standard, images: images).covers(cell: cell)
        let empty = zip(GlyphCharDraw.standard.unicodeScalars, covers).filter { $0.1 == 0 }.map { $0.0 }
        #expect(empty == [" "], "the characters without ink: \(empty)")
    }
}
