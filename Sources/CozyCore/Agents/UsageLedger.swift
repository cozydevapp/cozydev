import Foundation

/// The plan's usage windows of each agent as they were last reported, kept in memory only (call 4): after a restart
/// they are unknown until an agent reports again. A window an agent stops reporting keeps its last reading.
///
/// Each window keeps a short history of its readings, so that the reset of a session that rests against the limit is
/// the one that stood when the limit was met (A17): a later reading, after the window has started again, does not
/// move it.
public struct UsageLedger: Equatable, Sendable {
    public struct Reading: Equatable, Sendable {
        public var window: UsageWindow
        public var readAt: Date

        public init(window: UsageWindow, readAt: Date) {
            self.window = window
            self.readAt = readAt
        }
    }

    /// One reading and those after it that said the same, from when it was first read to when it was read last.
    struct Run: Equatable, Sendable {
        var window: UsageWindow
        var since: Date
        var last: Date
    }

    enum Span: Hashable, Sendable { case five, week }

    struct Key: Hashable, Sendable {
        var kind: AgentKind
        var span: Span
    }

    /// The most runs a window keeps. A full window that is read again and again is one run, so this holds well
    /// past a day of an agent's readings changing by a percent at a time.
    static let longestHistory = 64

    private var runs: [Key: [Run]] = [:]

    public init() {}

    /// The windows an agent reported at `date`; a window not in `windows` keeps its last reading. A reading stamped
    /// before the last one is taken as of the last one's time, so the history stays in order.
    public mutating func read(_ windows: UsageWindows, of kind: AgentKind, at date: Date) {
        for (span, window) in [(Span.five, windows.five), (.week, windows.week)] {
            guard let window else { continue }
            let key = Key(kind: kind, span: span)
            var history = runs[key] ?? []
            let at = max(date, history.last?.last ?? date)
            if history.last?.window == window {
                history[history.count - 1].last = at
            } else {
                history.append(Run(window: window, since: at, last: at))
                if history.count > Self.longestHistory { history.removeFirst(history.count - Self.longestHistory) }
            }
            runs[key] = history
        }
    }

    public func five(_ kind: AgentKind) -> Reading? { latest(Key(kind: kind, span: .five)) }

    public func week(_ kind: AgentKind) -> Reading? { latest(Key(kind: kind, span: .week)) }

    private func latest(_ key: Key) -> Reading? {
        runs[key]?.last.map { Reading(window: $0.window, readAt: $0.last) }
    }

    /// When the limit a session of `kind` has rested against since `limitedSince` lets go: the reset of a window that
    /// stood full then, the later when both did, and only one after `limitedSince`; nil when none did (A17, call 12).
    /// A window stood full when the reading in force at `limitedSince` was full, or, when that one was not, the first
    /// reading after it was, since the limit may be learnt before the reading that shows it (Codex's rollout is read
    /// after the turn failed). Readings after that one do not move it.
    public func reset(for kind: AgentKind, limitedSince: Date) -> Date? {
        [Span.five, .week].compactMap { span -> Date? in
            guard let history = runs[Key(kind: kind, span: span)] else { return nil }
            let standing = history.last { $0.since <= limitedSince }
            let next = history.first { $0.since > limitedSince }
            guard let full = [standing, next].compactMap({ $0 }).first(where: { $0.window.used >= 100 }),
                let reset = full.window.resetsAt, reset > limitedSince
            else { return nil }
            return reset
        }.max()
    }
}
