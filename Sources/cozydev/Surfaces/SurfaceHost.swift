import AppKit
import CozyCore
import SceneEngine

/// The scene's places outside the terminal: it keeps the person's choice, makes and removes the surfaces that show
/// it, and works out their signals. A surface shows only a glyph theme; under any other the choice is kept and
/// nothing shows.
final class SurfaceHost {
    /// What the surfaces' signals are made from, at a moment: every session's view, and the app's part. The host
    /// lays in its own moments over the app's (the newest commits it heard of and its welcome).
    typealias Inputs = (_ now: Date) -> (views: [AgentView], app: AppSignals)

    private let engine: SceneEngine
    private let store: SurfaceStore
    private let inputs: Inputs

    private(set) var surfaces: [Surface] = []
    /// The choice or the surfaces changed: the menus, the Dock icon and the work day follow.
    var onChange: (() -> Void)?
    /// Told before the surfaces are let go of and made again, so a window they close is known as theirs.
    var willShow: (() -> Void)?
    /// How the panel and the backgrounds are made: the app delegate sets them, with the window list's reader.
    var makePanel: ((SurfaceChoice) -> [Surface])?
    /// Another cozydev the panel follows by its process, named through the remote alone: held here, never saved, so
    /// a restart comes up with the panel chosen and no app to stand beside.
    var panelProcess: Int32?
    var makeBackgrounds: ((SurfaceChoice) -> [Surface])?

    /// The signals every surface was given last, and since when the session in front has been in front.
    private var signals = SceneSignals()
    private var front = FrontTrack()
    /// The surfaces' own moments: the newest commit in a tab and outside any, and the last welcome.
    private var commitAt: Date?
    private var outsideCommitAt: Date?
    private var welcomeAt: Date?

    init(engine: SceneEngine, store: SurfaceStore, signals: @escaping Inputs) {
        self.engine = engine
        self.store = store
        inputs = signals
        engine.onContentChange = { [weak self] in self?.sceneContentChanged() }
        screenLayout = Self.layout()
        screensObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: NSApp, queue: .main
        ) { [weak self] _ in self?.screensChanged() }
    }

    /// Shows the place kept from the last run, once whoever made the host has given it its ways to make a panel and
    /// a background: made before them, a kept panel or background would show nothing.
    func start() {
        show()
    }

    deinit {
        if let screensObserver { NotificationCenter.default.removeObserver(screensObserver) }
    }

    /// The screens as they stood at the last look: each display with its frame.
    private var screenLayout: [String] = []
    private var screensObserver: NSObjectProtocol?

    private static func layout() -> [String] {
        BackgroundSurface.displays().map { "\($0.id) \(NSStringFromRect($0.screen.frame))" }
    }

    /// A screen came, went or changed: the backgrounds are made again for the screens there are now.
    private func screensChanged() {
        let layout = Self.layout()
        guard layout != screenLayout else { return }
        screenLayout = layout
        guard store.choice.shown(glyphs: engine.contentIsGlyphs) == .background else { return }
        show()
        onChange?()
    }

    var choice: SurfaceChoice { store.choice }

    /// The signals every surface was given last, for a surface made by `makePanel` or `makeBackgrounds` to read.
    var currentSignals: SceneSignals { Debug.sceneSignals ?? signals }

    /// Whether the scene is a glyph theme, the only kind a place outside the terminal shows.
    var showsGlyphs: Bool { engine.contentIsGlyphs }

    /// Makes and removes surfaces to match, and keeps the choice. A place under a theme that is no glyph theme
    /// shows nothing and is kept.
    func choose(_ choice: SurfaceChoice) {
        let before = store.choice
        store.set(choice)
        if !reuse(from: before) { show() }
        onChange?()
    }

    // MARK: Signals

    /// Something a surface's signals depend on changed; with `numbersOnly`, a scene that reads no number is not asked.
    func signalsMayHaveChanged(numbersOnly: Bool) {
        guard let view = surfaces.first?.sceneView else { return }
        if !update(), numbersOnly, view.contentReadsNumbers {
            for surface in surfaces { surface.sceneView.signalsChanged() }
        }
    }

    /// The garden that shows grew by a commit in a tab at the moment, or, with nil, the day may have turned.
    func gardenChanged(at moment: Date?) {
        if let moment { commitAt = moment }
        update()
    }

    /// A commit outside any tab grew the garden at the moment.
    func outsideCommitted(at moment: Date) {
        outsideCommitAt = moment
        update()
    }

    /// The scene is asked to welcome you: you are back at the Mac after twenty minutes away.
    func welcome(at moment: Date) {
        welcomeAt = moment
        update()
    }

    func sceneContentChanged() {
        // A new front is chosen from now, as a terminal window does at a new theme.
        front = FrontTrack()
        // A glyph theme brings the chosen place in, any other takes it away; between two glyph themes the surfaces
        // stay and their views have started over with the new one.
        let shows = store.choice.shown(glyphs: engine.contentIsGlyphs) != .off
        if shows == surfaces.isEmpty {
            show()
            onChange?()
        } else {
            update()
        }
    }

    func systemDidWake() {
        update()
        for surface in surfaces { surface.sceneView.systemDidWake() }
    }

    /// Works out the surfaces' signals again and offers them to every surface's scene. True when the scenes were
    /// asked again.
    @discardableResult
    private func update() -> Bool {
        guard !surfaces.isEmpty else { return false }
        let now = Date()
        let made = inputs(now)
        var app = made.app
        app.commitAt = commitAt
        app.outsideCommitAt = outsideCommitAt
        app.welcomeAt = welcomeAt
        let next = SceneCompose.surface(
            made.views, frontSince: front.since(AgentSum.front(of: made.views), at: now), app: app, at: now)
        // An empty garden has no newest commit: yesterday's moment goes with yesterday's garden.
        if next.commits == 0 {
            commitAt = nil
            outsideCommitAt = nil
        }
        let previous = signals
        signals = next
        var asked = false
        for surface in surfaces where surface.sceneView.offer(next, after: previous) { asked = true }
        return asked
    }

    // MARK: Surfaces

    /// The window there is already, laid again for a choice that keeps it a window: true when it was.
    private func reuse(from before: SurfaceChoice) -> Bool {
        let choice = store.choice
        guard before.place == .window, choice.shown(glyphs: engine.contentIsGlyphs) == .window,
              surfaces.count == 1, let window = surfaces.first as? SceneWindowSurface
        else { return false }
        lay(window, for: choice)
        return true
    }

    /// Removes every surface and makes those the choice shows now.
    private func show() {
        willShow?()
        for surface in surfaces { surface.close() }
        surfaces = []
        let choice = store.choice
        switch choice.shown(glyphs: engine.contentIsGlyphs) {
        case .off: break
        case .window: surfaces = [makeWindow(for: choice)]
        case .panel: surfaces = makePanel?(choice) ?? []
        case .background: surfaces = makeBackgrounds?(choice) ?? []
        }
        signals = SceneSignals()
        if !surfaces.isEmpty {
            // Each new scene starts from the signals as they are, before its first frame.
            update()
        }
    }

    private func makeWindow(for choice: SurfaceChoice) -> SceneWindowSurface {
        let window = SceneWindowSurface(engine: engine, signals: { [weak self] in self?.signals ?? SceneSignals() })
        if let fixed = Debug.sceneSignals { window.sceneView.signals = { fixed } }
        window.onClosedByHand = { [weak self] in
            guard let self else { return }
            var off = self.store.choice
            off.place = .off
            self.choose(off)
        }
        window.onFrameLeft = { [weak self] frame in
            guard let self, self.store.choice.place == .window else { return }
            var held = self.store.choice
            held.windowFrame = frame
            self.store.set(held)
        }
        lay(window, for: choice)
        return window
    }

    /// The window in its spot: a frame left by hand that a screen still shows, else the ready place on the screen
    /// where the window stands, or on the main screen before it stands anywhere.
    private func lay(_ window: SceneWindowSurface, for choice: SurfaceChoice) {
        window.show(place: { [weak window] in
            let screens = NSScreen.screens.map(\.visibleFrame)
            let standing = window.flatMap { $0.window.isVisible ? $0.window.screen : nil }
            guard let screen = standing ?? NSScreen.main ?? NSScreen.screens.first else { return nil }
            return choice.windowFrame.flatMap { SurfaceGeometry.held($0, on: screens) }
                ?? SurfaceGeometry.frame(choice.spot, in: screen.visibleFrame)
        }, full: choice.spot == .full, onTop: choice.keepsOnTop)
    }
}
