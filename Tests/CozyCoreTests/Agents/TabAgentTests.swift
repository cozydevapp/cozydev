import Foundation
import Testing
@testable import CozyCore

@Suite struct TabAgentTests {
    let t = Date(timeIntervalSince1970: 1_000_000)

    func at(_ s: TimeInterval) -> Date { t.addingTimeInterval(s) }

    func agent(_ report: ProgramStatusReport, at s: TimeInterval = 0) -> TabAgent {
        var a = TabAgent()
        a.apply(report, at: at(s))
        return a
    }

    func asking(_ kind: BlockKind = .permission) -> ProgramStatusReport {
        ProgramStatusReport(state: .blocked, kind: kind)
    }

    @Test func blockedPermissionIsAsking() {
        let a = agent(asking())
        #expect(a.waiting(at: at(1)) == .asking)
        #expect(a.waitingSince == t)
    }

    @Test func blockedWithoutKindIsNotAsking() {
        let a = agent(ProgramStatusReport(state: .blocked))
        #expect(a.waiting(at: at(1)) == .none)
    }

    @Test func urgentAfter120Seconds() {
        let a = agent(asking())
        #expect(a.waiting(at: at(119)) == .asking)
        #expect(a.waiting(at: at(120)) == .urgent)
        let d = agent(ProgramStatusReport(state: .done))
        #expect(d.waiting(at: at(200)) == .done)
    }

    @Test func doneStaysUntilSeen() {
        var a = agent(ProgramStatusReport(state: .done))
        #expect(a.waiting(at: at(3600)) == .done)
        #expect(a.alarm(at: at(3600)) == .off)
        #expect(a.dot(at: at(3600)) == .done)
        a.userInput(at: at(3601))
        #expect(a.waiting(at: at(3602)) == .none)
        #expect(a.dot(at: at(3602)) == TabDot.none)
    }

    @Test func errorIsFailed() {
        var a = agent(ProgramStatusReport(state: .error))
        #expect(a.waiting(at: at(10)) == .failed)
        #expect(a.dot(at: at(10)) == .failed)
        #expect(a.signals(at: at(10)).waiting == .done)
        a.userInput(at: at(11))
        #expect(a.dot(at: at(12)) == TabDot.none)
    }

    @Test func idleClearsAsking() {
        var a = agent(asking())
        a.apply(ProgramStatusReport(state: .idle), at: at(5))
        #expect(a.waiting(at: at(6)) == .none)
    }

    @Test func promptDropsWorkingAndBlocked() {
        var w = agent(ProgramStatusReport(state: .working))
        #expect(w.dot(at: at(1)) == .working(.none))
        w.promptStarted(at: at(2))
        #expect(w.dot(at: at(3)) == TabDot.none)

        var b = agent(asking())
        b.promptStarted(at: at(2))
        #expect(b.waiting(at: at(3)) == .none)

        var d = agent(ProgramStatusReport(state: .done))
        d.promptStarted(at: at(2))
        #expect(d.waiting(at: at(3)) == .done)
    }

    @Test func exitDropsWorkingAndBlockedKeepsDone() {
        var w = agent(ProgramStatusReport(state: .working))
        w.programExited(at: at(2))
        #expect(w.dot(at: at(3)) == TabDot.none)

        var b = agent(asking())
        b.programExited(at: at(2))
        #expect(b.waiting(at: at(3)) == .none)

        var d = agent(ProgramStatusReport(state: .done))
        d.programExited(at: at(2))
        #expect(d.waiting(at: at(3)) == .done)
    }

    @Test func clearRemovesBeneath() {
        var a = TabAgent()
        a.apply(ProgramStatusReport(state: .working, id: "a"), at: at(0))
        a.apply(ProgramStatusReport(state: .working, id: "a/b"), at: at(1))
        a.apply(ProgramStatusReport(state: .working, id: "ab"), at: at(2))
        a.apply(ProgramStatusReport(state: .clear, id: "a"), at: at(3))
        #expect(a.recordCount == 1)
        a.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(5))
        #expect(a.hasAgent && a.recordCount == 2)
        a.apply(ProgramStatusReport(state: .clear), at: at(6))
        #expect(!a.hasAgent)
        #expect(a.recordCount == 0)
    }

    @Test func reportReplacesRecord() {
        var a = agent(ProgramStatusReport(state: .working, app: "claude-code"))
        #expect(a.app == "claude-code")
        a.apply(ProgramStatusReport(state: .working), at: at(1))
        #expect(a.app == nil)
    }

    @Test func alarmPhases() {
        let a = agent(asking())
        #expect(a.alarm(at: at(299)) == .moving)
        #expect(a.alarm(at: at(300)) == .still)
        #expect(a.alarm(at: at(1800)) == .off)
        #expect(a.nextChange(after: at(10)) == at(120))
        #expect(a.nextChange(after: at(130)) == at(300))
        #expect(a.nextChange(after: at(300)) == at(1800))
        #expect(a.nextChange(after: at(1800)) == nil)
    }

    @Test func signalsMapWaiting() {
        let a = agent(asking())
        let s = a.signals(at: at(10))
        #expect(s.waiting == .asking)
        #expect(s.waitingSince == t)
        let u = a.signals(at: at(130))
        #expect(u.waiting == .asking)
        #expect(u.waitingSince == t)
        #expect(u.isUrgent(at: at(130)))
        #expect(a.signals(at: at(1800)).waiting == .none)
    }

    @Test func seenOnlyClearsDoneAndFailed() {
        var a = agent(asking())
        a.userInput(at: at(5))
        #expect(a.waiting(at: at(6)) == .asking)
    }

    @Test func noticeSaysWhatWaits() {
        let a = agent(ProgramStatusReport(state: .blocked, kind: .question, title: "T", msg: "M"))
        #expect(a.notice?.waiting == .asking)
        #expect(a.notice?.title == "T")
        #expect(a.notice?.msg == "M")
        #expect(a.notice?.since == t)
        #expect(agent(ProgramStatusReport(state: .working)).notice == nil)
    }

    @Test func recordCapDropsOldest() {
        var a = TabAgent()
        for i in 0..<300 {
            a.apply(ProgramStatusReport(state: .working, id: "r\(i)"), at: at(Double(i)))
        }
        #expect(a.recordCount == 256)
        // The root record is the newest, so the oldest sub-record goes (r44).
        a.apply(ProgramStatusReport(state: .working, app: "claude-code"), at: at(500))
        #expect(a.recordCount == 256)
        #expect(a.hasAgent)
        // r45 is still there, r0 is not.
        a.apply(ProgramStatusReport(state: .clear, id: "r0"), at: at(501))
        #expect(a.recordCount == 256)
        a.apply(ProgramStatusReport(state: .clear, id: "r45"), at: at(502))
        #expect(a.recordCount == 255)
    }

    // An unanswered question at the root outlives any churn of sub-records,
    // although it is the oldest record of all.
    @Test func recordCapNeverDropsTheRoot() {
        var a = agent(asking(.question))
        for i in 0..<300 {
            a.apply(ProgramStatusReport(state: .working, id: "r\(i)"), at: at(Double(i + 1)))
        }
        #expect(a.recordCount == 256)
        #expect(a.waiting(at: at(301)) == .urgent)
        #expect(a.waitingSince == t)
    }

    // A record that ties the oldest on time, and wins the tie on its id, is
    // still the one just reported: another goes.
    @Test func recordCapNeverDropsTheRecordJustReported() {
        var a = TabAgent()
        for i in 100..<356 {
            a.apply(ProgramStatusReport(state: .working, id: "r\(i)"), at: t)
        }
        #expect(a.recordCount == 256)
        a.apply(ProgramStatusReport(state: .working, id: "a"), at: t)
        #expect(a.recordCount == 256)
        a.apply(ProgramStatusReport(state: .clear, id: "a"), at: at(1))
        #expect(a.recordCount == 255)
        // r100 went in its place, the oldest by id among the rest.
        a.apply(ProgramStatusReport(state: .clear, id: "r100"), at: at(2))
        #expect(a.recordCount == 255)
    }

    // A program that reported idle and then died without a word (kill -9 at
    // its own prompt) leaves nothing once the shell's prompt is back.
    @Test func promptDropsAnIdleRoot() {
        var a = agent(ProgramStatusReport(state: .idle, app: "claude-code"))
        #expect(a.hasAgent)
        a.promptStarted(at: at(1))
        #expect(!a.hasAgent)

        var b = agent(ProgramStatusReport(state: .idle, app: "claude-code"))
        b.apply(ProgramStatusReport(state: .idle, id: "sub"), at: at(1))
        b.programExited(at: at(2))
        #expect(!b.hasAgent)
        #expect(b.recordCount == 0)
    }

    // What finished and has not been seen stays through a prompt.
    @Test func promptKeepsUnseenDoneAndError() {
        var a = agent(ProgramStatusReport(state: .done, app: "claude-code"))
        a.promptStarted(at: at(1))
        #expect(a.waiting(at: at(2)) == .done)
        var b = agent(ProgramStatusReport(state: .error, app: "claude-code"))
        b.programExited(at: at(1))
        #expect(b.waiting(at: at(2)) == .failed)
        // Once seen, a finish is over too.
        var c = agent(ProgramStatusReport(state: .done, app: "claude-code"))
        c.userInput(at: at(1))
        c.promptStarted(at: at(2))
        #expect(!c.hasAgent)
    }

    // MARK: Worked since

    @Test func workingSinceIsWhenTheWorkBegan() {
        var a = TabAgent()
        #expect(a.workingSince == nil)
        a.apply(ProgramStatusReport(state: .working), at: at(10))
        #expect(a.workingSince == at(10))
        // Another report of the same work keeps its start, and so does a subagent's.
        a.apply(ProgramStatusReport(state: .working), at: at(50))
        a.apply(ProgramStatusReport(state: .working, id: "sub"), at: at(60))
        a.apply(ProgramStatusReport(state: .done, id: "sub"), at: at(70))
        #expect(a.workingSince == at(10))
    }

    @Test func aQuestionOrAnEndClearsIt() {
        let breaks = [
            asking(), ProgramStatusReport(state: .blocked), ProgramStatusReport(state: .done),
            ProgramStatusReport(state: .idle), ProgramStatusReport(state: .error), ProgramStatusReport(state: .clear),
        ]
        for report in breaks {
            var a = agent(ProgramStatusReport(state: .working), at: 10)
            a.apply(report, at: at(40))
            #expect(a.workingSince == nil, "\(report.state)")
            // The work that follows is a new one, from its own start.
            a.apply(ProgramStatusReport(state: .working), at: at(90))
            #expect(a.workingSince == at(90), "\(report.state)")
        }
    }

    @Test func aNewPromptClearsIt() {
        var a = agent(ProgramStatusReport(state: .working), at: 10)
        a.promptStarted(at: at(20))
        #expect(a.workingSince == nil)
        var b = agent(ProgramStatusReport(state: .working), at: 10)
        b.programExited(at: at(20))
        #expect(b.workingSince == nil)
    }

    @Test func theSignalsCarryIt() {
        var a = agent(ProgramStatusReport(state: .working), at: 10)
        #expect(a.signals(at: at(200)).workingSince == at(10))
        a.apply(asking(), at: at(210))
        #expect(a.signals(at: at(220)).workingSince == nil)
        #expect(TabAgent().signals(at: t).workingSince == nil)
        // The selected tab's is the window's, whatever tab beckons.
        let id = UUID()
        let window = AlarmChoice.signals(
            tabs: [(id: id, agent: agent(ProgramStatusReport(state: .working), at: 10))], selected: id, at: at(200)
        ) { _ in 100 }
        #expect(window.workingSince == at(10))
    }

    @Test func aWaitOutlivesItsAlarmAndEndsWhenTheUserTypes() {
        var a = agent(asking())
        let late = at(TabAgent.alarmEnds + 60)
        // The alarm is off and the scene's signals wait for nothing, as they always have.
        #expect(a.alarm(at: late) == .off)
        #expect(a.signals(at: late).waiting == .none && a.signals(at: late).waitingSince == nil)
        // The wait itself goes on, from the question's moment.
        #expect(a.waitSince(at: late) == t)
        a.userInput(at: late)
        #expect(a.waitSince(at: late.addingTimeInterval(1)) == nil)
    }

    @Test func aWakeNobodyTypedIsNoWaitPastItsBridge() {
        var a = agent(ProgramStatusReport(state: .working, app: "claude-code"))
        a.apply(.turnEnded(rests: true), at: at(10))
        a.apply(.promptSubmitted, at: at(30))
        // Within the bridge the wake is not yet work, and the rest's wait is carried.
        #expect(a.waitSince(at: at(30 + TabAgent.wakeBridge / 2)) == at(10))
        // Past it the wake is work, and nothing waits.
        #expect(a.waitSince(at: at(30 + TabAgent.wakeBridge + 1)) == nil)
    }

    @Test func aTabsLatestEventIsStamped() {
        var a = agent(ProgramStatusReport(state: .working, app: "claude-code"))
        #expect(a.eventAt == nil)
        a.apply(.toolStarted(call: "c", kind: .read), at: at(1))
        a.apply(.toolEnded(call: "c"), at: at(2))
        a.apply(.agentStarted("ag"), at: at(3))
        #expect(a.eventAt == at(3))
        // A reading of the context and a session's start are no work.
        a.apply(.status(session: "s", percent: 40, usage: UsageWindows()), at: at(4))
        a.apply(.sessionStart(session: "s"), at: at(5))
        #expect(a.eventAt == at(3))
    }
}
