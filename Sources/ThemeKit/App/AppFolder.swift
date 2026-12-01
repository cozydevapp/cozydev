import CozyCore
import Darwin
import Foundation

/// The folder one named app of the studio keeps its state in: `<root>/<name>`, where the tool starts the checkout's
/// cozydev.app and reaches it again by the name. The root is the user's own, in the system's temporary folder, and
/// short, so that every socket path in it fits a socket address.
public struct AppFolder: Equatable {
    /// `[a-z0-9-]`, 1 to 16 characters.
    public var name: String
    public var url: URL
    public var socket: String
    /// The scene file the app is started on (`COZYDEV_THEME`); a bake into it is a reload.
    public var scene: URL
    public var record: URL

    public static let defaultName = "main"
    public static let longestName = 16

    /// `/private/tmp/cozydev-<uid>`.
    public static var root: URL {
        URL(fileURLWithPath: "/private/tmp/cozydev-\(getuid())", isDirectory: true)
    }

    /// Whether `name` is one a folder can be made for.
    public static func isName(_ name: String) -> Bool {
        (1...longestName).contains(name.utf8.count)
            && name.utf8.allSatisfy { ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57) || $0 == 45 }
    }

    /// The socket's path for a name under a root, without touching the disk.
    public static func socketPath(name: String, root: URL) -> String {
        root.appendingPathComponent(name, isDirectory: true).appendingPathComponent("remote.sock").path
    }

    /// Checks the name; checks or makes the root and the folder, each with lstat: a directory (not a symlink), owned
    /// by this user, mode exactly 0700 (made so when made here). Throws naming what is wrong and never follows a
    /// symlink.
    public init(name: String, root: URL = AppFolder.root) throws {
        guard Self.isName(name) else {
            throw StudioError(
                "\(Printable.name(name)) is not an app's name: lower-case letters, digits and -, 1 to \(Self.longestName)")
        }
        try Self.ensure(root)
        let folder = root.appendingPathComponent(name, isDirectory: true)
        try Self.ensure(folder)
        self.name = name
        url = folder
        socket = Self.socketPath(name: name, root: root)
        scene = folder.appendingPathComponent("theme.scene.json")
        record = folder.appendingPathComponent("app.json")
    }

    /// `url` as a directory of this user's alone, made when it is missing.
    private static func ensure(_ url: URL) throws {
        let path = url.path
        var info = stat()
        if lstat(path, &info) != 0 {
            guard errno == ENOENT else { throw StudioError("\(Printable.name(path)) cannot be read: \(String(cString: strerror(errno)))") }
            if mkdir(path, 0o700) == 0 {
                // Made here, so its mode is set whatever the umask was. On EEXIST (a race) the mode is left alone:
                // chmod would follow a link put there meanwhile, and the lstat checks below judge what is there.
                chmod(path, 0o700)
            } else if errno != EEXIST {
                throw StudioError("\(Printable.name(path)) cannot be made: \(String(cString: strerror(errno)))")
            }
            guard lstat(path, &info) == 0 else { throw StudioError("\(Printable.name(path)) cannot be read after it was made") }
        }
        try verify(info, path)
    }

    /// Whether `url` is a folder of this user's alone, as `init` demands, judged with lstat and made never.
    public static func isOwnFolder(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && (try? verify(info, url.path)) != nil
    }

    private static func verify(_ info: stat, _ path: String) throws {
        guard info.st_mode & S_IFMT == S_IFDIR else { throw StudioError("\(Printable.name(path)) is not a folder of its own (a link or a file)") }
        guard info.st_uid == getuid() else { throw StudioError("\(Printable.name(path)) is not owned by this user") }
        guard info.st_mode & 0o777 == 0o700 else {
            throw StudioError(
                "\(Printable.name(path)) has mode \(String(info.st_mode & 0o777, radix: 8)), not 700: others could reach the app's socket")
        }
    }
}
