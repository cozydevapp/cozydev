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
