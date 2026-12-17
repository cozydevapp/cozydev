import Foundation
import Testing
@testable import CozyCore

/// The stored preview: a copy of a baked glyph theme in the state folder, kept, refused and taken away; what lies at
/// its name and is no glyph theme is no preview.
@Suite struct PreviewModeTests {
    /// A fresh state folder and, beside it, a baked glyph theme and a format-1 doc.
    struct Bench {
        let root: URL
        var state: URL { root.appendingPathComponent("state", isDirectory: true) }
        var baked: URL { root.appendingPathComponent("pond.scene.bin") }
        var formatOneDoc: URL { root.appendingPathComponent("minimal.scene.json") }

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("preview-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
            try GlyphFile.write(GlyphAddTests.theme()).write(to: baked)
            try FileManager.default.copyItem(
                at: Bundle.module.resourceURL!.appendingPathComponent("minimal.scene.json"), to: formatOneDoc)
        }

        func cleanUp() { try? FileManager.default.removeItem(at: root) }
    }

    @Test func aKeptPreviewOutlivesTheBakedFileItCameFrom() throws {
        let bench = try Bench()
        defer { bench.cleanUp() }
        let bytes = try Data(contentsOf: bench.baked)
        try PreviewMode.keep(bench.baked, directory: bench.state)
        try FileManager.default.removeItem(at: bench.baked)
        let kept = try #require(PreviewMode.file(directory: bench.state))
        #expect(try Data(contentsOf: kept) == bytes)
    }

    @Test func aFileThatIsNoGlyphThemeIsRefusedAndTheOldPreviewKept() throws {
        let bench = try Bench()
        defer { bench.cleanUp() }
        try PreviewMode.keep(bench.baked, directory: bench.state)
        let before = try Data(contentsOf: try #require(PreviewMode.file(directory: bench.state)))
        #expect(throws: (any Error).self) { try PreviewMode.keep(bench.formatOneDoc, directory: bench.state) }
        #expect(try Data(contentsOf: try #require(PreviewMode.file(directory: bench.state))) == before)
    }

    @Test func aBakeWithOneBrokenDensityIsRefusedAndTheOldPreviewKept() throws {
        // Its density 1 reads; its 1.5, which a Retina screen draws, does not.
        let bench = try Bench()
        defer { bench.cleanUp() }
        try PreviewMode.keep(bench.baked, directory: bench.state)
        let before = try Data(contentsOf: try #require(PreviewMode.file(directory: bench.state)))
        var parts = GlyphDensityFileTests.Parts(try GlyphDensityFileTests.write(GlyphDensityFileTests.pair()))
        for i in [1, 3, 5] {
            parts.blocks[i].packed = Data((0..<parts.blocks[i].packed.count).map { UInt8(truncatingIfNeeded: $0 &* 151 &+ 7) })
        }
        let broken = bench.root.appendingPathComponent("broken.scene.bin")
        try parts.file.write(to: broken)
        #expect(throws: (any Error).self) { try PreviewMode.keep(broken, directory: bench.state) }
        #expect(try Data(contentsOf: try #require(PreviewMode.file(directory: bench.state))) == before)
    }

    @Test func whatLiesAtThePreviewsNameAndIsNoGlyphThemeIsNoPreview() throws {
        let bench = try Bench()
        defer { bench.cleanUp() }
        let named = bench.state.appendingPathComponent(PreviewMode.fileName)
        try Data("{}".utf8).write(to: named)
        #expect(PreviewMode.file(directory: bench.state) == nil)
        try FileManager.default.removeItem(at: named)
        try FileManager.default.createSymbolicLink(at: named, withDestinationURL: bench.baked)
        #expect(PreviewMode.file(directory: bench.state) == nil)
    }

    @Test func afterOffThereIsNoPreview() throws {
        let bench = try Bench()
        defer { bench.cleanUp() }
        try PreviewMode.keep(bench.baked, directory: bench.state)
        try PreviewMode.clear(directory: bench.state)
        #expect(PreviewMode.file(directory: bench.state) == nil)
        // Off twice is still off.
        try PreviewMode.clear(directory: bench.state)
    }
}
