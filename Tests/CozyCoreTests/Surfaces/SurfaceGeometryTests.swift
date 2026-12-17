import CoreGraphics
import Testing
@testable import CozyCore

/// Where the window surface's ready places lie, and the turn between AppKit's and the top-left coordinates.
@Suite struct SurfaceGeometryTests {
    @Test func theCornerSitsAtTheBottomRightOfWhatTheDockAndTheMenuBarLeave() throws {
        let visible = CGRect(x: 0, y: 70, width: 1512, height: 880)
        let frame = try #require(SurfaceGeometry.frame(.corner, in: visible))
        let margin = CGFloat(SurfaceGeometry.margin)
        #expect(frame.maxX == visible.maxX - margin)
        #expect(frame.minY == visible.minY + margin)
        #expect(frame.size == SurfaceGeometry.corner)
        #expect(visible.contains(frame))
    }

    @Test func theHalvesShareTheVisibleAreaOfAScreenLeftOfThePrimary() {
        let visible = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        #expect(SurfaceGeometry.frame(.left, in: visible) == CGRect(x: -1920, y: 0, width: 960, height: 1055))
        #expect(SurfaceGeometry.frame(.right, in: visible) == CGRect(x: -960, y: 0, width: 960, height: 1055))
        #expect(SurfaceGeometry.frame(.full, in: visible) == nil)
    }

    @Test func aFrameLeftByHandComesBackOnlyWhereAScreenStillShowsIt() {
        let frame = CGRect(x: 2000, y: 100, width: 420, height: 280)
        let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(SurfaceGeometry.held(frame, on: [laptop]) == nil)
        #expect(SurfaceGeometry.held(frame, on: [laptop, CGRect(x: 1512, y: 0, width: 1920, height: 1080)]) == frame)
    }

    @Test func aFrameFromADamagedFileIsNeverTakenBack() {
        // Its top edge shows on the screen, but it is wider than every screen together, or not a number at all.
        let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(SurfaceGeometry.held(CGRect(x: 100, y: 100, width: 1e20, height: 300), on: [laptop]) == nil)
        #expect(SurfaceGeometry.held(CGRect(x: 100, y: 100, width: CGFloat.infinity, height: 300), on: [laptop]) == nil)
        #expect(SurfaceGeometry.held(CGRect(x: 100, y: 100, width: 420, height: 280), on: [laptop]) != nil)
    }

    @Test func aWindowOnAScreenAboveOrLeftOfThePrimaryIsTurnedToTheRightPlace() {
        // The primary screen is 982 pt high. A window 600 pt high whose top is 1000 pt above the primary's top:
        #expect(ScreenFlip.appKit(fromTopLeft: CGRect(x: 100, y: -1000, width: 800, height: 600), primaryHeight: 982)
            == CGRect(x: 100, y: 1382, width: 800, height: 600))
        // and one on a screen to the left, 200 pt above the primary's top:
        let left = ScreenFlip.appKit(fromTopLeft: CGRect(x: -1920, y: -200, width: 800, height: 600), primaryHeight: 982)
        #expect(left == CGRect(x: -1920, y: 582, width: 800, height: 600))
        #expect(ScreenFlip.topLeft(fromAppKit: left, primaryHeight: 982) == CGRect(x: -1920, y: -200, width: 800, height: 600))
    }
}
