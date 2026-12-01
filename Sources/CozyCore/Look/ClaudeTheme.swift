import Foundation

/// Claude Code's theme made from cozydev's colours: `dark-ansi` underneath, so the text roles follow the palette, and
/// overrides only where a role needs a colour of its own. Dim text and the accent are exact, since `dark-ansi` draws
/// them with palette colours other programs share (the accent is colour 9, the error's). The diff's rows name the six
/// numbers the palette gives a colour above 15, so they are exact and follow the wells through the palette. The
/// backgrounds behind rows of one's own are exact. Roles whose colour reaches text past the theme (inline code, links,
/// keywords) are never set, so they keep the palette's.
public enum ClaudeTheme {
    /// The theme's name, and the file's: `cozydev.json` in Claude Code's themes folder.
    public static let slug = "cozydev"
    /// The value of `theme` in Claude Code's settings that picks it.
    public static let setting = "custom:cozydev"
    public static let base = "dark-ansi"

    /// How far the shimmers move: dim toward the text, the accent toward white.
    static let dimShimmer = 0.35
    static let accentShimmer = 0.25
    private static let white = RGB(r: 255, g: 255, b: 255)

    /// The overrides, in the file's order.
    public static func overrides(_ colors: LookColors, ink: RGB) -> [(token: String, value: String)] {
        let dim = colors[.dim], accent = colors[.accent]
        var out: [(token: String, value: String)] = []
        for token in ["inactive", "subtle", "promptBorder"] { out.append((token, dim.hex)) }
        out.append(("inactiveShimmer", dim.mixed(dimShimmer, toward: colors[.text]).hex))
        for token in ["claude", "clawd_body", "briefLabelClaude", "orange_FOR_SUBAGENTS_ONLY", "fastMode"] {
            out.append((token, accent.hex))
        }
        let shimmer = accent.mixed(accentShimmer, toward: white).hex
        out.append(("claudeShimmer", shimmer))
        out.append(("fastModeShimmer", shimmer))
        let r = LookPalette.rows
        for (token, number) in [("diffAdded", r.added), ("diffAddedWord", r.addedWord), ("diffAddedDimmed", r.addedDimmed),
                                ("diffRemoved", r.removed), ("diffRemovedWord", r.removedWord),
                                ("diffRemovedDimmed", r.removedDimmed)] {
            out.append((token, "ansi256(\(number))"))
        }
        for behind in LookPalette.behindRows(ink: ink) { out.append((behind.token, behind.color.hex)) }
        return out
    }

    /// The theme file's text.
    public static func json(_ colors: LookColors, ink: RGB) -> String {
        OrderedJSON.object([
            ("name", .string(slug)),
            ("base", .string(base)),
            ("overrides", .object(overrides(colors, ink: ink).map { ($0.token, .string($0.value)) })),
        ]).pretty()
    }
}
