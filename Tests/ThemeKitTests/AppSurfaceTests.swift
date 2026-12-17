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
