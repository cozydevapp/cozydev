import Foundation

/// The moment COZYDEV_SCENE_DATE or COZYDEV_SCENE_HOUR pins the scene's clock at. The date is parsed when the pin is
/// made; the hour means today at that hour, at each ask. Under the developer's switch a pinned date may run at a
/// lapse, COZYDEV_SCENE_LAPSE, from the moment the pin was made.
public struct SceneClockPin: Sendable, Equatable {
    /// COZYDEV_SCENE_DATE as ISO 8601; nil when absent or invalid.
    public let date: Date?
    /// COZYDEV_SCENE_HOUR within 0...24; nil otherwise.
    public let hour: Double?
    /// COZYDEV_SCENE_LAPSE, the world's seconds a wall second from the pinned date, 1 to 86 400 (R18). It is read only
    /// with the developer's switch (`COZYDEV_DEV=1`) and a pinned date, so the release app never runs one; 1 otherwise.
    public let lapse: Double

    /// The lapses the pin takes: from none to a day a second.
    public static let lapses: ClosedRange<Double> = 1...86400

    public init(environment: [String: String]) {
        date = environment["COZYDEV_SCENE_DATE"].flatMap { ISO8601DateFormatter().date(from: $0) }
        hour = environment["COZYDEV_SCENE_HOUR"].flatMap(Double.init).flatMap { (0...24).contains($0) ? $0 : nil }
        let given = environment["COZYDEV_SCENE_LAPSE"].flatMap(Double.init).flatMap { Self.lapses.contains($0) ? $0 : nil }
        lapse = DeveloperSwitch.isOn(environment: environment) && date != nil ? given ?? 1 : 1
    }

    /// The date when one is pinned; else today, as `calendar` reckons it at `now`, at the pinned hour; else nil.
    public func moment(now: Date, calendar: Calendar) -> Date? {
        if let date { return date }
        guard let hour else { return nil }
        return calendar.startOfDay(for: now).addingTimeInterval(hour * 3600)
    }

    /// `moment(now:calendar:)`, a pinned date run on by `lapse` times the wall seconds since `made`, the moment the
    /// pin was made. Without a lapse the pinned date stands still, as it always has.
    public func moment(now: Date, calendar: Calendar, since made: Date) -> Date? {
        guard let date, lapse != 1 else { return moment(now: now, calendar: calendar) }
        return date.addingTimeInterval(now.timeIntervalSince(made) * lapse)
    }
}
