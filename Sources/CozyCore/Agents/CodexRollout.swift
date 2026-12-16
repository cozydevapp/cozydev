import Foundation

/// What cozydev reads of a Codex session's rollout (`~/.codex/sessions/YYYY/MM/DD/rollout-<time>-<session>.jsonl`),
/// whose format is not documented and is read only as an addition to the hooks: of its `token_count` lines the usage
/// windows, the context's fill and whether the usage limit is met, all numbers and a flag. Nothing else of a line is
/// kept, no text, no path and no project. No plan is read from it: Codex 0.178 offers no `update_plan` in a session
/// (P9, A2), so the plan has no source here. The shapes are those codex-cli 0.178.0 wrote (`Fixtures/codex-rollout.jsonl`).
public enum CodexRollout {
    public struct Found: Equatable, Sendable {
        /// The windows of the latest `token_count` line that held them.
        public var usage = UsageWindows()
        /// The stamp of the line `usage` came from, nil when it had none: the reading is as old as that line.
        public var usageAt: Date?
        /// The context's fill, a whole percent in 1...100, from the latest line that said it.
        public var percent: Int?
        /// The latest `token_count` line said the usage limit was met (`rate_limit_reached_type` set, A7).
        public var limited = false

        public init(usage: UsageWindows = UsageWindows(), percent: Int? = nil, limited: Bool = false) {
            self.usage = usage
            self.percent = percent
            self.limited = limited
        }

        /// Whether a `token_count` line was read at all.
        public var isEmpty: Bool { usage.isEmpty && percent == nil && !limited }
    }

    /// The session's rollout: among the files named `rollout-…-<session>.jsonl` in the day folders of `date` and the
    /// day before, as the local calendar names them, the newest by its name, whose time sorts as text. `names` gives
    /// the file names in a folder, none when it cannot be read.
    public static func file(for session: String, in sessions: URL, at date: Date, names: (URL) -> [String]) -> URL? {
        let calendar = Calendar(identifier: .gregorian)
        var days = [date]
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: date) { days.append(yesterday) }
        let suffix = "-\(session).jsonl"
        var best: (name: String, url: URL)?
        for day in days {
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            guard let year = parts.year, let month = parts.month, let dayOfMonth = parts.day else { continue }
            let folder = sessions
                .appendingPathComponent(String(format: "%04d", year), isDirectory: true)
                .appendingPathComponent(String(format: "%02d", month), isDirectory: true)
                .appendingPathComponent(String(format: "%02d", dayOfMonth), isDirectory: true)
            for name in names(folder) where name.hasPrefix("rollout-") && name.hasSuffix(suffix) {
                if best.map({ name > $0.name }) ?? true { best = (name, folder.appendingPathComponent(name)) }
            }
        }
        return best?.url
    }

    /// The `token_count` lines among `lines`, read in order into `found`; a line that is not one, or not as
    /// expected (not JSON, cut short, `rate_limits` missing or of another shape, a window's numbers that are not
    /// numbers), is passed over whole.
    /// The whole lines of a file read from `offset`, and the offset after the last of them.
    public struct Tail: Equatable, Sendable {
        public var lines: Data
        public var offset: UInt64
    }

    /// What is new in a file of `size` bytes last read to `offset`: its whole lines, at most the newest `longest`
    /// bytes of them, read through `bytes(from, count)`. A file that shrank was written anew and is read from its
    /// start. Past the longest read, a line cut at the read's start is passed over; one that starts there is kept,
    /// which is why a byte before it is read. A line still being written waits for its end, and one longer than a
    /// whole read is passed over.
    public static func tail(size: UInt64, offset: UInt64, longest: UInt64, bytes: (UInt64, Int) -> Data?) -> Tail {
        let offset = size < offset ? 0 : offset
        guard size > offset, longest > 0 else { return Tail(lines: Data(), offset: offset) }
        let skips = size - offset > longest
        let start = skips ? size - longest - 1 : offset
        guard let data = bytes(start, Int(size - start)), !data.isEmpty else { return Tail(lines: Data(), offset: offset) }
        let newline = UInt8(ascii: "\n")
        var from = data.startIndex
        if skips {
            // The byte before the read: the line after the first newline from here is the first whole one.
            guard let first = data.firstIndex(of: newline) else { return Tail(lines: Data(), offset: size) }
            from = first + 1
        }
        guard from < data.endIndex, let last = data[from...].lastIndex(of: newline) else {
            // No whole line yet: a line begun after the first newline is still being written, and is read from its
            // start once it ends; with no newline at all the read was inside one line longer than it.
            return Tail(lines: Data(), offset: skips ? start + UInt64(from - data.startIndex) : offset)
        }
        return Tail(lines: Data(data[from...last]), offset: start + UInt64(last - data.startIndex + 1))
    }

    /// One session's place in its rollout, and what its current turn's readings have said so far. Only numbers and a
    /// flag are kept, so the reading a tool's end has read is still there for the turn's end, which may find nothing
    /// new: a limit met on the turn's last request is never taken away from it.
    public struct Follower: Equatable, Sendable {
        public private(set) var offset: UInt64 = 0
        /// The current turn's readings so far, nil before its first.
        public private(set) var kept: Found?
        /// When the current turn began, as the session's latest prompt says: no line stamped before it is taken.
        public private(set) var turnBegan: Date?

        public init() {}

        /// What is new in the file, read for a turn that began at `turnBegan`; a turn other than the last read's
        /// begins with nothing kept. The answer is the turn's readings so far, nil when it has none; `watch` says
        /// nothing new was read, so the file is to be read again at its next change.
        public mutating func read(turnBegan: Date?, size: UInt64, longest: UInt64, bytes: (UInt64, Int) -> Data?)
            -> (answer: Found?, watch: Bool)
        {
            if turnBegan != self.turnBegan {
                self.turnBegan = turnBegan
                kept = nil
            }
            let tail = CodexRollout.tail(size: size, offset: offset, longest: longest, bytes: bytes)
            offset = tail.offset
            var found = kept ?? Found()
            let taken = CodexRollout.read(tail.lines, into: &found, since: turnBegan)
            if taken > 0 { kept = found }
            return (kept, taken == 0)
        }
    }

    /// The `token_count` lines among `lines`, read in order into `found`, and how many were taken. A line stamped
    /// before `since`, or without a stamp when there is a `since`, is not taken; a line that is not a `token_count`,
    /// or not as expected (not JSON, cut short, `rate_limits` missing or of another shape, a window's numbers that
    /// are not numbers), is passed over whole.
    @discardableResult public static func read(_ lines: Data, into found: inout Found, since: Date?) -> Int {
        var taken = 0
        for line in lines.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: true) {
            guard let json = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                json["type"] as? String == "event_msg",
                let payload = json["payload"] as? [String: Any], payload["type"] as? String == "token_count",
                let reading = tokenCount(payload)
            else { continue }
            if let since {
                guard let stamp = (json["timestamp"] as? String).flatMap(Self.stamp), stamp >= since else { continue }
            }
            if !reading.usage.isEmpty {
                found.usage = reading.usage
                found.usageAt = (json["timestamp"] as? String).flatMap(Self.stamp)
            }
            if let percent = reading.percent { found.percent = percent }
            found.limited = reading.limited
            taken += 1
        }
        return taken
    }

    /// The same, with every line's stamp taken.
    public static func read(_ lines: Data, into found: inout Found) {
        read(lines, into: &found, since: nil)
    }

    /// A line's `timestamp`, as Codex writes it: ISO 8601 in UTC, to the millisecond.
    static func stamp(_ text: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
            ?? (try? Date.ISO8601FormatStyle().parse(text))
    }

    /// One `token_count` payload, or nil when its `rate_limits` is not as expected. A window is the one of five hours
    /// or the week's by its `window_minutes` (300 and 10 080, P10); a window of other minutes is not one cozydev
    /// shows. `info` may be null, as when Codex reports only the limits, and then there is no fill.
    static func tokenCount(_ payload: [String: Any]) -> Found? {
        guard let limits = payload["rate_limits"] as? [String: Any] else { return nil }
        var found = Found()
        for key in ["primary", "secondary"] {
            guard let value = limits[key], !(value is NSNull) else { continue }
            guard let window = value as? [String: Any], let used = StatusLine.number(window["used_percent"]),
                let minutes = StatusLine.number(window["window_minutes"])
            else { return nil }
            var reset: Date?
            if let value = window["resets_at"], !(value is NSNull) {
                guard let seconds = StatusLine.number(value) else { return nil }
                if seconds > 0 { reset = Date(timeIntervalSince1970: seconds.rounded(.down)) }
            }
            let reading = UsageWindow(used: Int(min(max(used.rounded(), 0), 100)), resetsAt: reset)
            switch minutes {
            case 300: found.usage.five = reading
            case 10_080: found.usage.week = reading
            default: continue
            }
        }
        // Null when the limit is not met; any other value says it is.
        if let reached = limits["rate_limit_reached_type"] { found.limited = !(reached is NSNull) }
        if let info = payload["info"] as? [String: Any] {
            guard let last = info["last_token_usage"] as? [String: Any],
                let tokens = StatusLine.number(last["total_tokens"]),
                let window = StatusLine.number(info["model_context_window"]), window > 0
            else { return nil }
            let rounded = (tokens / window * 100).rounded()
            found.percent = rounded < 1 ? nil : Int(min(rounded, 100))
        } else if let info = payload["info"], !(info is NSNull) {
            return nil
        }
        return found
    }
}
