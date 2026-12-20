import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A glyph theme drawn in tone, written against cozy.glyphs and baked to format 2: small sources written here to a
/// temporary folder, on a canvas of 20 × 20 cells of 4 pt in tone 2 unless a test says otherwise.
@Suite struct GlyphToneBakeTests {
    static let canvas = #"{columns: 20, rows: 20, anchor: "top", cell: [4, 4], tone: 2}"#

    /// Inks and a surface every source here has: `dark` and `pale` beside the source's `white`, and `stone`.
    static let inks = """
        const dark = g.ink("#202040"), pale = g.ink("#c0c0ff");
          const stone = g.surface({ramp: [0, dark, white]});
        """

    static func folder(_ body: String, canvas: String = canvas) throws -> ThemeFolder {
        try GlyphDensityBakeTests.folder(canvas: canvas, body: body)
    }

    static func layer(_ name: String, in theme: GlyphTheme) throws -> GlyphLayer {
        try #require(theme.layers.first { $0.name == name })
    }

    /// Frame `f`'s tone cells.
    static func cells(_ layer: GlyphLayer, frame f: Int) -> [GlyphToneCell] {
        let frame = layer.frames[f]
        return (frame.first..<(frame.first + frame.puts)).map { GlyphToneCell.at($0, in: layer.cells) }
    }

    /// What the bake says in refusing the source; fails the test when it bakes.
    static func refusal(_ body: String, canvas: String = canvas) throws -> String {
        let folder = try Self.folder(body, canvas: canvas)
        do {
            _ = try GlyphBake.theme(folder: folder.url)
        } catch {
            return Bake.messages(for: error, budget: .glyphs).joined(separator: "\n")
        }
        Issue.record("the source baked: \(body)")
        return ""
    }

    @Test func aThemeDrawnInToneBakesToWhatItDrew() throws {
        let body = """
            g.glow({near: {reach: 6, gain: 2}});
              \(Self.inks)
              const ice = g.surface({
                ramp: [dark, pale], dither: 0.5, grain: 2, threshold: "blue", takes: 1, lit: [white, white],
                gloss: {strength: 1, tightness: 8}, emits: {strength: 2, reach: "near"},
              });
              if (g.surface({ramp: [0, dark, white]}) !== stone) throw new Error("a surface said twice is two");
              g.toneStill("ground", {step: 2}, (f) => {
                f.tone(3, 4, {surface: ice, tone: 0.5, coverage: 0.5});
                f.tone(0, 0, {surface: ice, tone: 1});
                f.tone(0, 0, {surface: stone, tone: 0.25});
              });
              g.toneLoop("shimmer", {seconds: 0.25, every: 3, lift: true}, (f, k) => f.tone(k, 1, {tone: 0.5}));
              g.toneClip("thaw", {seconds: 0.5, every: 4, step: 4}, (f, k) => f.tone(f.columns - 1, f.rows - 1, {surface: ice, tone: k / 2}));
              g.toneParts("frost", 3, {}, (f, i) => f.tone(g.toneGrid.columns - 1, i, {surface: stone, tone: 1}));
              const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40});
              g.cloud("drift", {camera, sizeAt: 10, light: [0, 0, -1], tone: stone,
                front: {points: 1, lift: 0.5, emit: {strength: 1, reach: "near"}}}, (c) => {
                c.point(0, 0, 0, {light: 0.5});
                c.point(1, 0, 0, {tone: ice, normal: [0, 0, -1]});
              });
              g.tone({name: "mist", from: "top", length: 40, surface: ice, tones: [[0, 0.2], [1, 0.8]]});
              g.toneStill("calm", {}, (f) => f.tone(1, 1, {surface: stone, tone: 0.5})).either("weather").when("asking");
              g.toneStill("storm", {}, (f) => f.tone(2, 2, {surface: ice, tone: 1})).either("weather");
            """
        let folder = try Self.folder(body)
        let theme = try GlyphBake.theme(folder: folder.url)
        // Ink 0 the black, then white, dark and pale in the order they were made.
        #expect(theme.surfaces == [
            GlyphSurface(ramp: [0, 2, 1]),
            GlyphSurface(
                ramp: [2, 3], dither: 0.5, grain: 2, threshold: .blue, takes: 1, lit: [1, 1],
                gloss: .init(strength: 1, tightness: 8), emits: GlyphEmit(strength: 2, reach: .near)),
        ])
        #expect(theme.canvas.tone == 2)

        let ground = try Self.layer("ground", in: theme)
        #expect(ground.kind == .still && ground.tone == GlyphToneLayer(step: 2, lift: false))
        // The last write to a place wins; a cell of tone 0.5 and coverage 0.5 holds 128 and 8.
        let laid = Self.cells(ground, frame: 0)
        #expect(Set(laid.map { "\($0.column),\($0.row),\($0.tone),\($0.surface),\($0.coverage)" })
            == ["3,4,128,1,8", "0,0,64,0,15"])

        let shimmer = try Self.layer("shimmer", in: theme)
        #expect(shimmer.kind == .loop && shimmer.every == 3 && shimmer.frames.count == 2)
        #expect(shimmer.tone == GlyphToneLayer(step: 1, lift: true))
        for k in 0..<2 {
            // A lift's cell is surface 0 and coverage 15 (F11).
            #expect(Self.cells(shimmer, frame: k) == [GlyphToneCell(column: k, row: 1, tone: 128, surface: 0)])
        }

        // The tone grid is 40 × 40; a step of 4 makes its lattice 10 × 10.
        let thaw = try Self.layer("thaw", in: theme)
        #expect(thaw.kind == .clip && thaw.frames.count == 3 && thaw.tone?.step == 4)
        #expect(Self.cells(thaw, frame: 2) == [GlyphToneCell(column: 9, row: 9, tone: 255, surface: 1)])

        let frost = try Self.layer("frost", in: theme)
        #expect(frost.kind == .parts && frost.frames.count == 3)
        #expect(Self.cells(frost, frame: 1) == [GlyphToneCell(column: 39, row: 1, tone: 255, surface: 0)])

        // A cloud in tone names its surface's index a point: the cloud's, or the one the point gives (F18).
        let drift = try Self.layer("drift", in: theme)
        let cloud = try #require(drift.cloud)
        #expect(cloud.tone && !cloud.chars && cloud.emitters == 0)
        #expect(cloud.front == GlyphFront(points: 1, lift: 0.5, emit: GlyphEmit(strength: 1, reach: .near)))
        let points = GlyphCloudBakeTests.points(of: drift)
        #expect(points.map(\.material) == [0, 1] && points.map(\.light) == [128, 255])

        // The toned field holds its surface and its tones in place of a ramp.
        let mist = try #require(theme.stack.compactMap { entry -> GlyphTone? in
            if case .field(name: "mist", .tone(let tone), _, _) = entry { return tone }
            return nil
        }.first)
        #expect(mist.ramp.isEmpty)
        #expect(mist.toned == GlyphTone.Toned(surface: 1, steps: [.init(at: 0, tone: 0.2), .init(at: 1, tone: 0.8)]))

        // The group's members name it and take one place of the stack.
        #expect(try Self.layer("calm", in: theme).either == "weather" && Self.layer("storm", in: theme).either == "weather")
        #expect(theme.places.count == theme.stack.count - 1)
    }

    @Test func aSourceWithFortySurfacesBakesAndReadsBack() throws {
        // `stone` is surface 0; the loop makes 1 to 39, and the cell and the cloud name the last two.
        let body = """
            \(Self.inks)
              const made = [stone];
              for (let k = 1; k < 40; k++) made.push(g.surface({ramp: [0, white], takes: k / 100}));
              g.toneStill("deep", {}, (f) => f.tone(1, 1, {surface: made[39], tone: 1}));
              const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40});
              g.cloud("drift", {camera, sizeAt: 10, light: [0, 0, -1], tone: made[39]}, (c) => {
                c.point(0, 0, 0, {});
                c.point(1, 0, 0, {tone: made[38], normal: [0, 0, -1]});
              });
            """
        let folder = try Self.folder(body)
        let baked: GlyphTheme?
        do { baked = try GlyphBake.theme(folder: folder.url) } catch {
            baked = nil
            Issue.record("the source did not bake: \(Bake.messages(for: error, budget: .glyphs).joined(separator: "\n"))")
        }
        guard let theme = baked else { return }
        #expect(theme.surfaces.count == 40)
        #expect(Self.cells(try Self.layer("deep", in: theme), frame: 0).map(\.surface) == [39])
        let drift = try Self.layer("drift", in: theme)
        let points = (0..<drift.cells.count / GlyphCloudPoint.bytes).map {
            GlyphCloudPoint.at($0, in: drift.cells, inTone: true)
        }
        #expect(points.map(\.material) == [39, 38] && points.map(\.ink) == [0, 0], "\(points)")
    }

    /// A source's body and a word the refusal's line holds.
    static let refusals: [(String, String, String)] = [
        ("noTone", #"g.toneStill("s", {}, (f) => {});"#, "canvas"),
        ("toneOfThree", "", "1, 2 or 4"),
        ("toneNotWhole", "", "whole points"),
        ("outside", #"\#(inks) g.toneStill("s", {step: 2}, (f) => f.tone(20, 0, {surface: stone, tone: 1}));"#, "outside"),
        ("plainSurface", #"\#(inks) g.toneStill("s", {}, (f) => f.tone(0, 0, {surface: {ramp: [0, white]}, tone: 1}));"#, "g.surface"),
        ("rampOfOne", #"g.surface({ramp: [white]});"#, "ramp"),
        ("toneOver", #"\#(inks) g.toneStill("s", {}, (f) => f.tone(0, 0, {surface: stone, tone: 1.2}));"#, "1.2"),
        ("coverageUnder", #"\#(inks) g.toneStill("s", {}, (f) => f.tone(0, 0, {surface: stone, tone: 1, coverage: -0.1}));"#, "-0.1"),
        ("stepOfThree", #"g.toneStill("s", {step: 3}, (f) => {});"#, "step"),
        ("surfaceTooMany",
         #"for (let k = 0; k <= \#(GlyphCaps.surfaces); k++) g.surface({ramp: [0, white], takes: k / 100});"#,
         "\(GlyphCaps.surfaces)"),
        ("putInTone", #"g.toneStill("s", {}, (f) => f.put(0, 0, {mark: "dot", ink: white}));"#, "put"),
        ("toneInCells", #"\#(inks) g.still("s", (f) => f.tone(0, 0, {surface: stone, tone: 1}));"#, "tone"),
        ("liftWithSurface", #"\#(inks) g.toneStill("s", {lift: true}, (f) => f.tone(0, 0, {surface: stone, tone: 1}));"#, "lift"),
        ("emitsWithoutGlow", #"g.surface({ramp: [0, white], emits: {strength: 1, reach: "near"}});"#, "near"),
        ("frameOverCap",
         #"\#(inks) g.toneLoop("s", {seconds: 1, every: 4}, (f) => { for (let n = 0; n <= \#(GlyphCaps.toneCellsAFrame); n++) f.tone(n % f.columns, Math.floor(n / f.columns), {surface: stone, tone: 1}); });"#,
         "\(GlyphCaps.toneCellsAFrame)"),
        ("cloudBoth",
         #"\#(inks) const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40}); g.cloud("s", {camera, sizeAt: 10, tone: stone, chars: {among: " "}}, (c) => c.point(0, 0, 0, {}));"#,
         "both"),
        ("inkInTone",
         #"\#(inks) const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40}); g.cloud("s", {camera, sizeAt: 10, tone: stone}, (c) => c.point(0, 0, 0, {ink: white}));"#,
         "ink"),
        ("frontNotInTone",
         #"const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40}); g.cloud("s", {camera, sizeAt: 10, front: {points: 0, lift: 0}}, (c) => c.point(0, 0, 0, {ink: white, size: 1}));"#,
         "front belongs to a cloud in tone"),
        ("eitherOnClip", #"g.toneClip("s", {seconds: 0.5, every: 4}, (f) => {}).either("pick");"#, "clip"),
        ("eitherApart",
         #"g.toneStill("t", {}, (f) => {}).either("pick").when("asking"); g.toneStill("u", {}, (f) => {}); g.toneStill("s", {}, (f) => {}).either("pick");"#,
         "stand apart"),
        ("eitherAlways",
         #"g.toneStill("s", {}, (f) => {}).either("pick"); g.toneStill("t", {}, (f) => {}).either("pick").when("asking");"#,
         "without when"),
        ("fieldBoth",
         #"\#(inks) g.tone({name: "s", from: "top", length: 10, surface: stone, tones: [[0, 0], [1, 1]], ramp: [{at: 0, ink: white, mark: "dot"}]});"#,
         "both"),
        ("clipOverCap",
         #"g.toneClip("s", {seconds: \#(GlyphCaps.toneClipTicks / GlyphCaps.ticksASecond + 1), every: 4}, (f) => {});"#,
         "\(GlyphCaps.toneClipTicks / GlyphCaps.ticksASecond) s"),
    ]

    /// The canvas a refusal is written on: 200 × 200 tone cells, so a frame one over its cap still lies inside.
    static let wide = #"{columns: 50, rows: 50, anchor: "top", cell: [4, 4], tone: 4}"#

    @Test(arguments: refusals.map { ($0.0, $0.1, $0.2) })
    func cozyRefusesWhatTheReaderWould(_ name: String, _ body: String, _ word: String) throws {
        let canvas = switch name {
        case "noTone": #"{columns: 20, rows: 20, anchor: "top", cell: [4, 4]}"#
        case "toneOfThree": #"{columns: 20, rows: 20, anchor: "top", cell: [6, 6], tone: 3}"#
        case "toneNotWhole": #"{columns: 20, rows: 20, anchor: "top", cell: [4, 6], tone: 4}"#
        case "frameOverCap": Self.wide
        default: Self.canvas
        }
        let line = try Self.refusal(body, canvas: canvas)
        // The builder's own line, not the reader's: it names the call, or the layer in quotes as the reader does not.
        #expect(line.contains("g.") || line.contains(#""s""#) || line.contains("cozy.glyphs"),
                "\(name) was not refused by the builder: \(line)")
        #expect(line.contains(word), "\(name): \(line)")
    }

    @Test func aToneLayerIsDrawnOnEachDensitysToneGrid() throws {
        let canvas = #"{columns: 20, rows: 20, anchor: "top", cell: [4, 4], tone: 2, densities: [1, 2]}"#
        let body = #"\#(Self.inks) g.toneStill("s", {}, (f) => f.tone(g.toneGrid.columns - 1, f.rows - 1, {surface: stone, tone: 1}));"#
        let folder = try Self.folder(body, canvas: canvas)
        let data = try GlyphDensityBakeTests.baked(folder.url)
        for (density, last) in [(1.0, 39), (2.0, 79)] {
            let theme = try GlyphFile.read(data, density: density)
            #expect(Self.cells(try Self.layer("s", in: theme), frame: 0)
                == [GlyphToneCell(column: last, row: last, tone: 255, surface: 0)], "density \(density)")
        }
    }

    @Test func theTonePlatesAreHeldToTheirCap() throws {
        // A canvas of 128 × 128 cells of 4 pt in tone 4: a plate of 512 × 512 tone cells, eight bytes each.
        let canvas = #"{columns: 128, rows: 128, anchor: "top", cell: [4, 4], tone: 4}"#
        let plate = 8 * 512 * 512
        let parts = GlyphCaps.tonePlateBytes / plate + 1
        let line = try Self.refusal(#"g.toneParts("s", \#(parts), {}, (f, i) => {});"#, canvas: canvas)
        #expect(line.contains("\(GlyphCaps.tonePlateBytes)") && line.contains("g.toneParts"), "\(line)")
        let fits = try Self.folder(#"g.toneParts("s", \#(parts - 1), {}, (f, i) => {});"#, canvas: canvas)
        #expect(try Self.layer("s", in: GlyphBake.theme(folder: fits.url)).frames.count == parts - 1)
    }
}
