import CoreGraphics
import Testing
@testable import CozyCore

private func entry(_ number: Int, bounds: [String: Any]?) -> [String: Any] {
    var entry: [String: Any] = ["kCGWindowNumber": number, "kCGWindowOwnerPID": 7, "kCGWindowLayer": 0]
    if let bounds { entry["kCGWindowBounds"] = bounds }
    return entry
}

/// The window list as CoreGraphics answers it, read into AppKit's coordinates.
@Suite struct WindowListTests {
    @Test func aListedWindowIsTurnedFromTheTopLeftToAppKitsCoordinates() {
        let answer = [entry(11, bounds: ["X": 100.0, "Y": 33.0, "Width": 800.0, "Height": 600.0])]
        let read = ListedWindow.parse(answer, primaryHeight: 982)
        #expect(read.windows == [ListedWindow(number: 11, pid: 7, layer: 0, frame: CGRect(x: 100, y: 349, width: 800, height: 600))])
        #expect(read.gaveFrames)
    }

    @Test func aWindowWhoseFrameIsNotFiniteOrHasNoSizeIsLeftOut() {
        let answer = [entry(1, bounds: ["X": Double.nan, "Y": 0.0, "Width": 800.0, "Height": 600.0]),
                      entry(2, bounds: ["X": 0.0, "Y": 0.0, "Width": 0.0, "Height": 600.0]),
                      entry(3, bounds: ["X": 0.0, "Y": 0.0, "Width": 800.0, "Height": 600.0])]
        #expect(ListedWindow.parse(answer, primaryHeight: 982).windows.map(\.number) == [3])
    }

    @Test func aListThatHoldsWindowsAndNoFramesSaysSo() {
        let read = ListedWindow.parse([entry(1, bounds: nil), entry(2, bounds: nil)], primaryHeight: 982)
        #expect(read.windows.isEmpty)
        #expect(!read.gaveFrames)
        // No windows at all is an empty desktop, not a list that fails.
        #expect(ListedWindow.parse([], primaryHeight: 982).gaveFrames)
    }

    @Test func theOwnersNameIsKeptForTellingMacOSsOwnWindows() {
        var shield = entry(5, bounds: ["X": 0.0, "Y": 0.0, "Width": 1512.0, "Height": 982.0])
        shield["kCGWindowOwnerName"] = "WindowManager"
        shield["kCGWindowLayer"] = 19
        let read = ListedWindow.parse([shield], primaryHeight: 982)
        #expect(read.windows.map(\.owner) == ["WindowManager"])
        #expect(read.windows.map(\.layer) == [19])
    }
}
