import Foundation
import Testing
@testable import CozyCore

/// A free mark's eight bytes: what is packed comes back, each part as near as its bits hold it.
@Suite struct GlyphFreeMarkTests {
    @Test func aMarkComesBackAsItWasPacked() {
        // Places to a quarter point; sizes over the whole range, finest where marks are small; angles over a turn.
        for (fromRight, y) in [(0.0, 0.0), (17.25, 3.5), (383.75, 1535.0), (511.75, 2047.75)] {
            let mark = GlyphFreeMark(
                fromRight: fromRight, y: y, size: 2, mark: .square, angle: 0, ink: 4095, alpha: 1, add: true, weight: 7)
            var data = Data([0xaa])
            mark.append(to: &data)
            let back = GlyphFreeMark.at(0, in: data.dropFirst())
            #expect(back == mark)
            #expect(back.fromRight == fromRight && back.y == y)
            #expect(back.mark == .square && back.ink == 4095 && back.alpha == 1 && back.add && back.weight == 7)
        }
        for step in 1...3200 {
            let size = Double(step) / 100
            let back = GlyphFreeMark(
                fromRight: 1, y: 1, size: size, mark: .dot, angle: 0, ink: 0, alpha: 0.4, add: false, weight: 3).size
            if size < 1.5 {
                #expect(abs(back - size) <= 0.03, "\(size) pt came back as \(back)")
            } else {
                #expect(abs(back - size) <= 0.02 * size, "\(size) pt came back as \(back)")
            }
        }
        for step in -400...400 {
            let angle = Double(step) / 50
            let back = GlyphFreeMark(
                fromRight: 1, y: 1, size: 3, mark: .lens, angle: angle, ink: 2, alpha: 0, add: false, weight: 0).angle
            // The difference taken round the turn, as a lens turned a whole turn is the same lens.
            let turn = 2 * Double.pi
            let off = abs((back - angle).truncatingRemainder(dividingBy: turn))
            #expect(min(off, turn - off) <= turn / 256 / 2 + 1e-12, "\(angle) rad came back as \(back)")
        }
    }
}
