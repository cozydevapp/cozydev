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
    public static func read(_ lines: Data, into found: inout Found) {
        for line in lines.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: true) {
            guard let json = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                json["type"] as? String == "event_msg",
                let payload = json["payload"] as? [String: Any], payload["type"] as? String == "token_count",
                let reading = tokenCount(payload)
            else { continue }
            if !reading.usage.isEmpty { found.usage = reading.usage }
            if let percent = reading.percent { found.percent = percent }
            found.limited = reading.limited
        }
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
