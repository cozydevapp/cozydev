import Foundation
import Testing
@testable import CozyCore

@Suite struct UsageLedgerTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
    let hour: Double = 3600

    @Test func aWindowKeepsItsLastReadingWhenAnAgentStopsReporting() {
        var ledger = UsageLedger()
        ledger.read(UsageWindows(five: UsageWindow(used: 40, resetsAt: at(hour)), week: UsageWindow(used: 10)), of: .claude, at: at(0))
        // The next reading says nothing of the week, as Claude Code's status line does before a session's first answer.
        ledger.read(UsageWindows(five: UsageWindow(used: 45, resetsAt: at(hour))), of: .claude, at: at(60))
        #expect(ledger.five(.claude) == .init(window: UsageWindow(used: 45, resetsAt: at(hour)), readAt: at(60)))
        #expect(ledger.week(.claude) == .init(window: UsageWindow(used: 10), readAt: at(0)))
        // A reading with no window at all changes nothing.
        let before = ledger
        ledger.read(UsageWindows(), of: .claude, at: at(120))
        #expect(ledger == before)
    }

    @Test func theResetIsTheOneThatStoodWhenTheLimitWasMet() {
        var ledger = UsageLedger()
        let full = UsageWindows(five: UsageWindow(used: 100, resetsAt: at(hour)), week: UsageWindow(used: 60, resetsAt: at(80 * hour)))
        ledger.read(full, of: .claude, at: at(0))
        let since = at(10)
        #expect(ledger.reset(for: .claude, limitedSince: since) == at(hour))
        // Two hours on the five hours have started again and a later reading has replaced the one that stood when
        // the limit was met: the session's reset is still that hour's end.
        ledger.read(UsageWindows(five: UsageWindow(used: 0, resetsAt: at(7 * hour)), week: UsageWindow(used: 61, resetsAt: at(80 * hour))),
                    of: .claude, at: at(2 * hour))
        #expect(ledger.reset(for: .claude, limitedSince: since) == at(hour))
        // A window that was not full when the limit was met is no reset: with neither full the reset is unknown.
        var calm = UsageLedger()
        calm.read(UsageWindows(five: UsageWindow(used: 70, resetsAt: at(hour)), week: UsageWindow(used: 60, resetsAt: at(80 * hour))),
                  of: .codex, at: at(0))
        #expect(calm.reset(for: .codex, limitedSince: since) == nil)
        // A reading that comes just after the limit, as Codex's rollout is read after the turn failed, is the one
        // that stood; a later one still does not move it.
        calm.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(hour))), of: .codex, at: at(12))
        calm.read(UsageWindows(five: UsageWindow(used: 3, resetsAt: at(6 * hour))), of: .codex, at: at(2 * hour))
        #expect(calm.reset(for: .codex, limitedSince: since) == at(hour))
        // Both full: the limit lets go when the later of them starts again.
        var both = UsageLedger()
        both.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(hour)), week: UsageWindow(used: 100, resetsAt: at(80 * hour))),
                  of: .claude, at: at(0))
        #expect(both.reset(for: .claude, limitedSince: since) == at(80 * hour))
    }

    @Test func claudeCodesWindowsAreNotCodexs() {
        var ledger = UsageLedger()
        ledger.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(hour)), week: UsageWindow(used: 20)), of: .claude, at: at(0))
        #expect(ledger.five(.claude)?.window.used == 100)
        #expect(ledger.five(.codex) == nil && ledger.week(.codex) == nil)
        #expect(ledger.reset(for: .codex, limitedSince: at(10)) == nil)
        ledger.read(UsageWindows(five: UsageWindow(used: 30)), of: .codex, at: at(20))
        #expect(ledger.five(.claude)?.window.used == 100 && ledger.five(.codex)?.window.used == 30)
    }
}
