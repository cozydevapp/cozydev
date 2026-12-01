import Foundation

/// Says when the user is back: fed the Mac's idle seconds as they are sampled.
public struct ReturnWatch {
    /// The longest idle time taken for one: a year. A sample past it is no reading of the Mac's.
    public static let longestIdle: TimeInterval = 366 * 86400

    private let away: TimeInterval
    /// The user's last input as the sample before had it.
    private var lastInput: Date?

    public init(away: TimeInterval = MotionPolicy.awayInFull) {
        self.away = away
    }

    /// True when the user's last input, `now − idleSeconds`, is at least `away` after the last input the sample
    /// before knew of: there was that long between two inputs, whether the Mac was awake, asleep or its lid shut.
    /// The first sample only says where the last input is, and a sample that is not finite, or past
    /// `longestIdle`, is ignored: taken for an input ages ago, it would make the next sample a return.
    public mutating func sample(_ idleSeconds: TimeInterval, at now: Date) -> Bool {
        guard idleSeconds.isFinite, idleSeconds <= Self.longestIdle else { return false }
        let input = now.addingTimeInterval(-max(idleSeconds, 0))
        defer { lastInput = input }
        guard let lastInput else { return false }
        return input.timeIntervalSince(lastInput) >= away
    }
}
