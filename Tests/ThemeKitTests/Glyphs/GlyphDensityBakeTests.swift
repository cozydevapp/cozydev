import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// A glyph theme's source says its cell and its densities, and the bake runs it once a density into one file: the
/// fixture `dense` (Fixtures/glyphs/dense, densities 1 and 1.5, its shapes counted in points), `fine` (a 2 × 2 pt cell),
/// and small sources written here.
@Suite struct GlyphDensityBakeTests {
    static let dense = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/dense")
    static let fine = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/fine")

    /// Bakes `folder` to a file in a fresh folder of its own and gives the file's bytes.
    static func baked(
        _ folder: URL, values: [String: String] = [:], densities: [Double]? = nil
    ) throws -> Data {
        let out = try ThemeFolder(manifest: "{}", files: [:])
        let report = try GlyphBake.bake(
            folder: folder, values: values, out: out.url.appendingPathComponent("t.scene.bin"), densities: densities)
        return try Data(contentsOf: URL(fileURLWithPath: report.outputPath))
    }

    /// A glyph theme of `canvas` (the JavaScript of cozy.glyphs's canvas) whose `body` runs between its inks and its
    /// question; `white` is an ink.
    static func source(canvas: String, body: String) -> String {
        """
        function generate() {
          const g = cozy.glyphs({
            name: "t", title: "T", author: "cozydev", version: "1.0.0", license: "MIT", canvas: \(canvas),
          });
          g.rim([[-6, 0], [15, 0.9]]);
          g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
          g.ink("#000000");
          const white = g.ink("#ffffff");
          \(body)
          g.still("ask", (f) => f.put(0, 0, {mark: "dot", ink: white})).when("asking");
          g.still("hot", (f) => f.put(1, 0, {mark: "dot", ink: white})).when("urgent");
          return g.doc();
        }
        """
    }

    static func folder(canvas: String, body: String) throws -> ThemeFolder {
        try ThemeFolder(
            manifest: #"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#,
            files: ["t.js": source(canvas: canvas, body: body)])
    }

    static func layer(_ name: String, in theme: GlyphTheme) throws -> GlyphLayer {
        try #require(theme.layers.first { $0.name == name })
    }

    /// Where frame `f`'s cells lie on the canvas of the theme's density, each tile's origin added: its shades, tile by
    /// tile, then its puts.
    static func places(_ layer: GlyphLayer, frame f: Int, in theme: GlyphTheme) -> [Place] {
        let frame = layer.frames[f]
        let tiles = frame.tiles.isEmpty ? [GlyphFrame.Tile(shades: frame.shades, puts: frame.puts)] : frame.tiles
        let across = GlyphTiles.across(theme.columns)
        var i = frame.first, out: [Place] = []
        for shades in [true, false] {
            for (t, tile) in tiles.enumerated() {
                let origin = GlyphTiles.origin(t, across: across)
                for _ in 0..<(shades ? tile.shades : tile.puts) {
                    let cell = GlyphCell.at(i, in: layer.cells)
                    out.append(Place(column: origin.column + cell.column, row: origin.row + cell.row, shade: cell.isShade))
                    i += 1
                }
            }
        }
        return out
    }

    struct Place: Hashable { var column: Int, row: Int, shade: Bool }

    @Test func aThemeOfTwoDensitiesBakesToOneFile() throws {
        let data = try Self.baked(Self.dense)
        #expect(try GlyphFile.densities(of: data) == [1, 1.5])
        let one = try GlyphFile.read(data, density: 1), dense = try GlyphFile.read(data, density: 1.5)
        #expect(one.density == 1 && dense.density == 1.5)
        #expect(one.columns == 20 && one.rows == 40)
        #expect(dense.columns == 30 && dense.rows == 60)
    }

    @Test func aSourceThatCountsInPointsDrawsTheSameShapesInEveryDensity() throws {
        let data = try Self.baked(Self.dense)
        let one = try GlyphFile.read(data, density: 1), dense = try GlyphFile.read(data, density: 1.5)
        /// The box of a frame's cells in the theme's points: left, top, right, bottom.
        func box(_ layer: GlyphLayer, _ f: Int, _ theme: GlyphTheme) -> [Double]? {
            let places = Self.places(layer, frame: f, in: theme)
            guard !places.isEmpty else { return nil }
            let w = Double(theme.canvas.cell.width) / theme.density, h = Double(theme.canvas.cell.height) / theme.density
            return [
                Double(places.map(\.column).min()!) * w, Double(places.map(\.row).min()!) * h,
                Double(places.map(\.column).max()! + 1) * w, Double(places.map(\.row).max()! + 1) * h,
            ]
        }
        var compared = 0
        for layer in one.layers where !layer.free && layer.cloud == nil {
            let other = try Self.layer(layer.name, in: dense)
            #expect(other.frames.count == layer.frames.count)
            for f in layer.frames.indices {
                let a = box(layer, f, one), b = box(other, f, dense)
                #expect((a == nil) == (b == nil), "\(layer.name) frame \(f)")
                guard let a, let b else { continue }
                // Within a density-1 cell, 3 pt, on every side.
                #expect(zip(a, b).allSatisfy { abs($0 - $1) <= 3 }, "\(layer.name) frame \(f): \(a) against \(b)")
                compared += 1
            }
        }
        #expect(compared >= 12 + 3)
        // The denser density draws more cells for the same shapes.
        let stone = try Self.layer("stone", in: one), denseStone = try Self.layer("stone", in: dense)
        #expect(denseStone.frames[0].cells > stone.frames[0].cells)
    }

    @Test func aPictureBakesOnlyTheDensityItShows() throws {
        #expect(try GlyphBake.theme(folder: Self.dense, wanted: 1.6).density == 1.5)
        #expect(try GlyphBake.theme(folder: Self.dense, wanted: 1.2).density == 1)
        #expect(try GlyphBake.theme(folder: Self.dense, wanted: 0.7).density == 1)
        // A source that throws in every density but 1.5 still gives a picture of 1.5, since no other is built.
        let only = ["only": "1.5"]
        #expect(throws: BakeError.self) { try GlyphBake.theme(folder: Self.dense, values: only, wanted: 1) }
        #expect(try GlyphBake.theme(folder: Self.dense, values: only, wanted: 1.6).density == 1.5)
    }

    @Test func aThemeBuiltForFewerDensitiesListsThoseItHolds() throws {
        let data = try Self.baked(Self.dense, densities: [1])
        #expect(try GlyphFile.densities(of: data) == [1])
        #expect(try GlyphFile.read(data, density: 1).density == 1)
        #expect(throws: GlyphFileError.self) { try GlyphFile.read(data, density: 1.5) }
    }

    @Test(arguments: [("frames", "fish"), ("name", "fish"), ("field", "rain"), ("mark", "motes")])
    func aSourceWhoseDensitiesDisagreeIsRefused(disagree: String, named: String) throws {
        do {
            _ = try Self.baked(Self.dense, values: ["disagree": disagree])
            Issue.record("runs that disagree in \(disagree) were baked")
        } catch BakeError.glyphs(let line) {
            #expect(line.contains("density 1.5") && line.contains(named), "\(line)")
        }
    }

    @Test func theBuilderRefusesWhatTheReaderRefuses() throws {
        let canvases = [
            "{columns: 20, rows: 40, anchor: \"top\", densities: []}",
            "{columns: 20, rows: 40, anchor: \"top\", densities: [1.5, 2]}",
            "{columns: 20, rows: 40, anchor: \"top\", densities: [1, 2, 1.5]}",
            "{columns: 20, rows: 40, anchor: \"top\", densities: [1, 1.25, 1.5, 2, 3]}",
            // 100 × 100 cells make 4.01 a whole number of each, so only its bound refuses it.
            "{columns: 100, rows: 100, anchor: \"top\", densities: [1, \(GlyphCaps.densest + 0.01)]}",
            "{columns: 20, rows: 40, anchor: \"top\", densities: [1, NaN]}",
            "{columns: 20, rows: 41, anchor: \"top\", densities: [1, 1.5]}",
            "{columns: 20, rows: 40, anchor: \"top\", cell: [\(GlyphCaps.cellSide.upperBound + 1), 3]}",
            "{columns: 20, rows: 40, anchor: \"top\", cell: [3, \(GlyphCaps.cellSide.lowerBound - 2)]}",
            "{columns: 20, rows: 40, anchor: \"top\", cell: [2.5, 3]}",
        ]
        #expect(canvases.count == 10)
        for canvas in canvases {
            let folder = try Self.folder(canvas: canvas, body: "")
            do {
                _ = try GlyphBake.theme(folder: folder.url)
                Issue.record("\(canvas) was built")
            } catch BakeError.script(.exception(let line)) {
                #expect(line.contains("cozy.glyphs"), "\(canvas): \(line)")
            } catch {
                Issue.record("\(canvas) was refused past the builder: \(error)")
            }
        }
        // A loop's frame a cell over its density's cap, on a canvas that holds it.
        let over = GlyphCaps.cellsAFrame(at: 1.5) + 1
        let loop = try Self.folder(
            canvas: "{columns: 128, rows: 100, anchor: \"top\", densities: [1, 1.5]}",
            body: """
                g.loop("full", {seconds: 1 / 24, every: 1}, (f) => {
                  for (let n = 0; n < \(over); n++) f.shade(n % f.columns, Math.floor(n / f.columns), 0.5);
                });
                """)
        do {
            _ = try GlyphBake.theme(folder: loop.url, wanted: 1.5)
            Issue.record("a frame over the cap was built")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains("g.loop(\"full\")") && line.contains("\(over)"), "\(line)")
        }
    }

    /// A canvas of large cells is wider than a free mark's place holds (511.75 pt from the right edge): a mark past it
    /// would wrap to another place, so the builder refuses it.
    @Test func aFreeMarkPastWhatItsPlaceHoldsIsRefused() throws {
        let folder = try Self.folder(
            canvas: "{columns: 128, rows: 40, anchor: \"top\", cell: [8, 3]}",
            body: "g.freeStill(\"far\", (f) => f.mark(4, 10, {mark: \"dot\", size: 2, ink: white}));")
        do {
            _ = try GlyphBake.theme(folder: folder.url)
            Issue.record("a free mark 1 020 pt from the right edge was built")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains("free still \"far\" frame 0, mark") && line.contains("511.75"), "\(line)")
        }
    }

    @Test func aPutOutsideADenserCanvasIsLeftOut() throws {
        let folder = try Self.folder(
            canvas: "{columns: 20, rows: 40, anchor: \"top\", densities: [1, 1.5]}",
            body: """
                g.still("edge", (f) => {
                  f.put(f.columns, 5, {mark: "dot", ink: white});
                  f.put(5, f.rows, {mark: "dot", ink: white});
                  f.put(f.columns - 1, f.rows - 1, {mark: "dot", ink: white});
                });
                """)
        for wanted in [1.0, 1.5] {
            let theme = try GlyphBake.theme(folder: folder.url, wanted: wanted)
            #expect(theme.density == wanted)
            let places = Self.places(try Self.layer("edge", in: theme), frame: 0, in: theme)
            #expect(places == [Place(column: theme.columns - 1, row: theme.rows - 1, shade: false)], "density \(wanted)")
        }
    }

    @Test func aCellInADenseFrameIsWhereItWasPut() throws {
        // 150 × 600 cells in 1.5: two tiles across and two down.
        let folder = try Self.folder(
            canvas: "{columns: 100, rows: 400, anchor: \"top\", densities: [1, 1.5]}",
            body: """
                g.loop("spots", {seconds: 2 / 24, every: 1}, (f, k) => {
                  if (k === 0) return;
                  for (const [c, r] of [[f.columns - 1, f.rows - 1], [127, 10], [128, 10], [10, 511], [10, 512]]) {
                    f.put(c, r, {mark: "dot", ink: white});
                  }
                  f.shade(130, 520, 0.5);
                  f.shade(3, 4, 0.5);
                });
                """)
        let data = try Self.baked(folder.url)
        let theme = try GlyphFile.read(data, density: 1.5)
        #expect(theme.columns == 150 && theme.rows == 600)
        let spots = try Self.layer("spots", in: theme)
        #expect(spots.frames[1].tiles.count == 4)
        let places = Self.places(spots, frame: 1, in: theme)
        #expect(places.count == 7)
        #expect(Set(places) == [
            Place(column: 149, row: 599, shade: false), Place(column: 127, row: 10, shade: false),
            Place(column: 128, row: 10, shade: false), Place(column: 10, row: 511, shade: false),
            Place(column: 10, row: 512, shade: false), Place(column: 130, row: 520, shade: true),
            Place(column: 3, row: 4, shade: true),
        ])
    }

    @Test func aDenseRunHasRoomInProportion() throws {
        // A loop whose frames are full to the density's cap, as many as hold the same cells in every density: more
        // than a run hands back at 1, less than d² times that at 1.5, and under 1.5's decoded cap.
        let cells = JSSandbox.bytesCap / GlyphCell.bytes * 107 / 100
        #expect(cells * GlyphCell.bytes > JSSandbox.bytesCap)
        #expect(cells * GlyphCell.bytes < GlyphCaps.decodedBytes(at: 1.5))
        let folder = try Self.folder(
            canvas: "{columns: 128, rows: 100, anchor: \"top\", densities: [1, 1.5]}",
            body: """
                const per = g.density === 1 ? \(GlyphCaps.cellsAFrame(at: 1)) : \(GlyphCaps.cellsAFrame(at: 1.5));
                const count = Math.ceil(\(cells) / per);
                g.loop("full", {seconds: count / 24, every: 1}, (f) => {
                  for (let n = 0; n < per; n++) f.shade(n % f.columns, Math.floor(n / f.columns), 0.5);
                });
                """)
        let dense = try GlyphBake.theme(folder: folder.url, wanted: 1.5)
        #expect(dense.layers.reduce(0) { $0 + $1.cells.count } > JSSandbox.bytesCap)
        do {
            _ = try GlyphBake.theme(folder: folder.url, wanted: 1)
            Issue.record("density 1 handed back more than its room")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains("bytes come to more than \(JSSandbox.bytesCap)"), "\(line)")
        }
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func aThemeOfFineCellsBakesAndDraws() throws {
        let theme = try GlyphFile.read(try Self.baked(Self.fine))
        #expect(theme.canvas.cell == GlyphCellSize(width: 2, height: 2))
        var options = ShotOptions()
        options.seconds = 1
        options.textRight = 720
        let renderer = try SceneRenderer.make()
        let shot = try GlyphShot.render(folder: Self.fine, options: options, renderer: renderer)
        #expect(shot.width == 1920 && shot.height == 1200)
        // The block is 8 × 20 pt at the canvas's right edge, 40 pt down: 16 × 40 pixels at the window's right edge.
        func red(_ x: Int, _ y: Int) -> UInt8 { shot.pixels[(y * shot.width + x) * 4] }
        let row = 100
        let lit = (0..<shot.width).filter { red($0, row) > 200 }
        #expect(lit == Array((shot.width - 16)..<shot.width), "\(lit.first ?? -1)…\(lit.last ?? -1)")
        let column = shot.width - 1
        let down = (0..<shot.height).filter { red(column, $0) > 200 }
        #expect(down == Array(80..<120), "\(down.first ?? -1)…\(down.last ?? -1)")
    }
}
