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

    @Test func aLimitsResetIsAFullWindowsAndTheLaterWhenBothAreFull() {
        var ledger = UsageLedger()
        let since = at(10)
        ledger.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(hour)), week: UsageWindow(used: 60, resetsAt: at(80 * hour))),
                    of: .claude, at: at(0))
        #expect(ledger.reset(for: .claude, limitedSince: since) == at(hour))
        // Neither full: the reset is unknown.
        ledger.read(UsageWindows(five: UsageWindow(used: 70, resetsAt: at(hour))), of: .claude, at: at(1))
        #expect(ledger.reset(for: .claude, limitedSince: since) == nil)
        // A full window whose reset came before the limit was met is no reset of it.
        ledger.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(5))), of: .claude, at: at(2))
        #expect(ledger.reset(for: .claude, limitedSince: since) == nil)
        // Both full: the limit lets go when the later of them starts again.
        ledger.read(UsageWindows(five: UsageWindow(used: 100, resetsAt: at(hour)), week: UsageWindow(used: 100, resetsAt: at(80 * hour))),
                    of: .claude, at: at(3))
        #expect(ledger.reset(for: .claude, limitedSince: since) == at(80 * hour))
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
