import CoreGraphics
import Testing
@testable import CozyCore

private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

/// How much of a screen other windows cover, which the desktop background rests behind.
@Suite struct CoverageTests {
    @Test func aMaximisedWindowCoversTheScreenAndAHalfDoesNot() {
        // What the menu bar and the Dock leave: 27 of the grid's 30 rows.
        #expect(Coverage.fraction(of: screen, by: [CGRect(x: 0, y: 70, width: 1512, height: 880)]) == 0.9)
        #expect(Coverage.fraction(of: screen, by: [CGRect(x: 0, y: 70, width: 756, height: 880)]) == 0.45)
        #expect(Coverage.fraction(of: screen, by: []) == 0)
    }

    @Test func windowsThatOverlapAreCountedOnce() {
        let half = CGRect(x: 0, y: 0, width: 756, height: 982)
        #expect(Coverage.fraction(of: screen, by: [half, half, half.insetBy(dx: 100, dy: 100)]) == 0.5)
    }

    @Test func aWindowOnAnotherScreenCoversNothingOfThisOne() {
        #expect(Coverage.fraction(of: screen, by: [CGRect(x: 1512, y: 0, width: 1920, height: 1080)]) == 0)
    }

    @Test func cozydevsTerminalWindowCoversAsOthersDoAndTheSurfacesOwnWindowsDoNot() {
        let frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        let windows = [ListedWindow(number: 1, pid: 5, layer: 0, frame: frame),          // cozydev's terminal window
                       ListedWindow(number: 2, pid: 5, layer: 0, frame: frame),          // its window surface
                       ListedWindow(number: 3, pid: 8, layer: 3, frame: frame),          // another app's floating panel
                       ListedWindow(number: 4, pid: 9, layer: 25, frame: frame),         // the menu bar's
                       ListedWindow(number: 5, pid: 5, layer: -2_147_483_623, frame: frame)]   // the background itself
        #expect(Coverage.covering(windows, surfaces: [2, 5]).count == 2)
    }

    /// A click on the desktop moves the windows mostly off the screen and lays WindowManager's overlay over the whole
    /// of it: the desktop is in plain sight, and the background that rested behind the windows is seen again.
    @Test func showingTheDesktopDoesNotRestTheBackground() {
        let windows = [
            ListedWindow(number: 7, pid: 400, owner: "WindowManager", layer: 18, frame: screen),
            ListedWindow(number: 8, pid: 9, owner: "Terminal", layer: 0, frame: CGRect(x: 1450, y: 70, width: 900, height: 880)),
            ListedWindow(number: 9, pid: 10, owner: "Safari", layer: 0, frame: CGRect(x: -1440, y: 70, width: 1500, height: 880)),
        ]
        var rest = CoverRest()
        _ = rest.take(1, enabled: true)
        let resting = rest.take(Coverage.fraction(of: screen, by: Coverage.covering(windows, surfaces: [])), enabled: true)
        #expect(!resting)
    }

    /// The Dock stands in the list at its own level with a frame over the whole screen (seen on macOS 27.2 with
    /// Stage Manager on): it is no window over the desktop.
    @Test func theDockOverTheWholeScreenDoesNotRestTheBackground() {
        let dock = ListedWindow(number: 31, pid: 600, owner: "Dock", layer: 20, frame: screen)
        let terminal = ListedWindow(number: 32, pid: 5, owner: "cozydev", layer: 0, frame: CGRect(x: 221, y: 150, width: 960, height: 600))
        #expect(Coverage.fraction(of: screen, by: Coverage.covering([dock, terminal], surfaces: [])) < 0.75)
    }

    @Test func aBackgroundThatRestsIsSeenAgainOnlyUnderTheLowerLimit() {
        var rest = CoverRest()
        // Between the limits, at 0.8, it stays as it was: resting after 0.9, seen after 0.74.
        let resting = [0.84, 0.9, 0.8, 0.74, 0.8].map { rest.take($0, enabled: true) }
        #expect(resting == [false, true, true, false, false])
    }

    @Test func withRestWhenCoveredOffABackgroundNeverRestsForCover() {
        var rest = CoverRest()
        let resting = [false, true, false].map { rest.take(1, enabled: $0) }
        #expect(resting == [false, true, false])
    }

    @Test func aBackgroundOnAScreenThatIsNotConnectedShowsNothingAndComesBackWithTheScreen() {
        #expect(Coverage.screens(chosen: ["A", "B"], connected: ["A"]) == ["A"])
        #expect(Coverage.screens(chosen: ["B"], connected: ["A"]) == [])
        #expect(Coverage.screens(chosen: ["B"], connected: ["A", "B"]) == ["B"])
        #expect(Coverage.screens(chosen: nil, connected: ["A", "B"]) == ["A", "B"])
    }
}
