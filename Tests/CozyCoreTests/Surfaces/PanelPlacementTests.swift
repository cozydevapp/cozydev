import CoreGraphics
import Foundation
import Testing
@testable import CozyCore

private let visible = CGRect(x: 0, y: 0, width: 1512, height: 950)

private func window(_ number: Int, pid: Int32 = 7, layer: Int = 0) -> ListedWindow {
    ListedWindow(number: number, pid: pid, layer: layer, frame: CGRect(x: 0, y: 0, width: 800, height: 600))
}

/// Where the panel stands beside another app's window, which window it follows, and how often it reads the list.
@Suite struct PanelPlacementTests {
    @Test func thePanelStandsRightWhereThereIsRoomElseLeftElseNowhere() {
        let right = PanelPlacement.place(beside: CGRect(x: 100, y: 100, width: 800, height: 600), in: visible, width: 320, keeping: nil)
        #expect(right?.frame == CGRect(x: 900, y: 100, width: 320, height: 600))
        #expect(right?.side == .right)
        let left = PanelPlacement.place(beside: CGRect(x: 1100, y: 100, width: 400, height: 600), in: visible, width: 320, keeping: nil)
        #expect(left?.frame == CGRect(x: 780, y: 100, width: 320, height: 600))
        #expect(left?.side == .left)
        #expect(PanelPlacement.place(beside: CGRect(x: 100, y: 100, width: 1400, height: 600), in: visible, width: 320, keeping: nil) == nil)
    }

    @Test func thePanelKeepsItsSideWhileThatSideHasRoom() {
        let both = CGRect(x: 500, y: 100, width: 500, height: 600)      // room on either side
        #expect(PanelPlacement.place(beside: both, in: visible, width: 320, keeping: .left)?.side == .left)
        // Pushed against the left edge, the left has no room any more: it goes right.
        #expect(PanelPlacement.place(beside: CGRect(x: 200, y: 100, width: 500, height: 600), in: visible, width: 320, keeping: .left)?.side == .right)
    }

    @Test func aWindowInItsOwnFullScreenLeavesThePanelNoRoom() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(PanelPlacement.place(beside: screen, in: screen, width: 320, keeping: .right) == nil)
    }

    @Test func thePanelIsPlacedOnTheScreenThatShowsMostOfTheWindow() {
        let laptop = (frame: CGRect(x: 0, y: 0, width: 1512, height: 982), visible: CGRect(x: 0, y: 70, width: 1512, height: 880))
        let above = (frame: CGRect(x: 0, y: 982, width: 1920, height: 1080), visible: CGRect(x: 0, y: 982, width: 1920, height: 1055))
        #expect(PanelPlacement.screen(of: CGRect(x: 100, y: 900, width: 800, height: 600), among: [laptop, above]) == above.visible)
        #expect(PanelPlacement.screen(of: CGRect(x: 5000, y: 5000, width: 800, height: 600), among: [laptop, above]) == nil)
    }

    @Test func thePanelIsAsWideAsTheThemesCoreAtItsHeightWithinItsLimits() {
        #expect(PanelPlacement.width(scale: 4.0 / 3, sideBySide: nil) == 320)   // the pond at 876 pt
        #expect(PanelPlacement.width(scale: 1, sideBySide: nil) == 240)         // the crystal, which does not grow
        // Far too small or too large a scale stands at the limits.
        #expect(PanelPlacement.width(scale: 0.1, sideBySide: nil) == PanelPlacement.narrowest)
        #expect(PanelPlacement.width(scale: 4, sideBySide: nil) == PanelPlacement.widest)
        // Side by side gave the rest of the screen, wider than the limit.
        #expect(PanelPlacement.width(scale: 4.0 / 3, sideBySide: 756) == 756)
    }

    @Test func thePanelStaysWithItsWindowWhenAnotherOfTheAppsWindowsComesForward() {
        let target = PanelTarget.choose(onScreen: [window(12), window(11)], isOpen: { _ in true }, pid: 7, held: 11)
        #expect(target == .window(window(11)))
    }

    @Test func thePanelHidesWhileItsWindowIsOffTheScreenAndComesBackWithIt() {
        #expect(PanelTarget.choose(onScreen: [window(12)], isOpen: { $0 == 11 }, pid: 7, held: 11) == .hidden)
        #expect(PanelTarget.choose(onScreen: [window(12), window(11)], isOpen: { _ in true }, pid: 7, held: 11) == .window(window(11)))
    }

    @Test func whenItsWindowClosesThePanelTakesTheAppsFrontmost() {
        #expect(PanelTarget.choose(onScreen: [window(12), window(13)], isOpen: { _ in false }, pid: 7, held: 11) == .window(window(12)))
    }

    @Test func anAppThatStartedAgainIsFollowedUnderItsNewProcess() {
        // The held number was the old process's; the app's windows now belong to process 9.
        #expect(PanelTarget.choose(onScreen: [window(40, pid: 9)], isOpen: { _ in false }, pid: 9, held: 11) == .window(window(40, pid: 9)))
    }

    @Test func aMenuATooltipOrAnotherAppsWindowIsNotTheAppsWindow() {
        #expect(PanelTarget.choose(onScreen: [window(20, layer: 101), window(21, pid: 3)], isOpen: { _ in false }, pid: 7, held: nil) == .gone)
    }

    @Test func thePanelHidesWhileMissionControlIsOpen() {
        let screens = [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 0, y: 982, width: 1920, height: 1080)]
        func shield(owner: String = "WindowManager", layer: Int = 19, frame: CGRect = screens[1]) -> ListedWindow {
            ListedWindow(number: 90, pid: 400, owner: owner, layer: layer, frame: frame)
        }
        #expect(PanelTarget.missionControlIsOpen([window(11), shield()], screens: screens))
        #expect(!PanelTarget.missionControlIsOpen([window(11)], screens: screens))
        // Showing the desktop lays WindowManager's screen at layer 18; another app's window at 19 is not macOS's.
        #expect(!PanelTarget.missionControlIsOpen([shield(layer: 18)], screens: screens))
        #expect(!PanelTarget.missionControlIsOpen([shield(owner: "Dock")], screens: screens))
        // The strip of desktops along the top is WindowManager's too, and smaller than the screen.
        #expect(!PanelTarget.missionControlIsOpen([shield(frame: CGRect(x: 0, y: 854, width: 1512, height: 128))], screens: screens))
    }

    @Test func aWindowInStageManagersStripHidesThePanel() {
        let thumbnail = CGRect(x: -219, y: 500, width: 117, height: 97)
        let target = ListedWindow(number: 11, pid: 7, owner: "Terminal", layer: 0, frame: thumbnail)
        func overlay(owner: String = "WindowManager", frame: CGRect = thumbnail) -> ListedWindow {
            ListedWindow(number: 91, pid: 400, owner: owner, layer: 0, frame: frame)
        }
        #expect(PanelTarget.isInStageManagersStrip(target, in: [overlay(), target]))
        // Read back from the list, a frame may differ in its last fraction of a point.
        #expect(PanelTarget.isInStageManagersStrip(
            target, in: [overlay(frame: thumbnail.offsetBy(dx: 0.25, dy: -0.25)), target]))
        #expect(!PanelTarget.isInStageManagersStrip(target, in: [target]))
        #expect(!PanelTarget.isInStageManagersStrip(target, in: [overlay(owner: "Dock"), target]))
        #expect(!PanelTarget.isInStageManagersStrip(target, in: [overlay(frame: CGRect(x: -219, y: 380, width: 117, height: 97)), target]))
    }

    @Test func theListIsReadWithEveryFrameWhileTheWindowMovesAndSeldomAtRest() {
        let t0 = Date(timeIntervalSinceReferenceDate: 1000)
        var pace = FollowPace()
        pace.saw(CGRect(x: 0, y: 0, width: 800, height: 600), at: t0)
        #expect(!pace.everyFrame(buttonDown: false, appInFront: true, at: t0.addingTimeInterval(1)))
        #expect(pace.everyFrame(buttonDown: true, appInFront: true, at: t0.addingTimeInterval(1)))
        // A button held in another app is not a drag of this window.
        #expect(!pace.everyFrame(buttonDown: true, appInFront: false, at: t0.addingTimeInterval(1)))
        // Moved by the keyboard or a window manager: the frame changed, with no button down.
        let moved = t0.addingTimeInterval(2)
        pace.saw(CGRect(x: 40, y: 0, width: 800, height: 600), at: moved)
        #expect(pace.everyFrame(buttonDown: false, appInFront: false, at: moved.addingTimeInterval(FollowPace.lately / 2)))
        #expect(!pace.everyFrame(buttonDown: false, appInFront: false, at: moved.addingTimeInterval(FollowPace.lately * 1.5)))
    }
}
