import CozyCore
import Foundation
import Metal
import Testing
@testable import ThemeKit

/// The rules a glyph theme must pass: each one failing a copy of the fixture `tiny` (Fixtures/glyphs/tiny) edited to
/// break it, and the fixture itself passing them all.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphCheckTests {
    static let tiny = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/tiny")

    /// A copy of a fixture (tiny unless named) in a temporary folder, each (old, new) pair replaced once in its source;
    /// a pair whose old text the source does not hold fails the test.
    static func edited(_ edits: [(String, String)], fixture: String = "tiny") throws -> ThemeFolder {
        let folder = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/\(fixture)")
        var text = try String(contentsOf: folder.appendingPathComponent("\(fixture).js"), encoding: .utf8)
        for (old, new) in edits {
            let range = try #require(text.range(of: old), "\(fixture).js has no \(old)")
            text.replaceSubrange(range, with: new)
        }
        return try ThemeFolder(
            manifest: #"{"name": "\#(fixture)", "kind": "glyphs", "sources": ["\#(fixture).js"]}"#,
            files: ["\(fixture).js": text])
    }

    static let lit = #"g.still("lit", (f) => { for (let r = 2; r <= 4; r++) for (let c = 0; c < 20; c++) f.put(c, r, {mark: "dot", size: 1, ink: white}); })"#
    static let hotRows = "for (let r = 6; r <= 11; r++) for (let c = 0; c < 20; c++) f.put(c, r, {mark: \"dot\", size: 1, ink: white});"
    static let fish = """
          g.loop("fish", {seconds: 1, every: 1}, (f, k) => {
            for (let c = k - 2; c <= k; c++) for (let r = 16; r <= 18; r++) {
        """
    static let whiteInk = ##"const white = g.ink("#ffffff");"##

    static func names(_ findings: [Finding], failing: Bool = true) -> Set<String> {
        Set(findings.filter { !failing || $0.severity == .fail }.map(\.rule))
    }

    @Test func aQuestionThatChangesThreeCellsFailsA1() throws {
        let folder = try Self.edited([
            (Self.lit, #"g.still("lit", (f) => { for (let c = 0; c < 3; c++) f.put(c, 2, {mark: "dot", size: 1, ink: white}); })"#)
        ])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["A1"])
        #expect(Self.names(findings).contains("A1"), "\(findings)")
    }

    @Test func aThemeWhoseUrgencyLooksLikeItsQuestionFailsA1() throws {
        let folder = try Self.edited([(Self.hotRows, Self.hotRows.replacingOccurrences(of: "r = 6; r <= 11", with: "r = 2; r <= 4"))])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["A1"])
        #expect(Self.names(findings).contains("A1"), "\(findings)")
    }

    @Test func aThemeWhoseUrgencyIsNoMoreThanItsQuestionFailsA2() throws {
        let folder = try Self.edited([
            (Self.whiteInk, Self.whiteInk + ##"\##n  const grey = g.ink("#404040");"##),
            (Self.hotRows, Self.hotRows.replacingOccurrences(of: "r <= 11", with: "r <= 8").replacingOccurrences(of: "ink: white", with: "ink: grey")),
        ])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["A1", "A2"])
        #expect(Self.names(findings).contains("A2"), "\(findings)")
        #expect(!Self.names(findings).contains("A1"), "\(findings)")
    }

    /// pulse's urgency is a loop of one second, brightest at frame 0 and at frame 12 keeping FLOOR of its light.
    @Test func anUrgencyWhosePulseGoesOutFailsA1() throws {
        let folder = try Self.edited([("const FLOOR = 0.6;", "const FLOOR = 0;")], fixture: "pulse")
        let findings = try GlyphCheck.run(folder: folder.url, only: ["A1", "A2"])
        #expect(
            findings.contains { $0.rule == "A1" && $0.severity == .fail && $0.detail.contains("the urgency") },
            "\(findings)")
    }

    @Test func anUrgencyWhosePulseKeepsAFloorPasses() throws {
        let folder = try Self.edited([], fixture: "pulse")
        let findings = try GlyphCheck.run(folder: folder.url, only: ["A1", "A2"])
        #expect(!Check.fails(findings), "\(findings.filter { $0.severity == .fail })")
    }

    @Test func aQuestionThatTakesFiveSecondsToShowFailsA3() throws {
        let folder = try Self.edited([
            ("""
            g.clip("opens", {seconds: 0.5, every: 1}, (f, k) => {
                for (let c = 0; c <= k; c++) f.put(c, 0, {mark: "dash", size: 1, ink: white});
              });
            """, #"g.clip("opens", {seconds: 5, every: 1}, (f, k) => {});"#)
        ])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["A3"])
        #expect(Self.names(findings).contains("A3"), "\(findings)")
    }

    @Test func aLoopThatJumpsAtItsSeamFailsG1() throws {
        // fish is the 3 × 3 block stepping one column a frame over frames 0...11 (neighbours differ in 6 cells), so its
        // last frame has the block at columns 11 to 13 and the seam back to frame 0 differs in 18 cells.
        let folder = try Self.edited([
            (Self.fish, Self.fish.replacingOccurrences(of: "seconds: 1", with: "seconds: 0.5").replacingOccurrences(of: "c = k - 2; c <= k", with: "c = k; c <= k + 2"))
        ])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["G1"])
        #expect(Self.names(findings).contains("G1"), "\(findings)")
    }

    @Test func aFreeLoopThatJumpsAtItsSeamFailsG1() throws {
        // A row of white dots that grows by one a frame over twelve frames: frames that follow each other differ in one
        // mark, the last and the first in eleven.
        let folder = try Self.edited([
            ("  // The question:", """
              g.freeLoop("row", {seconds: 0.5, every: 1}, (f, k) => { for (let i = 0; i <= k; i++) f.mark(3 + 4 * i, 57, {mark: "dot", size: 1, ink: white}); });
              // The question:
            """),
        ])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["G1"])
        #expect(findings.contains { $0.rule == "G1" && $0.severity == .fail && $0.detail.contains("row") }, "\(findings)")
    }

    @Test func aFreeLoopDrawnAloneIsTheWholeBakes() throws {
        // Each frame's ink is made in its draw, so a bake of a few ticks numbers the inks otherwise than the whole one;
        // what the marks draw is the same.
        let folder = try Self.edited([
            ("  // The question:", """
              g.freeLoop("sparks", {seconds: 0.5, every: 1}, (f, k) => { const ink = g.ink(["#ff0000", "#00ff00", "#0000ff"][k % 3]); f.mark(10 + k, 55, {mark: "ring", size: 2, ink}); });
              // The question:
            """),
        ])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["pure"])
        #expect(!Self.names(findings).contains("pure"), "\(findings)")
    }

    @Test func aDrawFunctionThatRemembersFailsPure() throws {
        let folder = try Self.edited([
            (Self.fish, "let calls = 0;\n" + Self.fish.replacingOccurrences(of: "c = k - 2; c <= k", with: "c = calls - 2; c <= calls") ),
            ("f.put(c, r, {mark: \"dot\", size: 0.5, ink: fishInk, ground: 0.25});\n    }\n", "f.put(c, r, {mark: \"dot\", size: 0.5, ink: fishInk, ground: 0.25});\n    }\n    calls++;\n"),
        ])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["pure"])
        #expect(Self.names(findings).contains("pure"), "\(findings)")
    }

    @Test func aPointWhoseMaterialDependsOnAnEarlierCallFailsPure() throws {
        // The loop's draw raises a counter a frame, and the cloud's point takes one of two materials by it: the whole
        // bake draws the loop's four frames, a bake of one tick draws one, and the two materials draw otherwise.
        let folder = try GlyphCharBakeTests.folder(chars: #"" .#""#, body: """
            let n = 0;
            g.loop("tick", {seconds: 1 / 6, every: 1}, (f, k) => { n++; f.put(2, 0, {mark: "dot", ink: white}); });
            const a = g.material({among: " .#", dim: 0.5}), b = g.material({among: " .#", dim: 0.25});
            const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40, centre: [80, 300]});
            g.cloud("tree", {camera, sizeAt: 10, chars: a}, (c) => c.point(0, 0, 0, {ink: white, size: 1, chars: n % 2 ? a : b}));
            """)
        let found = try GlyphCheck.run(folder: folder.url, only: ["pure"]).filter { $0.severity == .fail }
        #expect(found.count == 1 && found.first?.rule == "pure" && found.first?.detail.contains("tree") == true, "\(found)")
    }

    /// The tiny fixture on a canvas in tone 1, one tone cell a cell, with a surface `sand` and `lines` added before the
    /// question.
    static func toned(_ lines: String) throws -> ThemeFolder {
        try Self.edited([
            ("canvas: {columns: 20, rows: 20, anchor: \"top\"}", "canvas: {columns: 20, rows: 20, anchor: \"top\", tone: 1}"),
            ("  // The question:", "  const sand = g.surface({ramp: [0, dim, white]});\n  \(lines)\n  // The question:"),
        ])
    }

    @Test func aToneLoopThatJumpsAtItsSeamFailsG1() throws {
        // A 3 × 3 block of tone cells over 24 frames. Rising 1/23 a frame, frames that follow each other differ by 11 of
        // 255, under G1's step, and the seam back from 1 to 0 differs in all nine; going round a sine it never jumps.
        func loop(_ tone: String) throws -> [Finding] {
            let folder = try Self.toned(#"g.toneLoop("swell", {seconds: 1, every: 1}, (f, k) => { for (let c = 4; c < 7; c++) for (let r = 4; r < 7; r++) f.tone(c, r, {surface: sand, tone: \#(tone)}); });"#)
            return try GlyphCheck.run(folder: folder.url, only: ["G1"]).filter { $0.rule == "G1" && $0.severity == .fail }
        }
        let jumps = try loop("k / 23")
        #expect(jumps.count == 1 && jumps.first?.detail.contains("swell") == true
            && jumps.first?.detail.contains("9 tone cells") == true, "\(jumps)")
        #expect(try loop("0.5 + 0.4 * Math.sin(2 * Math.PI * k / 24)").isEmpty)
    }

    @Test func aToneLayerWhoseFrameDependsOnTheOthersFailsPure() throws {
        // The draw counts its calls and lays its cell by the count: the whole bake draws frame k on call k, a bake of
        // one tick draws it first.
        let folder = try Self.toned(#"let calls = 0; g.toneLoop("count", {seconds: 1, every: 1}, (f, k) => { f.tone(calls % 20, 5, {surface: sand, tone: 1}); calls++; });"#)
        let found = try GlyphCheck.run(folder: folder.url, only: ["pure"]).filter { $0.severity == .fail }
        #expect(found.count == 1 && found.first?.rule == "pure" && found.first?.detail.contains("count") == true, "\(found)")
    }

    @Test func theCheckTellsATonedThemesCaps() throws {
        let folder = try Self.toned(#"""
            g.toneLoop("swell", {seconds: 1, every: 1}, (f, k) => { for (let c = 0; c < 10; c++) f.tone(c, 1, {surface: sand, tone: k / 23}); });
              const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40});
              g.cloud("drift", {camera, sizeAt: 10, tone: sand}, (c) => { for (let i = 0; i < 7; i++) c.point(i / 4, 0, 0, {}); });
            """#)
        let budget = try GlyphCheck.run(folder: folder.url, only: []).filter { $0.rule == "budget" }
        func told(_ row: String, _ use: String) -> Bool { budget.contains { $0.detail.hasPrefix(row) && $0.detail.contains(use) } }
        #expect(told("tone cells a frame", "10 of"), "\(budget)")
        #expect(told("surfaces", "1 of \(GlyphCaps.surfaces)"), "\(budget)")
        #expect(told("points gathered", "7 of \(GlyphCaps.charCloudPoints)"), "\(budget)")
    }

    @Test func aThemeOfFortySurfacesAndMoreGatheredPointsThanBeforePassesTheCaps() throws {
        // Forty surfaces and a cloud in tone of 262 145 points all alike, so that the file packs under its cap: past
        // both of the caps that stood before, within the ones that stand now.
        let folder = try Self.toned(#"""
            for (let k = 1; k < 40; k++) g.surface({ramp: [0, white], takes: k / 100});
              const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40});
              g.cloud("drift", {camera, sizeAt: 10, tone: sand}, (c) => { for (let i = 0; i < 262145; i++) c.point(0, 0, 0, {}); });
            """#)
        let found = try GlyphCheck.run(folder: folder.url, only: [])
        let budget = found.filter { $0.rule == "budget" }
        #expect(!found.contains { $0.severity == .fail }, "\(found.filter { $0.severity == .fail })")
        func told(_ row: String, _ use: String) -> Bool {
            budget.contains { $0.severity == .info && $0.detail.hasPrefix(row) && $0.detail.contains(use) }
        }
        #expect(told("surfaces", "40 of \(GlyphCaps.surfaces)"), "\(budget)")
        #expect(told("points gathered", "262145 of \(GlyphCaps.charCloudPoints)"), "\(budget)")
    }

    @Test func checkReadsAPointInTheFortiethSurfaceAsItsSurface() throws {
        // The toned tiny theme with forty surfaces, the fortieth drawn in white where the others are dim, and its
        // cloud in tone holding one point in it.
        let folder = try Self.toned(#"""
            const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40});
              g.cloud("drift", {camera, sizeAt: 10, tone: sand}, (c) => c.point(0, 0, 0, {}));
            """#)
        var theme = try GlyphBake.theme(folder: folder.url)
        let sand = theme.surfaces[0], white = try #require(sand.ramp.last), dim = sand.ramp[1]
        theme.surfaces = (0..<40).map { k in
            GlyphSurface(ramp: [0, k == 39 ? white : dim], dither: Double(k) / 100)
        }
        // Ink 0 is black, as an ink past the inks reads: it is made another colour so that the two are told apart.
        for k in theme.inks.stops.indices { theme.inks.stops[k].colours[0] = RGB(r: 1, g: 2, b: 3) }
        var layer = try #require(theme.layers.first { $0.name == "drift" })
        var data = Data()
        GlyphCloudPoint(x: 0, y: 0, z: 0, light: 255, size: 8, ink: 0, material: 39).append(to: &data)
        layer.cells = data
        let drawn = try #require(GlyphCheck.cloudDrawn(layer, theme: theme)[0])
        #expect(drawn.surface == GlyphCheck.drawn(surface: 39, theme: theme))
        #expect(drawn.surface != GlyphCheck.drawn(surface: 7, theme: theme))
        #expect(drawn.colours == GlyphCheck.colours(of: 0, in: theme.inks))
    }

    @Test func aGlowThatFlashesFailsF1() throws {
        // When urgent, every other frame of a loop holds white lights on every other cell of the whole canvas, 64 × 64
        // cells (192 pt square, more than the area a flash must cover), that feed the glow and lay nothing: the cells
        // themselves never change, only the glow does.
        let folder = try Self.edited([
            ("canvas: {columns: 20, rows: 20, anchor: \"top\"}", "canvas: {columns: 64, rows: 64, anchor: \"top\"}"),
            ("  // The question:", """
              g.glow({near: {reach: 12, gain: 16}, wide: {reach: 48, gain: 16}});
              g.loop("blink", {seconds: 1, every: 1}, (f, k) => {
                if (k % 2 === 0) for (let r = 0; r < 64; r++) for (let c = r % 2; c < 64; c += 2) f.light(c, r, {ink: white, strength: 1, lay: false, glow: r % 4 ? "near" : "wide"});
              }).when("urgent");
              // The question:
            """),
        ])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["F1"])
        #expect(Self.names(findings).contains("F1"), "\(findings)")
    }

    @Test func brightMarksUnderTheTextFailR1() throws {
        let folder = try Self.edited([
            ("canvas: {columns: 20, rows: 20, anchor: \"top\"}", "canvas: {columns: 128, rows: 200, anchor: \"top\"}"),
            ("  // The question:", """
              g.still("glare", (f) => {
                for (let r = 0; r < 200; r++) for (let c = 0; c < 128; c++) f.put(c, r, {mark: "dot", size: 1, ink: white, ground: 1});
              });
              // The question:
            """),
        ])
        let findings = try GlyphCheck.run(folder: folder.url, only: ["R1"], view: .terminal)
        #expect(Self.names(findings).contains("R1"), "\(findings)")
    }

    /// The panel and the background have no text, so a check of where a strip is shown passes R1 and R-strip over and
    /// says why; a check of the terminal still reads the text over the same glare.
    @Test func rOneIsPassedOverWithASaidReasonWithoutText() throws {
        let folder = try Self.edited([
            ("canvas: {columns: 20, rows: 20, anchor: \"top\"}", "canvas: {columns: 128, rows: 200, anchor: \"top\"}"),
            ("  // The question:", """
              g.still("glare", (f) => {
                for (let r = 0; r < 200; r++) for (let c = 0; c < 128; c++) f.put(c, r, {mark: "dot", size: 1, ink: white, ground: 1});
              });
              // The question:
            """),
        ])
        let shown = try GlyphCheck.run(folder: folder.url, only: ["R1", "R-strip"])
        let reading = shown.filter { ["R1", "R-strip"].contains($0.rule) }
        #expect(
            reading.map(\.detail)
                == ["R1 and R-strip passed over: the panel and the background have no text (check --view terminal judges them)"]
                && reading.allSatisfy { $0.severity == .info },
            "\(shown)")
        let terminal = try GlyphCheck.run(folder: folder.url, only: ["R1", "R-strip"], view: .terminal)
        #expect(Self.names(terminal).contains("R1"), "\(terminal)")
    }

    @Test func aThemeOverACapFailsBudgetByThatCapsName() throws {
        let inks = try Self.edited([
            (Self.whiteInk, Self.whiteInk + ##"\##n  for (let i = 0; i < 4097; i++) g.ink("#" + i.toString(16).padStart(6, "0"));"##)
        ])
        let refused = try GlyphCheck.run(folder: inks.url, only: [])
        #expect(Self.names(refused).contains("schema"), "\(refused)")

        // About 1.6 million cells of noise in a loop of 960 frames, which no packing makes smaller than 6 MiB.
        let noise = try Self.edited([
            ("canvas: {columns: 20, rows: 20, anchor: \"top\"}", "canvas: {columns: 128, rows: 512, anchor: \"top\"}"),
            ("  // The question:", """
              const many = [];
              for (let i = 0; i < 4000; i++) many.push(g.ink("#" + (i * 997 + 12345).toString(16).padStart(6, "0").slice(-6)));
              let seed = 1;
              const next = (n) => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor(seed / 2147483648 * n); };
              g.loop("noise", {seconds: 40, every: 1}, (f, k) => {
                seed = k + 1;
                for (let i = 0; i < 1700; i++) {
                  f.put(next(128), next(512), {mark: "dot", size: next(64) / 63, ink: many[next(4000)], through: next(8) / 7, ground: next(8) / 7});
                }
              });
              // The question:
            """),
        ])
        let over = try GlyphCheck.run(folder: noise.url, only: [])
        let budget = over.filter { $0.rule == "budget" && $0.severity == .fail }
        #expect(budget.contains { $0.detail.contains("file bytes") }, "\(over)")
    }

    /// A checkout-shaped home whose Themes/bundled.json lists lighthouse, as export needs one.
    static func home() throws -> (home: ToolHome, folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-home-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("Themes"), withIntermediateDirectories: true)
        try Data(#"{"themes": [{"id": "lighthouse", "title": "Lighthouse"}]}"#.utf8)
            .write(to: folder.appendingPathComponent("Themes/\(ThemeCatalog.listName)"))
        return (.checkout(folder), folder)
    }

    @Test func aGlyphThemeThatFailsCheckGetsNoThemeFile() throws {
        let folder = try Self.edited([
            (Self.fish, Self.fish.replacingOccurrences(of: "seconds: 1", with: "seconds: 0.5").replacingOccurrences(of: "c = k - 2; c <= k", with: "c = k; c <= k + 2"))
        ])
        let (home, homeFolder) = try Self.home()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        let error = #expect(throws: StudioError.self) {
            try ThemeExport.run(folder: folder.url, out: nil, add: false, home: home)
        }
        #expect(error?.message.contains("FAIL G1") == true, "\(error?.message ?? "")")
        #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("tiny.cozytheme").path))
    }

    @Test func aGlyphThemeThatPassesGetsTheFileTheAppReads() throws {
        let folder = try Self.edited([])
        let (home, homeFolder) = try Self.home()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        _ = try ThemeExport.run(folder: folder.url, out: nil, add: false, home: home)
        let file = try Data(contentsOf: folder.url.resolvingSymlinksInPath().appendingPathComponent("tiny.cozytheme"))
        #expect(try GlyphFile.read(file) == GlyphBake.theme(folder: Self.tiny))
    }

    /// The app adds only format 1's themes, so `--add` on a glyph theme would stop the studio's apps for a refusal:
    /// it is refused before anything is baked, stopped or written.
    @Test func addingAGlyphThemeIsRefusedBeforeAnythingIsStopped() throws {
        let folder = try Self.edited([])
        let (home, homeFolder) = try Self.home()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        let error = #expect(throws: StudioError.self) {
            try ThemeExport.run(folder: folder.url, out: nil, add: true, home: home)
        }
        #expect(error?.message.contains("--add is not for a glyph theme") == true, "\(error?.message ?? "")")
        #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("tiny.cozytheme").path))
    }

    // MARK: Densities

    /// dense's question as a block of 20 × 3 cells whatever the density (`question` 0), not in points.
    static let fixedQuestion = (#"cozy.value("question", 1)"#, #"cozy.value("question", 0)"#)

    @Test func theCheckJudgesEachDensityInItsOwnWindow() throws {
        let folder = try Self.edited([], fixture: "dense")
        let found = try GlyphCheck.run(folder: folder.url, only: ["A1"], view: .terminal).filter { $0.rule == "A1" }
        #expect(found.contains { $0.detail.hasPrefix("density 1:") }, "\(found)")
        let denser = found.filter { $0.detail.hasPrefix("density 1.5:") }
        #expect(!denser.isEmpty, "\(found)")
        #expect(denser.allSatisfy { $0.detail.contains("a window of 1440 × 900 pt") }, "\(found)")
    }

    /// The app shows a strip in the panel, its density the one the panel's size asks for: each density the bake keeps
    /// has a panel that asks for it, and the app's own panel of 320 × 876 pt asks for 4/3.
    @Test func everyBakedStripDensityIsJudgedInAPanel() {
        for d in [1, 4.0 / 3, 1.5, 2] {
            let panel = GlyphCheck.panel(at: d)
            #expect(panel.textRight == nil, "\(d): \(panel)")
            let desired = GlyphFit.desired(width: Double(panel.width), height: Double(panel.height), textRight: nil)
            #expect(GlyphFile.same(desired, d), "\(d): \(panel) asks for \(desired)")
        }
        let app = GlyphCheck.panel(at: 4.0 / 3)
        #expect(app.width == 320 && app.height == 876, "\(app)")
    }

    /// A check of where a strip is shown judges each density in its panel, without text: every line of the drawn
    /// rules names that panel, fails and notes alike, and none a window with text, which a check of the terminal names.
    @Test func theStripIsJudgedWithoutTextInThePanel() throws {
        let folder = try Self.edited([Self.fixedQuestion], fixture: "dense")
        let shown = try GlyphCheck.run(folder: folder.url, only: ["A1"]).filter { $0.rule == "A1" }
        #expect(shown.contains { $0.severity == .fail } && shown.contains { $0.severity == .info }, "\(shown)")
        for d in [1, 1.5] {
            let lines = shown.filter { $0.detail.hasPrefix("density \(GlyphFile.word(d)): ") }
            #expect(!lines.isEmpty, "\(d): \(shown)")
            let named = "density \(GlyphFile.word(d)): \(GlyphCheck.panel(at: d).told): "
            #expect(lines.allSatisfy { $0.detail.hasPrefix(named) }, "\(named) in \(lines)")
        }
        #expect(!shown.contains { $0.detail.contains("with the text to") }, "\(shown)")
        let terminal = try GlyphCheck.run(folder: folder.url, only: ["A1"], view: .terminal)
        #expect(terminal.contains { $0.detail.contains("with the text to") }, "\(terminal)")
    }

    @Test func aQuestionThatDoesNotGrowWithTheThemeFailsInItsDenserDensity() throws {
        let fixedFolder = try Self.edited([Self.fixedQuestion], fixture: "dense")
        let fixed = try GlyphCheck.run(folder: fixedFolder.url, only: ["A1"])
        let fails = fixed.filter { $0.rule == "A1" && $0.severity == .fail }
        #expect(!fails.isEmpty, "\(fixed)")
        #expect(fails.allSatisfy { $0.detail.hasPrefix("density 1.5:") && $0.detail.contains("the question") }, "\(fails)")
        let grownFolder = try Self.edited([], fixture: "dense")
        let grown = try GlyphCheck.run(folder: grownFolder.url, only: ["A1"])
        #expect(!Check.fails(grown), "\(grown.filter { $0.severity == .fail })")
    }

    // MARK: Values, moments and layers

    @Test func aGlyphCheckWithAValueChecksTheVariant() throws {
        // Fixtures/glyphs/dense: `question` 0 is a fixed block that fails A1 in the denser density; its default passes.
        let folder = try Self.edited([], fixture: "dense")
        let plain = try GlyphCheck.run(folder: folder.url, only: ["A1"])
        #expect(!Check.fails(plain), "\(plain)")
        let variant = try GlyphCheck.run(folder: folder.url, only: ["A1"], values: ["question": "0"])
        #expect(Self.names(variant).contains("A1"), "\(variant)")
    }

    @Test func aGlyphChecksPurityBakesEachTickAsTheSameVariant() throws {
        // Fixtures/glyphs/dense: the variant's loop baked alone at a tick is the variant's, not the default's.
        let folder = try Self.edited([], fixture: "dense")
        let pure = try GlyphCheck.run(folder: folder.url, only: ["pure"], values: ["question": "0"])
        #expect(!Self.names(pure).contains("pure"), "\(pure)")
    }

    @Test func aMissingMomentsFileGivenToCheckIsAFailNotAnEmptyList() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("no-such-\(UUID().uuidString).json")
        let found = try GlyphCheck.run(folder: Self.tiny, only: [GlyphMoments.rule], moments: missing)
        #expect(found.contains { $0.rule == GlyphMoments.rule && $0.severity == .fail && $0.detail.contains("no such moments file") },
                "\(found)")
    }

    @Test func aGlyphCheckOfOneMomentRunsOnlyThatMoment() throws {
        // Fixtures/glyphs/tiny, with two moments: `fine` holds, `too-soon` does not.
        let moments = """
            {"moments": [
              {"name": "fine", "at": "2026-12-21T22:00", "steps": [{"at": 1, "do": "signal asking"}], "expect": [{"after": 0, "within": 1, "holds": ["shows:lit"]}]},
              {"name": "too-soon", "at": "2026-12-21T22:00", "steps": [{"at": 1, "do": "signal asking"}], "expect": [{"after": 0, "within": 0.2, "holds": ["shows:lit"]}]}
            ]}
            """
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: ["tiny.js": source, "moments.json": moments])
        let rule = [GlyphMoments.rule]
        #expect(Self.names(try GlyphCheck.run(folder: folder.url, only: rule)).contains(GlyphMoments.rule))
        let fine = try GlyphCheck.run(folder: folder.url, only: rule, momentNames: ["fine"])
        #expect(!Check.fails(fine), "\(fine)")
        let soon = try GlyphCheck.run(folder: folder.url, only: rule, momentNames: ["too-soon"])
        #expect(Self.names(soon).contains(GlyphMoments.rule), "\(soon)")
        // The same moments in a file beside the theme take the place of the theme's own, which has none here.
        let bare = try Self.edited([])
        let file = folder.url.appendingPathComponent("moments.json")
        let given = try GlyphCheck.run(folder: bare.url, only: rule, moments: file, momentNames: ["too-soon"])
        #expect(Self.names(given).contains(GlyphMoments.rule), "\(given)")
        let error = #expect(throws: StudioError.self) { try GlyphCheck.run(folder: folder.url, only: rule, momentNames: ["nope"]) }
        #expect(error?.message.contains("nope") == true, "\(error?.message ?? "")")
        // Refused before the bake: on a copy whose source cannot bake, the unknown name is what is said, not the bake's fail.
        let broken = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: ["tiny.js": "this does not parse (", "moments.json": moments])
        let early = #expect(throws: StudioError.self) { try GlyphCheck.run(folder: broken.url, only: rule, momentNames: ["nope"]) }
        #expect(early?.message.contains("no moment called") == true, "\(early?.message ?? "")")
    }

    @Test func aGlyphCheckSaysEachLayersBytes() throws {
        // Fixtures/glyphs/dense, baked as the check bakes it: every layer's line is that bake's own sizes.
        let folder = try Self.edited([], fixture: "dense")
        let themes = try GlyphBake.themes(folder: folder.url)
        let found = try GlyphCheck.run(folder: folder.url, only: []).filter { $0.rule == "layers" }
        #expect(found.allSatisfy { $0.severity == .info }, "\(found)")
        for one in themes {
            for layer in one.layers {
                let text = "\(layer.name): \(layer.cells.count) bytes decoded, largest frame \(layer.frames.map(\.cells).max() ?? 0) cells"
                #expect(found.contains { $0.detail == (themes.count > 1 ? "density \(GlyphFile.word(one.density)): " : "") + text }, "\(text) in \(found)")
            }
        }
    }

    @Test func theChecksBlocksAreThreePointsOnTheScreenWhateverTheCell() throws {
        // The question a patch 12 × 12 pt at (60, 120) pt of a canvas 120 × 300 pt at the window's top right: fine's
        // 2 × 2 cells, and the same canvas in cells of 4 × 6. The engine blends a cell into its neighbours over half a
        // cell, so a patch of white would light the blocks around it in the larger cells; a mid grey's edge stays under
        // the step a block must differ by, and the count is that of the blocks the patch covers.
        let ask = #"g.still("ask", (f) => { for (let c = 0; c < f.columns; c++) f.put(c, 100, {mark: "dot", size: 1, ink: white}); })"#
        let patch = #"g.still("ask", (f) => { for (let r = f.row(120); r < f.row(132); r++) for (let c = f.column(60); c < f.column(72); c++) f.put(c, r, {mark: "dot", size: 0, ink: grey, ground: 1}); })"#
        let grey = (Self.whiteInk, Self.whiteInk + ##"\##n  const grey = g.ink("#606060");"##)
        let fine = try Self.edited([grey, (ask, patch)], fixture: "fine")
        let tall = try Self.edited([
            grey, (ask, patch), ("columns: 60, rows: 150, anchor: \"top\", cell: [2, 2]", "columns: 30, rows: 50, anchor: \"top\", cell: [4, 6]"),
            ("f.put(c, 110,", "f.put(c, 45,"),
        ], fixture: "fine")
        func blocks(_ folder: URL) throws -> (count: Int, changed: Int) {
            let theme = try GlyphBake.theme(folder: folder)
            let weather = Contrast.weathers[0].1
            let quiet = try GlyphCheck.options(at: GlyphCheck.night, weather: weather, still: true, density: 1)
            let asked = try GlyphCheck.options(at: GlyphCheck.night, weather: weather, signals: "asking", still: true, density: 1)
            let core = try GlyphShot.rect("core", theme: theme, options: quiet, tick: 0, scale: GlyphShot.scale)
            return try Shot.withRenderer { renderer in
                let none = GlyphCheck.coreCells(
                    try GlyphShot.shot(theme: theme, options: quiet, signalsAt: 0, renderer: renderer).image, core: core)
                let shown = GlyphCheck.coreCells(
                    try GlyphShot.shot(theme: theme, options: asked, signalsAt: 0, renderer: renderer).image, core: core)
                return (none.count, GlyphCheck.difference(shown, none).cells)
            }
        }
        let a = try blocks(fine.url), b = try blocks(tall.url)
        #expect(a.count == 80 * 200 && b.count == 80 * 200, "\(a), \(b)")
        #expect(a.changed > 0 && abs(a.changed - b.changed) <= 2, "\(a), \(b)")
    }

    @Test func aFlashInADenserDensityIsFound() throws {
        // dense on a canvas of 64 × 80 cells (192 × 240 pt, 288 × 360 pt on the screen in its 1.5, more than the area a
        // flash must cover), with a loop that in the 1.5 alone puts white over the whole canvas every other frame.
        let folder = try Self.edited([
            ("canvas: {columns: 20, rows: 40,", "canvas: {columns: 64, rows: 80,"),
            ("  // The question:", """
              g.loop("blink", {seconds: 0.5, every: 1}, (f, k) => {
                if (g.density > 1 && k % 2 === 0) for (let r = 0; r < f.rows; r++) for (let c = 0; c < f.columns; c++) f.put(c, r, {mark: "square", size: 1, ink: white, ground: 1});
              });
              // The question:
            """),
        ], fixture: "dense")
        let fails = try GlyphCheck.run(folder: folder.url, only: ["F1"]).filter { $0.severity == .fail }
        #expect(fails.contains { $0.rule == "F1" && $0.detail.hasPrefix("density 1.5: \(GlyphCheck.panel(at: 1.5).told): ") }, "\(fails)")
        #expect(!fails.contains { $0.detail.hasPrefix("density 1:") }, "\(fails)")
    }

    @Test func aSeamInADenserDensityIsFound() throws {
        // The fish swims out and back in density 1, so its last frame meets its first; in the 1.5 it swims out only.
        let folder = try Self.edited([
            ("box(f, 3 + 3 * k, 45, 12 + 3 * k, 51,", "const s = g.density > 1 ? k : Math.min(k, 11 - k);\n    box(f, 3 + 3 * s, 45, 12 + 3 * s, 51,")
        ], fixture: "dense")
        let fails = try GlyphCheck.run(folder: folder.url, only: ["G1"]).filter { $0.severity == .fail }
        #expect(fails.contains { $0.rule == "G1" && $0.detail.hasPrefix("density 1.5:") && $0.detail.contains("fish") }, "\(fails)")
        #expect(!fails.contains { $0.detail.hasPrefix("density 1:") }, "\(fails)")
    }

    /// `check --rules` judges a glyph theme by the rules named alone (schema, budget and layers always): a seam that jumps,
    /// which a whole check fails as G1, is not judged by a check of schema.
    @Test func aCheckGivenRulesJudgesOnlyThose() throws {
        let folder = try Self.edited([
            (Self.fish, Self.fish.replacingOccurrences(of: "seconds: 1", with: "seconds: 0.5").replacingOccurrences(of: "c = k - 2; c <= k", with: "c = k; c <= k + 2"))
        ])
        let whole = try runTool(["check", folder.url.path], limit: .seconds(120))
        #expect(whole.status == 1 && whole.stdout.contains("FAIL G1"), "\(whole.stdout)\n\(whole.stderr)")
        let schema = try runTool(["check", folder.url.path, "--rules", "schema"], limit: .seconds(120))
        #expect(schema.status == 0, "\(schema.stdout)\n\(schema.stderr)")
        #expect(!schema.stdout.contains("G1:") && schema.stdout.contains("clean"), "\(schema.stdout)")
    }

    /// `check --view` takes the terminal alone: any other view is refused before anything is baked, saying what check
    /// judges without it.
    @Test func aCheckRefusesAViewThatIsNotTheTerminal() throws {
        let run = try runTool(["check", Self.tiny.path, "--view", "panel"], limit: .seconds(30))
        #expect(run.status == 2, "\(run.stdout)\n\(run.stderr)")
        #expect(
            run.stderr.contains("--view: panel is not terminal; without it check judges the panel and the background"),
            "\(run.stderr)")
        #expect(run.stdout.isEmpty, "\(run.stdout)")
    }

    /// `check --json` answers with one JSON object on stdout, the origin's line first and each finding with its rule,
    /// severity and detail, as the MCP reads it; the exit is the check's own.
    @Test func aCheckAnswersInJSON() throws {
        let folder = try Self.edited([])
        let run = try runTool(["check", folder.url.path, "--rules", "schema", "--json", "--no-wait"], limit: .seconds(120))
        #expect(run.status == 0, "\(run.stdout)\n\(run.stderr)")
        let object = try #require(
            try JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any], "\(run.stdout)")
        let line = try #require((object["origin"] as? [String: Any])?["line"] as? String)
        #expect(line.hasPrefix("engine "))
        let findings = try #require(object["findings"] as? [[String: Any]])
        #expect(findings.contains { $0["rule"] as? String == "schema" && $0["severity"] as? String == "info"
            && ($0["detail"] as? String)?.contains("passed over") == true }, "\(findings)")
        #expect(!run.stdout.contains("clean\n"))
    }

    @Test func theTinyThemePasses() throws {
        let findings = try GlyphCheck.run(folder: Self.tiny)
        #expect(!Check.fails(findings), "\(findings.filter { $0.severity == .fail })")
    }
}
