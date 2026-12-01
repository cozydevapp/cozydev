import Foundation
import Testing
@testable import CozyCore

@Suite struct AgentStatsTests {
    let t = Date(timeIntervalSince1970: 1_000_000)

    @Test func tabsAreKeyedByPlaceWithTheirWaitDotAndApp() {
        var asking = TabAgent()
        asking.apply(ProgramStatusReport(state: .blocked, kind: .permission, app: "smoke"), at: t)
        var working = TabAgent()
        working.apply(ProgramStatusReport(state: .working), at: t)
        let json = AgentStats.json([asking, working, TabAgent()], at: t)
        #expect(json == #"{"0":{"app":"smoke","dot":"asking","waiting":"asking"},"1":{"dot":"working","waiting":"none"},"2":{"dot":"none","waiting":"none"}}"#)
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
        #expect(json == #"{"0":{"dot":"working:edit","waiting":"none"},"hooks":{"accepted":3,"flooded":1,"garbled":4,"strangers":2}}"#)
    }

    @Test func noTabsIsAnEmptyObject() {
        #expect(AgentStats.json([], at: t) == "{}")
    }
}
