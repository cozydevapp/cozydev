import Darwin
import Foundation

/// cozydev's theme file in Claude Code's themes folder. The app writes it and never removes it: a session elsewhere
/// may be using it. It is written as the settings are, a temporary file beside it renamed into place, and only when
/// its text would change.
public struct ClaudeThemeFile {
    public let path: String

    public init(path: String) {
        self.path = path
    }

    /// `<COZYDEV_CLAUDE_THEMES>/cozydev.json` when that is set, so a check can point cozydev at a scratch folder; else,
    /// in a run with its own state, `<COZYDEV_STATE_DIR>/claude-themes/cozydev.json`; else
    /// `~/.claude/themes/cozydev.json`.
    public static func location(home: URL, environment: [String: String]) -> String {
        let name = ClaudeTheme.slug + ".json"
        if let folder = environment["COZYDEV_CLAUDE_THEMES"], !folder.isEmpty {
            return URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent(name).path
        }
        if ClaudeSettingsFile.usesOwnState(environment: environment), let folder = environment["COZYDEV_STATE_DIR"] {
            return URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent("claude-themes")
                .appendingPathComponent(name).path
        }
        return home.appendingPathComponent(".claude/themes").appendingPathComponent(name).path
    }

    /// Whether a file Claude Code can read is there.
    public var isThere: Bool {
        var info = stat()
        return stat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG
    }

    /// Writes `json` unless the file already says the same. True when it wrote. A symbolic link, a folder or
    /// anything else that is not a plain file in the file's place is left alone and refused.
    @discardableResult
    public func write(_ json: String) throws -> Bool {
        let data = Data(json.utf8)
        let folder = (path as NSString).deletingLastPathComponent
        let name = (path as NSString).lastPathComponent
        var info = stat()
        var mode: mode_t = 0o644
        if lstat(path, &info) == 0 {
            switch info.st_mode & S_IFMT {
            case S_IFREG: break
            case S_IFLNK: throw ClaudeSettingsFile.Refusal("the theme file \(path) is a symbolic link")
            default: throw ClaudeSettingsFile.Refusal("the theme file \(path) is not a regular file")
            }
            if FileManager.default.contents(atPath: path) == data { return false }
            if access(path, W_OK) != 0 { throw ClaudeSettingsFile.Refusal("the theme file \(path) is read-only") }
            mode = info.st_mode & 0o777
        } else if errno != ENOENT {
            throw ClaudeSettingsFile.Refusal("cozydev cannot look at the theme file: \(ClaudeSettingsFile.describe(errno))")
        } else {
            try ClaudeSettingsFile.makeFolder(folder)
        }
        let temp = try ClaudeSettingsFile.writeTemporary(data, in: folder, beside: name, mode: mode)
        guard rename(temp, path) == 0 else {
            let why = errno
            unlink(temp)
            throw ClaudeSettingsFile.Refusal("cozydev could not write the theme file: \(ClaudeSettingsFile.describe(why))")
        }
        return true
    }
}
