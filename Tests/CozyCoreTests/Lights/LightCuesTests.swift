import Foundation
import Testing
@testable import CozyCore

@Suite struct LightCuesTests {
    let launch = Date(timeIntervalSinceReferenceDate: 500)
    let a = UUID()
    let b = UUID()
    let c = UUID()
    let sel = UUID()

    func t(_ s: Double) -> Date { Date(timeIntervalSinceReferenceDate: 1000 + s) }
    func wait(_ id: UUID, _ light: AlarmLight = .asking, since: Double = 0) -> WaitingTab {
        WaitingTab(id: id, light: light, since: t(since))
    }
    func fresh() -> LightCues { LightCues(launch: launch) }

    /// When the answer of a moving swarm cued at `s` starts: after the lead, the gesture and the flight.
    func answerStart(_ s: Double) -> Date {
        t(s).addingTimeInterval(LightTimeline.leadSeconds)
            .addingTimeInterval(LightTimeline.gestureSeconds + LightTimeline.flightSeconds)
    }
    /// When that swarm's answer is over.
    func end(_ s: Double) -> Date { answerStart(s).addingTimeInterval(LightTimeline.answerSeconds) }

    func upd(_ l: inout LightCues, _ waits: [WaitingTab], chosen: UUID?, selected: UUID? = nil,
             visible: Bool = true, still: Bool = false, at s: Double) {
        l.update(waits: waits, chosen: chosen, selected: selected, visible: visible, still: still, at: t(s))
    }

    @Test func swarmOnceForAWait() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        #expect(l.cue == LightCue(tab: a, kind: .swarm, start: t(0), light: .asking, still: false))
        #expect(l.tabLight(a, at: t(0)) == .none)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 2)
        #expect(l.cue?.start == t(0))
        #expect(l.tabLight(a, at: answerStart(0) + 0.2) == .answer(light: .asking, start: answerStart(0), still: false))
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 20)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(20)) == .faint(.asking))
    }

    @Test func newWaitInTheSameTabFliesAgain() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 20)
        #expect(l.cue == nil)
        upd(&l, [wait(a, since: 30)], chosen: a, selected: sel, at: 31)
        #expect(l.cue?.start == t(31))
        #expect(l.cue?.kind == .swarm)
    }

    @Test func leaveAndComeBackIsOnlyFaint() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a)], chosen: nil, selected: a, at: 2)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(2)) == .none)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 3)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(3)) == .faint(.asking))
    }

    @Test func seenInTheSelectedTabIsOnlyFaint() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: nil, selected: a, at: 0)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 5)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(5)) == .faint(.asking))
    }

    @Test func urgencyIsAnAnswerRound() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 20)
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 120)
        #expect(l.cue == LightCue(tab: a, kind: .answerOnly, start: t(120), light: .urgent, still: false))
        #expect(l.tabLight(a, at: t(121)) == .answer(light: .urgent, start: t(120), still: false))
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 122)
        #expect(l.cue?.start == t(120))
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 130)
        #expect(l.cue == nil)
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 131)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(131)) == .faint(.urgent))
    }

    @Test func urgentBeforeItsSwarmFliesUrgent() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, visible: false, at: 0)
        #expect(l.cue == nil)
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, visible: false, at: 100)
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 120)
        #expect(l.cue == LightCue(tab: a, kind: .swarm, start: t(120), light: .urgent, still: false))
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 121)
        #expect(l.cue?.kind == .swarm)
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 131)
        #expect(l.cue == nil)
    }

    @Test func urgencyMidFlightRecolours() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 2)
        #expect(l.cue == LightCue(tab: a, kind: .swarm, start: t(0), light: .urgent, still: false))
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 3)
        #expect(l.cue?.start == t(0))
    }

    @Test func waitFromBeforeLaunchIsFaint() {
        var l = fresh()
        upd(&l, [wait(a, since: -600)], chosen: a, selected: sel, at: 0)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(0)) == .faint(.asking))
        var u = fresh()
        upd(&u, [wait(b, .urgent, since: -600)], chosen: b, selected: sel, at: 0)
        #expect(u.cue == nil)
        #expect(u.tabLight(b, at: t(0)) == .faint(.urgent))
    }

    @Test func hiddenWaitPlaysWhenVisible() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, visible: false, at: 0)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(0)) == .faint(.asking))
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 50)
        #expect(l.cue?.start == t(50))
        #expect(l.cue?.kind == .swarm)
    }

    @Test func hiddenMidFlightDoesNotReplay() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a)], chosen: a, selected: sel, visible: false, at: 2)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 12)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(12)) == .faint(.asking))
    }

    @Test func hiddenNeverMakesStill() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a)], chosen: a, selected: sel, visible: false, at: 2)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 3)
        #expect(l.cue == LightCue(tab: a, kind: .swarm, start: t(0), light: .asking, still: false))
    }

    @Test func oneAtATime() {
        var l = fresh()
        upd(&l, [wait(a), wait(b)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a), wait(b)], chosen: b, selected: sel, at: 2)
        #expect(l.cue?.tab == b)
        #expect(l.cue?.start == t(2))
        #expect(l.tabLight(a, at: t(2)) == .faint(.asking))
        upd(&l, [wait(a), wait(b)], chosen: a, selected: sel, at: 3)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(3)) == .faint(.asking))
        #expect(l.tabLight(b, at: t(3)) == .faint(.asking))
    }

    @Test func selectedTabOutranking() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a)], chosen: nil, selected: sel, at: 2)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(2)) == .faint(.asking))
    }

    @Test func endedWaitDropsTheCue() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [], chosen: nil, selected: sel, at: 2)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(2)) == .none)
    }

    @Test func faintOnEveryWaitingBackgroundTab() {
        var l = fresh()
        upd(&l, [wait(a), wait(b, .done), wait(c, .urgent), wait(sel)], chosen: a, selected: sel, at: 0)
        #expect(l.cue?.tab == a)
        #expect(l.tabLight(a, at: t(0)) == .none)
        #expect(l.tabLight(b, at: t(0)) == .faint(.done))
        #expect(l.tabLight(c, at: t(0)) == .faint(.urgent))
        #expect(l.tabLight(sel, at: t(0)) == .none)
        #expect(l.tabLight(UUID(), at: t(0)) == .none)
    }

    @Test func aFaintTabStaysFaintUntilItsAnswer() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, visible: false, at: 0)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 10)
        #expect(l.cue?.start == t(10))
        #expect(l.tabLight(a, at: t(11)) == .faint(.asking))
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 12)
        #expect(l.tabLight(a, at: t(12)) == .faint(.asking))
        #expect(l.tabLight(a, at: answerStart(10) + 0.2) == .answer(light: .asking, start: answerStart(10), still: false))
    }

    @Test func stillCueAnswersAtOnce() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, still: true, at: 0)
        #expect(l.cue == LightCue(tab: a, kind: .swarm, start: t(0), light: .asking, still: true))
        #expect(l.tabLight(a, at: t(0)) == .answer(light: .asking, start: t(0), still: true))
        upd(&l, [wait(a)], chosen: a, selected: sel, still: true, at: 6)
        #expect(l.cue == nil)
    }

    @Test func stillMidFlightGoesToTheStillAnswer() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a)], chosen: a, selected: sel, still: true, at: 2)
        #expect(l.cue == LightCue(tab: a, kind: .answerOnly, start: t(2), light: .asking, still: true))
        #expect(l.tabLight(a, at: t(2)) == .answer(light: .asking, start: t(2), still: true))
        upd(&l, [wait(a)], chosen: a, selected: sel, still: false, at: 3)
        #expect(l.cue?.still == true)
    }

    @Test func stillMidAnswerKeepsItsClock() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        upd(&l, [wait(a)], chosen: a, selected: sel, still: true, at: 6)
        #expect(l.cue == LightCue(tab: a, kind: .answerOnly, start: answerStart(0), light: .asking, still: true))
        #expect(l.tabLight(a, at: t(6)) == .answer(light: .asking, start: answerStart(0), still: true))
    }

    @Test func cueEndsInFaint() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        #expect(l.tabLight(a, at: end(0) - 0.1) == .answer(light: .asking, start: answerStart(0), still: false))
        #expect(l.tabLight(a, at: end(0)) == .faint(.asking))
        l.update(waits: [wait(a)], chosen: a, selected: sel, visible: true, still: false, at: end(0))
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: end(0)) == .faint(.asking))
    }

    @Test func nextChangeIsAnswerThenEnd() {
        var l = fresh()
        #expect(l.nextChange(after: t(0)) == nil)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 0)
        #expect(l.nextChange(after: t(1)) == answerStart(0))
        #expect(l.nextChange(after: answerStart(0)) == end(0))
        #expect(l.nextChange(after: end(0)) == nil)
    }

    @Test func visitedLaterIsOnlyFaint() {
        var l = fresh()
        upd(&l, [wait(a, since: 0), wait(b, since: 1)], chosen: a, selected: sel, at: 2)
        upd(&l, [wait(a, since: 0), wait(b, since: 1)], chosen: nil, selected: b, at: 20)
        upd(&l, [wait(a, since: 0), wait(b, since: 1)], chosen: a, selected: sel, at: 21)
        upd(&l, [wait(b, since: 1)], chosen: b, selected: sel, at: 22)
        #expect(l.cue == nil)
        #expect(l.tabLight(b, at: t(22)) == .faint(.asking))
    }

    @Test func hiddenThenSelectedIsOnlyFaint() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: nil, selected: a, visible: false, at: 0)
        upd(&l, [wait(a)], chosen: nil, selected: a, at: 5)
        upd(&l, [wait(a)], chosen: a, selected: sel, at: 6)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(6)) == .faint(.asking))
    }

    @Test func urgentWhileSelectedIsPlayed() {
        var l = fresh()
        upd(&l, [wait(a)], chosen: nil, selected: a, at: 0)
        upd(&l, [wait(a, .urgent)], chosen: nil, selected: a, at: 120)
        upd(&l, [wait(a, .urgent)], chosen: a, selected: sel, at: 121)
        #expect(l.cue == nil)
        #expect(l.tabLight(a, at: t(121)) == .faint(.urgent))
    }
}
