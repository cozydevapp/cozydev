import Foundation

/// How much of itself one light shows, 0...1, as its condition comes and goes.
///
/// The presence moves at an even pace over the fade; what is drawn is `eased`, a smoothstep of it, so a light
/// starts and ends its turn softly. The steepest the easing goes is 1.5 times the pace, in the middle.
public struct LightFade: Equatable, Sendable {
    public private(set) var presence: Double

    /// The longest step the scene's seconds can take and still be a step: past it they jumped (a restart, a run
    /// started mid-night), and the light is at once where its condition says.
    public static let longestStep: Double = 60

    /// Settled: 1 when its condition holds, 0 when not.
    public init(holds: Bool) {
        presence = holds ? 1 : 0
    }

    /// Moves toward where `holds` says by elapsed / fade; all the way when fade is 0, and when elapsed is negative,
    /// not finite, or more than 60 s (the scene's seconds jumped). An elapsed of 0 changes nothing, unless the fade is
    /// 0, when the light is where its condition says whatever the elapsed.
    public mutating func step(holds: Bool, elapsed: Double, fade: Double) {
        let target: Double = holds ? 1 : 0
        guard fade.isFinite, fade > 0 else {
            presence = target
            return
        }
        guard elapsed != 0 else { return }
        guard elapsed.isFinite, elapsed > 0, elapsed <= Self.longestStep else {
            presence = target
            return
        }
        let move = elapsed / fade
        presence = holds ? min(presence + move, 1) : max(presence - move, 0)
    }

    /// presence² × (3 − 2 × presence).
    public var eased: Double { presence * presence * (3 - 2 * presence) }
}
