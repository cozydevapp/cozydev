import CoreGraphics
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

    /// Whether a start must launch the app anew for its clock: one given a day, a lapse or the satellites, which the
    /// app reads only at launch, or one that leaves them out after a start that gave them, which would otherwise keep
    /// the running app on the old day (Neon, 2026-12-21).
    static func clocked(previous: AppRecord?, at: String?, lapse: Double?, satellites: Bool) -> Bool {
        let was = previous.map { $0.at != nil || $0.lapse != nil || $0.satellites == true } ?? false
        return at != nil || lapse != nil || satellites || was
    }

    /// The environment the app is started with: the caller's without its COZYDEV_ variables, the developer switch,
    /// the state folder and an offline world; `scene` names the doc it shows (COZYDEV_THEME), and nil leaves the app
    /// on the bundle's own themes with its theme menu on; `cut` turns a theme switch's dip into a cut. `at` pins the
    /// scene's day (COZYDEV_SCENE_DATE, ISO 8601) and `lapse` runs it on at that many of the world's seconds a wall
    /// second (COZYDEV_SCENE_LAPSE), from `at`, else from `now`. `satellites` lays the studio's three satellites over
    /// the offline world (COZYDEV_SCENE_SATELLITES).
    static func environment(
        state: String, scene: String?, cut: Bool, at: String? = nil, lapse: Double? = nil, satellites: Bool = false,
        now: Date = Date(), base: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        var set = ["COZYDEV_DEV": "1", "COZYDEV_STATE_DIR": state, "COZYDEV_WORLD": "offline"]
        if let scene { set["COZYDEV_THEME"] = scene }
        if cut { set["COZYDEV_THEME_FADE"] = "0" }
        if let at { set["COZYDEV_SCENE_DATE"] = at }
        if satellites { set["COZYDEV_SCENE_SATELLITES"] = "1" }
        if let lapse {
            set["COZYDEV_SCENE_DATE"] = at ?? ISO8601DateFormatter().string(from: now)
            set["COZYDEV_SCENE_LAPSE"] = Moments.plain(lapse)
        }
        return AppLaunch.environment(base: base, set: set)
    }

    /// The start's line for the clock and the sky it was given: its pinned day, its lapse and the studio's
    /// satellites; nil for an app on the wall clock without them.
    static func clockLine(name: String, record: AppRecord) -> String? {
        var said: [String] = []
        if let at = record.at { said.append("its day pinned at \(at)") }
        if let lapse = record.lapse { said.append("lapse \(Moments.plain(lapse))") }
        if record.satellites == true { said.append("the studio's satellites (orbits of 2026-10-24, shown within three days of it)") }
        return said.isEmpty ? nil : "app \(name): " + said.joined(separator: ", ")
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
    /// shows and those `densities` names; nil names every density the theme lists (R5). With `surface`, the remote's
    /// words after `surface` (`window corner`, `panel pid:<n>`), the app is sent them once it answers, and a glyph
    /// theme is baked for the density that surface draws in place of the window's. `at` (ISO 8601) pins the scene's
    /// day and `lapse` runs it on at that many of the world's seconds a wall second, from `at` or from the start; an
    /// app given either is always started anew, as its clock is read only at its launch. `satellites` gives the app the
    /// studio's satellites, also read only at its launch. The record keeps the day, the lapse and the satellites, and
    /// the start's line says them.
    public static func start(
        theme: URL?, name: String, values: [String: String], size: (Int, Int), saving: String, home: ToolHome,
        cut: Bool = false, root: URL = AppFolder.root, densities: [Double]? = [], surface: String? = nil,
        at: String? = nil, lapse: Double? = nil, satellites: Bool = false
    ) throws -> StudioOutput {
        guard ["full", "saver"].contains(saving) else { throw StudioError("app start: --saving is full or saver") }
        if let at, ISO8601DateFormatter().date(from: at) == nil {
            throw StudioError("app start: --at \(Printable.quoted(at)) is not an ISO 8601 moment like 2026-12-21T00:00:00Z")
        }
        if lapse == 1 { throw StudioError("app start: " + ShotOptions.wallClockLapse) }
        if let lapse, !SceneClockPin.lapses.contains(lapse) {
            throw StudioError(
                "app start: --lapse \(Moments.plain(lapse)) is not the world's seconds a wall second, from 1 to "
                    + "\(Int(SceneClockPin.lapses.upperBound))")
        }
        // The surface's words are read before anything is baked, and its shape is what a glyph theme is baked for.
        var surfaceWord: SurfaceWord?
        if let surface {
            guard case .surface(let word)? = try? RemoteCommand.parse("surface " + surface) else {
                throw StudioError("app start: --surface \(Printable.quoted(surface)) is not what the remote's surface takes")
            }
            surfaceWord = word
        }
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
                    shown: glyphs ? shown(size: size, surface: surfaceWord) : nil)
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
        let clocked = clocked(previous: previous, at: at, lapse: lapse, satellites: satellites)

        if let previous, running, !stale, sameKind, !clocked {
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
            let surfaceLine = try surface.map { try chooseSurface($0, name: name, socket: folder.socket) }
            return try output(
                Output(name: name, status: "reloaded", pid: record.pid, socket: folder.socket, folder: folder.url.path, digest: sceneDigest),
                (["app \(name): reloaded, pid \(record.pid), scene \(sceneDigest.prefix(12)); the app shows it"]
                    + (surfaceLine.map { [$0] } ?? [])).joined(separator: "\n"), origin: origin)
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
            } else if clocked {
                lines.append("app \(name): stopped, since its pinned day, lapse and satellites are read only when the app starts")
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
        // A lapse without a day runs on from this start, which the record keeps as the day it was pinned to.
        let pinned = at ?? lapse.map { _ in ISO8601DateFormatter().string(from: Date()) }
        let environment = environment(
            state: state, scene: themeFolder == nil ? nil : sceneFile.path, cut: cut, at: pinned, lapse: lapse,
            satellites: satellites)
        try? FileManager.default.removeItem(atPath: folder.socket)
        let pid = try AppLaunch.launch(
            binary: binary, state: folder.url, environment: environment, tabProgram: [player.path, "player", folder.url.path], saving: saving, size: size)
        do {
            try AppLaunch.waitForSocket(folder.socket, seconds: 20)
        } catch {
            kill(pid, SIGKILL)
            throw error
        }
        let record = AppRecord(
            pid: pid, binary: binary.path, checkout: home.path, theme: themeFolder?.lastPathComponent ?? "",
            values: values, digest: sceneDigest, started: Date(), bundled: themeFolder == nil ? true : nil,
            sources: sources, at: pinned, lapse: lapse, satellites: satellites ? true : nil)
        try write(record, to: folder)
        // The glyph file goes once an app showing a doc or the bundle's themes has started in its place, so the start
        // after this one finds an app of the same kind again.
        if !glyphs, showedGlyphs { try? FileManager.default.removeItem(at: glyphScene) }
        lines.append(
            "app \(name): pid \(pid), socket \(folder.socket), folder \(folder.url.path), "
                + (themeFolder == nil ? "on the bundle's themes, list \(sceneDigest)" : "scene \(sceneDigest)"))
        if let clock = clockLine(name: name, record: record) { lines.append(clock) }
        if glyphs {
            lines.append("app \(name): a glyph theme is read once, when the app starts: a new bake is seen by app start again")
        }
        if let surface { lines.append(try chooseSurface(surface, name: name, socket: folder.socket)) }
        return try output(
            Output(name: name, status: "started", pid: pid, socket: folder.socket, folder: folder.url.path, digest: sceneDigest),
            lines.joined(separator: "\n"), origin: origin)
    }

    /// The densities each form of a glyph theme is baked for by an app started on a window of `size` points and the
    /// surface `surface`, so that a form holds the density of every view the app may show it in: the strip's from the
    /// desired scale of the surface's view (of the window's without one), and from the terminal window's own; the
    /// screen's from the scale at which its canvas covers the surface's view (the window's without one), two pixels a
    /// point as the app draws it, and, in a theme that declares no strip, whose screen form the terminal shows, from
    /// the terminal window's desired scale as the strip's is.
    static func shown(
        size: (Int, Int), surface: SurfaceWord?, screen: (Int, Int)? = mainScreen()
    ) -> GlyphBake.Shown {
        let shownSize = surface.flatMap { surfaceSize($0, screen: screen) }
        let scale = shownSize.map { desired(size: $0, surface: true) } ?? desired(size: size)
        let view = shownSize ?? size
        // The terminal window of `size` is shown by the app whatever surface it is sent, and shows the strip, or the
        // screen form of a theme without one, at the density its desired scale picks.
        let terminal = desired(size: size)
        return { canvas, declared in
            var each: [Double]
            switch canvas.form {
            case .strip:
                each = [GlyphFit.density(desired: scale, of: canvas.densities)]
                each.append(GlyphFit.density(desired: terminal, of: canvas.densities))
            case .screen:
                each = [GlyphFit.cover(
                    width: Double(view.0), height: Double(view.1), canvas: canvas, pixelsPerPoint: Double(GlyphShot.scale)
                ).density]
                if !declared.contains(.strip) { each.append(GlyphFit.density(desired: terminal, of: canvas.densities)) }
            }
            return each.reduce(into: []) { kept, d in if !kept.contains(where: { GlyphFile.same($0, d) }) { kept.append(d) } }
        }
    }

    /// The scale a glyph scene is drawn at in a fresh window of `size` points: its text as wide as the app lays it out
    /// with the default settings, in the app's columns of 8 pt with 40 pt beside them.
    static func desired(size: (Int, Int)) -> Double {
        GlyphFit.desired(
            width: Double(size.0), height: Double(size.1), textRight: StudioRun.glyphText(width: size.0, height: size.1))
    }

    /// The scale a glyph scene is drawn at in a fresh view of `size` points: a terminal window's (`desired(size:)`),
    /// or, for a `surface`, a view with no text at all, whose scene fills it.
    static func desired(size: (Int, Int), surface: Bool) -> Double {
        guard surface else { return desired(size: size) }
        return GlyphFit.desired(width: Double(size.0), height: Double(size.1), textRight: nil)
    }

    /// The remote's `surface <words>` sent to the app once it answers; its reply is the line said, and any reply
    /// but ok is thrown.
    static func chooseSurface(_ words: String, name: String, socket: String) throws -> String {
        let reply = try RemoteClient.send("surface " + words, to: socket)
        guard reply.hasPrefix("ok") else {
            throw StudioError("app start: app \(name) answered \(Printable.quoted("surface " + words)) with \(Printable.quoted(reply))")
        }
        return "app \(name): surface \(words): \(reply)"
    }

    /// The size in points the scene of a surface the remote's `surface <words>` chooses is drawn at, for the bake:
    /// the corner's, half the screen (`half`), the panel's, or the main screen's for the full screen and the
    /// background, as the studio's shapes name them; nil for words that put no surface up (`off`, `back`).
    static func surfaceSize(_ word: SurfaceWord, screen: (Int, Int)? = mainScreen()) -> (Int, Int)? {
        func shape(_ name: String) -> (Int, Int) {
            let found = ShotOptions.shapes.first { $0.name == name }!
            return (found.width, found.height)
        }
        switch word {
        case .off, .putBack: return nil
        case .window(.corner): return shape("corner")
        case .window(.left), .window(.right): return shape("half")
        case .window(.full), .background: return screen ?? shape("full")
        case .panel, .sideBySide: return shape("panel")
        }
    }

    /// The main screen's size in points, the one with the menu bar; nil without a display.
    static func mainScreen() -> (Int, Int)? {
        let bounds = CGDisplayBounds(CGMainDisplayID())
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        return (Int(bounds.width), Int(bounds.height))
    }

    /// `app windows`: for each of the app's views in `state`, its kind, window number, frame, layer and place in the
    /// window list's order (`list`, front to back, AppKit's coordinates), with the windows directly in front of and
    /// behind it as numbers; for a panel also the frame of the window it follows (`followed`), and that app's bundle id
    /// as `bundle` finds it by its process. A window's owner is said only when it is one of the system's own (Finder,
    /// Dock, WindowManager); no window's title is read or said.
    public static func windowsReport(
        state: AppState, list: [ListedWindow], followed: Int?, bundle: (Int32) -> String? = { _ in nil }
    ) -> String {
        func number(_ value: Double) -> String { Moments.plain(value.rounded()) }
        func frame(_ rect: CGRect) -> String {
            "\(number(rect.minX)),\(number(rect.minY)) \(number(rect.width))x\(number(rect.height))"
        }
        func neighbour(_ window: ListedWindow) -> String {
            let system = systemOwners.contains(window.owner) ? ", \(window.owner)" : ""
            return "\(window.number) (layer \(window.layer)\(system))"
        }
        var lines = ["\(state.windows.count) view\(state.windows.count == 1 ? "" : "s"), the window list read once: "
            + "\(list.count) windows on screen, front to back, in AppKit's points"]
        for view in state.windows.sorted(by: { $0.number < $1.number }) {
            var line = "view \(view.number) \(view.kind ?? "(kind not said)"): "
            guard let number = view.window else {
                lines.append(line + "in no window")
                continue
            }
            guard let index = list.firstIndex(where: { $0.number == number }) else {
                lines.append(line + "window \(number), not in the list (hidden, minimised or on another Space)")
                continue
            }
            let listed = list[index]
            line += "window \(number) at \(frame(listed.frame)), layer \(listed.layer), \(index + 1) of \(list.count) in the list"
            line += "; in front of it " + (index > 0 ? neighbour(list[index - 1]) : "nothing")
            line += ", behind it " + (index + 1 < list.count ? neighbour(list[index + 1]) : "nothing")
            if view.kind == SurfaceKind.panel.rawValue {
                let follows = view.follows ?? followed
                if let follows, let other = list.first(where: { $0.number == follows }) {
                    line += "; follows \(follows) at \(frame(other.frame))" + (bundle(other.pid).map { " (\($0))" } ?? "")
                } else if let follows {
                    line += "; follows \(follows), not in the list"
                } else {
                    line += "; follows no window"
                }
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    /// The system's own processes whose name `app windows` may say: the desktop's, the Dock's and Stage Manager's.
    static let systemOwners: Set<String> = ["Finder", "Dock", "WindowManager"]

    /// The bundle id of the app the process `pid` runs, from its executable's path; nil when it is no app's.
    static func bundleID(pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        var url = URL(fileURLWithPath: String(cString: buffer))
        while url.path != "/" {
            if url.pathExtension == "app" { return Bundle(url: url)?.bundleIdentifier }
            url.deleteLastPathComponent()
        }
        return nil
    }

    /// The app's state, through its socket.
    static func appState(name: String) throws -> (folder: AppFolder, state: AppState) {
        let folder = try AppFolder(name: name)
        guard let record = read(folder), AppLaunch.isRunning(record) else {
            throw StudioError("app \(name) is not running: app start it first")
        }
        do {
            return (folder, try Stage.state(SocketTransport(socket: folder.socket)))
        } catch let error as StageError {
            throw StudioError(error.message)
        }
    }

    /// `app windows --app <name>`: the app's state and one answer of the window list, read here (the tool's own
    /// process, off any app's main thread), as `windowsReport` says them.
    public static func windows(name: String) throws -> StudioOutput {
        let (_, state) = try appState(name: name)
        let answer = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as NSArray? ?? []
        let primary = CGDisplayBounds(CGMainDisplayID()).height
        let list = ListedWindow.parse(list: answer, primaryHeight: Double(primary)).windows
        let followed = state.windows.first { $0.kind == SurfaceKind.panel.rawValue }?.follows
        let text = windowsReport(state: state, list: list, followed: followed, bundle: bundleID(pid:))
        struct Out: Encodable { var name: String, report: String }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return StudioOutput(
            text: "app \(name): " + text,
            json: String(decoding: try encoder.encode(Out(name: name, report: text)), as: UTF8.self))
    }

    /// What `app shot` says when the process it runs in may not record the screen: nothing is captured and nothing
    /// is asked.
    public static let noScreenRecording =
        "the terminal running this has no screen recording right: nothing was captured and nothing was asked"

    /// `app shot --app <name> --window <kind|number> --out <png>`: the one window that carries the view `pick` names
    /// (the lowest-numbered when nil), captured alone by its number with `screencapture -x -o -l`, never the screen.
    /// Refused without the screen recording right, which is checked without asking for it.
    public static func shot(name: String, window pick: ViewPick?, out: URL) throws -> StudioOutput {
        guard CGPreflightScreenCaptureAccess() else { throw StudioError(noScreenRecording) }
        let (_, state) = try appState(name: name)
        let view: AppState.WindowState
        do {
            view = try Stage.judgedView(state, pick)
        } catch let error as StageError {
            throw StudioError(error.message)
        }
        guard let number = view.window else {
            throw StudioError("view \(view.number) (\(view.kind ?? "kind not said")) is in no window, or the app is an older build that does not say its number")
        }
        try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l", String(number), out.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: out.path) else {
            throw StudioError("screencapture of window \(number) failed (exit \(process.terminationStatus))")
        }
        let text = "app \(name): view \(view.number) (\(view.kind ?? "kind not said")), window \(number), "
            + "\(view.width) x \(view.height) pt, captured alone into \(out.path)"
        struct Out: Encodable { var name: String, view: Int, window: Int, file: String }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return StudioOutput(
            text: text,
            json: String(decoding: try encoder.encode(Out(name: name, view: view.number, window: number, file: out.path)), as: UTF8.self))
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
