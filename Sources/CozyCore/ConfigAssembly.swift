import Foundation

/// What to load, and in which order, to build cozydev's terminal config.
public struct ConfigPlan: Equatable {
    /// Ghostty-syntax text, loaded first.
    public var defaults: String
    /// A Ghostty theme's text: cozydev's colours. It is named by a `theme` line right after `defaults`, and Ghostty
    /// lays a theme under every other line, so the person's `palette`, `background` and `foreground` lines win one by
    /// one and the person's own `theme` replaces it whole. Empty names no theme.
    public var look: String
    /// Ghostty-syntax text from the settings window, loaded after
    /// `defaults` and before the user's file, so whatever the file says wins.
    public var window: String
    /// The user's config file, or nil when it does not exist.
    public var userFile: URL?
    /// The window's `font-family` line, loaded after the includes and just
    /// before `locked`: Ghostty appends to the list, so what comes first is
    /// the person's family and the window's is only the fallback.
    public var windowFamily: String
    /// Ghostty-syntax text, loaded last, after every include.
    public var locked: String

    public init(
        defaults: String, look: String = "", window: String = "", userFile: URL?, windowFamily: String = "", locked: String
    ) {
        self.defaults = defaults
        self.look = look
        self.window = window
        self.userFile = userFile
        self.windowFamily = windowFamily
        self.locked = locked
    }
}

public enum CozyConfig {
    /// Text-layer defaults the user may change. The colours are not among them: they live in the plan's `look`.
    public static let defaults: KeyValuePairs<String, String> = [
        "faint-opacity": "1",
        "cursor-style-blink": "false",
        "font-size": "13",
        "window-padding-x": "18",
        "window-padding-y": "14",
        "quit-after-last-window-closed": "false",
        // Ghostty's own default, kept on purpose: asking would be a question at every yank in vim or tmux. `ask` in
        // the user's file, which is loaded after these defaults, brings the write sheet.
        "clipboard-write": "allow",
    ]

    /// Keys the user cannot change: the scene shows through the text layer
    /// only while these hold. `glyph-rim-alpha` is set at runtime, never in
    /// a file.
    public static let locked: KeyValuePairs<String, String> = [
        "background-opacity": "0",
        "background-opacity-cells-alpha": "0.45",
        "background-opacity-cells-luminance-limit": "0.25",
        // Radius in points, chosen by eye: two pixels on a 2x screen, one on a 1x screen.
        "glyph-rim-radius": "1",
        // An empty value clears Ghostty's list.
        "custom-shader": "",
        "background-image": "",
    ]

    /// `$XDG_CONFIG_HOME/cozydev/config`, or `~/.config/cozydev/config` when
    /// the variable is unset or empty.
    public static func userConfigURL(environment: [String: String], home: URL) -> URL {
        let base: URL
        if let xdg = environment["XDG_CONFIG_HOME"], !xdg.isEmpty {
            base = URL(fileURLWithPath: xdg)
        } else {
            base = home.appendingPathComponent(".config")
        }
        return base.appendingPathComponent("cozydev").appendingPathComponent("config")
    }

    public static func plan(
        environment: [String: String],
        home: URL,
        fileExists: (URL) -> Bool
    ) -> ConfigPlan {
        let user = userConfigURL(environment: environment, home: home)
        return ConfigPlan(
            defaults: text(defaults),
            look: LookPalette(.cozydev).themeText,
            userFile: fileExists(user) ? user : nil,
            locked: text(locked)
        )
    }

    private static func text(_ pairs: KeyValuePairs<String, String>) -> String {
        pairs.map { "\($0.key) = \($0.value)\n" }.joined()
    }
}
