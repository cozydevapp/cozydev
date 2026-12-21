import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The pond's screen form, the still cove over a whole screen: the same pond as the strip's, larger, answering the
/// question in step with it, and showing the question in every view the desktop gives it.
@Suite struct PondScreenTests {
    /// The screen form in density 1, baked only for the ticks its pictures here show: the first 120, which hold a whole
    /// round of the dragonfly at rest and of the urgency's rings, where A1 and A2 look for the signals' weakest tick.
    static let screen = try! GlyphBake.theme(folder: PondTests.pond, loopTicks: 0...119, form: .screen)
    /// The screen form in density 1.5, baked for the same ticks.
    static let dense = try! GlyphBake.theme(folder: PondTests.pond, loopTicks: 0...119, wanted: 1.5, form: .screen)

    /// The theme's layer of that name.
    static func layer(_ name: String, in theme: GlyphTheme) throws -> GlyphLayer {
        try #require(theme.layers.first { $0.name == name }, "no layer \(name)")
    }

    /// The ticks a clip plays, its frames by the ticks each holds.
    static func ticks(of name: String, in theme: GlyphTheme) throws -> Int {
        let clip = try layer(name, in: theme)
        return clip.frames.count * clip.every
    }

    /// The canvas's width and height in the theme's points.
    static func width(of theme: GlyphTheme) -> Double { Double(theme.canvas.columns * theme.canvas.cell.width) }
    static func height(of theme: GlyphTheme) -> Double { Double(theme.canvas.rows * theme.canvas.cell.height) }

    /// The rain's drops and the area in square points it is born over, the whole canvas when it names none.
    static func rain(in theme: GlyphTheme) throws -> (drops: Double, squarePoints: Double) {
        let found = theme.stack.compactMap { entry -> GlyphParticles? in
            if case .field(let name, .particles(let particles), _, _) = entry, name == "rain" { particles } else { nil }
        }
        let rain = try #require(found.first, "no rain")
        let cell = theme.canvas.cell
        let columns = rain.area?.columns ?? theme.canvas.columns, rows = rain.area?.rows ?? theme.canvas.rows
        return (Double(rain.count), Double(columns * cell.width) * Double(rows * cell.height))
    }

    /// The pond's small event, the screen form's own clip.
    static let event = "pair"

    /// A layer's frames.
    static func frames(of layer: GlyphLayer) -> Int { layer.frames.count }

    /// A frame's cells' centres in the theme's points, over the whole canvas.
    static func points(of layer: GlyphLayer, frame: Int, in theme: GlyphTheme) -> [(x: Double, y: Double)] {
        let cell = theme.canvas.cell
        return GlyphCheck.placed(layer, frame: frame, columns: theme.canvas.columns, rows: theme.canvas.rows).map {
            ((Double($0.column) + 0.5) * Double(cell.width), (Double($0.row) + 0.5) * Double(cell.height))
        }
    }

    /// Whether a point lies within `within` points of the canvas's edge, where a thing comes in from out of sight.
    static func isNearAnEdge(_ p: (x: Double, y: Double), of theme: GlyphTheme, within: Double) -> Bool {
        p.x <= within || p.y <= within || p.x >= width(of: theme) - within || p.y >= height(of: theme) - within
    }

    /// The cells a pad's leaf or the willow covers: the still pads' puts (their shadows on the water are left out,
    /// since what lies under them shows) and every put of each frame of the willow the bake holds.
    static let cover: Set<Int> = {
        var out = Set<Int>()
        let theme = screen, columns = theme.canvas.columns, rows = theme.canvas.rows
        for layer in theme.layers where layer.name == "pads" || layer.name == "willow" {
            for frame in layer.frames.indices {
                for placed in GlyphCheck.placed(layer, frame: frame, columns: columns, rows: rows) where !placed.cell.isShade {
                    out.insert(placed.row * columns + placed.column)
                }
            }
        }
        return out
    }()

    /// Whether a point of `theme`, the screen bake, lies under a pad's leaf or the willow.
    static func isCovered(_ p: (x: Double, y: Double), in theme: GlyphTheme) -> Bool {
        let cell = theme.canvas.cell
        return cover.contains(Int(p.y) / cell.height * theme.canvas.columns + Int(p.x) / cell.width)
    }

    /// How many of the 3-pt blocks of the whole window differ at a second between two of the theme's moments, run on
    /// the screen bake.
    static func blocksThatDiffer(asking: String, calm: String, atSecond second: Double) throws -> Int {
        let tick = Int(second * 24)
        return try Shot.withRenderer { renderer in
            var cores: [[SIMD3<Float>]] = []
            for name in [calm, asking] {
                let moment = try GlyphMoments.find(name, folder: PondTests.pond)
                let run = try GlyphMomentRun(moment: moment, theme: Self.screen, forms: [.strip, .screen])
                let image = try run.frames([tick], renderer: renderer)[0]
                let whole = try GlyphCheck.measured(theme: Self.screen, options: run.options, tick: tick)
                cores.append(GlyphCheck.coreCells(image, core: whole))
            }
            return GlyphCheck.difference(cores[0], cores[1]).cells
        }
    }

    /// The lotus stands on the focus, so every crop keeps the question in view. The first frame of its opening is the
    /// lotus's petals alone, before any halo.
    @Test func thePondsFocusIsItsLotus() throws {
        let theme = Self.screen, focus = try #require(theme.canvas.focus)
        let box = try #require(PondTests.box(of: try Self.layer("lotus-opens", in: theme), frame: 0, in: theme))
        let x = focus.x * Self.width(of: theme), y = focus.y * Self.height(of: theme)
        #expect(abs((box.left + box.right) / 2 - x) <= 6 && abs((box.top + box.bottom) / 2 - y) <= 6)
    }

    /// The same pond, larger: the dragonfly at rest is as large in points on the screen as in the strip, to a cell.
    @Test func thePondsDragonflyIsTheStripsSizeOnTheScreen() throws {
        let wide = try #require(PondTests.box(of: try Self.layer("dragonfly", in: Self.screen), frame: 0, in: Self.screen))
        let strip = try #require(
            PondTests.box(of: try Self.layer("dragonfly", in: PondTests.baked), frame: 0, in: PondTests.baked))
        #expect(abs((wide.right - wide.left) - (strip.right - strip.left)) <= 3)
        #expect(abs((wide.bottom - wide.top) - (strip.bottom - strip.top)) <= 3)
    }

    /// The same answer to the question: the lit lotus with its halo covers as much of the water in points on the screen
    /// as in the strip, to a cell, so its light reaches as far.
    @Test func thePondsLitLotusIsTheStripsSizeOnTheScreen() throws {
        let wide = try #require(PondTests.box(of: try Self.layer("lotus-lit", in: Self.screen), frame: 0, in: Self.screen))
        let strip = try #require(
            PondTests.box(of: try Self.layer("lotus-lit", in: PondTests.baked), frame: 0, in: PondTests.baked))
        #expect(abs((wide.right - wide.left) - (strip.right - strip.left)) <= 3, "the screen's \(wide), the strip's \(strip)")
        #expect(abs((wide.bottom - wide.top) - (strip.bottom - strip.top)) <= 3, "the screen's \(wide), the strip's \(strip)")
    }

    /// Both forms show at once when a terminal stands over the background: they answer over the same ticks, through
    /// the same clips.
    @Test func theTwoFormsAnswerTheQuestionInStep() throws {
        for clip in ["lotus-opens", "lotus-closes", "dragonfly-lands"] {
            #expect(try Self.ticks(of: clip, in: Self.screen) == Self.ticks(of: clip, in: PondTests.baked), "\(clip)")
        }
        for name in ["lotus-lit", "dragonfly"] {
            let wide = try Self.layer(name, in: Self.screen), strip = try Self.layer(name, in: PondTests.baked)
            #expect(wide.enter == strip.enter && wide.exit == strip.exit && wide.when == strip.when, "\(name)")
        }
    }

    /// The rain is born over the whole canvas and is as dense in points as the strip's, to half a drop.
    @Test func rainIsAsDenseOverThePondsScreenAsOverItsStrip() throws {
        let wide = try Self.rain(in: Self.screen), strip = try Self.rain(in: PondTests.baked)
        #expect(wide.squarePoints == Self.width(of: Self.screen) * Self.height(of: Self.screen))
        #expect(abs(wide.drops - strip.drops * wide.squarePoints / strip.squarePoints) <= 0.5)
    }

    /// The 1.5 is the same pond in finer cells: every still, and the first frame of every loop and clip, covers the same
    /// box in points as in density 1, to one of density 1's cells, and a layer draws in both or in neither.
    @Test func thePondsScreenFormStandsOnTheSamePlacesInBothDensities() throws {
        let one = Self.screen, dense = Self.dense
        try #require(dense.density == 1.5, "the screen form is baked at \(dense.density) when 1.5 is wanted")
        let reach = Double(one.canvas.cell.width)
        for layer in one.layers where layer.cloud == nil && !layer.free && !layer.frames.isEmpty {
            let other = try #require(dense.layers.first { $0.name == layer.name }, "no layer \(layer.name) in the 1.5")
            let a = PondTests.box(of: layer, frame: 0, in: one), b = PondTests.box(of: other, frame: 0, in: dense)
            #expect((a == nil) == (b == nil), "\(layer.name): empty in one density and not in the other")
            guard let a, let b else { continue }
            let apart = [abs(a.left - b.left), abs(a.top - b.top), abs(a.right - b.right), abs(a.bottom - b.bottom)]
            #expect(apart.allSatisfy { $0 <= reach }, "\(layer.name): density 1's box \(a), the 1.5's \(b)")
        }
    }

    /// The question moves A1's blocks, the urgency outweighs it and the question lies clear of the desktop's things over
    /// the whole 1 512 × 982 screen; and the question still moves its blocks in the corner, the smallest crop, and at
    /// 3 440 × 1 440, which is drawn from the 1.5. A lotus low on the canvas fails it on the urgency, over the whole
    /// screen and in the corner, and one under the icons' column on A5; the halo's reach is
    /// `thePondsLitLotusIsTheStripsSizeOnTheScreen`'s to guard, since the corner's lit petals clear A1 without it.
    @Test func thePondsQuestionShowsOnTheWholeScreenInTheCornerAndOnTheWidestScreen() throws {
        let themes = [Self.screen, Self.dense]
        let whole = try GlyphCheck.screen(themes: themes, rules: ["A1", "A2", "A5"], inTerminal: false)
        #expect(whole.filter { $0.severity != .info }.isEmpty, "\(whole.map(\.detail))")
        #expect(whole.contains { $0.rule == "A1" && $0.severity == .info })
        try Shot.withRenderer { renderer in
            for size in [(420, 280), (3440, 1440)] {
                let view = GlyphCheck.View(width: size.0, height: size.1, textRight: nil)
                let found = try GlyphCheck.stills(
                    theme: GlyphCheck.shown(themes, in: view), rules: ["A1"], view: view, renderer: renderer)
                #expect(found.isEmpty, "\(view.told): \(found.map(\.detail))")
            }
        }
        #expect(GlyphCheck.shown(themes, in: GlyphCheck.View(width: 3440, height: 1440, textRight: nil)).density == 1.5)
    }

    /// The event comes in over an edge or from under the pads or the willow and leaves so: nothing of it appears or
    /// vanishes in open water, and no cell of it shows farther than 24 pt from where it was a frame before.
    @Test func thePondsEventComesAndGoesWithoutAppearingInOpenWater() throws {
        let theme = Self.screen, clip = try Self.layer(Self.event, in: theme)
        let drawn = (0..<Self.frames(of: clip)).filter { !Self.points(of: clip, frame: $0, in: theme).isEmpty }
        try #require(drawn.count * 2 >= Self.frames(of: clip), "the clip draws in fewer than half its frames")
        // A frame left empty inside the clip is the event blinking out in the open: the drawn frames run unbroken.
        #expect(drawn.last! - drawn.first! + 1 == drawn.count, "an empty frame inside the clip")
        for frame in [drawn.first!, drawn.last!] {
            #expect(Self.points(of: clip, frame: frame, in: theme).allSatisfy {
                Self.isNearAnEdge($0, of: theme, within: 12) || Self.isCovered($0, in: theme)
            }, "frame \(frame)")
        }
        for (before, after) in zip(drawn, drawn.dropFirst()) {
            let was = Self.points(of: clip, frame: before, in: theme)
            #expect(Self.points(of: clip, frame: after, in: theme).allSatisfy { p in
                was.contains { hypot($0.x - p.x, $0.y - p.y) <= 24 } || Self.isNearAnEdge(p, of: theme, within: 12)
                    || Self.isCovered(p, in: theme)
            }, "frame \(after)")
        }
    }

    /// A question asked while the event crosses still moves A1's blocks over the whole screen: the event does not hide it.
    @Test func theQuestionStillShowsWhileTheEventCrosses() throws {
        // Two runs of the screen form at 1 512 × 982 without text, the event fired at 1 s in both, the question at 3 s in
        // one; the frames about two seconds after the question, at the same tick, differ in at least A1's blocks. The
        // tick is 119, the last the screen bake holds whole (0...119), so the loops are drawn too.
        let differing = try Self.blocksThatDiffer(asking: "asks-during-the-event", calm: "screen-\(Self.event)", atSecond: 4.96)
        #expect(differing >= GlyphCheck.cellsThatShow(at: 1))
    }
}
