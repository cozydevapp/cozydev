import Foundation
import Testing
@testable import CozyCore

/// The moment in a box, so that `#expect` can take its mutating calls.
private final class Moment {
    private var moment = HookOfferMoment()

    func report(_ r: ProgramStatusReport, tab: UUID) -> Bool { moment.report(r, tab: tab) }
}

@Suite struct HookOfferMomentTests {
    let tab = UUID()
    let other = UUID()

    func claude(_ state: ProgramState, id: String? = nil) -> ProgramStatusReport {
        ProgramStatusReport(state: state, id: id, app: "claude-code")
    }

    // Claude's first report is its idle at launch, when the user starts typing: the offer waits for the first
    // finish, a natural pause.
    @Test func offersAtTheFirstFinishNotTheFirstReport() {
        let moment = Moment()
        #expect(!moment.report(claude(.idle), tab: tab))
        #expect(!moment.report(claude(.working), tab: tab))
        #expect(moment.report(claude(.done), tab: tab))
    }

    // Only a turn into done: the same done again is no new moment, the next turn's is.
    @Test func onlyTheTurnIntoDone() {
        let moment = Moment()
        #expect(moment.report(claude(.done), tab: tab))
        #expect(!moment.report(claude(.done), tab: tab))
        #expect(!moment.report(claude(.working), tab: tab))
        #expect(moment.report(claude(.done), tab: tab))
    }

    // A tab Claude Code never reported in is not offered on, whatever finishes there.
    @Test func onlyAfterClaudeCode() {
        let moment = Moment()
        #expect(!moment.report(ProgramStatusReport(state: .done), tab: tab))
        #expect(!moment.report(ProgramStatusReport(state: .done, app: "other"), tab: tab))
        // Claude's report in another tab does not count for this one.
        #expect(!moment.report(claude(.idle), tab: other))
        #expect(!moment.report(ProgramStatusReport(state: .working), tab: tab))
        #expect(!moment.report(ProgramStatusReport(state: .done), tab: tab))
        // A done without an app, in a tab where Claude Code has reported, counts.
        #expect(!moment.report(ProgramStatusReport(state: .working), tab: other))
        #expect(moment.report(ProgramStatusReport(state: .done), tab: other))
    }

    // Once Claude Code has said clear, or another program has reported, the tab is no longer Claude's.
    @Test func clearOrAnotherAppEndsIt() {
        let moment = Moment()
        #expect(!moment.report(claude(.idle), tab: tab))
        #expect(!moment.report(ProgramStatusReport(state: .clear), tab: tab))
        #expect(!moment.report(ProgramStatusReport(state: .done), tab: tab))
        #expect(!moment.report(claude(.idle), tab: other))
        #expect(!moment.report(ProgramStatusReport(state: .working, app: "other"), tab: other))
        #expect(!moment.report(ProgramStatusReport(state: .done), tab: other))
    }

    // A subagent's record finishing is not the agent's own finish, and does not touch what the root last said.
    @Test func subRecordsDoNotCount() {
        let moment = Moment()
        #expect(!moment.report(claude(.working), tab: tab))
        #expect(!moment.report(claude(.done, id: "sub"), tab: tab))
        #expect(moment.report(claude(.done), tab: tab))
    }
}
