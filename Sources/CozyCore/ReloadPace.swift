import Foundation

/// How often a control that is dragged reloads the config: at once when nothing has fired for `least` seconds, else
/// `least` after the last one fired. An ask while a reload waits to fire is folded into it, and the reload reads the
/// values as they are when it fires, so a drag ends on its last value.
public struct ReloadPace {
    private let least: TimeInterval
    private var lastFired: Date?
    private var waiting = false

    public init(least: TimeInterval) { self.least = least }

    /// The moment to reload, or nil when a reload already waits to fire.
    public mutating func ask(at now: Date) -> Date? {
        guard !waiting else { return nil }
        waiting = true
        guard let lastFired else { return now }
        return max(now, lastFired.addingTimeInterval(least))
    }

    /// The reload asked for has run.
    public mutating func fired(at now: Date) {
        lastFired = now
        waiting = false
    }
}
