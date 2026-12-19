import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// What the tool says of a glyph bake's runs: how many it fetched from the run cache and how many it ran, each run's
/// ticks against its own budget, and the file cap in a unit a person reads.
@Suite struct RunCacheLineTests {
    @Test func aBakeSaysHowManyRunsItFetched() {
        let uses = [
            RunUse(form: .strip, density: 1, ticks: 100, budgetTicks: 1_020_000, fetched: true),
            RunUse(form: .strip, density: 2, ticks: 300, budgetTicks: 2_040_000, fetched: false),
            RunUse(form: .screen, density: 1, ticks: 200, budgetTicks: 3_060_000, fetched: true),
        ]
        #expect(RunCacheLine.runs(uses, seconds: 2.4) == "runs: 3, from the cache 2, run 1 (2 s)")
    }

    /// The friction row's line said `771110 of 510000 ticks`: the budget of the strip at density 1, not of the run.
    @Test func theBudgetLineIsTheRunsOwnBudget() {
        let use = RunUse(form: .screen, density: 1, ticks: 771_110, budgetTicks: 3_060_000, fetched: false)
        #expect(RunCacheLine.budget(use) == "screen 1×: 771 110 of 3 060 000 ticks")
    }

    @Test func aFileCapIsSaidInMiBToo() {
        let use = CapUse(name: "file bytes", used: 20_791_296, cap: 25_165_824, wholeScene: true)
        #expect(use.text.contains("20 791 296 B (19.8 MiB)"), "\(use.text)")
    }

    @Test func aBundledToolKeepsASmallerCache() {
        let bundled = GlyphRunCache.cap(executable: URL(fileURLWithPath: "/Applications/cozydev.app/Contents/MacOS/cozydev-theme"))
        let built = GlyphRunCache.cap(executable: URL(fileURLWithPath: "/Users/x/cozydev/.build/release/cozydev-theme"))
        #expect(bundled < built)
    }
}
