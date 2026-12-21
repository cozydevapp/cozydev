import AppKit
import CozyCore
import SceneEngine
import TerminalKit

final class AppDelegate: NSObject, NSApplicationDelegate, TerminalAppDelegate, TerminalWindowOwner, TerminalMenuActions, NSMenuItemValidation {
    private var terminal: TerminalApp!
    /// Makes the terminal's Ghostty config, at launch and at every reload.
    private var configSource: ConfigSource!
    /// What the config's trouble said last, so the same lines are not said twice.
    private var configTrouble = ConfigTrouble()
    /// Where the settings window's choices live: the person's defaults, or the process's own for a run with its own state.
    private(set) lazy var store = SettingsStore(
        defaults: .standard, runOnly: SettingsStore.runOnly(environment: ProcessInfo.processInfo.environment))
    /// The settings window, made the first time it is shown.
    private var settingsWindow: SettingsWindowController?
    /// Hears `motion` and `saving` for the scene's state, which a run-only store's write never reaches by itself.
    private var motionWatch: AnyObject?
    /// Hears the window's font, size and thickness, which open tabs take through a reload of the config.
    private var textWatch: AnyObject?
    /// What the scenes follow (`SceneSourceSetting`): the work day and the garden follow it too.
    private var sourceWatch: AnyObject?
    /// A dragged control reloads a few times a second, never on a repeating timer.
    private var textPace = ReloadPace(least: 0.2)
    /// Hears the look's shadow and sky per part of the day, which the scene takes at its own pace.
    private var tuneWatch: AnyObject?
    /// A dragged slider is taken a few times a second, never on a repeating timer.
    private var tunePace = ReloadPace(least: 0.2)
    /// The scene every window shows and what the Mac says about motion, or
    /// nil when there is no scene: the windows then show plain ink.
    private var scene: (engine: SceneEngine, system: SystemMotionState)?
    /// The weather, Kp and the ISS from the network, which the scene reads every tick. It is started when a scene
    /// that is not ink is first shown, at launch or at a switch: only a scene asks for the world.
    private var feed: WorldFeed?
    private var feedStarted = false
    /// Asks for the Mac's location a few seconds after the first frame, and keeps the place it gives.
    private var placeAsker: PlaceAsker?
    /// Asks once, at the first start from Applications, to eject the disk image cozydev came from; the place
    /// question waits for its answer.
    private lazy var diskAsker = DiskAsker(store: store, window: { [weak self] in self?.frontTerminalWindow })
    /// The themes the bundle ships, which cozydev > Themes offers, and the user's own as far as they are known.
    private(set) var catalog = ThemeCatalog(folder: nil)
    /// The user's own themes: `themes/` in the state folder, which `COZYDEV_STATE_DIR` moves.
    var ownFolder: ThemeFolder {
        ThemeFolder(stateDirectory: SessionPolicy.directory(
            environment: ProcessInfo.processInfo.environment, home: FileManager.default.homeDirectoryForCurrentUser))
    }
    /// The user's own themes as read off the main thread, which keep `catalog.own`; nil in a launch that does not
    /// read the folder: one where `COZYDEV_THEME` names the doc, or one that does not remember the choice.
    private(set) var ownThemes: OwnThemes?
    /// Whether a reading of the folder has been asked for: the first comes after the first frame, or at the Themes
    /// menu's first opening when that is sooner.
    private var ownThemesAsked = false
    /// Takes files into the themes folder, one at a time: the one way in for the remote and for every way a person
    /// adds a theme. Made at its first use, after the launch has read the bundled catalogue.
    private(set) lazy var adder: ThemeAdder = {
        let adder = ThemeAdder(
            folder: ownFolder, bundled: Set(catalog.entries.map(\.id)), environment: ProcessInfo.processInfo.environment,
            pinned: themePinned, gate: { FlashGate.refusal(for: $0) })
        adder.onAdded = { [weak self] entry, kind in self?.added(entry, kind: kind) }
        // A person's adds ask in a sheet; the remote's `addNow` never asks.
        adder.ask = { [weak self] addition, answer in
            guard let self else { return answer(false) }
            self.askToAdd(addition, answer: answer)
        }
        adder.tell = { [weak self] refusal, seen in
            guard let self else { return seen() }
            self.tellRefused(refusal, seen: seen)
        }
        return adder
    }()
    /// The work folder is written here, off the main thread and one click at a time: a second click waits for the
    /// first, and then finds the folder current.
    private let studioQueue = DispatchQueue(label: "io.cozydev.studio")
    /// What the work folder is written from, read once the bundled catalogue is: nil when the bundle carries no
    /// studio, and Make Your Own Theme… is greyed. Only the five's sources are in the studio: a shared theme ships
    /// its scene file alone, so it is never written to the work folder.
    private lazy var studioSource: StudioFolder.Source? = {
        guard let resources = Bundle.main.resourceURL else { return nil }
        let tool = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/cozydev-theme")
        return StudioFolder.Source(
            resources: resources, tool: tool, bundled: catalog.entries.filter { !$0.community }.map(\.id))
    }()
    /// With the developer switch on, a script run in place of the bundle's `make-theme.sh`, so a test never starts
    /// the real Claude Code.
    static let makeThemeScriptVariable = "COZYDEV_MAKE_THEME_SCRIPT"
    /// The same for the bundle's `share-theme.sh`, read with the developer switch on only.
    static let shareThemeScriptVariable = "COZYDEV_SHARE_THEME_SCRIPT"
    /// The theme the user picked, kept for the next launch.
    private var themeChoice: ThemeChoiceStore?
    /// Changes every window's scene to a catalogue theme, through a dip to ink; nil without a scene engine.
    private var switcher: ThemeSwitcher?
    /// Whether a theme that could not be shown is said in a sheet on the front window: only in a plain launch. Any
    /// other launch, the developer switch's included, writes one line on stderr, so the remote is never blocked and
    /// a shot never holds a sheet.
    private var saysInSheets = false
    /// What is to be said in a sheet before the first window is open.
    private var unsaid: [(message: String, detail: String?)] = []
    /// Files opened from Finder or the Dock icon before the launch has finished, which come to the adder at its end;
    /// nil once it has.
    var openedBeforeLaunch: [URL]? = []
    /// The remote, the reload and the developer view, with COZYDEV_DEV=1 only.
    private(set) var developer: DeveloperTools?
    /// The theme was named at launch, by `COZYDEV_THEME` or by the stored preview (`PreviewMode`): no pick from the
    /// Themes menu or the remote is taken, and nothing is added to the themes folder.
    private(set) var themePinned = false
    /// The stored preview named the theme at launch (no `COZYDEV_THEME` stood over it), whether or not it read.
    private(set) var previewing = false
    /// The stored preview shown at launch, read once there; nil without one, or when it did not read.
    private(set) var previewShown: URL?
    /// Whether the app offers the surfaces outside the terminal: with the developer tools on, or a preview shown.
    var surfacesOffered: Bool { developer != nil || previewShown != nil }
    private var rim = RimFollower()
    /// The Look pane's model, made with the settings window.
    private var lookModel: LookModel?
    private var controllers: [TerminalWindowController] = []
    private var session: SessionStore!
    // Made with the delegate, before launch ends, so that it is the
    // notification center's delegate when a click launches cozydev.
    let notifier = Notifier()
    /// The agent of every tab, from the programs' reports.
    let agents = AgentStore()
    /// The update mark every window's tab row shows; each window follows it for as long as it lives.
    let marks = UpdateMarkBoard()
    /// The day's garden: every commit an agent makes in any tab of any window, until 06:00. Kept beside the
    /// session, and saved by the launches that save the session (`SessionPolicy`). The calendar follows the Mac's
    /// time zone as it changes.
    let garden: GardenStore = {
        let environment = ProcessInfo.processInfo.environment
        return GardenStore(
            directory: SessionPolicy.directory(
                environment: environment, home: FileManager.default.homeDirectoryForCurrentUser),
            saves: SessionPolicy(arguments: CommandLine.arguments, environment: environment).saves,
            calendar: .autoupdatingCurrent)
    }()
    /// Fires at the next 06:00, when the garden is gone.
    private var gardenTimer: Timer?
    /// The work day: the hours any tab of any window worked since the day's first work after 06:00. Kept beside
    /// the garden, and saved by the launches that save the session.
    let workDay: WorkDayStore = {
        let environment = ProcessInfo.processInfo.environment
        return WorkDayStore(
            directory: SessionPolicy.directory(
                environment: environment, home: FileManager.default.homeDirectoryForCurrentUser),
            saves: SessionPolicy(arguments: CommandLine.arguments, environment: environment).saves,
            calendar: .autoupdatingCurrent)
    }()
    /// The sessions at work when the work day last heard them, each with the moment its turn's work began: one new
    /// to it, or one whose work began again, is a start. A tab's id, or with every agent followed a session's key.
    private var workingTabs: [String: Date?] = [:]
    /// Today's commits made outside any tab while the scenes follow every agent or a place outside the terminal is
    /// chosen, under any theme, in a file of their own beside the garden: a glyph scene's garden grows by them, the
    /// man's never does.
    let outsideGarden: OutsideCommitsStore = {
        let environment = ProcessInfo.processInfo.environment
        return OutsideCommitsStore(
            directory: SessionPolicy.directory(
                environment: environment, home: FileManager.default.homeDirectoryForCurrentUser),
            saves: SessionPolicy(arguments: CommandLine.arguments, environment: environment).saves,
            calendar: .autoupdatingCurrent)
    }()

    var outsideCommits: Int { outsideGarden.commits }

    /// The scene's places outside the terminal, made when the app offers them and there is a scene engine.
    private(set) var host: SurfaceHost?
    /// The app's one reader of the window list, made with the host.
    private var windowList: WindowListReader?
    /// Side by side, made with the host; offered only with the developer tools and its stored switch.
    private var sideBySide: SideBySideCommand?

    /// Whether a place outside the terminal is chosen, shown or kept under a theme that is no glyph theme.
    private var placeChosen: Bool { host.map { $0.choice.place != .off } ?? false }
    /// Whether the last window that closed was a terminal window: AppKit asks whether to quit after any last window,
    /// and only a terminal window's close may quit (a surface let go of by Off leaves the app in the menu bar).
    private var lastClosedWasTerminal = true
    /// Hears every window's close as it begins, before AppKit asks whether to quit.
    private var closeObserver: NSObjectProtocol?

    /// The launch has opened what it opens: from here what is said has its own alert when no terminal window is open.
    private var launchDone = false
    /// The menu bar's icon, made at launch only beside the host.
    private var statusItem: StatusItem?

    /// Whether the Dock icon can go and come back cleanly: ruling P1 of the scene-outside pass (2026-12-17), whose
    /// probe switched an app between `.regular` and `.accessory` and found its menu bar, windows and status item kept
    /// each way. Were it false, cozydev would keep its icon always (`AppLife.dockIcon`).
    static let dockSwitchIsClean = true

    /// Whether the work day and the garden count every session (`SceneCompose.countsEverySession`).
    var countsEverySession: Bool {
        SceneCompose.countsEverySession(
            source: SceneSourceSetting.source(store.defaults), placeChosen: placeChosen,
            glyphs: scene?.engine.contentIsGlyphs == true)
    }

    /// Whether a commit outside any tab is stored: the scenes follow every agent or a place is chosen, whatever the
    /// theme, so a garden that turns to glyphs later the same day has them.
    private var storesOutsideCommits: Bool {
        SceneSourceSetting.source(store.defaults) == .all || placeChosen
    }

    /// The app's scene became another theme: the work day may follow other sessions now.
    func sceneContentChanged() { workMayHaveChanged() }
    /// The Mac sleeps: no tab works for the work day until it wakes.
    private var asleep = false
    /// Saves the work day once a minute while a tab works.
    private var workDayTimer: Timer?
    /// cozydev's hooks in Claude Code's settings: the one sheet, and the settings window's switches.
    private lazy var hooks = HookInstaller(store: store)
    /// When the hooks' offer may come: at a tab's first finish.
    private var offerMoment = HookOfferMoment()
    /// Sparkle's updater, or nil when the bundle names no feed.
    private var updates: Updates?
    /// The move to Applications that the update mark and Check for Updates… make from a disk.
    private lazy var move = MoveToApplications(
        window: { [weak self] in self?.frontTerminalWindow },
        needsConfirmQuit: { [weak self] in self?.terminal.needsConfirmQuit ?? false })

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = store
        // Nothing fills the URL cache any more; what an earlier version kept there is dropped once. A run with its
        // own state shares the daily app's cache folder and leaves it alone.
        if !SettingsStore.runOnly(environment: ProcessInfo.processInfo.environment) {
            URLCache.shared.removeAllCachedResponses()
        }
        // Every fetch the app makes (the weather, the sky, the feed) keeps nothing on disk and takes no cookies, the
        // same in a development package as in one that is given out. Before anything is fetched.
        URLCache.shared = URLCache(memoryCapacity: 4 << 20, diskCapacity: 0)
        HTTPCookieStorage.shared.cookieAcceptPolicy = .never
        let environment = ProcessInfo.processInfo.environment
        Debug.applyFireflySwitches()
        let source = ConfigSource(
            environment: environment, home: FileManager.default.homeDirectoryForCurrentUser,
            cliArgs: Self.configArguments, store: store)
        configSource = source
        let config = source.make()
        for line in source.trouble {
            FileHandle.standardError.write(Data("cozydev config: \(line)\n".utf8))
        }

        terminal = TerminalApp(config: config)
        terminal.delegate = self

        // The rim follows the scene's day, unless COZYDEV_RIM fixes it.
        let feed = WorldFeed(
            store: store,
            cacheURL: SessionPolicy.directory(
                environment: environment, home: FileManager.default.homeDirectoryForCurrentUser
            ).appendingPathComponent("world.json"),
            net: WorldFetch(offline: Debug.worldOffline))
        self.feed = feed
        placeAsker = PlaceAsker(feed: feed)
        let developer = DeveloperTools.make(environment: environment, feed: feed, pin: Debug.pin, made: Debug.pinMade)
        self.developer = developer
        saysInSheets = SessionPolicy(arguments: CommandLine.arguments, environment: environment).saves && developer == nil
        developer?.onSceneShown = { [weak self] in
            self?.startFeed()
            self?.lookModel?.themeChanged()
        }
        developer?.pickTheme = { [weak self] id in
            guard let self else { return "cozydev is quitting" }
            return self.pickTheme(id)
        }
        showLaunchScene(feed: feed, environment: environment, developer: developer)
        // After the launch scene, which reads the bundled catalogue the adder is made with.
        developer?.addTheme = adder.addNow
        developer?.makeTheme = { [weak self] in self?.makeTheme(askedByRemote: true) }
        developer?.shareTheme = { [weak self] in self?.makeTheme(sharing: true, askedByRemote: true) }
        motionWatch = store.observe(["motion", "saving"]) { [weak self] _ in
            guard Thread.isMainThread else {
                DispatchQueue.main.async { self?.scene?.system.settingsChanged() }
                return
            }
            self?.scene?.system.settingsChanged()
        }
        scene?.engine.tune = store.look.tune
        tuneWatch = store.observe(LookValues.tuneKeys) { [weak self] _ in
            guard Thread.isMainThread else {
                DispatchQueue.main.async { self?.askTune() }
                return
            }
            self?.askTune()
        }
        textWatch = store.observe(["fontFamily", "fontSize", "fontThicken"] + LookValues.colorKeys) { [weak self] _ in
            guard Thread.isMainThread else {
                DispatchQueue.main.async { self?.askTextReload() }
                return
            }
            self?.askTextReload()
        }
        developer?.applySetting = { [weak self] key, value in
            guard let self else { return "error: cozydev is quitting" }
            // The city goes the way the pane's field sends it, so the scene follows.
            if key == "city", let feed = self.feed {
                feed.setCity(value)
                return "ok setting \(key) \(value)"
            }
            // A colour goes the way the pane's well sends it, through the gate.
            if let role = LookRole.allCases.first(where: { $0.key == key }) { return self.setLook(role, value) }
            if key == SceneSourceSetting.key, SceneSourceSetting.Source(rawValue: value) == nil {
                return "error: setting: \(key) takes tabs or all, not \(value)"
            }
            if key == LookValues.partKey, DayPart(rawValue: value) == nil {
                return "error: setting: \(key) takes dawn, day, dusk or night, not \(value)"
            }
            // A part's sky or shadow outside its range would be stored and then left out by the reader.
            if LookValues.tuneKeys.contains(key) {
                let range = key.hasPrefix("lookSky") ? LookValues.skyRange : LookValues.shadowRange
                guard let number = Double(value), number.isFinite, range.contains(number) else {
                    return "error: setting: \(key) takes a number in \(range.lowerBound)...\(range.upperBound), not \(value)"
                }
            }
            self.store.set(RemoteCommand.settingValue(key: key, value), for: key)
            return "ok setting \(key) \(value)"
        }
        developer?.showSettings = { [weak self] pane in
            guard let settings = self?.settings(), settings.show(pane: pane) else { return nil }
            return settings.window?.windowNumber
        }
        developer?.configure = { [weak self] key, value in
            guard let self else { return "error: cozydev is quitting" }
            return self.configure(key: key, value: value, environment: environment)
        }
        developer?.quitAsks = { [weak self] in self?.terminal.surfacesAskingAtQuit ?? 0 }
        developer?.lookState = { [weak self] in self?.store.look.texts ?? [:] }
        developer?.setUpdateMark = { [weak self] mark in self?.marks.set(mark) }
        developer?.updateWord = { [weak self] in self?.marks.mark.word }
        developer?.markForms = { [weak self] in self?.markForms() ?? [:] }
        developer?.showDialog = { [weak self] name in
            guard let self else { return nil }
            if let alert = MoveToApplications.Alert(dialog: name) {
                self.move.show(alert)
            } else if let sheet = DiskAsker.Sheet(dialog: name) {
                self.diskAsker.show(sheet)
            } else {
                return nil
            }
            return self.frontTerminalWindow?.windowNumber ?? 0
        }
        developer?.closeTerminal = { [weak self] in
            guard let window = self?.frontTerminalWindow else { return "error: close: there is no terminal window" }
            // As the close button: a window whose program would be ended asks first.
            window.performClose(nil)
            return "ok close"
        }
        developer?.closeTerminalNow = { [weak self] in
            guard let self, let window = self.frontTerminalWindow else {
                return "error: close now: there is no terminal window"
            }
            // The last terminal window with no place chosen would end the app with it: refused, not quit.
            if self.controllers.filter({ !$0.isClosed }).count <= 1,
               AppLife.quitsAfterLastWindow(setting: self.terminal.quitAfterLastWindowClosed, placeChosen: self.placeChosen) {
                return "error: close now: the last terminal window with no place chosen would quit the app"
            }
            // Past the question the close button asks: the window's programs are ended with it.
            window.close()
            return "ok close now"
        }
        developer?.lookAtDisks = {
            let look = DiskAsker.look()
            return "ok disk \(look.images.count) images, \(look.ours.count) ours, "
                + String(format: "%.1f", look.seconds * 1000) + " ms"
        }
        if let alpha = Debug.rimAlpha {
            terminal.setGlyphRim(alpha: alpha)
        } else {
            scene?.engine.onTextRim = { [weak self] wanted in self?.followRim(wanted) }
        }

        agents.onChange = { [weak self] tabs in self?.agentsChanged(tabs) }
        agents.onDrop = { [weak self] in self?.writeAgentStatsSoon() }
        agents.onReading = { [weak self] in self?.writeAgentStatsSoon() }
        agents.onCommit = { [weak self] _ in self?.committed() }
        agents.onOutsideChange = { [weak self] in self?.outsideChanged() }
        agents.onOutsideCommit = { [weak self] in self?.outsideCommitted() }
        agents.onClock = { [weak self] in
            guard let self else { return }
            for controller in self.controllers { controller.clockTurned() }
            self.host?.signalsMayHaveChanged(numbersOnly: true)
        }
        // The windows follow the setting themselves; the work day counts afresh at once.
        sourceWatch = store.observe([SceneSourceSetting.key]) { [weak self] _ in
            guard Thread.isMainThread else {
                DispatchQueue.main.async { self?.workMayHaveChanged() }
                return
            }
            self?.workMayHaveChanged()
        }
        agents.onTyped = { [weak self] in
            guard let self else { return }
            for controller in self.controllers { controller.typedChanged() }
        }
        // Back at the Mac after twenty minutes away: the man waves in every window whose scene moves.
        scene?.engine.onReturn = { [weak self] in
            guard let self else { return }
            let now = Date()
            for controller in self.controllers { controller.welcome(at: now) }
            self.host?.welcome(at: now)
        }
        scheduleGardenTurn()
        // The timer is set for a moment on the wall clock as it was: when the clock or the time zone is changed,
        // 06:00 is somewhere else. The app observes for its whole life, so the tokens are not kept.
        for name in [NSNotification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.gardenMayHaveTurned()
                if name == .NSSystemTimeZoneDidChange { self?.feed?.timeZoneChanged() }
            }
        }
        agents.foregroundPID = { [weak self] tab in
            self?.controllers.lazy.compactMap { $0.surfaces[tab] }.first?.foregroundPID
        }
        // The hooks' socket listens whether or not hooks are installed: it is
        // idle until a line comes.
        agents.listen(at: AgentStore.socketPath)
        hooks.refreshHelperIfInstalled()
        agents.tabForegroundPIDs = { [weak self] in
            self?.controllers.filter { !$0.isClosed }.flatMap { $0.surfaces.values.compactMap(\.foregroundPID) } ?? []
        }
        // Claude Code's sessions that already live are found now, with the hooks' switch on, and again on waking.
        hooks.onToolsMayHaveChanged = { [weak self] in
            guard let self else { return }
            self.agents.readsClaude = self.hooks.toolsOn
        }
        agents.readsClaude = hooks.toolsOn
        // Codex's sessions outside tabs are taken while its switch is on; its row waits for the first line heard after.
        hooks.onCodexMayHaveChanged = { [weak self] in
            guard let self else { return }
            self.agents.readsCodex = self.hooks.codexOn
        }
        agents.readsCodex = hooks.codexOn
        hooks.codexHeardAt = { [weak self] in self?.agents.codexHeardAt }
        agents.onCodexHeard = { [weak self] date in self?.hooks.codexHeard(at: date) }
        hooks.lookInUse = { [weak self] in
            guard let self else { return (.cozydev, LookPalette.ink) }
            let ink = self.configSource.ink
            return (LookGate.held(self.store.look.colors, ink: ink, codeInEffect: self.configSource.codeInEffect), ink)
        }
        // Claude Code's theme follows the launch's config too: new defaults after an update, or a new background in the
        // person's file, put a stale theme file right.
        colorsChanged()
        // The first time Claude Code finishes in a tab, a natural pause, the
        // one sheet asks on its window, once (`HookOfferMoment`). Only a launch that says things in sheets asks, or one
        // with the first-start switch, so a sheet never blocks the remote or lands in a shot.
        agents.onReport = { [weak self] report, tab in
            guard let self, self.offerMoment.report(report, tab: tab), self.saysInSheets || Debug.firstStart,
                  let window = self.controllers.first(where: { $0.surfaces[tab] != nil })?.window
            else { return }
            self.hooks.offer(on: window)
        }

        // Timers can fire as late as the Mac slept: on waking, the store's
        // timed step and every window's scene catch up at once. The app
        // observes for its whole life, so the token is not kept.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.asleep = false
            self.agents.catchUp()
            self.agents.findClaudeSessions()
            self.workMayHaveChanged()
            self.gardenMayHaveTurned()
            for controller in self.controllers { controller.systemDidWake() }
            self.host?.systemDidWake()
        }
        // The Mac's sleep ends the work day's count, whatever the tabs say; the wake begins it again.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.asleep = true
            self.workMayHaveChanged()
            self.workDay.save()
        }

        // A clicked notification brings its tab forward, if it is still open.
        notifier.onOpen = { [weak self] tab in
            self?.controllers.first { $0.surfaces[tab] != nil }?.bringForward(tab)
        }

        startUpdates()
        NSApp.mainMenu = MainMenu.make(
            developer: developer != nil, updates: updates != nil, themes: catalog.entries, themesDelegate: self,
            sceneDelegate: surfacesOffered && scene != nil ? self : nil)
        // The items show the keys the config binds, at launch and after every config the terminal is given.
        MainMenu.apply(keys: terminal.menuKey(for:))
        terminal.onConfigChange = { [weak self] in
            guard let self else { return }
            MainMenu.apply(keys: self.terminal.menuKey(for:))
            self.lookModel?.configChanged()
        }

        // The windows and tabs of the last session come back, unless this
        // launch was made by a script (see SessionPolicy). Without a session
        // to restore, one window opens where Ghostty's working-directory
        // puts it, which for a launch from Finder is the home directory.
        let policy = SessionPolicy(arguments: CommandLine.arguments, environment: environment)
        session = SessionStore(
            directory: SessionPolicy.directory(
                environment: environment, home: FileManager.default.homeDirectoryForCurrentUser),
            saves: policy.saves)
        session.snapshot = { [unowned self] in self.sessionState() }
        // The place outside the terminal comes first: a launch that ended with one and no terminal window starts so.
        makeSurfaceHost(policy: policy, environment: environment)
        let saved = policy.restores ? session.load() : nil
        let start = AppLife.start(
            offered: host != nil, choice: host?.choice ?? SurfaceChoice(),
            savedWindows: saved?.windows.filter { !$0.tabs.isEmpty }.count ?? 0,
            glyphs: scene?.engine.contentIsGlyphs == true)
        for window in saved?.windows ?? [] where !window.tabs.isEmpty {
            restoreWindow(window)
        }
        if controllers.isEmpty, start.opensTerminal { openWindow(inheritingFrom: nil) }
        if start.statusItem, host != nil {
            statusItem = StatusItem { [weak self] menu in self?.fillStatusMenu(menu) }
            // Said in every launch, so a run can tell from its log whether the icon was made.
            Self.log("cozydev: the menu bar's icon is made")
        }
        followDockIcon()
        launchDone = true
        sayUnsaid()
        sayConfigTrouble()
        // A file that launched the app came before this; the adder can be made now that the catalogue is read.
        let opened = openedBeforeLaunch ?? []
        openedBeforeLaunch = nil
        if !opened.isEmpty { addThemes(opened) }

        // The scripts' hooks act on the window in front.
        guard let front = controllers.last else { return }
        Debug.openTabs(in: front)
        Debug.scheduleActions(in: front)
        Debug.scheduleFakeWait(in: front, agents: agents)
        NSApp.activate(ignoringOtherApps: true)
        if let window = front.window { Debug.scheduleShot(of: window) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        session?.saveNow()
        garden.save()
        workDay.save()
        developer?.stop()
        // The Look pane's preview takes its child and its sample with it.
        lookModel?.hide()
        agents.stopListening()
        agents.stopReading()
    }

    /// Ghostty's setting, unless a place outside the terminal is chosen: then the app lives on in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        lastClosedWasTerminal
            && AppLife.quitsAfterLastWindow(setting: terminal.quitAfterLastWindowClosed, placeChosen: placeChosen)
    }

    // A click on the Dock icon with no window open opens one, as on any Mac.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if controllers.isEmpty { openWindow(inheritingFrom: nil) }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Logging out, restarting and shutting down do not ask: macOS has
        // already asked, and a sheet would only hold them up. The session is
        // still saved when the app terminates.
        if Self.isSystemQuit { return .terminateNow }
        // The move to Applications has asked already, and its waiter is started: a Cancel here would leave it behind.
        if move.quitting { return .terminateNow }
        guard terminal.needsConfirmQuit else { return .terminateNow }
        let reason: QuitQuestion.Reason = updates?.relaunching == true ? .update : .quit
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = QuitQuestion.message(for: reason)
        alert.informativeText = QuitQuestion.informative(for: reason)
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else {
            updates?.quitCancelled()
            return .terminateCancel
        }
        return .terminateNow
    }

    /// Whether the quit comes from a logout, restart or shutdown, by the
    /// reason in the quit Apple event, as Ghostty's own app checks it. With
    /// every window in the background, as a quit from the app switcher,
    /// there may be no current event at all.
    private static var isSystemQuit: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              let why = event.attributeDescriptor(forKeyword: quitReasonKeyword)
        else { return false }
        switch why.typeCodeValue {
        case kAEShutDown, kAERestart, kAEReallyLogOut: return true
        default: return false
        }
    }

    /// keyAEQuitReason, the four characters "why?", which Swift does not
    /// import from AERegistry.h.
    private static let quitReasonKeyword: AEKeyword = "why?".utf8.reduce(0) { $0 << 8 | AEKeyword($1) }

    // MARK: Updates

    /// Sparkle's updater, for a bundle that names a feed; its events light every window's mark. A package that
    /// stands where it cannot be updated (translocated, on a read-only volume) is not started, and its mark says to
    /// move it.
    private func startUpdates() {
        updates = Updates(bundle: .main) { [weak self] event in self?.marks.apply(event) }
        guard let updates else { return }
        let bundle = URL(fileURLWithPath: Bundle.main.bundlePath)
        let readOnly = MoveToApplications.isOnReadOnlyVolume(bundle)
        if AppPlace.updatable(bundlePath: bundle.path, volumeIsReadOnly: readOnly) {
            updates.start()
        } else {
            marks.set(.move)
        }
    }

    /// The update mark's main part was clicked: Sparkle's window, or for a package that cannot be updated where it
    /// stands, the move to Applications.
    func showUpdate() {
        showUpdate(from: .mark)
    }

    /// cozydev > Check for Updates…, present only with an updater: as the mark, but a move is asked about first.
    @objc func checkForUpdates(_ sender: Any?) {
        showUpdate(from: .menu)
    }

    private func showUpdate(from entry: MoveToApplications.Entry) {
        if developer != nil { Self.log("cozydev: update: shown") }
        guard marks.mark != .move else { return move.start(from: entry) }
        updates?.show()
    }

    // MARK: Scene

    /// The scene a launch shows, decided by `SceneFile.launch`: the doc `COZYDEV_THEME` names, else the theme the
    /// user picked, else Lighthouse, made into a scene by the app's one way of making a scene, which the theme switcher and
    /// the developer tools' reload use too. One renderer, one motion state and one engine serve the whole app, made
    /// whenever Metal and the shaders are there, on plain ink too, so that a switch can bring a scene in later. A
    /// Mac without Metal, or shaders that do not build, leave cozydev without a scene, never without its terminals.
    /// A picked theme that did not load is said, and the choice forgotten.
    private func showLaunchScene(feed: WorldFeed, environment: [String: String], developer: DeveloperTools?) {
        let resources = Bundle.main.resourceURL
        catalog = ThemeCatalog(folder: resources?.appendingPathComponent("themes", isDirectory: true))
        // The ids were checked (`ThemeCatalog.isID`) before they were kept, so they go to the log as they are.
        for id in catalog.dropped { Self.log("cozydev: theme \(id): a shared theme without an author is not shown") }
        let choice = ThemeChoiceStore(
            directory: SessionPolicy.directory(
                environment: environment, home: FileManager.default.homeDirectoryForCurrentUser),
            remembers: ThemeChoiceStore.remembers(arguments: CommandLine.arguments, environment: environment))
        themeChoice = choice
        let make = Self.sceneMaker(feed: feed, developer: developer)
        developer?.makeScene = make
        let preview = PreviewMode.file(directory: SessionPolicy.directory(
            environment: environment, home: FileManager.default.homeDirectoryForCurrentUser))
        let launch = SceneFile.launch(
            environment: environment, resources: resources, catalog: catalog, chosen: choice.chosen,
            own: ownFolder, preview: preview, waitsForDoc: developer?.watchesDoc == true, make: make,
            makeGlyphs: Self.glyphSceneMaker(feed: feed, developer: developer), log: Self.log)
        themePinned = launch.pinned
        // The environment's theme stands over the preview, so the preview counts only when the launch took it.
        previewing = preview != nil && (environment["COZYDEV_THEME"] ?? "").isEmpty
        if previewing, let preview, launch.file == preview { previewShown = preview }
        // A choice that names no theme there any more (an own file taken out of the folder) is forgotten.
        if launch.forget { choice.clear() }
        // The own theme shown is on the catalogue from the start, so the menu ticks it and a fall back to Lighthouse
        // below finds its entry.
        if let own = launch.own { catalog.own = [own] }
        // The rest of the folder is read later, off the main thread, and keeps the catalogue's list from then on.
        if !launch.pinned, choice.remembers {
            let own = OwnThemes(folder: ownFolder, bundled: Set(catalog.entries.map(\.id)), log: Self.log)
            own.onChange = { [weak self, unowned own] in self?.catalog.own = own.entries }
            if developer != nil {
                own.onRead = { listing, seconds in
                    Self.log("cozydev: themes folder: \(listing.entries.count) shown, \(listing.read) read in "
                        + String(format: "%.1f", seconds * 1000) + " ms")
                }
            }
            if let shown = launch.own { own.took(shown) }
            ownThemes = own
        }
        if let missed = launch.missed {
            choice.clear()
            // Said in a sheet only: elsewhere the launch has already written its one line, with the reason.
            if saysInSheets {
                say(launch.shown == ThemeCatalog.fallback
                    ? String(localized: "\(missed.title) could not be shown. cozydev shows Lighthouse instead.")
                    : String(localized: "\(missed.title) could not be shown."))
            }
        }
        guard let made = Self.makeEngine(content: launch.content) else { return }
        scene = (made.engine, made.system)
        // After the first frame is finished, never before it: the launch reads only the chosen file.
        let logs = developer != nil
        made.engine.onFirstFrame = { [weak self] in
            if logs {
                let ms = -(Self.processStart() ?? launched).timeIntervalSinceNow * 1000
                Self.log("cozydev: first frame \(String(format: "%.0f", ms)) ms after the process started")
            }
            self?.readOwnThemesFirst()
            self?.startQuestions()
        }
        // A scene whose shaders did not build leaves the engine on ink, which shows no theme.
        var shown = made.tookContent ? launch.shown : nil
        var file = launch.file, bytes = launch.bytes
        // A picked theme that reads but does not prepare is a missed choice too: Lighthouse is tried in its place, so
        // the app is not left on ink at every launch while Lighthouse would draw.
        if !made.tookContent, let picked = launch.shown, picked != ThemeCatalog.fallback,
           let missed = catalog.entry(picked), let lighthouse = catalog.entry(ThemeCatalog.fallback) {
            choice.clear()
            if let data = try? SceneFile.read(lighthouse), let doc = try? DocScene.decode(data, from: lighthouse.file),
               (try? made.engine.replace(content: make(doc))) != nil {
                shown = lighthouse.id
                file = lighthouse.file
                bytes = data
            }
            // The engine's own line gave the reason, not the choice; this says which theme, once.
            say(shown == ThemeCatalog.fallback
                ? String(localized: "\(missed.title) could not be shown. cozydev shows Lighthouse instead.")
                : String(localized: "\(missed.title) could not be shown."))
        }
        developer?.start(engine: made.engine, system: made.system)
        if shown != nil || made.tookContent {
            developer?.shows(
                theme: shown, file: file, bytes: bytes, own: shown.flatMap { catalog.entry($0) }?.own == true)
        }
        if !(made.engine.content is InkContent) { startFeed() }

        let switcher = ThemeSwitcher(engine: made.engine, cover: made.engine, shown: shown, make: make)
        if !Debug.themeFade { switcher.fade = (0, 0) }
        switcher.onShown = { [weak self] entry, bytes in self?.themeShown(entry, bytes: bytes) }
        // The reason may be text out of an unreviewed file, so it is said short and on one line.
        switcher.onRefused = { [weak self] entry, why in
            self?.say(String(localized: "\(entry.title) could not be shown."), detail: ThemeCatalog.said(why))
        }
        self.switcher = switcher
    }

    /// The app's one way of making a scene from a doc. With the developer tools, the doc sees the world through
    /// the remote's overrides and is drawn at the remote's day (the engine's `sceneDate`, which also holds the
    /// pinned moment), and takes the remote's events; without them it sees the feed's world at the clock, or at
    /// `COZYDEV_SCENE_DATE`'s or `COZYDEV_SCENE_HOUR`'s moment when one is set. `COZYDEV_SCENE_LOAD` adds its busy
    /// layer to every scene made.
    private static func sceneMaker(feed: WorldFeed, developer: DeveloperTools?) -> (SceneDoc) -> SceneContent {
        let pinned = Debug.pinnedDate
        let load = Debug.sceneLoad
        return { doc in
            let scene: DocScene
            if let developer {
                scene = DocScene(doc: doc, world: developer.world)
                developer.adjust(scene)
            } else {
                scene = DocScene(doc: doc, world: { feed.inputs }, pinnedDate: pinned.map { date in { date } })
            }
            return load > 0 ? LoadedScene(scene, iterations: load) : scene
        }
    }

    /// The twin of `sceneMaker` for a glyph theme, which a launch shows only under the developer's switch: with the
    /// developer tools it sees the world through the remote's overrides, and is drawn at the remote's day as any
    /// scene is; without them, at the feed's world. It takes no remote events and no busy layer. `denser` reads the
    /// file's other densities, off the thread that draws.
    private static func glyphSceneMaker(
        feed: WorldFeed, developer: DeveloperTools?
    ) -> (GlyphTheme, GlyphScene.Denser?) -> GlyphScene {
        { theme, denser in GlyphScene(theme: theme, world: developer?.world ?? { feed.inputs }, denser: denser) }
    }

    /// The engine on `content`, or, when its shaders do not build, on plain ink (`tookContent` false); nil when
    /// there is no renderer, or not even ink prepares.
    private static func makeEngine(
        content: SceneContent
    ) -> (engine: SceneEngine, system: SystemMotionState, tookContent: Bool)? {
        let renderer: SceneRenderer
        do {
            renderer = try SceneRenderer.make()
        } catch {
            log("cozydev: no scene, the windows show plain ink: \(error)")
            return nil
        }
        let system = SystemMotionState()
        func engine(_ content: SceneContent) throws -> SceneEngine {
            let engine = try SceneEngine(renderer: renderer, content: content, system: system)
            engine.statsPath = Debug.sceneStatsPath
            engine.passStats = Debug.passStats
            return engine
        }
        do {
            return (try engine(content), system, true)
        } catch {
            log("cozydev: no scene, the windows show plain ink: \(error)")
        }
        guard !(content is InkContent), let ink = try? engine(InkContent()) else { return nil }
        return (ink, system, false)
    }

    private func startFeed() {
        guard !feedStarted else { return }
        feedStarted = true
        // The world is fetched while any scene is seen, a terminal window's or one outside the terminal; the app's
        // own occlusion is still heard by the feed and asks the same.
        if let engine = scene?.engine, let feed {
            feed.isSeen = { [weak engine] in engine?.anySceneSeen ?? false }
            engine.onSeenChange = { [weak self, weak engine, weak feed] in
                guard let engine else { return }
                if self?.developer != nil {
                    Self.log("cozydev: a scene is \(engine.anySceneSeen ? "seen" : "hidden"): the world feed follows")
                }
                feed?.seenMayHaveChanged()
            }
        }
        feed?.start()
    }

    // MARK: Themes

    /// The menu's and the remote's one way to change theme. Nil when the pick was taken; otherwise why not, on one
    /// line: `ThemeCatalog.pick`'s refusal, or that there is no scene engine.
    func pickTheme(_ id: String) -> String? {
        if previewing {
            return "the stored preview names the theme in this run, so a pick is not taken"
        }
        switch catalog.pick(id, environment: ProcessInfo.processInfo.environment) {
        case .refuse(let why):
            return why
        case .take(let entry):
            guard let switcher else { return "there is no scene engine" }
            switcher.show(entry)
            return nil
        }
    }

    /// cozydev > Themes > a theme.
    @objc func chooseTheme(_ sender: Any?) {
        guard let id = (sender as? NSMenuItem)?.representedObject as? String else { return }
        if let why = pickTheme(id) { Self.log("cozydev: theme \(id): \(why)") }
    }

    /// The folder's first reading, unless the Themes menu has already asked for one.
    private func readOwnThemesFirst() {
        guard let ownThemes, !ownThemesAsked else { return }
        ownThemesAsked = true
        ownThemes.refresh()
    }

    /// cozydev > Settings…: the settings window, on the pane it was left on.
    @objc func showSettings(_ sender: Any?) {
        settings().show()
    }

    private func settings() -> SettingsWindowController {
        if let settingsWindow { return settingsWindow }
        let model = SettingsModel(store: store, placeChoice: { [weak self] in self?.feed?.choice }, claude: hooks)
        model.workOutFileWins = { [weak self] in
            guard let source = self?.configSource else { return FileWins() }
            source.workOutFileWins()
            return source.fileWins
        }
        model.openConfigFile = { [weak self] in self?.openConfigFile() }
        model.surfacesOffered = host != nil
        // A run with its own state is never the person's own app, so it never registers itself at login.
        model.loginCanChange = !SettingsStore.runOnly(environment: ProcessInfo.processInfo.environment)
        // Only a started updater offers its setting: under `.move` it is never started, and a write would set
        // its schedule going.
        if updates?.started == true {
            model.updateChecks = (
                read: { [weak self] in self?.updates?.checksAutomatically ?? false },
                write: { [weak self] on in self?.updates?.checksAutomatically = on })
        }
        model.setCity = { [weak self] name in self?.feed?.setCity(name) }
        model.chooseCity = { [weak self] place in self?.feed?.setCity(place) }
        model.suggestCities = { [weak self] typed, done in
            guard let feed = self?.feed else { return done([]) }
            feed.suggestCities(typed, done: done)
        }
        model.chooseAutomatic = { [weak self] in
            // A denied permission forgets the located place first, so dropping the city cannot bring it back.
            self?.placeAsker?.run()
            self?.feed?.setCity(nil)
            self?.placeAsker?.run()
        }
        model.locationDenied = { [weak self] in self?.placeAsker?.permission == .denied }
        let look = LookModel(store: store, settings: model, stateFolder: SessionPolicy.directory(
            environment: ProcessInfo.processInfo.environment, home: FileManager.default.homeDirectoryForCurrentUser))
        look.gate = { [weak self] role, asked in self?.lookVerdict(role, asked) }
        look.inEffect = { [weak self] in
            guard let self else { return (LookPalette.ink, FileColors(), nil) }
            return (self.terminal.color("background") ?? self.configSource.ink, self.configSource.fileColors,
                    self.configSource.codeInEffect)
        }
        look.makeSurface = { [weak self] script, sample in
            self?.terminal.makePreviewSurface(script: script, sample: sample, fontSize: LookPreview.fontSize)
        }
        look.stillScene = { [weak self] in self?.scene?.engine.stillScene() }
        look.now = { [weak self] in self?.scene?.engine.sceneDate?(Date()) ?? Date() }
        look.place = { [weak self] in self?.feed?.choice.place ?? Astro.stockholm }
        look.themeTitle = { [weak self] in
            guard let self, let id = self.switcher?.shown else { return nil }
            return self.catalog.entry(id)?.title
        }
        lookModel = look
        let made = SettingsWindowController(model: model, look: look)
        made.onOpenChange = { [weak self] in self?.followDockIcon() }
        settingsWindow = made
        return made
    }

    /// cozydev > Themes > Show Themes Folder: the folder in Finder, made first when it is not there.
    @objc func showThemesFolder(_ sender: Any?) {
        let url = ownFolder.url
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            Self.log("cozydev: could not make the themes folder: \(error.localizedDescription)")
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// cozydev > Themes > Make Your Own Theme….
    @objc func makeYourOwnTheme(_ sender: Any?) {
        makeTheme(askedByRemote: false)
    }

    /// cozydev > Themes > Share Your Theme….
    @objc func shareYourTheme(_ sender: Any?) {
        makeTheme(sharing: true, askedByRemote: false)
    }

    /// The work folder set up on the studio's queue, then a tab opened in it whose first line runs the bundle's
    /// `make-theme.sh`. What stands in the way is a sheet on the front window, or, when the remote asked, a line on
    /// stderr, as the remote never shows a sheet.
    /// With `sharing`, the script is the bundle's `share-theme.sh`, whose first message goes to the skill's way of
    /// sharing a theme, and the word in the log is `theme share`.
    func makeTheme(sharing: Bool = false, askedByRemote: Bool) {
        let environment = ProcessInfo.processInfo.environment
        let word = sharing ? "theme share" : "theme make"
        guard let source = studioSource else {
            Self.log("cozydev: \(word): the app's bundle carries no studio")
            return
        }
        var script = source.studio.appendingPathComponent(sharing ? "share-theme.sh" : "make-theme.sh")
        let variable = sharing ? Self.shareThemeScriptVariable : Self.makeThemeScriptVariable
        if DeveloperSwitch.isOn(environment: environment), let named = environment[variable],
           named.hasPrefix("/") {
            script = URL(fileURLWithPath: named)
        }
        let folder = StudioFolder(home: FileManager.default.homeDirectoryForCurrentUser, environment: environment)
        studioQueue.async { [weak self] in
            let result: Result<StudioFolder.Prepared, StudioFolder.Refusal>
            do {
                result = .success(try folder.prepare(from: source))
            } catch let refusal as StudioFolder.Refusal {
                result = .failure(refusal)
            } catch {
                result = .failure(StudioFolder.Refusal(path: folder.url.path, why: "could not be set up: \(error)"))
            }
            DispatchQueue.main.async {
                self?.studioPrepared(result, folder: folder, script: script, word: word, askedByRemote: askedByRemote)
            }
        }
    }

    /// Back on the main thread: the tab, or why there is none.
    private func studioPrepared(
        _ result: Result<StudioFolder.Prepared, StudioFolder.Refusal>, folder: StudioFolder, script: URL,
        word: String, askedByRemote: Bool
    ) {
        let place = folder.url.path
        switch result {
        case .failure(let refusal):
            // The path may come out of the marker, so it is said as text out of a file is.
            let line = "cozydev: \(word): \(ThemeCatalog.said(refusal.path)) \(ThemeCatalog.said(refusal.why))"
            if askedByRemote || developer != nil { Self.log(line) }
            if !askedByRemote { tellStudioRefused(refusal, folder: place) }
        case .success(let prepared):
            if developer != nil { Self.log("cozydev: \(word): \(prepared.outcome) \(ThemeCatalog.said(place))") }
            if !prepared.left.isEmpty {
                Self.log("cozydev: \(word): left as the person's: \(prepared.left.joined(separator: ", "))")
            }
            openStudioTab(in: place, firstInput: TerminalApp.line(runningScript: script.path))
        }
    }

    /// A tab in `directory` given `firstInput`: in the terminal window in front, or in a new window whose only tab
    /// it is when none is open.
    private func openStudioTab(in directory: String, firstInput: String) {
        let front = frontTerminalWindow
        if let front, let controller = controllers.first(where: { !$0.isClosed && $0.window === front }) {
            controller.newTab(in: directory, firstInput: firstInput)
            front.makeKeyAndOrderFront(nil)
            return
        }
        let controller = TerminalWindowController(
            terminal: terminal, scene: scene?.engine, owner: self, directory: directory, firstInput: firstInput)
        show(controller, at: nil)
    }

    /// A theme is in the folder: it is on the list at once, even in a launch that does not read the folder, and it
    /// is shown, its file read again even when its id is what shows: a replacement, a file edited in the folder and
    /// opened, or one taken out and added anew. The switch keeps the choice as a pick does.
    private func added(_ entry: ThemeEntry, kind: ThemeAddition.Kind) {
        ownThemes?.took(entry)
        catalog.own = (catalog.own.filter { $0.id != entry.id } + [entry]).sorted { $0.id < $1.id }
        // The adder refuses every file while the preview pins the theme; this is only its second guard.
        guard !themePinned else { return }
        switcher?.show(entry, again: true)
    }

    /// A switch held: the choice is kept, the developer tools learn what is shown, the world is asked for if no
    /// scene asked before, and the rim takes the new scene's at once, past its minute.
    private func themeShown(_ entry: ThemeEntry, bytes: Data) {
        themeChoice?.choose(entry.id)
        lookModel?.themeChanged()
        developer?.shows(theme: entry.id, file: entry.file, bytes: bytes, own: entry.own)
        startFeed()
        if Debug.rimAlpha == nil {
            rim.restart()
            scene?.engine.deliverTextRim()
        }
        if developer != nil, let held = switcher?.lastMainStretch {
            Self.log("cozydev: theme \(entry.id) shown, main thread held \(String(format: "%.1f", held * 1000)) ms")
        }
    }

    /// A theme that could not be shown, said once: in a plain launch as a sheet on the front window (held until
    /// the first window is open), otherwise as one line on stderr.
    private func say(_ message: String, detail: String? = nil) {
        guard saysInSheets else {
            Self.log("cozydev: " + message + (detail.map { " " + $0 } ?? ""))
            return
        }
        unsaid.append((message, detail))
        sayUnsaid()
    }

    /// The terminal window in front for a sheet: the key window may be the About panel or another sheet's.
    var frontTerminalWindow: NSWindow? {
        controllers.first(where: { !$0.isClosed && $0.window === NSApp.keyWindow })?.window
            ?? controllers.first(where: { !$0.isClosed && $0.window === NSApp.mainWindow })?.window
            ?? controllers.last(where: { !$0.isClosed })?.window
    }

    /// What waits to be said, on the terminal window in front. With none open it waits for one, as in 1.0, unless the
    /// app offers the places outside the terminal, which may be all that shows: then, once the launch is done, it is
    /// said in alerts of their own.
    private func sayUnsaid() {
        guard !unsaid.isEmpty, frontTerminalWindow != nil || (launchDone && host != nil) else { return }
        let notices = unsaid
        unsaid = []
        // A window with a sheet already up queues the next one behind it.
        for notice in notices {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = notice.message
            if let detail = notice.detail { alert.informativeText = detail }
            present(alert)
        }
    }

    /// An alert as a sheet on the terminal window in front, or as an alert of its own when none is open, on the next
    /// turn of the run loop so a launch or a menu is never held inside it.
    func present(_ alert: NSAlert, then: ((NSApplication.ModalResponse) -> Void)? = nil) {
        if let window = frontTerminalWindow {
            alert.beginSheetModal(for: window, completionHandler: then)
            return
        }
        DispatchQueue.main.async {
            // With no terminal window the app may stand behind others (a menu bar app): the alert comes to the front,
            // as a person's own choice in the menu lets it.
            NSApp.activate()
            let response = alert.runModal()
            then?(response)
        }
    }

    static func log(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }

    /// Arguments such as --command=… go to Ghostty's config; anything else
    /// (AppKit's own -NS… flags) does not.
    private static var configArguments: [String] {
        CommandLine.arguments.dropFirst().filter { $0.hasPrefix("--") }
    }

    /// The remote's `setting` for a well: the colour asked is held to the bar against the ink and the code in
    /// effect, as the pane's well does, and the answer says what was taken.
    private func setLook(_ role: LookRole, _ value: String) -> String {
        guard let asked = RGB(hex: value) else { return "error: setting: \(role.key) takes a colour as #rrggbb, not \(value)" }
        configSource.workOutFileWins()
        // A well the person's file decides takes nothing, as the pane's locked well.
        if LookPaneRules.lock(role, file: configSource.fileColors) { return "error: setting: \(role.key) is set in your config file" }
        let verdict = lookVerdict(role, asked)
        store.set(verdict.taken.hex, for: role.key)
        let said = verdict.moved ? " (asked \(asked.hex), \(LookPaneRules.said(verdict.askedRatio)):1)" : ""
        return "ok setting \(role.key) \(verdict.taken.hex)\(said)"
    }

    /// A colour asked for a well, held to the bar against the background in effect and against colour 7 when the
    /// person's side decides it, the others standing as they are drawn: the pane's well and the remote's `setting`
    /// take a colour the same way.
    private func lookVerdict(_ role: LookRole, _ asked: RGB) -> Verdict {
        let ink = terminal.color("background") ?? configSource.ink
        let code = configSource.codeInEffect
        return LookGate.take(asked, for: role, among: LookGate.held(store.look.colors, ink: ink, codeInEffect: code), ink: ink, codeInEffect: code)
    }

    /// The remote's `config <key>=<value>`, developer runs only: the launch's
    /// plan again with that one line after the defaults, given to every open
    /// terminal. Each word starts from the launch's plan, so words do not add
    /// up. The main thread's time in the update is logged and answered.
    private func configure(key: String, value: String, environment: [String: String]) -> String {
        let made = DispatchTime.now().uptimeNanoseconds
        let config = configSource.make(adding: "\(key) = \(value)\n")
        let started = DispatchTime.now().uptimeNanoseconds
        terminal.update(config)
        let ended = DispatchTime.now().uptimeNanoseconds
        let build = Double(started - made) / 1e6, update = Double(ended - started) / 1e6
        let times = String(format: "config built in %.2f ms, update %.2f ms on the main thread", build, update)
        Self.log("cozydev: config \(key)=\(value): \(times)")
        let said = config.diagnostics.isEmpty ? "" : " (Ghostty says: \(config.diagnostics.joined(separator: "; ")))"
        return "ok config \(key)=\(value): \(times)\(said)"
    }

    /// When the process started, from the kernel (`kp_proc.p_starttime`), so
    /// the first frame's time includes what dyld loads before `main.swift`'s
    /// first line runs. Nil when the kernel does not say.
    private static func processStart() -> Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, u_int(name.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000)
    }

    /// The scene says what rim it wants when it is asked and then once a
    /// minute; the rim moves only in twentieths, at most once a minute
    /// (`RimFollower`).
    private func followRim(_ wanted: Double) {
        // The rim's minute is the scene's while the developer tools move its day.
        if let alpha = rim.update(wanted: wanted, at: developer?.daySeconds ?? CACurrentMediaTime()) {
            terminal.setGlyphRim(alpha: alpha)
        }
    }

    /// View > Pause Motion: every window's scene stands still until it is
    /// chosen again or cozydev quits.
    @objc func toggleMotion(_ sender: Any?) {
        scene?.system.paused.toggle()
    }

    /// View > Developer View, with the developer switch only: the HUD over
    /// every window's scene, as `cozydev-theme remote hud on|off` turns it.
    @objc func toggleDeveloperView(_ sender: Any?) {
        developer?.toggleHUD()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(chooseTheme(_:)) {
            let id = menuItem.representedObject as? String
            menuItem.state = id != nil && id == switcher?.shown ? .on : .off
            // Greyed, all of them, when a pick would be refused (the theme is pinned) or there is no engine.
            guard let id, switcher != nil, !themePinned,
                  case .take = catalog.pick(id, environment: ProcessInfo.processInfo.environment)
            else { return false }
            return true
        }
        // Nothing is added while the theme is pinned, as no pick is taken; the folder can always be shown.
        if menuItem.action == #selector(addThemeFromFile(_:)) {
            return !themePinned
        }
        if menuItem.action == #selector(showThemesFolder(_:)) { return true }
        // Greyed while the theme is pinned, as the theme menu's picks are, and when there is no studio to write.
        if menuItem.action == #selector(makeYourOwnTheme(_:)) || menuItem.action == #selector(shareYourTheme(_:)) {
            return !themePinned && studioSource != nil
        }
        if menuItem.action == #selector(toggleDeveloperView(_:)) {
            menuItem.state = developer?.isHUDShown == true ? .on : .off
            return developer?.canShowHUD == true && showsScene
        }
        guard menuItem.action == #selector(toggleMotion(_:)) else { return true }
        menuItem.title = scene?.system.paused == true
            ? String(localized: "Resume Motion")
            : String(localized: "Pause Motion")
        return showsScene
    }

    /// Whether the windows show a scene rather than plain ink.
    private var showsScene: Bool {
        guard let engine = scene?.engine else { return false }
        return !(engine.content is InkContent)
    }

    // MARK: Agents

    private func agentsChanged(_ tabs: Set<Tab.ID>) {
        workMayHaveChanged()
        for controller in controllers { controller.agentsChanged(tabs) }
        host?.signalsMayHaveChanged(numbersOnly: false)
        notifyWaits(of: tabs)
        writeAgentStats()
    }

    /// A session outside any tab changed: the stats are written, and where every session counts the work day and the
    /// windows hear it.
    private func outsideChanged() {
        writeAgentStats()
        guard countsEverySession else { return }
        workMayHaveChanged()
        for controller in controllers { controller.outsideChanged() }
        host?.signalsMayHaveChanged(numbersOnly: false)
    }

    /// An agent outside any tab made a commit: while the scenes follow every agent or a place is chosen it is stored
    /// under any theme and grows the garden of a glyph scene, never the man's; otherwise it is not counted.
    private func outsideCommitted() {
        guard storesOutsideCommits, garden.commits + outsideGarden.commits < GardenState.full, outsideGarden.commit()
        else { return }
        // Past a full garden nothing shows, so a flood of commits moves no scene.
        let now = Date()
        for controller in controllers { controller.outsideCommitted(at: now) }
        host?.outsideCommitted(at: now)
    }

    /// What was last posted for each tab: the wait, its since and when.
    private var lastPosted: [Tab.ID: (AgentWait, Date, Date)] = [:]

    /// A Mac notification for each changed tab whose agent has started a new
    /// wait while cozydev is not in front: the app not active, or the tab's
    /// window out of sight (`AgentNotificationRule`).
    /// The state is the record's, never the wait's turning urgent: that is
    /// the same wait. A tab that is gone is forgotten.
    private func notifyWaits(of tabs: Set<Tab.ID>) {
        let now = Date()
        for id in tabs {
            guard let controller = controllers.first(where: { !$0.isClosed && $0.surfaces[id] != nil }),
                  let tab = controller.strip.tabs.first(where: { $0.id == id })
            else {
                lastPosted[id] = nil
                offerMoment.forget(id)
                continue
            }
            // Off by default: no post, no permission request, and nothing is
            // marked seen. A gone tab is still forgotten above.
            guard AgentNotificationSetting.isOn() else { continue }
            guard let notice = agents.agent(id).notice else { continue }
            let post = AgentNotificationRule.shouldPost(
                appIsActive: NSApp.isActive, windowIsVisible: controller.isWindowVisible, wait: notice.waiting,
                since: notice.since, lastPosted: lastPosted[id], now: now)
            // The wait is marked seen whether or not it posts, so one dropped
            // by the cooldown is never posted later; the time is the last
            // actual post's.
            lastPosted[id] = (notice.waiting, notice.since, post ? now : lastPosted[id]?.2 ?? .distantPast)
            guard post else { continue }
            notifier.post(
                title: tab.displayName,
                body: AgentNotificationRule.body(wait: notice.waiting, msg: notice.msg),
                tabName: tab.displayName, tab: id)
        }
    }

    /// `COZYDEV_AGENT_STATS`: every tab's agent and every session outside any
    /// tab, replaced whole and atomically, so a reader never sees half a file.
    private func writeAgentStats() {
        guard let path = Debug.agentStatsPath else { return }
        let all = controllers.filter { !$0.isClosed }.flatMap(\.strip.tabs).map { agents.agent($0.id) }
        let now = Date()
        let outside = AgentStats.Outside(accepted: agents.outsideAccepted, sessions: agents.outside.phases(at: now))
        let json = AgentStats.json(all, at: now, hooks: agents.hookCounts, outside: outside, readings: agents.readings)
        try? json.write(toFile: path, atomically: true, encoding: .utf8)
    }

    private var agentStatsDue = false

    /// The stats after a dropped hook line, at most twice a second, so a
    /// flood of strangers' lines does not become a flood of writes.
    private func writeAgentStatsSoon() {
        guard Debug.agentStatsPath != nil, !agentStatsDue else { return }
        agentStatsDue = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.agentStatsDue = false
            self?.writeAgentStats()
        }
    }

    // MARK: Work day

    /// Tells the work day whether any tab of any window works, or with every agent followed by a glyph scene any
    /// session in a tab or outside any, and whether one just started: one that was not at work and is, or one whose
    /// work began again. A wake with the tabs still at work is no start. Every window reads its signals again when
    /// work began or ended or the day turned; a minute's timer saves while work runs.
    private func workMayHaveChanged() {
        let now = Date()
        var working: [String: Date?] = [:]
        if !asleep, countsEverySession {
            // Every session, in a tab or outside any.
            for view in agents.views(at: now) where view.works { working[view.key] = view.workingSince }
        } else if !asleep {
            for tab in controllers.filter({ !$0.isClosed }).flatMap(\.strip.tabs) {
                let agent = agents.agent(tab.id)
                if agent.works(at: now) { working[tab.id.uuidString] = agent.workingSince }
            }
        }
        // While the Mac sleeps the tabs are kept as they were, so the wake does not count as a start.
        let started = working.contains { id, since in
            guard let before = workingTabs[id] else { return true }
            guard let since else { return false }
            return before.map { since > $0 } ?? true
        }
        let wasWorking = workDay.state.since != nil
        let turned = workDay.update(working: !working.isEmpty, started: started, at: now)
        if !asleep { workingTabs = working }
        let isWorking = workDay.state.since != nil
        if isWorking, workDayTimer == nil {
            let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.workDay.save() }
            timer.tolerance = 5
            RunLoop.main.add(timer, forMode: .common)
            workDayTimer = timer
        } else if !isWorking {
            workDayTimer?.invalidate()
            workDayTimer = nil
        }
        guard turned || wasWorking != isWorking else { return }
        for controller in controllers { controller.workDayChanged() }
        host?.signalsMayHaveChanged(numbersOnly: false)
    }

    // MARK: Surfaces

    /// The host of the scene's places outside the terminal, with its choice kept in the state folder by the launches
    /// that save the session, when the app offers them and has a scene engine. The remote's `surface` reaches it.
    private func makeSurfaceHost(policy: SessionPolicy, environment: [String: String]) {
        guard surfacesOffered, let engine = scene?.engine else { return }
        let store = SurfaceStore(
            directory: SessionPolicy.directory(environment: environment, home: FileManager.default.homeDirectoryForCurrentUser),
            saves: policy.saves)
        // The delegate lives as long as the app, and the host with it.
        let host = SurfaceHost(engine: engine, store: store) { [unowned self] now in
            // The host lays in its own moments: the newest commits and its welcome.
            let app = AppSignals(
                gardenCommits: self.garden.commits, outsideCommits: self.outsideCommits, commitAt: nil,
                outsideCommitAt: nil, typedAt: self.agents.typedAt, welcomeAt: nil, workDay: self.workDay.state)
            return (self.agents.views(at: now), app)
        }
        host.onChange = { [weak self] in
            guard let self else { return }
            // Whether every session counts may have changed with the place: the day and every window follow.
            self.workMayHaveChanged()
            for controller in self.controllers { controller.everySessionMayHaveChanged() }
            self.followDockIcon()
        }
        self.host = host
        let windowList = WindowListReader()
        self.windowList = windowList
        host.makePanel = { [weak self, weak host] choice in
            guard let self, let host else { return [] }
            // A process named through the remote stands over the app saved; with neither there is nothing to follow.
            let aim = host.panelProcess.map(PanelAim.process) ?? choice.app.map(PanelAim.app)
            guard let aim, let engine = self.scene?.engine else { return [] }
            let panel = PanelSurface(
                engine: engine, signals: { [weak host] in host?.currentSignals ?? SceneSignals() },
                reader: windowList, aim: aim, sideWidth: choice.sideWidth)
            return [panel]
        }
        host.makeBackgrounds = { [weak self, weak host] choice in
            guard let self, let host, let engine = self.scene?.engine else { return [] }
            let displays = BackgroundSurface.displays()
            let shown = Coverage.screens(chosen: choice.screens, connected: displays.map(\.id))
            let cover = BackgroundCover(
                reader: windowList,
                rests: { [weak self] in self?.store.defaults.object(forKey: BackgroundSurface.restsKey) as? Bool ?? true },
                own: { [weak host] in Set(host?.surfaces.map(\.window.windowNumber) ?? []) })
            return displays.filter { shown.contains($0.id) }.map { display in
                BackgroundSurface(
                    engine: engine, signals: { [weak host] in host?.currentSignals ?? SceneSignals() },
                    display: display.id, screen: display.screen, cover: cover)
            }
        }
        let sideBySide = SideBySideCommand(settings: self.store, developer: developer != nil, windowList: windowList)
        sideBySide.choosePanel = { [weak self, weak host] aim, width in
            guard let self, let host else { return nil }
            self.choose(.panel(aim), in: host, sideWidth: width)
            return host.surfaces.first as? PanelSurface
        }
        sideBySide.clearSideWidth = { [weak host] in
            guard let host, host.choice.sideWidth != nil else { return }
            var choice = host.choice
            choice.sideWidth = nil
            host.choose(choice)
        }
        sideBySide.present = { [weak self] alert, then in self?.present(alert, then: then) }
        sideBySide.showsGlyphs = { [weak host] in host?.showsGlyphs ?? false }
        self.sideBySide = sideBySide
        developer?.chooseSurface = { [weak self] word in
            guard let self, let host = self.host else {
                return "error: surface: the app shows no scene outside the terminal"
            }
            if case .panel(let aim) = word, let refused = Self.refusal(of: aim, by: "surface panel") { return refused }
            if case .background(let screen?) = word, case let count = BackgroundSurface.displays().count, screen > count {
                return "error: surface background: there is no screen \(screen): \(count == 1 ? "one is" : "\(count) are") connected"
            }
            if case .sideBySide(let aim) = word, sideBySide.offered {
                if let refused = Self.refusal(of: aim, by: "surface side") { return refused }
                if !host.showsGlyphs { return "error: surface side: the theme is not a glyph theme, so no scene would stand beside the window" }
            }
            switch word {
            case .sideBySide, .putBack: return sideBySide.remote(word)
            default: break
            }
            guard self.choose(word, in: host) else {
                return "error: surface background: that screen is no longer connected"
            }
            let said: String
            switch word {
            case .off: said = "surface off"
            case .window(let spot): said = "surface window \(spot.rawValue)"
            case .panel(.app(let id)): said = "surface panel \(id)"
            case .panel(.process(let pid)): said = "surface panel pid:\(pid)"
            case .background(let screen): said = "surface background \(screen.map(String.init) ?? "all")"
            case .sideBySide, .putBack: return "error: surface: side by side answers its own words"   // answered above
            }
            if host.choice.place != .off, host.surfaces.isEmpty {
                return "ok \(said) (kept: the theme is not a glyph theme, so nothing shows)"
            }
            return "ok \(said)"
        }
        // Told as each window begins to close, before AppKit can ask whether to quit after the last one.
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: nil, queue: nil
        ) { [weak self] note in
            MainActor.assumeIsolated {
                self?.lastClosedWasTerminal = (note.object as? NSWindow)?.windowController is TerminalWindowController
            }
        }
        host.start()
        // Every session counts from now if a place was kept from the last run.
        if host.choice.place != .off { host.onChange?() }
    }

    /// The menu's and the remote's one way to choose a place. `sideWidth` is side by side's width for the panel;
    /// choosing any place without it lets that width go.
    /// False when nothing was chosen: a screen asked for by its number that is not there (it left meanwhile).
    @discardableResult
    private func choose(_ word: SurfaceWord, in host: SurfaceHost, sideWidth: Double? = nil) -> Bool {
        // A screen that is not there chooses nothing, and changes nothing on the way: never every screen in its stead.
        let displays = BackgroundSurface.displays()
        if case .background(let screen?) = word, !displays.indices.contains(screen - 1) { return false }
        var choice = host.choice
        // A process named through the remote holds only while the panel it was named for is chosen.
        host.panelProcess = nil
        choice.sideWidth = sideWidth
        // A place chosen by anything but side by side lets go of a side by side still on its way.
        if sideWidth == nil { sideBySide?.otherPlaceChosen() }
        switch word {
        case .off:
            choice.place = .off
        case .window(let spot):
            // A ready place picked anew leaves the frame the window was left in by hand.
            choice.place = .window
            choice.spot = spot
            choice.windowFrame = nil
        case .panel(let aim):
            // Chosen again, the panel is made anew and holds the app's frontmost window.
            choice.place = .panel
            switch aim {
            case .app(let id):
                choice.app = id
            case .process(let pid):
                // Never saved: the store keeps no app for it.
                choice.app = nil
                host.panelProcess = pid
            }
        case .background(let screen):
            // A screen by its number is kept by its display, so it is found again when it comes back. The remote
            // has refused a number past the screens.
            choice.place = .background
            choice.screens = screen.map { [displays[$0 - 1].id] }
        case .sideBySide, .putBack:
            // Side by side's command answers them and chooses the panel itself.
            return true
        }
        host.choose(choice)
        return true
    }

    /// Why the remote cannot put the panel, or side by side, at that app: cozydev itself, an app that is not running,
    /// or a process that is no other cozydev of this build. Nil when it can. `said` is the remote's words.
    private static func refusal(of aim: PanelAim, by said: String) -> String? {
        let own = Bundle.main.bundleIdentifier ?? ""
        switch aim {
        case .app(let id):
            if id == own { return "error: \(said): \(id) is cozydev itself: name another cozydev by pid:<n>" }
            if NSRunningApplication.runningApplications(withBundleIdentifier: id).allSatisfy(\.isTerminated) {
                return "error: \(said): \(id) is not running"
            }
        case .process(let pid):
            let ours = Bundle.main.bundleURL.standardizedFileURL
            guard pid != ProcessInfo.processInfo.processIdentifier,
                  let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
                  app.bundleURL?.standardizedFileURL == ours
            else { return "error: \(said): pid:\(pid) is no other cozydev of this build" }
        }
        return nil
    }

    /// The Dock icon follows the ordinary windows open (terminal windows, the settings window and a surface that is
    /// one), once the app offers the places outside the terminal; a launch without them keeps its icon as in 1.0.
    /// Coming back asks macOS to make the app active, which it does only after a person's own action.
    private func followDockIcon() {
        // Only beside the menu bar's icon, which stays to bring the app back; from the launch's end.
        guard let host, statusItem != nil else { return }
        let ordinary = controllers.filter { !$0.isClosed }.count + (settingsWindow?.isOpen == true ? 1 : 0)
            + host.surfaces.filter(\.isOrdinary).count
        let shows = AppLife.dockIcon(ordinaryWindows: ordinary, switchIsClean: Self.dockSwitchIsClean)
        let policy: NSApplication.ActivationPolicy = shows ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if shows { NSApp.activate() }
    }

    /// The menu bar icon's menu, made anew as it opens: the scene's places, the theme, a new terminal window, the
    /// settings and quit.
    private func fillStatusMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let host else { return }
        let scene = NSMenu(title: String(localized: "Scene"))
        SurfaceMenu.fill(scene, host: host, screens: Self.screenNames(), sideBySide: sideBySideItems(), target: self)
        let sceneItem = NSMenuItem(title: String(localized: "Scene"), action: nil, keyEquivalent: "")
        sceneItem.submenu = scene
        menu.addItem(sceneItem)
        // The same list as cozydev › Themes, filled by the same delegate as it opens.
        let themes = NSMenu(title: String(localized: "Theme"))
        themes.identifier = MainMenu.themesMenuIdentifier
        themes.delegate = self
        let themeItem = NSMenuItem(title: String(localized: "Theme"), action: nil, keyEquivalent: "")
        themeItem.submenu = themes
        menu.addItem(themeItem)
        menu.addItem(.separator())
        let newWindow = NSMenuItem(
            title: String(localized: "New Terminal Window"), action: #selector(newWindow(_:)), keyEquivalent: "")
        newWindow.target = self
        menu.addItem(newWindow)
        let settings = NSMenuItem(
            title: String(localized: "Settings…"), action: #selector(showSettings(_:)), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(
            title: String(localized: "Quit cozydev"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        quit.target = NSApp
        menu.addItem(quit)
    }

    // MARK: Garden

    /// An agent made a commit. Every window is told when the garden that shows grew by it; commit 25 and those
    /// after it are only counted, so a flood of them moves no scene.
    private func committed() {
        guard garden.commit() else { return }
        let now = Date()
        for controller in controllers { controller.gardenChanged(at: now) }
        host?.gardenChanged(at: now)
    }

    /// The windows read the garden again, and the timer is set for the next 06:00 from now: at 06:00, and
    /// whenever the timer's moment may be wrong (the Mac slept, the clock or the time zone was changed).
    private func gardenMayHaveTurned() {
        for controller in controllers { controller.gardenChanged(at: nil) }
        host?.gardenChanged(at: nil)
        scheduleGardenTurn()
    }

    private func scheduleGardenTurn() {
        gardenTimer?.invalidate()
        let six = GardenDay.next(after: Date(), calendar: .autoupdatingCurrent)
        let timer = Timer(fire: six, interval: 0, repeats: false) { [weak self] _ in self?.gardenMayHaveTurned() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        gardenTimer = timer
    }

    // MARK: Windows

    /// A new window with one tab. From a source terminal it inherits what
    /// Ghostty lets a new window inherit, and it opens cascaded from the
    /// window in front.
    @discardableResult
    func openWindow(inheritingFrom source: TerminalSurfaceView?) -> TerminalWindowController {
        let controller = TerminalWindowController(
            terminal: terminal, scene: scene?.engine, owner: self, inheritingFrom: source)
        show(controller, at: nil)
        return controller
    }

    /// A window from the saved session, where it was, or on the main screen
    /// when the screen it was on is gone.
    private func restoreWindow(_ state: WindowState) {
        let controller = TerminalWindowController(
            terminal: terminal, scene: scene?.engine, owner: self, restoring: state)
        let screens = NSScreen.screens.map(\.visibleFrame)
        show(controller, at: state.frame.flatMap { Restore.frame($0, screens: screens) })
    }

    /// Shows the window at the frame, or else cascaded from the window in
    /// front, or centred when there is none.
    private func show(_ controller: TerminalWindowController, at frame: NSRect?) {
        guard let window = controller.window else { return }
        if let frame {
            window.setFrame(frame, display: false)
        } else if let front = (NSApp.keyWindow ?? controllers.last?.window), front.isVisible {
            let topLeft = NSPoint(x: front.frame.minX, y: front.frame.maxY)
            window.setFrameTopLeftPoint(window.cascadeTopLeft(from: topLeft))
        } else {
            window.center()
        }
        controllers.append(controller)
        // The Dock icon is back before the window shows.
        followDockIcon()
        controller.showWindow(nil)
        // A launch with no scene has no first frame to wait for: its first window starts the questions.
        if scene == nil { startQuestions() }
        controller.syncWindowVisibility()
        // The day's first window: the man waves you welcome in it.
        if garden.takeWelcome() { controller.welcome(at: Date()) }
        sessionDidChange()
    }

    /// The first-start questions, after the first frame: the disk's, then the place's once it is answered, so the
    /// two never stand on each other. A start with nothing to ask about the disk asks for the place as before.
    private func startQuestions() {
        diskAsker.run { [weak self] in self?.placeAsker?.start(after: PlaceAsk.delay) }
    }

    func windowControllerDidClose(_ controller: TerminalWindowController) {
        controllers.removeAll { $0 === controller }
        // With the last window gone and the app still running, this saves
        // an empty session, so the next launch opens one fresh window.
        sessionDidChange()
        followDockIcon()
    }

    // MARK: Session

    /// The form each window's update mark shows in, by the number its scene's window state carries.
    private func markForms() -> [Int: String] {
        guard let engine = scene?.engine else { return [:] }
        var forms: [Int: String] = [:]
        for state in engine.windowStates() {
            guard let window = engine.view(numbered: state.number)?.view.window,
                  let controller = controllers.first(where: { !$0.isClosed && $0.window === window }),
                  let form = controller.markFormShown
            else { continue }
            forms[state.number] = form
        }
        return forms
    }

    func sessionDidChange() {
        session?.setNeedsSave()
    }

    /// The open windows from back to front, so that the window in front
    /// comes back last and is in front again.
    private func sessionState() -> SessionState {
        let order = NSApp.orderedWindows
        func depth(_ controller: TerminalWindowController) -> Int {
            controller.window.flatMap { order.firstIndex(of: $0) } ?? order.count
        }
        let open = controllers.filter { !$0.isClosed && !$0.strip.tabs.isEmpty }
        let backToFront = open.enumerated().sorted { a, b in
            // Deeper first; windows at the same depth keep the order they opened in.
            let (da, db) = (depth(a.element), depth(b.element))
            return da != db ? da > db : a.offset < b.offset
        }.map(\.element)
        return SessionState(windows: backToFront.map(\.windowState))
    }

    // With no window open, the menu's New Window and New Tab land here.
    @objc func newWindow(_ sender: Any?) {
        openWindow(inheritingFrom: nil)
    }

    @objc func newTab(_ sender: Any?) {
        openWindow(inheritingFrom: nil)
    }

    // MARK: TerminalAppDelegate

    func terminal(_ surface: TerminalSurfaceView, emitted event: TerminalEvent) {
        if event == .newWindow {
            openWindow(inheritingFrom: surface)
            return
        }
        controllers.first { $0.owns(surface) }?.handle(event, from: surface)
    }

    func terminalAppRequestedNewWindow() {
        openWindow(inheritingFrom: nil)
    }

    func terminalAppRequestedQuit() {
        NSApp.terminate(nil)
    }

    /// ⌘⇧,: a soft reload hands Ghostty the config the app has; a full one reads the file again. The sheet for
    /// what could not be used comes after this one only, never after a reload the window made.
    func terminalAppRequestedReloadConfig(soft: Bool) {
        if soft {
            terminal.reapplyConfig()
        } else {
            configSource.reload(into: terminal)
            for line in configSource.trouble {
                Self.log("cozydev config: \(line)")
            }
            sayConfigTrouble()
            colorsChanged()
            // The file may now decide other rows; worked out only while the window shows them.
            if let settingsWindow, settingsWindow.window?.isVisible == true { settingsWindow.readFileWins() }
        }
    }

    /// The window's font, size or thickness changed: open tabs take it at once, or as soon as the pace allows, with
    /// the values as they are when it fires. A reload the window made never raises the trouble sheet.
    private func askTextReload() {
        guard let at = textPace.ask(at: Date()) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, at.timeIntervalSinceNow)) { [weak self] in
            guard let self else { return }
            self.textPace.fired(at: Date())
            self.configSource.applyWindowValues(into: self.terminal)
            for line in self.configSource.trouble {
                Self.log("cozydev config: \(line)")
            }
            self.colorsChanged()
        }
    }

    /// The look's tune taken by the scene, at most five times a second. The rim follower forgets its minute first,
    /// so the rim the new shadow asks for is shown at once and a slider is not held back.
    private func askTune() {
        guard let at = tunePace.ask(at: Date()) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, at.timeIntervalSinceNow)) { [weak self] in
            guard let self else { return }
            self.tunePace.fired(at: Date())
            guard let engine = self.scene?.engine else { return }
            if Debug.rimAlpha == nil { self.rim.restart() }
            engine.tune = self.store.look.tune
        }
    }

    /// After a config handed on: Claude Code's theme file written again with the colours it holds, while the colours'
    /// switch is on (`HookInstaller.colorsChanged`).
    private func colorsChanged() {
        let look = hooks.lookInUse()
        hooks.colorsChanged(look: look.colors, ink: look.ink)
    }

    /// Text's "Open…": the person's config file in their text editor, made first with comment lines alone when it
    /// is not there. A run with its own state never makes it, and logs that it is missing.
    private func openConfigFile() {
        let file = configSource.fileURL
        let exists = FileManager.default.fileExists(atPath: file.path)
        switch ConfigFileStarter.open(exists: exists, runOnly: SettingsStore.runOnly(environment: ProcessInfo.processInfo.environment)) {
        case .open:
            break
        case .sayMissing:
            Self.log("cozydev: there is no config file at \(file.path), and a run with its own state makes none")
            NSSound.beep()
            return
        case .createThenOpen:
            do {
                try FileManager.default.createDirectory(
                    at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(ConfigFileStarter.text.utf8).write(to: file, options: .withoutOverwriting)
            } catch {
                Self.log("cozydev: could not make the config file at \(file.path): \(error.localizedDescription)")
                NSSound.beep()
                return
            }
        }
        if NSWorkspace.shared.urlForApplication(toOpen: file) != nil {
            NSWorkspace.shared.open(file)
        } else if let textEdit = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit") {
            NSWorkspace.shared.open([file], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func terminalAppRequestedOpenConfig() {
        settings().show()
    }

    /// What cozydev could not use of the config, in a sheet on the front window (a plain launch only), once.
    private func sayConfigTrouble() {
        guard frontTerminalWindow != nil || (launchDone && host != nil),
              let lines = configTrouble.toSay(configSource.trouble, sheets: saysInSheets) else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "cozydev could not use some of its config")
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 120))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let text = NSTextView(frame: scroll.bounds)
        text.isEditable = false
        text.string = lines.joined(separator: "\n\n")
        text.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        text.autoresizingMask = [.width]
        scroll.documentView = text
        alert.accessoryView = scroll
        alert.addButton(withTitle: String(localized: "OK"))
        alert.addButton(withTitle: String(localized: "Open Config File"))
        present(alert) { [weak self] response in
            if response == .alertSecondButtonReturn { self?.openConfigFile() }
        }
    }
}

// MARK: The Themes menu

extension AppDelegate: NSMenuDelegate {
    /// The Themes menu shows what the app knows as it opens and never waits: the folder is read again behind it,
    /// and a change shows at the next opening.
    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu.identifier == SurfaceMenu.menuIdentifier, let host {
            SurfaceMenu.fill(menu, host: host, screens: Self.screenNames(), sideBySide: sideBySideItems(), target: self)
            return
        }
        if menu.identifier == SurfaceMenu.panelMenuIdentifier {
            fillPanelApps(menu)
            // The list is asked for afresh, and the menu filled again when its answer lands.
            windowList?.read(held: nil) { [weak self, weak menu] _, _, _ in
                guard let self, let menu else { return }
                self.fillPanelApps(menu)
            }
            return
        }
        guard menu.identifier == MainMenu.themesMenuIdentifier else { return }
        MainMenu.fillThemes(menu, bundled: catalog.entries, own: catalog.own, previewing: previewing)
        ownThemesAsked = true
        ownThemes?.refresh()
    }

    /// No key is on the Themes menu. Without this AppKit fills the menu to look for one at every key the terminal
    /// offers the menu bar, which would read the folder at each.
    func menuHasKeyEquivalent(
        _ menu: NSMenu, for event: NSEvent, target: AutoreleasingUnsafeMutablePointer<AnyObject?>,
        action: UnsafeMutablePointer<Selector?>
    ) -> Bool {
        false
    }
}

// MARK: The scene's menu

extension AppDelegate: SurfaceMenuActions {
    @objc func chooseSceneOff(_ sender: Any?) {
        guard let host else { return }
        choose(.off, in: host)
    }

    @objc func chooseSceneWindow(_ sender: Any?) {
        guard let host, let raw = (sender as? NSMenuItem)?.representedObject as? String,
              let spot = SurfaceChoice.Spot(rawValue: raw) else { return }
        choose(.window(spot), in: host)
    }

    @objc func chooseScenePanel(_ sender: Any?) {
        guard let host, let id = (sender as? NSMenuItem)?.representedObject as? String else { return }
        choose(.panel(.app(id)), in: host)
    }

    /// Beside a Window's apps, from the window list's latest answer: ordinary apps with an ordinary window on screen.
    fileprivate func fillPanelApps(_ menu: NSMenu) {
        guard let host, let windowList else { return }
        let latest = windowList.latest
        var seen = Set<String>()
        var running: [(id: String, name: String)] = []
        for pid in PanelApps.processes(withWindows: latest.windows) {
            // Only apps with a Dock icon of their own: agents and the system's helpers are no window to stand beside.
            guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
                  let id = app.bundleIdentifier, seen.insert(id).inserted
            else { continue }
            running.append((id, app.localizedName ?? id))
        }
        SurfaceMenu.fillApps(
            menu, apps: PanelApps.ordered(running, own: Bundle.main.bundleIdentifier ?? ""),
            gaveFrames: latest.gaveFrames, choice: host.choice, enabled: host.showsGlyphs, target: self)
    }

    @objc func putSceneSideBySide(_ sender: Any?) {
        guard let sideBySide, sideBySide.offered, let id = (sender as? NSMenuItem)?.representedObject as? String else { return }
        let name = NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.localizedName ?? id
        sideBySide.choose(.app(id), name: name)
    }

    @objc func putSideBySideBack(_ sender: Any?) {
        sideBySide?.putBackChosen()
    }

    /// Side by side's items, when it is offered: the panel's app, else the frontmost known terminal, never cozydev
    /// itself; and the app whose window can be put back.
    fileprivate func sideBySideItems() -> SurfaceMenu.SideBySideItems? {
        guard let host, let sideBySide, sideBySide.offered else { return nil }
        let own = Bundle.main.bundleIdentifier ?? ""
        func running(_ id: String?) -> NSRunningApplication? {
            guard let id, id != own else { return nil }
            return NSRunningApplication.runningApplications(withBundleIdentifier: id).first { !$0.isTerminated }
        }
        func terminal(_ app: NSRunningApplication?) -> NSRunningApplication? {
            guard let app, !app.isTerminated, let id = app.bundleIdentifier, id != own,
                  PanelApps.terminals.contains(id) else { return nil }
            return app
        }
        let panelApp = host.choice.place == .panel && host.panelProcess == nil ? running(host.choice.app) : nil
        // The frontmost known terminal: the app in front, else the first in the window list's latest answer, else
        // the first running in the known terminals' order.
        let listed = PanelApps.processes(withWindows: windowList?.latest.windows ?? [])
            .lazy.compactMap { terminal(NSRunningApplication(processIdentifier: $0)) }.first
        let app = panelApp ?? terminal(NSWorkspace.shared.frontmostApplication) ?? listed
            ?? PanelApps.terminals.lazy.compactMap { running($0) }.first
        let offer = app.flatMap { app in app.bundleIdentifier.map { (id: $0, name: app.localizedName ?? $0) } }
        return SurfaceMenu.SideBySideItems(app: offer, back: sideBySide.keptName)
    }

    @objc func chooseSceneBackground(_ sender: Any?) {
        guard let host else { return }
        guard let id = (sender as? NSMenuItem)?.representedObject as? String else {
            choose(.background(screen: nil), in: host)
            return
        }
        // A screen that left while the menu was open is not chosen.
        guard let index = BackgroundSurface.displays().firstIndex(where: { $0.id == id }) else { return }
        choose(.background(screen: index + 1), in: host)
    }

    /// The connected screens for Desktop Background, by display UUID and the name macOS gives them.
    fileprivate static func screenNames() -> [(id: String, name: String)] {
        BackgroundSurface.displays().map { ($0.id, $0.screen.localizedName) }
    }

    @objc func toggleSceneOnTop(_ sender: Any?) {
        guard let host else { return }
        var choice = host.choice
        choice.onTop = !choice.keepsOnTop
        host.choose(choice)
    }
}
