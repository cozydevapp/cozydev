import CozyCore
import Foundation
import Testing
@testable import SceneEngine

/// The view's gate between ticks and the GPU: a tick that comes while a frame is in the air draws nothing, and is
/// asked for again when that frame lands, since still and a paused link have no next tick of their own (S1-2).
struct FrameGateTests {
    @Test func aTickWhileAFrameIsInTheAirDrawsNothing() {
        var gate = FrameGate()
        #expect(!gate.isBusy)
        gate.began()
        #expect(gate.isBusy)
        _ = gate.landed()
        #expect(!gate.isBusy)
    }

    @Test func aTickRefusedWhileAFrameWasInTheAirIsAskedForAgainWhenItLands() {
        var gate = FrameGate()
        gate.began()
        gate.refuse()
        let refused = gate.landed()
        #expect(refused)
        gate.began()
        let refusedAgain = gate.landed()
        #expect(!refusedAgain)
    }

    /// A tick turned away while a frame was in the air never looked at its revisions, so a second with one is not
    /// proven at rest: the stats keep its motion, and a starved scene is never told as resting.
    @Test func aBusyGateIsNeverToldAsResting() throws {
        func motion(_ line: String) throws -> String? {
            try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])["motion"] as? String
        }
        func tick(_ stats: inout SceneStats?, _ i: Int, of second: Int, busy: Bool = false, changed: Bool = false) {
            stats?.looked(at: Double(second - 1) + (Double(i) + 0.5) / 24)
            SceneView.count(still: false, busy: busy, changed: changed, in: &stats)
        }
        var stats: SceneStats? = SceneStats(window: 1)
        for i in 0..<24 { tick(&stats, i, of: 1) }
        #expect(try motion(stats!.close(at: 1, motion: "moving", level: "full")) == "resting")

        for i in 0..<23 { tick(&stats, i, of: 2) }
        tick(&stats, 23, of: 2, busy: true)
        #expect(try motion(stats!.close(at: 2, motion: "moving", level: "full")) == "moving")

        for i in 0..<23 { tick(&stats, i, of: 3) }
        tick(&stats, 23, of: 3, changed: true)
        #expect(try motion(stats!.close(at: 3, motion: "moving", level: "full")) == "moving")
    }

    /// A still or alarm tick says nothing of the moving layers: in a second that ends moving it is neither rest nor
    /// change, so a second whose only ticks were still keeps its motion (Neon, 2026-12-21).
    @Test func aStillTickIsNeverToldAsRest() throws {
        var stats: SceneStats? = SceneStats(window: 1)
        for _ in 0..<24 { SceneView.count(still: true, busy: false, changed: false, in: &stats) }
        let line = stats!.close(at: 1, motion: "moving", level: "full")
        let json = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
        #expect(json["motion"] as? String == "moving")
    }
}
