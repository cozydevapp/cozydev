/// Variables a terminal must not inherit from whatever started cozydev.
/// Launched from inside another terminal or an agent session (`open` passes
/// the caller's environment on), cozydev would hand that session's markers to
/// every shell in it. A new Claude Code there would think it is a child
/// session. Launched from the Dock, none of these exist.
public enum ParentSession {
    private static let prefixes = [
        "CLAUDE_", "GHOSTTY_", "ITERM_", "KITTY_", "WEZTERM_", "VSCODE_",
    ]
    private static let names: Set<String> = [
        "CLAUDECODE", "AI_AGENT", "TERM_SESSION_ID", "TMUX", "TMUX_PANE", "STY",
        "TERM_PROGRAM", "TERM_PROGRAM_VERSION", "TERM", "COLORTERM",
    ]

    /// The names to unset. `GHOSTTY_RESOURCES_DIR` is kept: cozydev sets it
    /// itself right after. `GIT_EDITOR` goes only when it is exactly `true`,
    /// Claude Code's marker; an editor the user chose stays.
    public static func namesToRemove(from environment: [String: String]) -> [String] {
        environment.compactMap { name, value in
            if name == "GHOSTTY_RESOURCES_DIR" { return nil }
            if name == "GIT_EDITOR" { return value == "true" ? name : nil }
            if names.contains(name) { return name }
            return prefixes.contains(where: name.hasPrefix) ? name : nil
        }.sorted()
    }

    public static func scrubbed(_ environment: [String: String]) -> [String: String] {
        let gone = Set(namesToRemove(from: environment))
        return environment.filter { !gone.contains($0.key) }
    }
}
