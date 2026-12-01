import CozyCore
import Foundation

/// Where the tool runs from: a checkout it was built in, or an app's bundle it ships in.
///
/// A checkout's tool (`scripts/theme`, `.build/release/cozydev-theme`) works on the repository it runs in. A bundle's
/// tool lies in `cozydev.app/Contents/MacOS/` beside the app it starts, and has no repository: the commands that need
/// one (building bundles, measuring against another checkout) refuse it.
public enum ToolHome: Equatable {
    /// The folder that holds Package.swift.
    case checkout(URL)
    /// `<something>.app`.
    case bundle(URL)

    /// A bundle when `tool` lies in `<x>.app/Contents/MacOS/`, whatever the working folder; else the checkout
    /// that holds `workingDirectory` (`Quiet.checkoutRoot`).
    public static func of(tool: URL, workingDirectory: URL) -> ToolHome {
        let macOS = tool.standardizedFileURL.deletingLastPathComponent()
        let contents = macOS.deletingLastPathComponent()
        let app = contents.deletingLastPathComponent()
        if macOS.lastPathComponent == "MacOS", contents.lastPathComponent == "Contents", app.pathExtension == "app" {
            return .bundle(app)
        }
        return .checkout(Quiet.checkoutRoot(from: workingDirectory))
    }

    /// Of this process: `Origin.image` and the current directory.
    public static var current: ToolHome {
        of(tool: Origin.image, workingDirectory: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
    }

    /// Two homes are one when they are of one kind and their folders' paths are the same, a trailing slash or not.
    public static func == (a: ToolHome, b: ToolHome) -> Bool {
        switch (a, b) {
        case (.checkout, .checkout), (.bundle, .bundle): return a.path == b.path
        default: return false
        }
    }

    private var folder: URL {
        switch self {
        case .checkout(let url), .bundle(let url): return url.standardizedFileURL
        }
    }

    /// The checkout's or the bundle's path, for a record and a message.
    public var path: String { folder.path }

    /// The app this tool starts: a checkout's build/cozydev.app, or the bundle the tool lies in.
    public var appBinary: URL {
        switch self {
        case .checkout(let checkout): return AppLaunch.binary(in: checkout)
        case .bundle: return folder.appendingPathComponent("Contents/MacOS/cozydev")
        }
    }

    /// The list of the themes the app ships: a checkout's source of it, or the bundle's copy.
    public var bundledList: URL {
        switch self {
        case .checkout: return folder.appendingPathComponent("Themes/\(ThemeCatalog.listName)")
        case .bundle: return folder.appendingPathComponent("Contents/Resources/themes/\(ThemeCatalog.listName)")
        }
    }

    /// The scene file the app ships for `id`: `Themes/<id>/<id>.scene.json` in a checkout,
    /// `Contents/Resources/themes/<id>.scene.json` in a bundle. The caller has checked `id` (`ThemeCatalog.isID`).
    public func shippedScene(_ id: String) -> URL {
        switch self {
        case .checkout: return folder.appendingPathComponent("Themes/\(id)/\(id).scene.json")
        case .bundle: return folder.appendingPathComponent("Contents/Resources/themes/\(id).scene.json")
        }
    }

    /// The bundle's own tool, which a tab of the app it starts runs as its player; nil for a checkout, whose player
    /// is the running executable.
    public var toolProgram: URL? {
        guard case .bundle = self else { return nil }
        return folder.appendingPathComponent("Contents/MacOS/cozydev-theme")
    }

    /// The bundle's copy of the theme skill; nil for a checkout, which has the skill in its own `.claude`.
    public var skill: URL? {
        guard case .bundle = self else { return nil }
        return folder.appendingPathComponent("Contents/Resources/studio/skill", isDirectory: true)
    }

    /// `Contents/Resources/studio/stamp`, trimmed; nil for a checkout or when the file is missing.
    public var stamp: String? {
        guard case .bundle = self,
            let data = FileManager.default.contents(atPath: folder.appendingPathComponent("Contents/Resources/studio/stamp").path)
        else { return nil }
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// The checkout, or a `StudioError` "<command>: needs cozydev's repository; this cozydev-theme runs from <bundle>".
    public func checkout(for command: String) throws -> URL {
        switch self {
        case .checkout(let checkout): return checkout
        case .bundle:
            throw StudioError("\(command): needs cozydev's repository; this cozydev-theme runs from \(Printable.quoted(path))")
        }
    }

    /// For a bundle whose `workingDirectory` lies in a checkout of cozydev (a `Package.swift`, an executable
    /// `scripts/theme` and `Sources/cozydev-theme` in one folder at or above it): the message that names
    /// `scripts/theme` in that checkout. Nil otherwise.
    ///
    /// The bundle's engine is the one the app was built with, and the repository's sources may be newer: drawing
    /// there with it would show a stale engine's pictures as the repository's.
    public func refusalInRepository(workingDirectory: URL) -> String? {
        guard case .bundle = self else { return nil }
        let manager = FileManager.default
        var folder = workingDirectory.standardizedFileURL
        while true {
            let script = folder.appendingPathComponent("scripts/theme")
            var isFolder: ObjCBool = false
            if manager.fileExists(atPath: folder.appendingPathComponent("Package.swift").path),
                manager.isExecutableFile(atPath: script.path),
                manager.fileExists(atPath: folder.appendingPathComponent("Sources/cozydev-theme").path, isDirectory: &isFolder),
                isFolder.boolValue
            {
                return "cozydev-theme: this is the app's own tool, from \(Printable.quoted(path)), and "
                    + "\(Printable.quoted(folder.path)) is cozydev's repository: run \(Printable.quoted(script.path)) there, "
                    + "which builds the repository's own"
            }
            // Past the root a URL's parent is "/..", never the root again: the root is the last folder asked.
            if folder.path == "/" { return nil }
            folder = folder.deletingLastPathComponent().standardizedFileURL
        }
    }
}
