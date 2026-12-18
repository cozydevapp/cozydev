import CoreGraphics
import Foundation
import Testing
@testable import CozyCore

private func entry(_ number: Int, bounds: [String: Any]?) -> [String: Any] {
    var entry: [String: Any] = ["kCGWindowNumber": number, "kCGWindowOwnerPID": 7, "kCGWindowLayer": 0]
    if let bounds { entry["kCGWindowBounds"] = bounds }
    return entry
}

private func bounds(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> NSDictionary {
    ["X": NSNumber(value: x), "Y": NSNumber(value: y), "Width": NSNumber(value: w), "Height": NSNumber(value: h)]
}
private let unframed: NSDictionary = ["kCGWindowNumber": NSNumber(value: 12), "kCGWindowOwnerPID": NSNumber(value: 7)]
private let flat: NSDictionary = [
    "kCGWindowNumber": NSNumber(value: 13), "kCGWindowOwnerPID": NSNumber(value: 7), "kCGWindowBounds": bounds(0, 0, 0, 600)]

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

    /// CoreGraphics hands over NSDictionaries of CFNumbers and CFStrings; they are read as they are (probe 15: bridging
    /// every key of every window cost about 20 ms of CPU a second in a drag) and give the same windows.
    @Test func anAnswerAsCoreGraphicsHandsItOverReadsTheSameWindows() {
        let front: NSDictionary = [
            "kCGWindowNumber": NSNumber(value: Int32(11)), "kCGWindowOwnerPID": NSNumber(value: Int64(7)),
            "kCGWindowLayer": NSNumber(value: Int32(19)), "kCGWindowOwnerName": "WindowManager" as NSString,
            "kCGWindowBounds": bounds(100, 33, 800, 600), "kCGWindowAlpha": NSNumber(value: 1.0)]
        let back: NSDictionary = [
            "kCGWindowNumber": NSNumber(value: 14), "kCGWindowOwnerPID": NSNumber(value: 8), "kCGWindowLayer": NSNumber(value: 3),
            "kCGWindowBounds": bounds(0, 0, 1512, 982)]
        let read = ListedWindow.parse(list: [front, unframed, flat, back], primaryHeight: 982)
        #expect(read.windows == [
            ListedWindow(number: 11, pid: 7, owner: "WindowManager", layer: 19, frame: CGRect(x: 100, y: 349, width: 800, height: 600)),
            ListedWindow(number: 14, pid: 8, layer: 3, frame: CGRect(x: 0, y: 0, width: 1512, height: 982)),
        ])
        #expect(read.gaveFrames)
        // A window framed but flat is left out, and still counts as a frame given; windows without any do not.
        let onlyFlat = ListedWindow.parse(list: [flat], primaryHeight: 982)
        #expect(onlyFlat.windows.isEmpty && onlyFlat.gaveFrames)
        let noFrames = ListedWindow.parse(list: [unframed, unframed], primaryHeight: 982)
        #expect(noFrames.windows.isEmpty && !noFrames.gaveFrames)
        let empty = ListedWindow.parse(list: [], primaryHeight: 982)
        #expect(empty.windows.isEmpty && empty.gaveFrames)
    }

    /// One thing in the answer that is no dictionary and the cast to Swift dictionaries took the whole answer for
    /// nothing: an on-screen answer so read hides the panel, and an all-windows answer so read leaves which windows are
    /// open unknown, so a held window is not let go. The reader does the same.
    @Test func anAnswerHoldingAnythingButWindowsReadsAsNothing() {
        let window: NSDictionary = [
            "kCGWindowNumber": NSNumber(value: 14), "kCGWindowOwnerPID": NSNumber(value: 8), "kCGWindowBounds": bounds(0, 0, 1512, 982)]
        let read = ListedWindow.parse(list: [window, NSNull()], primaryHeight: 982)
        #expect(read.windows.isEmpty && read.gaveFrames)
        #expect(ListedWindow.numbers(list: [window, NSNull()]) == nil)
    }

    /// A held window that is on no screen is told closed from hidden by being in no list at all: every number counts,
    /// framed or not.
    @Test func theNumbersOfEveryWindowAreReadWithOrWithoutAFrame() {
        #expect(ListedWindow.numbers(list: [unframed, flat]) == [12, 13])
        #expect(ListedWindow.numbers(list: []) == [])
    }
}
