import CoreGraphics
import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The studio's app on a scene outside the terminal: started for a surface it bakes what that surface draws, and
/// `app windows` says where each surface stands among the windows, by numbers and never by a window's title.
@Suite struct AppSurfaceTests {
    /// A surface has no text, so the scale its scene is drawn at is that of the whole view: the app started for one
    /// bakes that density, not a terminal's of the same size.
    @Test func appStartForASurfaceBakesTheDensityTheSurfaceDraws() {
        let surface = AppCommands.desired(size: (320, 876), surface: true)
        #expect(surface == GlyphFit.desired(width: 320, height: 876, textRight: nil))
        #expect(surface > AppCommands.desired(size: (320, 876), surface: false))
    }

    /// A theme of two forms is baked for every view the app shows: the terminal window's strip from its desired scale,
    /// and the background's screen form in the density that covers the screen, not the strip's.
    @Test func aFileBakedForASurfaceHoldsEveryFormOfTheTheme() throws {
        let screen = (1440, 900)
        let out = try ThemeFolder(manifest: "{}", files: [:])
        let report = try Bake.bake(
            folder: GlyphFormBakeTests.bench, out: out.url.appendingPathComponent("t.scene.bin"), densities: [],
            shown: AppCommands.shown(size: (960, 600), surface: .background(screen: nil), screen: screen))
        let data = try Data(contentsOf: URL(fileURLWithPath: report.outputPath))
        #expect(try GlyphFile.forms(of: data) == [.strip, .screen])
        let strip = try GlyphFile.read(GlyphFile.part(data, form: .strip))
        let canvas = try GlyphFile.read(GlyphFile.part(data, form: .screen)).canvas
        // The background's: the density at which the screen's canvas covers the whole screen.
        let covers = GlyphFit.cover(width: 1440, height: 900, canvas: GlyphCanvas(
            columns: canvas.columns, rows: canvas.rows, anchor: canvas.anchor, cell: canvas.cell, densities: [1, 1.5],
            form: .screen, focus: canvas.focus), pixelsPerPoint: 2).density
        #expect(covers == 1)
        #expect(canvas.densities == [1])
        // The strip's, as an app started for this surface always baked it.
        let desired = AppCommands.desired(size: screen, surface: true)
        #expect(GlyphFit.density(desired: desired, of: [1, 1.5]) == 1.5)
        #expect(strip.canvas.densities == [1, 1.5])
    }

    /// The bench's canvas of `form`, read from a run of it, listing densities 1 and 1.5.
    static func canvas(_ form: GlyphForm) -> GlyphCanvas {
        // The bench is a sample of the repository; a run that fails here is a broken sample.
        try! GlyphBake.theme(folder: GlyphFormBakeTests.bench, loopTicks: 0...0, form: form).canvas
    }
    static let screenCanvas = canvas(.screen), stripCanvas = canvas(.strip)

    /// The bug Codex found: a theme with only a screen form, started in a terminal of 1 440 × 900, was baked for the
    /// density that covers the whole view and never held the 1.5 its strip-shaped view asks for.
    @Test func aScreenOnlyThemeStartedInATerminalHoldsTheDensityItsWindowShows() {
        let shown = AppCommands.shown(size: (1440, 900), surface: nil, screen: (1512, 982))
        #expect(shown(Self.screenCanvas, [.screen]).contains(1.5))
    }

    /// A corner window beside a terminal in full screen: the strip is still baked for the terminal.
    @Test func aStripBesideASmallSurfaceIsBakedForTheTerminal() throws {
        let shown = AppCommands.shown(size: (1512, 982), surface: .window(.corner), screen: (1512, 982))
        #expect(shown(Self.stripCanvas, [.strip, .screen]).contains(1.5))
    }

    /// The report gives the panel's window its frame and its place among the windows, the ones directly in front
    /// of it and behind it, and the frame of the window it follows; another app's window is said by number alone.
    @Test func theWindowsReportGivesEachSurfaceItsFrameAndItsNeighboursInTheOrder() {
        let state = AppState(
            seconds: 4, day: Date(timeIntervalSince1970: 0), level: "1pt", guards: "1pt", caption: nil, doc: "bundled",
            reloads: 0,
            windows: [
                .init(number: 1, width: 960, height: 600, textRight: 720, motion: "moving", scene: nil, kind: "terminal", window: 30),
                .init(number: 2, width: 320, height: 876, textRight: nil, motion: "moving", scene: nil, kind: "panel", window: 31,
                      follows: 40),
            ])
        let list = [
            ListedWindow(number: 41, pid: 700, owner: "Secret Notes", layer: 0, frame: CGRect(x: 10, y: 20, width: 500, height: 400)),
            ListedWindow(number: 31, pid: 500, owner: "cozydev", layer: 0, frame: CGRect(x: 1180, y: 40, width: 320, height: 876)),
            ListedWindow(number: 40, pid: 600, owner: "Private Mail", layer: 0, frame: CGRect(x: 16, y: 40, width: 1150, height: 876)),
            ListedWindow(number: 30, pid: 500, owner: "cozydev", layer: 0, frame: CGRect(x: 100, y: 100, width: 960, height: 652)),
        ]
        let report = AppCommands.windowsReport(state: state, list: list, followed: 40)
        let panel = report.split(separator: "\n").first { $0.contains("panel") }.map(String.init) ?? ""
        #expect(panel.contains("window 31"))
        #expect(panel.contains("1180,40 320x876"))
        #expect(panel.contains("in front of it 41"))
        #expect(panel.contains("behind it 40"))
        #expect(panel.contains("follows 40 at 16,40 1150x876"))
        #expect(report.contains("terminal"))
        #expect(!report.contains("Secret Notes") && !report.contains("Private Mail"))
    }
}
