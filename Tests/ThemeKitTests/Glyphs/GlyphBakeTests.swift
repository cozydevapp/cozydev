import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A glyph theme written against cozy.glyphs, baked to format 2: the fixture `tiny` (Fixtures/glyphs/tiny).
@Suite struct GlyphBakeTests {
    static let tiny = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/tiny")
    static let baked = try! GlyphBake.theme(folder: tiny)

    static func layer(_ name: String, in theme: GlyphTheme) throws -> GlyphLayer {
        try #require(theme.layers.first { $0.name == name })
    }

    /// The bytes of frame `index`'s cells.
    static func cells(of layer: GlyphLayer, frame index: Int) -> Data {
        let frame = layer.frames[index]
        let start = layer.cells.startIndex + frame.first * GlyphCell.bytes
        return layer.cells[start..<(start + frame.cells * GlyphCell.bytes)]
    }

    @Test func theSameSourceBakesToTheSameBytes() throws {
        let one = try ThemeFolder(manifest: "{}", files: [:])
        let two = try ThemeFolder(manifest: "{}", files: [:])
        let first = try GlyphBake.bake(folder: Self.tiny, out: one.url.appendingPathComponent("tiny.scene.bin"))
        let second = try GlyphBake.bake(folder: Self.tiny, out: two.url.appendingPathComponent("tiny.scene.bin"))
        let a = try Data(contentsOf: URL(fileURLWithPath: first.outputPath))
        let b = try Data(contentsOf: URL(fileURLWithPath: second.outputPath))
        #expect(!a.isEmpty)
        #expect(a == b)
    }

    @Test func aBakedThemeKeepsItsLayersInTheOrderTheyWereDeclared() {
        #expect(Self.baked.stack.map(\.name) == ["pad", "fish", "opens", "lit", "hot"])
    }

    @Test func aFrameBakedAloneEqualsTheSameFrameInTheWholeBake() throws {
        let alone = try GlyphBake.theme(folder: Self.tiny, loopTicks: 7...7)
        let whole = try Self.layer("fish", in: Self.baked)
        let fish = try Self.layer("fish", in: alone)
        #expect(fish.frames.count == whole.frames.count)
        #expect(Self.cells(of: whole, frame: 7).count > 0)
        #expect(Self.cells(of: fish, frame: 7) == Self.cells(of: whole, frame: 7))
        #expect(fish.frames[8].cells == 0)
    }

    @Test func aThemeWithoutAQuestionIsNotBaked() throws {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
        let without = lines.filter { !$0.hasPrefix("  g.still(\"lit\"") }
        #expect(without.count == lines.count - 1)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: ["tiny.js": without.joined(separator: "\n")])
        let out = try ThemeFolder(manifest: "{}", files: [:])
        do {
            _ = try GlyphBake.bake(folder: folder.url, out: out.url.appendingPathComponent("tiny.scene.bin"))
            Issue.record("a theme without a question was baked")
        } catch BakeError.glyphs(let line) {
            #expect(line.contains("asking"))
        }
        #expect(!FileManager.default.fileExists(atPath: out.url.appendingPathComponent("tiny.scene.bin").path))
    }

    @Test func aPutOutsideTheCanvasIsLeftOut() throws {
        let fish = try Self.layer("fish", in: Self.baked)
        try #require(fish.frames[21].cells == 3)
        let columns = Set((0..<3).map { GlyphCell.at(fish.frames[21].first + $0, in: fish.cells).column })
        #expect(columns == [19])
        #expect(fish.frames[22].cells == 0)
    }
}
