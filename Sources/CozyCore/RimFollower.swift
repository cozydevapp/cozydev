import Foundation

/// When the glyph rim follows the scene's day.
///
/// The scene says once a minute how strong the rim should be, but every
/// change of the rim redraws every cell of every terminal, so it is never
/// animated: the wanted value is rounded to a twentieth, and the rim moves
/// only when the rounded value is new and a minute has passed since it last
/// moved. Over a dusk that takes an hour it changes about twenty times.
public struct RimFollower {
    public static let step = 0.05
    public static let minInterval: TimeInterval = 60

    private var last: (value: Double, at: TimeInterval)?

    public init() {}

    /// The rim to set now, rounded to `step`, or nil to leave it: the first
    /// call always sets, later ones only when the rounded value differs and
    /// at least a minute has passed since the last change. `t` is the wall
    /// clock's seconds, or the scene's day's when the developer tools move it;
    /// a minute either way counts, since `at` can move the day back.
    public mutating func update(wanted: Double, at t: TimeInterval) -> Double? {
        // Divided by the whole number of steps in 1, so that 9 steps is
        // exactly 0.45 and not 9 × 0.05.
        let perUnit = (1 / Self.step).rounded()
        let value = (wanted * perUnit).rounded() / perUnit
        if let last {
            guard value != last.value, abs(t - last.at) >= Self.minInterval else { return nil }
        }
        last = (value, t)
        return value
    }

    /// Forgets when the rim last moved, so the next `update` sets what is wanted: a new scene's rim is not held
    /// back by the old one's minute.
    public mutating func restart() { last = nil }
}
