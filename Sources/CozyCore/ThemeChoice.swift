import Foundation

/// The theme the user picked from the menu, kept in the state folder so that it survives a restart.
///
/// A run that does not remember (a script launch against the user's own folder) neither reads nor writes the
/// file: it shows what it is told to and holds its own picks in memory only.
public final class ThemeChoiceStore {
    public static let fileName = "theme"
    /// An id is at most 40 characters; the rest of the room is for a trailing newline.
    static let fileLimit = 64

    public let fileURL: URL
    public let remembers: Bool
    /// What this run picked, which stands over the file: when a write fails the run still shows its own choice.
    private var own: String?

    public init(directory: URL, remembers: Bool) {
        self.fileURL = directory.appendingPathComponent(Self.fileName)
        self.remembers = remembers
    }

    /// The id chosen: the file's when `remembers`, else this run's own. Nil when none.
    public var chosen: String? {
        if let own { return own }
        return remembers ? Self.read(fileURL) : nil
    }

    public func choose(_ id: String) {
        guard ThemeCatalog.isID(id) else { return }
        own = id
        guard remembers else { return }
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(id.utf8).write(to: fileURL, options: .atomic)
        } catch {
            FileHandle.standardError.write(Data("cozydev: could not keep the theme choice: \(error)\n".utf8))
        }
    }

    public func clear() {
        own = nil
        guard remembers else { return }
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// A plain launch remembers, and so does any launch with a state folder of its own. A script launch against
    /// the user's own folder does not.
    public static func remembers(arguments: [String], environment: [String: String]) -> Bool {
        SessionPolicy(arguments: arguments, environment: environment).saves
            || !(environment["COZYDEV_STATE_DIR"] ?? "").isEmpty
    }

    /// The id in the file, or nil when the file is not there, not a plain file, longer than `fileLimit`, or
    /// holds anything but an id once its surrounding whitespace is trimmed. Opened without waiting and without
    /// following a link, as the garden file is, so that a pipe put there cannot hold the launch up.
    static func read(_ url: URL) -> String? {
        guard let data = try? PlainFile.read(url, limit: fileLimit, followsLinks: false),
              let text = String(data: data, encoding: .utf8)
        else { return nil }
        let id = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return ThemeCatalog.isID(id) ? id : nil
    }
}
