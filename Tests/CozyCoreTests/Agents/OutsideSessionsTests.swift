import Darwin
import Foundation
import Testing
@testable import CozyCore

@Suite struct OutsideSessionsTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    func line(_ id: String, _ event: HookEvent, kind: AgentKind = .claude, at s: Double) -> HookLine {
        HookLine(origin: .outside, kind: kind, session: id, time: at(s), event: event)
    }

    func key(_ id: String, _ kind: AgentKind = .claude) -> OutsideSessions.Key { .init(kind: kind, id: id) }

    @Test func aLineFromALivingAgentIsASessionAndItsProcesssEndRemovesItWithNoHook() {
        var o = OutsideSessions()
        let change = o.take(line("a", .promptSubmitted, at: 0), from: 100, at: at(0))
        #expect(change.watch == 100 && change.changed && change.taken)
        #expect(o.keys == [key("a")])
        #expect(o.views(at: at(1)).map(\.works) == [true])
        let ended = o.exited(100)
        #expect(ended && o.keys.isEmpty && o.views(at: at(1)).isEmpty)
        let again = o.exited(100)
        #expect(!again)
    }

    @Test func theSameSessionFromANewProcessIsBoundAnew() {
        // `claude --resume` in another terminal goes on with the same session.
        var o = OutsideSessions()
        _ = o.take(line("a", .promptSubmitted, at: 0), from: 100, at: at(0))
        let change = o.take(line("a", .toolStarted(call: "c", kind: .edit), at: 1), from: 200, at: at(1))
        #expect(change.watch == 200 && change.unwatch == [100])
        #expect(o.pid(of: key("a")) == 200)
        let oldEnded = o.exited(100)
        #expect(!oldEnded && o.views(at: at(2)).map(\.tool) == [.edit])
    }

    /// Codex's reading of the branch: a session resumed under a new process, then a late end from the old one,
    /// which was still alive when it sent it. The end is the old process's, not the session's.
    @Test func aLateEndFromTheProcessASessionLeftEndsNothing() {
        var o = OutsideSessions()
        _ = o.take(line("a", .promptSubmitted, at: 0), from: 100, at: at(0))
        _ = o.take(line("a", .toolStarted(call: "c", kind: .edit), at: 1), from: 200, at: at(1))
        _ = o.take(line("a", .sessionEnd(session: "a"), at: 2), from: 100, at: at(2))
        #expect(o.keys == [key("a")] && o.pid(of: key("a")) == 200)
    }

    /// A reading of `claude agents` begun before a hook said the process holds a new session is older than that
    /// hook: the session it names is over, and it never replaces the new one (the branch's /code-review high).
    @Test func aReadingOlderThanTheHooksOfItsProcessReplacesNothing() {
        var o = OutsideSessions()
        _ = o.take(line("b", .promptSubmitted, at: 5), from: 100, at: at(5))
        let change = o.found(.init(pid: 100, session: "a", status: "busy"), inATab: false, at: at(6), readAt: at(3))
        #expect(!change.changed && o.keys == [key("b")])
        // One begun after the hooks is the process's now.
        _ = o.found(.init(pid: 100, session: "a", status: "busy"), inATab: false, at: at(9), readAt: at(8))
        #expect(o.keys == [key("a")])
    }

    @Test func theThirtyThirdSessionPushesOutTheOldestFinishFirst() {
        var o = OutsideSessions()
        // The oldest works, the next is done: a finish goes before a session at work, however old.
        _ = o.take(line("works", .promptSubmitted, at: 0), from: 100, at: at(0))
        _ = o.take(line("done", .turnEnded(), at: 1), from: 101, at: at(1))
        for n in 2..<OutsideSessions.cap {
            _ = o.take(line("s\(n)", .promptSubmitted, at: Double(n)), from: pid_t(100 + n), at: at(Double(n)))
        }
        #expect(o.keys.count == OutsideSessions.cap)
        let change = o.take(line("new", .promptSubmitted, at: 50), from: 999, at: at(50))
        #expect(change.taken && change.unwatch == [101] && change.watch == 999)
        #expect(o.keys.count == OutsideSessions.cap)
        #expect(o.keys.contains(key("new")) && o.keys.contains(key("works")) && !o.keys.contains(key("done")))
        // With no finish left, the oldest heard of the rest goes.
        var busy = OutsideSessions()
        for n in 0..<OutsideSessions.cap {
            _ = busy.take(line("s\(n)", .promptSubmitted, at: Double(n)), from: pid_t(100 + n), at: at(Double(n)))
        }
        _ = busy.take(line("new", .promptSubmitted, at: 50), from: 999, at: at(50))
        #expect(busy.keys.contains(key("new")) && !busy.keys.contains(key("s0")) && busy.keys.contains(key("s1")))
    }

    @Test func aSessionThatAsksIsNeverTheOneDropped() {
        var o = OutsideSessions()
        _ = o.take(line("asks", .asked(), at: 0), from: 100, at: at(0))
        for n in 1..<OutsideSessions.cap {
            _ = o.take(line("s\(n)", .turnEnded(), at: Double(n)), from: pid_t(100 + n), at: at(Double(n)))
        }
        _ = o.take(line("new", .promptSubmitted, at: 50), from: 999, at: at(50))
        #expect(o.keys.contains(key("asks")) && !o.keys.contains(key("s1")))
        #expect(o.asking(.claude, at: at(51)) == at(0))
        // With every one asking, the new session is not taken.
        var asking = OutsideSessions()
        for n in 0..<OutsideSessions.cap {
            _ = asking.take(line("s\(n)", .asked(), at: Double(n)), from: pid_t(100 + n), at: at(Double(n)))
        }
        let before = asking
        let change = asking.take(line("new", .promptSubmitted, at: 50), from: 999, at: at(50))
        #expect(!change.taken && change.watch == nil && !change.changed)
        #expect(asking == before)
    }

    @Test func oneSessionsFloodLeavesAnothersLinesTaken() {
        var o = OutsideSessions()
        var taken = 0
        for n in 0..<500 {
            let s = Double(n) / 1000
            let event: HookEvent = n % 2 == 0 ? .toolStarted(call: "c\(n)", kind: .read) : .toolEnded(call: "c\(n - 1)")
            if o.take(line("a", event, at: s), from: 100, at: at(s)).taken { taken += 1 }
        }
        #expect(taken < 500)
        let change = o.take(line("b", .promptSubmitted, at: 0.6), from: 200, at: at(0.6))
        #expect(change.taken && change.changed)
        #expect(o.views(at: at(0.7)).first { $0.key == "claude:b" }?.works == true)
    }

    @Test func aProcessIdUsedAgainByAnotherProcessIsNoAgent() {
        let peer = AgentSocket.Peer(
            pid: 10, ancestry: [10, 20, 30], commands: ["cozydev-hook", "claude", "zsh"], started: [1, 2, 3])
        #expect(AgentProcess.pid(of: peer) == 20)
        #expect(AgentProcess.isStill(20, in: peer, startOf: { _ in 2 }))
        // The agent ended and its pid went to another process, which started later.
        #expect(!AgentProcess.isStill(20, in: peer, startOf: { _ in 9 }))
        // Or nothing has it now.
        #expect(!AgentProcess.isStill(20, in: peer, startOf: { _ in nil }))
        // A pid the snapshot did not see, or saw gone, is no one's.
        #expect(!AgentProcess.isStill(40, in: peer, startOf: { _ in 2 }))
        let gone = AgentSocket.Peer(pid: 10, ancestry: [10, 20], commands: ["cozydev-hook", ""], started: [1, 0])
        #expect(!AgentProcess.isStill(20, in: gone, startOf: { _ in 0 }))
    }

    @Test func aNewSessionFromTheSameProcessReplacesTheOld() {
        // Claude Code's `/clear` starts a new session in the same process, and the old one's end may never come.
        var o = OutsideSessions()
        _ = o.take(line("a", .asked(), at: 0), from: 100, at: at(0))
        let change = o.take(line("b", .sessionStart(session: "b"), at: 1), from: 100, at: at(1))
        #expect(o.keys == [key("b")] && change.changed && change.watch == nil && change.unwatch.isEmpty)
        #expect(o.asking(.claude, at: at(2)) == nil)
    }

    @Test func aClaudeSessionResumedInAProcessThatHasOneReplacesIt() {
        var o = OutsideSessions()
        _ = o.take(line("a", .promptSubmitted, at: 0), from: 100, at: at(0))
        _ = o.take(line("b", .asked(), at: 1), from: 200, at: at(1))
        let change = o.take(line("a", .promptSubmitted, at: 2), from: 200, at: at(2))
        #expect(o.keys == [key("a")] && o.pid(of: key("a")) == 200 && change.unwatch == [100])
        #expect(o.asking(.claude, at: at(3)) == nil)
    }

    @Test func codexSessionsOfOneDaemonLiveSideBySideAndItsEndEndsThemAll() {
        // Codex runs every session's hooks in one `codex app-server` (A1).
        var o = OutsideSessions()
        _ = o.take(line("a", .promptSubmitted, kind: .codex, at: 0), from: 100, at: at(0))
        let change = o.take(line("b", .promptSubmitted, kind: .codex, at: 1), from: 100, at: at(1))
        #expect(o.keys == [key("a", .codex), key("b", .codex)] && change.watch == nil)
        _ = o.take(line("a", .sessionEnd(session: "a"), kind: .codex, at: 2), from: 100, at: at(2))
        #expect(o.keys == [key("b", .codex)])
        let ended = o.exited(100)
        #expect(ended && o.keys.isEmpty)
    }

    @Test func aStatusAloneBeginsNoSessionAndAnEndRemovesOne() {
        var o = OutsideSessions()
        let status = o.take(line("a", .status(session: "a", percent: 40, usage: UsageWindows()), at: 0), from: 100, at: at(0))
        #expect(o.keys.isEmpty && status.watch == nil && !status.changed)
        _ = o.take(line("a", .promptSubmitted, at: 1), from: 100, at: at(1))
        let end = o.take(line("a", .sessionEnd(session: "a"), at: 2), from: 100, at: at(2))
        #expect(o.keys.isEmpty && end.changed && end.unwatch == [100])
    }

    @Test func aCommitOutsideIsToldOnce() {
        var o = OutsideSessions()
        _ = o.take(line("a", .toolStarted(call: "c", kind: .command), at: 0), from: 100, at: at(0))
        let commit = o.take(line("a", .toolEnded(call: "c", commit: true), at: 1), from: 100, at: at(1))
        let end = o.take(line("a", .turnEnded(), at: 2), from: 100, at: at(2))
        let plain = o.take(line("a", .toolEnded(call: "d"), at: 3), from: 100, at: at(3))
        #expect(commit.commit && !end.commit && !plain.commit)
    }

    @Test func aKilledAgentLeavesNoCallNoSubagentAndNoQuestion() {
        var o = OutsideSessions()
        _ = o.take(line("a", .promptSubmitted, at: 0), from: 100, at: at(0))
        _ = o.take(line("a", .toolStarted(call: "c", kind: .edit), at: 1), from: 100, at: at(1))
        _ = o.take(line("a", .agentStarted("sub"), at: 2), from: 100, at: at(2))
        _ = o.take(line("a", .asked(), at: 3), from: 100, at: at(3))
        #expect(o.asking(.claude, at: at(4)) == at(3))
        let ended = o.exited(100)
        #expect(ended)
        #expect(o.views(at: at(4)).isEmpty && o.asking(.claude, at: at(4)) == nil && o.nextChange(after: at(4)) == nil)
    }

    @Test func aLineStampedAfterNowIsAppliedNow() {
        var o = OutsideSessions()
        _ = o.take(line("a", .promptSubmitted, at: 100), from: 100, at: at(0))
        #expect(o.views(at: at(0)).first?.workingSince == at(0))
    }
}

extension OutsideSessionsTests {
    @Test func aRolloutsReadingFillsTheSessionItIsOfAndBeginsNoOther() {
        var o = OutsideSessions()
        _ = o.take(line("a", .promptSubmitted, kind: .codex, at: 0), from: 100, at: at(0))
        let reading = HookEvent.status(session: "a", percent: 42, usage: UsageWindows())
        let filled = o.apply(reading, to: key("a", .codex), at: at(5))
        #expect(filled)
        #expect(o.views(at: at(6)).map(\.contextTenths) == [4])
        // The limit read from the rollout after the turn ended rests the session.
        _ = o.take(line("a", .turnEnded(), kind: .codex, at: 7), from: 100, at: at(7))
        let rested = o.apply(.turnFailed(limit: true), to: key("a", .codex), at: at(7))
        #expect(rested)
        #expect(o.phases(at: at(8)).map(\.phase) == [.limited])
        // Its reset is taken from the windows as they stand when the limit is met, once.
        var ledger = UsageLedger()
        ledger.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(3600))), of: .codex, at: at(7))
        let taken = o.takeResets(from: ledger), takenAgain = o.takeResets(from: ledger)
        #expect(taken && !takenAgain && o.views(at: at(8)).map(\.limitResetAt) == [at(3600)])
        // A reading of a session not kept begins none, and a reading that says nothing new changes nothing.
        let other = o.apply(reading, to: key("b", .codex), at: at(9))
        #expect(!other)
        #expect(o.keys == [key("a", .codex)])
        let again = o.apply(.status(session: "a", percent: 42, usage: UsageWindows()), to: key("a", .codex), at: at(7))
        #expect(!again)
    }
}

/// What `claude agents --json` tells of the sessions outside any tab.
extension OutsideSessionsTests {
    typealias Reading = ClaudeAgentsReading.Entry

    func phases(_ o: OutsideSessions, at s: Double) -> [HookSession.Phase] { o.phases(at: at(s)).map(\.phase) }

    @Test func aSessionFoundAtStartHasItsStateBeforeItsFirstHook() {
        var o = OutsideSessions()
        let busy = o.found(Reading(pid: 100, session: "a", status: "busy"), inATab: false, at: at(0))
        let asks = o.found(Reading(pid: 101, session: "b", status: "waiting", waitingFor: "permission prompt"),
                           inATab: false, at: at(0))
        let idle = o.found(Reading(pid: 102, session: "c", status: "idle"), inATab: false, at: at(0))
        #expect(busy.watch == 100 && asks.watch == 101 && idle.watch == 102)
        #expect(busy.changed && busy.taken)
        #expect(o.keys == [key("a"), key("b"), key("c")])
        #expect(phases(o, at: 1) == [.working, .asking, .idle])
        // Found again on waking, a session already kept keeps what its hooks said.
        _ = o.take(line("c", .promptSubmitted, at: 2), from: 102, at: at(2))
        let again = o.found(Reading(pid: 102, session: "c", status: "idle"), inATab: false, at: at(3))
        #expect(again == OutsideSessions.Change())
        #expect(phases(o, at: 3) == [.working, .asking, .working])
        // Its first hook goes on from the state found: the question is over at the conversation's next event.
        let first = o.take(line("b", .toolEnded(call: "t", commit: false), at: 4), from: 101, at: at(4))
        #expect(first.watch == nil && first.taken)
        #expect(phases(o, at: 5) == [.working, .working, .working])
        // And it ends with its process, as a session heard from does.
        let ended = o.exited(100)
        #expect(ended && o.keys == [key("b"), key("c")])
    }

    @Test func aQuestionEndsWhenTheReadingSaysTheSessionNoLongerWaits() {
        var o = OutsideSessions()
        _ = o.take(line("a", .toolStarted(call: "t", kind: .command), at: 0), from: 100, at: at(0))
        _ = o.take(line("a", .asked(kind: .command), at: 1), from: 100, at: at(1))
        _ = o.take(line("b", .asked(), at: 1), from: 200, at: at(1))
        #expect(phases(o, at: 2) == [.asking, .asking])
        // Still waiting, or not listed: the question stands.
        let waiting = o.readQuestions([Reading(pid: 100, session: "a", status: "waiting", waitingFor: "permission prompt")], readFrom: at(5), at: at(5))
        #expect(!waiting && phases(o, at: 5) == [.asking, .asking])
        // Busy again after the yes, while the command still runs: only that session's question is over.
        let answered = o.readQuestions([Reading(pid: 100, session: "a", status: "busy"),
                                        Reading(pid: 200, session: "b", status: "waiting")], readFrom: at(10), at: at(10))
        #expect(answered && phases(o, at: 10) == [.working, .asking])
        #expect(o.views(at: at(10)).first?.tool == .command)
    }

    @Test func aSessionTheReadingNoLongerListsIsGone() {
        var o = OutsideSessions()
        let quiet = SceneSignals.stalledAfter * 60
        _ = o.take(line("gone", .promptSubmitted, at: 0), from: 100, at: at(0))
        _ = o.take(line("asks", .promptSubmitted, at: 0), from: 101, at: at(0))
        _ = o.take(line("stopped", .promptSubmitted, at: 0), from: 102, at: at(0))
        _ = o.take(line("works", .promptSubmitted, at: 0), from: 103, at: at(0))
        _ = o.take(line("heard", .promptSubmitted, at: 0), from: 104, at: at(0))
        _ = o.take(line("heard", .toolStarted(call: "t", kind: .edit), at: quiet - 1), from: 104, at: at(quiet - 1))
        _ = o.take(line("codex", .promptSubmitted, kind: .codex, at: 0), from: 105, at: at(0))
        // Before the quiet's end nothing is read.
        #expect(o.takeStalls(at: at(quiet - 1)).isEmpty)
        // At its end the Claude Code sessions quiet that long are read, once.
        let stalls = o.takeStalls(at: at(quiet))
        #expect(stalls == [key("gone"), key("asks"), key("stopped"), key("works")])
        #expect(o.takeStalls(at: at(quiet + 60)).isEmpty)
        let change = o.readStalls([
            Reading(pid: 101, session: "asks", status: "waiting", waitingFor: "permission prompt"),
            Reading(pid: 102, session: "stopped", status: "idle"),
            Reading(pid: 103, session: "works", status: "busy"),
            Reading(pid: 104, session: "heard", status: "idle"),
        ], of: stalls, at: at(quiet))
        #expect(change.changed && change.unwatch == [100])
        #expect(o.keys == [key("asks"), key("stopped"), key("works"), key("heard"), key("codex", .codex)])
        #expect(phases(o, at: quiet + 1) == [.asking, .idle, .working, .working, .working])
        // A session that speaks again after its stall is read again at its next.
        _ = o.take(line("works", .toolStarted(call: "u", kind: .edit), at: quiet + 2), from: 103, at: at(quiet + 2))
        #expect(o.takeStalls(at: at(2 * quiet + 2)).contains(key("works")))
    }

    @Test func anAnswerThatCannotBeUsedEndsNoSession() {
        var o = OutsideSessions()
        let quiet = SceneSignals.stalledAfter * 60
        _ = o.take(line("a", .promptSubmitted, at: 0), from: 100, at: at(0))
        _ = o.take(line("b", .asked(), at: 0), from: 200, at: at(0))
        let before = o
        let stalls = o.takeStalls(at: at(quiet))
        #expect(stalls == [key("a")])
        let unusable = ClaudeAgentsReading.entries(Data("claude: unknown command agents".utf8))
        let change = o.readStalls(unusable, of: stalls, at: at(quiet))
        let answered = o.readQuestions(unusable, readFrom: at(quiet), at: at(quiet))
        #expect(change == OutsideSessions.Change() && !answered)
        #expect(o.keys == before.keys && phases(o, at: quiet) == phases(before, at: quiet))
    }

    @Test func aTabsOwnSessionIsNotFoundASecondTimeOutside() {
        var o = OutsideSessions()
        let change = o.found(Reading(pid: 100, session: "a", status: "busy"), inATab: true, at: at(0))
        #expect(change == OutsideSessions.Change() && o.keys.isEmpty)
    }

    @Test func aSwitchTurnedOffDropsItsKindsSessionsOutsideAndTakesNoMoreOfThem() {
        var o = OutsideSessions()
        _ = o.take(line("a", .promptSubmitted, at: 0), from: 100, at: at(0))
        _ = o.found(Reading(pid: 101, session: "b", status: "waiting"), inATab: false, at: at(0))
        _ = o.take(line("c", .promptSubmitted, kind: .codex, at: 0), from: 200, at: at(0))
        let change = o.switchOff(.claude)
        #expect(change.changed && change.unwatch == [100, 101])
        #expect(o.keys == [key("c", .codex)])
        let again = o.switchOff(.claude)
        #expect(again == OutsideSessions.Change())
        // A session that loaded the hooks before the switch went off still sends its lines: none is taken, and a
        // reading that lands after the switch went off finds nobody.
        #expect(!o.takes(.claude) && o.takes(.codex))
        let late = o.take(line("a", .toolStarted(call: "t", kind: .edit), at: 1), from: 100, at: at(1))
        let found = o.found(Reading(pid: 101, session: "b", status: "waiting"), inATab: false, at: at(1))
        #expect(!late.taken && found == OutsideSessions.Change())
        #expect(o.keys == [key("c", .codex)])
        // Turned on again, its sessions are taken again.
        o.switchOn(.claude)
        let back = o.take(line("a", .promptSubmitted, at: 2), from: 100, at: at(2))
        #expect(back.taken && o.takes(.claude) && o.keys == [key("c", .codex), key("a")])
    }

    @Test func aStalledSessionIsStoppedOnlyByAnIdleStatusAndNeverPastItsNextPrompt() {
        var o = OutsideSessions()
        let quiet = SceneSignals.stalledAfter * 60
        for (n, id) in ["none", "unknown", "prompted"].enumerated() {
            _ = o.take(line(id, .promptSubmitted, at: 0), from: pid_t(100 + n), at: at(0))
        }
        let stalls = o.takeStalls(at: at(quiet))
        #expect(stalls.count == 3)
        // A prompt heard after the reading began: the answer is of the turn before.
        _ = o.take(line("prompted", .promptSubmitted, at: quiet + 1), from: 102, at: at(quiet + 1))
        let change = o.readStalls([
            Reading(pid: 100, session: "none"),
            Reading(pid: 101, session: "unknown", status: "compacting"),
            Reading(pid: 102, session: "prompted", status: "idle"),
        ], of: stalls, at: at(quiet + 2))
        #expect(change == OutsideSessions.Change())
        #expect(phases(o, at: quiet + 2) == [.working, .working, .working])
    }

    @Test func aQuestionAskedAfterTheReadingBeganIsNotEndedByIt() {
        var o = OutsideSessions()
        // The reading began at 5; the session answered the old question and asked a new one at 6.
        _ = o.take(line("a", .asked(), at: 6), from: 100, at: at(6))
        let answered = o.readQuestions([Reading(pid: 100, session: "a", status: "busy")], readFrom: at(5), at: at(7))
        #expect(!answered && phases(o, at: 7) == [.asking])
    }
}
