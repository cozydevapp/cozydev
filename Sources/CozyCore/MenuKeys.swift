/// A key a menu item can show: the key's character and the modifiers held with it.
public struct MenuKey: Equatable, Sendable {
    /// What `NSMenuItem.keyEquivalent` takes: one lowercase character, or a function key's private-use scalar.
    public var key: String
    public var command: Bool
    public var shift: Bool
    public var option: Bool
    public var control: Bool

    public init(key: String, command: Bool, shift: Bool, option: Bool, control: Bool) {
        self.key = key
        self.command = command
        self.shift = shift
        self.option = option
        self.control = control
    }
}

/// The menu items whose key follows the person's Ghostty config, each with the Ghostty action it shows the key of.
/// Copy, Paste, Select All and Find… are not here: Ghostty's reverse map leaves out performable bindings (⌘C and ⌘V
/// are), and the Edit menu's keys are what a text field takes first.
public enum MenuKeys {
    public static let actions: [(item: String, action: String)] =
        [
            ("Settings…", "open_config"),
            ("New Window", "new_window"),
            ("New Tab", "new_tab"),
            ("Close Tab", "close_surface"),
            ("Close Window", "close_window"),
            ("Show Previous Tab", "previous_tab"),
            ("Show Next Tab", "next_tab"),
        ]
        + (1...8).map { ("Tab \($0)", "goto_tab:\($0)") }
        + [
            ("Last Tab", "last_tab"),
            ("Bigger", "increase_font_size:1"),
            ("Smaller", "decrease_font_size:1"),
            ("Actual Size", "reset_font_size"),
            ("Quit cozydev", "quit"),
        ]
}
