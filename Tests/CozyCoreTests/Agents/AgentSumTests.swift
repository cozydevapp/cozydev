import Foundation
import Testing
@testable import CozyCore

@Suite struct AgentSumTests {
    let t = Date(timeIntervalSince1970: 2_000_000)

    func at(_ s: TimeInterval) -> Date { t.addingTimeInterval(s) }

    /// A view as a holder gives it: a wait with its alarm from when it began, still waited on unless said.
    func waiting(_ wait: AgentWait, since s: TimeInterval, key: String = "") -> AgentView {
        var v = AgentView()
        v.key = key
        v.wait = wait
        v.waitingSince = at(s)
        v.waitedSince = at(s)
        v.alarm = TabAgent.alarm(since: at(s), at: t)
        return v
    }

    func working(key: String, heard s: TimeInterval, event e: TimeInterval? = nil, since w: TimeInterval = -1200)
        -> AgentView
    {
        var v = AgentView()
        v.key = key
        v.works = true
        v.workingSince = at(w)
        v.heardAt = at(s)
        v.eventAt = e.map(at)
        return v
    }

    func tab(_ state: ProgramState, kind: BlockKind? = nil, at s: TimeInterval) -> TabAgent {
        var a = TabAgent()
        a.apply(ProgramStatusReport(state: state, kind: kind, app: "claude-code"), at: at(s))
        return a
    }

    @Test func theSumsWaitGoesByUrgencyThenByWhoHasWaitedLongest() {
        let views = [
            waiting(.done, since: -20 * 60, key: "done"), waiting(.asking, since: -10, key: "asking"),
            waiting(.failed, since: -5 * 60, key: "failed"),
        ]
        #expect(AgentSum.wait(of: views, at: t)?.view.key == "asking")
        let s = AgentSum.signals(views, frontSince: nil, at: t)
        #expect(s.waiting == .asking)
        #expect(s.waitingSince == at(-10))
        #expect(!s.failed)
        // A question that has turned urgent outranks one that has not, though that one was asked earlier.
        let urgentFirst = [waiting(.asking, since: -100, key: "asking"), waiting(.urgent, since: -10, key: "urgent")]
        #expect(AgentSum.wait(of: urgentFirst, at: t)?.view.key == "urgent")
        // Two that ask: the one that has waited longer.
        let two = [waiting(.asking, since: -10, key: "new"), waiting(.asking, since: -60, key: "old")]
        #expect(AgentSum.wait(of: two, at: t)?.view.key == "old")
        #expect(AgentSum.wait(of: two, at: t)?.since == at(-60))
    }

    @Test func aFailureOutranksAFinishAndShowsAsBoth() {
        let views = [waiting(.done, since: -5 * 60, key: "done"), waiting(.failed, since: -60, key: "failed")]
        #expect(AgentSum.wait(of: views, at: t)?.view.key == "failed")
        let s = AgentSum.signals(views, frontSince: nil, at: t)
        #expect(s.waiting == .done)
        #expect(s.failed)
        #expect(s.waitingSince == at(-60))
    }

    @Test func theFrontIsTheWorkingSessionHeardFromLast() {
        var a = working(key: "a", heard: -30, event: -30)
        a.tool = .edit
        a.contextTenths = 4
        a.plan = HookSession.Plan(steps: 5, done: 2)
        var b = working(key: "b", heard: -10, event: -10)
        b.tool = .command
        b.contextTenths = 6
        b.plan = HookSession.Plan(steps: 3, done: 1)
        // An idle session that spoke last does not take the front from those at work.
        var c = AgentView()
        c.key = "c"
        c.heardAt = at(-1)
        c.eventAt = at(-1)
        c.tool = .web
        c.contextTenths = 9
        let views = [a, b, c]
        #expect(AgentSum.front(of: views)?.key == "b")
        let s = AgentSum.signals(views, frontSince: nil, at: t)
        #expect(s.tool == .command)
        #expect(s.contextTenths == 6)
        #expect(s.steps == 3)
        #expect(s.stepsDone == 1)
    }

    @Test func withNobodyAtWorkAFinishedSessionKeepsItsFill() {
        var done = waiting(.done, since: -5, key: "done")
        done.heardAt = at(-5)
        done.contextTenths = 7
        var idle = AgentView()
        idle.key = "idle"
        idle.heardAt = at(-60)
        idle.contextTenths = 2
        #expect(AgentSum.signals([idle, done], frontSince: nil, at: t).contextTenths == 7)
    }

    @Test func anInterruptedTurnIsToldThoughItsSessionIsNotTheFront() {
        let front = working(key: "front", heard: -1, event: -1)
        var stopped = AgentView()
        stopped.key = "stopped"
        stopped.heardAt = at(-3)
        stopped.interruptedAt = at(-3)
        #expect(AgentSum.front(of: [front, stopped])?.key == "front")
        #expect(AgentSum.signals([front, stopped], frontSince: nil, at: t).interruptedAt == at(-3))
    }

    @Test func aTenthTheNewFrontReachedBeforeItWasTheFrontIsNoCatch() {
        var front = working(key: "front", heard: -1, event: -1)
        front.contextTenths = 5
        front.lastTenthAt = at(-60)
        let late = AgentSum.signals([front], frontSince: at(-30), at: t)
        #expect(late.contextTenths == 5)
        #expect(late.lastTenthAt == nil)
        // A tenth it reached while it was the front is a catch.
        #expect(AgentSum.signals([front], frontSince: at(-90), at: t).lastTenthAt == at(-60))
    }

    @Test func selectingATabDoesNotFireTheStepItFinishedAMinuteAgo() {
        var selected = working(key: "", heard: -60, event: -60)
        selected.plan = HookSession.Plan(steps: 4, done: 2)
        selected.stepDoneAt = at(-60)
        var signals = SceneSignals()
        AgentSum.fill(&signals, front: selected, frontSince: at(-10), over: [selected], at: t)
        #expect(signals.steps == 4)
        #expect(signals.stepsDone == 2)
        #expect(signals.stepDoneAt == nil)
        // Selected before the step was done, it fires.
        var earlier = SceneSignals()
        AgentSum.fill(&earlier, front: selected, frontSince: at(-120), over: [selected], at: t)
        #expect(earlier.stepDoneAt == at(-60))
    }

    @Test func aWaitYouTypedIntoIsNoLongerCountedButStillShown() {
        var asking = tab(.blocked, kind: .permission, at: -30)
        asking.userInput(at: at(-20))
        let s = AgentSum.signals([asking.view(at: t)], frontSince: nil, at: t)
        #expect(s.waiting == .asking)
        #expect(s.waitingSince == at(-30))
        #expect(s.waitedSince == nil)
    }

    @Test func aSessionStalledIsSeenWhileAnotherWorksAndIsHeard() {
        let silent = working(key: "silent", heard: -11 * 60, event: -11 * 60, since: -20 * 60)
        let busy = working(key: "busy", heard: -5, event: -5, since: -20 * 60)
        let s = AgentSum.signals([busy, silent], frontSince: nil, at: t)
        #expect(s.quietSince == at(-11 * 60))
        #expect(s.tabsWorking)
    }

    @Test func aSessionNeverHeardFromIsNotQuiet() {
        // A tab that works with no hooks installed: its program says it works, and nothing else is heard.
        let unhooked = tab(.working, at: -20 * 60)
        let view = unhooked.view(at: t)
        #expect(view.works)
        let s = AgentSum.signals([view], frontSince: nil, at: t)
        #expect(s.quietSince == nil)
        #expect(s.tabsWorking)
    }

    @Test func everyCountIsHeldToSeven() {
        let views = (0..<9).map { i -> AgentView in
            var v = working(key: "w\(i)", heard: -Double(i), event: -Double(i))
            v.agents = 2
            v.background = 1
            return v
        } + (0..<9).map { waiting(.failed, since: -Double($0), key: "f\($0)") }
            + (0..<9).map { waiting(.asking, since: -Double($0), key: "a\($0)") }
        let s = AgentSum.signals(views, frontSince: nil, at: t)
        #expect(s.agents == 7)
        #expect(s.sessions.all == 7)
        #expect(s.sessions.working == 7)
        #expect(s.sessions.asking == 7)
        #expect(s.sessions.done == 7)
        #expect(s.sessions.failed == 7)
        #expect(s.sessions.background == 7)
    }

    /// Del 5: `background` is the tasks that run on behind the sessions, all of them, not the sessions that have
    /// some (Codex's reading of the branch).
    @Test func backgroundCountsTheTasksNotTheSessions() {
        var one = working(key: "a", heard: -1)
        one.background = 2
        var other = working(key: "b", heard: -1)
        other.background = 1
        #expect(AgentSum.signals([one, other], frontSince: nil, at: t).sessions.background == 3)
    }

    @Test func theLimitsResetIsThatSessionsAgents() {
        var ledger = UsageLedger()
        ledger.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(3600))), of: .claude, at: at(-300))
        func limited(_ kind: AgentKind) -> AgentView {
            var session = HookSession()
            session.apply(.promptSubmitted, from: kind, at: at(-120))
            session.apply(.turnFailed(limit: true), from: kind, at: at(-60))
            session.takeReset(from: ledger, kind: kind)
            return session.view(kind: kind, at: t)
        }
        // Only Claude Code's windows are known: a Codex session's limit lets go nobody knows when.
        let codex = AgentSum.signals([limited(.codex)], frontSince: nil, at: t)
        #expect(codex.limitedSince == at(-60))
        #expect(codex.limitResetAt == nil)
        let claude = AgentSum.signals([limited(.claude)], frontSince: nil, at: t)
        #expect(claude.limitedSince == at(-60))
        #expect(claude.limitResetAt == at(3600))
    }

    @Test func oneTabGivesTheSameSignalsThroughTheSumAsThroughItsWindow() {
        let asking = tab(.blocked, kind: .permission, at: -10)
        let urgent = tab(.blocked, kind: .question, at: -200)
        var filled = tab(.working, at: -100)
        filled.apply(.status(session: "s", percent: 70, usage: UsageWindows()), from: .claude, at: at(-50))
        filled.apply(ProgramStatusReport(state: .done, app: "claude-code"), at: at(-20))
        var typed = tab(.done, at: -40)
        typed.userInput(at: at(-30))
        var tool = tab(.working, at: -100)
        tool.apply(.promptSubmitted, from: .claude, at: at(-90))
        tool.apply(.toolStarted(call: "c", kind: .edit), from: .claude, at: at(-60))
        for agent in [asking, urgent, filled, typed, tool] {
            let id = UUID()
            let window = AlarmChoice.signals(tabs: [(id, agent)], selected: id, at: t) { _ in nil }
            let sum = AgentSum.signals([agent.view(at: t)], frontSince: nil, at: t)
            #expect(sum.waiting == window.waiting)
            #expect(sum.waitingSince == window.waitingSince)
            #expect(sum.failed == window.failed)
            #expect(sum.tool == window.tool)
            #expect(sum.agents == window.agents)
            #expect(sum.compactingSince == window.compactingSince)
            #expect(sum.compactedAt == window.compactedAt)
            #expect(sum.workingSince == window.workingSince)
            #expect(sum.contextTenths == window.contextTenths)
            #expect(sum.lastTenthAt == window.lastTenthAt)
            #expect(sum.beckon == window.beckon)
        }
        // The cases are what they say: the fill and the tool reach the sum.
        #expect(AgentSum.signals([filled.view(at: t)], frontSince: nil, at: t).contextTenths == 7)
        #expect(AgentSum.signals([tool.view(at: t)], frontSince: nil, at: t).tool == .edit)
        #expect(AgentSum.signals([urgent.view(at: t)], frontSince: nil, at: t).isUrgent(at: t))
    }

    @Test func inAWindowTheNewWordsAreItsTabsAndThePlanIsTheSelectedTabs() {
        var selected = working(key: "selected", heard: -20, event: -20)
        selected.plan = HookSession.Plan(steps: 6, done: 3)
        // Another tab, heard from later, which rests against the limit and whose turn was interrupted before.
        var other = AgentView()
        other.key = "other"
        other.heardAt = at(-5)
        other.limitedSince = at(-5)
        other.interruptedAt = at(-8)
        let failed = waiting(.failed, since: -15, key: "failed")
        // The tabs' signals say the beckon went elsewhere, so no failure is shown here.
        var signals = SceneSignals()
        signals.tool = .read
        AgentSum.fill(&signals, front: selected, frontSince: at(-600), over: [selected, other, failed], at: t)
        #expect(signals.steps == 6)
        #expect(signals.stepsDone == 3)
        #expect(signals.interruptedAt == nil)
        #expect(signals.limitedSince == at(-5))
        #expect(signals.quietSince == at(-20))
        #expect(signals.sessions.all == 3)
        #expect(signals.sessions.working == 1)
        #expect(signals.sessions.failed == 1)
        #expect(!signals.failed)
        #expect(signals.tool == .read)
    }

    @Test func aSessionTurnsStalledAndItsLimitLetsGoByTheClockAlone() {
        // Heard from eight minutes ago: stalled two minutes from now.
        let quiet = working(key: "quiet", heard: -8 * 60, event: -8 * 60, since: -20 * 60)
        #expect(quiet.clockMoment(after: t) == at(2 * 60))
        // Resting against a limit that lets go in an hour.
        var resting = AgentView()
        resting.limitedSince = at(-60)
        resting.limitResetAt = at(3600)
        #expect(resting.clockMoment(after: t) == at(3600))
        // Both past: nothing more turns.
        #expect(resting.clockMoment(after: at(3601)) == nil)
        #expect(quiet.clockMoment(after: at(3 * 60)) == nil)
    }

    @Test func aTabWhoseAgentHasExitedIsNoSessionInTheSum() {
        var exited = tab(.working, at: -600)
        exited.apply(.status(session: "s", percent: 90, usage: UsageWindows()), from: .claude, at: at(-500))
        exited.apply(ProgramStatusReport(state: .idle, app: "claude-code"), at: at(-400))
        exited.apply(.sessionEnd(session: "s"), from: .claude, at: at(-300))
        exited.programExited(at: at(-300))
        #expect(!exited.hasAgent)
        var idle = tab(.idle, at: -900)
        idle.apply(.status(session: "t", percent: 20, usage: UsageWindows()), from: .claude, at: at(-800))
        let exitedID = UUID(), idleID = UUID()
        let views = AgentSum.tabViews([(exitedID, exited), (idleID, idle)], at: t)
        #expect(views.map(\.key) == [idleID.uuidString])
        // Nor is it the front, though it was heard from last, so its old fill is not shown.
        let s = AgentSum.signals(views, frontSince: nil, at: t)
        #expect(s.sessions.all == 1)
        #expect(s.contextTenths == 2)
    }
}
