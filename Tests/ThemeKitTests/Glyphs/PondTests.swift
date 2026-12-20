import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// The pond (Themes/pond), the browser test's pond as a glyph theme: it fits its caps, its loops come round, and what
/// the question and the urgency draw lies in the canvas's core, the 240 × 600 pt nearest its anchor.
@Suite struct PondTests {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let pond = repo.appendingPathComponent("Themes/pond")
    /// Baked once for the suite, in its strip form: the whole pond takes a while.
    static let baked = try! GlyphBake.theme(folder: pond, form: .strip)
    /// The pond's density 1.5, baked only for the ticks its pictures here show (R12): the first 120, which hold a whole
    /// round of the dragonfly at rest and of the urgency's rings, where A1 and A2 look for the signals' weakest tick.
    static let dense = Result { try GlyphBake.theme(folder: pond, loopTicks: 0...119, wanted: 1.5, form: .strip) }

    /// The 1.5, which the pond must list for these tests to mean anything.
    static func denser() throws -> GlyphTheme {
        let theme = try dense.get()
        try #require(theme.density == 1.5, "the pond is baked at \(theme.density) when 1.5 is wanted")
        return theme
    }

    /// The box of a layer's frame in the theme's points from the canvas's top left, or nil when the frame is empty.
    static func box(of layer: GlyphLayer, frame: Int, in theme: GlyphTheme)
        -> (left: Double, top: Double, right: Double, bottom: Double)?
    {
        let d = theme.density, canvas = theme.canvas
        let width = Double(canvas.cell.width) / d, height = Double(canvas.cell.height) / d
        let placed = GlyphCheck.placed(
            layer, frame: frame, columns: canvas.columns(at: d), rows: canvas.rows(at: d))
        guard !placed.isEmpty else { return nil }
        let columns = placed.map(\.column), rows = placed.map(\.row)
        return (
            Double(columns.min()!) * width, Double(rows.min()!) * height,
            Double(columns.max()! + 1) * width, Double(rows.max()! + 1) * height
        )
    }

    /// A frame's cells, each as its 48 bits: a frame holds one cell a place, so the set is the frame.
    static func cells(of layer: GlyphLayer, frame index: Int) -> Set<UInt64> {
        let frame = layer.frames[index]
        return Set((0..<(frame.shades + frame.puts)).map { GlyphCell.at(frame.first + $0, in: layer.cells).raw })
    }

    /// The pond moves by the clock everywhere (its loops and its water), so it never rests (R8): its moving frame's
    /// revision is the tick, in the strip form in a terminal's window and in the screen form over a whole screen.
    @Test func thePondIsDrawnEveryTick() {
        for (theme, textRight) in [(Self.baked, 720.0 as Double?), (PondScreenTests.screen, nil)] {
            let scene = GlyphScene(theme: theme, world: { WorldInputs() })
            let revisions = (0...47).map { tick in
                scene.revision(layer: 0, frame: SceneFrame(
                    width: 960, height: 600, time: Double(tick) / 24, date: Date(timeIntervalSince1970: 1_797_073_200),
                    still: false, light: false, view: 1, textRight: textRight, inStrip: textRight != nil))
            }
            #expect(revisions == (0...47).map { $0 }, "\(theme.canvas.form): \(revisions)")
        }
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

    /// The 1.5 is the same pond drawn in finer cells: every still, and the first frame of every loop and clip, covers
    /// the same box in the theme's points as in density 1, to within one of density 1's cells on each side, and a
    /// layer draws something in both or in neither.
    @Test func thePondsThingsStandOnTheSamePlacesInBothDensities() throws {
        let dense = try Self.denser()
        let reach = Double(Self.baked.canvas.cell.width)
        for layer in Self.baked.layers where layer.cloud == nil && !layer.free && !layer.frames.isEmpty {
            let other = try #require(dense.layers.first { $0.name == layer.name }, "no layer \(layer.name) in the 1.5")
            let one = Self.box(of: layer, frame: 0, in: Self.baked), more = Self.box(of: other, frame: 0, in: dense)
            #expect((one == nil) == (more == nil), "\(layer.name): empty in one density and not in the other")
            guard let one, let more else { continue }
            let apart = [
                abs(one.left - more.left), abs(one.top - more.top), abs(one.right - more.right),
                abs(one.bottom - more.bottom),
            ]
            #expect(apart.allSatisfy { $0 <= reach }, "\(layer.name): density 1's box \(one), the 1.5's \(more)")
        }
    }

    /// What shows the question and the urgency grows with the pond: in the 1.5's own window, at the ticks where they
    /// show least, they change as much of the core as A1 and A2 ask.
    @Test func thePondsQuestionGrowsWithIt() throws {
        let dense = try Self.denser()
        let findings = try Shot.withRenderer { try GlyphCheck.stills(theme: dense, rules: ["A1", "A2"], renderer: $0) }
        let fails = findings.filter { $0.severity == .fail }
        #expect(fails.isEmpty, "\(fails.map { "\($0.rule): \($0.detail)" })")
    }

    /// The 1.5's loops and clips draw within the cells a frame may hold in that density: each layer's largest frame,
    /// summed over them, as the reader counts it.
    @Test func thePondsDenserDensityFitsItsFramesCaps() throws {
        let dense = try Self.denser()
        let moving = dense.layers.filter { $0.cloud == nil && ($0.free || $0.kind == .loop || $0.kind == .clip) }
        let most = moving.map { layer in (name: layer.name, cells: layer.frames.map(\.cells).max() ?? 0) }
        let sum = most.reduce(0) { $0 + $1.cells }
        #expect(sum > 0)
        #expect(sum <= GlyphCaps.cellsAFrame(at: 1.5), "\(sum) cells a frame: \(most)")
    }
}
