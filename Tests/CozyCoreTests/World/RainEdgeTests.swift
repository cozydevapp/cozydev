import Foundation
import Testing
@testable import CozyCore

@Suite struct RainEdgeTests {
    @Test func keptIsAllWithoutAnEdge() {
        #expect(RainEdge.kept(atX: 0, textRight: nil) == 1)
    }

    @Test func keptThinsOverTheFade() {
        func kept(_ x: Double) -> Double { RainEdge.kept(atX: x, textRight: 720) }
        #expect(abs(kept(700)) < 1e-9)
        #expect(abs(kept(720)) < 1e-9)
        // Halfway through the 56 points of the fade a smoothstep is at a half.
        #expect(abs(kept(748) - 0.5) < 1e-9)
        #expect(abs(kept(776) - 1) < 1e-9)
        #expect(abs(kept(900) - 1) < 1e-9)
        // No rain where the place or the edge is not a number.
        #expect(RainEdge.kept(atX: .nan, textRight: 720) == 0)
        #expect(RainEdge.kept(atX: .infinity, textRight: 720) == 0)
        #expect(RainEdge.kept(atX: 800, textRight: .nan) == 0)
        #expect(RainEdge.kept(atX: 800, textRight: -.infinity) == 0)
        #expect(RainEdge.kept(atX: .nan, textRight: nil) == 0)
    }

    @Test func leftIsHeldToTheWindow() {
        #expect(RainEdge.left(textRight: nil, width: 960) == nil)
        #expect(RainEdge.left(textRight: 720, width: 960) == 720)
        #expect(RainEdge.left(textRight: 2000, width: 960) == 960)
        #expect(RainEdge.left(textRight: -5, width: 960) == 0)
    }
}
