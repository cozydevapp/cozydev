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
        // The call and the subagent it heard of are still open: silence ends neither. The one moment ahead is the
        // quiet's, ten minutes after the reading, when the session that works turns stalled.
        #expect(s.tool(at: at(600)) == .command && s.agents == 1)
        #expect(s.nextChange(after: at(600)) == at(1200))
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

    // MARK: What the hooks alone say

    @Test func aQuestionStaysWhileAnotherToolEnds() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.toolStarted(call: "A", kind: .command), at: at(1))
        s.apply(.asked(kind: .command), at: at(1.01))
        #expect(s.phase(at: at(2)) == .asking)
        // A call of another kind, run beside the question, starts and ends.
        s.apply(.toolStarted(call: "B", kind: .read), at: at(3))
        s.apply(.toolEnded(call: "B"), at: at(4))
        #expect(s.phase(at: at(5)) == .asking && s.phaseSince(at: at(5)) == at(1.01))
        s.apply(.toolEnded(call: "A"), at: at(6))
        #expect(s.phase(at: at(7)) == .working && s.workingSince == at(6))
    }

    @Test func aQuestionThatNamesNothingEndsAtTheNextEvent() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.asked(), at: at(1))
        // A reading of the session and an event stamped before the question are not the conversation's next event.
        s.apply(.status(session: "s", percent: 30, usage: UsageWindows()), at: at(2))
        s.apply(.toolEnded(call: "old"), at: at(0.5))
        #expect(s.phase(at: at(3)) == .asking)
        s.apply(.toolStarted(call: "c", kind: .read), at: at(4))
        #expect(s.phase(at: at(5)) == .working)
    }

    @Test func aQuestionHeardBeforeItsToolsStartIsNotEndedByThatStart() {
        for kind in [AgentKind.claude, .codex] {
            var s = HookSession()
            s.apply(.promptSubmitted, from: kind, at: at(0))
            s.apply(.asked(kind: .command), from: kind, at: at(1))
            s.apply(.toolStarted(call: "c", kind: .command), from: kind, at: at(1))
            #expect(s.phase(at: at(2)) == .asking, "\(kind)")
            s.apply(.toolEnded(call: "c"), from: kind, at: at(9))
            #expect(s.phase(at: at(10)) == .working, "\(kind)")
        }
    }

    @Test func aCodexQuestionBindsToTheNextCallOfItsKindAndNotToOneAlreadyOpen() {
        // Codex asks as its call starts (A5): a command that has run longer than a second is another call, and its end is not the
        // answer. Claude Code asks after its call starts, so its question is the newest open call's.
        var codex = HookSession()
        codex.apply(.promptSubmitted, from: .codex, at: at(0))
        codex.apply(.toolStarted(call: "running", kind: .command), from: .codex, at: at(0.5))
        codex.apply(.asked(kind: .command), from: .codex, at: at(2))
        codex.apply(.toolStarted(call: "asked", kind: .command), from: .codex, at: at(2))
        codex.apply(.toolEnded(call: "running"), from: .codex, at: at(3))
        #expect(codex.phase(at: at(4)) == .asking)
        codex.apply(.toolEnded(call: "asked"), from: .codex, at: at(5))
        #expect(codex.phase(at: at(6)) == .working)
        var claude = HookSession()
        claude.apply(.promptSubmitted, at: at(0))
        claude.apply(.toolStarted(call: "older", kind: .command), at: at(1))
        claude.apply(.toolStarted(call: "asked", kind: .command), at: at(2))
        claude.apply(.asked(kind: .command), at: at(2.01))
        claude.apply(.toolEnded(call: "older"), at: at(3))
        #expect(claude.phase(at: at(4)) == .asking)
        claude.apply(.toolEnded(call: "asked"), at: at(5))
        #expect(claude.phase(at: at(6)) == .working)
    }

    @Test func aStatusReadingEndsNeitherAQuestionNorTheLimit() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.asked(), at: at(1))
        s.apply(.status(session: "s", percent: 40, usage: UsageWindows()), at: at(2))
        #expect(s.phase(at: at(3)) == .asking)
        var limit = HookSession()
        limit.apply(.promptSubmitted, at: at(0))
        limit.apply(.turnFailed(limit: true), at: at(1))
        limit.apply(.status(session: "s", percent: 40, usage: UsageWindows()), at: at(1.5))
        #expect(limit.phase(at: at(3)) == .limited && limit.limitedSince == at(1) && limit.resumedAt == nil)
    }

    @Test func workWithoutAPromptEndsAFinish() {
        // A background task wakes the conversation with no prompt of the person's.
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.turnEnded(), at: at(5))
        #expect(s.phase(at: at(6)) == .done)
        s.apply(.toolStarted(call: "c", kind: .command), at: at(20))
        #expect(s.phase(at: at(21)) == .working && s.workingSince == at(20))
        // The turn that ended is still the last until a prompt.
        #expect(s.lastTurn == HookSession.Ended(end: .done, at: at(5)))
    }

    @Test func aDenialEndsWithTheTurnOrAnInterrupt() throws {
        var ended = HookSession()
        ended.apply(.promptSubmitted, at: at(0))
        ended.apply(.toolStarted(call: "c", kind: .command), at: at(1))
        ended.apply(.asked(kind: .command), at: at(1.01))
        // The call denied gets no end; the turn's end ends the question.
        ended.apply(.turnEnded(), at: at(4))
        #expect(ended.phase(at: at(5)) == .done)
        // A denial and an Esc are an Interrupt in both agents (A3), from each one's recording.
        let interrupts = [
            try ClaudeFixtures.event("Interrupt-permission_denied"), try ClaudeFixtures.event("Interrupt-stop"),
            try CodexFixtures.event("Interrupt"),
        ]
        for interrupt in interrupts {
            var s = HookSession()
            s.apply(.promptSubmitted, at: at(0))
            s.apply(.toolStarted(call: "c", kind: .command), at: at(1))
            s.apply(.asked(kind: .command), at: at(1.01))
            s.apply(try #require(interrupt), at: at(4))
            #expect(s.phase(at: at(5)) == .idle && s.interruptedAt == at(4), "\(String(describing: interrupt))")
        }
    }

    @Test func aReadingThatSaysAnsweredEndsTheQuestion() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.asked(), at: at(1))
        s.answered(at: at(30))
        #expect(s.phase(at: at(31)) == .working && s.workingSince == at(30))
    }

    @Test func aRequestThatFailsAndThenSucceedsIsNoFailedTurn() {
        var s = HookSession()
        s.apply(.promptSubmitted, from: .codex, at: at(0))
        s.apply(.requestEnded(failed: true), from: .codex, at: at(1))
        s.apply(.requestEnded(failed: false), from: .codex, at: at(3))
        s.apply(.turnEnded(), from: .codex, at: at(5))
        #expect(s.phase(at: at(6)) == .done && s.lastTurn?.end == .done)
    }

    @Test func aFailedRequestThenASubagentsStopThenTheEndIsAFailedTurn() {
        // Only a request that succeeded clears the mark (A15): a subagent's stop says nothing of the request.
        var s = HookSession()
        s.apply(.promptSubmitted, from: .codex, at: at(0))
        s.apply(.agentStarted("ag"), from: .codex, at: at(1))
        s.apply(.requestEnded(failed: true), from: .codex, at: at(2))
        s.apply(.agentStopped("ag"), from: .codex, at: at(3))
        s.apply(.turnEnded(), from: .codex, at: at(4))
        #expect(s.phase(at: at(5)) == .failed && s.lastTurn == HookSession.Ended(end: .failed, at: at(4)))
    }

    @Test func aRequestThatFailsAndIsFollowedByNothingFailsAfterThirtySeconds() {
        // Codex retries a request that failed and then waits for the network with no end (A6).
        var s = HookSession()
        s.apply(.promptSubmitted, from: .codex, at: at(0))
        s.apply(.requestEnded(failed: true), from: .codex, at: at(1))
        // A further failed request does not restart the grace.
        s.apply(.requestEnded(failed: true), from: .codex, at: at(10))
        #expect(s.phase(at: at(30)) == .working)
        #expect(s.phase(at: at(32)) == .failed && s.phaseSince(at: at(32)) == at(31))
        #expect(s.nextChange(after: at(10)) == at(31))
    }

    @Test func theLimitRestsUntilTheSessionSpeaksAgain() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.turnFailed(limit: true), at: at(5))
        #expect(s.phase(at: at(600)) == .limited && s.limitedSince == at(5))
        s.apply(.promptSubmitted, at: at(900))
        #expect(s.phase(at: at(901)) == .working && s.resumedAt == at(900) && s.limitedSince == nil)
        // A turn held at the limit that goes on by itself ends it too (A16).
        var held = HookSession()
        held.apply(.turnFailed(limit: true), at: at(5))
        held.apply(.resumed, at: at(700))
        #expect(held.phase(at: at(701)) == .working && held.resumedAt == at(700) && held.limitedSince == nil)
    }

    @Test func aFinishIsOverAfterThirtyMinutesAndAQuestionIsNot() {
        var done = HookSession()
        done.apply(.promptSubmitted, at: at(0))
        done.apply(.turnEnded(), at: at(10))
        #expect(done.phase(at: at(10 + TabAgent.alarmEnds - 1)) == .done)
        #expect(done.phase(at: at(10 + TabAgent.alarmEnds)) == .idle)
        #expect(done.nextChange(after: at(11)) == at(10 + TabAgent.alarmEnds))
        var asked = HookSession()
        asked.apply(.promptSubmitted, at: at(0))
        asked.apply(.asked(), at: at(10))
        #expect(asked.phase(at: at(10 + 2 * TabAgent.alarmEnds)) == .asking)
    }

    @Test func aLateEndOfAnOlderTurnDoesNotEndTheNewOne() {
        // Review Focus 2: the socket reads lines side by side, so the older turn's end can come after the new prompt.
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.promptSubmitted, at: at(5))
        s.apply(.turnEnded(), at: at(3))
        #expect(s.phase(at: at(6)) == .working && s.workingSince == at(5))
        s.apply(.interrupted, at: at(4))
        s.apply(.turnFailed(limit: true), at: at(4))
        #expect(s.phase(at: at(7)) == .working && s.lastTurn == nil)
    }

    @Test func aPlanCountsItsStepsAndStampsEachOneDone() {
        var s = HookSession()
        s.apply(.plan(steps: 3, done: 0), at: at(0))
        #expect(s.plan == HookSession.Plan(steps: 3, done: 0) && s.stepDoneAt == nil)
        s.apply(.stepDone, at: at(1))
        #expect(s.plan == HookSession.Plan(steps: 3, done: 1) && s.stepDoneAt == at(1))
        s.apply(.stepAdded, at: at(2))
        #expect(s.plan == HookSession.Plan(steps: 4, done: 1))
        // A plan written again with more done stamps a step; one with as many done stamps nothing.
        s.apply(.plan(steps: 4, done: 3), at: at(3))
        #expect(s.plan == HookSession.Plan(steps: 4, done: 3) && s.stepDoneAt == at(3))
        s.apply(.plan(steps: 5, done: 3), at: at(4))
        #expect(s.stepDoneAt == at(3))
        // Never past its steps.
        for k in 5..<9 { s.apply(.stepDone, at: at(Double(k))) }
        #expect(s.plan == HookSession.Plan(steps: 5, done: 5) && s.stepDoneAt == at(6))
        // A step added to a plan all done begins a new plan of one.
        s.apply(.stepAdded, at: at(10))
        #expect(s.plan == HookSession.Plan(steps: 1, done: 0))
    }

    @Test func aPlanAllDoneIsLetGoAtTheNextPrompt() {
        var s = HookSession()
        s.apply(.plan(steps: 2, done: 1), at: at(0))
        s.apply(.promptSubmitted, at: at(1))
        #expect(s.plan == HookSession.Plan(steps: 2, done: 1))
        s.apply(.stepDone, at: at(2))
        s.apply(.promptSubmitted, at: at(3))
        #expect(s.plan == nil)
        // And any plan at the session's end.
        s.apply(.sessionStart(session: "s"), at: at(4))
        s.apply(.plan(steps: 2, done: 0), at: at(5))
        s.apply(.sessionEnd(session: "s"), at: at(6))
        #expect(s.plan == nil)
    }

    /// The hooks of one recorded turn, each as its agent's adapter reads it (nil for a hook cozydev does not keep),
    /// with its second in the turn.
    func recorded(_ kind: AgentKind, _ name: String) throws -> [(t: Double, event: HookEvent?)] {
        let folder = kind == .claude ? ClaudeFixtures.folder : CodexFixtures.folder
        let data = try Data(contentsOf: folder.appendingPathComponent(name + ".jsonl"))
        return try String(decoding: data, as: UTF8.self).split(separator: "\n").map { line in
            let json = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
            let t = try #require(json["t"] as? Double)
            return (t, kind == .claude ? ClaudeAdapter.event(json) : CodexAdapter.event(json))
        }
    }

    @Test func aRecordedTurnOfEachAgentWalksThePhasesInOrder() throws {
        // Each line is applied at its own stamp, in the order the hooks ran, and the phase is read at every line's
        // stamp, a hook cozydev does not keep among them, so a grace that passes between two events is seen.
        func walk(_ kind: AgentKind, _ name: String) throws -> [HookSession.Phase] {
            var s = HookSession()
            var phases: [HookSession.Phase] = []
            for (second, event) in try recorded(kind, name) {
                if let event { s.apply(event, from: kind, at: at(second)) }
                let phase = s.phase(at: at(second))
                if phases.last != phase { phases.append(phase) }
            }
            return phases
        }
        #expect(try walk(.claude, "turn-permission") == [.working, .asking, .working, .done])
        #expect(try walk(.codex, "turn-permission") == [.working, .asking, .working, .done])
        // Codex's question and its call's start come in the same millisecond, and either may be read first.
        var swapped = HookSession()
        var phases: [HookSession.Phase] = []
        var lines = try recorded(.codex, "turn-permission")
        let asked = try #require(lines.firstIndex { if case .asked? = $0.event { return true } else { return false } })
        lines.swapAt(asked, asked + 1)
        if case .toolStarted? = lines[asked].event {} else { Issue.record("the line after the question is not its call") }
        for (second, event) in lines {
            if let event { swapped.apply(event, from: .codex, at: at(second)) }
            let phase = swapped.phase(at: at(second))
            if phases.last != phase { phases.append(phase) }
        }
        #expect(phases == [.working, .asking, .working, .done])
        #expect(try walk(.claude, "turn-failed") == [.working, .failed])
        // Codex's failed turn has no end (A6): ten requests fail, the first at 0.123 s, so the turn counts as failed
        // from 30.123 s, which the request at 31.351 s is the first line to see; the person's Esc at 90.5 s is an
        // interrupt, which leaves the session idle.
        #expect(try walk(.codex, "turn-failed") == [.working, .failed, .idle])
    }

    // MARK: Lines out of order, the mark and the limit's edges

    @Test func aLatePromptOrQuestionOfATurnAlreadyEndedStartsNothing() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.turnEnded(), at: at(10))
        s.apply(.promptSubmitted, at: at(9))
        s.apply(.asked(), at: at(9.5))
        #expect(s.phase(at: at(11)) == .done && s.lastTurn == HookSession.Ended(end: .done, at: at(10)))
        // A prompt after the end is a new turn.
        s.apply(.promptSubmitted, at: at(12))
        #expect(s.phase(at: at(13)) == .working)
    }

    @Test func aProgramThatStopsWorkingLeavesAFailedRequestMarked() {
        // Only a request that succeeded clears the mark (A15).
        var s = HookSession()
        s.apply(.promptSubmitted, from: .codex, at: at(0))
        s.apply(.requestEnded(failed: true), from: .codex, at: at(1))
        s.dropWork()
        s.apply(.toolStarted(call: "c", kind: .command), from: .codex, at: at(2))
        s.apply(.turnEnded(), from: .codex, at: at(3))
        #expect(s.lastTurn == HookSession.Ended(end: .failed, at: at(3)))
    }

    @Test func aLateLineMovesNoStampBack() {
        var s = HookSession()
        s.apply(.toolStarted(call: "c", kind: .read), at: at(10))
        s.apply(.toolEnded(call: "old"), at: at(4))
        #expect(s.heardAt == at(10) && s.eventAt == at(10))
    }

    @Test func aRepeatedLimitIsNoResumeAndAnInterruptThatEndsTheLimitIs() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.turnFailed(limit: true), at: at(5))
        s.apply(.turnFailed(limit: true), at: at(60))
        #expect(s.phase(at: at(61)) == .limited && s.resumedAt == nil && s.limitedSince == at(5))
        s.apply(.interrupted, at: at(90))
        #expect(s.phase(at: at(91)) == .idle && s.limitedSince == nil && s.resumedAt == at(90))
    }
}

extension HookSessionTests {
    @Test func theResetIsTheOneThatStoodWhenTheLimitWasMet() {
        let hour: TimeInterval = 3600
        var ledger = UsageLedger()
        ledger.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(hour)), week: UsageWindow(used: 60, resetsAt: at(80 * hour))),
                    of: .codex, at: at(0))
        var s = HookSession()
        s.apply(.promptSubmitted, from: .codex, at: at(1))
        s.apply(.turnFailed(limit: true), from: .codex, at: at(10))
        s.takeReset(from: ledger, kind: .codex)
        #expect(s.limitResetAt == at(hour))
        // Two hours on, another session's readings: the five hours started again and are full again, with a later
        // reset. The resting session keeps the reset that stood when its limit was met.
        ledger.read(UsageWindows(five: UsageWindow(used: 0, resetsAt: at(7 * hour))), of: .codex, at: at(2 * hour))
        ledger.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(7 * hour))), of: .codex, at: at(3 * hour))
        s.takeReset(from: ledger, kind: .codex)
        #expect(s.limitResetAt == at(hour))
        // The limit met again while the session rests is the same rest, with the same reset.
        s.apply(.turnFailed(limit: true), from: .codex, at: at(3 * hour + 1))
        s.takeReset(from: ledger, kind: .codex)
        #expect(s.limitResetAt == at(hour) && s.view(kind: .codex, at: at(3 * hour + 2)).limitResetAt == at(hour))
        // The session goes on: the reset goes with the limit.
        s.apply(.promptSubmitted, from: .codex, at: at(3 * hour + 10))
        #expect(s.limitResetAt == nil)
        // A limit met with no window full has no reset, and a full window read later does not make one up.
        var calm = UsageLedger()
        calm.read(UsageWindows(five: UsageWindow(used: 70, resetsAt: at(7 * hour))), of: .codex, at: at(3 * hour + 11))
        s.apply(.turnFailed(limit: true), from: .codex, at: at(3 * hour + 20))
        s.takeReset(from: calm, kind: .codex)
        calm.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(9 * hour))), of: .codex, at: at(4 * hour))
        s.takeReset(from: calm, kind: .codex)
        #expect(s.limitedSince != nil && s.limitResetAt == nil)
    }
}


/// The branch's two readers' cases (Codex and /code-review high), each a fault they found in how a session reads
/// its hooks.
@Suite struct HookSessionReadersTests {
    let t = Date(timeIntervalSince1970: 1_000_000)

    func at(_ s: TimeInterval) -> Date { t.addingTimeInterval(s) }

    /// An older turn's end heard after the new prompt is reported as dropped, so a tab holding the session does not
    /// answer it with a rest in the middle of the new turn.
    @Test func anOlderTurnsLateEndIsSaidToBeDropped() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.promptSubmitted, at: at(10))
        #expect(s.apply(.turnEnded(rests: true, background: 1), at: at(5)).dropped)
        #expect(!s.apply(.turnEnded(rests: false, background: 0), at: at(20)).dropped)
    }

    /// A subagent's tool end is not the person's answer: a question that named nothing waits on.
    @Test func aSubagentsToolEndDoesNotAnswerALooseQuestion() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.toolStarted(call: "c1", kind: .read, agent: "ag"), at: at(1))
        s.apply(.asked(), at: at(2))
        s.apply(.toolEnded(call: "c1", agent: "ag"), at: at(3))
        s.apply(.agentStopped("ag"), at: at(4))
        #expect(s.phase(at: at(5)) == .asking)
        // The conversation's own call does answer it.
        s.apply(.toolStarted(call: "c2", kind: .read), at: at(6))
        #expect(s.phase(at: at(7)) != .asking)
    }

    /// A tool's end that says it is a subagent's is the subagent's, though its start was never heard; one that
    /// says nothing is the conversation's, as the first hook of a session found asking (Codex's reading).
    @Test func aToolEndThatNamesItsSubagentIsTheSubagents() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.asked(), at: at(1))
        s.apply(.toolEnded(call: "c1", agent: "ag"), at: at(2))
        #expect(s.phase(at: at(3)) == .asking)
        s.apply(.toolEnded(call: "c2"), at: at(4))
        #expect(s.phase(at: at(5)) != .asking)
    }

    /// A subagent finishing after the main turn met the limit is no going on: the limit stands.
    @Test func aSubagentsLateLinesDoNotEndTheLimit() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.agentStarted("ag"), at: at(1))
        s.apply(.toolStarted(call: "c1", kind: .read, agent: "ag"), at: at(2))
        s.apply(.turnFailed(limit: true), at: at(3))
        s.apply(.toolEnded(call: "c1", agent: "ag"), at: at(4))
        s.apply(.agentStopped("ag"), at: at(5))
        #expect(s.phase(at: at(6)) == .limited)
        #expect(s.resumedAt == nil)
    }

    /// Typing at a tab that shows a failure the grace made, while the session works on, clears the failure and
    /// leaves the work: a retry that succeeds is still work.
    @Test func seeingAFailureTheGraceMadeLeavesTheWork() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.requestEnded(failed: true, limit: false), at: at(1))
        let failing = at(1 + HookSession.requestGrace + 1)
        #expect(s.phase(at: failing) == .failed)
        s.seen(at: failing)
        #expect(s.phase(at: failing) == .working)
    }

    /// A failure the grace made is over after the alarm's thirty minutes, as a turn's failure is.
    @Test func aFailureTheGraceMadeEndsWithTheAlarm() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.requestEnded(failed: true, limit: false), at: at(1))
        let failed = at(1 + HookSession.requestGrace)
        #expect(s.phase(at: failed.addingTimeInterval(60)) == .failed)
        let over = failed.addingTimeInterval(TabAgent.alarmEnds)
        #expect(s.phase(at: over) == .idle)
        #expect(s.nextChange(after: failed.addingTimeInterval(60)) == over)
    }

    /// A request's success stamped before a failure that came first does not clear it: outcomes go by their stamps.
    @Test func aSuccessStampedBeforeAFailureDoesNotClearIt() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.requestEnded(failed: true, limit: false), at: at(2))
        s.apply(.requestEnded(failed: false, limit: false), at: at(1))
        s.apply(.turnEnded(rests: false, background: 0), at: at(3))
        #expect(s.phase(at: at(4)) == .failed)
    }

    /// A question is a change to come by itself: it turns urgent after the sweep and is over after the alarm, so a
    /// session alone outside any tab is asked again then.
    @Test func aQuestionSaysWhenItWillChange() {
        var s = HookSession()
        s.apply(.promptSubmitted, at: at(0))
        s.apply(.asked(), at: at(1))
        #expect(s.nextChange(after: at(2)) == at(1 + Director.sweep))
        #expect(s.nextChange(after: at(2 + Director.sweep)) == at(1 + TabAgent.alarmEnds))
    }
}
