import CozyCore
import Foundation
import Metal
import Testing
@testable import ThemeKit

/// check judges each form of a theme: every row once a form, its line beginning with the form when the theme has a
/// screen form, the screen form's question over the whole view (A1 to A3), in every crop (A4) and clear of the desktop's
/// things (A5), and each moment linted against the form it is drawn in. The bench `Samples/forms` (a strip of 128 × 400
/// cells and a screen of 576 × 376 resting on [0.5, 0.45]), edited in temporary copies; `Samples/caps-1` is a theme of
/// the strip alone.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphFormCheckTests {
    static let bench = GlyphFormBakeTests.bench
    static let capsOne = GlyphFormBakeTests.capsOne

    /// A copy of the bench in a temporary folder, each (old, new) pair replaced once in its source, with `moments` as
    /// its moments file (the bench's own when nil); a pair whose old text the source does not hold fails the test.
    static func bench(_ edits: [(String, String)], moments: String? = nil) throws -> ThemeFolder {
        var text = try String(contentsOf: bench.appendingPathComponent("forms.js"), encoding: .utf8)
        for (old, new) in edits {
            let range = try #require(text.range(of: old), "forms.js has no \(old)")
            text.replaceSubrange(range, with: new)
        }
        let own = try String(contentsOf: bench.appendingPathComponent("moments.json"), encoding: .utf8)
        return try ThemeFolder(
            manifest: #"{"name": "forms", "kind": "glyphs", "sources": ["forms.js"]}"#,
            files: ["forms.js": text, "moments.json": moments ?? own])
    }

    /// Where the bench's question lies in each form.
    static let ask = #"const ask = g.form === "screen" ? [g.focus[0] * width, g.focus[1] * height] : [width - 120, 300];"#

    static func fails(_ findings: [Finding], _ rule: String) -> [Finding] {
        findings.filter { $0.rule == rule && $0.severity == .fail }
    }

    @Test func theSamplePassesEveryRowInBothForms() throws {
        let found = try GlyphCheck.run(folder: Self.bench)
        #expect(!Check.fails(found), "\(found.filter { $0.severity != .info })")
        // Each form told its own rows: the caps and the layers of each, and the screen's question over the whole view.
        for form in ["strip", "screen"] {
            #expect(found.contains { $0.rule == "budget" && $0.detail.hasPrefix("\(form): ") }, "\(form) in \(found)")
            #expect(found.contains { $0.rule == "layers" && $0.detail.hasPrefix("\(form): ") }, "\(form) in \(found)")
        }
        #expect(
            found.contains { $0.rule == "A1" && $0.detail.hasPrefix("screen: ") && $0.detail.contains("1512 × 982") },
            "\(found)")
        #expect(found.filter { $0.rule != GlyphMoments.rule }.allSatisfy { $0.detail.hasPrefix("strip: ") || $0.detail.hasPrefix("screen: ") }, "\(found)")
    }

    @Test func aQuestionThatFallsOutsideACropFailsA4() throws {
        // The screen's question at (0.95, 0.5) of its canvas while the eye rests at the focus: a crop round the focus
        // narrower than the canvas cuts it off.
        let folder = try Self.bench([
            (Self.ask, Self.ask.replacingOccurrences(of: "[g.focus[0] * width, g.focus[1] * height]", with: "[0.95 * width, 0.5 * height]"))
        ])
        let found = try GlyphCheck.run(folder: folder.url, only: ["A4"])
        let fails = Self.fails(found, "A4")
        #expect(fails.contains { $0.detail.hasPrefix("screen: ") && $0.detail.contains("756 × 982") }, "\(found)")
        // The widest crops show the canvas nearly whole, the question in them.
        #expect(!fails.contains { $0.detail.contains("3440 × 1440") }, "\(fails)")
    }

    @Test func anUrgencyThatSpreadsPastTheCornerFailsA4AtItsOwnWeakestTick() throws {
        // In the screen form one ring spreads from 60 to 480 pt round the disc in a second, as bright all the way, so
        // the whole 1512 × 982 view shows it least when it is smallest, which the corner shows too; but from three
        // quarters of a second it has spread past the corner's 630 × 420 pt round the focus, which the whole view still
        // shows. Only the corner's own weakest tick finds the urgency gone from it.
        let folder = try Self.bench([
            ("for (const lead of [0, 0.5]) {", "for (const lead of g.form === \"screen\" ? [0] : [0, 0.5]) {"),
            ("ring(f, ask[0], ask[1], 18 + 30 * u, hot, 0.9 - 0.6 * u);",
             "ring(f, ask[0], ask[1], g.form === \"screen\" ? 60 + 420 * u : 18 + 30 * u, hot, g.form === \"screen\" ? 0.9 : 0.9 - 0.6 * u);"),
        ])
        let found = try GlyphCheck.run(folder: folder.url, only: ["A4"])
        let fails = Self.fails(found, "A4")
        #expect(fails.contains { $0.detail.contains("420 × 280") && $0.detail.contains("the urgency") }, "\(found)")
    }

    @Test func aQuestionUnderTheIconsWarnsA5() throws {
        // The focus and the question in the middle of the icons' column as A5 measures it: in 1512 × 982 the warm
        // disc stands under the icons, and every crop keeps it, as each crop keeps the focus.
        let column = try #require(GlyphCheck.desktop.first { $0.name == "the icons' column" }).points
        let x = 1 - column / 2 / 1512
        let folder = try Self.bench([("focus: [0.5, 0.45]", "focus: [\(x), 0.5]")])
        let found = try GlyphCheck.run(folder: folder.url, only: ["A1", "A2", "A3", "A4", "A5"])
        #expect(!Check.fails(found), "\(found.filter { $0.severity == .fail })")
        let warned = found.filter { $0.rule == "A5" && $0.severity == .warn }
        #expect(warned.count == 1, "\(found)")
        #expect(warned.contains { $0.detail.hasPrefix("screen: ") && $0.detail.contains("the icons' column, right ") }, "\(warned)")
    }

    @Test func aScreenFormWhoseUrgencyIsNoMoreThanItsQuestionFailsA2() throws {
        // In the screen form the urgency draws nothing more than the question.
        let folder = try Self.bench([
            ("for (const lead of [0, 0.5]) {", "for (const lead of g.form === \"screen\" ? [] : [0, 0.5]) {")
        ])
        let found = try GlyphCheck.run(folder: folder.url, only: ["A1", "A2"])
        let fails = Self.fails(found, "A2")
        #expect(!fails.isEmpty && fails.allSatisfy { $0.detail.hasPrefix("screen: ") }, "\(found)")
    }

    @Test func aLoopThatJumpsInAScreenFormFailsG1AndIsNamedWithItsForm() throws {
        // In the screen form the small disc goes only half round the edge in its 40 s, so its last frame and its first
        // lie on opposite sides of the canvas.
        let folder = try Self.bench([
            ("roundTheEdge(width, height, 0.03, t / 40)", "roundTheEdge(width, height, 0.03, g.form === \"screen\" ? t / 80 : t / 40)")
        ])
        let found = try GlyphCheck.run(folder: folder.url, only: ["G1"])
        let fails = Self.fails(found, "G1")
        #expect(!fails.isEmpty, "\(found)")
        #expect(fails.allSatisfy { $0.detail.hasPrefix("screen: ") && $0.detail.contains("round") }, "\(fails)")
    }

    /// `cozydev-theme check Samples/caps-1` on main (b764c75), a theme of the strip alone; the file cap since said in
    /// bytes and MiB (fix pass 4), and the caps on points gathered and on surfaces since raised (the earth's engine).
    static let capsOneOnMain = """
        INFO budget: file bytes 182 492 B (0.2 MiB) of 6 291 456 B (6.0 MiB)
        INFO budget: head bytes 3817 of 1048576
        INFO budget: decoded bytes 440540 of 16777216
        INFO budget: cells a frame 8000 of 8000
        INFO budget: tone cells a frame 0 of 32000
        INFO budget: tone plate bytes 0 of 67108864
        INFO budget: free marks' area a frame 565968 of 576000
        INFO budget: free grains 8192 of 8192
        INFO budget: cloud points 0 of 65536
        INFO budget: points gathered 0 of 524288
        INFO budget: cloud area 0 of 576000
        INFO budget: canvas columns 128 of 128
        INFO budget: canvas rows 200 of 512
        INFO budget: stack entries 24 of 24
        INFO budget: inks 11 of 4096
        INFO budget: ink stops 3 of 8
        INFO budget: characters 0 of 64
        INFO budget: materials 0 of 32
        INFO budget: surfaces 0 of 64
        INFO budget: ticks a loop plays 48 of 2880 (marks-loop)
        INFO budget: ticks a clip plays 0 of 720
        INFO budget: ticks a clip in tone plays 0 of 1440
        INFO budget: waves in a field 3 of 16 (water)
        INFO budget: steps in a ramp 1 of 8 (sky)
        INFO budget: particles in a field 0 of 512
        INFO budget: free grains in a field 4096 of 4096 (grains-lit)
        INFO budget: points in a cloud 0 of 32768
        INFO layers: ground: 14400 bytes decoded, largest frame 2400 cells
        INFO layers: lights: 672 bytes decoded, largest frame 112 cells
        INFO layers: marks-still: 32000 bytes decoded, largest frame 4000 cells
        INFO layers: marks-loop: 384000 bytes decoded, largest frame 4000 cells
        INFO layers: asking: 3600 bytes decoded, largest frame 600 cells
        INFO layers: urgent: 3600 bytes decoded, largest frame 600 cells
        INFO layers: band-0: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-1: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-2: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-3: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-4: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-5: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-6: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-7: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-8: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-9: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-10: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-11: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-12: 162 bytes decoded, largest frame 27 cells
        INFO layers: band-13: 162 bytes decoded, largest frame 27 cells
        WARN R-strip: 2026-06-21T04:00 clear: #f4f1ea over the strip reaches 1.09 without the rim and 4.76 with its alpha 0.63, under 4.9
        WARN R-strip: 2026-06-21T04:00 code 3: #f4f1ea over the strip reaches 1.09 without the rim and 4.76 with its alpha 0.63, under 4.9
        WARN R-strip: 2026-06-21T23:30 clear: #f4f1ea over the strip reaches 1.18 without the rim and 2.07 with its alpha 0.26, under 4.9
        WARN R-strip: 2026-06-21T23:30 code 3: #f4f1ea over the strip reaches 1.18 without the rim and 2.07 with its alpha 0.26, under 4.9
        WARN R-strip: 2026-12-21T08:45 clear: #f4f1ea over the strip reaches 1.11 without the rim and 3.84 with its alpha 0.56, under 4.9
        WARN R-strip: 2026-12-21T08:45 code 3: #f4f1ea over the strip reaches 1.11 without the rim and 3.84 with its alpha 0.56, under 4.9
        WARN R-strip: 2026-12-21T15:00 clear: #f4f1ea over the strip reaches 1.11 without the rim and 3.21 with its alpha 0.49, under 4.9
        WARN R-strip: 2026-12-21T15:00 code 3: #f4f1ea over the strip reaches 1.11 without the rim and 3.21 with its alpha 0.49, under 4.9
        WARN R-strip: 2026-12-21T22:00 clear: #f4f1ea over the strip reaches 2.06 without the rim and 2.06 with its alpha 0.00, under 4.9
        WARN R-strip: 2026-12-21T22:00 code 3: #f4f1ea over the strip reaches 2.06 without the rim and 2.06 with its alpha 0.00, under 4.9
        """

    /// `check --view terminal` keeps today's lines: a theme of the strip alone judged in its terminal window, R-strip's
    /// warnings among them.
    @Test func aStripOnlyThemesLinesAreTheLinesTheyWere() throws {
        let found = try GlyphCheck.run(folder: Self.capsOne, view: .terminal)
        let lines = found.map { "\($0.severity.rawValue.uppercased()) \($0.rule): \($0.detail)" }
        #expect(lines == Self.capsOneOnMain.components(separatedBy: "\n"))
    }

    /// The bench with a tone in its screen form and, there alone, a tone loop of 40 000 tone cells a frame and a free
    /// still of `marks` marks of 32 pt, 1 024 pt² each.
    static func screenTone(marks: Int) throws -> ThemeFolder {
        try Self.bench([
            ("screen: {columns: 576, rows: 376, focus: [0.5, 0.45], densities: [1, 1.5]}",
             "screen: {columns: 576, rows: 376, focus: [0.5, 0.45], densities: [1, 1.5], tone: 1}"),
            ("  // One small disc once round", """
                  if (g.form === "screen") {
                    const sand = g.surface({ramp: [0, stone]});
                    g.toneLoop("swell", {seconds: 1, every: 4}, (f, k) => {
                      for (let n = 0; n < 40000; n++) f.tone(n % f.columns, Math.floor(n / f.columns), {surface: sand, tone: k / 6});
                    });
                    g.freeStill("motes", (f) => {
                      for (let n = 0; n < \(marks); n++) f.mark(20 + (n % 40) * 40, 20 + Math.floor(n / 40) * 2, {mark: "dot", size: 32, ink: stone});
                    });
                  }
                  // One small disc once round
                """),
        ])
    }

    @Test func checkHoldsAScreenFormsToneAndFreeMarksToItsCaps() throws {
        // The screen's 576 × 376 cells have the area factor 216 576 / 65 536: its tone cells a frame are held to
        // 105 750, its free marks' area to 1 903 500 pt², past a strip's 32 000 and 576 000.
        let folder = try Self.screenTone(marks: 700)
        let found = try GlyphCheck.run(folder: folder.url, only: [])
        #expect(!Check.fails(found), "\(found.filter { $0.severity == .fail })")
        let budget = found.filter { $0.rule == "budget" }.map(\.detail)
        #expect(budget.contains("screen: tone cells a frame 40000 of 105750"), "\(budget)")
        #expect(budget.contains("screen: free marks' area a frame 716800 of 1903500"), "\(budget)")
        #expect(budget.contains("strip: tone cells a frame 0 of 32000"), "\(budget)")
        // 1 900 marks cover 1 945 600 pt², past the screen's cap.
        let overFolder = try Self.screenTone(marks: 1900)
        let over = try GlyphCheck.run(folder: overFolder.url, only: [])
        let schema = over.filter { $0.rule == "schema" && $0.severity == .fail }.map(\.detail)
        #expect(schema.contains { $0.contains("1945600") && $0.contains("1903500") }, "\(over.filter { $0.severity == .fail })")
    }

    /// A theme of the screen form alone is shown as the background, never in a terminal: a check of where it is shown
    /// judges it over the whole screen without text and says R1 is passed over, and only a check of the terminal judges
    /// it in a terminal's window.
    @Test func aScreenFormWithoutAStripIsNotJudgedInATerminal() throws {
        let folder = try GlyphFormBakeTests.folder(forms: GlyphFormBakeTests.screen, body: "")
        let shown = try GlyphCheck.run(folder: folder.url, only: ["A1", "R1"])
        #expect(
            shown.contains {
                $0.rule == "R1" && $0.severity == .info
                    && $0.detail == "screen: R1 and R-strip passed over: the panel and the background have no text "
                        + "(check --view terminal judges them)"
            }, "\(shown)")
        #expect(shown.contains { $0.rule == "A1" && $0.detail.hasPrefix("screen: \(GlyphCheck.View.screen.told): ") }, "\(shown)")
        #expect(!shown.contains { $0.detail.contains(GlyphCheck.View.terminal.told) }, "\(shown)")
        let terminal = try GlyphCheck.run(folder: folder.url, only: ["A1", "R1"], view: .terminal)
        #expect(terminal.contains { $0.detail.hasPrefix("screen: \(GlyphCheck.View.terminal.told): ") }, "\(terminal)")
    }

    // MARK: A check of fewer forms

    /// Two moments for the bench: `in-the-strip`, sized for the panel and so drawn in the strip, and
    /// `on-the-screen`, which names the screen form and expects `wide`, a layer this copy has in neither form (`wide()`
    /// adds one to the screen's), so it fails wherever it runs and is told only by a check that runs it.
    static let oneMomentAForm = """
        {"moments": [
          {"name": "in-the-strip", "at": "2026-06-21T13:00", "sizes": ["panel"], "watch": {"from": 0, "to": 1}, "expect": [{"never": true, "holds": ["shows:asking"]}]},
          {"name": "on-the-screen", "at": "2026-06-21T13:00", "form": "screen", "weather": "63 4 100", "watch": {"from": 0, "to": 1}, "expect": [{"at": 0.5, "holds": ["shows:wide"]}]}
        ]}
        """

    @Test func aCheckOfOneFormJudgesThatFormAlone() throws {
        let findings = try GlyphCheck.run(folder: Self.bench, forms: [.screen])
        #expect(findings.contains { $0.rule == "A1" && $0.severity == .info && $0.detail.hasPrefix("screen:") })
        #expect(!findings.contains { $0.detail.hasPrefix("strip:") })
        // The source still declares a strip, so the screen form is not judged as a terminal would show it.
        #expect(!findings.contains { $0.detail.contains(GlyphCheck.View.terminal.told) })
        #expect(findings.contains { $0.rule == "schema" && $0.severity == .info && $0.detail.contains("strip") })
    }

    /// A moment of a form that was not baked is passed over, not failed and not run on the other form.
    @Test func aCheckOfOneFormPassesOverTheOtherFormsMoments() throws {
        let folder = try Self.bench([], moments: Self.oneMomentAForm)   // "in-the-strip", and "on-the-screen" with "form": "screen"
        let strip = try GlyphCheck.run(folder: folder.url, only: [GlyphMoments.rule], forms: [.strip])
        #expect(!Check.fails(strip), "\(strip)")
        #expect(!strip.contains { $0.detail.contains("on-the-screen") && $0.severity != .info })
        // Each check passes over exactly the other form's one moment, never both (Codex, 2026-12-21).
        #expect(strip.contains { $0.detail.contains("and 1 moment drawn in it") }, "\(strip)")
        let screen = try GlyphCheck.run(folder: folder.url, only: [GlyphMoments.rule], forms: [.screen])
        #expect(!screen.contains { $0.detail.contains("in-the-strip") && $0.severity != .info })
        #expect(screen.contains { $0.detail.contains("and 1 moment drawn in it") }, "\(screen)")
    }

    /// `check --view terminal` judges as check did before the panel: a moment that names neither a size nor a form
    /// runs in the terminal's window, so a strip check of a two-form theme runs it and passes over none (Codex,
    /// 2026-12-21: the branch passed over all four of `Samples/forms`' moments, main none).
    @Test func aTerminalCheckRunsTheMomentsItRanBefore() throws {
        let moments = """
            {"moments": [
              {"name": "unsized", "at": "2026-06-21T13:00", "weather": "63 4 100", "watch": {"from": 0, "to": 1}, "expect": [{"at": 0.5, "holds": ["shows:wide"]}]}
            ]}
            """
        let folder = try Self.bench([], moments: moments)
        let terminal = try GlyphCheck.run(folder: folder.url, only: [GlyphMoments.rule], forms: [.strip], view: .terminal)
        // Run in the strip, where `wide` is no layer: its expectation fails, which only a check that ran it can say.
        #expect(terminal.contains { $0.rule == GlyphMoments.rule && $0.severity == .fail && $0.detail.contains("unsized") }, "\(terminal)")
        #expect(!terminal.contains { $0.detail.contains("moment drawn in it") }, "\(terminal)")
    }

    @Test func aCheckOfAFormTheThemeLacksFailsAndSaysWhichItHas() throws {
        let findings = try GlyphCheck.run(folder: Self.capsOne, forms: [.screen])   // the suite's strip-only sample
        #expect(findings.contains { $0.rule == "schema" && $0.severity == .fail && $0.detail.contains("strip") })
    }

    // MARK: Moments in their form

    /// The bench with a still `wide` in its screen form alone, and three moments that ask whether it shows: one that
    /// names the screen form, one in a window without text (which shows the screen form), and one in a terminal's
    /// window with text (which shows the strip, where `wide` is no layer), its size written out since a moment with no
    /// size of a theme with a screen form is drawn over the whole screen.
    static func wide() throws -> ThemeFolder {
        let moments = """
            {"moments": [
              {"name": "named", "at": "2026-06-21T13:00", "form": "screen", "watch": {"from": 0, "to": 1}, "expect": [{"never": true, "holds": ["shows:wide"]}]},
              {"name": "half", "at": "2026-06-21T13:00", "sizes": ["half"], "watch": {"from": 0, "to": 1}, "expect": [{"never": true, "holds": ["shows:wide"]}]},
              {"name": "terminal", "at": "2026-06-21T13:00", "sizes": ["960x600"], "watch": {"from": 0, "to": 1}, "expect": [{"never": true, "holds": ["shows:wide"]}]},
              {"name": "unsized", "at": "2026-06-21T13:00", "watch": {"from": 0, "to": 1}, "expect": [{"never": true, "holds": ["shows:wide"]}]}
            ]}
            """
        return try Self.bench(
            [("  // One small disc once round", """
                  if (g.form === "screen") g.still("wide", (f) => f.put(0, 0, {mark: "dot", ink: stone})).when("rain");
                  // One small disc once round
                """)],
            moments: moments)
    }

    @Test func aMomentIsLintedAgainstTheFormItIsDrawnIn() throws {
        let folder = try Self.wide()
        let lint = try GlyphStudio.moments(folder: folder.url, lint: true)
        #expect(lint.text.components(separatedBy: "\n") == ["terminal: the theme has no layer or field called wide"], "\(lint.text)")
        let found = try GlyphCheck.run(folder: folder.url, only: [GlyphMoments.rule])
        let fails = Self.fails(found, GlyphMoments.rule)
        #expect(fails.map(\.detail) == ["strip: terminal: the theme has no layer or field called wide"], "\(found)")
    }

    /// The review of the branch: stage linted every moment against the strip, so a moment of the screen form was
    /// refused though the app shows that form on the window it judges.
    @Test func stageRunsAMomentOfTheScreenFormThatOnlyTheScreenFormCanShow() throws {
        let folder = try Self.wide()
        let moment = try GlyphStudio.stagedMoment("named", folder: folder.url)
        #expect(moment.name == "named")
        // A moment that names no form is linted against the form of the window stage judges.
        #expect(try GlyphStudio.stagedMoment("terminal", folder: folder.url, window: .kind(.background)).name == "terminal")
    }

    /// The review of the fix: stage took a moment if any form would show it, so it played a moment on a terminal whose
    /// strip can never show what it expects, which moments --lint refuses.
    @Test func stageRefusesAMomentTheWindowsFormCannotShow() throws {
        let folder = try Self.wide()
        #expect(throws: StudioError.self) { try GlyphStudio.stagedMoment("terminal", folder: folder.url) }
        #expect(throws: StudioError.self) {
            try GlyphStudio.stagedMoment("terminal", folder: folder.url, window: .kind(.terminal))
        }
    }

    /// A moment with no size or form is linted against the screen until stage knows which view it judges; a terminal
    /// judged by number, or as the lowest-numbered view, shows the strip, where it is refused (Codex, 2026-12-21).
    @Test func stageLintsAnUnsizedMomentAgainstTheViewItJudges() throws {
        let folder = try Self.wide()
        let themes = try GlyphBake.eachForm(folder: folder.url, loopTicks: 0...0)
        #expect(try GlyphStudio.stagedMoment("unsized", folder: folder.url, themes: themes).name == "unsized")
        let judge = GlyphStudio.judging("unsized", folder: folder.url, window: nil, themes: themes)
        #expect(throws: StudioError.self) { try judge(.terminal) }
        try judge(.background)
        try GlyphStudio.judging("unsized", folder: folder.url, window: .kind(.background), themes: themes)(.terminal)
    }

    @Test func aMomentNamingAFormTheThemeLacksFails() throws {
        let source = try String(contentsOf: Self.capsOne.appendingPathComponent("caps.js"), encoding: .utf8)
        let folder = try ThemeFolder(
            manifest: #"{"name": "caps-1", "kind": "glyphs", "sources": ["caps.js"]}"#,
            files: [
                "caps.js": source,
                "moments.json": #"{"moments": [{"name": "wide", "at": "2026-06-21T13:00", "form": "screen", "watch": {"from": 0, "to": 1}}]}"#,
            ])
        let lint = try GlyphStudio.moments(folder: folder.url, lint: true)
        #expect(lint.exit == 1 && lint.text.contains("no screen form") && lint.text.contains("its forms are strip"), "\(lint.text)")
        let found = try GlyphCheck.run(folder: folder.url, only: [GlyphMoments.rule])
        #expect(
            Self.fails(found, GlyphMoments.rule).contains { $0.detail.contains("no screen form") && $0.detail.contains("its forms are strip") },
            "\(found)")
    }
}
