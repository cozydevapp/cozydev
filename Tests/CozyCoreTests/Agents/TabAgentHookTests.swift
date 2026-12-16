import Foundation
import Testing
@testable import CozyCore

@Suite struct TabAgentHookTests {
    let t = Date(timeIntervalSince1970: 1_000_000)

    func at(_ s: TimeInterval) -> Date { t.addingTimeInterval(s) }

    /// A tab whose program says it is working, as Claude Code does through OSC 7501.
    func working() -> TabAgent {
        var a = TabAgent()
        a.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: t)
        return a
    }

    @Test func toolHeldAtLeastOneAndAHalfSeconds() {
        var a = working()
        a.apply(.toolStarted(call: "c1", kind: .read), at: at(0))
        a.apply(.toolEnded(call: "c1"), at: at(0.2))
        #expect(a.dot(at: at(1)) == .working(.read))
        #expect(a.signals(at: at(1)).tool == .read)
        #expect(a.dot(at: at(1.6)) == .working(.none))
        #expect(a.signals(at: at(1.6)).tool == .none)
        // The hold's end is a moment the store wakes for.
        #expect(a.nextChange(after: at(0.2)) == at(1.5))
    }

    @Test func newestOpenCallWins() {
        var a = working()
        a.apply(.toolStarted(call: "c1", kind: .read), at: at(0))
        a.apply(.toolStarted(call: "c2", kind: .edit), at: at(2))
        #expect(a.dot(at: at(2.1)) == .working(.edit))
        a.apply(.toolEnded(call: "c2"), at: at(3))
        // Read is still open: it shows again once edit has been up its hold.
        #expect(a.dot(at: at(3.1)) == .working(.edit))
        #expect(a.dot(at: at(3.6)) == .working(.read))
        a.apply(.toolEnded(call: "c1"), at: at(6))
        #expect(a.dot(at: at(8)) == .working(.none))
    }

    @Test func aCallWithoutAKindOpensNothing() {
        var a = working()
        a.apply(.toolStarted(call: "c1", kind: .command), at: at(0))
        a.apply(.toolStarted(call: "c2", kind: .none), at: at(2))
        #expect(a.dot(at: at(4)) == .working(.command))
    }

    @Test func anEndHeardBeforeItsStartClosesTheCall() {
        // Async hooks may arrive out of order.
        var a = working()
        a.apply(.toolEnded(call: "c1"), at: at(0))
        a.apply(.toolStarted(call: "c1", kind: .web), at: at(0.01))
        #expect(a.dot(at: at(0.02)) == .working(.none))
    }

    @Test func aCommitsEndIsAnEndLikeAnyOther() {
        // The flag is the garden's: the tab's agent is the same with it and without it.
        var flagged = working(), plain = working()
        for (call, time) in [("c1", 0.0), ("c2", 2.0)] {
            flagged.apply(.toolStarted(call: call, kind: .command), at: at(time))
            plain.apply(.toolStarted(call: call, kind: .command), at: at(time))
            flagged.apply(.toolEnded(call: call, commit: true), at: at(time + 0.2))
            plain.apply(.toolEnded(call: call), at: at(time + 0.2))
            #expect(flagged == plain)
        }
        #expect(flagged.dot(at: at(4)) == .working(.none))
    }

    @Test func openCallsClearWhenNotWorking() {
        // Esc during a tool: no PostToolUse comes, only the program's idle.
        var a = working()
        a.apply(.toolStarted(call: "c1", kind: .command), at: at(0))
        a.apply(.agentStarted("ag"), at: at(0))
        a.apply(ProgramStatusReport(state: .idle, app: "claude-code"), at: at(5))
        a.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(6))
        #expect(a.dot(at: at(6)) == .working(.none))
        #expect(a.signals(at: at(6)).tool == .none)
        #expect(a.signals(at: at(6)).agents == 0)
        // A new prompt and the program's exit clear them too.
        let ends: [(inout TabAgent) -> Void] = [{ $0.promptStarted(at: at(8)) }, { $0.programExited(at: at(8)) }]
        for end in ends {
            var b = working()
            b.apply(.toolStarted(call: "c1", kind: .edit), at: at(7))
            end(&b)
            b.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(9))
            #expect(b.dot(at: at(10)) == .working(.none))
        }
    }

    @Test func aSubRecordsReportLeavesTheCallsOpen() {
        var a = working()
        a.apply(.toolStarted(call: "c1", kind: .command), at: at(0))
        a.apply(ProgramStatusReport(state: .idle, id: "sub"), at: at(1))
        #expect(a.dot(at: at(2)) == .working(.command))
    }

    @Test func aLongBuildKeepsItsToolAndItsSubagentsPastTenMinutes() {
        // A build or a test run that takes eleven minutes, with a subagent at work beside it: the tool and the
        // subagent used to go after ten silent minutes, as if their ends were lost.
        var a = working()
        a.apply(.toolStarted(call: "build", kind: .command), at: at(0))
        a.apply(.agentStarted("ag"), at: at(0))
        let eleven = at(11 * 60)
        #expect(a.signals(at: eleven).tool == .command)
        #expect(a.dot(at: eleven) == .working(.command))
        #expect(a.signals(at: eleven).agents == 1)
        // Nothing is waiting to end them by itself: the one moment ahead is the quiet's, when the tab that works
        // turns stalled, and it ends nothing.
        #expect(a.nextChange(after: at(1)) == at(SceneSignals.stalledAfter * 60))
        // Their ends end them.
        a.apply(.toolEnded(call: "build"), at: eleven)
        a.apply(.agentStopped("ag"), at: eleven)
        #expect(a.signals(at: eleven.addingTimeInterval(2)).tool == .none)
        #expect(a.signals(at: eleven.addingTimeInterval(2)).agents == 0)
    }

    @Test func agentsCountAndCap() {
        var a = working()
        for i in 0..<9 { a.apply(.agentStarted("ag\(i)"), at: at(Double(i))) }
        #expect(a.hookAgents.count == 9)
        #expect(a.signals(at: at(10)).agents == 7)
        a.apply(.agentStopped("ag0"), at: at(11))
        a.apply(.agentStopped("ag1"), at: at(11))
        a.apply(.agentStopped("ag2"), at: at(11))
        #expect(a.signals(at: at(12)).agents == 6)
    }

    @Test func aStopHeardBeforeItsStartEndsTheAgent() {
        var a = working()
        a.apply(.agentStopped("ag"), at: at(0))
        a.apply(.agentStarted("ag"), at: at(0.01))
        #expect(a.signals(at: at(1)).agents == 0)
    }

    @Test func aSubagentStopNeverStartedChangesNothing() throws {
        // Claude Code sends a SubagentStop with a fresh id and no start after every turn.
        let stop = try #require(try ClaudeFixtures.event("SubagentStop-unstarted"))
        var a = working()
        a.apply(.promptSubmitted, at: at(0))
        a.apply(.toolStarted(call: "c1", kind: .command), at: at(1))
        a.apply(.agentStarted("ag"), at: at(1))
        a.apply(.turnEnded(rests: true), at: at(10))
        let before = a
        a.apply(stop, at: at(10.5))
        #expect(a.hookAgents == before.hookAgents)
        #expect(a.signals(at: at(12)) == before.signals(at: at(12)))
        #expect(a.dot(at: at(12)) == before.dot(at: at(12)) && a.waitingSince == before.waitingSince)
        #expect(a.nextChange(after: at(11)) == before.nextChange(after: at(11)))
        // It stamps nothing either: the activity a theme reads is the turn's, not this stop's.
        #expect(a.eventAt == before.eventAt && a.hooks.heardAt == before.hooks.heardAt)
    }

    @Test func aChildRecordIsNoSubagentWithoutHooks() {
        // Since Claude Code 2.1.326 a background shell is a child record too, and nothing documented tells the two
        // apart: a development server stood in the scene as a klump for the whole session.
        var a = working()
        a.apply(ProgramStatusReport(state: .working, id: "bdu9jzj10", title: "Sleep for 150 seconds in the background"), at: t)
        a.apply(ProgramStatusReport(state: .working, id: "ae5f5f137513c6e75"), at: t)
        #expect(a.signals(at: at(1)).agents == 0)
        a.apply(.agentStarted("ae5f5f137513c6e75"), at: at(2))
        #expect(a.signals(at: at(3)).agents == 1)
    }

    @Test func compaction() {
        var a = working()
        a.apply(.compactStarted, at: at(10))
        #expect(a.compactingSince == at(10))
        #expect(a.signals(at: at(11)).compactingSince == at(10))
        #expect(a.signals(at: at(11)).compactedAt == nil)
        a.apply(.compactEnded, at: at(40))
        #expect(a.compactingSince == nil)
        #expect(a.compactedAt == at(40))
        let s = a.signals(at: at(41))
        #expect(s.compactingSince == nil)
        #expect(s.compactedAt == at(40))
    }

    @Test func aCompactionWithoutAnEndStopsAfterTenMinutes() {
        var a = working()
        a.apply(.compactStarted, at: at(0))
        #expect(a.signals(at: at(599)).compactingSince == at(0))
        #expect(a.signals(at: at(600)).compactingSince == nil)
    }

    @Test func sessionEndForgetsHookState() {
        var a = working()
        a.apply(.sessionStart(session: "s1"), at: at(0))
        a.apply(.toolStarted(call: "c1", kind: .edit), at: at(1))
        a.apply(.agentStarted("ag"), at: at(1))
        a.apply(.compactStarted, at: at(2))
        a.apply(ProgramStatusReport(state: .working, id: "x"), at: at(2))
        // An end of another session, heard late, is not this one's.
        a.apply(.sessionEnd(session: "s0"), at: at(3))
        #expect(a.hookAgents == ["ag"])
        a.apply(.sessionEnd(session: "s1"), at: at(4))
        #expect(a.hookAgents.isEmpty)
        #expect(a.hookTool == .none)
        #expect(a.compactingSince == nil)
        #expect(a.compactedAt == nil)
        #expect(a.dot(at: at(10)) == .working(.none))
        // What the hooks started is gone with them, and a child record is still no subagent.
        #expect(a.signals(at: at(10)).agents == 0)
    }

    @Test func aStartOfTheSameSessionKeepsWhatItSaid() {
        // Claude Code starts the session again, with the same id, after a compaction.
        var a = working()
        a.apply(.sessionStart(session: "s1"), at: at(0))
        a.apply(.agentStarted("ag"), at: at(1))
        a.apply(.compactStarted, at: at(2))
        a.apply(.sessionStart(session: "s1"), at: at(3))
        a.apply(.compactEnded, at: at(4))
        #expect(a.hookAgents == ["ag"])
        #expect(a.compactedAt == at(4))
        // Another session is a fresh start.
        a.apply(.sessionStart(session: "s2"), at: at(5))
        #expect(a.hookAgents.isEmpty)
        #expect(a.compactedAt == nil)
    }

    @Test func aNewPromptClosesCallsLeftOpen() {
        // A start heard after its turn ended, as async hooks may be, does not linger into the next turn.
        var a = working()
        a.apply(.toolStarted(call: "late", kind: .web), at: at(0))
        a.apply(.promptSubmitted, at: at(10))
        #expect(a.dot(at: at(10)) == .working(.none))
    }

    @Test func hookStateIsBounded() {
        var a = working()
        for i in 0..<1000 {
            a.apply(.toolStarted(call: "c\(i)", kind: .read), at: at(Double(i) * 0.01))
            a.apply(.agentStarted("ag\(i)"), at: at(Double(i) * 0.01))
            a.apply(.toolEnded(call: "e\(i)"), at: at(Double(i) * 0.01))
        }
        #expect(a.hookAgents.count == TabAgent.recordCap)
        #expect(a.hookCallCount == TabAgent.recordCap)
        #expect(a.hookAgents.contains("ag999") && !a.hookAgents.contains("ag0"))
        #expect(a.signals(at: at(11)).agents == 7)
    }

    // MARK: The rest behind a turn

    /// A tab whose Claude has answered with only a shell or a monitor left behind the turn.
    func resting(at seconds: TimeInterval = 10) -> TabAgent {
        var a = working()
        a.apply(.turnEnded(rests: true), at: at(seconds))
        return a
    }

    func isWorking(_ a: TabAgent, at seconds: TimeInterval) -> Bool {
        if case .working = a.dot(at: at(seconds)) { return true }
        return false
    }

    @Test func aTurnThatEndsOnBackgroundWorkShowsTheTabDone() {
        let a = resting()
        #expect(a.waiting(at: at(11)) == .done && a.dot(at: at(11)) == .done)
        #expect(a.waitingSince == at(10) && a.alarm(at: at(11)) == .moving)
        #expect(a.signals(at: at(11)).waiting == .done && a.signals(at: at(11)).workingSince == nil)
        #expect(a.notice?.waiting == .done && a.notice?.since == at(10))
        // The alarm's own moments are a rest's too, so the store wakes for them.
        #expect(a.nextChange(after: at(11)) == at(10 + Director.sweep))
        // A turn with nothing behind it leaves the tab to the program's own word, as before.
        var plain = working()
        plain.apply(.turnEnded(), at: at(10))
        #expect(plain.waiting(at: at(11)) == .none && isWorking(plain, at: 11))
    }

    @Test func theProgramsStillRunningReportLeavesTheRest() {
        // The Stop hook came before the root's report in one run of the probe and after it in another.
        var a = resting()
        a.apply(ProgramStatusReport(state: .working, app: "claude-code", msg: "1 shell still running"), at: at(10.4))
        #expect(a.waiting(at: at(11)) == .done && a.waitingSince == at(10))
        #expect(a.signals(at: at(11)).workingSince == nil)
        #expect(a.notice?.msg == "1 shell still running")
    }

    @Test func theProgramsOwnWordWinsOverTheRest() {
        var a = resting()
        a.apply(ProgramStatusReport(state: .done, app: "claude-code"), at: at(20))
        #expect(a.waiting(at: at(21)) == .done && a.waitingSince == at(20))
        var asked = resting()
        asked.apply(ProgramStatusReport(state: .blocked, kind: .question, app: "claude-code"), at: at(20))
        #expect(asked.waiting(at: at(21)) == .asking)
        // After it, the rest is over: the next work shows as work.
        var idle = resting()
        idle.apply(ProgramStatusReport(state: .idle, app: "claude-code"), at: at(20))
        idle.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(30))
        #expect(idle.waiting(at: at(31)) == .none && isWorking(idle, at: 31))
    }

    @Test func workEndsTheRest() {
        let wakes: [HookEvent] = [.promptSubmitted, .toolStarted(call: "c", kind: .read), .agentStarted("ag")]
        for event in wakes {
            var a = resting()
            a.apply(event, at: at(30))
            // Past the wake's bridge the work shows as work.
            let past = 30 + TabAgent.wakeBridge + 1
            #expect(a.waiting(at: at(past)) == .none && isWorking(a, at: past), "\(event)")
            // The root already says working and sends nothing new, so the unbroken work is counted from here.
            #expect(a.signals(at: at(past)).workingSince == at(30), "\(event)")
        }
        // A call heard late from a subagent is not the conversation's work.
        var a = resting()
        a.apply(.toolStarted(call: "c", kind: .read, agent: "late"), at: at(30))
        #expect(a.waiting(at: at(30 + TabAgent.wakeBridge + 1)) == .done)
    }

    @Test func aWakeNobodyTypedBlinksNothing() {
        // A monitor wakes Claude for a second: the scene's lights and alarm must not see the wait go and come back,
        // or the man flies a new swarm to the tab at every tick.
        var a = resting(at: 10)
        a.apply(.promptSubmitted, at: at(29))
        a.apply(.toolStarted(call: "c", kind: .read), at: at(29.2))
        #expect(a.waiting(at: at(29.5)) == .done && a.dot(at: at(29.5)) == .done && a.waitingSince == at(10))
        #expect(a.signals(at: at(29.5)).waiting == .done && a.signals(at: at(29.5)).workingSince == nil)
        #expect(a.nextChange(after: at(29.5)) == at(29 + TabAgent.wakeBridge))
        a.apply(.turnEnded(rests: true), at: at(30))
        #expect(a.waiting(at: at(30.5)) == .done && a.waitingSince == at(10))
        // A wake that works longer than the bridge shows its work, counted from the wake.
        a.apply(.promptSubmitted, at: at(49))
        let past = 49 + TabAgent.wakeBridge + 1
        #expect(a.waiting(at: at(past)) == .none && isWorking(a, at: past))
        #expect(a.signals(at: at(past)).workingSince == at(49))
    }

    @Test func aStartHeardAfterItsEndWakesNothing() {
        // Each hook is its own helper process, so a call's start can reach the app after its end and the turn's.
        var a = working()
        a.apply(.toolEnded(call: "c"), at: at(9))
        a.apply(.agentStopped("ag"), at: at(9))
        a.apply(.turnEnded(rests: true), at: at(10))
        a.apply(.toolStarted(call: "c", kind: .read), at: at(10.2))
        a.apply(.agentStarted("ag"), at: at(10.3))
        #expect(a.waiting(at: at(30)) == .done && a.waitingSince == at(10))
    }

    @Test func aWakeThatShowedItsWorkEndsInANewWait() {
        // Past the bridge the scene has shown work: the answer after it is new, and its alarm moves from its own end.
        var a = resting(at: 10)
        a.apply(.promptSubmitted, at: at(1200))
        a.apply(.turnEnded(rests: true), at: at(1320))
        #expect(a.waitingSince == at(1320) && a.alarm(at: at(1321)) == .moving)
    }

    @Test func aRestAfterAnUnseenRestIsTheSameWait() {
        // A monitor wakes Claude for a second at a time: one alarm, not one a tick.
        var a = resting(at: 10)
        for wake in [29.0, 49.0] {
            a.apply(.promptSubmitted, at: at(wake))
            a.apply(.turnEnded(rests: true), at: at(wake + 1))
        }
        #expect(a.waiting(at: at(51)) == .done && a.waitingSince == at(10) && a.notice?.since == at(10))
    }

    @Test func aKeyPressMakesTheRestSeenAndTheNextOneNew() {
        var a = resting(at: 10)
        a.userInput(at: at(12))
        #expect(a.waiting(at: at(13)) == .none && a.dot(at: at(13)) == .none && a.waitingSince == nil)
        // The person's own prompt while the monitor lives: its answer is a wait of its own.
        a.apply(.promptSubmitted, at: at(29))
        // Its work shows at once: only a wake nobody typed is bridged.
        #expect(a.waiting(at: at(29.5)) == .none && isWorking(a, at: 29.5))
        a.apply(.turnEnded(rests: true), at: at(30))
        #expect(a.waiting(at: at(31)) == .done && a.waitingSince == at(30))
    }

    @Test func aKeyPressDuringTheWakeBreaksTheChain() {
        var a = resting(at: 10)
        a.apply(.promptSubmitted, at: at(29))
        a.userInput(at: at(29.5))
        a.apply(.turnEnded(rests: true), at: at(30))
        #expect(a.waitingSince == at(30))
    }

    // A failed turn ends the turn's calls and its rest, as a turn with nothing behind it does; while the program
    // still says working it begins no wait, and at the limit it shows none. (This replaced on purpose the interim
    // rule under which a failure was read as a plain end.)
    @Test func aFailedTurnEndsTheTabsCallsAndRest() {
        var a = working()
        a.apply(.toolStarted(call: "c1", kind: .read), at: at(0))
        a.apply(.turnFailed(limit: false), at: at(2))
        #expect(a.dot(at: at(4)) == .working(.none) && a.waiting(at: at(4)) == .none)
        var b = resting(at: 10)
        b.apply(.promptSubmitted, at: at(29))
        b.apply(.turnFailed(limit: true), at: at(30))
        #expect(b.waiting(at: at(31)) == .none && b.phase(at: at(31)) != .done)
    }

    @Test func aTurnWithNothingBehindItEndsTheChain() {
        var a = resting(at: 10)
        a.apply(.promptSubmitted, at: at(29))
        a.apply(.turnEnded(), at: at(30))
        #expect(a.waiting(at: at(31)) == .none)
        a.apply(.promptSubmitted, at: at(49))
        a.apply(.turnEnded(rests: true), at: at(50))
        #expect(a.waitingSince == at(50))
    }

    @Test func aRestBeginsOnlyWhileTheProgramWorks() {
        // The root said done although a shell runs (Claude Code's issue 110902), and the Stop came after it.
        var a = TabAgent()
        a.apply(ProgramStatusReport(state: .done, app: "claude-code"), at: t)
        a.apply(.turnEnded(rests: true), at: at(1))
        a.userInput(at: at(2))
        a.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(3))
        #expect(a.waiting(at: at(4)) == .none && isWorking(a, at: 4))
        // Hooks alone, with no report from the program, feed the tab (call 10): the turn's end is a finish, though
        // no rest begins without the program's working.
        var bare = TabAgent()
        bare.apply(.turnEnded(rests: true), at: at(1))
        #expect(bare.waiting(at: at(2)) == .done && bare.dot(at: at(2)) == .done)
        bare.userInput(at: at(3))
        #expect(bare.waiting(at: at(4)) == .none && bare.dot(at: at(4)) == .none)
    }

    @Test func theProgramsEndAndAnotherSessionEndTheRest() {
        // What ended must not come back as done when the next program, or the next session, works.
        var ended = resting()
        #expect(ended.waiting(at: at(11)) == .done)
        ended.programExited(at: at(20))
        ended.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(25))
        #expect(ended.waiting(at: at(26)) == .none && isWorking(ended, at: 26))
        var other = working()
        other.apply(.sessionStart(session: "a"), at: at(1))
        other.apply(.turnEnded(rests: true), at: at(10))
        #expect(other.waiting(at: at(11)) == .done)
        other.apply(.sessionStart(session: "b"), at: at(20))
        #expect(other.waiting(at: at(21)) == .none && isWorking(other, at: 21))
    }

    // MARK: The program's wait and the hooks'

    @Test func inATabTheProgramBeginsAndEndsTheWaitWhateverTheHooksSay() {
        var a = working()
        a.apply(.promptSubmitted, at: at(1))
        a.apply(.asked(), at: at(2))
        #expect(a.waiting(at: at(3)) == .none && isWorking(a, at: 3))
        a.apply(.turnFailed(limit: false), at: at(4))
        #expect(a.waiting(at: at(5)) == .none && isWorking(a, at: 5))
        // A program whose report cleared its record still rules: its hooks begin no wait.
        var cleared = working()
        cleared.apply(ProgramStatusReport(state: .clear), at: at(1))
        cleared.apply(.promptSubmitted, at: at(2))
        cleared.apply(.asked(), at: at(3))
        #expect(cleared.waiting(at: at(4)) == .none)
        // A program that says it is done with no hook heard is done.
        var plain = TabAgent()
        plain.apply(ProgramStatusReport(state: .done, app: "claude-code"), at: at(1))
        #expect(plain.waiting(at: at(2)) == .done && plain.dot(at: at(2)) == .done)
    }

    @Test func aTurnThatFailedShowsAsFailedOnceTheProgramSaysDone() {
        // P5: Claude Code reports a failed turn's end as done; StopFailure says why it ended, before or after.
        for hookFirst in [true, false] {
            var a = working()
            a.apply(.promptSubmitted, at: at(1))
            if hookFirst { a.apply(.turnFailed(limit: false), at: at(5)) }
            a.apply(ProgramStatusReport(state: .done, app: "claude-code"), at: at(5.1))
            if !hookFirst { a.apply(.turnFailed(limit: false), at: at(5.2)) }
            #expect(a.waiting(at: at(6)) == .failed && a.dot(at: at(6)) == .failed, "\(hookFirst)")
            #expect(a.waitingSince == at(5.1) && a.alarm(at: at(6)) == .moving)
            // The scene sees a finish, and the failure beside it.
            let signals = a.signals(at: at(6))
            #expect(signals.waiting == .done && signals.failed, "\(hookFirst)")
            #expect(a.phase(at: at(6)) == .failed)
            // The next prompt is a new turn.
            a.userInput(at: at(7))
            a.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(8))
            a.apply(.promptSubmitted, at: at(8))
            a.apply(ProgramStatusReport(state: .done, app: "claude-code"), at: at(9))
            a.apply(.turnEnded(), at: at(9))
            #expect(a.waiting(at: at(10)) == .done && !a.signals(at: at(10)).failed)
        }
    }

    @Test func aTabAtTheLimitShowsNeitherDoneNorFailed() {
        var a = working()
        a.apply(.promptSubmitted, at: at(1))
        a.apply(.turnFailed(limit: true), at: at(5))
        a.apply(ProgramStatusReport(state: .done, app: "claude-code"), at: at(5.1))
        #expect(a.waiting(at: at(6)) == .none && a.dot(at: at(6)) == .none && a.alarm(at: at(6)) == .off)
        #expect(a.signals(at: at(6)).waiting == .none && a.phase(at: at(6)) == .limited)
        #expect(a.view(at: at(6)).limitedSince == at(5))
    }

    @Test func aTabWhoseProgramSaysNothingIsFedByItsHooks() {
        // Codex sends no OSC 7501 (call 10): its hooks alone say what the tab waits for.
        var a = TabAgent()
        a.apply(.sessionStart(session: "s"), from: .codex, at: at(0))
        a.apply(.promptSubmitted, from: .codex, at: at(1))
        #expect(a.hasAgent && a.works(at: at(2)) && a.dot(at: at(2)) == .working(.none) && a.waiting(at: at(2)) == .none)
        a.apply(.asked(kind: .command), from: .codex, at: at(3))
        a.apply(.toolStarted(call: "c", kind: .command), from: .codex, at: at(3))
        #expect(a.waiting(at: at(4)) == .asking && a.waitingSince == at(3) && a.dot(at: at(4)) == .asking)
        #expect(a.waiting(at: at(3 + SceneSignals.urgentAfter)) == .urgent)
        a.apply(.toolEnded(call: "c"), from: .codex, at: at(10))
        #expect(a.waiting(at: at(11)) == .none && a.works(at: at(11)))
        a.apply(.turnEnded(), from: .codex, at: at(20))
        #expect(a.waiting(at: at(21)) == .done && a.waitingSince == at(20) && a.dot(at: at(21)) == .done)
        #expect(a.view(at: at(21)).kind == .codex && a.view(at: at(21)).wait == .done)
        // No notification is posted for it.
        #expect(a.notice == nil)
        // Done until a key.
        #expect(a.waiting(at: at(600)) == .done)
        a.userInput(at: at(601))
        #expect(a.waiting(at: at(602)) == .none && a.dot(at: at(602)) == .none)
    }

    @Test func aTabFedByItsHooksLeavesItsProgramsOwnNotificationsAlone() {
        // cozydev posts none of its own for a tab its hooks feed (call 10), so the program's own, as Codex's, gets
        // through; a tab whose program reports gets cozydev's, and the program's would double it.
        var fed = TabAgent()
        fed.apply(.promptSubmitted, from: .codex, at: at(0))
        fed.apply(.turnEnded(), from: .codex, at: at(5))
        #expect(fed.hasAgent && fed.notice == nil)
        #expect(NotificationRule.shouldPostProgramNotification(appIsActive: false, tabHasAgent: fed.notifies))
        let reporting = working()
        #expect(!NotificationRule.shouldPostProgramNotification(appIsActive: false, tabHasAgent: reporting.notifies))
    }

    @Test func aProgramThatBeginsToReportTakesTheWaitFromTheHooks() {
        var a = TabAgent()
        a.apply(.promptSubmitted, at: at(0))
        a.apply(.asked(), at: at(1))
        #expect(a.waiting(at: at(2)) == .asking)
        a.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(3))
        #expect(a.waiting(at: at(4)) == .none && isWorking(a, at: 4))
        a.apply(.asked(), at: at(5))
        #expect(a.waiting(at: at(6)) == .none && isWorking(a, at: 6))
    }

    @Test func aTurnJustBegunIsNotStalledByAnOlderTurnsLine() {
        // The new turn begins at 1000 s; a line of the older turn, stamped 300 s, comes after it.
        var a = TabAgent()
        a.apply(ProgramStatusReport(state: .idle, app: "claude-code"), at: at(0))
        a.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(1000))
        a.apply(.toolEnded(call: "old"), at: at(300))
        let stalled = at(1000 + SceneSignals.stalledAfter * 60)
        #expect(a.nextChange(after: at(1000)) == stalled)
        #expect(a.view(at: at(1000)).quietSince == at(1000))
        // A Codex session in a tab whose program says nothing is counted the same way.
        var b = TabAgent()
        b.apply(.promptSubmitted, from: .codex, at: at(1000))
        b.apply(.toolEnded(call: "old"), from: .codex, at: at(300))
        #expect(b.nextChange(after: at(1000)) == stalled)
    }

    // MARK: The context's tenths

    /// A status line's reading of the context, at that many seconds since 1970.
    func fill(_ a: inout TabAgent, _ percent: Int, _ session: String = "s", at seconds: TimeInterval) {
        a.apply(.status(session: session, percent: percent, usage: UsageWindows()), at: Date(timeIntervalSince1970: seconds))
    }

    func moment(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: seconds) }

    @Test func theFirstReadingShowsItsTenthsAndStartsNothing() {
        var a = working()
        fill(&a, 43, at: 1)
        #expect(a.contextTenths == 4)
        #expect(a.lastTenthAt == nil)
        let s = a.signals(at: moment(2))
        #expect(s.contextTenths == 4)
        #expect(s.lastTenthAt == nil)
    }

    @Test func aStatusWithoutAFillLeavesTheTenthsAsTheyWere() {
        var a = working()
        fill(&a, 43, at: 1)
        let usage = UsageWindows(five: UsageWindow(used: 80))
        a.apply(.status(session: "s", percent: nil, usage: usage), at: moment(2))
        #expect(a.contextTenths == 4 && a.lastTenthAt == nil)
    }

    @Test func aTenthOverThePeakIsANewTenthOnce() {
        var a = working()
        fill(&a, 43, at: 1)
        fill(&a, 49, at: 2)
        #expect(a.contextTenths == 4 && a.lastTenthAt == nil)
        fill(&a, 51, at: 3)
        #expect(a.contextTenths == 5 && a.lastTenthAt == moment(3))
        // Two tenths at once are one moment.
        fill(&a, 78, at: 4)
        #expect(a.contextTenths == 7 && a.lastTenthAt == moment(4))
        #expect(a.signals(at: moment(5)).lastTenthAt == moment(4))
    }

    @Test func aPercentThatWobblesAtAGapStartsNothingTwice() {
        var a = working()
        fill(&a, 38, at: 1)
        fill(&a, 40, at: 2)
        #expect(a.contextTenths == 4 && a.lastTenthAt == moment(2))
        fill(&a, 39, at: 3)
        #expect(a.contextTenths == 3 && a.lastTenthAt == moment(2))
        fill(&a, 40, at: 4)
        #expect(a.contextTenths == 4 && a.lastTenthAt == moment(2))
        fill(&a, 50, at: 5)
        #expect(a.contextTenths == 5 && a.lastTenthAt == moment(5))
    }

    @Test func aCompactionLowersThePeak() {
        var a = working()
        fill(&a, 80, at: 1)
        a.apply(.compactStarted, at: moment(2))
        a.apply(.compactEnded, at: moment(3))
        #expect(a.contextTenths == nil)
        #expect(a.signals(at: moment(3)).contextTenths == nil)
        fill(&a, 12, at: 4)
        #expect(a.contextTenths == 1 && a.lastTenthAt == nil)
        fill(&a, 21, at: 5)
        #expect(a.contextTenths == 2 && a.lastTenthAt == moment(5))
    }

    @Test func aReadingOverThePeakAfterACompactionIsANewTenth() {
        var a = working()
        fill(&a, 80, at: 1)
        a.apply(.compactEnded, at: moment(2))
        fill(&a, 92, at: 3)
        #expect(a.contextTenths == 9 && a.lastTenthAt == moment(3))
    }

    @Test func aFallOfTwoTenthsLowersThePeakWithoutACompaction() {
        var a = working()
        fill(&a, 62, at: 1)
        // A rewind.
        fill(&a, 31, at: 2)
        #expect(a.contextTenths == 3)
        fill(&a, 41, at: 3)
        #expect(a.contextTenths == 4 && a.lastTenthAt == moment(3))
    }

    @Test func anotherSessionBeginsAgain() {
        var a = working()
        a.apply(.sessionStart(session: "a"), at: moment(0))
        a.apply(.agentStarted("ag"), at: moment(0))
        fill(&a, 62, "a", at: 1)
        fill(&a, 71, "a", at: 2)
        #expect(a.contextTenths == 7 && a.lastTenthAt == moment(2))
        fill(&a, 8, "b", at: 3)
        #expect(a.contextTenths == 0)
        #expect(a.lastTenthAt == nil)
        #expect(a.hookAgents.isEmpty)
        fill(&a, 12, "b", at: 4)
        #expect(a.contextTenths == 1 && a.lastTenthAt == moment(4))
        // And through the hook.
        a.apply(.sessionStart(session: "c"), at: moment(5))
        #expect(a.contextTenths == nil)
        #expect(a.lastTenthAt == nil)
    }

    @Test func theProgramsEndEmptiesTheTenths() {
        var a = working()
        fill(&a, 62, at: 1)
        a.apply(.sessionEnd(session: "s"), at: moment(2))
        #expect(a.contextTenths == nil)
        fill(&a, 62, at: 1)
        a.programExited(at: moment(2))
        #expect(a.contextTenths == nil)
        fill(&a, 62, at: 1)
        a.promptStarted(at: moment(2))
        #expect(a.contextTenths == nil)
    }

    @Test func aFullPercentIsTenTenths() {
        var a = working()
        fill(&a, 100, at: 1)
        #expect(a.contextTenths == 10)
    }
}

/// The branch's /code-review high: two ways a tab showed what its session no longer did.
@Suite struct TabAgentReadersTests {
    let t = Date(timeIntervalSince1970: 1_000_000)

    func at(_ s: TimeInterval) -> Date { t.addingTimeInterval(s) }

    /// An older turn's Stop, with only shells behind it, heard after the new prompt, starts no rest: the tab works.
    @Test func anOlderTurnsLateStopStartsNoRestInTheNewTurn() {
        var a = TabAgent()
        a.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: t)
        a.apply(.promptSubmitted, at: at(0))
        a.apply(.promptSubmitted, at: at(10))
        a.apply(.turnEnded(rests: true, background: 1), at: at(5))
        #expect(a.waiting(at: at(11)) == .none)
        #expect(a.dot(at: at(11)) == .working(.none))
    }

    /// A hook-fed agent that ends without its SessionEnd heard leaves a plain shell: the tab holds no agent.
    @Test func aProgramThatEndsLeavesNoHookFedAgent() {
        var a = TabAgent()
        a.apply(.sessionStart(session: "s1"), from: .codex, at: at(0))
        a.apply(.promptSubmitted, from: .codex, at: at(1))
        a.apply(.turnFailed(limit: true), from: .codex, at: at(2))
        #expect(a.hasAgent)
        a.programExited(at: at(3))
        #expect(!a.hasAgent)
        #expect(a.waiting(at: at(4)) == .none)
    }
    /// The second round: a finish not yet seen outlives the program, as a reporting program's does.
    @Test func aFinishNotYetSeenOutlivesItsProgram() {
        var a = TabAgent()
        a.apply(.sessionStart(session: "s1"), from: .codex, at: at(0))
        a.apply(.promptSubmitted, from: .codex, at: at(1))
        a.apply(.turnEnded(rests: false, background: 0), from: .codex, at: at(2))
        a.programExited(at: at(3))
        #expect(a.waiting(at: at(4)) == .done)
    }

    /// A failure the grace made, aged past the alarm, is neither a wait nor work in the scene's signals.
    @Test func aFailureAgedPastTheAlarmIsNotWork() {
        var a = TabAgent()
        a.apply(.sessionStart(session: "s1"), from: .codex, at: at(0))
        a.apply(.promptSubmitted, from: .codex, at: at(1))
        a.apply(.requestEnded(failed: true, limit: false), from: .codex, at: at(2))
        let late = at(2 + HookSession.requestGrace + TabAgent.alarmEnds + 1)
        #expect(a.signals(at: at(5)).workingSince != nil)
        #expect(a.signals(at: late).workingSince == nil)
    }
}

