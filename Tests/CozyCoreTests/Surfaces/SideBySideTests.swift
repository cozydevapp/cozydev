import CoreGraphics
import Foundation
import Testing
@testable import CozyCore

private let visible = CGRect(x: 0, y: 53, width: 1512, height: 896)

/// Another app's window as the tests need it: it stands on a screen of a given width and clamps a size so it stays on
/// that screen at the origin it has, can round a height down by a point as some apps do, can be told to fail its nth
/// write or every write from the nth on, and counts its writes.
private final class FakeWindow: MovableWindow {
    private(set) var frame: CGRect?
    let canMove: Bool
    let canResize: Bool
    let isFullScreen: Bool
    private(set) var writes = 0
    private let screenWidth: Double
    private let roundsHeightDown: Bool
    private let failsWrite: Int?
    private let failsFromWrite: Int?

    init(frame: CGRect? = CGRect(x: 222, y: 100, width: 1067, height: 817), screenWidth: Double = 1512,
         roundsHeightDown: Bool = false, failsWrite: Int? = nil, failsFromWrite: Int? = nil,
         canMove: Bool = true, canResize: Bool = true, fullScreen: Bool = false) {
        self.frame = frame
        self.screenWidth = screenWidth
        self.roundsHeightDown = roundsHeightDown
        self.failsWrite = failsWrite
        self.failsFromWrite = failsFromWrite
        self.canMove = canMove
        self.canResize = canResize
        isFullScreen = fullScreen
    }

    /// Counts the write and says whether it is taken.
    private func takes() -> Bool {
        writes += 1
        if writes == failsWrite { return false }
        if let failsFromWrite, writes >= failsFromWrite { return false }
        return frame != nil
    }

    func set(size: CGSize) -> Bool {
        guard takes(), var now = frame else { return false }
        // The kept origin is AppKit's bottom left: a height rounded down keeps it.
        now.size = CGSize(width: max(0, min(size.width, screenWidth - now.minX)),
                          height: roundsHeightDown ? size.height - 1 : size.height)
        frame = now
        return true
    }

    func set(origin: CGPoint) -> Bool {
        guard takes(), var now = frame else { return false }
        now.origin = origin
        frame = now
        return true
    }
}

/// Side by side lays another app's window on the left half of its screen through writes that may be cut short, and
/// puts it back.
@Suite struct SideBySideTests {
    @Test func cozydevStandsBesideTheFrameTheWindowReallyGot() {
        // The probe's case: 756 x 896 asked for, 756 x 895 given.
        let window = FakeWindow(frame: CGRect(x: 222, y: 100, width: 1067, height: 817), screenWidth: 1512, roundsHeightDown: true)
        let outcome = SideBySide.place(window, at: SideBySide.left(of: visible))
        #expect(outcome == .placed(actual: CGRect(x: 0, y: 53, width: 756, height: 895),
                                   before: CGRect(x: 222, y: 100, width: 1067, height: 817)))
        #expect(SideBySide.rest(of: visible, beside: CGRect(x: 0, y: 53, width: 756, height: 895)) == 756)
    }

    @Test func aWindowAtTheScreensEdgeStillGetsItsWidthBecauseItIsSizedAgainOnceMoved() {
        // At x 1000 on a screen 1512 wide the first size can only reach 512; moved to 0, the second reaches 756.
        let window = FakeWindow(frame: CGRect(x: 1000, y: 100, width: 400, height: 600), screenWidth: 1512)
        guard case .placed(let actual, _) = SideBySide.place(window, at: SideBySide.left(of: visible)) else {
            Issue.record("not placed"); return
        }
        #expect(actual.width == 756)
    }

    @Test func aWindowThatCannotBeChangedIsNotWrittenTo() {
        for window in [FakeWindow(canResize: false), FakeWindow(canMove: false), FakeWindow(fullScreen: true), FakeWindow(frame: nil)] {
            guard case .refused = SideBySide.place(window, at: SideBySide.left(of: visible)) else {
                Issue.record("written to"); continue
            }
            #expect(window.writes == 0)
        }
    }

    @Test func aWriteThatFailsOnTheWayPutsTheFrameBackOnce() {
        let before = CGRect(x: 222, y: 100, width: 1067, height: 817)
        let window = FakeWindow(frame: before, screenWidth: 1512, failsWrite: 2)       // the move
        guard case .failed(restored: true, _) = SideBySide.place(window, at: SideBySide.left(of: visible)) else {
            Issue.record("the failure was not told, or the frame not put back"); return
        }
        #expect(window.frame == before)
    }

    @Test func anAppThatStopsAnsweringLeavesTheWindowWhereTheLastWriteLeftItAndSaysSo() {
        let window = FakeWindow(frame: CGRect(x: 222, y: 100, width: 1067, height: 817), screenWidth: 1512, failsFromWrite: 2)
        guard case .failed(restored: false, _) = SideBySide.place(window, at: SideBySide.left(of: visible)) else {
            Issue.record("no failure told"); return
        }
        // One try to put it back, and no more: the first size, the failed move, and at most the three writes of the try.
        #expect(window.writes <= 5)
    }

    @Test func putBackLaysTheWindowWhereItStood() {
        let before = CGRect(x: 222, y: 100, width: 1067, height: 817)
        let window = FakeWindow(frame: CGRect(x: 0, y: 53, width: 756, height: 895), screenWidth: 1512)
        _ = SideBySide.putBack(window, to: before)
        #expect(window.frame == before)
    }

    @Test func aWindowThatTookTheWritesButStandsElsewhereIsNotPutBack() {
        // Its old place no longer fits: the screen is narrower now, so the window keeps a smaller width.
        let before = CGRect(x: 222, y: 100, width: 1067, height: 817)
        let window = FakeWindow(frame: CGRect(x: 0, y: 53, width: 756, height: 895), screenWidth: 1000)
        guard case .failed = SideBySide.putBack(window, to: before) else {
            Issue.record("a window that stands elsewhere was told it is back"); return
        }
    }

    @Test func withoutThePermissionTheCommandAsksOnceThenExplainsAndNeverRuns() {
        #expect(SideBySide.step(trusted: false, askedBefore: false) == .ask)
        #expect(SideBySide.step(trusted: false, askedBefore: true) == .explain)
        #expect(SideBySide.step(trusted: true, askedBefore: false) == .run)
        #expect(SideBySide.step(trusted: true, askedBefore: true) == .run)
    }

    @Test func theWindowThatWasPlacedIsFoundAgainInTheListByItsFrame() {
        let placed = CGRect(x: 0, y: 53, width: 756, height: 895)
        let windows = [ListedWindow(number: 30, pid: 7, layer: 0, frame: CGRect(x: 300, y: 300, width: 600, height: 400)),
                       ListedWindow(number: 31, pid: 7, layer: 0, frame: placed.offsetBy(dx: 0.5, dy: 0)),
                       ListedWindow(number: 32, pid: 9, layer: 0, frame: placed)]
        #expect(SideBySide.find(placed, pid: 7, in: windows)?.number == 31)
        #expect(SideBySide.find(placed, pid: 4, in: windows) == nil)
    }
}
