import Foundation

/// Where the app stands, as far as updating it is concerned.
public enum AppPlace {
    /// macOS runs a downloaded app from a randomised read-only path under a
    /// folder named `AppTranslocation`; there it cannot replace itself.
    public static func isTranslocated(_ bundlePath: String) -> Bool {
        bundlePath.split(separator: "/").contains("AppTranslocation")
    }

    public static func updatable(bundlePath: String, volumeIsReadOnly: Bool) -> Bool {
        !isTranslocated(bundlePath) && !volumeIsReadOnly
    }
}

/// The quit question's text.
public enum QuitQuestion {
    /// What the quit is for: the person's own, Sparkle's relaunch, or the move to Applications.
    public enum Reason: Sendable { case quit, update, move }

    public static func message(for reason: Reason) -> String {
        switch reason {
        case .quit, .update: return String(localized: "Quit cozydev?")
        case .move: return String(localized: "Move cozydev to Applications?")
        }
    }

    public static func informative(for reason: Reason) -> String {
        let running = String(localized: "A program is still running in a terminal and would be ended.")
        switch reason {
        case .quit: return running
        case .update: return String(localized: "cozydev restarts to finish the update.") + " " + running
        case .move: return String(localized: "cozydev moves to Applications and opens again.") + " " + running
        }
    }
}

public extension AppPlace {
    /// The bundle lies directly in `/Applications` or in `<home>/Applications`.
    static func inApplications(_ bundlePath: String, home: URL) -> Bool {
        let parent = (bundlePath as NSString).deletingLastPathComponent
        return parent == "/Applications" || parent == home.path + "/Applications"
    }
}
