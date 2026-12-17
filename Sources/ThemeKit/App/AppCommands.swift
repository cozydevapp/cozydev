import CozyCore
import CryptoKit
import Darwin
import Foundation

/// `cozydev-theme app start` and `app stop`: the tool's own cozydev.app under a short name, a checkout's build or the
/// bundle the tool ships in.
public enum AppCommands {
    struct Output: Encodable {
        var name: String, status: String, pid: Int32?, socket: String, folder: String, digest: String?
    }

    static func read(_ folder: AppFolder) -> AppRecord? {
        guard let data = try? Data(contentsOf: folder.record) else { return nil }
        return try? JSONDecoder().decode(AppRecord.self, from: data)
    }

    static func write(_ record: AppRecord, to folder: AppFolder) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(record).write(to: folder.record, options: .atomic)
    }

    static func digest(of file: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: file)).map { String(format: "%02x", $0) }.joined()
    }

    /// The environment the app is started with: the caller's without its COZYDEV_ variables, the developer switch,
    /// the state folder and an offline world; `scene` names the doc it shows (COZYDEV_THEME), and nil leaves the app
    /// on the bundle's own themes with its theme menu on; `cut` turns a theme switch's dip into a cut.
    static func environment(
        state: String, scene: String?, cut: Bool, base: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        var set = ["COZYDEV_DEV": "1", "COZYDEV_STATE_DIR": state, "COZYDEV_WORLD": "offline"]
        if let scene { set["COZYDEV_THEME"] = scene }
        if cut { set["COZYDEV_THEME_FADE"] = "0" }
        return AppLaunch.environment(base: base, set: set)
    }

    /// SIGTERM, up to 5 s of waiting, then SIGKILL. Only ever sent to a pid that is still the record's binary.
    static func terminate(_ record: AppRecord) {
        guard AppLaunch.isRunning(record) else { return }
        kill(record.pid, SIGTERM)
        let end = Date().addingTimeInterval(5)
        while Date() < end, AppLaunch.isRunning(record) { Thread.sleep(forTimeInterval: 0.1) }
        if AppLaunch.isRunning(record) { kill(record.pid, SIGKILL) }
    }

    private static func output(_ out: Output, _ text: String, origin: Origin? = nil) throws -> StudioOutput {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return StudioOutput(text: text, json: String(decoding: try encoder.encode(out), as: UTF8.self), origin: origin)
    }

    /// The app under `name` on the theme folder `theme`, baked into the app's folder and named to the app as its doc;
    /// or, with a nil `theme`, on the bundle's own themes, with no doc named and the theme menu on. `cut` (only with
    /// a nil theme) turns a theme switch's dip into a cut. A running app of the same kind is reloaded (a folder) or
    /// left as it is (the bundle's themes); one of the other kind is stopped and started anew. A checkout's app is
    /// built again when it is older than its sources; a bundle's is the app the tool ships in, never stale and never
    /// built. The apps' folders lie under `root`. A glyph theme is baked in density 1, the density a window of `size`
    /// shows and those `densities` names; nil names every density the theme lists (R5).
    public static func start(
        theme: URL?, name: String, values: [String: String], size: (Int, Int), saving: String, home: ToolHome,
        cut: Bool = false, root: URL = AppFolder.root, densities: [Double]? = []
    ) throws -> StudioOutput {
        guard ["full", "saver"].contains(saving) else { throw StudioError("app start: --saving is full or saver") }
        if theme == nil, !values.isEmpty { throw StudioError("app start: --bundled takes no --value") }
        if theme != nil, cut { throw StudioError("app start: --cut goes with --bundled") }
        let folder = try AppFolder(name: name, root: root)
        let themeFolder = theme?.standardizedFileURL
        let binary = home.appBinary
        // A bundle's app cannot be built here, so one that is missing is said before anything is baked.
        if case .bundle = home, !FileManager.default.isExecutableFile(atPath: binary.path) {
            throw StudioError("app start: no cozydev at \(Printable.quoted(binary.path))")
        }
        let previous = read(folder)
        let running = previous.map(AppLaunch.isRunning) ?? false
        // Names share one root across every checkout: an app of this name built elsewhere is not this one's to reload.
        if let previous, running, previous.binary != binary.path {
            throw StudioError(
                "app start: app \(name) runs the build of \(Printable.name(previous.checkout)); "
                    + "stop it (app stop --app \(name)) or start this one under another name")
        }
        // A glyph theme is baked to a file of its own, which the app reads once, at its start, and only under the
        // developer's switch (`SceneFile.launch`): an app on one is started anew for every bake, and so is an app
        // that showed one and is now to show a doc, since it watches the other file.
        let glyphs = themeFolder.map(GlyphBake.isGlyphs) ?? false
        let glyphScene = folder.url.appendingPathComponent("theme.scene.bin")
        let showedGlyphs = FileManager.default.fileExists(atPath: glyphScene.path)
        let sceneFile = glyphs ? glyphScene : folder.scene
        // The scene is baked in place whether the app runs or not: a running app follows the file.
        var origin: Origin?
        // A glyph theme's sources as they are before the bake, so an edit made during it is not taken for the bake's.
        let sources = glyphs ? try themeFolder.map(GlyphBake.sourcesDigest(folder:)) : nil
        var baked: (kept: [Double], listed: [Double]) = ([], [])
        if let themeFolder {
            let (_, scene) = try Origin.baking(sceneFile) {
                let report = try Bake.bake(
                    folder: themeFolder, values: values, out: sceneFile, densities: glyphs ? densities : nil,
                    shown: glyphs ? desired(size: size) : nil)
                baked = (report.densities, report.listed)
                return URL(fileURLWithPath: report.outputPath)
            }
            origin = Origin(scenes: [scene])
        }
        let bakedLine = baked.listed.isEmpty ? nil
            : "app \(name): baked densities \(baked.kept.map(GlyphFile.word).joined(separator: ", ")) of "
                + baked.listed.map(GlyphFile.word).joined(separator: ", ")
        let stale: Bool
        switch home {
        case .checkout(let checkout): stale = AppLaunch.isStale(checkout: checkout)
        case .bundle: stale = false
        }
        // A bundled app watches no doc, so the reload below would wait for a digest it never shows: an app of the
        // other kind is started anew instead.
        let sameKind = (previous?.bundled == true) == (themeFolder == nil) && !glyphs && !showedGlyphs

        if let previous, running, !stale, sameKind {
            guard let themeFolder else {
                return try output(
                    Output(name: name, status: "running", pid: previous.pid, socket: folder.socket, folder: folder.url.path, digest: previous.digest),
                    "app \(name): running on the bundle's themes, pid \(previous.pid), as it was started: "
                        + "app stop first to change --cut, --size or --saving")
            }
            let sceneDigest = try digest(of: folder.scene)
            var record = previous
            record.theme = themeFolder.lastPathComponent
            record.values = values
            record.digest = sceneDigest
            // The app follows the file on its own; the command returns once it shows it, so a stage right after
            // does not find the old scene. The record changes only then: an app that kept its last scene keeps it.
            do {
                try AppLaunch.waitForDigest(sceneDigest, socket: folder.socket, seconds: 10)
            } catch let refused as AppLaunch.Refused {
                throw StudioError("app start: app \(name) keeps its last scene: \(refused)")
            } catch {
                throw StudioError(
                    "app start: app \(name) still shows its last scene after 10 s; it may have refused the new bake "
                        + "(its reason is in \(Printable.name(folder.url.appendingPathComponent("app.log").path)))")
            }
            try write(record, to: folder)
            return try output(
                Output(name: name, status: "reloaded", pid: record.pid, socket: folder.socket, folder: folder.url.path, digest: sceneDigest),
                "app \(name): reloaded, pid \(record.pid), scene \(sceneDigest.prefix(12)); the app shows it", origin: origin)
        }

        var lines: [String] = bakedLine.map { [$0] } ?? []
        if stale, case .checkout(let checkout) = home {
            let others = Quiet.now(checkout: checkout).apps.count - (running ? 1 : 0)
            guard others <= 0 else {
                throw StudioError(
                    "app start: the bundle is older than the sources and \(others) other cozydev from this checkout runs; "
                        + "stop it (app stop --app <name>) before the bundle is built again")
            }
            if let previous, running {
                terminate(previous)
                lines.append("app \(name): stopped to build the bundle again")
            }
            try rebuild(checkout)
        } else if let previous, running {
            terminate(previous)
            if glyphs || showedGlyphs {
                lines.append("app \(name): stopped, since a glyph theme is read only when the app starts")
            } else if !sameKind {
                lines.append("app \(name): stopped, it ran \(previous.bundled == true ? "the bundle's themes" : "a theme folder")")
            }
        }

        // The digest a bundled app is known by is its list of themes (`ToolHome.bundledList`), read once the bundle
        // is built: in a checkout the source list, whose bytes a bundle that is not stale has copied.
        let sceneDigest = themeFolder == nil
            ? try digest(of: home.bundledList)
            : try digest(of: sceneFile)
        let state = folder.url.path
        // The tab runs this tool's own player, which plays an agent's moment into the app's hook helper: the bundle's
        // tool in a bundle, the running executable in a checkout.
        let player = home.toolProgram
            ?? (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).standardizedFileURL
        let environment = environment(state: state, scene: themeFolder == nil ? nil : sceneFile.path, cut: cut)
        try? FileManager.default.removeItem(atPath: folder.socket)
        let pid = try AppLaunch.launch(
            binary: binary, state: folder.url, environment: environment, tabProgram: [player.path, "player", folder.url.path], saving: saving, size: size)
        do {
            try AppLaunch.waitForSocket(folder.socket, seconds: 20)
        } catch {
            kill(pid, SIGKILL)
            throw error
        }
        try write(
            AppRecord(
                pid: pid, binary: binary.path, checkout: home.path, theme: themeFolder?.lastPathComponent ?? "",
                values: values, digest: sceneDigest, started: Date(), bundled: themeFolder == nil ? true : nil,
                sources: sources),
            to: folder)
        // The glyph file goes once an app showing a doc or the bundle's themes has started in its place, so the start
        // after this one finds an app of the same kind again.
        if !glyphs, showedGlyphs { try? FileManager.default.removeItem(at: glyphScene) }
        lines.append(
            "app \(name): pid \(pid), socket \(folder.socket), folder \(folder.url.path), "
                + (themeFolder == nil ? "on the bundle's themes, list \(sceneDigest)" : "scene \(sceneDigest)"))
        if glyphs {
            lines.append("app \(name): a glyph theme is read once, when the app starts: a new bake is seen by app start again")
        }
        return try output(
            Output(name: name, status: "started", pid: pid, socket: folder.socket, folder: folder.url.path, digest: sceneDigest),
            lines.joined(separator: "\n"), origin: origin)
    }

    /// The scale a glyph scene is drawn at in a fresh window of `size` points: its text as wide as the app lays it out
    /// with the default settings, in the app's columns of 8 pt with 40 pt beside them.
    static func desired(size: (Int, Int)) -> Double {
        GlyphFit.desired(
            width: Double(size.0), height: Double(size.1), textRight: StudioRun.glyphText(width: size.0, height: size.1))
    }

    /// `scripts/bundle.sh`, its output on stderr so that the command's own output stays what it says.
    static func rebuild(_ checkout: URL, for command: String = "app start") throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [checkout.appendingPathComponent("scripts/bundle.sh").path]
        process.currentDirectoryURL = checkout
        process.standardOutput = FileHandle.standardError
        process.standardError = FileHandle.standardError
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw StudioError("\(command): scripts/bundle.sh failed in \(Printable.name(checkout.path)) (exit \(process.terminationStatus))") }
    }

    /// `app preview`: keeps a copy of the baked glyph file `baked` as the stored preview of the state folder `state`
    /// (the user's own, `SessionPolicy.directory`, when nil), which every later start of cozydev on that folder shows
    /// without the developer's switch; a nil `baked` takes the preview away.
    public static func preview(_ baked: URL?, state: URL? = nil) throws -> StudioOutput {
        struct Out: Encodable { var status: String, state: String, file: String?, from: String? }
        let folder = (state ?? SessionPolicy.directory(
            environment: ProcessInfo.processInfo.environment, home: FileManager.default.homeDirectoryForCurrentUser))
            .standardizedFileURL
        let out: Out, text: String
        do {
            if let baked {
                let from = baked.standardizedFileURL
                try PreviewMode.keep(from, directory: folder)
                let kept = folder.appendingPathComponent(PreviewMode.fileName).path
                out = Out(status: "kept", state: folder.path, file: kept, from: from.path)
                text = "app preview: \(kept) is a copy of \(from.path); cozydev shows it at every start on "
                    + "\(folder.path), without the developer's switch, until app preview off (an app that runs sees it "
                    + "at its next start, a new bake once it is kept again)"
            } else {
                try PreviewMode.clear(directory: folder)
                out = Out(status: "off", state: folder.path, file: nil, from: nil)
                text = "app preview: no preview in \(folder.path); cozydev starts as it did, at its next start"
            }
        } catch let refusal as PreviewMode.Refusal {
            throw StudioError(refusal.description)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return StudioOutput(text: text, json: String(decoding: try encoder.encode(out), as: UTF8.self))
    }

    public static func stop(name: String, root: URL = AppFolder.root) throws -> StudioOutput {
        let folder = try AppFolder(name: name, root: root)
        let gone = Output(name: name, status: "", pid: nil, socket: folder.socket, folder: folder.url.path, digest: nil)
        guard FileManager.default.fileExists(atPath: folder.record.path) else {
            var out = gone
            out.status = "none"
            return try output(out, "app \(name): no record, nothing to stop")
        }
        defer { try? FileManager.default.removeItem(at: folder.record) }
        guard let record = read(folder) else {
            var out = gone
            out.status = "unreadable"
            return try output(out, "app \(name): its record could not be read and is removed; the folder stays")
        }
        var out = gone
        out.pid = record.pid
        guard AppLaunch.isRunning(record) else {
            out.status = "gone"
            return try output(out, "app \(name): was not running (pid \(record.pid) is not its binary); the record is removed, the folder stays")
        }
        terminate(record)
        out.status = "stopped"
        return try output(out, "app \(name): stopped; the record is removed, the folder \(folder.url.path) stays")
    }
}
