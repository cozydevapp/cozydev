import Foundation

/// The moment COZYDEV_SCENE_DATE or COZYDEV_SCENE_HOUR pins the scene's clock at. The date is parsed when the pin is
/// made; the hour means today at that hour, at each ask.
public struct SceneClockPin: Sendable, Equatable {
    /// COZYDEV_SCENE_DATE as ISO 8601; nil when absent or invalid.
    public let date: Date?
    /// COZYDEV_SCENE_HOUR within 0...24; nil otherwise.
    public let hour: Double?

    public init(environment: [String: String]) {
        date = environment["COZYDEV_SCENE_DATE"].flatMap { ISO8601DateFormatter().date(from: $0) }
        hour = environment["COZYDEV_SCENE_HOUR"].flatMap(Double.init).flatMap { (0...24).contains($0) ? $0 : nil }
    }

    /// The date when one is pinned; else today, as `calendar` reckons it at `now`, at the pinned hour; else nil.
    public func moment(now: Date, calendar: Calendar) -> Date? {
        if let date { return date }
        guard let hour else { return nil }
        return calendar.startOfDay(for: now).addingTimeInterval(hour * 3600)
    }
}
