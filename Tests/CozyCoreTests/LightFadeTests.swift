import Testing
import Foundation
@testable import CozyCore

/// A light's share of itself as its condition comes and goes: linear over the fade, eased by smoothstep.
@Suite struct LightFadeTests {
    @Test func aSettledFadeIsWhereItsConditionSays() {
        let on = LightFade(holds: true)
        #expect(on.presence == 1 && on.eased == 1)
        let off = LightFade(holds: false)
        #expect(off.presence == 0 && off.eased == 0)
    }

    @Test func itMovesByElapsedOverFade() {
        var f = LightFade(holds: false)
        f.step(holds: true, elapsed: 1, fade: 4)
        #expect(f.presence == 0.25 && abs(f.eased - 0.15625) < 1e-12)
        f.step(holds: true, elapsed: 0, fade: 4)
        #expect(f.presence == 0.25)
        f.step(holds: true, elapsed: 3, fade: 4)
        #expect(f.presence == 1)
        f.step(holds: false, elapsed: 2, fade: 4)
        #expect(f.presence == 0.5 && f.eased == 0.5)
    }

    @Test func aFadeOfNoneTurnsAtOnce() {
        for elapsed in [0, 1.0 / 24, 1, 30] {
            var f = LightFade(holds: false)
            f.step(holds: true, elapsed: elapsed, fade: 0)
            #expect(f.presence == 1, "elapsed \(elapsed)")
        }
        var g = LightFade(holds: true)
        g.step(holds: false, elapsed: 1.0 / 24, fade: 0)
        #expect(g.presence == 0)
    }

    @Test func aJumpOfTheSecondsSettlesIt() {
        for elapsed: Double in [-5, .nan, 61, .infinity, -.infinity] {
            var f = LightFade(holds: false)
            f.step(holds: true, elapsed: elapsed, fade: 4)
            #expect(f.presence == 1, "elapsed \(elapsed)")
            f.step(holds: false, elapsed: elapsed, fade: 4)
            #expect(f.presence == 0, "elapsed \(elapsed)")
        }
        var f = LightFade(holds: false)
        f.step(holds: true, elapsed: 60, fade: 30)
        #expect(f.presence == 1)
        f.step(holds: false, elapsed: 15, fade: 30)
        #expect(f.presence == 0.5)
    }
}
