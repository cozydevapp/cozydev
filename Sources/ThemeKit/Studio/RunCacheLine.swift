import CozyCore
import Foundation

/// What a command says of its glyph bakes' runs: how many there were, how many the run cache gave and how many ran,
/// and a run's ticks against its own budget.
public enum RunCacheLine {
    /// "runs: 7, from the cache 7, run 0 (3 s)": the seconds are the command's, rounded to whole ones from 1 s up.
    public static func runs(_ uses: [RunUse], seconds: Double) -> String {
        let fetched = uses.filter(\.fetched).count
        return "runs: \(uses.count), from the cache \(fetched), run \(uses.count - fetched) (\(shown(seconds)) s)"
    }

    /// "screen 2×: 771 110 of 2 040 000 ticks": the run's form and density, and its ticks of the budget it ran under,
    /// scaled for that density and form.
    public static func budget(_ use: RunUse) -> String {
        "\(use.form.rawValue) \(GlyphFile.word(use.density))×: \(CapUse.grouped(use.ticks)) of \(CapUse.grouped(use.budgetTicks)) ticks"
    }

    /// The run that came nearest its budget, the first of equals; nil for none.
    public static func nearest(_ uses: [RunUse]) -> RunUse? {
        uses.enumerated().max { a, b in
            let (x, y) = (share(a.element), share(b.element))
            return x != y ? x < y : a.offset > b.offset
        }?.element
    }

    private static func share(_ use: RunUse) -> Double {
        use.budgetTicks > 0 ? Double(use.ticks) / Double(use.budgetTicks) : 0
    }

    private static func shown(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0" }
        return seconds < 1 ? String(format: "%.1f", seconds) : String(Int(seconds.rounded()))
    }
}
