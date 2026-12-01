import CozyCore
import Foundation
import GhosttyKit
import Testing
@testable import TerminalKit

@Suite struct ProgramStatusTests {
    /// Runs `body` with C copies of `strings`, freed afterwards.
    private func withCStrings<R>(_ strings: [String?], _ body: ([UnsafePointer<CChar>?]) -> R) -> R {
        let copies = strings.map { $0.map { strdup($0)! } }
        defer { copies.forEach { $0.map { free($0) } } }
        return body(copies.map { $0.map { UnsafePointer($0) } })
    }

    @Test func aBlockedReportKeepsEverything() {
        let event = withCStrings(["a/b", "smoke", "hi", "wait"]) { s in
            var v = ghostty_action_program_status_s()
            v.event = GHOSTTY_PROGRAM_STATUS_REPORT
            v.state = GHOSTTY_PROGRAM_STATUS_BLOCKED
            v.kind = GHOSTTY_PROGRAM_STATUS_KIND_PERMISSION
            v.progress = 40
            (v.id, v.app, v.title, v.msg) = (s[0], s[1], s[2], s[3])
            return TerminalApp.programStatusEvent(v)
        }
        #expect(event == .programStatus(ProgramStatusReport(
            state: .blocked, kind: .permission, id: "a/b", app: "smoke",
            title: "hi", msg: "wait", progress: 40)))
    }

    @Test func absentValuesAreNil() {
        var v = ghostty_action_program_status_s()
        v.event = GHOSTTY_PROGRAM_STATUS_REPORT
        v.state = GHOSTTY_PROGRAM_STATUS_WORKING
        v.kind = GHOSTTY_PROGRAM_STATUS_KIND_NONE
        v.progress = -1
        #expect(TerminalApp.programStatusEvent(v) == .programStatus(ProgramStatusReport(state: .working)))
    }

    @Test func aKindOutsideBlockedIsDropped() {
        var v = ghostty_action_program_status_s()
        v.event = GHOSTTY_PROGRAM_STATUS_REPORT
        v.state = GHOSTTY_PROGRAM_STATUS_DONE
        v.kind = GHOSTTY_PROGRAM_STATUS_KIND_QUESTION
        v.progress = -1
        #expect(TerminalApp.programStatusEvent(v) == .programStatus(ProgramStatusReport(state: .done)))
    }

    @Test func everyStateMaps() {
        let states: [(ghostty_program_status_state_e, ProgramState)] = [
            (GHOSTTY_PROGRAM_STATUS_IDLE, .idle), (GHOSTTY_PROGRAM_STATUS_WORKING, .working),
            (GHOSTTY_PROGRAM_STATUS_BLOCKED, .blocked), (GHOSTTY_PROGRAM_STATUS_DONE, .done),
            (GHOSTTY_PROGRAM_STATUS_ERROR, .error), (GHOSTTY_PROGRAM_STATUS_CLEAR, .clear),
        ]
        for (raw, state) in states {
            var v = ghostty_action_program_status_s()
            v.state = raw
            v.progress = -1
            #expect(TerminalApp.programStatusEvent(v) == .programStatus(ProgramStatusReport(state: state)))
        }
    }

    @Test func aPromptStartIsItsOwnEvent() {
        var v = ghostty_action_program_status_s()
        v.event = GHOSTTY_PROGRAM_STATUS_PROMPT_START
        #expect(TerminalApp.programStatusEvent(v) == .promptStarted)
    }

    @Test func environmentPairsBecomeCStrings() {
        let pairs = TerminalSurfaceView.withEnvironment(["B": "2", "A": "1"]) { vars in
            vars.map { (String(cString: $0.key), String(cString: $0.value)) }
        }
        #expect(pairs.map(\.0) == ["A", "B"])
        #expect(pairs.map(\.1) == ["1", "2"])
    }
}
