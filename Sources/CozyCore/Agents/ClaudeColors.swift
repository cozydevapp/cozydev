/// The switch that fits Claude Code's colours to cozydev: the theme file written, then `theme` in the settings set to
/// it, and on the way back the theme that stood before put back. The settings are the person's, so what stood before
/// is kept (by the caller, under `claudeThemeBefore`) and comes back only while the theme is still cozydev's.
public enum ClaudeColors {
    public enum Row: Equatable, Sendable { case off, on, refused(String) }

    /// On only when the settings pick cozydev's theme and its file is there: a theme picked in Claude Code's
    /// `/theme`, or the file taken out by hand, shows as off.
    public static func row(settings: ClaudeSettingsFile, themeFile: ClaudeThemeFile) -> Row {
        do {
            return try settings.theme() == ClaudeTheme.setting && themeFile.isThere ? .on : .off
        } catch let r as ClaudeSettingsFile.Refusal {
            return .refused(r.reason)
        } catch {
            return .refused("\(error)")
        }
    }

    /// Writes the theme file, then sets `theme`, so the settings never name a file that is not there. Returns what to
    /// keep as the theme that stood before: `=<value>`, or `-` when there was none; when the theme was cozydev's
    /// already, `kept` stays.
    public static func turnOn(settings: ClaudeSettingsFile, themeFile: ClaudeThemeFile, json: String, kept: String?) throws -> String? {
        let before = try settings.theme()
        try themeFile.write(json)
        try settings.setTheme(ClaudeTheme.setting)
        if before == ClaudeTheme.setting { return kept }
        return before.map { "=" + $0 } ?? "-"
    }

    /// Puts back the theme kept, or takes `theme` out for `-` or nothing kept, but only while the theme is still
    /// cozydev's. The theme file stays.
    public static func turnOff(settings: ClaudeSettingsFile, kept: String?) throws {
        // A theme that is not a name is not cozydev's, and is left as it stands.
        let theme: String?
        do { theme = try settings.theme() } catch let refusal as ClaudeSettingsFile.Refusal where refusal.reason == ClaudeSettingsFile.Refusal.themeNotAName { return }
        guard theme == ClaudeTheme.setting else { return }
        let value = kept.flatMap { $0.hasPrefix("=") ? String($0.dropFirst()) : nil }
        try settings.setTheme(value)
    }
}
