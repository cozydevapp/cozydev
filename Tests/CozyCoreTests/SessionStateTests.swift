import CoreGraphics
import Foundation
import Testing
@testable import CozyCore

@Suite struct SessionStateTests {
    let twoWindows = SessionState(windows: [
        WindowState(
            frame: CGRect(x: 10, y: 20, width: 960, height: 600),
            tabs: [
                TabState(title: "zsh", customName: nil, pwd: "/tmp"),
                TabState(title: "claude", customName: "mine", pwd: "/Users/a/cozydev"),
            ],
            selectedIndex: 1),
        WindowState(
            frame: nil,
            tabs: [TabState(title: "", customName: nil, pwd: nil)],
            selectedIndex: 0),
    ])

    @Test func roundTrip() {
        #expect(SessionState.decode(twoWindows.encoded()) == twoWindows)
    }

    @Test func laterVersionIsRefused() {
        #expect(SessionState.decode(Data(#"{"version": 2, "windows": []}"#.utf8)) == nil)
    }

    @Test func halfWrittenIsRefused() {
        let data = twoWindows.encoded()
        #expect(SessionState.decode(data.prefix(20)) == nil)
    }

    @Test func emptyFileIsRefused() {
        #expect(SessionState.decode(Data()) == nil)
    }

    @Test func missingDirectoryFallsBackHome() {
        #expect(Restore.directory(for: "/gone", home: "/Users/a", isDirectory: { _ in false }) == "/Users/a")
    }

    @Test func nilPwdIsHome() {
        #expect(Restore.directory(for: nil, home: "/Users/a", isDirectory: { _ in true }) == "/Users/a")
        #expect(Restore.directory(for: "", home: "/Users/a", isDirectory: { _ in true }) == "/Users/a")
    }

    @Test func existingDirectoryIsKept() {
        #expect(Restore.directory(for: "/tmp", home: "/Users/a", isDirectory: { $0 == "/tmp" }) == "/tmp")
    }

    @Test func selectedIndexOutOfRangeIsClamped() {
        let window = WindowState(
            frame: nil,
            tabs: [TabState(title: "a", customName: nil, pwd: nil), TabState(title: "b", customName: nil, pwd: nil)],
            selectedIndex: 7)
        let strip = Restore.strip(from: window, makeID: { UUID() })
        #expect(strip.selectedIndex == 1)

        let negative = WindowState(frame: nil, tabs: window.tabs, selectedIndex: -3)
        #expect(Restore.strip(from: negative, makeID: { UUID() }).selectedIndex == 0)
    }

    @Test func stripKeepsTitlesNamesAndDirectories() {
        let strip = Restore.strip(from: twoWindows.windows[0], makeID: { UUID() })
        #expect(strip.tabs.map(\.title) == ["zsh", "claude"])
        #expect(strip.tabs.map(\.customName) == [nil, "mine"])
        #expect(strip.tabs.map(\.pwd) == ["/tmp", "/Users/a/cozydev"])
        #expect(strip.tabs.map(\.displayName) == ["zsh", "mine"])
        #expect(strip.selectedIndex == 1)
    }

    @Test func windowStateFromAStripRestoresToTheSameTabs() {
        let tabs = [
            Tab(title: "zsh", pwd: "/tmp"),
            Tab(title: "claude", customName: "mine", pwd: "/Users/a"),
            Tab(title: ""),
        ]
        let live = TabStrip(tabs: tabs, selectedID: tabs[1].id)
        let saved = WindowState(strip: live, frame: CGRect(x: 1, y: 2, width: 3, height: 4))
        #expect(saved.selectedIndex == 1)
        #expect(saved.frame == CGRect(x: 1, y: 2, width: 3, height: 4))
        let back = Restore.strip(from: saved, makeID: { UUID() })
        #expect(back.tabs.map(\.title) == tabs.map(\.title))
        #expect(back.tabs.map(\.customName) == tabs.map(\.customName))
        #expect(back.tabs.map(\.pwd) == tabs.map(\.pwd))
        #expect(back.selectedIndex == 1)
    }

    @Test func emptyWindowGivesEmptyStrip() {
        let strip = Restore.strip(from: WindowState(frame: nil, tabs: [], selectedIndex: 0), makeID: { UUID() })
        #expect(strip.tabs.isEmpty)
        #expect(strip.selectedID == nil)
    }

    // MARK: Frames

    let main = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let right = CGRect(x: 1440, y: 0, width: 2560, height: 1415)

    @Test func frameOnAScreenIsKept() {
        let onMain = CGRect(x: 100, y: 100, width: 960, height: 600)
        #expect(Restore.frame(onMain, screens: [main, right]) == onMain)
        let onRight = CGRect(x: 2000, y: 300, width: 960, height: 600)
        #expect(Restore.frame(onRight, screens: [main, right]) == onRight)
    }

    @Test func frameOffEveryScreenMovesOntoTheMainScreen() {
        // The window was on a monitor to the right that is unplugged now.
        let gone = CGRect(x: 2000, y: 300, width: 960, height: 600)
        let moved = Restore.frame(gone, screens: [main])
        #expect(moved?.size == gone.size)
        #expect(moved.map(main.contains) == true)
    }

    @Test func frameBarelyOnAScreenCountsAsOff() {
        // Only a sliver of 4 points reaches the main screen.
        let sliver = CGRect(x: 1436, y: 100, width: 960, height: 600)
        let moved = Restore.frame(sliver, screens: [main])
        #expect(moved.map(main.contains) == true)
    }

    @Test func frameLargerThanTheMainScreenIsShrunkOntoIt() {
        let huge = CGRect(x: 3000, y: 0, width: 2560, height: 1415)
        let moved = Restore.frame(huge, screens: [main])
        #expect(moved == main)
    }

    @Test func noScreensOrNoSizeGivesNoFrame() {
        #expect(Restore.frame(CGRect(x: 0, y: 0, width: 960, height: 600), screens: []) == nil)
        #expect(Restore.frame(CGRect(x: 0, y: 0, width: 0, height: 600), screens: [main]) == nil)
        #expect(Restore.frame(CGRect(x: CGFloat.nan, y: 0, width: 960, height: 600), screens: [main]) == nil)
    }

    // MARK: Which launches keep the session

    @Test func plainLaunchRestoresAndSaves() {
        let policy = SessionPolicy(arguments: ["/Applications/cozydev.app/Contents/MacOS/cozydev"], environment: [:])
        #expect(policy == SessionPolicy(restores: true, saves: true))
        let finder = SessionPolicy(arguments: ["cozydev", "-psn_0_12345"], environment: [:])
        #expect(finder == SessionPolicy(restores: true, saves: true))
    }

    @Test func commandLaunchNeverSavesAndRestoresOnlyFromATestFolder() {
        let args = ["cozydev", "--command=/bin/sh -c true"]
        #expect(SessionPolicy(arguments: args, environment: [:]) == SessionPolicy(restores: false, saves: false))
        #expect(
            SessionPolicy(arguments: args, environment: ["COZYDEV_STATE_DIR": "/tmp/s"])
                == SessionPolicy(restores: true, saves: false))
    }

    @Test func openTabsReplacesTheSession() {
        let env = ["COZYDEV_OPEN_TABS": "3", "COZYDEV_STATE_DIR": "/tmp/s"]
        #expect(SessionPolicy(arguments: ["cozydev"], environment: env) == SessionPolicy(restores: false, saves: false))
    }

    @Test func shotRestoresButNeverSaves() {
        let env = ["COZYDEV_SHOT": "/tmp/shot.png"]
        #expect(SessionPolicy(arguments: ["cozydev"], environment: env) == SessionPolicy(restores: true, saves: false))
    }

    @Test func stateFolderDefaultsToApplicationSupport() {
        let home = URL(fileURLWithPath: "/Users/a")
        #expect(
            SessionPolicy.directory(environment: [:], home: home).path
                == "/Users/a/Library/Application Support/cozydev")
        #expect(SessionPolicy.directory(environment: ["COZYDEV_STATE_DIR": "/tmp/s"], home: home).path == "/tmp/s")
        #expect(
            SessionPolicy.directory(environment: ["COZYDEV_STATE_DIR": ""], home: home).path
                == "/Users/a/Library/Application Support/cozydev")
    }
}
