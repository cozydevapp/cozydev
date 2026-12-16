import Foundation
import Testing
@testable import CozyCore

@Suite struct AgentStatsTests {
    let t = Date(timeIntervalSince1970: 1_000_000)

    @Test func tabsAreKeyedByPlaceWithTheirWaitDotPhaseAndApp() {
        var asking = TabAgent()
        asking.apply(ProgramStatusReport(state: .blocked, kind: .permission, app: "smoke"), at: t)
        var working = TabAgent()
        working.apply(ProgramStatusReport(state: .working), at: t)
        let json = AgentStats.json([asking, working, TabAgent()], at: t)
        #expect(json == #"{"0":{"app":"smoke","dot":"asking","phase":"asking","waiting":"asking"},"1":{"dot":"working","phase":"working","waiting":"none"},"2":{"dot":"none","phase":"idle","waiting":"none"}}"#)
    }

    @Test func aQuestionThatHasWaitedIsUrgent() {
        var a = TabAgent()
        a.apply(ProgramStatusReport(state: .blocked, kind: .question), at: t)
        let json = AgentStats.json([a], at: t.addingTimeInterval(SceneSignals.urgentAfter))
        #expect(json.contains(#""dot":"urgent""#))
    }

    @Test func theHookLinesAreCountedBesideTheTabs() {
        var a = TabAgent()
        a.apply(ProgramStatusReport(state: .working), at: t)
        a.apply(.toolStarted(call: "c", kind: .edit), at: t)
        let counts = AgentStats.HookCounts(accepted: 3, strangers: 2, flooded: 1, garbled: 4)
        let json = AgentStats.json([a], at: t, hooks: counts)
        #expect(json == #"{"0":{"dot":"working:edit","phase":"working","waiting":"none"},"hooks":{"accepted":3,"flooded":1,"garbled":4,"strangers":2}}"#)
    }

    @Test func aTurnThatFailedIsWrittenAsFailedAndOneAtTheLimitAsLimited() {
        // The pond shows a failure as a finish and its frames hold no tab dot (A27): the stats are where a failed
        // tab is read.
        var failed = TabAgent()
        failed.apply(ProgramStatusReport(state: .done, app: "claude-code"), at: t)
        failed.apply(.turnFailed(limit: false), at: t)
        var limited = TabAgent()
        limited.apply(ProgramStatusReport(state: .done, app: "claude-code"), at: t)
        limited.apply(.turnFailed(limit: true), at: t)
        let json = AgentStats.json([failed, limited], at: t)
        #expect(json == #"{"0":{"app":"claude-code","dot":"failed","phase":"failed","waiting":"failed"},"1":{"app":"claude-code","dot":"none","phase":"limited","waiting":"none"}}"#)
    }

    @Test func theSessionsOutsideAreWrittenByKindAndPhaseWithNoId() {
        // A session in another terminal is read here in the real-agent check: while its agent lives, and not after.
        var o = OutsideSessions()
        _ = o.take(HookLine(origin: .outside, kind: .claude, session: "secret-a", time: t, event: .promptSubmitted), from: 100, at: t)
        _ = o.take(HookLine(origin: .outside, kind: .codex, session: "secret-b", time: t, event: .asked()), from: 200, at: t)
        let json = AgentStats.json([], at: t, outside: AgentStats.Outside(accepted: 2, sessions: o.phases(at: t)))
        #expect(json == #"{"outside":{"accepted":2,"sessions":[{"kind":"claude","phase":"working"},{"kind":"codex","phase":"asking"}]}}"#)
        #expect(!json.contains("secret"))
    }

    @Test func theRunsOfClaudeAgentsAreWrittenSoAQuietMinuteCanBeSeenToRunNone() {
        // The real-agent check reads it twice a minute apart with nothing asking and expects the same number.
        #expect(AgentStats.json([], at: t, readings: 3) == #"{"readings":3}"#)
    }

    @Test func noTabsIsAnEmptyObject() {
        #expect(AgentStats.json([], at: t) == "{}")
    }
}
