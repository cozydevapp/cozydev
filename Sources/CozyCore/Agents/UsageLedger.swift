import Foundation

/// The plan's usage windows of each agent as they were last reported, kept in memory only (call 4): after a restart
/// they are unknown until an agent reports again. A window an agent stops reporting keeps its last reading. The
/// reset of a session's limit is taken from here once, when the limit is met, and kept on the session (A17).
public struct UsageLedger: Equatable, Sendable {
    public struct Reading: Equatable, Sendable {
        public var window: UsageWindow
        public var readAt: Date

        public init(window: UsageWindow, readAt: Date) {
            self.window = window
            self.readAt = readAt
        }
    }

    private var fives: [AgentKind: Reading] = [:]
    private var weeks: [AgentKind: Reading] = [:]

    public init() {}

    /// The windows an agent reported at `date`; a window not in `windows` keeps its last reading, and so does one
    /// read later than `date`: the windows are the account's, every session of the kind reports them, and the
    /// sessions' lines come side by side, so the newest reading stands whichever is heard last.
    public mutating func read(_ windows: UsageWindows, of kind: AgentKind, at date: Date) {
        if let five = windows.five, date >= fives[kind]?.readAt ?? .distantPast { fives[kind] = Reading(window: five, readAt: date) }
        if let week = windows.week, date >= weeks[kind]?.readAt ?? .distantPast { weeks[kind] = Reading(window: week, readAt: date) }
    }

    public func five(_ kind: AgentKind) -> Reading? { fives[kind] }

    public func week(_ kind: AgentKind) -> Reading? { weeks[kind] }

    /// When a limit of `kind` met at `limitedSince` lets go, as the windows stand now: the reset of a full window,
    /// the later when both are, and only one after `limitedSince`; nil when none is (call 12, A17).
    public func reset(for kind: AgentKind, limitedSince: Date) -> Date? {
        [fives[kind], weeks[kind]].compactMap { reading -> Date? in
            guard let window = reading?.window, window.used >= 100, let reset = window.resetsAt, reset > limitedSince
            else { return nil }
            return reset
        }.max()
    }
}
