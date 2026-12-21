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
        var stats: SceneStats? = SceneStats(window: 1)
        for _ in 0..<24 { SceneView.count(busy: false, changed: false, in: &stats) }
        #expect(try motion(stats!.close(at: 1, motion: "moving", level: "full")) == "resting")

        for _ in 0..<23 { SceneView.count(busy: false, changed: false, in: &stats) }
        SceneView.count(busy: true, changed: false, in: &stats)
        #expect(try motion(stats!.close(at: 2, motion: "moving", level: "full")) == "moving")

        for _ in 0..<23 { SceneView.count(busy: false, changed: false, in: &stats) }
        SceneView.count(busy: false, changed: true, in: &stats)
        #expect(try motion(stats!.close(at: 3, motion: "moving", level: "full")) == "moving")
    }
}
