import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The pond (Themes/pond), the browser test's pond as a glyph theme: it fits its caps, its loops come round, and what
/// the question and the urgency draw lies in the canvas's core, the 240 × 600 pt nearest its anchor.
@Suite struct PondTests {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let pond = repo.appendingPathComponent("Themes/pond")
    /// Baked once for the suite: the whole pond takes a while.
    static let baked = try! GlyphBake.theme(folder: pond)

    /// A frame's cells, each as its 48 bits: a frame holds one cell a place, so the set is the frame.
    static func cells(of layer: GlyphLayer, frame index: Int) -> Set<UInt64> {
        let frame = layer.frames[index]
        return Set((0..<(frame.shades + frame.puts)).map { GlyphCell.at(frame.first + $0, in: layer.cells).raw })
    }

    @Test func thePondFitsItsCaps() throws {
        let file = try GlyphFile.write(Self.baked)
        let over = GlyphCaps.use(of: Self.baked, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
    }

    @Test func everyLoopOfThePondComesRoundWithoutAJump() {
        let loops = Self.baked.layers.filter { $0.kind == .loop }
        #expect(!loops.isEmpty)
        for loop in loops {
            let n = loop.frames.count
            guard n > 1 else { continue }
            let frames = (0..<n).map { Self.cells(of: loop, frame: $0) }
            let steps = (0..<(n - 1)).map { frames[$0].symmetricDifference(frames[$0 + 1]).count }
            let round = frames[n - 1].symmetricDifference(frames[0]).count
            #expect(round <= steps.max()!, "\(loop.name): \(round) cells change from its last frame to its first, at most \(steps.max()!) between neighbours")
        }
    }

    @Test func theQuestionAndTheUrgencyAreInsideTheCore() throws {
        let names = ["lotus-opens", "lotus-lit", "lotus-closes", "dragonfly-lands", "dragonfly", "urgent-rings"]
        let core = (columns: (Self.baked.canvas.columns - 80)...(Self.baked.canvas.columns - 1), rows: 0...199)
        for name in names {
            let layer = try #require(Self.baked.layers.first { $0.name == name }, "no layer \(name)")
            let count = layer.cells.count / GlyphCell.bytes
            #expect(count > 0, "\(name) draws nothing")
            let outside = (0..<count).map { GlyphCell.at($0, in: layer.cells) }
                .filter { !core.columns.contains($0.column) || !core.rows.contains($0.row) }
            #expect(outside.isEmpty, "\(name): \(outside.count) cells outside the core, the first at column \(outside.first?.column ?? 0), row \(outside.first?.row ?? 0)")
        }
    }

    /// A2 judges the urgency at its rings' weakest tick, where the old ring is gone and the young one shows alone; the
    /// pond failed it there in two lights until the young ring was kept strong through its first second.
    @Test func thePondsUrgencyOutweighsItsQuestionAtItsWeakestTick() throws {
        let findings = try Shot.withRenderer { try GlyphCheck.stills(theme: Self.baked, rules: ["A2"], renderer: $0) }
        #expect(!findings.contains { $0.rule == "A2" }, "\(findings.map(\.detail))")
    }
}
