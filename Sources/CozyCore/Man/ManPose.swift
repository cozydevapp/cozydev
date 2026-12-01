import Foundation

/// The man's poses. They are cozydev's: a theme names them in its routine, tracks and scripts but
/// cannot add one, so a scene file that names any other is refused.
public enum ManPose: String, CaseIterable, Sendable, Codable {
    case stand, walk, run, turn, look, gaze, point, wave, light, lantern, fish, cast, bite, land, grill, paddle, surf,
        brace, slip, tumble, blown, flail, climb, roll, lie, sleep, sit, pack, yawn, conjure, pour, cup, sip, carry, hurry, ski, skiCarry, hold, lead,
        skiBack, ladder, ladderCarry

    /// Whether this pose in this frame has the pot in his hand: the pour's second and third frame. The scene's
    /// `pouring` and the studio's both ask this, so they cannot drift apart.
    public func holdsThePot(frame: Int) -> Bool { self == .pour && (1...2).contains(frame) }

    /// Whether this pose in this frame shows the mug of the tea at a railing: leaning with it, sipping from it,
    /// carrying it, running with it, and the pour from the frame he lifts it in. The scene's `mug` asks this.
    public func showsTheMug(frame: Int) -> Bool {
        switch self {
        case .cup, .sip, .carry, .hurry: true
        case .pour: (1...3).contains(frame)
        default: false
        }
    }

    /// Whether this pose in this frame is one of the tea's own with the mug, which take it up: the pour from the frame
    /// he lifts it in, leaning with it and sipping from it.
    public func isTheTeasOwnWithTheMug(frame: Int) -> Bool { showsTheMug(frame: frame) && self != .carry && self != .hurry }

    /// The poses he carries the mug through, shown as `carry` or `hurry`; a way off a tea rail's floor may have only
    /// these. The director and the reader both ask this, so they cannot drift apart.
    public static let carriesTheMug: Set<ManPose> = [.walk, .turn, .stand, .run]
}
