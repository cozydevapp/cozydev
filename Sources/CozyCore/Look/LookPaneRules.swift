import Foundation

/// What the Look pane decides, apart from how it draws it.
public enum LookPaneRules {
    /// The line under the wells after a colour was asked for: what the gate did, with the ratio asked cut to one
    /// decimal, never rounded up (a colour refused at 4.87 is not said to reach 4.9); nil for a colour taken as asked.
    public static func note(_ verdict: Verdict, title: String) -> String? {
        guard verdict.moved else { return nil }
        let ratio = said(verdict.askedRatio)
        let bar = String(format: "%.1f", LookGate.bar)
        return String(localized: "\(title): \(ratio):1 is too faint to read. Using the nearest that reaches \(bar):1.")
    }

    /// A ratio as it is said: cut to one decimal, never rounded up to the bar.
    public static func said(_ ratio: Double) -> String {
        String(format: "%.1f", (ratio * 10).rounded(.down) / 10)
    }

    /// Whether the person's side sets the colour the well is named for, so the well takes nothing.
    public static func lock(_ role: LookRole, file: FileColors) -> Bool {
        role.decidedBy.map { file.decides($0) != nil } ?? false
    }

    /// Whether the sample must be written and printed again: only the colours it carries exactly, dim text and the
    /// accent, are in its bytes; every other well reaches the preview through the palette.
    public static func needsNewBytes(from old: LookColors, to new: LookColors) -> Bool {
        old[.dim] != new[.dim] || old[.accent] != new[.accent]
    }

    /// The line beside the parts: the theme's title, and when Claude Code uses its own colours, that the sample
    /// shows cozydev's.
    public static func themeLine(title: String, claudeUsesCozydevs: Bool) -> String {
        claudeUsesCozydevs ? title : String(localized: "\(title), with cozydev's colors")
    }
}
