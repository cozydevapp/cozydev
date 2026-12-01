import CoreGraphics
import Testing
@testable import CozyCore

@Suite struct TitleBarFillTests {
    let visible = CGRect(x: 0, y: 36, width: 1512, height: 913)

    @Test func aSmallerWindowFillsTheScreenAndRemembersItsFrame() {
        let frame = CGRect(x: 200, y: 150, width: 960, height: 600)
        let step = TitleBarFill.toggle(frame: frame, visible: visible, before: nil)
        #expect(step.frame == visible)
        #expect(step.before == frame)
    }

    @Test func aFilledWindowGoesBackToTheFrameItHadBefore() {
        let before = CGRect(x: 200, y: 150, width: 960, height: 600)
        let step = TitleBarFill.toggle(frame: visible, visible: visible, before: before)
        #expect(step.frame == before)
        #expect(step.before == nil)
    }

    @Test func aWindowThatOpenedFilledGoesToANewWindowsSizeInTheMiddle() {
        // restored from the session already filling the screen, so nothing was remembered
        let step = TitleBarFill.toggle(frame: visible, visible: visible, before: nil)
        #expect(step.frame == CGRect(x: 276, y: 192.5, width: 960, height: 600))
        #expect(step.before == nil)
    }

    @Test func withinAPointOfTheScreenCountsAsFilled() {
        let nearly = visible.insetBy(dx: 0.5, dy: 0.5)
        let step = TitleBarFill.toggle(frame: nearly, visible: visible, before: nil)
        #expect(step.frame.width == 960)
    }

    @Test func aRememberedFrameOffTheScreenIsNotUsed() {
        // the window moved to another, smaller screen since
        let before = CGRect(x: 3000, y: 150, width: 960, height: 600)
        let step = TitleBarFill.toggle(frame: visible, visible: visible, before: before)
        #expect(visible.contains(step.frame))
    }

    @Test func onAScreenSmallerThanANewWindowItTakesTheScreen() {
        let small = CGRect(x: 0, y: 0, width: 800, height: 500)
        let step = TitleBarFill.toggle(frame: small, visible: small, before: nil)
        #expect(step.frame == small)
    }
}
