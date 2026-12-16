import Foundation

/// The edit of Claude Code's `settings.json` text that adds and removes cozydev's hook entries.
/// Text in, text out; the file is the user's, so everything but our own entries is kept as it was.
public enum ClaudeSettings {
    /// The events cozydev 1.0.0 wrote. A file that holds these reads as installed.
    public static let baseEvents = ["SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse",
        "PostToolUseFailure", "SubagentStart", "SubagentStop", "PreCompact", "PostCompact", "Stop", "StopFailure"]
    /// Every event cozydev reads (`ClaudeAdapter`): the first twelve and the questions, the interruption and a plan's
    /// steps. Turning the switch on writes them all.
    public static let events = baseEvents + ["PermissionRequest", "Notification", "Interrupt", "TaskCreated", "TaskCompleted"]

    /// Why the settings are left alone, in plain words.
    public struct EditError: Error, CustomStringConvertible, Equatable {
        public let reason: String
        public var description: String { reason }
    }

    /// The text with cozydev's entries for every event, replacing any earlier cozydev entry; nil text is a new file.
    public static func installing(into text: String?, helper: String) throws -> String {
        var top = try topLevel(of: text ?? "{}")
        let command = hookCommand(helper: helper)
        let entry = OrderedJSON.object([("hooks", .array([.object([
            ("type", .string("command")), ("command", .string(command)),
            ("async", .bool(true)), ("timeout", .number("5"))])]))])

        var hooks = try hooksObject(in: top) ?? []
        _ = try strip(&hooks, dropEmpty: false)
        for event in events {
            if let k = hooks.firstIndex(where: { $0.0 == event }) {
                guard case .array(var groups) = hooks[k].1 else { throw notArray(event) }
                groups.append(entry)
                hooks[k].1 = .array(groups)
            } else {
                hooks.append((event, .array([entry])))
            }
        }
        setHooks(&top, .object(hooks))
        return OrderedJSON.object(top).pretty()
    }

    /// The text without cozydev's entries. A group, an event or `hooks` that only we filled goes with them.
    /// The status line, when cozydev wrapped it, goes back to what it was.
    public static func removing(from text: String) throws -> String {
        var top = try topLevel(of: text)
        if var hooks = try hooksObject(in: top), try strip(&hooks, dropEmpty: true) {
            if hooks.isEmpty { top.removeAll { $0.0 == "hooks" } } else { setHooks(&top, .object(hooks)) }
        }
        // A status line wrapped deeper than cozydev unwraps is left as it is, so that it never keeps the hooks in.
        try? unwrapStatusLine(&top)
        return OrderedJSON.object(top).pretty()
    }

    /// True when every one of the first twelve events has exactly one cozydev entry, running `helper` in the new
    /// form or the older one, and no other event has more than that one. A file written before the newer events
    /// so reads as installed and is not written anew until the person turns the hooks off and on, or turns on the
    /// new signals (`isComplete`).
    public static func isInstalled(in text: String, helper: String) -> Bool {
        guard let found = helpers(in: text) else { return false }
        for event in baseEvents where found[event] != [helper] { return false }
        for (_, helpers) in found where !(helpers.isEmpty || helpers == [helper]) { return false }
        return true
    }

    /// True when the hooks are installed and every event cozydev reads has its one entry.
    public static func isComplete(in text: String, helper: String) -> Bool {
        guard isInstalled(in: text, helper: helper), let found = helpers(in: text) else { return false }
        return events.allSatisfy { found[$0] == [helper] }
    }

    /// The helpers of cozydev's entries under each event, nil when the text has no `hooks` object to read.
    private static func helpers(in text: String) -> [String: [String]]? {
        guard let top = try? topLevel(of: text), let hooks = (try? hooksObject(in: top)) ?? nil else { return nil }
        var found = [String: [String]]()
        for (event, value) in hooks {
            var here = found[event] ?? []
            if case .array(let groups) = value {
                for group in groups {
                    guard case .object(let g) = group, case .array(let hs)? = g.first(where: { $0.0 == "hooks" })?.1 else { continue }
                    for h in hs { if let c = ourCommand(h) { here.append(c) } }
                }
            }
            found[event] = here
        }
        return found
    }

    // MARK: - The status line

    /// What the settings' `statusLine` is, as cozydev sees it.
    public enum StatusLineState: Equatable {
        /// No `statusLine` at all.
        case none
        /// A single wrap that runs exactly the helper asked about.
        case ours
        /// Any other command: the user's own, a wrap by another helper, or a wrap inside a wrap.
        case other
        /// A `statusLine` that is not an object with `type` `command` and a string `command`, or text that is not a
        /// JSON object; cozydev leaves it alone.
        case notACommand
    }

    static let notACommand = EditError(reason: "\"statusLine\" in the settings file is not a command")

    /// How many wraps inside each other are taken off before cozydev gives up on a status line.
    static let deepestWrap = 16
    static let tooDeep = EditError(reason: "\"statusLine\" in the settings file is wrapped too many times")

    /// The text with the status line running through `helper`, as `statusLineCommand` writes it over the previous
    /// command or over none. A wrap that is already there, by any helper and however deep,
    /// is taken off first, so the result has exactly one. Every other key of `statusLine` is kept.
    public static func wrappingStatusLine(in text: String?, helper: String) throws -> String {
        var top = try topLevel(of: text ?? "{}")
        var previous: String?
        if let k = top.firstIndex(where: { $0.0 == "statusLine" }) {
            guard let command = command(of: top[k].1) else { throw notACommand }
            previous = command
        }
        var depth = 0
        while let p = previous, let w = wrap(p) {
            guard depth < deepestWrap else { throw tooDeep }
            previous = w.previous
            depth += 1
        }
        if let p = previous, p.allSatisfy(\.isWhitespace) { previous = nil }

        let line = statusLineCommand(helper: helper, previous: previous)
        if let k = top.firstIndex(where: { $0.0 == "statusLine" }), case .object(var members) = top[k].1 {
            let c = members.firstIndex { $0.0 == "command" }!
            members[c].1 = .string(line)
            top[k].1 = .object(members)
        } else {
            top.append(("statusLine", .object([("type", .string("command")), ("command", .string(line))])))
        }
        return OrderedJSON.object(top).pretty()
    }

    /// The text with the status line as it was before cozydev wrapped it: its previous command back in place, or
    /// no `statusLine` when there was none. Anything that is not a wrap comes back as the same JSON.
    public static func unwrappingStatusLine(in text: String) throws -> String {
        var top = try topLevel(of: text)
        try unwrapStatusLine(&top)
        return OrderedJSON.object(top).pretty()
    }

    /// The state of `text`'s status line for `helper`.
    public static func statusLine(in text: String, helper: String) -> StatusLineState {
        guard let top = try? topLevel(of: text) else { return .notACommand }
        guard let value = top.first(where: { $0.0 == "statusLine" })?.1 else { return .none }
        guard let command = command(of: value) else { return .notACommand }
        guard let w = wrap(command), w.helper == helper else { return .other }
        if let p = w.previous, wrap(p) != nil { return .other }
        return .ours
    }

    /// Takes every wrap off the status line in `top`, removing `statusLine` when no previous command is left. A
    /// chain deeper than `deepestWrap` is refused, as wrapping refuses it, rather than left half unwrapped.
    private static func unwrapStatusLine(_ top: inout [(String, OrderedJSON)]) throws {
        guard let k = top.firstIndex(where: { $0.0 == "statusLine" }), let line = command(of: top[k].1),
              wrap(line) != nil, case .object(var members) = top[k].1,
              let c = members.firstIndex(where: { $0.0 == "command" }) else { return }
        var previous: String? = line
        for _ in 0..<deepestWrap {
            guard let p = previous, let w = wrap(p) else { break }
            previous = w.previous
        }
        if let p = previous, wrap(p) != nil { throw tooDeep }
        guard let previous else { top.remove(at: k); return }
        members[c].1 = .string(previous)
        top[k].1 = .object(members)
    }

    /// The command of a `statusLine` value that is an object with `type` `command` and a string `command`, else nil.
    private static func command(of value: OrderedJSON) -> String? {
        guard case .object(let m) = value, m.first(where: { $0.0 == "type" })?.1 == .string("command"),
              case .string(let command)? = m.first(where: { $0.0 == "command" })?.1 else { return nil }
        return command
    }

    /// A command that is a wrap, wherever the helper lives. In the new form it is one of the two status lines
    /// `statusLineCommand` writes, and its previous command is the word it carries. In the older form the first word
    /// ends in `/cozydev-hook` and the second is `statusline`; its previous command is the one word after `--` when
    /// there is exactly one, else the raw text after `--`, trimmed. Without `--` (a wrap edited by hand) it is what
    /// follows `statusline`, read the same way, since the helper runs those words. Either way it is nil when only
    /// blanks are left. Nil for a command that is not a wrap.
    static func wrap(_ command: String) -> (helper: String, previous: String?)? {
        if let new = newForm(command) {
            guard case .statusLine(let previous) = new.kind else { return nil }
            guard let previous, !previous.allSatisfy(\.isWhitespace) else { return (new.helper, nil) }
            return (new.helper, previous)
        }
        guard let older = ours(command) else { return nil }
        var rest = older.rest
        let helper = older.helper
        guard nextWord(&rest) == "statusline" else { return nil }
        var dashes = rest
        if nextWord(&dashes) == "--" { rest = dashes }
        var probe = rest
        let previous: String?
        if let one = nextWord(&probe), nextWord(&probe) == nil {
            previous = one
        } else {
            previous = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let previous, !previous.allSatisfy(\.isWhitespace) else { return (helper, nil) }
        return (helper, previous)
    }

    // MARK: - The theme

    /// The settings' `theme` when it is a string; nil when there is none, or the text is not a JSON object.
    public static func theme(in text: String) -> String? {
        guard let top = try? topLevel(of: text), case .string(let value)? = top.first(where: { $0.0 == "theme" })?.1 else {
            return nil
        }
        return value
    }

    /// Whether `theme` stands in the text as something other than a name, which cozydev could not put back.
    public static func themeIsNotAName(in text: String) -> Bool {
        guard let top = try? topLevel(of: text), let value = top.first(where: { $0.0 == "theme" })?.1 else { return false }
        switch value {
        case .string, .null: return false
        default: return true
        }
    }

    /// The text with `theme` set to `value` where it stands, or added at the end; nil takes the key out. Nil text is
    /// a new file.
    public static func settingTheme(_ value: String?, in text: String?) throws -> String {
        var top = try topLevel(of: text ?? "{}")
        if let value {
            if let k = top.firstIndex(where: { $0.0 == "theme" }) { top[k].1 = .string(value) }
            else { top.append(("theme", .string(value))) }
        } else {
            top.removeAll { $0.0 == "theme" }
        }
        return OrderedJSON.object(top).pretty()
    }

    // MARK: - The lines

    // Claude Code runs both lines through `/bin/sh -c`. Where the helper is, `exec` hands the shell over to it, so it
    // runs once with the same stdin, environment and exit code as a bare helper would; where it is gone (another Mac,
    // a cleaned state folder), the line falls back instead of ending with 127. A helper that is there but cannot run
    // does not fall back: a failed `exec` ends a non-interactive shell (126 or 127), and that limit is known.

    /// A hook's line: `test -x H && exec H ; true`. Where the helper is gone it writes nothing and exits 0.
    public static func hookCommand(helper: String) -> String {
        let h = shellQuoted(helper)
        return "test -x \(h) && exec \(h) ; true"
    }

    /// The status line: `test -x H && exec H statusline -- P ; exec /bin/sh -c P` over the person's `previous`, or
    /// `test -x H && exec H statusline ; true` over none. Where the helper is gone the person's own command runs once,
    /// with the status JSON on its stdin and its own exit code; over none, nothing is written and it exits 0.
    public static func statusLineCommand(helper: String, previous: String?) -> String {
        let h = shellQuoted(helper)
        guard let previous else { return "test -x \(h) && exec \(h) statusline ; true" }
        let p = shellQuoted(previous)
        return "test -x \(h) && exec \(h) statusline -- \(p) ; exec /bin/sh -c \(p)"
    }

    // MARK: - Pieces

    /// `'` around the path, with each `'` inside written as `'\''`, so `sh -c` reads one word. Matched literally, by
    /// code unit: a `'` followed by a combining mark is one character to Swift but a quote to `sh`.
    public static func shellQuoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''", options: .literal) + "'"
    }

    /// The file as a refusal names it, unless another file is being read (`CodexHooks`).
    static let settingsFile = "the settings file"

    static func topLevel(of text: String, file: String = settingsFile) throws -> [(String, OrderedJSON)] {
        let value: OrderedJSON
        do { value = try OrderedJSON.parse(text) }
        catch let e as OrderedJSON.ParseError { throw EditError(reason: "\(file) is not plain JSON: \(e.reason)") }
        guard case .object(let members) = value else {
            throw EditError(reason: "\(file) is not a JSON object at the top")
        }
        return members
    }

    static func hooksObject(in top: [(String, OrderedJSON)], file: String = settingsFile) throws -> [(String, OrderedJSON)]? {
        guard let v = top.first(where: { $0.0 == "hooks" })?.1 else { return nil }
        guard case .object(let hooks) = v else { throw EditError(reason: "\"hooks\" in \(file) is not an object") }
        return hooks
    }

    static func setHooks(_ top: inout [(String, OrderedJSON)], _ hooks: OrderedJSON) {
        if let k = top.firstIndex(where: { $0.0 == "hooks" }) { top[k].1 = hooks } else { top.append(("hooks", hooks)) }
    }

    static func notArray(_ event: String, file: String = settingsFile) -> EditError {
        EditError(reason: "the value of \"\(event)\" under \"hooks\" in \(file) is not an array")
    }

    /// Takes our entries out of every event. Returns whether any was found. A group whose `hooks` we emptied is
    /// dropped; with `dropEmpty`, so is an event we emptied. An entry is ours when `ours` gives its helper.
    static func strip(_ hooks: inout [(String, OrderedJSON)], dropEmpty: Bool, file: String = settingsFile,
                      ours: (OrderedJSON) -> String? = ourCommand) throws -> Bool {
        var removedAny = false
        var k = 0
        while k < hooks.count {
            guard case .array(let groups) = hooks[k].1 else { throw notArray(hooks[k].0, file: file) }
            var kept = [OrderedJSON]()
            var removedHere = false
            for group in groups {
                guard case .object(var g) = group, let h = g.firstIndex(where: { $0.0 == "hooks" }),
                      case .array(let entries) = g[h].1 else { kept.append(group); continue }
                let rest = entries.filter { ours($0) == nil }
                if rest.count == entries.count { kept.append(group); continue }
                removedHere = true
                if rest.isEmpty { continue }
                g[h].1 = .array(rest)
                kept.append(.object(g))
            }
            removedAny = removedAny || removedHere
            if removedHere && kept.isEmpty && dropEmpty {
                hooks.remove(at: k)
            } else {
                hooks[k].1 = .array(kept)
                k += 1
            }
        }
        return removedAny
    }

    /// The helper of a hook entry that is ours, else nil.
    static func ourCommand(_ entry: OrderedJSON) -> String? {
        guard case .object(let m) = entry, case .string(let command)? = m.first(where: { $0.0 == "command" })?.1 else {
            return nil
        }
        // A hook in the older form is the helper alone: one with anything after it is someone's own line.
        guard let found = ours(command), newForm(command) != nil || found.rest.allSatisfy(\.isWhitespace) else { return nil }
        return found.helper
    }

    /// The helper's path and what follows it, for a command cozydev wrote. In the older form the first word ends in
    /// `/cozydev-hook` and `rest` is everything after it. In the new form the command is exactly one of the three
    /// lines `hookCommand` and `statusLineCommand` write, for a helper ending in `/cozydev-hook`, and `rest` is
    /// everything after the second helper word. Nil for anything else, also a line that begins like the new form and
    /// goes on differently.
    static func ours(_ command: String) -> (helper: String, rest: Substring)? {
        if let new = newForm(command) { return (new.helper, new.rest) }
        var rest = command[...]
        guard let first = nextWord(&rest), first.hasSuffix("/cozydev-hook") else { return nil }
        return (first, rest)
    }

    private enum NewKind { case hook, statusLine(previous: String?) }

    /// A command in the new form: `test -x H && exec H` followed by exactly ` ; true`, ` statusline ; true` or
    /// ` statusline -- P ; exec /bin/sh -c P` with the two `P` the same, every `H` and `P` one word as `shellQuoted`
    /// writes it. Nil for anything else.
    /// Read by Unicode scalars, not characters, so that a `'` followed by a combining mark is still a quote.
    private static func newForm(_ command: String) -> (helper: String, rest: Substring, kind: NewKind)? {
        typealias Scalars = Substring.UnicodeScalarView
        func take(_ s: inout Scalars, _ literal: String) -> Bool {
            guard s.starts(with: literal.unicodeScalars) else { return false }
            s = s.dropFirst(literal.unicodeScalars.count)
            return true
        }
        var s = command[...].unicodeScalars
        guard take(&s, "test -x "), let helper = quotedWord(&s), helper.hasSuffix("/cozydev-hook"),
              take(&s, " && exec " + shellQuoted(helper)) else { return nil }
        let rest = Substring(s)
        if s.elementsEqual(" ; true".unicodeScalars) { return (helper, rest, .hook) }
        if s.elementsEqual(" statusline ; true".unicodeScalars) { return (helper, rest, .statusLine(previous: nil)) }
        guard take(&s, " statusline -- "), let previous = quotedWord(&s),
              s.elementsEqual((" ; exec /bin/sh -c " + shellQuoted(previous)).unicodeScalars) else { return nil }
        return (helper, rest, .statusLine(previous: previous))
    }

    /// Takes one word off the front of `s` written exactly as `shellQuoted` writes it, `'…'` with each `'` inside
    /// as `'\''`, and returns it unquoted; nil, with `s` as it was, when the front is not such a word.
    private static func quotedWord(_ s: inout Substring.UnicodeScalarView) -> String? {
        var t = s
        var word = String.UnicodeScalarView()
        guard t.first == "'" else { return nil }
        while true {
            guard t.popFirst() == "'", let close = t.firstIndex(of: "'") else { return nil }
            word.append(contentsOf: t[..<close])
            t = t[t.index(after: close)...]
            guard t.starts(with: "\\''".unicodeScalars) else { break }
            word.append("'")
            t = t.dropFirst(2)
        }
        s = t
        return String(word)
    }

    /// Takes one word off the front of `chars` and returns it unquoted, reading single quotes, double quotes and
    /// backslashes as `sh` does, so `''\''x'` is the one word `'x`. Nil when only blanks are left.
    static func nextWord(_ chars: inout Substring) -> String? {
        func isBlank(_ c: Character) -> Bool { c == " " || c == "\t" || c == "\n" }
        chars = chars.drop(while: isBlank)
        guard !chars.isEmpty else { return nil }
        var word = [Character]()
        while let c = chars.first, !isBlank(c) {
            chars.removeFirst()
            switch c {
            case "'":
                while let d = chars.popFirst(), d != "'" { word.append(d) }
            case "\"":
                while let d = chars.popFirst(), d != "\"" {
                    if d == "\\", let n = chars.first, "\"\\$`".contains(n) { word.append(n); chars.removeFirst() }
                    else { word.append(d) }
                }
            case "\\":
                if let n = chars.popFirst() { word.append(n) }
            default: word.append(c)
            }
        }
        return String(word)
    }
}
