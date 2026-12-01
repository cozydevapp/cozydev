import Foundation

/// The eleven colour wells a person sets in the Look pane.
public enum LookRole: String, CaseIterable, Sendable {
    case text, dim, accent, blue, done, warning, error, plan, accept, added, removed

    /// The key the well is stored under.
    public var key: String {
        "look" + rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }

    /// A row well is measured with the code that stands on it; every other well is text, measured against the ink.
    public var isRow: Bool {
        self == .added || self == .removed
    }

    /// The colour whose being set in the person's file locks the well: the one the well is named for, not the deeper
    /// one made from it. Dim text and the accent live in Claude Code's theme, which the file does not set.
    public var decidedBy: ConfigColor? {
        switch self {
        case .text: return .foreground
        case .dim, .accent: return nil
        case .blue: return .palette(12)
        case .done: return .palette(10)
        case .warning: return .palette(11)
        case .error: return .palette(9)
        case .plan: return .palette(14)
        case .accept: return .palette(13)
        case .added: return .palette(LookPalette.rows.added)
        case .removed: return .palette(LookPalette.rows.removed)
        }
    }
}

/// A colour a Ghostty config file can set.
public enum ConfigColor: Hashable, Sendable {
    case foreground
    case palette(Int)
}

/// The colours the person's side decides: their file's lines, their launch arguments, or a theme their file names.
public struct FileColors: Equatable, Sendable {
    public var foreground: RGB?
    public var background: RGB?
    public var palette: [Int: RGB]

    public init(foreground: RGB? = nil, background: RGB? = nil, palette: [Int: RGB] = [:]) {
        self.foreground = foreground
        self.background = background
        self.palette = palette
    }

    /// The colour the person's side sets for `color`, or nil when cozydev's stands.
    public func decides(_ color: ConfigColor) -> RGB? {
        switch color {
        case .foreground: return foreground
        case .palette(let index): return palette[index]
        }
    }
}

/// The eleven wells' colours; a well not chosen is cozydev's.
public struct LookColors: Equatable, Sendable {
    private var values: [LookRole: RGB]

    public init(_ chosen: [LookRole: RGB] = [:]) {
        values = Self.draft.merging(chosen) { _, new in new }
    }

    public subscript(role: LookRole) -> RGB {
        get { values[role]! }
        set { values[role] = newValue }
    }

    /// cozydev's own colours: the draft from the lab (`cozydev-prov.json`), until the finished ones are set.
    public static let cozydev = LookColors()

    private static let draft: [LookRole: RGB] = [
        .text: RGB(hex: "#f4f1ea")!,
        .dim: RGB(hex: "#b9b7cf")!,
        .accent: RGB(hex: "#f7a07c")!,
        .blue: RGB(hex: "#b0c6ff")!,
        .done: RGB(hex: "#a8eab4")!,
        .warning: RGB(hex: "#ffe29c")!,
        .error: RGB(hex: "#f7929c")!,
        .plan: RGB(hex: "#a3ebf0")!,
        .accept: RGB(hex: "#e7bcff")!,
        .added: RGB(hex: "#1d5236")!,
        .removed: RGB(hex: "#6b2440")!,
    ]
}

/// What the wells make: Ghostty's background, foreground and palette.
public struct LookPalette: Equatable, Sendable {
    public let foreground: RGB
    public let background: RGB
    public let colors: [Int: RGB]

    /// cozydev's ink, the terminal's background.
    public static let ink = RGB(hex: "#0e1430")!

    /// The six fixed numbers Claude Code's theme names for the diff's rows.
    public static let rows = (added: 22, addedWord: 28, addedDimmed: 235, removed: 52, removedWord: 88, removedDimmed: 236)

    public init(_ colors: LookColors, ink: RGB = LookPalette.ink) {
        foreground = colors[.text]
        background = ink
        var c: [Int: RGB] = [:]
        c[0] = Self.behind(Self.colour0, ink: ink)
        c[7] = Self.code(text: colors[.text], ink: ink)
        c[8] = colors[.dim]
        c[15] = colors[.text]
        let bright: [(Int, LookRole)] = [(9, .error), (10, .done), (11, .warning), (12, .blue), (13, .accept), (14, .plan)]
        for (index, role) in bright {
            c[index] = colors[role]
            c[index - 8] = LookGate.nearest(colors[role].lightness(shiftedBy: Self.deeper)) { ColorContrast.ratio($0, ink) }
        }
        let r = Self.rows
        c[r.added] = colors[.added]
        c[r.addedWord] = Self.word(colors[.added])
        c[r.addedDimmed] = Self.dimmed(colors[.added], ink: ink)
        c[r.removed] = colors[.removed]
        c[r.removedWord] = Self.word(colors[.removed])
        c[r.removedDimmed] = Self.dimmed(colors[.removed], ink: ink)
        self.colors = c
    }

    /// The palette in Ghostty's config syntax.
    public var themeText: String {
        var lines = ["background = \(background.hex)", "foreground = \(foreground.hex)"]
        for index in colors.keys.sorted() { lines.append("palette = \(index)=\(colors[index]!.hex)") }
        return lines.joined(separator: "\n") + "\n"
    }

    /// How much deeper, in OKLCH lightness, colours 1…6 are than their bright siblings 9…14.
    static let deeper = -0.06

    /// Colour 7, the code in a diff: the text a small step toward the ink.
    public static func code(text: RGB, ink: RGB) -> RGB {
        text.mixed(0.12, toward: ink)
    }

    /// A row's word highlight: the row a step lighter. (+0.05 lets the draft's rows stand; with +0.10 the code on the
    /// added row's word reads 4.1:1.)
    public static func word(_ row: RGB) -> RGB {
        row.lightness(shiftedBy: 0.05)
    }

    /// A row dimmed: half way to the ink.
    public static func dimmed(_ row: RGB, ink: RGB) -> RGB {
        row.mixed(0.5, toward: ink)
    }

    /// The backgrounds behind rows of one's own and the selection, for Claude Code's theme: the draft's, moved by the
    /// difference in Oklab between the ink in use and cozydev's, so with cozydev's ink they are the draft's exactly.
    public static func behindRows(ink: RGB) -> [(token: String, color: RGB)] {
        behindDraft.map { (token: $0.token, color: behind($0.color, ink: ink)) }
    }

    private static let colour0 = RGB(hex: "#1c2448")!

    private static let behindDraft: [(token: String, color: RGB)] = [
        ("userMessageBackground", RGB(hex: "#2a325c")!),
        ("userMessageBackgroundHover", RGB(hex: "#343d6e")!),
        ("bashMessageBackgroundColor", RGB(hex: "#2c2a52")!),
        ("memoryBackgroundColor", RGB(hex: "#26395c")!),
        ("composerSidebarBackground", RGB(hex: "#1a2145")!),
        ("selectionBg", RGB(hex: "#2f518f")!),
    ]

    private static func behind(_ draft: RGB, ink: RGB) -> RGB {
        if ink == Self.ink { return draft }
        let from = Oklab(Self.ink), to = Oklab(ink), d = Oklab(draft)
        let v = Oklab.linearRGB(l: d.l + to.l - from.l, a: d.a + to.a - from.a, b: d.b + to.b - from.b)
        return RGB(r: Oklab.encode(v.0), g: Oklab.encode(v.1), b: Oklab.encode(v.2))
    }
}

/// What the gate did with a colour asked for a well.
public struct Verdict: Equatable, Sendable {
    public let asked: RGB
    public let taken: RGB
    public let askedRatio: Double
    public var moved: Bool { asked != taken }
}

extension LookGate {
    /// `asked` for `role` if its measure reaches the bar, else the nearest colour that does. Only this well moves; the
    /// others in `colors` stand. `codeInEffect` is colour 7 when the person's file decides it.
    public static func take(_ asked: RGB, for role: LookRole, among colors: LookColors, ink: RGB, codeInEffect: RGB? = nil) -> Verdict {
        let measure = { (c: RGB) in Self.measure(c, for: role, among: colors, ink: ink, codeInEffect: codeInEffect) }
        return Verdict(asked: asked, taken: nearest(asked, measure: measure), askedRatio: measure(asked))
    }

    /// Whether every well reaches the bar.
    public static func holds(_ colors: LookColors, ink: RGB) -> Bool {
        LookRole.allCases.allSatisfy { measure(colors[$0], for: $0, among: colors, ink: ink, codeInEffect: nil) >= bar }
    }

    /// A set that came from storage, not through a well, held to the bar: every text well but text against the ink,
    /// then text, then each row with the code made from that text. What holds already comes back unchanged.
    public static func held(_ colors: LookColors, ink: RGB, codeInEffect: RGB? = nil) -> LookColors {
        var out = colors
        let order = LookRole.allCases.filter { !$0.isRow && $0 != .text } + [.text] + LookRole.allCases.filter(\.isRow)
        for role in order {
            if role == .text {
                // Against the ink alone: a stored row that cannot carry any code is held itself next, not by the text.
                out[.text] = nearest(out[.text]) { ColorContrast.ratio($0, ink) }
            } else {
                out[role] = take(out[role], for: role, among: out, ink: ink, codeInEffect: codeInEffect).taken
            }
        }
        return out
    }

    /// A well's measure (the spec's gate): a text well against the ink; a row by the code on it and on its word, the
    /// smaller; text against the ink and, as the code made from it, on both rows and their words, the smallest.
    static func measure(_ c: RGB, for role: LookRole, among colors: LookColors, ink: RGB, codeInEffect: RGB?) -> Double {
        func carried(_ code: RGB, on row: RGB) -> Double {
            min(ColorContrast.ratio(code, row), ColorContrast.ratio(code, LookPalette.word(row)))
        }
        if role.isRow {
            let code = codeInEffect ?? LookPalette.code(text: colors[.text], ink: ink)
            return carried(code, on: c)
        }
        let own = ColorContrast.ratio(c, ink)
        guard role == .text, codeInEffect == nil else { return own }
        let code = LookPalette.code(text: c, ink: ink)
        return min(own, carried(code, on: colors[.added]), carried(code, on: colors[.removed]))
    }
}
