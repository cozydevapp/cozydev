import Foundation
import Testing
@testable import CozyCore

@Suite struct GlyphConditionsTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func world(sky: SkyKind = .clear) -> WorldSnapshot {
        let pos = SkyPosition(elevation: 30, azimuth: 180)
        return WorldSnapshot(
            date: Self.now, sun: pos, arc: nil,
            moon: MoonState(position: SkyPosition(elevation: -10, azimuth: 0), illumination: 0.3, isWaxing: true),
            nightness: 0, sky: sky, greyness: 0, cover: 0.3, temperature: 10, wind: 0,
            precipitation: 0, storm: false, stormAmount: 0, aurora: 0, events: [], skyDays: [],
            occasion: nil, activity: .work, rainbow: false, comet: nil, iss: nil, fullMoon: false)
    }

    private func conditions(_ signals: SceneSignals = SceneSignals(), sky: SkyKind = .clear) -> GlyphConditions {
        GlyphConditions(world: world(sky: sky), signals: signals, at: Self.now)
    }

    private func asking(waited: TimeInterval) -> SceneSignals {
        var signals = SceneSignals()
        signals.waiting = .asking
        signals.waitingSince = Self.now.addingTimeInterval(-waited)
        return signals
    }

    @Test func anotherTabsQuestionIsTheWindowsQuestion() {
        var signals = SceneSignals()
        signals.beckon = Beckon(x: 100, light: .asking, since: Self.now, moving: true)
        #expect(signals.waiting == .none)
        #expect(conditions(signals).holds(["asking"]))
        #expect(!conditions(signals).holds(["urgent"]))
    }

    @Test func anUrgentQuestionIsStillAQuestion() {
        let c = conditions(asking(waited: SceneSignals.urgentAfter + 1))
        #expect(c.holds(["asking", "urgent"]))
    }

    @Test func aQuestionIsNotUrgentUntilItHasWaitedItsTime() {
        let c = conditions(asking(waited: SceneSignals.urgentAfter - 1))
        #expect(c.holds(["asking", "!urgent"]))
    }

    @Test func rainIsNotSnow() {
        #expect(conditions(sky: .rain).holds(["rain", "!snow"]))
        #expect(conditions(sky: .snow).holds(["snow", "!rain"]))
        #expect(conditions(sky: .thunder).holds(["rain"]))
    }

    @Test func anAtomTheEngineDoesNotKnowNeverHolds() {
        #expect(!conditions().holds(["lit"]))
        #expect(!conditions().holds(["!lit"]))
    }

    @Test func aNegatedAtomHoldsWhenItsAtomDoesNot() {
        #expect(conditions().holds(["!asking"]))
        #expect(!conditions(asking(waited: 0)).holds(["!asking"]))
    }

    @Test func aFinishedCompactionNoLongerHoldsCompacting() {
        var signals = SceneSignals()
        signals.compactingSince = Self.now.addingTimeInterval(-30)
        #expect(conditions(signals).holds(["compacting"]))
        signals.compactedAt = Self.now.addingTimeInterval(-5)
        #expect(!conditions(signals).holds(["compacting"]))
        #expect(conditions(signals).holds(["!compacting"]))
    }

    @Test func aConditionHoldsWhileItsNumberLiesInItsSpan() {
        func waited(_ minutes: Double) -> GlyphConditions {
            var signals = SceneSignals()
            signals.waitedSince = Self.now.addingTimeInterval(-minutes * 60)
            return conditions(signals)
        }
        for (minutes, inside) in [(4.0, false), (5, true), (30, true), (45, true), (46, false)] {
            #expect(waited(minutes).holds(["in:waited:5:45"]) == inside, "\(minutes) minutes")
            #expect(waited(minutes).holds(["!in:waited:5:45"]) == !inside, "\(minutes) minutes")
        }
        #expect(GlyphConditions.knows("in:waited:5:45"))
        #expect(!GlyphConditions.knows("in:hunger:0:1"))
        #expect(!GlyphConditions.knows("in:waited:9:3"))
    }
}
