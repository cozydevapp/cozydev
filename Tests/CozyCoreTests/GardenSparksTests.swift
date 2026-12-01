import Foundation
import Testing
@testable import CozyCore

/// The sparks of his conjuring, as the garden's box holds them.
@Suite struct GardenSparksTests {
    /// The ring picked, frame by frame, as column and row in the box it was drawn in, 60 × 21: the garden Lighthouse
    /// had when it was picked.
    static let picked: [[[Int]]] = [
        [[54, 11], [49, 6], [37, 2], [23, 2], [11, 6], [6, 11]],
        [[51, 9], [44, 5], [31, 3], [18, 4], [10, 8], [9, 9]],
        [[47, 7], [38, 4], [26, 4], [16, 6], [11, 10], [13, 7]],
        [[42, 6], [33, 4], [22, 5], [15, 8], [13, 10], [18, 6]],
        [[37, 6], [29, 5], [20, 7], [16, 10], [17, 9], [23, 6]],
        [[33, 6], [26, 6], [20, 8], [18, 11], [27, 6]],
        [[30, 7], [24, 7], [21, 10], [20, 10], [24, 8]],
        [[28, 8], [24, 9], [22, 11], [27, 8], [32, 8]],
        [[27, 9], [25, 10], [26, 9], [29, 8], [33, 9]],
        [[28, 10], [27, 11], [27, 10], [29, 9], [30, 9], [32, 10]],
    ]

    @Test func inTheDrawnBoxTheSparksAreThePick() {
        #expect(GardenSparks.frames == 10)
        #expect(GardenSparks.frameSeconds == 1.0 / 12)
        #expect(GardenSparks.reach == 8)
        for (frame, pixels) in Self.picked.enumerated() {
            let got = GardenSparks.pixels(frame: frame, width: 60, height: 21).map { [$0.x, $0.y] }
            #expect(got == pixels, "frame \(frame)")
        }
    }

    @Test func theSparksStayInsideAnyBox() {
        // From the narrowest box a garden has, a ground one point long, to the most one overlay holds, and boxes
        // lower than the ring is tall.
        for (width, height) in [(7, 16), (62, 16), (60, 21), (62, 64), (64, 64), (1, 1), (7, 5), (64, 3)] {
            for frame in 0..<GardenSparks.frames {
                let pixels = GardenSparks.pixels(frame: frame, width: width, height: height)
                #expect(!pixels.isEmpty, "\(width) × \(height), frame \(frame)")
                for pixel in pixels {
                    #expect(
                        (0..<width).contains(pixel.x) && (0..<height).contains(pixel.y),
                        "\(width) × \(height), frame \(frame): \(pixel)")
                }
            }
        }
    }

    @Test func aWiderBoxSpreadsTheRingAndKeepsItsRows() {
        // The ring reaches as far toward each end of a box of another width, on the rows it has from the top.
        let wide = GardenSparks.pixels(frame: 0, width: 64, height: 30)
        #expect(wide.map(\.y) == Self.picked[0].map { $0[1] })
        #expect(wide.map(\.x) == Self.picked[0].map { ($0[0] * 63 + 29) / 59 })
    }

    @Test func thereIsNoSparkOutsideItsFramesOrWithoutABox() {
        for frame in [-1, GardenSparks.frames, .max, .min] {
            #expect(GardenSparks.pixels(frame: frame, width: 60, height: 21).isEmpty, "frame \(frame)")
        }
        for (width, height) in [(0, 21), (60, 0), (-4, 21), (60, -1)] {
            #expect(GardenSparks.pixels(frame: 0, width: width, height: height).isEmpty, "\(width) × \(height)")
        }
    }
}
