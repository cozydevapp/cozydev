import Foundation

/// The text the Look pane's preview prints: a sample of Claude Code's screen, every part in the kind of colour code
/// Claude Code itself writes it with under a `dark-ansi` base, so the terminal shows what a tab would. Plain text has
/// no code, a palette colour is written by its own name (`94`, not `38;5;12`), a number as `38;5;N`, and only what
/// Claude Code takes from a theme's exact colours (the spinner, dim text, the rows of one's own) is truecolor.
public enum LookSample {
    public enum Channel: Equatable, Sendable {
        case plain
        /// One of the sixteen, written `3N` or `9N` (`4N`, `10N` for a ground).
        case palette(Int)
        /// One of the 256, written `38;5;N` or `48;5;N`.
        case number(Int)
        /// A colour of the theme's own, written `38;2;R;G;B` or `48;2;R;G;B`.
        case exact(RGB)
    }

    public struct Part: Equatable, Sendable {
        public let text: String
        public let ink: Channel
        public let ground: Channel?
        public let bold: Bool
        public let faint: Bool

        init(_ text: String, _ ink: Channel = .plain, on ground: Channel? = nil, bold: Bool = false, faint: Bool = false) {
            self.text = text
            self.ink = ink
            self.ground = ground
            self.bold = bold
            self.faint = faint
        }
    }

    /// The nineteen lines of the sketch, word for word.
    public static func lines(_ colors: LookColors, ink: RGB) -> [[Part]] {
        let dim = Channel.exact(colors[.dim])
        let accent = Channel.exact(colors[.accent])
        let own = LookPalette.behindRows(ink: ink).first { $0.token == "userMessageBackground" }.map { Channel.exact($0.color) }
        let r = LookPalette.rows
        let added = Channel.number(r.added), addedWord = Channel.number(r.addedWord)
        let removed = Channel.number(r.removed), removedWord = Channel.number(r.removedWord)
        return [
            [Part(" ", on: own), Part("❯", dim, on: own), Part(" rename greet to welcome in hello.py ", .palette(15), on: own)],
            [],
            [Part("✳ Pondering…", accent), Part(" "), Part("(4s · esc to interrupt)", dim)],
            [Part("⏺", .palette(15)), Part(" I'll rename it in "), Part("hello.py", .palette(12)), Part(" and its one caller.")],
            [],
            [Part("⏺", .palette(10)), Part(" "), Part("Update", bold: true), Part("(hello.py)")],
            [Part(String(repeating: "─", count: 44), .palette(12))],
            [Part(" "), Part("Edit file", .palette(12), bold: true)],
            [
                Part(" ", on: removed), Part(" 6 -", .palette(9), on: removed),
                Part("def ", .palette(7), on: removed, faint: true),
                Part("greet", .palette(7), on: removedWord, faint: true),
                Part("(name: str) -> str:", .palette(7), on: removed, faint: true),
            ],
            [
                Part(" ", on: added), Part(" 6 +", .palette(10), on: added),
                Part("def ", .palette(7), on: added),
                Part("welcome", .palette(7), on: addedWord),
                Part("(name: str) -> str:", .palette(7), on: added),
            ],
            [
                Part(" ", on: added), Part(" 7 +", .palette(10), on: added),
                Part("    ", .palette(7), on: added),
                Part("\"\"\"Return the greeting.\"\"\"", .palette(10), on: added),
            ],
            [Part(" Do you want to make this edit?")],
            [Part(" "), Part("❯ 1. Yes", .palette(12))],
            [Part("   2. No")],
            [Part(" "), Part("Esc to cancel · Tab to amend", dim)],
            [],
            [Part("⏺", .palette(9)), Part(" "), Part("Bash", bold: true), Part("(python3 missing.py)")],
            [Part("  ⎿  "), Part("Error: can't open file 'missing.py'", .palette(9))],
            [
                Part("⏵⏵ auto mode on", .palette(11)), Part("  "),
                Part("⏸ plan mode on", .palette(14)), Part("  "),
                Part("⏵⏵ accept edits on", .palette(13)),
            ],
        ]
    }

    /// The lines left out first when the grid is short, counted from 1: the blank ones, then what the dialog can do
    /// without. What stays at six rows is 1, 3, 4, 9, 10, 19, one line for every colour well.
    public static let dropOrder = [16, 5, 2, 14, 11, 12, 7, 17, 15, 13, 8, 18, 6]

    private static let atSix = [1, 3, 4, 9, 10, 19]

    /// The lines that stay on a grid of `rows` rows, counted from 1, in order.
    public static func kept(rows: Int) -> [Int] {
        let total = 19
        if rows >= total { return Array(1...total) }
        if rows < atSix.count { return Array(atSix.prefix(max(0, rows))) }
        let dropped = Set(dropOrder.prefix(total - rows))
        return (1...total).filter { !dropped.contains($0) }
    }

    /// The child's script: Task 1's, as the text of its file. Echo off and canonical mode off, or Ghostty takes the
    /// terminal to be asking for a password and draws its lock.
    public static let script = """
        #!/bin/sh
        stty -echo -icanon
        while :; do /bin/cat "$COZYDEV_SAMPLE"; IFS= read -r _ || exit 0; done

        """

    /// What a terminal of `columns` × `rows` is sent: the cursor hidden, the screen and its scrollback cleared, then
    /// the lines kept, each cut at the grid's width (never wrapped), without a line break at the end.
    public static func bytes(columns: Int, rows: Int, colors: LookColors, ink: RGB) -> String {
        let all = lines(colors, ink: ink)
        let width = max(0, columns)
        let body = kept(rows: rows).map { text(of: all[$0 - 1], width: width) }.joined(separator: "\n")
        return "\u{1B}[?25l\u{1B}[H\u{1B}[2J\u{1B}[3J" + body + "\u{1B}[0m"
    }

    private static func text(of line: [Part], width: Int) -> String {
        var parts = line
        // A line on a ground of its own runs to the grid's width.
        let used = parts.reduce(0) { $0 + $1.text.count }
        if let last = parts.last, let ground = last.ground, used < width {
            parts.append(Part(String(repeating: " ", count: width - used), .plain, on: ground))
        }
        var out = ""
        var left = width
        for part in parts where left > 0 {
            let shown = String(part.text.prefix(left))
            left -= shown.count
            out += "\u{1B}[0m"
            if part.bold { out += "\u{1B}[1m" }
            if part.faint { out += "\u{1B}[2m" }
            out += code(part.ink, ground: false)
            if let ground = part.ground { out += code(ground, ground: true) }
            out += shown
        }
        return out + "\u{1B}[0m"
    }

    private static func code(_ channel: Channel, ground: Bool) -> String {
        let escape = "\u{1B}["
        switch channel {
        case .plain:
            return ""
        case .palette(let n):
            let base = n < 8 ? (ground ? 40 : 30) + n : (ground ? 100 : 90) + n - 8
            return "\(escape)\(base)m"
        case .number(let n):
            return "\(escape)\(ground ? 48 : 38);5;\(n)m"
        case .exact(let c):
            return "\(escape)\(ground ? 48 : 38);2;\(c.r);\(c.g);\(c.b)m"
        }
    }
}
