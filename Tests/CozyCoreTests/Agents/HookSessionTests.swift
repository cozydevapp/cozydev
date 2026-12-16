import Foundation
import Testing
@testable import CozyCore

/// What one agent session's hooks said, kept apart from any tab.
@Suite struct HookSessionTests {
    let t = Date(timeIntervalSince1970: 1_000_000)

    func at(_ s: TimeInterval) -> Date { t.addingTimeInterval(s) }

    @Test func anEndHeardBeforeItsStartOpensNothing() {
        // Each hook is its own helper process, so a call's end, or a subagent's stop, can reach the app first.
        var s = HookSession()
        s.apply(.toolEnded(call: "c1"), at: at(0))
        s.apply(.agentStopped("ag"), at: at(0))
        let call = s.apply(.toolStarted(call: "c1", kind: .web), at: at(0.01))
        let agent = s.apply(.agentStarted("ag"), at: at(0.02))
        #expect(!call.openedWork && !agent.openedWork)
        #expect(s.tool(at: at(2)) == .none)
        #expect(s.agents == 0 && s.agentIDs.isEmpty)
    }

    @Test func aCallOfASubagentIsNotTheConversationsWork() {
        var s = HookSession()
        let sub = s.apply(.toolStarted(call: "c1", kind: .read, agent: "ag"), at: at(0))
        #expect(!sub.openedWork)
        // The subagent is heard of by its call, though its start never came.
        #expect(s.agentIDs == ["ag"])
        // The conversation's own call and a prompt are its work.
        #expect(s.apply(.toolStarted(call: "c2", kind: .read), at: at(1)).openedWork)
        #expect(s.apply(.promptSubmitted, at: at(2)).openedWork)
    }

    @Test func anotherSessionsStartForgetsWhatTheLastLeftOpen() {
        var s = HookSession()
        s.apply(.sessionStart(session: "s1"), at: at(0))
        s.apply(.toolStarted(call: "c1", kind: .edit), at: at(1))
        s.apply(.agentStarted("ag"), at: at(1))
        s.apply(.compactStarted, at: at(2))
        s.apply(.status(session: "s1", percent: 43, usage: UsageWindows()), at: at(3))
        // The same session starts again after a compaction and keeps what it said.
        #expect(!s.apply(.sessionStart(session: "s1"), at: at(4)).forgot)
        #expect(s.tool(at: at(5)) == .edit && s.agents == 1 && s.compactingSince == at(2) && s.contextTenths == 4)
        let other = s.apply(.sessionStart(session: "s2"), at: at(6))
        #expect(other.forgot && !other.endedSession)
        #expect(s.tool(at: at(8)) == .none && s.agents == 0 && s.agentIDs.isEmpty)
        #expect(s.compactingSince == nil && s.contextTenths == nil)
        // A reading of a third session is that session's start, and its end ends it.
        s.apply(.toolStarted(call: "c2", kind: .read), at: at(9))
        #expect(s.apply(.status(session: "s3", percent: nil, usage: UsageWindows()), at: at(10)).forgot)
        #expect(s.tool(at: at(12)) == .none)
        #expect(!s.apply(.sessionEnd(session: "s2"), at: at(13)).endedSession)
        #expect(s.apply(.sessionEnd(session: "s3"), at: at(14)).endedSession)
    }

    @Test func aCompactionNobodyEndedIsOverAfterTenMinutes() {
        var s = HookSession()
        s.apply(.compactStarted, at: at(0))
        s.apply(.toolStarted(call: "c1", kind: .command), at: at(0))
        s.apply(.agentStarted("ag"), at: at(0))
        // The compaction's silence is the one moment the session changes by itself.
        #expect(s.nextChange(after: at(2)) == at(600))
        s.apply(.status(session: "s", percent: 40, usage: UsageWindows()), at: at(600))
        #expect(s.compactingSince == nil)
        // The call and the subagent it heard of are still open: silence ends neither.
        #expect(s.tool(at: at(600)) == .command && s.agents == 1)
        #expect(s.nextChange(after: at(600)) == nil)
    }

    @Test func anInterruptEndsTheTurnsCallsButNotItsSubagents() throws {
        // A denial and an Esc send an Interrupt and no Stop, in both agents, and an Esc'd tool gets no PostToolUse.
        // A subagent in the background runs on after an Esc, and one in the foreground sends its own stop.
        let interrupts = [try ClaudeFixtures.event("Interrupt-stop"), try ClaudeFixtures.event("Interrupt-permission_denied"),
                          try CodexFixtures.event("Interrupt")]
        for interrupt in interrupts {
            var s = HookSession()
            s.apply(.promptSubmitted, at: at(0))
            s.apply(.toolStarted(call: "c1", kind: .command), at: at(1))
            s.apply(.agentStarted("ag"), at: at(1))
            s.apply(try #require(interrupt), at: at(5))
            #expect(s.tool(at: at(7)) == .none, "\(String(describing: interrupt))")
            #expect(s.agents == 1 && s.agentIDs == ["ag"], "\(String(describing: interrupt))")
            s.apply(.agentStopped("ag"), at: at(9))
            #expect(s.agents == 0, "\(String(describing: interrupt))")
        }
    }

    @Test func aStatusIsHeardButIsNoEvent() {
        var s = HookSession()
        s.apply(.toolStarted(call: "c1", kind: .read), at: at(1))
        s.apply(.status(session: "s", percent: 40, usage: UsageWindows()), at: at(2))
        #expect(s.eventAt == at(1) && s.heardAt == at(2))
    }
}
