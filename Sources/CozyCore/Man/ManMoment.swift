import Foundation

/// The man's moments: short gestures of a few frames, played once over a pose he stands in, and cozydev's, not a
/// theme's. Their frames are named `moment-<case>` in his sheet (`ManSprites.moment`) and timed by
/// `ManSprites.momentHolds`.
public enum ManMoment: String, CaseIterable, Sendable {
    /// The send gesture: he lifts his cap like a lid and lets the light go at 0.4 s, then looks after the fireflies
    /// and waves.
    case send
    /// The greeting: a dip, a small hop lifting his cap, and down again.
    case greet
    /// After a run: the cap squashed, springing past rest, then still.
    case settle
    /// A breath at rest.
    case breathe

    /// The poses the moment is drawn over, and so may play over: the gesture and the greeting over standing and the
    /// poses where his hands are free near his face (not `gaze`, where they lie on a railing or point up at a star), the cap's settle and the breath only over standing. The settle
    /// after a run also plays at the run's end before whatever pose he arrives in (ruling R11, `Director`).
    public var basePoses: Set<ManPose> {
        switch self {
        case .send, .greet: return [.stand, .look, .point, .wave]
        case .settle, .breathe: return [.stand]
        }
    }
}
