import Foundation

/// When a tab's progress bar goes away on its own.
///
/// A program reports progress (OSC 9;4) and is meant to clear it when done,
/// but one that is killed or crashes never does. So, as in Ghostty's own
/// app, a report lasts 15 seconds unless another one comes, and every new
/// report starts the 15 seconds again.
public struct ProgressTimeout<ID: Hashable> {
    public static var lifetime: TimeInterval { 15 }

    private var lastReport: [ID: Date] = [:]

    public init() {}

    /// The tab reported progress at `date`.
    public mutating func reported(_ id: ID, at date: Date) {
        lastReport[id] = date
    }

    /// The tab's progress is gone: the program cleared it, the program
    /// ended, or the tab closed.
    public mutating func cleared(_ id: ID) {
        lastReport[id] = nil
    }

    /// Whether the tab's last report is at least `lifetime` old at `now`.
    /// A tab without a report has nothing to expire.
    public func isExpired(_ id: ID, at now: Date) -> Bool {
        guard let last = lastReport[id] else { return false }
        return now.timeIntervalSince(last) >= Self.lifetime
    }

    /// Takes out and returns the tabs whose reports have expired at `now`.
    public mutating func expire(at now: Date) -> [ID] {
        let expired = lastReport.keys.filter { isExpired($0, at: now) }
        for id in expired { lastReport[id] = nil }
        return expired
    }

    /// When the next report runs out, or nil when no tab has one.
    public var nextExpiry: Date? {
        lastReport.values.min()?.addingTimeInterval(Self.lifetime)
    }
}
