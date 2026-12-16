import Foundation
import Testing
@testable import CozyCore

@Suite struct AlarmChoiceTests {
    let t = Date(timeIntervalSince1970: 1_000_000)

    func at(_ s: TimeInterval) -> Date { t.addingTimeInterval(s) }

    func agent(_ state: ProgramState, kind: BlockKind? = nil, at s: TimeInterval = 0) -> TabAgent {
        var a = TabAgent()
        a.apply(ProgramStatusReport(state: state, kind: kind, app: "claude-code"), at: at(s))
        return a
    }

    func asking(at s: TimeInterval = 0) -> TabAgent { agent(.blocked, kind: .permission, at: s) }
    func question(at s: TimeInterval = 0) -> TabAgent { agent(.blocked, kind: .question, at: s) }
    func done(at s: TimeInterval = 0) -> TabAgent { agent(.done, at: s) }

    @Test func askingBeatsDone() {
        let a = UUID(), b = UUID()
        let r = AlarmChoice.choose(tabs: [(a, done()), (b, asking())], selected: nil, at: at(10))
        #expect(r == .tab(b))
    }

    @Test func urgentBeatsAsking() {
        let a = UUID(), b = UUID()
        // The question has waited 130 s, the permission 10 s.
        let r = AlarmChoice.choose(tabs: [(a, asking(at: 120)), (b, question(at: 0))], selected: nil, at: at(130))
        #expect(r == .tab(b))
    }

    @Test func longestWaitingBetweenEquals() {
        let a = UUID(), b = UUID()
        let r = AlarmChoice.choose(tabs: [(a, asking(at: 50)), (b, asking(at: 10))], selected: nil, at: at(60))
        #expect(r == .tab(b))
    }

    @Test func selectedWinsATie() {
        let a = UUID(), b = UUID()
        let r = AlarmChoice.choose(tabs: [(a, asking()), (b, asking())], selected: b, at: at(10))
        #expect(r == .lantern)
    }

    @Test func backgroundWinsOverLowerSelected() {
        let a = UUID(), b = UUID()
        let r = AlarmChoice.choose(tabs: [(a, done()), (b, asking())], selected: a, at: at(10))
        #expect(r == .tab(b))
    }

    @Test func offAlarmsTakeNoPart() {
        let a = UUID(), b = UUID()
        let now = TabAgent.alarmEnds + 60
        let r = AlarmChoice.choose(tabs: [(a, asking(at: 0)), (b, done(at: now - 60))], selected: nil, at: at(now))
        #expect(r == .tab(b))
    }

    @Test func nothingWaiting() {
        let a = UUID()
        #expect(AlarmChoice.choose(tabs: [(a, TabAgent())], selected: a, at: at(10)) == .none)
        #expect(AlarmChoice.choose(tabs: [], selected: nil, at: at(10)) == .none)
    }

    @Test func beckonParses() throws {
        let s = try SceneSignals.parse("beckon=300", now: t)
        #expect(s.beckon == Beckon(x: 300, light: .asking, since: t, moving: true, top: 33))
        #expect(Beckon.tabBottom == 33)
        #expect(throws: SceneSignalsError.self) { try SceneSignals.parse("beckon=abc", now: t) }
        #expect(throws: SceneSignalsError.self) { try SceneSignals.parse("beckon=nan", now: t) }
        #expect(throws: SceneSignalsError.self) { try SceneSignals.parse("beckon=inf", now: t) }
    }

    // MARK: The window's signals

    func working(tool: ToolKind, at s: TimeInterval = 0) -> TabAgent {
        var a = agent(.working, at: s)
        a.apply(.toolStarted(call: "c1", kind: tool), at: at(s))
        return a
    }

    func failed(at s: TimeInterval = 0) -> TabAgent { agent(.error, at: s) }

    @Test func lanternGivesTheSelectedTabsSignals() {
        let a = UUID(), b = UUID()
        let tabs = [(id: a, agent: asking()), (id: b, agent: done())]
        let s = AlarmChoice.signals(tabs: tabs, selected: a, at: at(10)) { _ in 100 }
        #expect(s == asking().signals(at: at(10)))
        #expect(s.waiting == .asking && s.beckon == nil)
    }

    @Test func aBackgroundTabBeckons() {
        let a = UUID(), b = UUID()
        let tabs = [(id: a, agent: working(tool: .edit)), (id: b, agent: asking(at: 5))]
        let s = AlarmChoice.signals(tabs: tabs, selected: a, at: at(10)) { $0 == b ? 412 : nil }
        #expect(s.tool == .edit)
        #expect(s.waiting == .none && s.waitingSince == nil)
        #expect(s.beckon == Beckon(x: 412, light: .asking, since: at(5), moving: true, top: 33))
    }

    /// The window says how far down the tab row ends in the scene, and the beckon carries it.
    /// The beckon carries the tab's own bottom edge, where the klump hangs from it, as the window places that tab.
    @Test func theBeckonCarriesTheTabsBottom() {
        let a = UUID(), b = UUID()
        let tabs = [(id: a, agent: TabAgent()), (id: b, agent: asking(at: 5))]
        let s = AlarmChoice.signals(tabs: tabs, selected: a, at: at(10)) { id in
            id == b ? (x: 412, top: 31) : (x: 90, top: 33)
        }
        #expect(s.beckon?.top == 31 && s.beckon?.x == 412)
        let row = AlarmChoice.signals(tabs: tabs, selected: a, at: at(10), top: 52) { _ in 412 }
        #expect(row.beckon?.top == 52 && row.beckon?.x == 412)
        let unplaced = AlarmChoice.signals(tabs: tabs, selected: a, at: at(10)) { _ -> (x: Double, top: Double)? in nil }
        #expect(unplaced.beckon == nil)
    }

    @Test func theSelectedTabsLowerWaitIsNotShown() {
        let a = UUID(), b = UUID()
        let tabs = [(id: a, agent: done()), (id: b, agent: asking())]
        let s = AlarmChoice.signals(tabs: tabs, selected: a, at: at(10)) { _ in 50 }
        #expect(s.waiting == .none && s.waitingSince == nil)
        #expect(s.beckon?.light == .asking)
    }

    @Test func beckonLightFollowsTheWait() {
        let a = UUID(), b = UUID()
        let x: (UUID) -> Double? = { _ in 50 }
        let urgent = AlarmChoice.signals(
            tabs: [(id: a, agent: TabAgent()), (id: b, agent: question())], selected: a, at: at(130), x: x)
        #expect(urgent.beckon?.light == .urgent)
        let done = AlarmChoice.signals(
            tabs: [(id: a, agent: TabAgent()), (id: b, agent: done())], selected: a, at: at(10), x: x)
        #expect(done.beckon?.light == .done)
        let failed = AlarmChoice.signals(
            tabs: [(id: a, agent: TabAgent()), (id: b, agent: failed())], selected: a, at: at(10), x: x)
        #expect(failed.beckon?.light == .done)
    }

    @Test func beckonStopsMovingAfterFiveMinutesAndGoesAtThirty() {
        let a = UUID(), b = UUID()
        let tabs = [(id: a, agent: TabAgent()), (id: b, agent: asking())]
        let x: (UUID) -> Double? = { _ in 50 }
        let early = AlarmChoice.signals(tabs: tabs, selected: a, at: at(Director.sweep - 1), x: x)
        #expect(early.beckon?.moving == true)
        let late = AlarmChoice.signals(tabs: tabs, selected: a, at: at(Director.sweep), x: x)
        #expect(late.beckon?.moving == false)
        // Any block that asks is urgent after 120 s, as `TabAgent.waiting` says.
        #expect(late.beckon?.light == .urgent)
        let gone = AlarmChoice.signals(tabs: tabs, selected: a, at: at(TabAgent.alarmEnds), x: x)
        #expect(gone == SceneSignals())
    }

    @Test func nothingWaitingGivesTheSelectedTabsSignals() {
        let a = UUID(), b = UUID()
        let tabs = [(id: a, agent: working(tool: .web)), (id: b, agent: TabAgent())]
        let s = AlarmChoice.signals(tabs: tabs, selected: a, at: at(1)) { _ in 50 }
        #expect(s == working(tool: .web).signals(at: at(1)))
        #expect(s.tool == .web && s.beckon == nil)
    }

    @Test func aTabWithNoPlaceBeckonsNothing() {
        let a = UUID(), b = UUID()
        let tabs = [(id: a, agent: done()), (id: b, agent: asking())]
        let s = AlarmChoice.signals(tabs: tabs, selected: a, at: at(10)) { _ in nil }
        #expect(s.beckon == nil)
        #expect(s.waiting == .none)
    }

    @Test func theWindowsWaitIsTheSelectedTabsBeforeAnotherTabsLongerOne() {
        let a = UUID(), b = UUID(), c = UUID()
        let now = at(TabAgent.alarmEnds + 600)
        let selected = asking(at: now.timeIntervalSince(t) - 120)
        let other = asking(at: now.timeIntervalSince(t) - 40 * 60)
        // The selected tab's own wait comes first, though another has waited longer.
        #expect(AlarmChoice.waited(tabs: [(a, selected), (b, other)], selected: a, at: now)
            == now.addingTimeInterval(-120))
        // When the selected waits for nothing, the other's counts, though its alarm is off.
        #expect(other.alarm(at: now) == .off)
        let idle = agent(.working)
        #expect(AlarmChoice.waited(tabs: [(a, idle), (b, other)], selected: a, at: now)
            == now.addingTimeInterval(-40 * 60))
        // With two others, the earlier.
        let third = done(at: now.timeIntervalSince(t) - 300)
        #expect(AlarmChoice.waited(tabs: [(a, idle), (c, third), (b, other)], selected: a, at: now)
            == now.addingTimeInterval(-40 * 60))
        // None waits: nothing.
        #expect(AlarmChoice.waited(tabs: [(a, idle), (b, agent(.working))], selected: a, at: now) == nil)
    }

    @Test func aFailureInTheSelectedTabIsNotShownWhileAnotherTabBeckons() {
        let a = UUID(), b = UUID()
        var failed = done(at: 0)
        failed.apply(.turnFailed(limit: false), at: at(0))
        #expect(failed.signals(at: at(10)).failed)
        let signals = AlarmChoice.signals(tabs: [(a, failed), (b, asking(at: 5))], selected: a, at: at(10)) { _ in 100 }
        #expect(signals.beckon?.light == .asking)
        #expect(signals.waiting == .none && !signals.failed)
    }
}
