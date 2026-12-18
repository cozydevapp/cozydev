import AppKit
import QuartzCore
import CozyCore

/// The scene for the whole app: one content, one renderer, one GPU guard
/// and the system's motion state, shared by every window's `SceneView`.
///
/// The budget is app-wide, so every view's frames go to the one guard. The
/// engine ticks it once a second while any view's policy wants the scene to
/// move; the guard's wait at a still image counts only such seconds, so
/// that covers the wait too. When the level changes every view reschedules,
/// and a view whose layers move between the grids redraws them all.
///
/// One clock, `CACurrentMediaTime()`, counted from the moment the engine
/// was made. The engine owns `system.onChange` and `system.onReturn`.
/// Everything runs on the main thread.
///
/// The developer tools (the app with `COZYDEV_DEV=1`) reach in through a few
/// knobs, which a normal launch leaves alone: `replace(content:)` reloads the
/// scene in place, `sceneDate`, `sceneTime`, `adjustSignals`, `forcedMotion` and
/// `forcedLevel` are the remote's overrides, `hud` is the developer view, `caption` the line over every window's
/// scene, and `windowStates()` what the remote's `state` says of the windows.
public final class SceneEngine {
    /// What every window shows; `replace(content:)` swaps it.
    public private(set) var content: SceneContent

    /// Whether the content is a glyph theme, also under `LoadedScene`: only such a scene reads what the sum of every
    /// agent gives, and the man's themes read what they read before.
    public var contentIsGlyphs: Bool {
        let inner = (content as? LoadedScene)?.content ?? content
        return inner is GlyphScene || inner is GlyphFormScenes
    }
    let renderer: SceneRenderer
    let system: SystemMotionState
    /// When the engine was made; frame times and stats times count from here.
    let origin: TimeInterval

    /// The glyph rim the scene wants, 0...1: given when set, then once a minute.
    public var onTextRim: ((Double) -> Void)? {
        didSet { deliverTextRim() }
    }

    /// What the person's look sets per part of the day. Setting it tells the content and gives the rim; only when
    /// the sky's values differ does every window draw its layers again, once, since a step of the shadow changes no
    /// pixel of the scene. The world is not made again, so no man moves.
    public var tune = SceneTune() {
        didSet {
            guard tune != oldValue else { return }
            content.tuned(tune)
            if tune.skyDim != oldValue.skyDim {
                views.removeAll { $0.view == nil }
                for box in views { box.view?.redrawAll() }
            }
            deliverTextRim()
        }
    }

    /// The user is back after twenty minutes or more away from the Mac (`SystemMotionState.onReturn`): called on
    /// the main thread, after every view has decided its motion again for the same input.
    public var onReturn: (() -> Void)?

    /// Called once, on the main thread, when the first frame any window made since the engine was made has
    /// finished on the GPU: the moment the launch's own work is done and slower work may begin.
    public var onFirstFrame: (() -> Void)?
    /// Whether no frame has finished yet; a view's finished frame asks it, one branch, false after the first.
    private(set) var awaitsFirstFrame = true

    /// Where each view appends one `SceneStats` line a second
    /// (COZYDEV_SCENE_STATS), or nil for no stats at all.
    public var statsPath: String?
    /// Whether the stats line carries each timed pass's mean and count (COZYDEV_PASS_STATS=1), which needs the
    /// per-pass timer; the developer view turns both on as well.
    public var passStats = false

    /// The scene's own seconds at the engine's (`now()`), which the layers
    /// are drawn at; nil draws them at the engine's. The remote's pause and
    /// step hold it.
    public var sceneTime: ((TimeInterval) -> TimeInterval)?

    /// The scene's day at a moment of the wall clock, mapped once a frame and
    /// given to every layer as the frame's date; nil draws at the wall clock.
    /// While it is set the rim is looked at every second and given again
    /// whenever the scene's day has moved a minute, so a day sped up by the
    /// remote keeps its rim; otherwise it is given once a minute.
    public var sceneDate: ((Date) -> Date)? {
        didSet { scheduleRimTimer() }
    }

    /// How many times as fast as real time the scene's day runs (the remote's `speed`). Every window's layers are
    /// redrawn at their cadences kept to it (`LayerCadence.atDaySpeed`), so that a day sped up keeps the sky in step
    /// with the clouds and the sea; a change starts every window over, as a new content does.
    public var daySpeed: Double = 1 {
        didSet {
            guard daySpeed != oldValue else { return }
            views.removeAll { $0.view == nil }
            for box in views { box.view?.contentChanged() }
        }
    }

    /// The content's layer cadences kept to the day's speed, as the windows schedule them.
    var cadences: [LayerCadence] { content.layers.map { $0.cadence.atDaySpeed(daySpeed) } }

    /// The man's layers, the only ones that move in the alarm; empty for a content without a man.
    var manLayers: Set<Int> { Set(content.layers.indices.filter { content.layers[$0].isMan }) }

    /// The layers whose pixels can change with the man, which the alarm looks at with each of his frames.
    var manFollowers: Set<Int> { Set(content.layers.indices.filter { content.layers[$0].followsMan }) }

    /// The layers that read the lantern without following the man, which the alarm looks at when it changes.
    var lanternReaders: Set<Int> { Set(content.layers.indices.filter { content.layers[$0].readsLantern }) }

    /// The signals every window's scene is drawn with, from the ones its
    /// window gives; nil gives them as they are.
    public var adjustSignals: ((SceneSignals) -> SceneSignals)?

    /// The motion every window applies in place of the policy's, except a
    /// hidden window, which still draws nothing; nil leaves it to the policy.
    public var forcedMotion: SceneMotion? {
        didSet { if forcedMotion != oldValue { updateViews() } }
    }

    /// The level the scene is drawn at in place of the guard's, which goes on
    /// judging; nil gives the guard back its say.
    public var forcedLevel: GPUGuard.Level? {
        didSet { if forcedLevel != oldValue { updateViews() } }
    }

    /// The most frames a second a window's link asks for, below what its layers' cadences would have it ask, so what
    /// a scene costs at a lower rate can be measured (the remote's `rate`); nil leaves the cadences' own.
    public var rateCap: Int? {
        didSet { if rateCap != oldValue { updateViews() } }
    }

    /// The developer view over every window's scene.
    public var hud = false {
        didSet {
            guard hud != oldValue else { return }
            views.removeAll { $0.view == nil }
            for box in views { box.view?.syncHUD() }
        }
    }

    /// A line over every window's scene, at its lower left, with the scene's whole seconds after it; nil shows none.
    public var caption: String? {
        didSet {
            guard caption != oldValue else { return }
            views.removeAll { $0.view == nil }
            for box in views { box.view?.syncCaption() }
        }
    }

    /// The remote's `frames`, made only by `allowCapture(stateFolder:)`, which the developer tools call: a launch
    /// without the switch has none, and its views never capture.
    private var frameCapture: FrameCapture?

    /// Made for the content the engine starts with: a scene that draws itself steps down to half its frames first.
    private var gpuGuard: GPUGuard
    private var views: [WeakView] = []
    private var madeViews = 0
    private var guardTimer: Timer?
    /// When the guard was last ticked, to see a sleep in between.
    private var lastGuardTick: TimeInterval?
    private var rimTimer: Timer?
    /// When the rim was last given, on the wall clock and on the scene's day.
    private var lastRim: (wall: TimeInterval, day: Date)?
    private var stats: (path: String, handle: FileHandle)?

    private struct WeakView {
        weak var view: SceneView?
    }

    /// Where a theme switch's ink stands: away, over the scene (fading in or in), or going once the windows that
    /// draw have made a frame of the new content.
    private enum CoverPhase { case away, covered, uncovering }
    private var coverPhase = CoverPhase.away
    /// The timer that ends the running fade, or the wait for frames.
    private var coverTimer: Timer?
    /// The uncovering that waits for frames: its seconds and its done.
    private var uncoverWait: (seconds: Double, done: () -> Void)?

    public init(renderer: SceneRenderer, content: SceneContent, system: SystemMotionState) throws {
        try content.prepare(renderer)
        self.renderer = renderer
        self.content = content
        self.system = system
        gpuGuard = GPUGuard(firstStep: content is SceneSelfDrawing ? .halfFrames : .quarterPixels)
        origin = CACurrentMediaTime()

        system.onChange = { [weak self] in self?.updateViews() }
        system.onReturn = { [weak self] in self?.onReturn?() }
        redrawsWhenChanged(content)

        scheduleRimTimer()
    }

    deinit {
        guardTimer?.invalidate()
        rimTimer?.invalidate()
        coverTimer?.invalidate()
        try? stats?.handle.close()
    }

    /// A view's frame has finished on the GPU while `awaitsFirstFrame`: the first, so `onFirstFrame` is called and
    /// let go.
    func firstFrameFinished() {
        awaitsFirstFrame = false
        let call = onFirstFrame
        onFirstFrame = nil
        call?()
    }

    /// A new view for one window, numbered 1, 2, 3… in the order they are made.
    public func makeView() -> SceneView {
        madeViews += 1
        let view = SceneView(engine: self, number: madeViews)
        views.append(WeakView(view: view))
        // A window opened while the scene is covered is covered too, and uncovered with the rest.
        if coverPhase == .covered { view.showCover(over: 0) }
        return view
    }

    /// The open view numbered `number`, or the one with the lowest number when nil, with its number: the window the
    /// developer remote's `front` and `size` act on. It changes nothing.
    public func view(numbered number: Int?, kind: SurfaceKind? = nil) -> (number: Int, view: SceneView)? {
        views.removeAll { $0.view == nil }
        let open = views.compactMap(\.view).filter { number != nil || kind == nil || $0.kind == kind }
        guard let view = number.map({ n in open.first { $0.number == n } }) ?? open.min(by: { $0.number < $1.number })
        else { return nil }
        return (view.number, view)
    }

    /// The open view `pick` names, by its number or its kind, or the one with the lowest number when nil, with its
    /// number; nil when there is none. It changes nothing.
    public func view(_ pick: ViewPick?) -> (number: Int, view: SceneView)? {
        switch pick {
        case nil: return view(numbered: nil)
        case .number(let number): return view(numbered: number)
        case .kind(let kind):
            views.removeAll { $0.view == nil }
            guard let view = views.compactMap(\.view).filter({ $0.kind == kind }).min(by: { $0.number < $1.number })
            else { return nil }
            return (view.number, view)
        }
    }

    /// A view went away: the content lets go of what it kept for it.
    func viewClosed(_ number: Int) {
        content.viewClosed(number)
        views.removeAll { $0.view == nil }
        seenMayHaveChanged()
    }

    /// Every open window as it last drew, in the order they were made. Like the remote's `status`, it changes
    /// nothing and draws nothing.
    public func windowStates() -> [AppState.WindowState] {
        views.removeAll { $0.view == nil }
        return views.compactMap { $0.view?.windowState() }
    }

    /// The developer switch is on: `capture(frames:)` may keep frames in the state folder's `frames`.
    public func allowCapture(stateFolder: URL) {
        if frameCapture == nil { frameCapture = FrameCapture(stateFolder: stateFolder) }
    }

    /// The director tick of the newest frame any view made, for the remote's reply to a word. The views share one
    /// scene clock, so the newest is the one a staged view moving now made, not a still or hidden first window's old
    /// frame.
    public var madeTick: Int? {
        views.removeAll { $0.view == nil }
        return views.compactMap { $0.view?.madeTick }.max()
    }

    /// The remote's `frames <n> [<view>]`: the next n frames the view `pick` names shows (the lowest-numbered when
    /// nil), the first drawn at once, kept with a row each. The reply names the folder they go into, or says why they
    /// cannot be taken.
    public func capture(frames count: Int, view pick: ViewPick? = nil) -> String {
        guard let frameCapture else { return "error: frames needs the developer switch" }
        guard let view = view(pick)?.view else {
            switch pick {
            case nil: return "error: there is no window to keep frames of"
            case .number(let number): return "error: there is no view \(number) to keep frames of"
            case .kind(let kind): return "error: there is no \(kind.rawValue) to keep frames of"
            }
        }
        switch frameCapture.begin(count: count, motion: view.motionName, at: Date()) {
        case .failure(let refusal):
            return "error: \(refusal.message)"
        case .success(let folder):
            view.startCapture(frameCapture, count: count)
            return "ok frames \(count) into \(folder.path)"
        }
    }

    /// Ends a running capture, its folder marked stopped with the reason.
    public func endCapture(_ reason: String) {
        guard let frameCapture else { return }
        frameCapture.end(reason)
        views.removeAll { $0.view == nil }
        for box in views { box.view?.captureEnded() }
    }

    /// Seconds since the engine was made.
    public func now() -> TimeInterval {
        CACurrentMediaTime() - origin
    }

    /// The level the scene is drawn at: the remote's, or else the guard's.
    var level: GPUGuard.Level { forcedLevel ?? gpuGuard.level }

    /// The guard's own level, whatever the remote holds the scene at.
    public var guardLevel: GPUGuard.Level { gpuGuard.level }

    /// The last second the guard judged.
    public var lastJudged: GPUGuard.Judged? { gpuGuard.lastJudged }

    /// Shows `content` in every window in place of the scene they show, once it
    /// is prepared; when it cannot be, the scene stays as it was and this throws.
    /// Every view starts over with the new layers, as after a resize, and the
    /// rim is asked again.
    public func replace(content: SceneContent) throws {
        content.tuned(tune)
        try content.prepare(renderer)
        self.content = content
        redrawsWhenChanged(content)
        views.removeAll { $0.view == nil }
        for box in views { box.view?.contentChanged() }
        deliverTextRim()
        onContentChange?()
    }

    /// Called on the main thread once every view has the content `replace` put in: whoever makes views by the
    /// content (the surfaces outside the terminal, which show only a glyph theme) hears it with no view of its own.
    public var onContentChange: (() -> Void)?

    /// Whether any view's scene can be seen now: one in a window that macOS says is visible, of a terminal or of a
    /// place outside it. What only matters while someone looks (the world's fetches) follows it.
    public private(set) var anySceneSeen = false

    /// Told on the main thread when the first view becomes visible and when the last is hidden.
    public var onSeenChange: (() -> Void)?

    /// A view was seen or hidden, opened or closed: `anySceneSeen` follows, and is told when it turns.
    func seenMayHaveChanged() {
        views.removeAll { $0.view == nil }
        let seen = views.contains { $0.view?.isSeen == true }
        guard seen != anySceneSeen else { return }
        anySceneSeen = seen
        onSeenChange?()
    }

    /// A content that draws itself has every window draw again when it says it changed (`whenChanged`), so a still
    /// window shows it at once; a content shown no longer redraws nothing.
    private func redrawsWhenChanged(_ content: SceneContent) {
        (content as? SceneSelfDrawing)?.whenChanged { [weak self, weak content] in
            guard let self, let content, content === self.content else { return }
            self.views.removeAll { $0.view == nil }
            for box in self.views { box.view?.redrawAll() }
        }
    }

    /// A scene of its own for stills of the content's doc at moments of their own (`StillScene`), or nil when the
    /// content has none, as plain ink has not, or it could not be prepared. The content, its date and its views are
    /// not touched; whoever asks holds it while stills are wanted and lets it go after.
    public func stillScene() -> StillScene? {
        guard let doc = content.stillDoc else { return nil }
        return try? StillScene(doc: doc, renderer: renderer)
    }

    /// Every window draws its scene again now, every layer, as after a resize:
    /// for a change the remote made that the layers' revisions would only see
    /// at their next due tick, or that a still image would show only in a minute.
    /// The content is told the world changed, so a paused scene, whose tick and day stand still, draws the remote's
    /// new place, weather, event or motion too: its caches are keyed on the tick and the day, not on every input.
    public func refresh() {
        content.worldChanged()
        views.removeAll { $0.view == nil }
        for box in views { box.view?.redrawAll() }
        deliverTextRim()
    }

    /// One finished command buffer of any view, which the view counts as
    /// the scene's steady cost. The time is read here, on main, when the
    /// completed handler's hop arrives, on the same clock the guard is
    /// ticked with, so no frame lands in a second already closed.
    ///
    /// While the guard's timer is off no view wants motion, and a still
    /// frame recorded then would only wait in the guard until motion
    /// returns, so it is not recorded.
    func record(gpuMs: Double, tick: Int) {
        guard guardTimer != nil else { return }
        gpuGuard.record(gpuMs: gpuMs, tick: tick, at: now())
    }

    /// A view's policy changed: the guard ticks only while some view wants motion.
    func viewChanged() {
        views.removeAll { $0.view == nil }
        let wanted = views.contains { $0.view?.wantsMotion == true }
        if wanted, guardTimer == nil {
            // Seconds that passed while nothing wanted motion close as skipped.
            let t = now()
            gpuGuard.tick(at: t, wantsMotion: false)
            lastGuardTick = t
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tickGuard() }
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            guardTimer = timer
        } else if !wanted, let guardTimer {
            guardTimer.invalidate()
            self.guardTimer = nil
        }
    }

    /// A tick that comes more than 2 s after the last one followed a sleep
    /// or a stalled main thread. The seconds in between close as skipped
    /// first, so that at a still image they do not count as waiting and a
    /// sleep never shortens the wait.
    private func tickGuard() {
        let before = level
        let wanted = views.contains { $0.view?.wantsMotion == true }
        let t = now()
        if let lastGuardTick, t - lastGuardTick > 2 {
            gpuGuard.tick(at: t, wantsMotion: false)
        }
        lastGuardTick = t
        gpuGuard.tick(at: t, wantsMotion: wanted)
        if level != before {
            updateViews()
        }
    }

    private func updateViews() {
        views.removeAll { $0.view == nil }
        for box in views { box.view?.update() }
    }

    /// Once a minute, or every second while the scene has a day of its own.
    private func scheduleRimTimer() {
        let interval: TimeInterval = sceneDate == nil ? 60 : 1
        if let rimTimer, rimTimer.isValid, rimTimer.timeInterval == interval { return }
        rimTimer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.rimTick() }
        timer.tolerance = interval / 12
        RunLoop.main.add(timer, forMode: .common)
        rimTimer = timer
    }

    /// The rim given again when a minute has passed on the wall clock or on the scene's day.
    private func rimTick() {
        if let sceneDate, let lastRim, CACurrentMediaTime() - lastRim.wall < 60,
            abs(sceneDate(Date()).timeIntervalSince(lastRim.day)) < 60
        { return }
        deliverTextRim()
    }

    /// The rim the scene wants given now, as when `onTextRim` is set: for a follower that has just forgotten its
    /// last change.
    public func deliverTextRim() {
        let day = sceneDate?(Date()) ?? Date()
        lastRim = (CACurrentMediaTime(), day)
        onTextRim?(content.textRim(at: day))
    }

    /// Appends one line to the stats file, made if missing.
    func appendStats(_ line: String) {
        guard let statsPath else { return }
        if stats?.path != statsPath {
            try? stats?.handle.close()
            stats = nil
            if !FileManager.default.fileExists(atPath: statsPath) {
                FileManager.default.createFile(atPath: statsPath, contents: nil)
            }
            guard let handle = FileHandle(forWritingAtPath: statsPath) else { return }
            stats = (statsPath, handle)
        }
        guard let handle = stats?.handle else { return }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data((line + "\n").utf8))
    }
}

/// A dip to ink: a layer of the ink fades in over every window's scene, the content is replaced under it, and it
/// fades out once every window that draws has made a frame of the new content. A window that does not draw is
/// covered and uncovered at once and never waited for.
extension SceneEngine: SceneCover {
    public func cover(over seconds: Double, then done: @escaping () -> Void) {
        coverTimer?.invalidate()
        coverTimer = nil
        uncoverWait = nil
        coverPhase = .covered
        let open = openViews()
        for view in open { view.showCover(over: seconds) }
        guard seconds > 0, open.contains(where: \.drawsFrames) else { return done() }
        coverTimer = Self.mainTimer(after: seconds) { [weak self] in
            self?.coverTimer = nil
            done()
        }
    }

    public func uncover(over seconds: Double, then done: @escaping () -> Void) {
        coverTimer?.invalidate()
        coverTimer = nil
        coverPhase = .uncovering
        uncoverWait = (seconds, done)
        // The new scene's first frame is waited for a tenth of a second at most.
        coverTimer = Self.mainTimer(after: 0.1) { [weak self] in self?.fadeOut() }
        uncoverIfDrawn()
    }

    /// A view made a frame: the uncovering goes on, if it waits and every window that draws has one of the new
    /// content. Asked on the next turn of the main run loop, never from inside the frame.
    func viewMadeFrame() {
        guard uncoverWait != nil else { return }
        RunLoop.main.perform(inModes: [.common]) { [weak self] in self?.uncoverIfDrawn() }
    }

    private func uncoverIfDrawn() {
        guard uncoverWait != nil else { return }
        if openViews().allSatisfy({ !$0.drawsFrames || $0.framesSinceContent > 0 }) { fadeOut() }
    }

    /// The ink fades out of every window together, and `done` is called once it is gone.
    private func fadeOut() {
        guard let wait = uncoverWait else { return }
        uncoverWait = nil
        coverTimer?.invalidate()
        coverTimer = nil
        let open = openViews()
        for view in open { view.hideCover(over: wait.seconds) }
        let finish = { [weak self] in
            guard let self else { return wait.done() }
            self.coverTimer = nil
            self.coverPhase = .away
            for view in self.openViews() { view.removeCover() }
            wait.done()
        }
        guard wait.seconds > 0, open.contains(where: { $0.coverLayer != nil }) else { return finish() }
        coverTimer = Self.mainTimer(after: wait.seconds, finish)
    }

    private func openViews() -> [SceneView] {
        views.removeAll { $0.view == nil }
        return views.compactMap(\.view)
    }

    /// A one-shot timer on the main run loop in its common modes, so a fade ends while a menu tracks.
    private static func mainTimer(after seconds: Double, _ block: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: seconds, repeats: false) { _ in block() }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
