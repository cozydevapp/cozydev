import Foundation
import Testing
@testable import CozyCore

@Suite struct MomentPlayerTests {
    /// Each frame is held for its hold, and the moment ends after the sum.
    @Test func playsFramesByHoldsAndEnds() {
        let holds = ManSprites.momentHolds["greet"] ?? []
        #expect(holds.count == ManSprites.moment(.greet).count && holds.count >= 2)
        var player = MomentPlayer()
        #expect(!player.playing && player.frame(at: 10) == nil)
        player.start(.greet, at: 10)
        #expect(player.playing)
        #expect(player.frame(at: 10) == MomentFrame(moment: .greet, frame: 0))
        #expect(player.frame(at: 10 + holds[0] - 0.01) == MomentFrame(moment: .greet, frame: 0))
        #expect(player.frame(at: 10 + holds[0] + 0.01) == MomentFrame(moment: .greet, frame: 1))
        let sum = holds.reduce(0, +)
        #expect(player.frame(at: 10 + sum - 0.01) == MomentFrame(moment: .greet, frame: holds.count - 1))
        #expect(player.frame(at: 10 + sum + 0.01) == nil)
        // A time before its start shows its first frame; one not finite, none.
        #expect(player.frame(at: 9) == MomentFrame(moment: .greet, frame: 0))
        #expect(player.frame(at: .nan) == nil)
        player.stop()
        #expect(!player.playing && player.frame(at: 10) == nil)
    }
}
