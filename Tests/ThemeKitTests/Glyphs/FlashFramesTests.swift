import SceneEngine
import Testing
@testable import ThemeKit

/// The flash judge over rendered frames: WCAG 2.3.1's three flashes a second over the standard's area, counted as the
/// flash gate counts them, at one pixel a point and 24 frames a second.
@Suite struct FlashFramesTests {
    /// 48 frames of a 960 × 600 window, black but for a `width` × `height` box at its left top that is white on the
    /// frames `white` says.
    static func frames(width: Int, height: Int, white: (Int) -> Bool) -> [RGBAImage] {
        (0..<48).map { tick in
            var pixels = [UInt8](repeating: 0, count: 960 * 600 * 4)
            for i in stride(from: 3, to: pixels.count, by: 4) { pixels[i] = 255 }
            if white(tick) {
                for y in 0..<height {
                    for x in 0..<width {
                        let i = (y * 960 + x) * 4
                        pixels[i] = 255
                        pixels[i + 1] = 255
                        pixels[i + 2] = 255
                    }
                }
            }
            return RGBAImage(width: 960, height: 600, pixels: pixels)
        }
    }

    @Test func halfTheWindowGoingWhiteAndBlackSixTimesASecondIsRefused() {
        let frames = Self.frames(width: 480, height: 600) { $0 / 2 % 2 == 0 }
        #expect(FlashFrames.judge(frames, scale: 1, perSecond: 24) != nil)
    }

    @Test func theSameFlickerOverASmallPatchIsSafe() {
        let frames = Self.frames(width: 100, height: 100) { $0 / 2 % 2 == 0 }
        #expect(FlashFrames.judge(frames, scale: 1, perSecond: 24) == nil)
    }

    @Test func aSlowPulseOnceASecondIsSafe() {
        let frames = Self.frames(width: 480, height: 600) { $0 % 24 < 12 }
        #expect(FlashFrames.judge(frames, scale: 1, perSecond: 24) == nil)
    }
}
