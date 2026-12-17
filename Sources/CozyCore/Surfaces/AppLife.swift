/// How cozydev lives beside the scene's places outside the terminal: how a launch begins, whether the Dock icon
/// shows, and whether closing the last terminal window quits.
public enum AppLife {
    public struct Start: Equatable, Sendable {
        /// The menu bar's icon is made.
        public var statusItem: Bool
        /// A terminal window is opened when the session brings none back.
        public var opensTerminal: Bool

        public init(statusItem: Bool, opensTerminal: Bool) {
            self.statusItem = statusItem
            self.opensTerminal = opensTerminal
        }
    }

    /// How a launch begins: with the icon when surfaces are offered, and with no terminal window when it ended with
    /// a place chosen and none open, under a glyph theme.
    public static func start(offered: Bool, choice: SurfaceChoice, savedWindows: Int, glyphs: Bool) -> Start {
        // Only a place that shows stands in for the terminal window: under one of the man's themes it shows nothing.
        let placeShows = offered && choice.shown(glyphs: glyphs) != .off
        return Start(statusItem: offered, opensTerminal: savedWindows > 0 || !placeShows)
    }

    /// Whether the Dock icon shows: always, unless the switch is clean (P1) and no ordinary window is open.
    public static func dockIcon(ordinaryWindows: Int, switchIsClean: Bool) -> Bool {
        !switchIsClean || ordinaryWindows > 0
    }

    /// Whether closing the last terminal window quits: Ghostty's setting, and no place chosen.
    public static func quitsAfterLastWindow(setting: Bool, placeChosen: Bool) -> Bool {
        setting && !placeChosen
    }
}
