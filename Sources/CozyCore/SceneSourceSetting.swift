import Foundation

/// What the scenes in cozydev's windows follow, one choice for the whole app: each window's own tabs, as before, or
/// every agent on the Mac, in a tab or outside any.
public enum SceneSourceSetting {
    public enum Source: String, Sendable { case tabs, all }

    public static let key = "sceneFollows"

    /// The window's tabs unless the default says "all".
    public static func source(_ defaults: UserDefaults = .standard) -> Source {
        defaults.string(forKey: key) == Source.all.rawValue ? .all : .tabs
    }
}
