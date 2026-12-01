import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A state with him at a place (nil on his way), in a pose, the lantern lit or not, built by the memberwise inits.
private func state(_ place: String?, pose: String = "stand", lit: Bool = false) -> SceneState {
    let man = ManState(
        x: 700, feetRow: 250, pose: pose, frame: 0, facingRight: true, hidden: false, leaving: false, place: place,
        moment: nil, lift: 0, routine: nil, script: nil, own: nil, light: lit ? "asking" : "off", shown: [], smalls: 0,
        gardenUp: 0)
    return SceneState(
        date: Date(timeIntervalSince1970: 1_800_000_000), flags: lit ? ["day", "lit"] : ["day"], events: [], wind: 3,
        man: man, klump: nil,
        signals: SignalsState(
            waiting: "none", waited: nil, tenths: nil, commits: 0, worked: nil, agents: 0, compacting: false,
            tool: "none"),
        weather: nil, place: Astro.stockholm)
}

/// Judging what a moment says should hold over a run's states.
@Suite struct ExpectationsTests {
    @Test func byHoldsWhenItHeldInTime() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 20, "holds": ["by:tea"]}]"#)
        let late: [(seconds: Double, state: SceneState)] = [(0, state("rod")), (19, state(nil)), (21, state("tea"))]
        let inTime: [(seconds: Double, state: SceneState)] = [(0, state("rod")), (19.5, state("tea")), (30, state("lamp"))]
        let failed = Expectations.judge(m, samples: late, applied: [])
        #expect(failed.map(\.holds) == [false] && failed[0].detail.hasSuffix("on his way, stand"))
        let held = Expectations.judge(m, samples: inTime, applied: [])
        #expect(held.map(\.holds) == [true] && held[0].seconds == 19.5)
    }

    @Test func afterCountsFromItsStep() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "steps": [{"at": 0, "do": "work 4"}, {"when": ["by:tea"], "do": "signal asking"}], "expect": [{"after": 1, "within": 14, "holds": ["at:lamp", "lit"]}]"#)
        let run: [(seconds: Double, state: SceneState)] = [(0, state("rod")), (12, state("tea", pose: "sit")), (25, state("lamp", lit: true))]
        #expect(Expectations.judge(m, samples: run, applied: [0, 12]).map(\.holds) == [true])
        #expect(Expectations.judge(m, samples: run, applied: [0, 10]).map(\.holds) == [false])      // 25 is over 10 + 14
        #expect(Expectations.judge(m, samples: run, applied: [0, nil]).map(\.holds) == [false])     // the step never came
    }

    @Test func neverIsBrokenByOneSample() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{"never": true, "holds": ["by:door"]}]"#)
        #expect(Expectations.judge(m, samples: [(0, state("tea")), (5, state("lamp"))], applied: []).map(\.holds) == [true])
        let broken = Expectations.judge(m, samples: [(0, state("tea")), (5, state("door"))], applied: [])
        #expect(broken.map(\.holds) == [false] && broken[0].seconds == 5)
    }

    @Test func theRunIsAsLongAsTheMomentNeeds() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "steps": [{"at": 0, "do": "work 4"}, {"when": ["by:tea"], "within": 40, "do": "signal asking"}], "watch": {"from": 5, "to": 30}, "expect": [{"after": 1, "within": 14, "holds": ["lit"]}]"#)
        #expect(Expectations.seconds(m) == 55)          // 0 + 40 for the wait, 14 after it, and one more
        // A step that holds its word back after its atoms held may come that much later.
        var waits = m
        waits.steps?[1].wait = 3
        #expect(Expectations.seconds(waits) == 58)
        #expect(Expectations.seconds(try recipe(#""at": "2026-10-26T13:00", "watch": {"from": 0, "to": 600}"#)) == 600)
        #expect(Expectations.seconds(try recipe(#""at": "2026-10-26T13:00""#)) == 1)
    }

    /// Atoms the state cannot read fail the expectation, whatever the samples.
    @Test func atomsThatCannotBeReadFail() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 20, "holds": ["nonsense"]}, {"never": true, "holds": ["nonsense"]}]"#)
        #expect(Expectations.judge(m, samples: [(0, state("tea"))], applied: []).map(\.holds) == [false, false])
    }

    /// The app's samples come up to their spacing late, so a deadline takes the slack.
    @Test func slackIsAddedToEveryDeadline() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 20, "holds": ["by:tea"]}]"#)
        let samples: [(seconds: Double, state: SceneState)] = [(0, state("rod")), (21, state("tea"))]
        #expect(Expectations.judge(m, samples: samples, applied: []).map(\.holds) == [false])
        #expect(Expectations.judge(m, samples: samples, applied: [], slack: 1).map(\.holds) == [true])
    }

    /// The app has the states and nothing of what the tool drew, so an expectation that names a sight atom is said to
    /// be unjudged, not failed; one the tool asked is judged from its answers, with a state atom beside it.
    @Test func theAppDoesNotJudgeWhatOnlyTheToolSees() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 20, "holds": ["meets:mug:table"]}, {"by": 20, "holds": ["by:tea"]}]"#)
        let samples: [(seconds: Double, state: SceneState)] = [(0, state("rod")), (5, state("tea"))]
        let app = Expectations.judge(m, samples: samples, applied: [], sights: nil)
        #expect(app[0].judged == false && app[0].holds == false && app[0].detail.contains("not judged in the app"))
        #expect(app[1].judged && app[1].holds)

        let tool = Expectations.judge(m, samples: samples, applied: [], sights: [["meets:mug:table": false], ["meets:mug:table": true]])
        #expect(tool.map(\.holds) == [true, true] && tool.allSatisfy(\.judged) && tool[0].seconds == 5)
        let mixed = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 20, "holds": ["by:tea", "not-meets:mug:table"]}]"#)
        #expect(Expectations.judge(mixed, samples: samples, applied: [], sights: [[:], ["meets:mug:table": true]]).map(\.holds) == [false])
        #expect(Expectations.judge(mixed, samples: samples, applied: [], sights: [[:], ["meets:mug:table": false]]).map(\.holds) == [true])
    }

    /// The friction list's Task 3: the atom that fell was written with its colons escaped on one line, plain on the next.
    @Test func aFallenAtomIsNamedWithItsColonsPlain() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 5, "holds": ["rests:man:deck", "rests:man"]}]"#)
        let samples: [(seconds: Double, state: SceneState)] = [(0, state("rod")), (5, state("rod"))]
        let seen = ["rests:man:deck": false, "rests:man": true]
        let result = try #require(Expectations.judge(m, samples: samples, applied: [], sights: [seen, seen]).first)
        #expect(!result.holds && result.detail.contains("rests:man:deck did not hold") && !result.detail.contains("\\u{3a}"), "\(result.detail)")
    }

    /// A tick on which one of the expectation's sight atoms was not asked never counts as held: a negated atom would
    /// otherwise hold on every tick nobody looked at.
    @Test func aTickNobodyLookedAtDoesNotHold() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 5, "holds": ["not-shown:mug"]}]"#)
        let samples: [(seconds: Double, state: SceneState)] = [(0, state("rod")), (5, state("rod"))]
        #expect(Expectations.judge(m, samples: samples, applied: [], sights: [[:], [:]]).map(\.holds) == [false])
        #expect(Expectations.judge(m, samples: samples, applied: [], sights: [[:], ["shown:mug": false]]).map(\.holds) == [true])
    }

    /// A `by` holds on any sample up to its second, so one that held at 0 says nothing of the second it names; an `at`
    /// is judged on that second's sample alone.
    @Test func atFallsWhereByHolds() throws {
        let samples: [(seconds: Double, state: SceneState)] = [(0, state("tea")), (5, state("lamp"))]
        let by = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 5, "holds": ["by:tea"]}]"#)
        let at = try recipe(#""at": "2026-10-26T13:00", "expect": [{"at": 5, "holds": ["by:tea"]}]"#)
        #expect(Expectations.judge(by, samples: samples, applied: []).map(\.holds) == [true])
        let fell = Expectations.judge(at, samples: samples, applied: [])
        #expect(fell.map(\.holds) == [false] && fell[0].detail.contains("at 5 s he was lamp"))
    }

    /// A second between two ticks is judged on the tick after it, as `look --time` lands, and on no other.
    @Test func anAtBetweenTwoTicksIsJudgedOnTheNextTick() throws {
        let samples: [(seconds: Double, state: SceneState)] = [
            (2469 / 24, state("tea")), (2470 / 24, state("lamp")), (2471 / 24, state("tea")),
        ]
        let lamp = try recipe(#""at": "2026-10-26T13:00", "expect": [{"at": 102.9, "holds": ["by:lamp"]}]"#)
        let tea = try recipe(#""at": "2026-10-26T13:00", "expect": [{"at": 102.9, "holds": ["by:tea"]}]"#)
        let held = Expectations.judge(lamp, samples: samples, applied: [])
        #expect(held.map(\.holds) == [true] && held[0].seconds == 2470 / 24)
        #expect(Expectations.judge(tea, samples: samples, applied: []).map(\.holds) == [false])
    }

    /// A sample that comes later than the slack after the second is not that second's: the expectation is said not
    /// to hold, and why.
    @Test func anAtWithNoSampleIsSaidNotHeld() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{"at": 5, "holds": ["by:tea"]}]"#)
        let samples: [(seconds: Double, state: SceneState)] = [(0, state("tea")), (4, state("tea"))]
        let result = Expectations.judge(m, samples: samples, applied: [], slack: 0.5)
        #expect(result.map(\.holds) == [false] && result[0].detail.contains("no sample at 5 s"))
    }

    /// The app's polls come a little later than the slack says (the socket's round trip, the sleep's overshoot). An
    /// `at` that lies just after one poll is still judged on the next, not said to have no sample.
    @Test func anAtBetweenTwoPollsALittleLateIsJudgedOnTheNext() throws {
        let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{"at": 1, "holds": ["by:tea"]}]"#)
        let poll = 0.1, late = 0.005
        let samples: [(seconds: Double, state: SceneState)] = [(1 - late / 2, state("lamp")), (1 + poll + late / 2, state("tea"))]
        let result = Expectations.judge(m, samples: samples, applied: [], slack: poll)
        #expect(result.map(\.holds) == [true])
    }

    /// An expectation of several atoms that falls says which of them did not hold on the sample that decided it, and
    /// leaves out the ones that did.
    @Test func aFallenExpectationNamesTheAtomThatFell() throws {
        let samples: [(seconds: Double, state: SceneState)] = [(0, state("tea")), (5, state("rod"))]
        for form in [#""by": 5"#, #""at": 5"#] {
            let m = try recipe(#""at": "2026-10-26T13:00", "expect": [{\#(form), "holds": ["at:rod", "lit"]}]"#)
            let fell = Expectations.judge(m, samples: samples, applied: [])
            #expect(fell.map(\.holds) == [false])
            #expect(fell[0].detail.contains("lit did not hold") && !fell[0].detail.contains("at:rod"), "\(fell[0].detail)")
        }
    }

    /// The run goes on past an `at`, so its tick is in it.
    @Test func theRunReachesAnAt() throws {
        #expect(Expectations.seconds(try recipe(#""at": "2026-10-26T13:00", "expect": [{"at": 40, "holds": ["day"]}]"#)) == 41)
    }
}
