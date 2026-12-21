import CozyCore
import Foundation
import Metal
import Testing
@testable import ThemeKit

/// The studio draws the form a window shows and takes one by name: the bench `Samples/forms` (a strip and a screen
/// resting on [0.5, 0.45]) and `Samples/caps-1` (a strip alone) looked at, clipped and asked about as a theme's maker
/// asks, and a surface's size named for a window without text.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphFormStudioTests {
    static let bench = GlyphFormBakeTests.bench
    static let capsOne = GlyphFormBakeTests.capsOne

    /// A fresh folder for a command's pictures, under the temporary directory.
    static func out(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("glyph-form-studio-\(name)-\(UUID().uuidString)")
    }

    /// The whole frame a look wrote.
    static func whole(_ output: StudioOutput) throws -> Raster {
        let path = try #require(output.pictures.first { $0.kind == "whole" }?.path, "\(output.text)")
        return try Reference.load(URL(fileURLWithPath: path))
    }

    /// How many colours the columns `columns` of a picture hold.
    static func colours(_ picture: Raster, columns: Range<Int>) -> Int {
        var seen = Set<[UInt8]>()
        for y in 0..<picture.height {
            for x in columns {
                let i = 3 * (y * picture.width + x)
                seen.insert(Array(picture.rgb[i..<(i + 3)]))
            }
        }
        return seen.count
    }

    /// The bench's own theme in `form`, baked for one tick.
    static func theme(_ form: GlyphForm) throws -> GlyphTheme {
        try GlyphBake.theme(folder: bench, loopTicks: 0...0, form: form)
    }

    /// A window of `width` × `height` with no text.
    static func bare(_ width: Int, _ height: Int) -> ShotOptions {
        var options = ShotOptions()
        (options.width, options.height, options.noText) = (width, height, true)
        return options
    }

    @Test func aSizeNamedForASurfaceIsAWindowWithoutText() throws {
        // corner, half and panel are scenes outside the terminal: no text unless one is given; full is the terminal's.
        for name in ["corner", "half", "panel"] {
            let named = try ShotOptions.parse(["--size", name])
            #expect(named.noText && named.textRight == nil, "\(name)")
            let given = try ShotOptions.parse(["--size", name, "--text-right", "300"])
            #expect(!given.noText && given.textRight == 300, "\(name)")
        }
        #expect(try !ShotOptions.parse(["--size", "full"]).noText)
        // The bug the brainstorm met: half drawn as a terminal's strip left most of the picture ink alone.
        let out = Self.out("half")
        defer { try? FileManager.default.removeItem(at: out) }
        let options = try ShotOptions.parse(["--size", "half", "--at", "2026-06-21T13:00"])
        let picture = try Self.whole(try GlyphStudio.look(folder: Self.bench, options: options, region: "window", out: out))
        #expect(Self.colours(picture, columns: 0..<(picture.width / 3)) > 1)
    }

    @Test func aScreenThemeWithNoSizeIsDrawnOverTheWholeScreenWithoutText() throws {
        let w = try GlyphMoments.window(Moment(name: "m"), size: nil, textRight: nil, forms: [.strip, .screen])
        #expect((w.width, w.height) == (ShotOptions.fullSize.width, ShotOptions.fullSize.height))
        #expect(w.textRight == nil)
    }

    @Test func aStripOnlyThemeWithNoSizeIsDrawnInThePanel() throws {
        let w = try GlyphMoments.window(Moment(name: "m"), size: nil, textRight: nil, forms: [.strip])
        let panel = try #require(ShotOptions.shapes.first { $0.name == "panel" })
        #expect((w.width, w.height) == (panel.width, panel.height))
        #expect(w.textRight == nil)
    }

    @Test func aMomentsNamedFormChoosesWhereItIsShownWithNoSize() throws {
        // A strip moment of a theme with both forms stays in the panel; a screen moment of it goes over the screen.
        let panel = try #require(ShotOptions.shapes.first { $0.name == "panel" })
        var moment = Moment(name: "m")
        moment.form = .strip
        let strip = try GlyphMoments.window(moment, size: nil, textRight: nil, forms: [.strip, .screen])
        #expect((strip.width, strip.height, strip.textRight) == (panel.width, panel.height, nil))
        let given = try GlyphMoments.window(Moment(name: "m"), size: nil, textRight: nil, forms: [.strip, .screen], form: .strip)
        #expect((given.width, given.height) == (panel.width, panel.height))
        moment.form = .screen
        let screen = try GlyphMoments.window(moment, size: nil, textRight: nil, forms: [.strip, .screen])
        #expect((screen.width, screen.height) == (ShotOptions.fullSize.width, ShotOptions.fullSize.height))
    }

    @Test func fullIsWithoutTextForAGlyphTheme() throws {
        #expect(try GlyphMoments.window(Moment(name: "m"), size: "full", textRight: nil, forms: [.screen]).textRight == nil)
        var options = try ShotOptions.parse(["--size", "full"])
        #expect(GlyphShot.window(options, forms: [.screen]).options.noText)
        // Guard: an edge given still stands in full.
        #expect(
            try GlyphMoments.window(Moment(name: "m"), size: "full", textRight: .at(1000), forms: [.screen]).textRight == 1000)
        options = try ShotOptions.parse(["--size", "full", "--text-right", "1000"])
        #expect(GlyphShot.window(options, forms: [.screen]).options.textRight == 1000)
    }

    @Test func anExplicitTerminalSizeKeepsItsText() throws {
        // Guard: a terminal's size given keeps the app's text, at 960 × 600 and at the full screen's points.
        #expect(try GlyphMoments.window(Moment(name: "m"), size: "960x600", textRight: nil, forms: [.screen]).textRight == 720)
        #expect(
            try GlyphMoments.window(Moment(name: "m"), size: "1512x982", textRight: nil, forms: [.screen]).textRight == 1000)
        var options = try ShotOptions.parse(["--size", "960x600"])
        #expect(GlyphShot.window(options, forms: [.screen]).options.textRight == 720)
        options = try ShotOptions.parse([])
        #expect(GlyphShot.window(options, forms: [.screen]).options.noText)
    }

    /// A text edge given with no size asks for the terminal's 960 × 600, the only window an edge belongs to: never the
    /// panel or the whole screen with a strip no window of the app has (code review, 2026-12-21: `--text-right 300`
    /// on a strip-only theme gave the 240-point panel with the text past its right side).
    @Test func aTextEdgeWithNoSizeIsTheTerminal() throws {
        for forms in [[GlyphForm.strip], [.screen], [.strip, .screen]] {
            let options = try ShotOptions.parse(["--text-right", "300"])
            let shot = GlyphShot.window(options, forms: forms).options
            #expect((shot.width, shot.height, shot.textRight) == (960, 600, 300), "\(forms)")
            let moment = try GlyphMoments.window(Moment(name: "m"), size: nil, textRight: .at(300), forms: forms)
            #expect((moment.width, moment.height, moment.textRight) == (960, 600, 300), "\(forms)")
        }
    }

    @Test func aLookWithNoSizeIsDrawnWhereTheThemeIsShown() throws {
        // The bench has a screen form: over the whole screen without text. caps-1 has the strip alone: in the panel.
        let out = Self.out("nosize")
        defer { try? FileManager.default.removeItem(at: out) }
        let screen = try GlyphStudio.look(
            folder: Self.bench, options: try ShotOptions.parse([]), region: "window", out: out.appendingPathComponent("bench"))
        #expect(screen.text.contains("the screen form") && screen.text.contains("no text"), "\(screen.text)")
        // The full screen is over a picture's side at two pixels a point, so its frame is written at one.
        let whole = try Self.whole(screen)
        #expect((whole.width, whole.height) == (ShotOptions.fullSize.width, ShotOptions.fullSize.height))
        let strip = try GlyphStudio.look(
            folder: Self.capsOne, options: try ShotOptions.parse([]), region: "window",
            out: out.appendingPathComponent("caps"))
        #expect(strip.text.contains("the strip form") && strip.text.contains("no text"), "\(strip.text)")
        let panel = try #require(ShotOptions.shapes.first { $0.name == "panel" })
        let picture = try Self.whole(strip)
        #expect((picture.width, picture.height) == (2 * panel.width, 2 * panel.height))
        // A moment with no size is drawn the same way.
        let moment = try #require(try GlyphMoments.load(folder: Self.bench).first { $0.name == "calm" })
        #expect(moment.sizes == nil)
        let looked = try GlyphStudio.look(
            folder: Self.bench, moment: "calm", tick: 24, region: "window", out: out.appendingPathComponent("calm"))
        #expect(looked.text.contains("the screen form") && looked.text.contains("no text"), "\(looked.text)")
    }

    @Test func aFormTheThemeLacksIsRefusedByName() throws {
        let out = Self.out("lacks")
        defer { try? FileManager.default.removeItem(at: out) }
        var options = ShotOptions()
        options.form = .screen
        let error = #expect(throws: (any Error).self) {
            try GlyphStudio.look(folder: Self.capsOne, options: options, region: "window", out: out)
        }
        #expect("\(error.map { "\($0)" } ?? "")".contains("strip"), "\(error.map { "\($0)" } ?? "")")
        let moment = try #require(try GlyphMoments.load(folder: Self.capsOne).first)
        let byMoment = #expect(throws: (any Error).self) {
            try GlyphStudio.look(folder: Self.capsOne, moment: moment.name, form: .screen, region: "window", out: out)
        }
        #expect("\(byMoment.map { "\($0)" } ?? "")".contains("strip"), "\(byMoment.map { "\($0)" } ?? "")")
    }

    @Test func aMomentMaySayItsForm() throws {
        let out = Self.out("says")
        defer { try? FileManager.default.removeItem(at: out) }
        // The bench's calm moment, and the same moment saying it is drawn in the strip.
        var calm = try #require(try GlyphMoments.load(folder: Self.bench).first { $0.name == "calm" })
        var strip = calm
        (strip.name, strip.form) = ("calm-strip", .strip)
        calm.expect = nil
        strip.expect = nil
        let file = out.appendingPathComponent("moments.json")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        struct File: Encodable { var moments: [Moment] }
        try JSONEncoder().encode(File(moments: [calm, strip])).write(to: file)
        func look(_ name: String) throws -> StudioOutput {
            try GlyphStudio.look(
                folder: Self.bench, moment: name, moments: file, tick: 24, size: "full", textRight: Moment.TextRight.none,
                region: "window", out: out.appendingPathComponent(name))
        }
        let screen = try look("calm"), said = try look("calm-strip")
        #expect(screen.json.contains(#""form" : "screen""#), "\(screen.json)")
        #expect(said.json.contains(#""form" : "strip""#), "\(said.json)")
        // The whole screen without text: the screen form's water to the left edge, the strip's ink alone there.
        let third = { (picture: Raster) in Self.colours(picture, columns: 0..<(picture.width / 3)) }
        #expect(third(try Self.whole(screen)) > 1)
        #expect(third(try Self.whole(said)) == 1)
    }

    @Test func theFocusRegionLiesRoundTheFocus() throws {
        let theme = try Self.theme(.screen)
        for (width, height) in [(1512, 982), (420, 280)] {
            let options = Self.bare(width, height)
            let grid = GlyphShot.grid(theme: theme, options: options, scale: GlyphShot.scale)
            let k = Double(GlyphShot.scale) * grid.fit.scale
            let rect = try? GlyphShot.rect("focus", theme: theme, options: options, tick: 0, scale: GlyphShot.scale)
            #expect(rect != nil, "\(width) × \(height)")
            guard let rect else { continue }
            // 480 × 320 of the theme's points, whole, inside the frame.
            #expect(abs(Double(rect.w) - 480 * k) <= 1 && abs(Double(rect.h) - 320 * k) <= 1, "\(rect) at \(k)")
            #expect(rect.x >= 0 && rect.y >= 0 && rect.x + rect.w <= width * 2 && rect.y + rect.h <= height * 2, "\(rect)")
            if (width, height) == (1512, 982) {
                let focus = try #require(grid.focus)
                let centre = (x: Double(rect.x) + Double(rect.w) / 2, y: Double(rect.y) + Double(rect.h) / 2)
                #expect(abs(centre.x - focus.x * 2) <= 1 && abs(centre.y - focus.y * 2) <= 1, "\(centre) \(focus)")
            }
        }
        // The strip has no focus.
        let strip = try Self.theme(.strip)
        let refused = #expect(throws: StudioError.self) {
            try GlyphShot.rect("focus", theme: strip, options: Self.bare(1512, 982), tick: 0, scale: GlyphShot.scale)
        }
        #expect(refused?.message.contains("strip") == true, "\(refused?.message ?? "")")
    }

    @Test func coreIsRefusedForAScreenFormWithoutText() throws {
        let theme = try Self.theme(.screen)
        for name in ["core", "strip"] {
            let error = #expect(throws: StudioError.self, "\(name)") {
                try GlyphShot.rect(name, theme: theme, options: Self.bare(1512, 982), tick: 0, scale: GlyphShot.scale)
            }
            #expect(error?.message.contains("focus") == true && error?.message.contains("canvas") == true, "\(error?.message ?? "")")
        }
        // In a terminal the screen form has a core, as the strip has.
        var terminal = ShotOptions()
        terminal.textRight = 720
        #expect((try? GlyphShot.rect("core", theme: theme, options: terminal, tick: 0, scale: GlyphShot.scale)) != nil)
    }

    @Test func theWidestCropCanBeAskedFor() throws {
        let wide = try? ShotOptions.parse(["--size", "3440x1440"])
        #expect(wide.map { ($0.width, $0.height) } ?? (0, 0) == (3440, 1440))
    }

    @Test func anUnnamedScreenFormIsBakedOnceInAWindowWithoutText() throws {
        // half shows the screen form; its first bake is the one it is drawn at.
        let half = try ShotOptions.parse(["--size", "half", "--at", "2026-06-21T13:00"])
        let screen = try GlyphShot.baked(folder: Self.bench, options: half, loopTicks: 0...0)
        #expect(screen.theme.canvas.form == .screen, "\(screen.theme.canvas.form)")
        #expect(screen.bakes == 1)
    }

    @Test func aThemeOfTheStripAloneIsBakedOnceInAWindowWithoutText() throws {
        // dense lists densities 1 and 1.5: at half its strip is drawn at 1.5, the density its desired scale picks, and
        // the screen form it lacks costs no bake of its own.
        let folder = try GlyphJobsTests.dense()
        let half = try ShotOptions.parse(["--size", "half"])
        let strip = try GlyphShot.baked(folder: folder.url, options: half, loopTicks: 0...0)
        let desired = GlyphFit.desired(width: 756, height: 982, textRight: nil)
        #expect(GlyphFile.same(strip.theme.density, GlyphFit.density(desired: desired, of: strip.theme.canvas.densities)))
        #expect(GlyphFile.same(strip.theme.density, 1.5))
        #expect(strip.bakes == 1)
        let out = Self.out("strip-jobs")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url, jobs: [GlyphJobsTests.still("half", ticks: [24], size: "half", region: "window")],
            moments: nil, values: [:], out: out)
        #expect(report.jobs[0].error == nil, "\(report.jobs[0].error ?? "")")
        #expect(report.bakes == 1)
    }

    @Test func aStagedPanelOfAnyHeightIsDrawnAsTheStrip() throws {
        // The app shows the strip in its panel whatever the panel's height; the tool's picture goes by the window's kind.
        let theme = try Self.theme(.strip)
        let moment = try #require(try GlyphMoments.load(folder: Self.bench).first { $0.name == "calm" })
        for (kind, strip) in [("panel", true), ("terminal", true), ("window", false), ("background", false)] {
            var record = StageRecord(
                sent: [], applied: [], gaveUp: [], unsent: [], expectations: [], window: "window 2 (\(kind))",
                size: [320, 700], notes: [], route: [], doc: "bundled", held: [], textRight: nil, afterTicks: [], shots: [])
            record.kind = kind
            let run = try GlyphMomentRun(
                moment: moment, theme: theme, size: "320x700", textRight: Moment.TextRight.none, forms: [.strip, .screen],
                inStrip: record.inStrip)
            #expect(run.inStrip == strip, "\(kind)")
        }
    }

    @Test func whatSaysTheForm() throws {
        let screen = try GlyphStudio.what(folder: Self.bench, moment: "calm", tick: 24, size: "half", at: (700, 900))
        #expect(screen.text.contains("the screen form"), "\(screen.text)")
        #expect(screen.json.contains(#""form" : "screen""#), "\(screen.json)")
        let strip = try GlyphStudio.what(
            folder: Self.bench, moment: "calm", tick: 24, size: "half", form: .strip, at: (1400, 100))
        #expect(strip.text.contains("the strip form"), "\(strip.text)")
    }

    @Test func aJobDrawsTheFormItNames() throws {
        let out = Self.out("job")
        defer { try? FileManager.default.removeItem(at: out) }
        let jobs = [
            GlyphJob(name: "screen", moment: .named("calm"), draw: .still(ticks: [24]), size: "half", region: "window"),
            GlyphJob(
                name: "strip", moment: .named("calm"), draw: .still(ticks: [24]), size: "half", region: "window",
                form: .strip),
        ]
        let report = try GlyphJobs.run(folder: Self.bench, jobs: jobs, moments: nil, values: [:], out: out)
        for (job, form) in [("screen", "the screen form"), ("strip", "the strip form")] {
            let result = try #require(report.jobs.first { $0.name == job })
            #expect(result.error == nil, "\(result.error ?? "")")
            #expect(result.landed.first?.contains(form) == true, "\(result.landed)")
        }
    }
}
