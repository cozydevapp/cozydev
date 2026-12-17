import AppKit
import CozyCore
import SceneEngine
import TerminalKit

/// A window whose content covers its whole frame, title bar included.
/// AppKit treats the strip above `contentLayoutRect` as the title bar and
/// moves or zooms the window for a press there, even one that lands on a
/// tab, so a tab's double-click zoomed the window as it began a rename, and
/// dragging a tab dragged the window along. With the rect covering the
/// frame, the window's buttons still work, and the tab bar's empty part
/// moves and zooms the window itself (`TabBarView.emptyAreaMouseDown`).
/// Ghostty's hidden title bar does the same.
private final class TabsInTitleBarWindow: NSWindow {
    override var contentLayoutRect: NSRect {
        var rect = super.contentLayoutRect
        rect.origin.y = 0
        rect.size.height = frame.height
        return rect
    }
}

/// What a window asks of the app: another window, and to be let go.
protocol TerminalWindowOwner: AnyObject {
    @discardableResult
    func openWindow(inheritingFrom source: TerminalSurfaceView?) -> TerminalWindowController
    func windowControllerDidClose(_ controller: TerminalWindowController)
    /// Something the saved session keeps has changed: a tab, a name, a
    /// directory, the selection, or where the window is.
    func sessionDidChange()
    /// Passes the terminals' notifications on to macOS.
    var notifier: Notifier { get }
    /// What each tab's agent says.
    var agents: AgentStore { get }
    /// The day's garden, the same for every window.
    var garden: GardenStore { get }
    /// Today's commits made outside any tab, which grow a glyph theme's garden while every session counts; the man's
    /// garden never sees them.
    var outsideCommits: Int { get }
    /// Whether the work day and the garden count every session on the Mac, not only the tabs' (`SceneCompose`).
    var countsEverySession: Bool { get }
    /// The work day, the same for every window.
    var workDay: WorkDayStore { get }
    /// Where the settings window's choices live, which an open window follows.
    var store: SettingsStore { get }
    /// The update mark every window's tab row shows.
    var marks: UpdateMarkBoard { get }
    /// The update mark's main part was clicked: what is new is shown.
    func showUpdate()
    /// The scene became another theme, which may be the man's or one of glyphs.
    func sceneContentChanged()
}

/// One cozydev window: its tabs, one terminal per tab, the scene behind them
/// and the tab bar above.
///
/// Every way of asking for something ends in the same method here: a menu
/// item, Ghostty's action for the same key, a click in the tab bar. The
/// menus reach the controller through the responder chain, Ghostty's actions
/// through `handle(_:from:)`.
final class TerminalWindowController: NSWindowController, NSWindowDelegate, TabBarViewDelegate, TerminalMenuActions, SearchBarDelegate {
    private(set) var strip = TabStrip()
    private(set) var surfaces: [Tab.ID: TerminalSurfaceView] = [:]
    /// The find bar of each tab that has a search open. Each terminal keeps
    /// its own search, as in Ghostty.
    private(set) var searchBars: [Tab.ID: SearchBar] = [:]
    /// When each tab's progress bar goes away if no new report comes, and
    /// the one timer that takes it away.
    private var progressTimeout = ProgressTimeout<Tab.ID>()
    private var progressTimer: Timer?

    private let terminal: TerminalApp
    private weak var windowOwner: TerminalWindowOwner?
    private var settingsWatch: AnyObject?
    /// Kept for as long as the window lives, so its row follows the update mark.
    private var markFollow: AnyObject?
    /// The tab row's frosted glass while the row style is `glassRow`.
    private var glass: NSView?
    private let tabBar = TabBarView(style: TabRowStyle.current(), look: TabLook.current())
    /// Every terminal and its find bar, under the tab row. Each terminal is
    /// as wide as `TextWidth` lets it be, from the left; the scene shows in
    /// the rest.
    private let stage = StageView()
    /// This window's view of the app's scene, or nil when there is no scene.
    private let sceneView: SceneView?
    /// Whether the window can be seen: not minimised, closed, on another
    /// Space or fully covered.
    private(set) var isWindowVisible = false
    /// What this window's tabs say to its scene, as last worked out.
    private var sceneSignals = SceneSignals()
    /// When the garden's newest commit came, as the app said it; nil in a window opened since.
    private var commitAt: Date?
    /// When the man was last asked to welcome you in this window (`welcome(at:)`).
    private var welcomeAt: Date?
    /// The tab selected, and since when: it moves only when another tab is selected, never when some other tab
    /// opens, closes or moves. A new tenth from before it is not passed on (`SceneSignals.tenthSeen`).
    private var selectedTab: Tab.ID?
    private var selectedSince: Date?
    /// While the scene follows every agent: since when the front has been the front. A new tenth or an event from
    /// before it is not passed on.
    private var front = FrontTrack()
    /// When the newest commit outside any tab came, for a glyph scene where every session counts.
    private var outsideCommitAt: Date?
    private var activeObservers: [NSObjectProtocol] = []
    /// Which wait gets the fireflies' event and what light each tab shows, and
    /// the one timer for the cue's next step: its answer starting, its end.
    private var lights = LightCues(launch: launched)
    private var lightsTimer: Timer?
    /// A refresh of the lights is already on the main queue (`setNeedsLightsRefresh`).
    private var needsLightsRefresh = false
    private var reduceMotionObserver: NSObjectProtocol?
    /// Set once the window has started closing, so that the session no
    /// longer counts it while the app lets go of it.
    private(set) var isClosed = false

    /// A close that has to ask, waiting because another sheet is up.
    private enum CloseRequest: Equatable {
        case tab(Tab.ID), window
    }
    private var asking: CloseRequest?
    private var waitingCloses: [CloseRequest] = []
    private var sheetObserver: NSObjectProtocol?

    /// A window with no tabs yet; the convenience initialisers add them.
    /// Without a scene the stage shows plain ink.
    private init(terminal: TerminalApp, scene: SceneEngine?, owner: TerminalWindowOwner) {
        self.terminal = terminal
        self.windowOwner = owner
        sceneView = scene?.makeView()
        let window = TabsInTitleBarWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        // An empty compact toolbar makes the title bar 40 pt high with the
        // window's buttons centred in it, where the tabs sit beside them.
        // The window keeps its title for the Window menu and Mission Control;
        // it does not show, since the selected tab says it.
        window.toolbar = NSToolbar(identifier: "cozydev.window")
        window.toolbarStyle = .unifiedCompact
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 360, height: 200)
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self
        // The scene reads the stored signals each frame; they are worked out
        // only when something they depend on changes.
        if let signals = Debug.sceneSignals {
            sceneView?.signals = { signals }
        } else {
            sceneView?.signals = { [weak self] in self?.sceneSignals ?? SceneSignals() }
        }
        buildContent(in: window)
        // Weak, since the board keeps the row's closure for as long as this keeps the token.
        markFollow = owner.marks.follow { [weak self] mark in self?.tabBar.updateMark = mark }
        settingsWatch = owner.store.observe(
            [TabLook.key, TabRowStyle.glassKey, TextWidth.columnsKey, TextWidth.gapKey, SceneSourceSetting.key]
        ) { [weak self] key in self?.settingChanged(key) }

        sheetObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didEndSheetNotification, object: window, queue: .main
        ) { [weak self] _ in
            // The sheet is still attached while the notification runs.
            DispatchQueue.main.async { self?.retryWaitingCloses() }
        }

        // Whether the window is in front changes with the app's activation
        // as well as with the key window.
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            activeObservers.append(NotificationCenter.default.addObserver(
                forName: name, object: NSApp, queue: .main
            ) { [weak self] _ in self?.syncWindowFront() })
        }
        // Reduce Motion turns the event into its still answer.
        reduceMotionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.setNeedsLightsRefresh() }
    }

    /// A new window with one tab.
    convenience init(
        terminal: TerminalApp, scene: SceneEngine?, owner: TerminalWindowOwner,
        inheritingFrom source: TerminalSurfaceView?
    ) {
        self.init(terminal: terminal, scene: scene, owner: owner)
        addTab(inheritingFrom: source, context: .window)
    }

    /// A window whose only tab is in `directory` and is given `firstInput`: the line its shell runs first.
    convenience init(
        terminal: TerminalApp, scene: SceneEngine?, owner: TerminalWindowOwner, directory: String, firstInput: String
    ) {
        self.init(terminal: terminal, scene: scene, owner: owner)
        addTab(inheritingFrom: nil, context: .window, directory: directory, firstInput: firstInput)
    }

    /// A window brought back from the saved session: its tabs in their
    /// order, each in its saved directory, or in the home directory when
    /// that is gone, with its name and the selection it had. Each tab shows
    /// its custom name or the title the terminal last set, until the new
    /// shell sets its own. The programs that ran in it are not started again.
    convenience init(
        terminal: TerminalApp, scene: SceneEngine?, owner: TerminalWindowOwner, restoring state: WindowState
    ) {
        self.init(terminal: terminal, scene: scene, owner: owner)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var restored = Restore.strip(from: state, makeID: UUID.init)
        for (index, tab) in restored.tabs.enumerated() {
            let directory = Restore.directory(for: tab.pwd, home: home, isDirectory: Self.isDirectory)
            let surface = terminal.makeSurface(
                workingDirectory: directory, inheritingFrom: nil, context: index == 0 ? .window : .tab,
                environment: Self.agentEnvironment(for: tab.id))
            // The tab's directory is the one its terminal started in, until
            // the shell reports another.
            restored.update(tab.id, pwd: directory)
            install(surface, for: tab.id)
        }
        strip = restored
        tabsChanged()
    }

    /// What a tab's program is told about its tab, for the hooks.
    private static func agentEnvironment(for id: Tab.ID) -> [String: String] {
        ["COZYDEV_TAB": id.uuidString, "COZYDEV_SOCKET": AgentStore.socketPath]
    }

    private static func isDirectory(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        if let sheetObserver { NotificationCenter.default.removeObserver(sheetObserver) }
        for observer in activeObservers { NotificationCenter.default.removeObserver(observer) }
        if let reduceMotionObserver { NSWorkspace.shared.notificationCenter.removeObserver(reduceMotionObserver) }
    }

    /// The scene fills the whole window, up to its top edge. The window's
    /// buttons and the tabs lie in the title bar on top of it, straight on
    /// the scene or, with the `tabRowGlass` setting, on a row of frosted
    /// glass (`TabRowStyle`). The terminals start under the row.
    private func buildContent(in window: NSWindow) {
        let content = NSView()
        window.contentView = content

        tabBar.delegate = self
        // Both are called from inside the scene's `update()`, so the lights are
        // refreshed after it, never in it.
        sceneView?.onMotionChange = { [weak self, weak tabBar] motion in
            if case .moving = motion { tabBar?.sweeps = true } else { tabBar?.sweeps = false }
            self?.setNeedsLightsRefresh()
        }
        sceneView?.onAlarmCanMoveChange = { [weak self] _ in self?.setNeedsLightsRefresh() }

        let scene: NSView = sceneView ?? Self.plainInk()
        scene.frame = content.bounds
        scene.autoresizingMask = [.width, .height]
        content.addSubview(scene)

        for view in [tabBar, stage] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        content.addSubview(stage)
        let constraints = [
            stage.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stage.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stage.topAnchor.constraint(equalTo: tabBar.bottomAnchor),
            stage.bottomAnchor.constraint(equalTo: content.bottomAnchor),

            tabBar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            tabBar.topAnchor.constraint(equalTo: content.topAnchor),
            tabBar.heightAnchor.constraint(equalToConstant: TabBarView.height),
        ]
        content.addSubview(tabBar)
        NSLayoutConstraint.activate(constraints)
        showGlassRow(tabBar.style == .glassRow)
        stage.onLayout = { [weak self] in self?.layoutText() }
        // Another theme may be one of glyphs, or the man's, which reads only what it read before the sum.
        sceneView?.onContentChange = { [weak self] in
            guard let self else { return }
            self.layoutText()
            // A new front is chosen from now: a tenth or an event from before the theme came is no new one.
            self.front = FrontTrack()
            self.updateSceneSignals()
            self.windowOwner?.sceneContentChanged()
        }
    }

    /// Puts the frosted glass under the tab row, or takes it away.
    private func showGlassRow(_ on: Bool) {
        guard let content = window?.contentView else { return }
        if !on {
            glass?.removeFromSuperview()
            glass = nil
            return
        }
        guard glass == nil else { return }
        let glass = Self.glassRow()
        content.addSubview(glass, positioned: .below, relativeTo: tabBar)
        NSLayoutConstraint.activate([
            glass.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            glass.topAnchor.constraint(equalTo: content.topAnchor),
            glass.bottomAnchor.constraint(equalTo: tabBar.bottomAnchor),
        ])
        self.glass = glass
    }

    /// The tab look, the row's glass or the text's width was changed, here or from outside.
    private func settingChanged(_ key: String) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.settingChanged(key) }
            return
        }
        switch key {
        case TabLook.key, TabRowStyle.glassKey:
            let style = TabRowStyle.current()
            tabBar.apply(style: style, look: TabLook.current())
            showGlassRow(style == .glassRow)
        case TextWidth.columnsKey, TextWidth.gapKey:
            layoutText()
        case SceneSourceSetting.key:
            sourceChanged()
        default: break
        }
    }

    /// Makes each terminal as wide as `TextWidth` says for the stage's width
    /// and the terminal's own cells. The padding beside the columns is
    /// measured from the terminal as it stands, so a terminal not yet laid
    /// out at its size is measured again after the first pass.
    private func layoutText() {
        let rule = TextWidth.current()
        let bounds = stage.bounds
        let sceneHeight: CGFloat? = sceneView.flatMap { $0.contentScales ? $0.bounds.height : nil }
        for surface in surfaces.values {
            for _ in 0..<2 {
                let grid = surface.grid
                let measured = surface.frame.width - CGFloat(grid.columns) * grid.cellWidth
                let padding = grid.columns > 0 && measured >= 0 ? measured : 0
                let width = rule.width(available: bounds.width, cell: grid.cellWidth, padding: padding, sceneHeight: sceneHeight)
                let frame = NSRect(x: 0, y: 0, width: width, height: bounds.height)
                if surface.frame == frame { break }
                surface.frame = frame
            }
        }
        syncTextRight()
    }

    /// Tells the scene where the selected tab's text ends on the right, in its
    /// own points, so the fireflies can climb beside the text.
    private func syncTextRight() {
        guard let sceneView, let surface = selectedSurface ?? surfaces.values.first else { return }
        sceneView.textRight = Double(sceneView.convert(surface.frame, from: stage).maxX)
    }

    /// The tab row's frosted glass: the scene shows through it blurred and
    /// darkened, with a faint line along its lower edge.
    private static func glassRow() -> NSView {
        let glass = NSVisualEffectView()
        glass.translatesAutoresizingMaskIntoConstraints = false
        glass.appearance = NSAppearance(named: .darkAqua)
        glass.material = .hudWindow
        glass.blendingMode = .withinWindow
        glass.state = .active
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        // As wide as the glass, which is still empty here and grows with it.
        line.frame = NSRect(x: 0, y: 0, width: 0, height: 1)
        line.autoresizingMask = [.width, .maxYMargin]
        glass.addSubview(line)
        return glass
    }

    /// What the stage shows when there is no scene: the scene's ink, #0e1430.
    private static func plainInk() -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = CGColor(srgbRed: 0x0e / 255.0, green: 0x14 / 255.0, blue: 0x30 / 255.0, alpha: 1)
        return view
    }

    // MARK: Tabs

    var selectedSurface: TerminalSurfaceView? {
        strip.selectedID.flatMap { surfaces[$0] }
    }

    func owns(_ surface: TerminalSurfaceView) -> Bool {
        tabID(of: surface) != nil
    }

    private func tabID(of surface: TerminalSurfaceView) -> Tab.ID? {
        surfaces.first { $0.value === surface }?.key
    }

    /// A new tab after the selected one, in its directory.
    func newTab() {
        addTab(inheritingFrom: selectedSurface, context: .tab)
    }

    /// A new tab after the selected one, in `directory`, whose shell is given `firstInput`: the line it runs first.
    func newTab(in directory: String, firstInput: String) {
        addTab(inheritingFrom: selectedSurface, context: .tab, directory: directory, firstInput: firstInput)
    }

    /// A new tab after the selected one. A `directory` is where it starts; without one it inherits the source's as
    /// Ghostty's config lets it.
    private func addTab(
        inheritingFrom source: TerminalSurfaceView?, context: SurfaceContext, directory: String? = nil,
        firstInput: String? = nil
    ) {
        // The id comes first so that the terminal's environment can carry it.
        let id = UUID()
        let surface = terminal.makeSurface(
            workingDirectory: directory, inheritingFrom: source, context: context,
            environment: Self.agentEnvironment(for: id), firstInput: firstInput)
        // The tab's directory is the one its terminal started in, inherited
        // from the source, until the shell reports another.
        let tab = Tab(id: id, title: surface.title, pwd: surface.pwd ?? surface.startingDirectory)
        install(surface, for: tab.id)
        strip.add(tab)
        tabsChanged()
    }

    private func install(_ surface: TerminalSurfaceView, for id: Tab.ID) {
        surface.frame = stage.bounds
        // The window lays its terminals out itself (`layoutText`).
        surface.autoresizingMask = []
        surface.isWindowVisible = isWindowVisible
        // The surface asks before it counts an input, so one in a window
        // that is not in front never uses up its throttle.
        surface.acceptsUserInput = { [weak self] in
            guard let self else { return false }
            return NSApp.isActive && window?.isKeyWindow == true
        }
        surface.onUserInput = { [weak self] in
            self?.windowOwner?.agents.userInput(tab: id)
        }
        stage.addSubview(surface)
        surfaces[id] = surface
        layoutText()
    }

    /// Closes the tab, asking first when a program would be ended.
    func closeTab(_ id: Tab.ID) {
        guard let surface = surfaces[id] else { return }
        closeTab(id, asking: CloseRule.needsConfirmation(surfacesNeedingConfirm: [surface.needsConfirmClose]))
    }

    private func closeTab(_ id: Tab.ID, asking: Bool) {
        guard surfaces[id] != nil else { return }
        guard asking else {
            removeTab(id)
            return
        }
        ask(
            .tab(id),
            message: String(localized: "Close this tab?"),
            detail: String(localized: "A program is still running in it and would be ended.")
        ) { [weak self] in self?.removeTab(id) }
    }

    /// Ends the tab's terminal now. The last tab takes the window with it.
    /// The focus moves only when the closed tab was the one showing, so a
    /// tab closing in the background leaves the find bar or a rename alone.
    private func removeTab(_ id: Tab.ID) {
        guard let surface = surfaces.removeValue(forKey: id) else { return }
        let wasSelected = id == strip.selectedID
        searchBars.removeValue(forKey: id)?.removeFromSuperview()
        setProgress(nil, for: id)
        surface.close()
        strip.close(id)
        windowOwner?.agents.forget(id)
        if strip.tabs.isEmpty {
            window?.close()
        } else {
            tabsChanged(focus: wasSelected)
        }
    }

    func closeWindow() {
        window?.performClose(nil)
    }

    func goToTab(_ target: TabTarget) {
        switch target {
        case .previous: strip.selectPrevious()
        case .next: strip.selectNext()
        case .last: strip.select(number: 9)
        case .index(let number): strip.select(number: number)
        }
        tabsChanged()
    }

    func moveTab(_ id: Tab.ID, by offset: Int) {
        strip.move(id, by: offset)
        tabsChanged()
    }

    func renameTab(_ id: Tab.ID) {
        guard surfaces[id] != nil else { return }
        if strip.selectedID != id {
            strip.select(id)
            tabsChanged()
        }
        tabBar.beginRenaming(id)
    }

    /// The tab's frame in window coordinates, cut to what shows of it in
    /// the bar; for a tab scrolled out of sight, the edge of the bar it is
    /// hidden behind. The fireflies' tab is placed from the same frame
    /// (`sceneSignalsMayHaveChanged`).
    func tabFrame(_ id: Tab.ID) -> NSRect? {
        tabBar.frame(of: id)
    }

    /// Brings the bar, the visible terminal, the focus and the window title
    /// in line with the strip, and has the session saved. A new title alone
    /// does not save it: programs such as Claude Code retitle their tab
    /// many times a minute, and the next save or the quit takes the title
    /// along.
    private func tabsChanged(focus: Bool = true, saving: Bool = true) {
        if saving { windowOwner?.sessionDidChange() }
        tabBar.show(strip.tabs, selected: strip.selectedID)
        let selected = strip.selectedID
        if selected != selectedTab {
            selectedTab = selected
            selectedSince = Date()
        }
        window?.title = strip.selectedIndex.map { strip.tabs[$0].displayName } ?? "cozydev"

        // The new tab shows and takes the focus before the old one hides:
        // AppKit would otherwise hand the focus to some other view first.
        if let id = selected, let surface = surfaces[id] {
            surface.isTabVisible = true
            if focus, !tabBar.isRenaming, window?.firstResponder !== surface {
                window?.makeFirstResponder(surface)
            }
        }
        for (id, surface) in surfaces where id != selected {
            surface.isTabVisible = false
        }
        for (id, bar) in searchBars {
            bar.isHidden = id != selected
        }
        syncTextRight()
        sceneSignalsMayHaveChanged()
    }

    /// Brings the tab and its window forward, for a clicked notification.
    func bringForward(_ id: Tab.ID) {
        guard surfaces[id] != nil, let window else { return }
        strip.select(id)
        tabsChanged()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: Ghostty's events

    func handle(_ event: TerminalEvent, from surface: TerminalSurfaceView) {
        guard let id = tabID(of: surface) else { return }
        switch event {
        case .titleChanged(let title):
            strip.update(id, title: title)
            tabsChanged(focus: false, saving: false)
        case .pwdChanged(let pwd):
            strip.update(id, pwd: pwd)
            tabsChanged(focus: false)
        case .newTab:
            newTab()
        case .closeTab:
            closeTab(id)
        case .closeRequested(let processAlive):
            closeTab(id, asking: processAlive)
        case .closeWindow:
            closeWindow()
        case .gotoTab(let target):
            goToTab(target)
        case .moveTab(let offset):
            moveTab(id, by: offset)
        case .promptTabTitle:
            renameTab(id)
        case .progress(let state):
            setProgress(state, for: id)
        case .childExited:
            // A program that has ended reports no more progress.
            setProgress(nil, for: id)
            windowOwner?.agents.programExited(tab: id)
        case .programStatus(let report):
            windowOwner?.agents.report(report, tab: id)
        case .promptStarted:
            windowOwner?.agents.promptStarted(tab: id)
        case .openURL(let url):
            openLink(url)
        case .notification(let title, let body):
            notify(from: id, title: title, body: body)
        case .searchStarted(let needle):
            showSearch(for: id, needle: needle)
        case .searchTotal(let total):
            searchBars[id]?.setTotal(total)
        case .searchSelected(let selected):
            searchBars[id]?.setSelected(selected)
        case .searchEnded:
            endSearch(for: id)
        case .cellSizeChanged:
            layoutText()
        default:
            // New windows are the app's; the pointer's shape is set by the
            // terminal itself; an exited program's message is Ghostty's.
            break
        }
    }

    // MARK: Agents

    /// The dots of the tabs here that the store says have changed.
    func agentsChanged(_ tabs: Set<Tab.ID>) {
        guard let agents = windowOwner?.agents else { return }
        let now = Date()
        var mine = false
        for id in tabs where surfaces[id] != nil {
            tabBar.setDot(agents.agent(id).dot(at: now), for: id)
            mine = true
        }
        // A scene that follows every agent reads every tab of every window.
        if mine || followsEveryAgent { sceneSignalsMayHaveChanged() }
    }

    /// A session outside any tab changed: only a scene that follows every agent reads it.
    func outsideChanged() {
        guard !isClosed, followsEveryAgent else { return }
        updateSceneSignals()
    }

    /// A commit outside any tab grew the garden a glyph scene that follows every agent shows.
    func outsideCommitted(at moment: Date) {
        guard !isClosed else { return }
        outsideCommitAt = moment
        updateSceneSignals()
    }

    /// A session turned stalled or a limit's reset passed: no signal moved, but a scene that reads numbers is asked
    /// again, as for any change of the numbers' stamps alone.
    func clockTurned() {
        guard !isClosed, let sceneView else { return }
        if !updateSceneSignals(), sceneView.contentReadsNumbers { sceneView.signalsChanged() }
    }

    /// What the scene follows was changed in the settings: it is asked again at once, from a front not yet chosen.
    private func sourceChanged() {
        guard !isClosed, let sceneView else { return }
        front = FrontTrack()
        // The man's themes follow the window's tabs whatever the choice, so their signals did not change.
        if !updateSceneSignals(), sceneView.contentIsGlyphs { sceneView.signalsChanged() }
    }

    /// Whether this window's scene follows every agent on the Mac: the setting says so and the scene is a glyph
    /// theme. The man's themes always follow the window's tabs.
    private var followsEveryAgent: Bool {
        guard let sceneView, let owner = windowOwner, sceneView.contentIsGlyphs else { return false }
        return SceneSourceSetting.source(owner.store.defaults) == .all
    }

    /// The day's garden may have changed: a commit that shows came at the moment, or, with nil, the day may have
    /// turned at 06:00.
    func gardenChanged(at moment: Date?) {
        guard !isClosed else { return }
        if let moment { commitAt = moment }
        updateSceneSignals()
    }

    /// The work day began or stopped counting, or turned: the window's signals carry the app's.
    func workDayChanged() {
        guard !isClosed else { return }
        updateSceneSignals()
    }

    /// Whether the day and the garden count every session may have changed (`TerminalWindowOwner.countsEverySession`):
    /// the garden is laid in afresh, and the scene is asked again if it differs.
    func everySessionMayHaveChanged() {
        guard !isClosed else { return }
        updateSceneSignals()
    }

    /// The man is asked to welcome you, at the moment: this is the day's first window, or you are back at the Mac
    /// after twenty minutes away. The director waits ten seconds for the scene to move and for him to stand calmly.
    func welcome(at moment: Date) {
        guard !isClosed else { return }
        welcomeAt = moment
        updateSceneSignals()
    }

    /// You typed in cozydev, in any window: the scene's signals carry the app's time of it.
    func typedChanged() {
        guard !isClosed else { return }
        updateSceneSignals()
    }

    /// The Mac woke from sleep, after the store's timed step has caught up:
    /// the window's signals are worked out again at the new time, and the
    /// scene decides again with its alarm's end timed afresh.
    func systemDidWake() {
        guard !isClosed else { return }
        sceneSignalsMayHaveChanged()
        sceneView?.systemDidWake()
    }

    /// Lights the tabs and works out the scene's signals again, whenever something they depend on may have changed.
    private func sceneSignalsMayHaveChanged() {
        // The tabs light up even in a window without a scene, or with COZYDEV_SCENE_SIGNALS.
        refreshLights()
        updateSceneSignals()
    }

    /// Works out the window's signals again and tells the scene when they
    /// differ: the selected tab's, or the beckon of the background tab the man
    /// glances up at (`AlarmChoice`), with the tab's middle and its own bottom edge
    /// in the scene view's points. Called when the store changes, including its timed
    /// steps at 5 and 30 minutes that stop and end a beckon, and when a tab
    /// is selected, opened, closed, moved or scrolled, or the window resized.
    /// Never per frame. `COZYDEV_SCENE_SIGNALS` wins when it is set.
    /// The event rides on the beckon of the tab it plays for, chosen at the same moment.
    /// The garden is the app's: its count as far as a garden shows, and when its newest commit came. So is the
    /// time you last typed in cozydev, which moves at most once a minute. The welcome is this window's. The
    /// selected tab goes with its count of subagents, so the scene can tell a tab change from a subagent's start.
    /// A glyph scene reads the new words too: with the window's tabs, the plan and the events of the selected tab and
    /// the limit, the quiet and the counts over the tabs that have an agent (`AgentSum.fill`); following every agent,
    /// the sum of every session in a tab or outside any (`AgentSum.signals`), with no beckon. True when the scene was
    /// asked again.
    @discardableResult
    private func updateSceneSignals() -> Bool {
        guard let sceneView, !isClosed, Debug.sceneSignals == nil, let owner = windowOwner else { return false }
        let agents = owner.agents
        let now = Date()
        var next: SceneSignals
        if followsEveryAgent {
            let views = agents.views(at: now)
            next = AgentSum.signals(views, frontSince: front.since(AgentSum.front(of: views), at: now), at: now)
        } else {
            next = tabSignals(in: sceneView, agents: agents, at: now)
        }
        // The app's part: the garden, which a glyph scene sees grow by commits outside any tab where every session
        // counts, the moments and the day. The welcome is this window's.
        let app = AppSignals(
            gardenCommits: owner.garden.commits, outsideCommits: owner.outsideCommits,
            commitAt: commitAt, outsideCommitAt: outsideCommitAt,
            typedAt: agents.typedAt, welcomeAt: welcomeAt, workDay: owner.workDay.state)
        SceneCompose.finish(&next, everySession: owner.countsEverySession && sceneView.contentIsGlyphs, app: app)
        // An empty garden has no newest commit: yesterday's moment goes with yesterday's garden.
        if next.commits == 0 {
            commitAt = nil
            outsideCommitAt = nil
        }
        guard next != sceneSignals else { return false }
        // The stamps a glyph theme's numbers are worked out from move on every hook event: a scene that reads no
        // number is not asked again for them alone, so a still window is not looked at for nothing.
        let asks = sceneView.contentReadsNumbers || !next.differsOnlyInNumbers(from: sceneSignals)
        sceneSignals = next
        if asks { sceneView.signalsChanged() }
        return asks
    }

    /// The window's own tabs' signals, as before the sum: the selected tab's, or the beckon of the background tab the
    /// man glances up at. A glyph scene has the new words laid in from the tabs that have an agent.
    private func tabSignals(in sceneView: SceneView, agents: AgentStore, at now: Date) -> SceneSignals {
        let tabs = strip.tabs.map { (id: $0.id, agent: agents.agent($0.id)) }
        // `Beckon` carries no tab id, so the tab it is placed for is kept as it is placed: the one choice
        // `AlarmChoice.signals` makes at `now`, never a second one at another moment.
        var beckoned: Tab.ID?
        var next = AlarmChoice.signals(tabs: tabs, selected: strip.selectedID, at: now) { [weak self] id in
            beckoned = id
            return self?.scenePlace(of: id, in: sceneView)
        }
        // The event rides on the beckon of the tab it plays for.
        if next.beckon != nil, let cue = lights.cue, cue.tab == beckoned {
            next.beckon?.cue = cue
        }
        // A tenth that rose in another tab is not caught when you come to it: the stack changes with no catch.
        next.lastTenthAt = SceneSignals.tenthSeen(next.lastTenthAt, selectedSince: selectedSince)
        // The tab the subagents are counted in: when it changes, the small klumps are where they belong at once.
        next.selected = strip.selectedID
        // What a glyph theme's numbers are worked out from: stamps and a flag, never a value that moves by itself.
        next.waitedSince = AlarmChoice.waited(tabs: tabs, selected: strip.selectedID, at: now)
        next.activityAt = tabs.compactMap { $0.agent.eventAt }.max()
        next.tabsWorking = tabs.contains { $0.agent.works(at: now) }
        // The man's themes get no new signal.
        guard sceneView.contentIsGlyphs else { return next }
        let views = AgentSum.tabViews(tabs, at: now)
        let front = tabs.first { $0.id == strip.selectedID }?.agent.view(at: now)
        AgentSum.fill(&next, front: front, frontSince: selectedSince, over: views, at: now)
        return next
    }

    // MARK: Lights

    /// The tab, from the window into the scene view's points: its middle, and
    /// how far down from the scene's top edge its own bottom edge is.
    private func scenePlace(of id: Tab.ID, in sceneView: SceneView) -> (x: Double, top: Double)? {
        guard let frame = tabBar.frame(of: id) else { return nil }
        let tab = sceneView.convert(frame, from: nil)
        let top = sceneView.isFlipped ? tab.maxY : sceneView.bounds.maxY - tab.minY
        return (x: Double(tab.midX), top: Double(top))
    }

    /// Has the lights refreshed once, soon, on the main queue: for whatever
    /// may call from inside the scene's `update()`, and so that several
    /// changes at once make one refresh.
    private func setNeedsLightsRefresh() {
        guard !needsLightsRefresh, !isClosed else { return }
        needsLightsRefresh = true
        DispatchQueue.main.async { [weak self] in
            guard let self, needsLightsRefresh else { return }
            refreshLights(pushingCue: true)
        }
    }

    /// Hands the waits to `LightCues` and shows what it says on the tabs. A
    /// wait's light is the colour of its question or its finish; the event
    /// stands still when the user's settings hold the man still, when there is
    /// no man to fly from, or with Reduce Motion, but never because the window
    /// cannot be seen: then it waits for the window instead. With
    /// `pushingCue`, a cue that changed goes to the scene as well; from
    /// `sceneSignalsMayHaveChanged` it goes there next anyway.
    private func refreshLights(pushingCue: Bool = false) {
        needsLightsRefresh = false
        guard !isClosed, let agents = windowOwner?.agents else { return }
        let now = Date()
        let selected = strip.selectedID
        let tabs = strip.tabs.map { (id: $0.id, agent: agents.agent($0.id)) }
        var waits: [WaitingTab] = []
        for (id, agent) in tabs where agent.alarm(at: now) != .off {
            guard let since = agent.waitingSince else { continue }
            let light: AlarmLight
            switch agent.waiting(at: now) {
            case .urgent: light = .urgent
            case .asking: light = .asking
            case .done, .failed: light = .done
            case .none: continue
            }
            waits.append(WaitingTab(id: id, light: light, since: since))
        }
        let chosen: UUID?
        switch AlarmChoice.choose(tabs: tabs, selected: selected, at: now) {
        case .tab(let id): chosen = id
        case .lantern: chosen = selected
        case .none: chosen = nil
        }
        let still = sceneView.map { !$0.alarmCanMove || !$0.hasMan } ?? true
            || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let before = lights.cue
        lights.update(waits: waits, chosen: chosen, selected: selected, visible: isWindowVisible, still: still, at: now)
        var faint: [FaintGlow] = []
        for tab in strip.tabs {
            let light = lights.tabLight(tab.id, at: now)
            tabBar.setLight(light, for: tab.id)
            if case .faint(let alarm) = light, let sceneView, let place = scenePlace(of: tab.id, in: sceneView) {
                faint.append(FaintGlow(tab: tab.id, x: place.x, top: place.top, light: alarm))
            }
        }
        // Each faint tab keeps a still glow behind it in the scene. This runs
        // with every change of the lights and, through
        // `sceneSignalsMayHaveChanged`, whenever the tabs move or the window
        // resizes, so the glows follow their tabs.
        sceneView?.setFaintGlows(faint)
        scheduleLightsTimer(after: now)
        if pushingCue, lights.cue != before { updateSceneSignals() }
    }

    /// One timer, at the cue's next step. Its tolerance is under a frame, so
    /// the answer starts as the swarm arrives.
    private func scheduleLightsTimer(after now: Date) {
        guard let next = lights.nextChange(after: now) else {
            lightsTimer?.invalidate()
            lightsTimer = nil
            return
        }
        if let timer = lightsTimer, timer.isValid, timer.fireDate == next { return }
        lightsTimer?.invalidate()
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            self?.lightsTimer = nil
            self?.refreshLights(pushingCue: true)
        }
        timer.tolerance = 1.0 / 60
        RunLoop.main.add(timer, forMode: .common)
        lightsTimer = timer
    }

    // MARK: Progress

    /// Shows the tab's progress, or takes it away. A report lasts 15 seconds
    /// unless another one comes (`ProgressTimeout`), so a program killed
    /// mid-task does not leave its bar behind.
    private func setProgress(_ state: ProgressState?, for id: Tab.ID) {
        tabBar.setProgress(state, for: id)
        if state == nil {
            progressTimeout.cleared(id)
        } else {
            progressTimeout.reported(id, at: Date())
        }
        scheduleProgressTimer()
    }

    /// One timer for the window, set for the report that runs out first. A
    /// report that was renewed meanwhile is simply not expired yet when the
    /// timer fires, and the timer is set again for it, so a program that
    /// reports many times a second costs no timer per report.
    private func scheduleProgressTimer() {
        guard let next = progressTimeout.nextExpiry else {
            progressTimer?.invalidate()
            progressTimer = nil
            return
        }
        if let timer = progressTimer, timer.isValid, timer.fireDate <= next { return }
        progressTimer?.invalidate()
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            self?.progressTimerFired()
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        progressTimer = timer
    }

    private func progressTimerFired() {
        progressTimer = nil
        for id in progressTimeout.expire(at: Date()) {
            tabBar.setProgress(nil, for: id)
        }
        scheduleProgressTimer()
    }

    // MARK: Links

    /// A ⌘-clicked link, by `LinkRule`: web and mail links open, a file on
    /// this Mac shows in Finder, a file on another host is refused with a
    /// beep, and anything else asks first. A file URL is never opened.
    func openLink(_ url: URL) {
        switch LinkRule.action(for: url) {
        case .open:
            NSWorkspace.shared.open(url)
        case .reveal:
            // Rebuilt from the path alone, so that "localhost" goes.
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: url.path).standardizedFileURL])
        case .ask:
            askToOpen(url)
        case .refuse:
            NSSound.beep()
        }
    }

    /// A sheet that shows the whole URL and the app it would open in.
    /// Cancel is the default button.
    private func askToOpen(_ url: URL) {
        guard let window else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Open this link?")
        if let app = NSWorkspace.shared.urlForApplication(toOpen: url) {
            let name = FileManager.default.displayName(atPath: app.path)
            alert.informativeText = String(localized: "A program in the terminal printed it. It would open in \(name).")
        } else {
            alert.informativeText = String(localized: "A program in the terminal printed it. No app on this Mac opens links like it.")
        }
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Open"))
        alert.accessoryView = Self.linkView(LinkRule.displayString(for: url))
        alert.beginSheetModal(for: window) { response in
            guard response == .alertSecondButtonReturn else { return }
            NSWorkspace.shared.open(url)
        }
    }

    /// The URL in a selectable, scrolling field, so that a long one is seen
    /// whole.
    private static func linkView(_ text: String) -> NSView {
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 0, width: 360, height: 72)
        scroll.borderType = .bezelBorder
        if let textView = scroll.documentView as? NSTextView {
            textView.isEditable = false
            textView.isSelectable = true
            textView.isRichText = false
            textView.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
            textView.string = text
        }
        return scroll
    }

    // MARK: Notifications

    /// Shown only while cozydev is not the active application (`NotificationRule`).
    private func notify(from id: Tab.ID, title: String, body: String) {
        guard let index = strip.tabs.firstIndex(where: { $0.id == id }) else { return }
        // A tab with an agent record gets cozydev's own notification from its
        // state (`AppDelegate.notifyWaits`); the program's would double it.
        guard NotificationRule.shouldPostProgramNotification(
            appIsActive: NSApp.isActive, tabHasAgent: windowOwner?.agents.agent(id).notifies ?? false)
        else { return }
        windowOwner?.notifier.post(title: title, body: body, tabName: strip.tabs[index].displayName, tab: id)
    }

    // MARK: Search

    /// Ghostty started a search (⌘F, or ⌘E with a selection as the needle).
    /// The bar appears, or takes the new needle, and gets the focus when its
    /// tab is the one showing.
    func showSearch(for id: Tab.ID, needle: String) {
        guard surfaces[id] != nil else { return }
        let bar = searchBars[id] ?? makeSearchBar(for: id)
        if !needle.isEmpty { bar.setNeedle(needle) }
        if id == strip.selectedID {
            bar.isHidden = false
            bar.focus()
        }
    }

    private func makeSearchBar(for id: Tab.ID) -> SearchBar {
        let bar = SearchBar()
        bar.delegate = self
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.isHidden = id != strip.selectedID
        stage.addSubview(bar, positioned: .above, relativeTo: nil)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: stage.topAnchor, constant: 8),
            // At the text's right edge, not over the scene beside it.
            bar.trailingAnchor.constraint(equalTo: (surfaces[id] ?? stage).trailingAnchor, constant: -8),
        ])
        searchBars[id] = bar
        return bar
    }

    /// Takes the bar away. When it had the focus, the terminal gets it back.
    private func endSearch(for id: Tab.ID) {
        guard let bar = searchBars.removeValue(forKey: id) else { return }
        let hadFocus = bar.hasFocus
        bar.removeFromSuperview()
        if hadFocus, id == strip.selectedID, let surface = surfaces[id] {
            window?.makeFirstResponder(surface)
        }
    }

    private func tabID(of bar: SearchBar) -> Tab.ID? {
        searchBars.first { $0.value === bar }?.key
    }

    func searchBar(_ bar: SearchBar, perform action: String) {
        guard let id = tabID(of: bar) else { return }
        surfaces[id]?.perform(action)
    }

    /// Esc or the close button: Ghostty ends the search, and the focus goes
    /// back to the terminal.
    func searchBarWantsToClose(_ bar: SearchBar) {
        guard let id = tabID(of: bar) else { return }
        surfaces[id]?.perform("end_search")
        searchBars.removeValue(forKey: id)
        bar.removeFromSuperview()
        if id == strip.selectedID, let surface = surfaces[id] {
            window?.makeFirstResponder(surface)
        }
    }

    // MARK: Menu actions

    @objc func newWindow(_ sender: Any?) {
        windowOwner?.openWindow(inheritingFrom: selectedSurface)
    }

    @objc func newTab(_ sender: Any?) {
        newTab()
    }

    @objc func closeSelectedTab(_ sender: Any?) {
        guard let id = strip.selectedID else { return }
        closeTab(id)
    }

    @objc func closeWindow(_ sender: Any?) {
        closeWindow()
    }

    @objc func selectPreviousTab(_ sender: Any?) {
        goToTab(.previous)
    }

    @objc func selectNextTab(_ sender: Any?) {
        goToTab(.next)
    }

    @objc func renameSelectedTab(_ sender: Any?) {
        guard let id = strip.selectedID else { return }
        renameTab(id)
    }

    @objc func selectTabByNumber(_ sender: Any?) {
        guard let number = (sender as? NSMenuItem)?.tag else { return }
        goToTab(number == 9 ? .last : .index(number))
    }

    // Edit and View: Ghostty's binding actions on the selected terminal. A
    // text field being typed in answers copy:, paste: and selectAll: before
    // they get here.

    @objc func copy(_ sender: Any?) {
        selectedSurface?.perform("copy_to_clipboard")
    }

    @objc func paste(_ sender: Any?) {
        selectedSurface?.perform("paste_from_clipboard")
    }

    override func selectAll(_ sender: Any?) {
        selectedSurface?.perform("select_all")
    }

    @objc func findInTerminal(_ sender: Any?) {
        selectedSurface?.perform("start_search")
    }

    @objc func findNextInTerminal(_ sender: Any?) {
        selectedSurface?.perform("navigate_search:next")
    }

    @objc func findPreviousInTerminal(_ sender: Any?) {
        selectedSurface?.perform("navigate_search:previous")
    }

    @objc func increaseFontSize(_ sender: Any?) {
        selectedSurface?.perform("increase_font_size:1")
    }

    @objc func decreaseFontSize(_ sender: Any?) {
        selectedSurface?.perform("decrease_font_size:1")
    }

    @objc func resetFontSize(_ sender: Any?) {
        selectedSurface?.perform("reset_font_size")
    }

    // MARK: Tab bar

    func tabBar(_ bar: TabBarView, select id: Tab.ID) {
        strip.select(id)
        tabsChanged()
    }

    func tabBar(_ bar: TabBarView, close id: Tab.ID) {
        closeTab(id)
    }

    func tabBar(_ bar: TabBarView, move id: Tab.ID, to index: Int) {
        strip.move(id, to: index)
        tabsChanged(focus: false)
    }

    func tabBar(_ bar: TabBarView, didRename id: Tab.ID, to name: String?) {
        if let name { strip.rename(id, to: name) }
        tabsChanged()
    }

    func tabBarWantsNewTab(_ bar: TabBarView) {
        newTab()
    }

    func tabBarTabsMoved(_ bar: TabBarView) {
        sceneSignalsMayHaveChanged()
    }

    func tabBarWantsUpdate(_ bar: TabBarView) {
        windowOwner?.showUpdate()
    }

    func tabBarDismissesUpdate(_ bar: TabBarView) {
        windowOwner?.marks.apply(.dismissed)
    }

    /// The form the tab row's update mark shows in, for the remote's `state`.
    var markFormShown: String? { tabBar.markFormShown }

    // MARK: Asking before closing

    /// Asks in a sheet, then closes. While another sheet is up, such as the
    /// paste confirmation, the request waits and is made again when that
    /// sheet ends, against the state then: a program that has ended by then
    /// no longer needs asking about.
    private func ask(_ request: CloseRequest, message: String, detail: String, then close: @escaping () -> Void) {
        guard let window, asking != request else { return }
        if window.attachedSheet != nil {
            if !waitingCloses.contains(request) { waitingCloses.append(request) }
            return
        }
        asking = request
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = detail
        alert.addButton(withTitle: String(localized: "Close"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            self?.asking = nil
            if response == .alertFirstButtonReturn { close() }
        }
    }

    private func retryWaitingCloses() {
        while let window, window.isVisible, window.attachedSheet == nil, !waitingCloses.isEmpty {
            switch waitingCloses.removeFirst() {
            case .tab(let id): closeTab(id)
            case .window: closeWindow()
            }
        }
    }

    // MARK: Window

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        let running = surfaces.values.map(\.needsConfirmClose)
        guard CloseRule.needsConfirmation(surfacesNeedingConfirm: running) else { return true }
        ask(
            .window,
            message: String(localized: "Close this window?"),
            detail: String(localized: "A program is still running in one of its tabs and would be ended.")
        ) { [weak self] in self?.window?.close() }
        return false
    }

    /// The window as the session saves it.
    var windowState: WindowState {
        WindowState(strip: strip, frame: window?.frame)
    }

    func windowDidMove(_ notification: Notification) {
        windowOwner?.sessionDidChange()
    }

    func windowDidResize(_ notification: Notification) {
        windowOwner?.sessionDidChange()
        sceneSignalsMayHaveChanged()
    }

    // In full screen the empty toolbar would stay as a grey bar over the
    // tabs, so it goes while the window is in full screen, and the title bar
    // hides with the menu bar as in any app. The window has no buttons then,
    // and the tabs start at the left edge; out of it they make room for the
    // buttons again.
    func windowWillEnterFullScreen(_ notification: Notification) {
        window?.toolbar?.isVisible = false
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        tabBar.windowButtonsMoved()
    }

    func windowWillExitFullScreen(_ notification: Notification) {
        window?.toolbar?.isVisible = true
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        tabBar.windowButtonsMoved()
    }

    func windowDidFailToEnterFullScreen(_ window: NSWindow) {
        window.toolbar?.isVisible = true
        tabBar.windowButtonsMoved()
    }

    func windowWillClose(_ notification: Notification) {
        isClosed = true
        progressTimer?.invalidate()
        progressTimer = nil
        lightsTimer?.invalidate()
        lightsTimer = nil
        waitingCloses.removeAll()
        searchBars.removeAll()
        for surface in surfaces.values {
            surface.isWindowVisible = false
            surface.close()
        }
        let gone = Array(surfaces.keys)
        surfaces.removeAll()
        for id in gone { windowOwner?.agents.forget(id) }
        sceneView?.isWindowVisible = false
        // AppKit is still closing the window; the owner lets go after.
        DispatchQueue.main.async { [self] in
            windowOwner?.windowControllerDidClose(self)
        }
    }

    // A window that cannot be seen draws nothing: minimised, covered, on
    // another space. Each terminal still draws only when its tab is the
    // selected one as well, and the scene only when its motion says so.
    func windowDidChangeOcclusionState(_ notification: Notification) {
        syncWindowVisibility()
    }

    func windowDidMiniaturize(_ notification: Notification) {
        syncWindowVisibility()
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        syncWindowVisibility()
    }

    func syncWindowVisibility() {
        guard let window else { return }
        let visible = window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible)
        isWindowVisible = visible
        for surface in surfaces.values { surface.isWindowVisible = visible }
        sceneView?.isWindowVisible = visible
        syncWindowFront()
        setNeedsLightsRefresh()
    }

    // In front means cozydev is the active app and this is its key window
    // [mitt]; a second cozydev window beside it stands still in saver.
    func windowDidBecomeKey(_ notification: Notification) {
        syncWindowFront()
    }

    func windowDidResignKey(_ notification: Notification) {
        syncWindowFront()
    }

    private func syncWindowFront() {
        guard let window else { return }
        sceneView?.isWindowInFront = NSApp.isActive && window.isKeyWindow
    }
}

/// The area under the tab row, which tells the window when it has been laid
/// out so that the window can lay out the terminals in it.
final class StageView: NSView {
    var onLayout: (() -> Void)?

    override func layout() {
        super.layout()
        onLayout?()
    }
}
