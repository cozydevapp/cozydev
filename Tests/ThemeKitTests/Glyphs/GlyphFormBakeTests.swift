import CozyCore
import CryptoKit
import Foundation
import Testing
@testable import ThemeKit

/// A glyph theme's source says its forms, the strip's canvas and the screen's, and the bake runs it once a form and
/// density into one file: the bench `Samples/forms` (both forms, densities 1 and 1.5 in each), and small sources
/// written here.
@Suite struct GlyphFormBakeTests {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let bench = repo.appendingPathComponent("Samples/forms")
    static let capsOne = repo.appendingPathComponent("Samples/caps-1")

    /// Bakes `folder` to a file in a fresh folder of its own and gives the file's bytes, or the error that stopped it.
    static func baked(_ folder: URL, forms: [GlyphForm]? = nil) -> Result<Data, Error> {
        Result {
            let out = try ThemeFolder(manifest: "{}", files: [:])
            let report = try GlyphBake.bake(
                folder: folder, out: out.url.appendingPathComponent("t.scene.bin"), forms: forms)
            return try Data(contentsOf: URL(fileURLWithPath: report.outputPath))
        }
    }

    /// What an error says, as the tool prints it, or nil for none.
    static func said(_ result: Result<Data, Error>) -> String? {
        guard case .failure(let error) = result else { return nil }
        switch error {
        case BakeError.glyphs(let line): return line
        case BakeError.script(.exception(let line)): return line
        default: return String(describing: error)
        }
    }

    /// A theme of `forms` (the JavaScript of cozy.glyphs's canvas and screen keys) whose `body` runs between its inks
    /// and its question; `white` is an ink, and `asks` is the question's still (left out for a form that answers none).
    static func source(forms: String, body: String, asks: String = "true") -> String {
        """
        function generate() {
          const g = cozy.glyphs({
            name: "t", title: "T", author: "cozydev", version: "1.0.0", license: "MIT", \(forms),
          });
          g.rim([[-6, 0], [15, 0.9]]);
          g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
          g.ink("#000000");
          const white = g.ink("#ffffff");
          \(body)
          if (\(asks)) g.still("ask", (f) => f.put(0, 0, {mark: "dot", ink: white})).when("asking");
          g.still("hot", (f) => f.put(1, 0, {mark: "dot", ink: white})).when("urgent");
          return g.doc();
        }
        """
    }

    static func folder(forms: String, body: String, asks: String = "true") throws -> ThemeFolder {
        try ThemeFolder(
            manifest: #"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#,
            files: ["t.js": source(forms: forms, body: body, asks: asks)])
    }

    static let strip = #"canvas: {columns: 128, rows: 400, anchor: "top"}"#
    static let screen = #"screen: {columns: 576, rows: 376, focus: [0.5, 0.45]}"#

    /// A grid particles field of `count` rain over the whole scene.
    static func rain(_ count: Int) -> String {
        """
        g.particles({name: "rain", count: \(count), area: "scene", velocity: [0, 8], spread: 1, life: 3, mark: "dash",
          ink: white});
        """
    }

    @Test func aSourceOfTwoFormsBakesToOneFileHoldingBoth() throws {
        let data = Self.baked(Self.bench)
        #expect(Self.said(data) == nil)
        let file = (try? data.get()) ?? Data()
        #expect((try? GlyphFile.forms(of: file)) == [.strip, .screen])
        for form in [GlyphForm.strip, .screen] {
            let part = try? GlyphFile.part(file, form: form)
            #expect(part.flatMap { try? GlyphFile.densities(of: $0) } == [1, 1.5], "\(form)")
            #expect(part.flatMap { try? GlyphFile.read($0, density: 1.5).canvas.form } == form, "\(form)")
        }
    }

    @Test func theSameSourceGivesTheSameBytesTwice() throws {
        let first = try? Self.baked(Self.bench).get(), second = try? Self.baked(Self.bench).get()
        #expect(first != nil)
        #expect(first == second)
    }

    @Test func aFormLeftOutOfTheBakeIsLeftOutOfTheFile() throws {
        let data = Self.baked(Self.bench, forms: [.screen])
        #expect(Self.said(data) == nil)
        #expect((try? data.get()).flatMap { try? GlyphFile.forms(of: $0) } == [.screen])
    }

    /// Pinned from `main` at b764c75: `scripts/theme bake Samples/caps-1` there wrote these bytes.
    @Test func aSourceWithoutAScreenBakesToTheBytesItDidBefore() throws {
        let data = try Self.baked(Self.capsOne).get()
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #expect(digest == "7a87d778efdc249c10684046f3c1ac5ce808495fdc0ef740f5df721cd88948c6")
    }

    @Test(arguments: [
        ("a free layer", #"g.freeStill("marks", (f) => f.mark(10, 10, {mark: "dot", size: 4, ink: white}));"#),
        ("a tone layer", #"g.toneStill("mist", {}, (f) => {});"#),
        ("a cloud", #"g.cloud("points", {}, (c) => {});"#),
        ("free grains", #"g.particles({name: "motes", count: 40, area: "scene", velocity: [0, -1], spread: 1, life: 4, mark: "dot", ink: white, free: {size: 2}});"#),
    ])
    func aScreenFormWithAFreeLayerIsRefusedByTheBuilder(what: String, body: String) throws {
        let folder = try Self.folder(forms: Self.screen, body: body)
        let line = Self.said(Self.baked(folder.url))
        #expect(line?.contains("a screen form holds cell layers, fields and particles") == true, "\(what): \(line ?? "baked")")
    }

    @Test func aScreenCanvasWithAToneIsRefusedByTheBuilder() throws {
        let folder = try Self.folder(forms: #"screen: {columns: 576, rows: 376, focus: [0.5, 0.45], tone: 1}"#, body: "")
        let line = Self.said(Self.baked(folder.url))
        #expect(line?.contains("a screen form holds cell layers, fields and particles") == true, "\(line ?? "baked")")
    }

    @Test func aFormThatDoesNotAnswerTheQuestionIsRefused() throws {
        let folder = try Self.folder(forms: Self.strip + ", " + Self.screen, body: "", asks: #"g.form === "strip""#)
        let line = Self.said(Self.baked(folder.url))
        #expect(line?.contains("screen form") == true, "\(line ?? "baked")")
        #expect(line?.contains("asking") == true, "\(line ?? "baked")")
    }

    @Test func aScreenFormMayHoldMoreRainThanAStripAndIsStillHeldToItsArea() throws {
        let screen = try Self.folder(forms: Self.screen, body: Self.rain(1_000))
        #expect(Self.said(Self.baked(screen.url)) == nil)
        let strip = try Self.folder(forms: Self.strip, body: Self.rain(1_000))
        #expect(Self.said(Self.baked(strip.url))?.contains("512") == true)
        let over = try Self.folder(forms: Self.screen, body: Self.rain(1_700))
        let line = Self.said(Self.baked(over.url))
        #expect(line?.contains("1692") == true, "\(line ?? "baked")")
    }

    @Test func theHeapARunMaySpendIsBoundedHoweverLargeTheCanvas() {
        #expect(JSBudget.glyphs.scaled(by: 96).heapBytes <= 6_000_000_000)
        // Below the ceiling the budget grows with the area, and the stack stays as it is.
        let base = JSBudget.glyphs, dense = base.scaled(by: 2.25)
        #expect(dense.interruptTicks > base.interruptTicks && dense.heapBytes > base.heapBytes)
        #expect(dense.seconds > base.seconds && dense.bytes > base.bytes)
        #expect(dense.stackBytes == base.stackBytes)
    }
}
