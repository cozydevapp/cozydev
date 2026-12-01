import Foundation

/// What a launch does about the place, once the scene is up.
public enum PlaceAsk {
    public enum Permission: Equatable, Sendable { case notAsked, allowed, denied }
    public enum Step: Equatable, Sendable { case ask, locate, forget, nothing }

    /// What a launch does about the place, a few seconds after its first frame. `asks` is `FirstStart.asks`.
    public static func step(permission: Permission, city: Bool, hasLocated: Bool, asks: Bool) -> Step {
        guard asks else { return .nothing }
        // A permission taken back takes the place it gave with it, a city in the window or not: the city may go later.
        if permission == .denied { return hasLocated ? .forget : .nothing }
        guard !city else { return .nothing }
        switch permission {
        case .notAsked: return .ask
        case .allowed: return .locate
        case .denied: return .nothing
        }
    }

    /// The Mac's authorization status as `CLAuthorizationStatus`'s raw value gives it: 0 not determined, 1 restricted,
    /// 2 denied, 3 always, 4 when in use. Anything else is taken as a no.
    public static func permission(rawStatus: Int32) -> Permission {
        switch rawStatus {
        case 0: return .notAsked
        case 3, 4: return .allowed
        default: return .denied
        }
    }

    /// Seconds after the first frame, so that a greeting has played.
    public static let delay: TimeInterval = 5
}
