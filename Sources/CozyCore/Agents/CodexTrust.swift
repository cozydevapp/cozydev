import Foundation

/// Codex's approvals of hooks in its `config.toml`: a table `[hooks.state."<file>:<event>:<group>:<hook>"]` a hook,
/// keyed by the hook's place in `hooks.json` (probe P6). When cozydev takes its own group out from before another's,
/// that hook moves up a place, and its approval is moved with it: the table's key changes, and nothing else in the
/// file does. An approval of cozydev's own hook whose place another's hook takes goes, since a key may stand once;
/// one whose place nobody takes stays in Codex, as the switch's line says.
public enum CodexTrust {
    /// The file as a refusal names it.
    static let file = "Codex's config file"

    /// `config` with the approvals of the hooks in `moves` (`CodexHooks.Edit.moves`) moved, for a hooks file Codex
    /// knows by any of `files`. Throws a refusal when a key that must change stands anywhere but as one table's
    /// header, or when the result would hold a key twice: cozydev then changes neither file.
    public static func renaming(_ config: String, files: [String], moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]]) throws -> String {
        let renames = moves.mapValues { $0.compactMapValues { $0 } }.filter { !$0.value.isEmpty }
        guard !renames.isEmpty else { return config }
        let refuse = ClaudeSettingsFile.Refusal("\(file) holds Codex's approvals in a form cozydev does not change; turn the hooks off after removing cozydev's under /hooks in Codex, or edit \(file) by hand")

        let bySnake = Dictionary(moves.map { (snake($0.key), $0.value) }, uniquingKeysWith: { a, _ in a })
        let lines = config.components(separatedBy: "\n")
        let inString = insideStrings(lines)
        // Every table of approvals, by its header's line; a line within a multi-line string is that string's text.
        var keys = [Int: String]()
        for (n, line) in lines.enumerated() where !inString[n] { if let key = header(line) { keys[n] = key } }
        // Every approval must stand as Codex writes it, a header `[hooks.state."…"]` over its own lines: any other
        // form (literal quotes, a dotted key, an inline table, dots among spaces, quoted or escaped parts) could
        // hold a key cozydev would not see move. Each line is read with its spaces and quotes taken out, so every
        // spelling of `hooks.state` is seen, and a header with an escape in it is refused whole.
        var table = ""
        for (n, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let bare = Self.bare(trimmed)
            if !inString[n], trimmed.hasPrefix("[") {
                if keys[n] != nil { table = "approval" }
                else if bare == "[hooks.state]" { table = "hooks.state" }
                else if bare == "[hooks]" { table = "hooks" }
                else if bare.contains("hooks.state") || trimmed.contains("\\u") || trimmed.contains("\\U") { throw refuse }
                else { table = "" }
                continue
            }
            if bare.contains("hooks.state") { throw refuse }
            if inString[n] { continue }
            if table == "hooks", bare.hasPrefix("state") { throw refuse }
            if table == "hooks.state", !trimmed.isEmpty, !trimmed.hasPrefix("#") { throw refuse }
        }
        // A moving key must stand only as one table's header, or a rename would leave its other mention behind.
        for (event, slots) in renames {
            for slot in slots.keys {
                for place in files {
                    let key = quoted("\(place):\(snake(event)):\(slot.group):\(slot.hook)")
                    let mentions = config.components(separatedBy: key).count - 1
                    let headers = keys.values.filter { quoted($0) == key }.count
                    if mentions != headers || headers > 1 { throw refuse }
                }
            }
        }
        // What each header becomes: a new key, or nil when the table goes. A header not named stays.
        var changes = [Int: String?]()
        var vacated = [String: Int]()
        var taken = Set<String>()
        for (n, key) in keys {
            guard let (place, event, slot) = parse(key), files.contains(place), let moved = bySnake[event]?[slot] else { continue }
            if let to = moved {
                let new = "\(place):\(event):\(to.group):\(to.hook)"
                changes[n] = .some(new)
                taken.insert(new)
            } else {
                vacated[key] = n
            }
        }
        guard !changes.isEmpty else { return config }
        // An approval of ours whose place another's hook takes goes, since a key may stand once; only when its table
        // holds nothing but the approval, so that nothing else is lost with it.
        for (key, n) in vacated where taken.contains(key) {
            var k = n + 1
            while k < lines.count, !lines[k].trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                if !isApproval(lines[k]) { throw refuse }
                k += 1
            }
            changes[n] = .some(nil)
        }
        // A key moved onto must stand nowhere but as a header that itself moves or goes.
        for new in taken {
            let mentions = config.components(separatedBy: quoted(new)).count - 1
            let leaving = keys.filter { $0.value == new && changes[$0.key] != nil }.count
            if mentions != leaving || config.contains("'\(new)'") { throw refuse }
        }
        var final = [String]()
        for (n, key) in keys {
            switch changes[n] {
            case .none: final.append(key)
            case .some(.some(let new)): final.append(new)
            case .some(.none): break
            }
        }
        guard Set(final).count == final.count else { throw refuse }

        var out = [String]()
        var dropping = false
        for (n, line) in lines.enumerated() {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("[") { dropping = false }
            if let change = changes[n] {
                guard let new = change else { dropping = true; continue }
                out.append("[hooks.state.\(quoted(new))]")
                continue
            }
            if !dropping { out.append(line) }
        }
        return out.joined(separator: "\n")
    }

    /// The line with its spaces and quotes taken out: `[hooks . "state"]` reads as `[hooks.state]`.
    static func bare(_ line: String) -> String {
        String(line.filter { !$0.isWhitespace && $0 != "\"" && $0 != "'" })
    }

    /// For each line, whether it begins within a multi-line string (`"""` or `'''`), whose text is no table. Three
    /// quotes in a comment or within a one-line string open nothing.
    static func insideStrings(_ lines: [String]) -> [Bool] {
        var open: String?
        return lines.map { line in
            let starts = open != nil
            let chars = Array(line)
            var i = 0
            func triple(_ q: Character) -> Bool { i + 2 < chars.count && chars[i] == q && chars[i + 1] == q && chars[i + 2] == q }
            while i < chars.count {
                if let delimiter = open {
                    let q = delimiter.first!
                    if q == "\"", chars[i] == "\\" { i += 2; continue }
                    if triple(q) { open = nil; i += 3 } else { i += 1 }
                    continue
                }
                let c = chars[i]
                if c == "#" { break }
                if c == "\"" || c == "'" {
                    if triple(c) { open = String(repeating: c, count: 3); i += 3; continue }
                    // A one-line string to its closing quote; a basic one takes escapes.
                    i += 1
                    while i < chars.count, chars[i] != c {
                        i += (c == "\"" && chars[i] == "\\") ? 2 : 1
                    }
                    i += 1
                    continue
                }
                i += 1
            }
            return starts
        }
    }

    /// A line of an approval's table as Codex writes it: blank, or `trusted_hash = "…"`.
    static func isApproval(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return true }
        let prefix = "trusted_hash = \""
        guard trimmed.hasPrefix(prefix), trimmed.hasSuffix("\""), trimmed.count > prefix.count else { return false }
        let value = trimmed.dropFirst(prefix.count).dropLast()
        return !value.contains("\"") && !value.contains("\\")
    }

    /// The key of a line that is exactly a header `[hooks.state."…"]`, as Codex writes it, unquoted; else nil.
    static func header(_ line: String) -> String? {
        let prefix = "[hooks.state.\"", suffix = "\"]"
        guard line.hasPrefix(prefix), line.hasSuffix(suffix), line.count >= prefix.count + suffix.count else { return nil }
        let body = line.dropFirst(prefix.count).dropLast(suffix.count)
        var key = ""
        var escaped = false
        for c in body {
            if escaped {
                guard c == "\\" || c == "\"" else { return nil }
                key.append(c)
                escaped = false
            } else if c == "\\" {
                escaped = true
            } else if c == "\"" {
                return nil
            } else {
                key.append(c)
            }
        }
        return escaped ? nil : key
    }

    /// The key as a TOML basic string, with its quotes.
    static func quoted(_ key: String) -> String {
        "\"" + key.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    /// `<file>:<event>:<group>:<hook>`, read from the right since the file may hold `:`, with the event as the key
    /// spells it (`pre_tool_use`).
    static func parse(_ key: String) -> (file: String, event: String, slot: CodexHooks.Slot)? {
        let parts = key.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 4, let g = Int(parts[parts.count - 2]), let h = Int(parts[parts.count - 1]) else { return nil }
        let file = parts[..<(parts.count - 3)].joined(separator: ":")
        return (file, String(parts[parts.count - 3]), CodexHooks.Slot(group: g, hook: h))
    }

    /// `PreToolUse` as Codex's keys spell it, `pre_tool_use`.
    static func snake(_ event: String) -> String {
        var out = ""
        for c in event {
            if c.isUppercase, !out.isEmpty { out.append("_") }
            out.append(contentsOf: c.lowercased())
        }
        return out
    }
}
