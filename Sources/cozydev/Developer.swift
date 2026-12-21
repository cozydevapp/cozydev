import AppKit
import CozyCore
import CryptoKit
import SceneEngine

/// The developer tools, which exist only when cozydev starts with the developer switch, `COZYDEV_DEV=1`
/// (`DeveloperSwitch`): the remote's socket, the reload of `COZYDEV_THEME`'s doc on every change, and the developer
/// view. A launch without the switch never makes one, so it opens no socket, watches no file and shows no menu
/// item or HUD.
///
/// The remote's overrides reach the scene through the plumbing a launch already has: the scene's day starts from
/// `COZYDEV_SCENE_DATE`'s pinned moment and reaches the layers as each frame's date (the engine's `sceneDate`, in
/// place of the doc's pinned date, so it is mapped once a frame), the weather and Kp through the world's inputs over
/// the feed's (and `COZYDEV_WEATHER`'s), the signals over each window's (and `COZYDEV_SCENE_SIGNALS`'), and the
/// events through the doc's `adjustWorld`; the scene's seconds, the motion, the guard's level and the HUD through
/// the engine's knobs. One socket serves the process, and every command applies to every window.
///
/// A doc that does not load at launch leaves the windows in plain ink (`InkContent`) while the doc is watched, and
/// the first good one brings the scene in.
///
/// `COZYDEV_HUD=1` turns the developer view on at launch. A launch with `COZYDEV_SHOT` never shows it unless
/// `COZYDEV_HUD=1` asks, so a shot is the scene alone.
final class DeveloperTools {
    private(set) var overrides = SceneOverrides()
    private let calendar = Calendar.current
    /// The pinned moment as the launch had it, which stands still without a lapse.
    private let pinned: Date?
    /// The pin, and the wall clock's moment it was made, which a pinned date with a lapse runs on from.
    private let pin: SceneClockPin
    private let pinMade: Date
    /// `COZYDEV_SCENE_SATELLITES=1`: the three satellites the offline world has, `studioSatellites`, laid over the
    /// feed's; empty without it. Read only here, where the developer switch is on, so the release app never has them.
    private let satellites: [Satellite: OrbitElements]
    private let feed: WorldFeed
    /// The environment the app was launched with, for the file `restart` reads when no doc is watched.
    private let environment: [String: String]
    private let docURL: URL?
    private let hudAllowed: Bool
    private var engine: SceneEngine?
    /// What the Mac says about motion, for the saving mode `state` says.
    private var system: SystemMotionState?
    private var server: RemoteServer?
    private var watch: FileWatch?
    private var reloads = 0
    /// The bytes of the doc last shown: a file written again with the same bytes, as `watch` does when it starts,
    /// is not reloaded, so the man does not start his walk again for nothing.
    private var shownBytes: Data?
    /// The sha-256 of the bytes last shown, worked out when they are shown and not per `state`.
    private var shownDigest: String?
    /// The last reload that was refused, with the sha-256 of the bytes it refused, so `app start` can tell its own
    /// bake refused from an earlier one.
    private var refused: AppState.Refusal?
    /// The catalogue theme shown and its file, from the launch and every switch; the file is what `restart` reads
    /// when no doc is watched.
    private var shownTheme: String?
    private var shownFile: URL?
    /// Whether the theme shown is the user's own: `state` says so, and `restart` reads its file without a link.
    private var shownOwn = false

    /// The app's one way of making a scene from a doc, which the launch and the theme switcher use too; set by the
    /// app delegate before the first reload can come.
    var makeScene: ((SceneDoc) -> SceneContent)?
    /// The app's one way of changing theme, as the menu's Themes does: nil when the pick was taken, otherwise why
    /// not. Set by the app delegate.
    var pickTheme: ((String) -> String?)?
    /// The app's one way of taking a file into the themes folder, with no question: the adder's `addNow`, which
    /// shows the theme as an add from the menu does. Set by the app delegate.
    var addTheme: ((URL) -> Result<ThemeEntry, ThemeRefusal>)?
    /// The app's one way of making a theme, as the menu's Make Your Own Theme… does: the work folder set up off the
    /// main thread and a tab opened there. What comes of it is logged, as the remote never shows a sheet. Set by the
    /// app delegate.
    var makeTheme: (() -> Void)?
    /// The same for Share Your Theme…: the tab's first message goes to the skill's way of sharing a theme. Set by
    /// the app delegate.
    var shareTheme: (() -> Void)?
    /// The app's one way of giving the terminal a config while it runs: the launch's plan again with one more line
    /// after its defaults, handed to every open terminal. It answers the remote's line. Set by the app delegate.
    var configure: ((_ key: String, _ value: String) -> String)?
    /// The app's one way of writing a settings choice through its store, as the window's controls do. It answers the
    /// remote's line. Set by the app delegate.
    var applySetting: ((_ key: String, _ value: String) -> String)?
    /// The app's one way of showing the settings window on a pane, as cozydev > Settings… does: the window's number,
    /// which a picture of it is taken by, or nil when the window has no such pane yet. Set by the app delegate.
    var showSettings: ((SettingsPane) -> Int?)?
    /// How many of the app's terminals would ask at quit, for `state`. Set by the app delegate.
    var quitAsks: (() -> Int)?
    /// The look's stored colour and tune keys that are set, as text, for `state`. Set by the app delegate.
    var lookState: (() -> [String: String])?
    /// The app's one way of lighting the tab rows' update mark, or putting it out. Set by the app delegate.
    var setUpdateMark: ((UpdateMark) -> Void)?
    /// The update mark's word as it stands (`UpdateMark.word`), for `state`. Set by the app delegate.
    var updateWord: (() -> String?)?
    /// The form each window's update mark shows in, by the number its `WindowState` carries, for `state`. Set by
    /// the app delegate.
    var markForms: (() -> [Int: String])?
    /// The app's one way of putting up one of its alerts by its `dialog` name, over the front window, without
    /// anything that would follow from its buttons: the window's number, or nil for a name it has no alert for. Set
    /// by the app delegate.
    var showDialog: ((String) -> Int?)?
    /// The app's one way of looking at the mounted disk images as its first start from Applications would, asking
    /// nothing and writing nothing: the remote's line. Set by the app delegate.
    var lookAtDisks: (() -> String)?
    /// The app's one way of choosing the scene's place outside the terminal, as its menu does: it answers the
    /// remote's line. Set by the app delegate when the app offers the places; without it the word is refused.
    var chooseSurface: ((SurfaceWord) -> String)?
    /// The remote's `close`: the terminal window in front closed as its close button closes it, and the reply.
    var closeTerminal: (() -> String)?
    var closeTerminalNow: (() -> String)?
    /// A reload or a restart has put a scene in, perhaps in place of the ink a launch waited in: the app starts the
    /// world feed if no scene has asked for it yet.
    var onSceneShown: (() -> Void)?

    /// The tools when the switch is on, else nil.
    static func make(environment: [String: String], feed: WorldFeed, pin: SceneClockPin, made: Date) -> DeveloperTools? {
        guard DeveloperSwitch.isOn(environment: environment) else { return nil }
        return DeveloperTools(environment: environment, feed: feed, pin: pin, made: made)
    }

    private init(environment: [String: String], feed: WorldFeed, pin: SceneClockPin, made: Date) {
        self.feed = feed
        self.environment = environment
        self.pin = pin
        pinMade = made
        pinned = pin.moment(now: made, calendar: .current)
        satellites = environment["COZYDEV_SCENE_SATELLITES"] == "1" ? Self.studioSatellites : [:]
        // Only a doc the environment names is watched: the bundle's Lighthouse does not change under a running app.
        docURL = (environment["COZYDEV_THEME"] ?? "").isEmpty ? nil : SceneFile.url(environment: environment, resources: nil)
        let inShot = !(environment["COZYDEV_SHOT"] ?? "").isEmpty
        hudAllowed = !inShot || environment["COZYDEV_HUD"] == "1"
        overrides.hud = environment["COZYDEV_HUD"] == "1"
        do {
            server = try DeveloperSwitch.openRemote(
                environment: environment, home: FileManager.default.homeDirectoryForCurrentUser, queue: .main
            ) { [weak self] line in
                self?.handle(line) ?? "error: cozydev is quitting"
            }
            if let server { Self.log("cozydev: developer switch on: the remote listens on \(server.path)") }
        } catch {
            Self.log("cozydev: developer switch on, but no remote: \(error)")
        }
    }

    func stop() {
        server?.stop()
        watch?.stop()
    }

    // MARK: The scene's plumbing

    /// Whether the tools watch a doc, so a launch on one that does not load waits for a good one in plain ink.
    var watchesDoc: Bool { docURL != nil }

    /// The scene's day: the remote's, or the world's own.
    private func day(at real: Date = Date()) -> Date {
        overrides.clock.date(real: real, live: liveDate(real))
    }

    /// The world's own day at a moment of the wall clock: `COZYDEV_SCENE_DATE`'s moment, run on at
    /// `COZYDEV_SCENE_LAPSE` when one is given, or that moment.
    private func liveDate(_ real: Date) -> Date {
        guard pin.lapse != 1 else { return pinned ?? real }
        return pin.moment(now: real, calendar: calendar, since: pinMade) ?? real
    }

    /// The scene's day in seconds, the clock the glyph rim's minute is counted on while the remote moves the day.
    var daySeconds: TimeInterval { day().timeIntervalSinceReferenceDate }

    /// The world's inputs, the remote's weather and Kp over the feed's, and `COZYDEV_SCENE_SATELLITES`' satellites
    /// over the feed's.
    var world: () -> WorldInputs {
        { [unowned self] in
            var inputs = overrides.inputs(over: feed.inputs, day: day())
            inputs.satellites.merge(satellites) { _, studio in studio }
            return inputs
        }
    }

    /// The studio's element set for the three satellites (`ShotOptions.satelliteElements`, which the app does not
    /// link): the station's own elements and orbits of Hubble's and Tiangong's real shape at its epoch,
    /// 2026-10-24 05:01 UTC, their node and anomaly chosen so the three stand apart. An orbit is shown only within
    /// `ISSOrbit.maxElementAge` of its epoch, so a case that has one going pins `COZYDEV_SCENE_DATE` within three days
    /// of it.
    static let studioSatellites: [Satellite: OrbitElements] = {
        let epoch = Date(timeIntervalSince1970: 1_792_818_071.149)
        return [
            .iss: OrbitElements(
                epoch: epoch, meanMotion: 15.49030149, eccentricity: 0.00068845, inclination: 51.6335,
                raOfAscNode: 21.6229, argOfPericenter: 302.9098, meanAnomaly: 57.1228, meanMotionDot: 7.8e-5),
            .hubble: OrbitElements(
                epoch: epoch, meanMotion: 15.22, eccentricity: 0.00025, inclination: 28.47, raOfAscNode: 120,
                argOfPericenter: 80, meanAnomaly: 280, meanMotionDot: 1.5e-5),
            .tiangong: OrbitElements(
                epoch: epoch, meanMotion: 15.6, eccentricity: 0.0006, inclination: 41.47, raOfAscNode: 250,
                argOfPericenter: 300, meanAnomaly: 60, meanMotionDot: 1.2e-4),
        ]
    }()

    /// The remote's events, for this doc.
    func adjust(_ scene: DocScene) {
        let doc = scene.doc
        let feed = self.feed
        scene.adjustWorld = { [unowned self] world in
            overrides.adjust(&world, doc: doc, place: overrides.inputs(over: feed.inputs, day: day()).place)
        }
    }

    /// The scene is made: the engine takes the remote's day, seconds and signals, the HUD shows if asked, and the
    /// doc is watched. The day is mapped once a frame and given to the doc as the frame's date, so the doc is made
    /// with no pinned date of its own.
    func start(engine: SceneEngine, system: SystemMotionState) {
        self.engine = engine
        self.system = system
        engine.sceneDate = { [unowned self] real in day(at: real) }
        engine.sceneTime = { [unowned self] t in overrides.clock.time(engine: t) }
        engine.adjustSignals = { [unowned self] signals in overrides.signals(over: signals) }
        engine.allowCapture(
            stateFolder: SessionPolicy.directory(
                environment: environment, home: FileManager.default.homeDirectoryForCurrentUser))
        push()
        if let docURL {
            // A glyph theme may be over format 1's cap, so its bytes are read under its own.
            // Only when the launch showed it: a glyph file that failed to read leaves the app on ink.
            if let head = PlainFile.head(docURL, count: GlyphFile.magic.count, followsLinks: true),
               GlyphFile.isGlyphFile(head) {
                shownBytes = engine.contentIsGlyphs
                    ? try? PlainFile.read(docURL, limit: SceneFile.glyphLimit(of: docURL), followsLinks: true) : nil
            } else {
                shownBytes = try? DocScene.read(docURL)
            }
            shownDigest = shownBytes.map(Self.digest)
            watch = FileWatch(url: docURL) { [weak self] in self?.reload() }
            Self.log("cozydev: developer switch on: reloading \(docURL.path) on every change")
        }
    }

    /// What the launch or a switch shows: the catalogue id (nil for `COZYDEV_THEME`'s doc and for ink), the file
    /// and its bytes as read, and whether it is the user's own theme. `state` says the theme, whether it is own and
    /// the bytes' digest, and `restart` reads the file again. Ink has no file, and leaves what was known of the last
    /// one.
    func shows(theme id: String?, file: URL?, bytes: Data?, own: Bool) {
        shownTheme = id
        if let file {
            shownFile = file
            shownOwn = own
        }
        guard let bytes else { return }
        shownDigest = Self.digest(bytes)
        // The watched doc's bytes, so the watch's next write of the same bytes is no reload.
        if docURL != nil { shownBytes = bytes }
    }

    /// The doc read again, once and with the reader's cap as at launch, through the same reader and validation, and
    /// shown in place; a doc that fails leaves the last good scene and one line.
    private func reload() {
        guard let engine, let docURL else { return }
        let bytes: Data
        do {
            bytes = try DocScene.read(docURL)
        } catch {
            Self.log("cozydev: reload: kept the last scene: \(error)")
            return
        }
        if bytes == shownBytes { return }
        if let line = show(bytes, from: docURL, in: engine) {
            refused = AppState.Refusal(digest: Self.digest(bytes), why: Refused(line: line).reason)
            return
        }
        shownBytes = bytes
        shownDigest = Self.digest(bytes)
        reloads += 1
        onSceneShown?()
        Self.log("cozydev: reloaded \(docURL.path)")
    }

    /// The doc's bytes made into a scene, through the same reader and validation as at launch, by the app's one
    /// way of making a scene (which gives it the remote's world and events): the scene, or the line logged saying
    /// why the last scene stays.
    private func scene(_ bytes: Data, from url: URL) -> Result<SceneContent, Refused> {
        var refused: String?
        let log = { (line: String) in
            refused = line
            Self.log(line)
        }
        guard let doc = SceneFile.reloadDoc(bytes, from: url, log: log) else {
            return .failure(Refused(line: refused ?? "cozydev: reload: kept the last scene: \(url.path)"))
        }
        guard let makeScene else {
            let line = "cozydev: reload: kept the last scene: \(url.path): the app has no way to make a scene"
            Self.log(line)
            return .failure(Refused(line: line))
        }
        return .success(makeScene(doc))
    }

    /// Why a doc was not shown: the line logged.
    private struct Refused: Error {
        var line: String
        /// The line without the reload's own prefix, for a restart's reply.
        var reason: String {
            let prefix = "cozydev: reload: kept the last scene: "
            return line.hasPrefix(prefix) ? String(line.dropFirst(prefix.count)) : line
        }
    }

    /// The scene put in place in every window; the line logged when it cannot be prepared.
    private func replace(_ content: SceneContent, from url: URL, in engine: SceneEngine) -> Refused? {
        do {
            try engine.replace(content: content)
            return nil
        } catch {
            let line = "cozydev: reload: kept the last scene: \(url.path): \(error)"
            Self.log(line)
            return Refused(line: line)
        }
    }

    /// The doc's bytes shown in place in every window. Nil when they are shown; otherwise the line logged saying
    /// why the last scene stays.
    private func show(_ bytes: Data, from url: URL, in engine: SceneEngine) -> String? {
        switch scene(bytes, from: url) {
        case .failure(let refused): return refused.line
        case .success(let content): return replace(content, from: url, in: engine)?.line
        }
    }

    /// `restart`: the scene made again from the doc last shown, or, with no watched doc, from the theme's file last
    /// shown (Lighthouse's when none was), so the man starts over, and the scene's own world with him; then the overrides'
    /// restart, so the scene's seconds count from 0. The overrides are restarted before the new scene goes in, so a still window,
    /// which draws it at once, draws it at 0 s. It is no reload, so it is not counted as one. A doc that does not
    /// read or prepare leaves the scene, the clock and the overrides as they were, and says why.
    private func restart() -> String {
        let now = Date()
        guard let engine else {
            overrides.apply(.restart, at: RemoteMoment(real: now, live: liveDate(now), engine: 0), calendar: calendar)
            return "ok restarted (no scene: the windows show plain ink)"
        }
        // A glyph theme is read once, when the app starts, and its file is no doc: the scene stays, and the clock's
        // restart sends its ticks back to 0, which starts each view's player and each field's flow again.
        let shown = (engine.content as? LoadedScene)?.content ?? engine.content
        if shown is GlyphScene || shown is GlyphFormScenes {
            let said = overrides.apply(
                .restart, at: RemoteMoment(real: now, live: liveDate(now), engine: engine.now()), calendar: calendar)
            push()
            engine.refresh()
            return "ok \(said)"
        }
        let bytes: Data
        let url: URL
        if let docURL {
            url = docURL
            do {
                bytes = try shownBytes ?? DocScene.read(docURL)
            } catch {
                return "error: restart: the scene stays as it was: \(error)"
            }
        } else {
            guard let file = shownFile ?? SceneFile.url(environment: environment, resources: Bundle.main.resourceURL)
            else {
                return "error: restart: the scene stays as it was: no theme to read (no resources folder)"
            }
            url = file
            do {
                // Read by the way its kind is read, as `SceneFile.read` reads an entry: an own theme's file never
                // through a link, a bundled one's as before.
                bytes = try shownOwn ? DocScene.read(file, followsLinks: false) : DocScene.read(file)
            } catch {
                return "error: restart: the scene stays as it was: \(error)"
            }
        }
        let content: SceneContent
        switch scene(bytes, from: url) {
        case .failure(let refused): return "error: restart: the scene stays as it was: \(refused.reason)"
        case .success(let made): content = made
        }
        let before = overrides
        let said = overrides.apply(
            .restart, at: RemoteMoment(real: now, live: liveDate(now), engine: engine.now()), calendar: calendar)
        push()
        if let refused = replace(content, from: url, in: engine) {
            overrides = before
            push()
            return "error: restart: the scene stays as it was: \(refused.reason)"
        }
        // The watched doc read here, with nothing shown before, is shown now: the watch's next write of the same
        // bytes is no reload.
        if docURL != nil { shownBytes = bytes }
        shownDigest = Self.digest(bytes)
        engine.refresh()
        onSceneShown?()
        return "ok \(said)"
    }

    // MARK: The remote

    private func handle(_ line: String) -> String {
        let command: RemoteCommand
        do {
            command = try RemoteCommand.parse(line, calendar: calendar)
        } catch {
            return "error: \(error)"
        }
        if command == .hud(true), !hudAllowed {
            return "error: a COZYDEV_SHOT launch shows no developer view unless COZYDEV_HUD=1 asks"
        }
        if command == .state {
            let now = Date()
            return state(at: RemoteMoment(real: now, live: liveDate(now), engine: engine?.now() ?? 0))
        }
        if command == .restart { return restart() }
        // Answered when the pick is taken, not when the switch is done: `state` says what is shown.
        if case .theme(let id) = command {
            guard let pickTheme else { return "error: theme: there is no scene engine" }
            if let why = pickTheme(id) { return "error: theme: \(why)" }
            return "ok theme \(id)"
        }
        // Judged and written here on the main thread, since the remote answers in the call; the switch to it is
        // answered when it is taken, as `theme <id>` is.
        if case .themeAdd(let path) = command {
            guard let addTheme else { return "error: theme add: the app takes no themes" }
            switch addTheme(URL(fileURLWithPath: path)) {
            case .success(let entry): return "ok theme add \(entry.id)"
            case .failure(let refusal):
                let more = refusal.more > 0 ? " (and \(refusal.more) more)" : ""
                return "error: theme add: \(refusal.file): \(refusal.reason)\(more)"
            }
        }
        // Answered at once: the folder is written on the app's own queue, and what comes of it is logged.
        if command == .themeMake {
            guard let makeTheme else { return "error: theme make: the app makes no themes" }
            makeTheme()
            return "ok theme make"
        }
        if command == .themeShare {
            guard let shareTheme else { return "error: theme share: the app shares no themes" }
            shareTheme()
            return "ok theme share"
        }
        // Answered here: the mark is the tab row's, not the scene's.
        if case .update(let mark) = command {
            guard let setUpdateMark else { return "error: update: the app has no update mark" }
            setUpdateMark(mark)
            return "ok update \(mark.word ?? "off")"
        }
        // Answered here: an alert is the app's, not the scene's.
        if case .dialog(let name) = command {
            guard let showDialog else { return "error: dialog: the app has no alerts" }
            guard let number = showDialog(name) else { return "error: dialog: the app has no alert called \(name)" }
            return "ok dialog \(name) window \(number)"
        }
        // Answered here, in the call: the disks are the Mac's, not the scene's.
        if command == .diskLook {
            guard let lookAtDisks else { return "error: disk look: the app looks at no disks" }
            return lookAtDisks()
        }
        if case .setting(let key, let value) = command {
            guard let applySetting else { return "error: setting: the app takes no settings" }
            return applySetting(key, value)
        }
        if case .settings(let pane) = command {
            guard let showSettings else { return "error: settings: the app has no settings window" }
            guard let number = showSettings(pane) else { return "error: settings: the window has no \(pane.rawValue) pane yet" }
            return "ok settings \(pane.rawValue) window \(number)"
        }
        // Answered here: it acts on the terminals, not on the scene.
        if case .config(let key, let value) = command {
            guard let configure else { return "error: config: the app takes no config" }
            return configure(key, value)
        }
        // Answered here: the place is the app's, not the scene's.
        if case .surface(let word) = command {
            guard let chooseSurface else { return "error: surface: the app shows no scene outside the terminal" }
            return chooseSurface(word)
        }
        // Answered here: it closes a terminal window, which is the app's, not the scene's.
        if command == .close {
            return closeTerminal?() ?? "error: close: there is no terminal window"
        }
        if command == .closeNow {
            return closeTerminalNow?() ?? "error: close now: there is no terminal window"
        }
        // Answered here, as `state` is: they act on a window, not on the scene.
        if command == .front { return front() }
        if case .size(let width, let height, let window) = command { return size(width: width, height: height, window: window) }
        if case .move(let dx, let dy, let window) = command { return move(dx: dx, dy: dy, window: window) }
        // Answered before the overrides, as `state` is: the general path's refresh would redraw every layer.
        if case .frames(let count, let view) = command {
            return engine?.capture(frames: count, view: view) ?? "error: no scene: the windows show plain ink"
        }
        if command == .reset { engine?.endCapture("reset") }
        let moment = RemoteMoment(real: Date(), live: liveDate(Date()), engine: engine?.now() ?? 0)
        let said = overrides.apply(command, at: moment, calendar: calendar)
        guard command != .status else { return "ok " + status(at: moment) }
        // The last frame made before the word reached the engine: a still window's refresh draws the frame that sees
        // the word at once, so the tick is read before anything is pushed or refreshed.
        let madeBefore = engine?.madeTick
        push()
        guard let engine else { return "ok \(said) (no scene: the windows show plain ink)" }
        engine.refresh()
        // A still or seldom drawn window draws the frame that sees the word in the refresh itself, perhaps long after
        // its last one: the step then lands on that frame. A moving window's next frame is the link's.
        let madeAfter = engine.madeTick
        let afterTick = madeAfter != madeBefore ? madeAfter.map { $0 - 1 } : madeBefore
        // The scene second it was taken at, so a staging's tool run puts it where the app's frames do.
        return RemoteReply.taken("ok \(said)", at: overrides.clock.time(engine: moment.engine), afterTick: afterTick)
    }

    /// The overrides the engine holds itself.
    private func push() {
        guard let engine else { return }
        engine.forcedMotion = overrides.motion
        engine.forcedLevel = overrides.guardLevel
        engine.rateCap = overrides.rate
        engine.daySpeed = overrides.clock.isPaused ? 1 : overrides.clock.speed
        engine.hud = overrides.hud && hudAllowed
        engine.caption = overrides.caption
    }

    private func status(at moment: RemoteMoment) -> String {
        var words = [overrides.status(at: moment, calendar: calendar)]
        if let engine {
            words.append("level=\(SceneOverrides.name(engine.forcedLevel ?? engine.guardLevel))")
            words.append("guards=\(SceneOverrides.name(engine.guardLevel))")
            words.append("layers=\(engine.content.layers.count)")
            if engine.content is InkContent { words.append("scene=waiting") }
        } else {
            words.append("scene=none")
        }
        words.append("doc=\(docURL?.path ?? "bundled")")
        words.append("reloads=\(reloads)")
        return words.joined(separator: " ")
    }

    /// The app's state on one line: the scene's seconds and day, the guard's level as `status` names it, the
    /// caption, the doc and the reloads, and every window as it last drew. Like `status`, it changes nothing and
    /// redraws nothing.
    private func state(at moment: RemoteMoment) -> String {
        let forms = markForms?() ?? [:]
        var windows = engine?.windowStates() ?? []
        for i in windows.indices { windows[i].mark = forms[windows[i].number] }
        let app = AppState(
            seconds: overrides.clock.time(engine: moment.engine), day: day(at: moment.real),
            level: engine.map { SceneOverrides.name($0.forcedLevel ?? $0.guardLevel) } ?? "none",
            guards: engine.map { SceneOverrides.name($0.guardLevel) } ?? "none", caption: overrides.caption,
            doc: docURL?.path ?? "bundled", reloads: reloads, windows: windows, digest: shownDigest,
            saving: system?.inputs.saving.rawValue, refused: refused, theme: shownTheme,
            own: shownTheme != nil && shownOwn ? true : nil, quitAsks: quitAsks?(),
            look: lookState?(), update: updateWord?())
        do {
            return "ok " + (try app.line())
        } catch {
            return "error: the state could not be written: \(error)"
        }
    }

    // MARK: The window

    /// `front`: the app is activated and the lowest-numbered window ordered in front of every other app's, so it is
    /// seen whichever app was in front. macOS may still keep another app active; the window is in front either way.
    /// A locked screen, or a window that is still not shown, is an error, never an `ok` for nothing. `size` needs no
    /// such refusal: the frame is set and read back whether the screen is locked or not.
    private func front() -> String {
        // Without a number, the lowest-numbered terminal window: a surface restored before it does not stand in.
        guard let (number, view) = engine?.view(numbered: nil, kind: .terminal), let window = view.window else {
            return "error: front: there is no window"
        }
        if let refusal = Self.notOrdinary(view, number: number, word: "front") { return refusal }
        // Read when the word arrives: a locked screen shows no app in front.
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        if let refusal = WindowRefusal.front(session: session) { return refusal }
        NSApp.unhide(nil)
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        guard window.isVisible else { return "error: front: the window is not shown" }
        return "ok front (window \(number))"
    }

    /// `size`: the window made so that its scene is `width` × `height` points, its top left corner kept. A window in
    /// full screen keeps its size and says so.
    private func size(width: Int, height: Int, window number: Int?) -> String {
        guard let (number, view) = engine?.view(numbered: number, kind: number == nil ? .terminal : nil),
              let window = view.window
        else {
            return "error: size: there is no window\(number.map { " \($0)" } ?? "")"
        }
        if let refusal = Self.notOrdinary(view, number: number, word: "size") { return refusal }
        if window.styleMask.contains(.fullScreen) { return "error: size: the window is full screen" }
        // The scene fills the window's content, the title bar included; the frame grows by what the scene lacks.
        let scene = view.bounds.size
        var frame = window.frame
        let wider = CGFloat(width) - scene.width, taller = CGFloat(height) - scene.height
        frame.size.width += wider
        frame.size.height += taller
        frame.origin.y -= taller
        window.setFrame(frame, display: true)
        // A scene window sized by the remote was not left there by hand: its frame is not kept for the next start.
        (window.delegate as? SceneWindowSurface)?.frameLaidByTheApp()
        let now = view.bounds.size
        guard now == CGSize(width: width, height: height) else {
            return "error: size: the window's scene is \(Int(now.width))x\(Int(now.height)) points, not \(width)x\(height)"
        }
        return "ok size \(width)x\(height) (window \(number))"
    }

    /// `move`: the window shifted `dx` points right and `dy` down with its size kept, as a drag by its title bar
    /// moves it. A window in full screen stays where it is and says so.
    private func move(dx: Int, dy: Int, window number: Int?) -> String {
        guard let (number, view) = engine?.view(numbered: number, kind: number == nil ? .terminal : nil),
              let window = view.window
        else {
            return "error: move: there is no window\(number.map { " \($0)" } ?? "")"
        }
        if let refusal = Self.notOrdinary(view, number: number, word: "move") { return refusal }
        if window.styleMask.contains(.fullScreen) { return "error: move: the window is full screen" }
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: window.frame.origin.x + CGFloat(dx), y: window.frame.origin.y - CGFloat(dy)))
        // A window moved by the remote was not left there by hand: its frame is not kept for the next start.
        (window.delegate as? SceneWindowSurface)?.frameLaidByTheApp()
        guard window.frame.size == size else { return "error: move: the window changed its size as it moved" }
        return "ok move \(dx),\(dy) (window \(number))"
    }

    /// The refusal of a word that acts on an ordinary window, for a view whose surface is none: a panel or a
    /// background lays itself out where its place says.
    private static func notOrdinary(_ view: SceneView, number: Int, word: String) -> String? {
        switch view.kind {
        case .terminal, .window: return nil
        case .panel, .background: return "error: \(word): view \(number) is a \(view.kind.rawValue): its size is its own"
        }
    }

    // MARK: The menu

    var isHUDShown: Bool { overrides.hud && hudAllowed }

    /// Whether View > Developer View can do anything: not in a `COZYDEV_SHOT` launch without `COZYDEV_HUD=1`.
    var canShowHUD: Bool { hudAllowed }

    /// View > Developer View.
    func toggleHUD() {
        guard hudAllowed else { return }
        let now = Date()
        overrides.apply(.hud(!overrides.hud), at: RemoteMoment(real: now, live: liveDate(now), engine: engine?.now() ?? 0))
        push()
    }

    private static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private static func log(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }
}
