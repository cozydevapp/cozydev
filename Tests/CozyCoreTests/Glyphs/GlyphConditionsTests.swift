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

    @Test func anEventFiredByNameWinsWhenItIsTheLater() {
        let owl = GlyphTimedEvent(name: "owl", every: 240)
        var signals = SceneSignals()
        signals.commitAt = Self.now.addingTimeInterval(-10)
        signals.fired["commit"] = Self.now.addingTimeInterval(-20)
        func stamp(_ name: String) -> Date? {
            GlyphConditions(world: world(), signals: signals, at: Self.now, events: [owl]).stamp(named: name)
        }
        #expect(stamp("commit") == Self.now.addingTimeInterval(-10))
        signals.fired["commit"] = Self.now.addingTimeInterval(-5)
        #expect(stamp("commit") == Self.now.addingTimeInterval(-5))
        // The theme's own event comes at its own moments, and a firing after the latest of them wins.
        let own = owl.stamp(at: Self.now)
        #expect(own != nil && stamp("owl") == own)
        signals.fired["owl"] = Self.now
        #expect(stamp("owl") == Self.now)
        // A new work day is an event.
        signals.newDayAt = Self.now.addingTimeInterval(-60)
        #expect(stamp("newDay") == Self.now.addingTimeInterval(-60))
        // A name nobody gives has no stamp until it is fired.
        #expect(stamp("fox") == nil)
    }

    @Test func aThemeThatSeesNoSkySeesNoMeteor() {
        // A dark, clear night under the Perseids' peak over Stockholm, asked each second of ten minutes.
        let peak = Meteors.peak(of: Meteors.showers.first { $0.name == "Perseids" }!, year: 2026)
        var night = world()
        night.nightness = 1
        night.cover = 0
        func meteors(sky: Double) -> Set<Date> {
            Set((0..<600).compactMap { s in
                let date = peak.addingTimeInterval(Double(s))
                return GlyphConditions(world: night, signals: SceneSignals(), at: date, sky: sky).stamp(named: "meteor")
            })
        }
        #expect(!meteors(sky: 1).isEmpty)
        #expect(meteors(sky: 0).isEmpty)
    }

    /// A globe seen from space sees the showers whatever the hour and the weather at the place: at Stockholm's noon on
    /// the Perseids' peak under a full cover, `meteorBelow` falls within ten minutes and the place's own `meteor` never.
    @Test func meteorsFromAboveFallAtNoonUnderCloud() {
        let noon = ISO8601DateFormatter().date(from: "2026-08-13T10:50:00Z")!
        var day = world(sky: .cloudy)
        day.nightness = 0
        day.cover = 1
        func stamps(_ name: String) -> Set<Date> {
            Set((0..<600).compactMap { s in
                let date = noon.addingTimeInterval(Double(s))
                return GlyphConditions(world: day, signals: SceneSignals(), at: date, sky: 1).stamp(named: name)
            })
        }
        #expect(!stamps("meteorBelow").isEmpty)
        #expect(stamps("meteor").isEmpty)
    }

    /// A failed turn is a finish too: a theme without the word `failed` shows it as one, and a theme that draws the
    /// failure itself keeps its calm finish to `done,!failed`.
    @Test func aFailureIsDoneTooSoAThemeWithoutTheWordShowsItAsAFinish() {
        var signals = SceneSignals()
        signals.waiting = .done
        signals.waitingSince = Self.now
        signals.failed = true
        let c = conditions(signals)
        #expect(c.holds(["done"]))
        #expect(c.holds(["failed"]))
        #expect(!c.holds(["done", "!failed"]))
        // A mark of failure on a wait that is no longer done is no failure.
        signals.waiting = .none
        #expect(!conditions(signals).holds(["failed"]))
    }

    /// A session that rests against the usage limit has not finished, nor failed: the limit is a word of its own.
    @Test func theLimitIsNeitherDoneNorFailed() {
        var signals = SceneSignals()
        signals.limitedSince = Self.now.addingTimeInterval(-60)
        let c = conditions(signals)
        #expect(c.holds(["limited"]))
        #expect(c.holds(["!done", "!failed"]))
        #expect(!conditions().holds(["limited"]))
    }

    /// A session that works and has said nothing for ten minutes is stalled; the word reads the number `quiet`, so
    /// a pinned quiet moves it with no stamp at all.
    @Test func aSessionIsStalledFromTenQuietMinutes() {
        func quiet(_ seconds: TimeInterval) -> GlyphConditions {
            var signals = SceneSignals()
            signals.quietSince = Self.now.addingTimeInterval(-seconds)
            return conditions(signals)
        }
        #expect(!quiet(9 * 60 + 59).holds(["stalled"]))
        #expect(quiet(10 * 60).holds(["stalled"]))
        #expect(!conditions().holds(["stalled"]))
        var pinned = SceneSignals()
        pinned.numbers["quiet"] = 12
        #expect(conditions(pinned).holds(["stalled"]))
    }

    /// A count pinned by name wins over the signals' own, and the plan's words follow it: `planned` and the number of
    /// the same name.
    @Test func aPinnedCountWinsAndPlannedFollowsIt() {
        var signals = SceneSignals()
        signals.sessions.asking = 1
        #expect(!conditions(signals).holds(["planned"]))
        #expect(conditions(signals).count(.sessionsAsking) == 1)
        signals.counts["sessionsAsking"] = 3
        signals.counts["steps"] = 5
        let c = conditions(signals)
        #expect(c.count(.sessionsAsking) == 3)
        #expect(c.number(.sessionsAsking) == 3)
        #expect(c.count(.steps) == 5)
        #expect(c.holds(["planned"]))
        // A plan of the signals' own counts its steps as they are, at most the cap.
        var plan = SceneSignals()
        plan.steps = 40
        plan.stepsDone = 30
        #expect(conditions(plan).count(.steps) == SceneSignals.stepCap)
        #expect(conditions(plan).holds(["planned"]))
    }

    /// The three new events are stamped by the signals, and a firing by name wins when it is the later.
    @Test func aNewEventsStampIsTheSignalsOrTheOneFired() {
        var signals = SceneSignals()
        signals.interruptedAt = Self.now.addingTimeInterval(-30)
        signals.stepDoneAt = Self.now.addingTimeInterval(-20)
        signals.resumedAt = Self.now.addingTimeInterval(-10)
        func stamp(_ name: String) -> Date? { conditions(signals).stamp(named: name) }
        #expect(stamp("interrupted") == Self.now.addingTimeInterval(-30))
        #expect(stamp("stepDone") == Self.now.addingTimeInterval(-20))
        #expect(stamp("resumed") == Self.now.addingTimeInterval(-10))
        signals.fired["stepDone"] = Self.now
        #expect(stamp("stepDone") == Self.now)
        #expect(GlyphConditions.knows("interrupted") && GlyphConditions.knows("stepDone"))
    }

    /// A quiet sky's Kp 0 is told from no Kp at all by `kpKnown`, which holds only while the feed has one.
    @Test func kpKnownHoldsOnlyWithAKp() {
        var sky = world()
        #expect(!GlyphConditions(world: sky, signals: SceneSignals(), at: Self.now).holds(["kpKnown"]))
        #expect(GlyphConditions(world: sky, signals: SceneSignals(), at: Self.now).holds(["!kpKnown"]))
        sky.kp = 0
        #expect(GlyphConditions(world: sky, signals: SceneSignals(), at: Self.now).holds(["kpKnown"]))
        sky.kp = 6
        #expect(GlyphConditions(world: sky, signals: SceneSignals(), at: Self.now).holds(["kpKnown"]))
    }

    /// An atom the studio pins holds though the world has no Kp, and its negation does not.
    @Test func aPinnedAtomHoldsWithoutTheWorld() {
        var signals = SceneSignals()
        signals.heldAtoms = ["kpKnown"]
        #expect(conditions(signals).holds(["kpKnown"]))
        #expect(!conditions(signals).holds(["!kpKnown"]))
    }

    /// A satellite's atom holds while the snapshot has it, and only its own.
    @Test func aSatelliteReadsItsSubpointAndItsAtomHolds() {
        var sky = world()
        sky.satellites = [.iss: Subpoint(latitude: 51.2, longitude: -120.5)]
        let here = GlyphConditions(world: sky, signals: SceneSignals(), at: Self.now)
        #expect(here.holds(["iss"]))
        #expect(!here.holds(["!iss"]))
        #expect(!here.holds(["hubble"]) && !here.holds(["tiangong"]))
    }

    /// Without the satellite in the snapshot its atom does not hold, and its negation does.
    @Test func withoutElementsItsAtomDoesNotHoldAndItsNumbersAreNought() {
        let none = conditions()
        for name in ["iss", "hubble", "tiangong"] {
            #expect(GlyphConditions.knows(name), "\(name)")
            #expect(!none.holds([name]), "\(name)")
            #expect(none.holds(["!" + name]), "\(name)")
        }
        #expect(none.number(.issLatitude) == 0 && none.number(.issLongitude) == 0)
    }

    /// The studio's bare word pins a satellite's atom, which then holds over a world without it.
    @Test func aSatellitesPlaceAndAtomArePinned() {
        let parsed = try? SceneSignals.parse("iss,issLatitude=51.6,issLongitude=18", now: Self.now)
        #expect(parsed != nil, "the studio's words are taken")
        let signals = parsed ?? SceneSignals()
        #expect(conditions(signals).holds(["iss"]))
        #expect(!conditions(signals).holds(["!iss"]))
        #expect(!conditions(signals).holds(["hubble"]))
        let all = (try? SceneSignals.parse("hubble,tiangong", now: Self.now)) ?? SceneSignals()
        #expect(conditions(all).holds(["hubble", "tiangong"]))
    }
}
