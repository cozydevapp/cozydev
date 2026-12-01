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
}
