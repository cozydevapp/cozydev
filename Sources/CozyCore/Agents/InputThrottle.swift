import Foundation

/// Lets a user's input through at most once an `interval`, without losing
/// any: an input that comes too soon is held and let through when the
/// interval has run out (trailing edge). Times are seconds on any steady
/// clock. The owner keeps one one-shot timer for a `wait`.
public struct InputThrottle: Equatable, Sendable {
    public enum Decision: Equatable, Sendable {
        /// Report the input now.
        case fire
        /// Hold it and call `expire(at:)` at this time.
        case wait(until: TimeInterval)
        /// One is already held; this input is covered by it.
        case covered
    }

    public let interval: TimeInterval
    private var lastFire: TimeInterval?
    private var pendingAt: TimeInterval?

    public init(interval: TimeInterval = 1) { self.interval = interval }

    public var hasPending: Bool { pendingAt != nil }

    public mutating func input(at time: TimeInterval) -> Decision {
        if pendingAt != nil { return .covered }
        if let lastFire, time - lastFire < interval {
            let due = lastFire + interval
            pendingAt = due
            return .wait(until: due)
        }
        lastFire = time
        return .fire
    }

    /// The held input's time has come: true when it is to be reported.
    public mutating func expire(at time: TimeInterval) -> Bool {
        guard let due = pendingAt, time >= due else { return false }
        pendingAt = nil
        lastFire = due
        return true
    }

    /// Drops what is held, as when the view goes away.
    public mutating func cancel() { pendingAt = nil }
}
