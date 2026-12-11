import CozyCore
import Darwin
import Foundation

/// `cozydev-theme export <theme folder> [--out <file>] [--add] [--json]`: a theme's `.cozytheme` file, the one a person
/// hands to cozydev, which asks before it adds it to My Themes.
///
/// The app's reader takes a file whose name is an id and holds it to the reader's caps, but it never runs `check`: the
/// flash gate and the other fails can only be stopped here, so a theme that fails gets no file at all.
public enum ThemeExport {
    public struct Output: Encodable {
        public var id: String, file: String, bytes: Int
        /// The studio's apps that were stopped, by name.
        public var stopped: [String]
        public var opened: Bool
    }

    /// Bakes `folder`, holds it to `check`, and writes `<id>.cozytheme` with the scene file's bytes: at `out`, else
    /// in the theme folder. With `add`, the studio's apps that run `home`'s app are stopped (`stop`) and the file is
    /// then opened with `home`'s app (`open`), which asks before it adds it. An `out` in the person's own themes folder
    /// is refused before anything is baked: a theme gets there only through the app's question. That folder is held
    /// under both `state`, the state folder as this environment names it, and `person`, the one the person's own app
    /// uses whatever COZYDEV_STATE_DIR says (a studio's tab names the studio's). A `home` whose bundled list is
    /// missing, empty or broken is refused too, as it would guard no bundled theme's name.
    public static func run(
        folder: URL, out: URL?, add: Bool, home: ToolHome, apps: URL = AppFolder.root,
        state: URL = SessionPolicy.directory(
            environment: ProcessInfo.processInfo.environment, home: FileManager.default.homeDirectoryForCurrentUser),
        person: URL = SessionPolicy.directory(environment: [:], home: FileManager.default.homeDirectoryForCurrentUser),
        stop: (URL, URL) -> [String] = { ThemeExport.stopStudio(binary: $0, apps: $1) },
        open: (URL, URL) throws -> Void = ThemeExport.openWithApp
    ) throws -> StudioOutput {
        if let out { try refuseThemesFolder(out, states: [state, person]) }
        // Without the bundled list the guard against a bundled theme's name would hold nothing: a checkout's tool run
        // from outside its repository finds its home in the working folder, where no list lies, and a list that is
        // empty or broken names no theme either.
        let bundled = AppLaunch.bundledIDs(home.bundledList)
        guard !bundled.isEmpty else {
            throw StudioError(
                "cannot read the list of the themes cozydev ships at \(Printable.quoted(home.bundledList.path)), "
                    + "or it names none; run export with the app's own cozydev-theme or from inside cozydev's "
                    + "repository, where a broken Themes/bundled.json comes back with git restore")
        }
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        // The id is the scene's own name, the one the app files it under; the folder's and the manifest's may differ.
        func checkID(_ id: String, naming: String) throws {
            guard ThemeCatalog.isID(id) else {
                throw StudioError(
                    "the theme's name \(Printable.name(id)) is not an id cozydev takes: lower-case letters, digits and -, "
                        + "1 to \(ThemeCatalog.idLimit) of them; rename the theme (\(naming)) and export again")
            }
            guard !bundled.contains(id) else {
                throw StudioError(
                    "\(id) is the name of a theme cozydev ships, and the app would not add it beside that one; "
                        + "rename the theme (\(naming)) and export again")
            }
        }
        func refuse(_ id: String, _ findings: [Finding]) throws {
            let fails = findings.filter { $0.severity == .fail }
            guard fails.isEmpty else {
                throw StudioError(
                    "\(id) fails check, and a theme that fails gets no theme file:\n"
                        + fails.map { "FAIL \($0.rule): \($0.detail)" }.joined(separator: "\n"))
            }
        }
        let id: String, data: Data, origin: Origin
        if GlyphBake.isGlyphs(folder: folder) {
            // The app adds only format 1's themes yet, so an add would stop the studio's apps for a refusal.
            guard !add else {
                throw StudioError("export: --add is not for a glyph theme yet: cozydev cannot add one; export without --add")
            }
            // A glyph theme is baked whole once, in memory, for its check and for the file it gets.
            let checked = try GlyphCheck.checked(folder: folder, only: nil)
            guard let theme = checked.theme, let file = checked.file else {
                try refuse(folder.lastPathComponent, checked.findings)
                throw StudioError("\(folder.lastPathComponent) fails check, and a theme that fails gets no theme file")
            }
            try checkID(theme.name, naming: "the name in cozy.glyphs")
            try refuse(theme.name, checked.findings)
            (id, data, origin) = (theme.name, file, Origin(scenes: []))
        } else {
            let (scene, baked) = try Origin.baking(try Bake.sceneFile(in: folder)) {
                URL(fileURLWithPath: try Bake.bake(folder: folder).outputPath)
            }
            origin = Origin(scenes: [baked])
            data = try Data(contentsOf: scene)
            let doc: SceneDoc
            switch SceneDocReader.read(data) {
            case .success(let read): doc = read
            case .failure(let errors): throw errors
            }
            id = doc.name
            try checkID(id, naming: "the name in cozy.theme")
            var checked: Origin?
            try refuse(id, try Check.run(scene: scene, origin: &checked))
        }
        let file = out?.standardizedFileURL ?? folder.appendingPathComponent("\(id).\(ThemeFolder.fileExtension)")
        // Asked again just before the write: the app may have made its themes folder while the theme baked.
        if let out { try refuseThemesFolder(out, states: [state, person]) }
        do {
            try data.write(to: file, options: .atomic)
        } catch {
            throw StudioError("\(Printable.quoted(file.path)) cannot be written: \(error.localizedDescription)")
        }
        var lines = ["export: wrote \(Origin.shown(file.path)) (\(data.count) bytes)"]
        var stopped: [String] = []
        if add {
            // Only one cozydev can take the file: a studio's app of the same binary would get it instead of the
            // person's own, so those are stopped first.
            stopped = stop(home.appBinary, apps)
            lines.append(
                stopped.isEmpty
                    ? "export: stopped no studio window"
                    : "export: stopped the studio's window \(stopped.map(Printable.name).joined(separator: ", "))")
            let bundle = home.appBinary.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            try open(bundle, file)
            lines.append("export: opened with cozydev, which asks before it adds it")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let output = Output(id: id, file: file.path, bytes: data.count, stopped: stopped, opened: add)
        return StudioOutput(
            text: lines.joined(separator: "\n"), json: String(decoding: try encoder.encode(output), as: UTF8.self),
            origin: origin)
    }

    /// Every app with a record under `apps` whose process still runs `binary`, terminated, but never this process
    /// or one above it (the tab this command runs in may belong to such an app); the names of those stopped. `spared`
    /// is this process's ancestry, given in a test.
    public static func stopStudio(binary: URL, apps: URL, spared: Set<pid_t> = ThemeExport.ancestry()) -> [String] {
        // The root and each folder are judged as `AppFolder` judges them, and a record is read only as a plain file
        // of this user's: another user may have made the root first.
        guard AppFolder.isOwnFolder(apps), let names = try? FileManager.default.contentsOfDirectory(atPath: apps.path) else {
            return []
        }
        let path = binary.standardizedFileURL.path
        var stopped: [String] = []
        for name in names.sorted() where AppFolder.isName(name) {
            let folder = apps.appendingPathComponent(name, isDirectory: true)
            let record = folder.appendingPathComponent("app.json")
            var info = stat()
            guard AppFolder.isOwnFolder(folder), lstat(record.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                info.st_uid == getuid(), let data = try? Data(contentsOf: record),
                let started = try? JSONDecoder().decode(AppRecord.self, from: data),
                started.binary == path, !spared.contains(started.pid), AppLaunch.isRunning(started)
            else { continue }
            AppCommands.terminate(started)
            stopped.append(name)
        }
        return stopped
    }

    /// `/usr/bin/open -a <the app's bundle> <file>`.
    public static func openWithApp(_ appBundle: URL, _ file: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", appBundle.path, file.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw StudioError("open could not hand \(Printable.quoted(file.path)) to \(Printable.quoted(appBundle.path))")
        }
    }

    /// A refusal when `out`'s folder is the person's own themes folder under `state`. The two are compared as folders
    /// (device and inode, links followed), not as paths: on a volume that ignores case `Themes` and `themes` are one
    /// folder. When either is missing nothing can be written into the themes folder through `out`: an atomic write
    /// makes no folder, so a write into one that is missing fails.
    static func refuseThemesFolder(_ out: URL, states: [URL]) throws {
        for themes in states.map(themesFolder) {
            var a = stat(), b = stat()
            guard stat(out.deletingLastPathComponent().path, &a) == 0, stat(themes.path, &b) == 0,
                a.st_dev == b.st_dev, a.st_ino == b.st_ino
            else { continue }
            throw StudioError(
                "--out \(Printable.quoted(out.path)) lies in your own themes folder, \(Printable.quoted(themes.path)), "
                    + "and the tool never writes there: the app adds a theme through its question (export --add)")
        }
    }

    /// The person's own themes folder in the state folder `state`, as the app reads it.
    static func themesFolder(_ state: URL) -> URL {
        ThemeFolder(stateDirectory: state).url
    }

    /// This process and every one above it, up to launchd.
    public static func ancestry() -> Set<pid_t> {
        var pids: Set<pid_t> = []
        var pid = getpid()
        while pid > 1, pids.insert(pid).inserted {
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.stride
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
            guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { break }
            pid = info.kp_eproc.e_ppid
        }
        return pids
    }
}
