import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The crystal (Samples/crystal), a glyph scene drawn in tone: it fits its caps, its moments hold, the question and the
/// urgency show in every light, and what they draw lies in the canvas's core, the 240 × 600 pt nearest its anchor.
@Suite struct CrystalTests {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let crystal = repo.appendingPathComponent("Samples/crystal")
    /// Baked once for the suite, density 1: every test reads this one bake.
    static let baked = try! GlyphBake.theme(folder: crystal)

    @Test func theCrystalFitsItsCaps() throws {
        let file = try GlyphFile.write(Self.baked)
        let over = GlyphCaps.use(of: Self.baked, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
    }

    /// A1 and A2 at every light of the check and in clear and overcast weather, each at its signal's weakest tick, and
    /// A3, the question showing within three seconds by day and by night: the probe's day read as a grey night, so the
    /// day's flame is held to the same as the night's.
    @Test func theQuestionAndTheUrgencyShowInEveryLight() throws {
        let findings = try Shot.withRenderer { renderer in
            try GlyphCheck.stills(theme: Self.baked, rules: ["A1", "A2", "A3"], renderer: renderer)
                + GlyphCheck.soon(theme: Self.baked, renderer: renderer)
        }
        let fails = findings.filter { $0.severity == .fail }
        #expect(fails.isEmpty, "\(fails.map { "\($0.rule): \($0.detail)" })")
    }

    @Test func theCrystalsMomentsHold() throws {
        let moments = try GlyphMoments.load(folder: Self.crystal)
        #expect(!moments.isEmpty)
        for moment in moments {
            let findings = try GlyphMoments.run(moment, theme: Self.baked).filter { $0.severity == .fail }
            #expect(findings.isEmpty, "\(moment.name): \(findings.map(\.detail))")
        }
    }

    /// Every tone cell the question and the urgency lay, in every frame, lies in the canvas's right 240 pt and its
    /// lowest 600 pt, the core every window shows; and each lays at least one.
    @Test func theQuestionAndTheUrgencyAreInsideTheCore() throws {
        let theme = Self.baked
        let tone = try #require(theme.canvas.toneCell, "the crystal has no tone")
        let d = theme.density
        let width = Double(tone.width) / d, height = Double(tone.height) / d
        let canvasWidth = Double(theme.canvas.columns * theme.canvas.cell.width)
        let canvasHeight = Double(theme.canvas.rows * theme.canvas.cell.height)
        for name in ["flame-asking", "flame-urgent"] {
            let layer = try #require(theme.layers.first { $0.name == name }, "no layer \(name)")
            let count = layer.cells.count / GlyphToneCell.recordBytes
            #expect(count > 0, "\(name) draws nothing")
            let outside = (0..<count).map { GlyphToneCell.at($0, in: layer.cells) }.filter { cell in
                let left = Double(cell.column) * width, top = Double(cell.row) * height
                return left < canvasWidth - 240 || top < canvasHeight - 600
            }
            #expect(outside.isEmpty, "\(name): \(outside.count) tone cells outside the core, the first at column \(outside.first?.column ?? 0), row \(outside.first?.row ?? 0)")
        }
    }
}
