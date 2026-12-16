import Foundation

/// What `claude agents --json` says of Claude Code's sessions. Only the pid, the session's id, `status`, `waitingFor`
/// and `state` are kept from it; the session's name, its folder and everything else in the answer are dropped as
/// it is read.
public enum ClaudeAgentsReading {
    public struct Entry: Equatable, Sendable {
        public var pid: pid_t
        public var session: String
        public var status: String?
        public var waitingFor: String?
        public var state: String?

        public init(pid: pid_t, session: String, status: String? = nil, waitingFor: String? = nil, state: String? = nil) {
            self.pid = pid
            self.session = session
            self.status = status
            self.waitingFor = waitingFor
            self.state = state
        }
    }

    /// The sessions in an answer of `claude agents --json`, nil for an answer of another shape: not JSON, not a
    /// list, or an item that is not an object with a whole pid above 1 and a session's id. Such an answer is no
    /// answer, and nothing is ended by it (A18). A `status`, `waitingFor` or `state` that is not text is read as
    /// missing.
    public static func entries(_ json: Data) -> [Entry]? {
        guard let items = try? JSONSerialization.jsonObject(with: json) as? [Any] else { return nil }
        var entries: [Entry] = []
        for item in items {
            guard let object = item as? [String: Any],
                  let number = object["pid"] as? NSNumber, Self.isWhole(number),
                  let pid = pid_t(exactly: number.int64Value), pid > 1,
                  let session = object["sessionId"] as? String, !session.isEmpty
            else { return nil }
            entries.append(Entry(
                pid: pid, session: session, status: object["status"] as? String,
                waitingFor: object["waitingFor"] as? String, state: object["state"] as? String))
        }
        return entries
    }

    /// A number that is a whole number and not a JSON `true` or `false`, which Foundation also reads as a number.
    private static func isWhole(_ number: NSNumber) -> Bool {
        guard CFGetTypeID(number) != CFBooleanGetTypeID() else { return false }
        return number.doubleValue == Double(number.int64Value)
    }

    /// The session waits on the person: its status is "waiting", or it names what it waits for.
    public static func waits(_ entry: Entry) -> Bool {
        entry.status == "waiting" || !(entry.waitingFor ?? "").isEmpty
    }

    /// The session is at work.
    public static func works(_ entry: Entry) -> Bool { entry.status == "busy" }

    /// Where `claude` may be run from, in order: `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`. Never a path
    /// learnt from a process that sent a line (A9). `~/.local/bin/claude` is a link into Claude Code's versions
    /// folder, whichever layout the installed version has, and is run as the link.
    public static func candidates(home: URL) -> [String] {
        [home.appendingPathComponent(".local/bin/claude").path, "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
    }

    /// Whether what a candidate's `--version` printed says it is Claude Code, as "2.1.349 (Claude Code)" does.
    public static func isClaudeCode(version: String) -> Bool { version.contains("(Claude Code)") }
}

/// When the sessions are read again while one of them asks.
public enum ReadingPace {
    /// A question as old as this is read every `early` seconds.
    static let earlyFor: TimeInterval = 120
    static let early: TimeInterval = 5
    static let late: TimeInterval = 30
    /// After this a question is read no more: its alarm is over, and it ends with the session's next event.
    static let longest: TimeInterval = 30 * 60

    /// When to read next while a session has asked since `since`: every 5 s for 2 min, every 30 s to 30 min, then
    /// never. A read made before the question counts as none.
    public static func next(askingSince since: Date, lastRead: Date?, now: Date) -> Date? {
        let age = now.timeIntervalSince(since)
        guard age < longest else { return nil }
        let base = max(since, lastRead ?? since)
        let moment = base.addingTimeInterval(age < earlyFor ? early : late)
        return moment.timeIntervalSince(since) <= longest ? moment : nil
    }
}
