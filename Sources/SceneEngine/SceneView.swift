import AppKit
import Metal
import QuartzCore
import CozyCore

/// One window's scene: a `CAMetalLayer` on the 1-pt grid, driven by the
/// display link while it moves, by a one-shot timer while it stands still,
/// and by nothing at all while it is hidden.
///
/// The metal layer's drawable is the base grid, one texel a scene pixel,
/// and the layer is the base grid times `SceneGrid.pointsPerPixel` at the
/// view's top left, so each scene pixel is exactly 1 × 1 pt. The grid rounds
/// the bounds up, so the layer reaches past the right and bottom edge, and
/// the view clips it.
///
/// A frame is drawn only when a layer is due, and only the due layers whose
/// revision changed are redrawn; the rest are stacked again from their
/// textures. When no due layer changed, no command buffer is made at all.
/// The compositor stacks only what shows, over a cache of the layers that
/// stand still (`LayerStack`, `StackPlan`).
///
/// A frame that redraws every layer because they were all invalidated (a
/// change of size or backing scale, of `light`, of the guard's level, or
/// between moving and still) goes into the stats but not to the guard: it
/// is a one-off, not the scene's steady cost, so a live resize or a change
/// to full screen never steps the guard down.
///
/// The alarm (`SceneMotion.alarm`) is the still image with the man's layer
/// moving: the link runs for his layer alone. The layers that follow him (a
/// door he opens, the lantern's beam) are looked at with each of his frames
/// as an on-change layer is, and drawn with a still frame only when their
/// revision changes. Those that only read the lantern (Lighthouse's sea, its glow on
/// the lens) are looked at on the frames the lantern changes, and every other
/// layer as in still, once a minute. The man's director walks him in every
/// frame of the alarm. It has
/// the still look, so going between still and the alarm redraws nothing but
/// what changed.
///
/// The man is not drawn in the scene's layer but in his own small overlay
/// above it (`FigureOverlay`), a pixel a point from his 1× sheets (a Retina
/// screen magnifies each pixel to 2 × 2, Checkpoint A), and his klump in a
/// second one above his. His layer keeps its place in the order and draws
/// nothing; the overlays are drawn in the frame's own buffer whenever a
/// figure's draw changed, or a layer above his whose pixels meet a figure's
/// box. Each overlay covers a padded box around its figure, so his steps and
/// the klump's glide out of his cap move only the sprite inside it. In the alarm his
/// layer is due every tick, so he and his klump move while the rest of the
/// scene is held still. The rare frame that moves or sizes
/// an overlay presents the scene and the overlays in the Core Animation
/// transaction that moves them, so his pixels and his place never show a
/// frame apart, and waits on the main thread until the buffer is scheduled;
/// every other frame presents with the buffer, without waiting.
public final class SceneView: NSView {
    /// The window is on screen: not hidden, minimised, covered or on
    /// another Space. Set by the window controller; until it says so, the
    /// window counts as hidden and nothing is drawn.
    public var isWindowVisible = false {
        didSet { if isWindowVisible != oldValue { update() } }
    }

    /// cozydev is the active app and this is its key window. Set by the
    /// window controller; until it says so, the window counts as behind.
    public var isWindowInFront = false {
        didSet { if isWindowInFront != oldValue { update() } }
    }

    /// The view is a surface outside the terminal, and moves as the saving mode `full` lets it whatever mode
    /// is chosen. Set by the surface's owner; a terminal window's view leaves it false.
    public var isOutside = false {
        didSet { if isOutside != oldValue { update() } }
    }

    /// What carries this view: a terminal window's unless a surface outside the terminal says otherwise. The
    /// remote's `state` tells it.
    public var kind: SurfaceKind = .terminal
    /// The other app's window a panel's view stands beside, by its system number, for the remote's `state`.
    public var follows: Int?

    /// Called on the main thread with the motion this view applies (the
    /// policy's wish, then the guard's) whenever it differs from the last one
    /// reported, and once when the closure is assigned. Things drawn outside
    /// the scene, such as the tab bar's progress bars, follow it.
    public var onMotionChange: ((SceneMotion) -> Void)? {
        didSet {
            reportedMotion = motion
            onMotionChange?(motion)
        }
    }
    private var reportedMotion: SceneMotion?

    /// Where the text ends on the right, in the view's points, or nil when nobody said: the fireflies climb right of
    /// it when there is room, and the rain falls right of it. Set by the window controller; a new value draws every
    /// layer again, since what a layer draws may go by it.
    public var textRight: Double? {
        didSet { if textRight != oldValue { redrawAll() } }
    }

    /// Whether an event of light may move in this window as the user has set things: the motion `MotionPolicy`
    /// gives a visible window with a moving alarm is `.alarm` or `.moving`. It is the user's stillness only (the
    /// motion setting, the pause key, heat, Low Power Mode), never the saving mode's or the window's. Set in
    /// `update()` before `onMotionChange` is called.
    public private(set) var alarmCanMove = false
    /// Whether everyday motion can be counted on to come back to this window's scene (`SceneFrame.everydayCanReturn`,
    /// `MotionPolicy.everydayCanReturn`): it has it, or the window not being in front is all that keeps it from it.
    private var everydayCanReturn = false
    /// Called on the main thread when `alarmCanMove` changes, once `update()` has finished, nested calls included.
    public var onAlarmCanMoveChange: ((Bool) -> Void)?
    private var reportedAlarmCanMove = false
    /// How deep `update()` is, so `onAlarmCanMoveChange` waits for the outermost one to finish.
    private var updating = 0

    /// Whether the content grows with its window, so that the text leaves its strip room in proportion to the height:
    /// a glyph scene, also under `LoadedScene`. Every other content's strip is today's.
    public var contentScales: Bool {
        let content = engine.content
        let inner = (content as? LoadedScene)?.content ?? content
        return (inner as? SceneSelfDrawing)?.scalesWithWindow ?? false
    }

    /// Whether the content reads the numbers the agent layer's stamps give (`SceneSelfDrawing.readsNumbers`): a glyph
    /// scene that follows one or whose conditions ask one, also under `LoadedScene`.
    public var contentReadsNumbers: Bool {
        let content = engine.content
        let inner = (content as? LoadedScene)?.content ?? content
        return (inner as? SceneSelfDrawing)?.readsNumbers ?? false
    }

    /// Whether the content is a glyph theme, also under `LoadedScene`: only such a scene reads what the sum of every
    /// agent gives, and the man's themes read what they read before.
    public var contentIsGlyphs: Bool { engine.contentIsGlyphs }

    /// Called on the main thread when the engine shows another content, so the window can lay its text out again.
    public var onContentChange: (() -> Void)?

    /// Whether the content has a man's layer, whom the fireflies leave from.
    public var hasMan: Bool { engine.content.layers.contains(where: \.isMan) }

    /// The fireflies over the scene and the figures, under the developer view, with their own display link that
    /// runs only while they move.
    let fireflies = FireflyLayer()
    private var flyLink: CADisplayLink?

    /// What the agent in this window's selected tab is doing, asked once a
    /// frame and at each decision. Plan 4 sets it from the hooks; until then
    /// it is empty, or what COZYDEV_SCENE_SIGNALS says. When it changes, the
    /// window calls `signalsChanged()`.
    public var signals: () -> SceneSignals = { SceneSignals() }

    /// The window's signals changed: decide again, since a moving alarm may
    /// move the man while the scene stands still, and in still make a new
    /// still image at once. Every layer is looked at for it and only those
    /// whose revision changed are drawn.
    public func signalsChanged() {
        // Unless every layer moves anyway: in the alarm too, which the change may end.
        if !motion.movesEveryLayer { schedule.invalidateAll() }
        update()
    }

    /// New signals for this view after the ones it was given last: unless they are the same, the scene is asked
    /// again (`signalsChanged()`), except when they differ only in the stamps the numbers are worked out from and the
    /// content reads no number, so a still scene is not looked at for nothing. The owner keeps `next` as what
    /// `signals` gives before it offers it. True when the scene was asked.
    @discardableResult
    public func offer(_ next: SceneSignals, after previous: SceneSignals) -> Bool {
        guard next != previous else { return false }
        let asks = contentReadsNumbers || !next.differsOnlyInNumbers(from: previous)
        if asks { signalsChanged() }
        return asks
    }

    /// The Mac woke from sleep. A run loop timer can fire as late as the
    /// sleep was long, so the alarm's end is timed afresh from now and the
    /// motion decided again: an alarm whose 5 minutes ran out during the
    /// sleep stops at once instead of moving on at 24 Hz.
    public func systemDidWake() {
        alarmTimer?.invalidate()
        alarmTimer = nil
        alarmEndsAt = nil
        update()
    }

    private unowned let engine: SceneEngine
    /// The same engine, for `deinit`: a view may outlive it, and an unowned
    /// reference to a freed engine would stop the process.
    private weak var owner: SceneEngine?
    let number: Int
    let metalLayer = CAMetalLayer()
    private let textures: LayerTextures
    /// Which layers drew something, and the cache of those that stand still.
    private let stack: LayerStack
    private var schedule: FrameSchedule
    /// What each layer was last drawn with, so an unchanged one is skipped.
    private var revisions: LayerRevisions
    private var base = (width: 1, height: 1)
    private var coarse = (width: 1, height: 1)

    private var link: CADisplayLink?
    private var stillTimer: Timer?
    private var stillRedrawAt: TimeInterval?
    /// When the last still frame was drawn, and the timer that holds back
    /// one asked for sooner than 1/24 s after it.
    private var lastStillDraw: TimeInterval?
    private var stillHoldTimer: Timer?
    /// The man's layers, which alone move in the alarm, read from the content at each `update()`.
    private var alarmLayers: Set<Int> = []
    /// What a self-drawing content's `alarmMoves` said when the motion was last decided: a frame after which it
    /// says otherwise decides again.
    private var alarmRead = false
    /// The layers that follow the man, looked at with each of his frames in the alarm.
    private var alarmFollowers: Set<Int> = []
    /// The layers that read the lantern, and what it was at the last alarm frame.
    private var lanternReaders: Set<Int> = []
    private var lanternWatch = LanternWatch()
    /// The layers drawn with a moving frame in the still look, in the alarm: the still image draws them again.
    private var movedInStill: Set<Int> = []
    /// When the alarm's first 5 minutes run out, and the timer that decides again then.
    private var alarmEndsAt: Date?
    private var alarmTimer: Timer?
    /// Every layer was invalidated since the last frame, so the next one
    /// redraws them all and the guard does not count it.
    private var redrawingAll = true
    private var statsTimer: Timer?
    private var stats: SceneStats?
    /// The timed passes the stats line carries (`timesPasses`), counted a second at a time from the same samples as
    /// the developer view's, apart from its meter, which closes on the view's own timer.
    private var statsMeter = HUDMeter(count: 0)
    /// The developer view, while the engine's `hud` is on: its layer over the
    /// scene, what it counts, the per-pass timer (also made while the stats carry the passes) and the timer that shows
    /// it.
    private var hud: HUDOverlay?
    private var meter = HUDMeter(count: 0)
    private var layerTimer: LayerTimer?
    private var hudTimer: Timer?
    /// The caption, while the engine has one, and the timer that writes its seconds once a second.
    private var caption: CaptionOverlay?
    private var captionTimer: Timer?
    /// The ink a theme switch dips the scene into: over the scene, the figures and the fireflies, under the caption
    /// and the developer view. Nil at rest, when it is in no layer tree.
    private(set) var coverLayer: CALayer?
    /// Frames this view has made since the content last changed, which the uncovering waits for.
    private(set) var framesSinceContent = 0
    /// The figures' overlays over the scene's layer, in the order of the draws (the garden's undermost, then the
    /// man's, then his klump's, then one for each small klump on its way; the garden's after the man's while it
    /// is drawn before his feet), and what they were last placed with. An overlay is no figure's own: it shows
    /// the draw at its place in the list, so when the order changes, the overlays that got another draw are
    /// drawn and placed again (`FigureRedraw`). An overlay with no draw is hidden: those of the small klumps are,
    /// whenever none is on its way.
    private(set) var figureOverlays: [FigureOverlay] = []
    private var figureDraws: [FigureDraw] = []
    /// Where each layer above the man's last drew, for whether its next change reaches a figure: a box, nil
    /// for anywhere, or an empty box for nothing.
    private var aboveBoxes: [Int: LayerBox?] = [:]
    /// A figure in view got no drawable in the last frame that drew the figures, so the next one draws them again.
    private var figuresStale = false
    /// Whether a frame is in the air, so that a tick meanwhile draws nothing and asks again when it lands.
    private var gate = FrameGate()
    /// The remote's `frames` in this window while it runs: nil without one, and always without the developer switch.
    private var capturing: ViewCapture?
    /// The scene's seconds and day the layers were last drawn at, and the frame's time, for the frame a capture
    /// draws at once.
    private var drawnAt = (seconds: 0.0, date: Date(timeIntervalSinceReferenceDate: 0), t: 0.0)
    /// The director tick (scene seconds × 24 rounded down) of the last frame made, drawn or not: a word the remote
    /// takes now is first seen by the frame made after it. Nil until a frame is made.
    private(set) var madeTick: Int?

    /// The developer view's layer while it shows.
    var hudLayer: CALayer? { hud?.layer }

    /// The view draws frames: its window is on screen. A view that does not is covered and uncovered at once and is
    /// never waited for.
    var drawsFrames: Bool { isWindowVisible && window != nil }

    /// What the policy wants before the guard, which the engine's guard reads.
    private(set) var wantsMotion = false
    /// Whether the view was in a window macOS says is visible when it last decided its motion.
    private(set) var isSeen = false
    private var motion = SceneMotion.hidden
    /// The `still` and `light` the layers were last drawn with. A change of
    /// either redraws every layer: a still image has its own man and sea,
    /// and the lighter scene drops the clouds.
    private var look: (still: Bool, light: Bool)?

    init(engine: SceneEngine, number: Int) {
        self.engine = engine
        owner = engine
        self.number = number
        textures = LayerTextures(device: engine.renderer.device)
        stack = LayerStack(device: engine.renderer.device)
        schedule = FrameSchedule(cadences: engine.cadences, origin: engine.origin)
        revisions = LayerRevisions(count: engine.content.layers.count)
        super.init(frame: .zero)

        wantsLayer = true
        let host = layer!
        host.masksToBounds = true
        let ink = SceneRenderer.ink
        host.backgroundColor = CGColor(srgbRed: ink.red, green: ink.green, blue: ink.blue, alpha: 1)

        metalLayer.device = engine.renderer.device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.isOpaque = true
        metalLayer.magnificationFilter = .nearest
        metalLayer.framebufferOnly = true
        host.addSublayer(metalLayer)
        addFigureOverlay()
        // Above the man's overlay; the figures' later overlays go in under it, the developer view over it.
        host.insertSublayer(fireflies.layer, above: figureOverlays.last?.layer ?? metalLayer)
        // The still glows behind faint tabs, just under the event's.
        host.insertSublayer(fireflies.faintLayer, below: fireflies.layer)
        layoutGrid()
        syncHUD()
        syncCaption()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        link?.invalidate()
        flyLink?.invalidate()
        stillTimer?.invalidate()
        stillHoldTimer?.invalidate()
        alarmTimer?.invalidate()
        statsTimer?.invalidate()
        hudTimer?.invalidate()
        captionTimer?.invalidate()
        // A capture of this window ends with it; nothing else would tick it again.
        capturing?.capture.end("the window closed")
        captureEnded()
        owner?.viewClosed(number)
    }

    public override var isOpaque: Bool { true }

    // MARK: Size and window

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutGrid()
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        metalLayer.contentsScale = window?.backingScaleFactor ?? 2
        syncDrawableSize()
        invalidateAll()
        update()
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            makeLinks()
            metalLayer.contentsScale = window?.backingScaleFactor ?? 2
            syncDrawableSize()
        } else {
            // The link holds the view; letting it go lets the view go.
            link?.invalidate()
            link = nil
            flyLink?.invalidate()
            flyLink = nil
        }
        update()
    }

    /// The display links made afresh, paused until `update` sets them going. A link made by a view can stop ticking
    /// for good after its screen slept and woke under the same display number, bound to a display that is gone, so
    /// a surface that stands for days asks for new ones whenever it is seen again.
    public func remakeLink() {
        guard window != nil else { return }
        link?.invalidate()
        link = nil
        flyLink?.invalidate()
        flyLink = nil
        makeLinks()
        update()
    }

    private func makeLinks() {
        if link == nil {
            let link = displayLink(target: self, selector: #selector(step(_:)))
            link.isPaused = true
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        if flyLink == nil {
            let link = displayLink(target: self, selector: #selector(flyStep(_:)))
            link.isPaused = true
            link.add(to: .main, forMode: .common)
            flyLink = link
        }
    }

    /// The grids from the bounds, the layer on the base grid at the top left.
    private func layoutGrid() {
        let width = Double(bounds.width), height = Double(bounds.height)
        let newBase = SceneGrid.pixels(width: width, height: height, pointsPerPixel: SceneGrid.pointsPerPixel)
        let newCoarse = SceneGrid.pixels(width: width, height: height, pointsPerPixel: SceneGrid.coarsePointsPerPixel)

        // The top stays put while the bottom edge moves, so the layer's
        // origin follows the height whenever the host layer is not flipped.
        let size = CGSize(width: CGFloat(newBase.width) * SceneGrid.pointsPerPixel,
                          height: CGFloat(newBase.height) * SceneGrid.pointsPerPixel)
        let y = layer?.isGeometryFlipped == true ? 0 : bounds.height - size.height
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer.frame = CGRect(origin: CGPoint(x: 0, y: y), size: size)
        hud?.layer.frame = metalLayer.frame
        // The overlays keep their pixels and their place below the top edge, as the scene's layer does, until the
        // next frame draws both again.
        for overlay in figureOverlays { overlay.keepPlace(viewHeight: bounds.height) }
        fireflies.frame(to: bounds.size, superlayerFlipped: layer?.isGeometryFlipped == true)
        if let coverLayer, let host = layer { coverLayer.frame = host.bounds }
        CATransaction.commit()
        showCaption()

        guard newBase != base || newCoarse != coarse else { return }
        base = newBase
        coarse = newCoarse
        syncDrawableSize()
        invalidateAll()
        update()
    }

    /// The drawable: the base grid, a texel a point, or for a content that draws itself its own pixels a point, at
    /// most the screen's.
    private func syncDrawableSize() {
        var scale: CGFloat = 1
        if let drawing = engine.content as? SceneSelfDrawing {
            let screen = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
            scale = min(CGFloat(drawing.pixelsPerPoint), screen)
        }
        let size = CGSize(
            width: (CGFloat(base.width) * scale).rounded(.up), height: (CGFloat(base.height) * scale).rounded(.up))
        if metalLayer.drawableSize != size { metalLayer.drawableSize = size }
    }

    /// Textures for the grids and the guard's level. Every layer is redrawn
    /// after a change, since a new texture holds undefined bytes and a layer
    /// that changed grids has to be drawn on its new one. Only a moving
    /// scene uses the coarse grid: a still image costs a frame a minute.
    private func syncTextures() {
        let useCoarse = engine.level.coarsens && isMoving
        if textures.resize(
            base: base, coarse: coarse, specs: engine.content.layers, useCoarse: useCoarse,
            drawsItself: engine.content is SceneSelfDrawing)
        {
            invalidateAll()
        }
    }

    /// Every layer is redrawn in the next frame, which the guard leaves out.
    private func invalidateAll() {
        schedule.invalidateAll()
        revisions.forget()
        stack.invalidate()
        movedInStill = []
        aboveBoxes = [:]
        redrawingAll = true
    }

    private var isMoving: Bool { motion.movesEveryLayer }

    /// The layers this window holds revisions for, which are the content's once it has started over for it.
    var layerCount: Int { revisions.count }

    /// The engine shows another content: the schedule, the revisions and the
    /// textures start over for its layers, and every layer is drawn anew.
    func contentChanged() {
        schedule = FrameSchedule(cadences: engine.cadences, origin: engine.origin)
        revisions = LayerRevisions(count: engine.content.layers.count)
        meter = HUDMeter(count: engine.content.layers.count)
        statsMeter = HUDMeter(count: engine.content.layers.count)
        framesSinceContent = 0
        if timesPasses { layerTimer = LayerTimer(device: engine.renderer.device, content: engine.content) }
        // The new scene's lantern is never compared with the old one's: its readers are all looked at once.
        lanternWatch = LanternWatch()
        look = nil
        syncDrawableSize()
        invalidateAll()
        update()
        onContentChange?()
    }

    /// Every layer is drawn again at once.
    func redrawAll() {
        invalidateAll()
        update()
    }

    // MARK: Motion

    /// Decides again what this window's scene does and starts or stops the
    /// link and the timers to match. Called whenever anything it looks at changes.
    func update() {
        updating += 1
        defer {
            updating -= 1
            if updating == 0, alarmCanMove != reportedAlarmCanMove {
                reportedAlarmCanMove = alarmCanMove
                onAlarmCanMoveChange?(alarmCanMove)
            }
        }
        var inputs = engine.system.inputs
        inputs.windowVisible = isWindowVisible && window != nil
        if inputs.windowVisible != isSeen {
            isSeen = inputs.windowVisible
            engine.seenMayHaveChanged()
        }
        inputs.windowInFront = isWindowInFront
        inputs.outside = isOutside
        var could = inputs
        could.windowVisible = true
        could.alarmMoving = true
        switch MotionPolicy.decide(could) {
        case .alarm, .moving: alarmCanMove = true
        case .still, .hidden: alarmCanMove = false
        }
        // The decided motion does not say why a scene stands still, so the policy is asked what it would be with
        // the window in front.
        everydayCanReturn = MotionPolicy.everydayCanReturn(
            inputs, reduceMotion: FireflyLayer.reduceMotion(), forced: engine.forcedMotion, level: engine.level)
        // A content that draws itself moves whole in the alarm, as its one layer.
        alarmLayers = engine.content is SceneSelfDrawing ? Set(engine.content.layers.indices) : engine.manLayers
        alarmFollowers = engine.manFollowers
        lanternReaders = engine.lanternReaders
        let alarmMoving = readAlarm(visible: inputs.windowVisible)
        inputs.alarmMoving = alarmMoving
        var wanted = MotionPolicy.decide(inputs)
        if let forced = engine.forcedMotion, wanted != .hidden { wanted = forced }
        // The alarm's frames go to the guard like any others.
        let wantedMotion: Bool
        switch wanted {
        case .moving, .alarm: wantedMotion = true
        case .hidden, .still: wantedMotion = false
        }
        motion = engine.level.applied(to: wanted, alarmMoving: alarmMoving)
        if onMotionChange != nil, reportedMotion != motion {
            reportedMotion = motion
            onMotionChange?(motion)
        }
        if wantedMotion != wantsMotion {
            wantsMotion = wantedMotion
            engine.viewChanged()
        }

        syncStatsTimer()
        showFigures()
        syncFlies()

        switch motion {
        case .hidden:
            link?.isPaused = true
            cancelStillTimer()
        case .still:
            link?.isPaused = true
            prepareLook(still: true, light: false)
            settleAlarm()
            drawStill()
        case .alarm:
            // The still look, so nothing is redrawn but what moves.
            cancelStillTimer()
            prepareLook(still: true, light: false)
            if let rate = schedule.linkRate(only: alarmLayers), let link {
                let fps = Float(min(rate, engine.rateCap ?? rate))
                let range = CAFrameRateRange(minimum: fps, maximum: fps, preferred: fps)
                if link.preferredFrameRateRange != range { link.preferredFrameRateRange = range }
                link.isPaused = false
            } else {
                // The man's layer is drawn on change only: whatever is due is drawn once, now.
                link?.isPaused = true
                drawDue(at: CACurrentMediaTime(), still: true, light: false, moving: alarmLayers, follows: alarmFollowers)
            }
        case .moving(let light):
            cancelStillTimer()
            prepareLook(still: false, light: light)
            if let rate = schedule.linkRate(), let link {
                let fps = Float(min(rate, engine.rateCap ?? rate))
                let range = CAFrameRateRange(minimum: fps, maximum: fps, preferred: fps)
                if link.preferredFrameRateRange != range { link.preferredFrameRateRange = range }
                link.isPaused = false
                stats?.pace(fps > 0 ? 1 / Double(fps) : nil)
            } else {
                // No layer moves: whatever is due is drawn once, now.
                link?.isPaused = true
                stats?.pace(nil)
                drawDue(at: CACurrentMediaTime(), still: false, light: light)
            }
        }
    }

    private func prepareLook(still: Bool, light: Bool) {
        syncTextures()
        if let look, look.still == still, look.light == light { return }
        look = (still, light)
        invalidateAll()
    }

    /// Whether this window's alarm moves now (`AlarmMotion.read`): the beckon
    /// says so itself, a wait in the selected tab moves for its first
    /// `Director.sweep`, and an alarm's script for as long as its end and what
    /// it let go need, as of the view's last frame. The signals are read as the
    /// frame reads them; the wait is timed on the scene's day, as the remote
    /// sets it, and a beckon and a cue on the wall clock. A timer decides again when `AlarmMotion` says, so nothing is
    /// checked each frame. A hidden window, or a content without a man, has no
    /// alarm to move. A content that draws itself says so itself (`alarmMoves`), from the question in its last
    /// frame; the decision is asked again when the wait's sweep ends, and after a frame in which its answer changed.
    private func readAlarm(visible: Bool) -> Bool {
        guard visible, !alarmLayers.isEmpty else {
            scheduleAlarmEnd(nil, now: Date())
            alarmRead = false
            return false
        }
        let signals = engine.adjustSignals?(self.signals()) ?? self.signals()
        let now = Date()
        if let drawing = engine.content as? SceneSelfDrawing {
            let moving = drawing.alarmMoves(view: number, now: now, day: engine.sceneDate?(now) ?? now)
            let wait = AlarmMotion.read(
                signals: signals, tail: nil, canMove: false, now: now, day: engine.sceneDate?(now) ?? now)
            // The wait's sweep ends when the signals say; should they say nothing, it is asked again in a while.
            scheduleAlarmEnd(moving ? wait.again ?? now.addingTimeInterval(AlarmMotion.tailCheck) : nil, now: now)
            alarmRead = moving
            return moving
        }
        let read = AlarmMotion.read(
            signals: signals, tail: engine.content.alarmTail(view: number), canMove: alarmCanMove, now: now,
            day: engine.sceneDate?(now) ?? now)
        scheduleAlarmEnd(read.again, now: now)
        return read.moving
    }

    private func scheduleAlarmEnd(_ end: Date?, now: Date) {
        guard let end else {
            alarmTimer?.invalidate()
            alarmTimer = nil
            alarmEndsAt = nil
            return
        }
        if end == alarmEndsAt, alarmTimer?.isValid == true { return }
        alarmTimer?.invalidate()
        alarmEndsAt = end
        // A little after the end, so the decision then sees it past.
        let timer = Timer(timeInterval: end.timeIntervalSince(now) + 0.05, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.alarmTimer = nil
            self.alarmEndsAt = nil
            self.update()
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        alarmTimer = timer
    }

    /// Back in still from the alarm: the layers drawn with a moving frame
    /// (the man's) are drawn again with a still one, and every other layer
    /// is looked at once, so what follows him settles with him; only those
    /// whose revision changed are drawn.
    private func settleAlarm() {
        guard !movedInStill.isEmpty else { return }
        let layers = movedInStill.sorted()
        movedInStill = []
        schedule.invalidateAll()
        revisions.forget(layers)
    }

    @objc private func step(_ link: CADisplayLink) {
        switch motion {
        case .moving(let light):
            drawDue(at: link.targetTimestamp, still: false, light: light)
        case .alarm:
            drawDue(at: link.targetTimestamp, still: true, light: false, moving: alarmLayers, follows: alarmFollowers)
        case .hidden, .still:
            return
        }
    }

    // MARK: Fireflies

    /// Shows the beckon's event over the scene unless the view is hidden, as the still glows are: in a still scene
    /// the answer's glow behind the tab still plays, and a cue that went still fades out. The fly link runs while
    /// the layer wants frames, for the flies or for a fade, and the event is not a still one
    /// (`FireflyLayer.linkRuns`).
    private func syncFlies(now: Date = Date()) {
        let signals = engine.adjustSignals?(self.signals()) ?? self.signals()
        let beckon = signals.beckon
        let shows = FireflyLayer.shows(in: motion)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if fireflies.layer.isHidden == shows { fireflies.layer.isHidden = !shows }
        if fireflies.faintLayer.isHidden == shows { fireflies.faintLayer.isHidden = !shows }
        CATransaction.commit()
        fireflies.show(
            cue: beckon?.cue, tab: beckon.map { ($0.x, $0.top) }, hat: engine.content.hatPoint(view: number),
            textRight: textRight, size: bounds.size, now: now)
        let runs = FireflyLayer.linkRuns(
            in: motion, wantsFrames: fireflies.wantsFrames, cueStill: beckon?.cue?.still == true)
        if let flyLink {
            if runs {
                let fps = FireflyLayer.frameRate
                let range = CAFrameRateRange(minimum: fps / 2, maximum: fps, preferred: fps)
                if flyLink.preferredFrameRateRange != range { flyLink.preferredFrameRateRange = range }
            }
            if flyLink.isPaused == runs { flyLink.isPaused = !runs }
        }
    }

    /// Stands a still glow behind each of these faint tabs, in the scene view's points, and puts out the rest
    /// (`FireflyLayer.setFaintGlows`). The window calls it whenever its lights or its tabs' places may have
    /// changed. The glows hide with the scene while it is hidden.
    public func setFaintGlows(_ glows: [FaintGlow]) {
        fireflies.setFaintGlows(glows)
    }

    @objc private func flyStep(_ link: CADisplayLink) {
        syncFlies()
    }

    /// Draws what is due in still, at most once each 1/24 s. In still a
    /// change is drawn at once, and a live resize sends one with every
    /// event; one that comes sooner waits for the rest of the 1/24 s.
    private func drawStill() {
        let now = CACurrentMediaTime()
        let wait = lastStillDraw.map { $0 + 1 / Double(FrameSchedule.ticksPerSecond) - now } ?? 0
        if wait > 0 {
            guard stillHoldTimer == nil else { return }
            let timer = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
                self?.stillHoldTimer = nil
                self?.update()
            }
            RunLoop.main.add(timer, forMode: .common)
            stillHoldTimer = timer
            return
        }
        if drawDue(at: now, still: true, light: false) { lastStillDraw = now }
        scheduleStillRedraw(after: now)
    }

    private func scheduleStillRedraw(after now: TimeInterval) {
        guard let at = schedule.nextStillRedraw(after: now) else {
            cancelStillTimer()
            return
        }
        if at == stillRedrawAt, stillTimer?.isValid == true { return }
        stillTimer?.invalidate()
        stillRedrawAt = at
        let timer = Timer(timeInterval: max(at - now, 0), repeats: false) { [weak self] _ in
            guard let self else { return }
            self.stillTimer = nil
            self.stillRedrawAt = nil
            self.update()
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        stillTimer = timer
    }

    private func cancelStillTimer() {
        stillTimer?.invalidate()
        stillTimer = nil
        stillRedrawAt = nil
        stillHoldTimer?.invalidate()
        stillHoldTimer = nil
    }

    // MARK: Drawing

    /// Draws the layers due at t whose revision changed, if any, into the
    /// next drawable, and says whether it drew. The on-change layers are
    /// looked at with them, and drawn too when theirs changed. Due layers
    /// that did not change count as drawn for the schedule: their textures
    /// are current.
    ///
    /// With `moving`, the alarm: those layers move in the still look, due at
    /// their own cadence and drawn with a moving frame, while every other
    /// layer is drawn with a still frame when its revision changed: those in
    /// `follows` are looked at with each moving frame, those that read the
    /// lantern on a frame it changed, the rest as in still. The frame's
    /// director never stands still then.
    @discardableResult
    private func drawDue(
        at t: TimeInterval, still: Bool, light: Bool, moving: Set<Int>? = nil, follows: Set<Int> = []
    ) -> Bool {
        // A frame still in the air: this tick draws nothing, and leaves nothing used up behind it. Waiting here for
        // a drawable or a command buffer would hold the main thread for as long as the GPU takes.
        // Only a moving tick tells the stats whether the scene rested: a still or alarm tick in a second that ends
        // moving says nothing of the moving layers.
        if !still { stats?.looked(at: engine.now()) }
        if gate.isBusy {
            gate.refuse()
            Self.count(still: still, busy: true, changed: true, in: &stats)
            return false
        }
        var due = schedule.layersToLook(at: t, moving: !still || moving != nil, only: moving, follows: follows)
        guard !due.isEmpty else { return false }

        // One date and one set of signals for every layer of the frame: the
        // content reads the world once.
        let date = engine.sceneDate?(Date()) ?? Date()
        let time = engine.sceneTime?(t - engine.origin) ?? t - engine.origin
        madeTick = Int((time * 24 + 1e-9).rounded(.down))
        let signals = engine.adjustSignals?(self.signals()) ?? self.signals()
        let view = number
        let directorStill = still && moving == nil
        // Everyday motion: the scene moves at its cadences and macOS does not ask for less motion. The man's small
        // moments and glances play only then.
        let everyday = motion.movesEveryLayer && !still && !FireflyLayer.reduceMotion()
        let everydayCanReturn = everydayCanReturn
        let textRight = textRight
        let inStrip = framesInStrip
        // A content that draws itself is coarse at the guard's coarse level, where it draws every second tick, and
        // in the alarm it moves in light, which keeps its pace and drops what light mode drops (a glyph scene's
        // particles).
        let drawsItself = engine.content is SceneSelfDrawing
        let selfCoarse = drawsItself && engine.level.coarsens
        let frame = { [textures, base] (layer: Int) -> SceneFrame in
            // A content that draws itself has no layer textures: its frame is the base grid, the view in points.
            let size = layer < textures.count
                ? (width: textures.texture(layer).width, height: textures.texture(layer).height) : base
            let movesInAlarm = moving?.contains(layer) == true
            // The director goes by the frame, whichever layer asks first: in the alarm he walks while the rest
            // is drawn still.
            return SceneFrame(width: size.width, height: size.height, time: time, date: date,
                              still: still && !movesInAlarm, light: light || (drawsItself && movesInAlarm),
                              view: view, signals: signals,
                              coarse: selfCoarse || (layer < textures.count && textures.isCoarse(layer)),
                              directorStill: directorStill,
                              everyday: everyday, textRight: textRight, everydayCanReturn: everydayCanReturn,
                              inStrip: inStrip)
        }
        var marks = due.map { engine.content.revision(layer: $0, frame: frame($0)) }
        if moving != nil {
            // In the alarm the layers that read the lantern are looked at on the tick it changed, asked after the
            // layers above, which updated the director for this frame.
            let readers = lanternWatch.readers(lanternReaders, lantern: engine.content.lantern(view: number))
                .filter { !due.contains($0) }
            if !readers.isEmpty {
                let looked = (Array(zip(due, marks))
                    + readers.map { ($0, engine.content.revision(layer: $0, frame: frame($0))) })
                    .sorted { $0.0 < $1.0 }
                due = looked.map(\.0)
                marks = looked.map(\.1)
            }
        }
        let changed = revisions.toDraw(due: due, revisions: marks)
        let figures = figuresToDraw(due: due, changed: changed, frame: frame)
        // A tick whose due layers all stood rested by choice; one with anything to draw changed, whether or not a
        // drawable or a command buffer comes below.
        Self.count(still: still, busy: false, changed: !changed.isEmpty || figures != nil, in: &stats)
        guard !changed.isEmpty || figures != nil else {
            schedule.didDraw(due, at: t)
            return false
        }
        // The guard counts neither a redraw of every layer nor a frame that
        // finishes after the guard's level changed: the next second it
        // counts holds only frames drawn at the new level.
        let counted = !redrawingAll
        let level = engine.level
        let tick = schedule.tick(at: t)
        // The timer is made only while the developer view shows or the stats carry the passes.
        let timing = layerTimer?.begin()

        // A frame in which only the man moved draws his overlay alone.
        let drawable: CAMetalDrawable?
        let buffer: MTLCommandBuffer
        // Should no drawable come, the figures are drawn again with the next frame.
        if figures != nil { figuresStale = true }
        if changed.isEmpty {
            guard let made = engine.renderer.queue.makeCommandBuffer() else { return false }
            made.label = "figures"
            buffer = made
            drawable = nil
        } else {
            guard let next = metalLayer.nextDrawable() else { return false }
            buffer = engine.renderer.encodeFrame(
                content: engine.content, textures: textures, due: changed, frame: frame, target: next.texture,
                stack: stack, tick: tick, timing: timing)
            drawable = next
        }
        let overlays = figures.map {
            encodeFigures($0.draws, man: $0.man, only: $0.only, placements: $0.placements, into: buffer)
        } ?? []
        if hud != nil { meter.drew(changed) }

        // Metal calls the handler whether the buffer completes or fails; a view freed meanwhile is not touched,
        // and its gate goes with it.
        gate.began()
        buffer.addCompletedHandler { [weak self] buffer in
            guard buffer.status == .completed else {
                // The layers may hold anything now: they are drawn again at the next tick.
                DispatchQueue.main.async { self?.frameFailed(changed) }
                return
            }
            let gpuMs = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
            DispatchQueue.main.async {
                self?.frameFinished(gpuMs: gpuMs, tick: tick, counted: counted, level: level, timing: timing)
            }
        }
        if stats != nil, let shown = drawable ?? overlays.compactMap({ $0 }).first {
            shown.addPresentedHandler { [weak self] drawable in
                let presentedTime = drawable.presentedTime
                DispatchQueue.main.async { self?.stats?.presented(at: presentedTime) }
            }
        }
        if let capturing {
            // A captured frame: its drawables are blitted into copies in the same buffer, before it is presented.
            let row = CapturedFrame(
                index: 0, seconds: time, tick: Int((time * 24).rounded()), day: date, motion: Self.name(motion),
                looked: due, redrawn: changed, scene: nil, figures: [], width: base.width, height: base.height,
                presented: nil, note: nil)
            let shot = capturing.shoot(row, scene: drawable, overlays: overlays, into: buffer)
            present(buffer, drawable: drawable, overlays: overlays, figures: figures)
            shot?.place(figureOverlays)
        } else {
            present(buffer, drawable: drawable, overlays: overlays, figures: figures)
        }
        drawnAt = (time, date, t)

        let byLayer = Dictionary(zip(due, marks), uniquingKeysWith: { first, _ in first })
        revisions.didDraw(changed, revisions: changed.map { byLayer[$0] ?? nil })
        schedule.didDraw(due, at: t)
        if let moving {
            movedInStill.formUnion(changed.filter(moving.contains))
            if let man = figures?.man, moving.contains(man) { movedInStill.insert(man) }
        }
        redrawingAll = false
        // A content that draws itself reads the question from its frames: when this one changed what it says of the
        // alarm (a question came in a still scene), the motion is decided again.
        if let drawing = engine.content as? SceneSelfDrawing, drawing.alarmMoves(view: view, now: Date(), day: date) != alarmRead {
            DispatchQueue.main.async { [weak self] in self?.update() }
        }
        return true
    }

    /// Presents a frame's drawables and commits its buffer, with the transaction that places the overlays when
    /// `figures` moves one, else with the buffer.
    private func present(_ buffer: MTLCommandBuffer, drawable: CAMetalDrawable?, overlays: [CAMetalDrawable?], figures: Figures?) {
        // A frame that moves or sizes an overlay (a new placement: he left his padded box, jumped, appeared or went,
        // or the view changed) presents everything with the transaction (`presentsWithTransaction`), so the scene,
        // the overlays' pixels and their frames show in the same frame: the buffer is committed, waited on until it
        // is scheduled, and every drawable drawn presented in the transaction that places the overlays. Every other
        // frame, his steps inside his box among them, presents with the buffer and never waits on the main thread.
        // An overlay not drawn again has no drawable and keeps its pixels either way.
        let layers = [metalLayer] + figureOverlays.map(\.layer)
        if let figures, figures.moves {
            for layer in layers where !layer.presentsWithTransaction { layer.presentsWithTransaction = true }
            buffer.commit()
            buffer.waitUntilScheduled()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            place(figures.placements, drawn: overlays, only: figures.only)
            drawable?.present()
            for overlay in overlays { overlay?.present() }
            CATransaction.commit()
        } else {
            for layer in layers where layer.presentsWithTransaction { layer.presentsWithTransaction = false }
            if let drawable { buffer.present(drawable) }
            for overlay in overlays { if let overlay { buffer.present(overlay) } }
            if let figures { figuresStale = figures.only.contains { $0 >= overlays.count || overlays[$0] == nil } }
            buffer.commit()
        }
        framesSinceContent += 1
        engine.viewMadeFrame()
    }

    // MARK: Capture

    /// The window's motion as the app's `state` names it.
    var motionName: String { Self.name(motion) }

    /// Begins the remote's `frames` in this window: every layer lets its drawables be read, and the first frame is
    /// drawn at once, the rest being the frames shown next. While every layer waits to be drawn again (a change of
    /// motion, look or size just came), the layers' textures are not what the window is about to show, so the
    /// first frame is instead the next one shown, that full redraw, and its row says so.
    func startCapture(_ capture: FrameCapture, count: Int) {
        captureEnded()
        let shooting = ViewCapture(capture: capture, count: count, device: engine.renderer.device) { [weak self] in
            self?.captureEnded()
        }
        capturing = shooting
        setFramebufferOnly(false)
        if redrawingAll {
            shooting.firstNote = CapturedFrame.drawnNext
        } else {
            drawAtOnce()
        }
    }

    /// The capture is over, or was ended: every layer goes back to drawables only the screen reads.
    func captureEnded() {
        guard let capturing else { return }
        capturing.stop()
        self.capturing = nil
        setFramebufferOnly(true)
    }

    private func setFramebufferOnly(_ only: Bool) {
        for layer in [metalLayer] + figureOverlays.map(\.layer) where layer.framebufferOnly != only {
            layer.framebufferOnly = only
        }
    }

    /// The frame a content that draws itself is drawn again with at once, at the seconds and the day last drawn.
    func frameDrawnAgain(seconds: TimeInterval, date: Date) -> SceneFrame {
        SceneFrame(
            width: base.width, height: base.height, time: seconds, date: date, still: !isMoving, light: false,
            view: number, signals: engine.adjustSignals?(signals()) ?? signals(), textRight: textRight,
            inStrip: framesInStrip)
    }

    /// Whether the view's frames are a strip's: a terminal window's and the panel's, by what carries the view and not
    /// by its text, which a terminal's view lacks until its first layout.
    var framesInStrip: Bool { kind == .terminal || kind == .panel }

    /// The capture's first frame, drawn at once since nothing may be due for a minute: the scene stacked again from
    /// the layers' textures with no layer drawn and the stack's cache as it is, and every figure in view drawn
    /// again, at the seconds the layers were last drawn at.
    private func drawAtOnce() {
        guard let capturing, motion != .hidden, let next = metalLayer.nextDrawable() else { return }
        let drawn = drawnAt
        // No layer is drawn, so no layer's frame is asked for; a content that draws itself has no layers' textures to
        // stack again, and draws its frame again at the seconds and the day last drawn.
        var frame: (Int) -> SceneFrame = { _ in preconditionFailure("the frame drawn at once draws no layer") }
        if engine.content is SceneSelfDrawing {
            let again = frameDrawnAgain(seconds: drawn.seconds, date: drawn.date)
            frame = { _ in again }
        }
        let buffer = engine.renderer.encodeFrame(
            content: engine.content, textures: textures, due: [], frame: frame, target: next.texture, stack: stack,
            tick: schedule.tick(at: drawn.t))
        let stale = figuresStale
        figuresStale = true
        let figures = figuresToDraw(due: [], changed: [], frame: frame)
        if figures == nil { figuresStale = stale }
        let overlays = figures.map {
            encodeFigures($0.draws, man: $0.man, only: $0.only, placements: $0.placements, into: buffer)
        } ?? []
        let row = CapturedFrame(
            index: 0, seconds: drawn.seconds, tick: Int((drawn.seconds * 24).rounded()), day: drawn.date,
            motion: Self.name(motion), looked: [], redrawn: [], scene: nil, figures: [], width: base.width,
            height: base.height, presented: nil, note: CapturedFrame.drawnAtOnce)
        let shot = capturing.shoot(row, scene: next, overlays: overlays, into: buffer)
        present(buffer, drawable: next, overlays: overlays, figures: figures)
        shot?.place(figureOverlays)
    }

    // MARK: Figures

    private func addFigureOverlay() {
        let overlay: FigureOverlay
        do {
            overlay = try FigureOverlay(renderer: engine.renderer)
        } catch {
            fatalError("SceneEngine: no figure overlay: \(error)")
        }
        // An overlay added while a capture runs is read like the rest.
        if capturing != nil { overlay.layer.framebufferOnly = false }
        // Over the scene and the overlays before it, under the developer view.
        layer?.insertSublayer(overlay.layer, above: figureOverlays.last?.layer ?? metalLayer)
        figureOverlays.append(overlay)
    }

    /// What `figuresToDraw` gives a frame that draws or places a figure.
    private typealias Figures = (
        draws: [FigureDraw], man: Int, only: [Int], placements: [FigureOverlay.Placement?], moves: Bool
    )

    /// The figures this frame: the man's draws, asked when his layer is due, where each overlay stands, which
    /// overlays are drawn again (`FigureRedraw.indices`), and whether any overlay moves, sizes or hides. Nil when
    /// every overlay stays as it is. A content without a man has none, and its overlays are hidden.
    ///
    /// `figureDraws` is what each overlay in view last drew: an overlay is drawn again whenever its draw differs
    /// from it, so whether a changed layer above the man met the box an overlay was drawn with is asked of it.
    private func figuresToDraw(due: [Int], changed: [Int], frame: (Int) -> SceneFrame) -> Figures? {
        let content = engine.content
        guard let man = content.layers.firstIndex(where: \.isMan) else {
            guard !figureDraws.isEmpty else { return nil }
            figureDraws = []
            place([], drawn: [], only: [])
            return nil
        }
        let draws = due.contains(man)
            ? content.figureDraws(frame: frame(man)) : figureDraws
        // The figures a changed layer above the man meets now, or met where they were drawn.
        var hits = Set<Int>()
        for layer in changed where layer > man {
            let layerFrame = frame(layer)
            let box: LayerBox? = content.drawsNothing(layer: layer, frame: layerFrame)
                ? LayerBox(x0: 0, y0: 0, x1: 0, y1: 0) : content.box(layer: layer, frame: layerFrame)
            for i in draws.indices where !hits.contains(i) {
                let before = i < figureDraws.count ? aboveBoxes[layer].map { Self.meets($0, [figureDraws[i]]) } : nil
                if Self.meets(box, [draws[i]]) || before == true { hits.insert(i) }
            }
            aboveBoxes[layer] = box
        }
        // One placement for every overlay and every draw: an overlay without a draw is hidden.
        let count = max(figureOverlays.count, draws.count)
        let placed = (0..<count).map { $0 < figureOverlays.count ? figureOverlays[$0].placement : nil }
        let placements = (0..<count).map { i in
            FigureOverlay.placement(
                for: i < draws.count ? draws[i] : nil, keeping: placed[i], viewSize: bounds.size,
                backingScale: figureBackingScale)
        }
        let only = FigureRedraw.indices(
            draws: draws, drawn: figureDraws, placements: placements, placed: placed,
            all: Self.redrawsEveryFigure(stale: figuresStale, manChanged: changed.contains(man)), hit: hits.contains)
        let moves = placements != placed
        return only.isEmpty && !moves ? nil : (draws, man, only, placements, moves)
    }

    /// Whether every figure in view is drawn again: after a figure was left undrawn or a frame failed, and when the
    /// man's layer was redrawn, as it is after every layer was invalidated (a resize, a new grid or scale).
    static func redrawsEveryFigure(stale: Bool, manChanged: Bool) -> Bool {
        stale || manChanged
    }

    /// The scale the figure overlays are drawn at: a pixel a point, as their sheets are, on every screen, the layer
    /// showing each pixel as a block of the screen's, 2 × 2 on a Retina one (Checkpoint A).
    private let figureBackingScale: CGFloat = 1

    /// Draws the figures in `only` into their overlays' next drawables in `buffer`, and returns each draw's drawable
    /// for the frame to present, nil for every overlay that keeps its pixels; the overlays are placed when they are
    /// presented.
    private func encodeFigures(
        _ draws: [FigureDraw], man: Int, only: [Int], placements: [FigureOverlay.Placement?],
        into buffer: MTLCommandBuffer
    ) -> [CAMetalDrawable?] {
        figureDraws = draws
        while figureOverlays.count < draws.count { addFigureOverlay() }
        return engine.renderer.encodeFigures(
            draws, overlays: figureOverlays, placements: placements, only: only, textures: textures,
            aboveMan: Array(man + 1..<textures.count), into: buffer)
    }

    /// Whether a layer's box, nil for the whole layer, meets any figure's sprite.
    private static func meets(_ box: LayerBox?, _ draws: [FigureDraw]) -> Bool {
        guard let box else { return !draws.isEmpty }
        guard box.x1 > box.x0, box.y1 > box.y0 else { return false }
        return draws.contains { draw in
            let rect = draw.spriteRect
            return box.x0 < rect.x + rect.width && rect.x < box.x1 && box.y0 < rect.y + rect.height && rect.y < box.y1
        }
    }

    /// Puts each overlay at its placement, or hides it for nil, in one transaction with actions off. An overlay in
    /// `only` placed in view whose drawable did not come stays where its pixels were drawn, and is drawn again with
    /// the next frame; one not in `only` keeps its pixels and its placement, which did not change.
    private func place(_ placements: [FigureOverlay.Placement?], drawn: [CAMetalDrawable?], only: [Int]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        figuresStale = false
        for (i, overlay) in figureOverlays.enumerated() {
            let placed = i < placements.count ? placements[i] : nil
            if placed != nil, only.contains(i), i >= drawn.count || drawn[i] == nil {
                figuresStale = true
                continue
            }
            overlay.place(placed, viewHeight: bounds.height)
        }
        showFigures()
        CATransaction.commit()
    }

    /// Hides every overlay while the view is hidden, and shows the placed ones otherwise.
    private func showFigures() {
        let hidden = motion == .hidden
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for overlay in figureOverlays where overlay.layer.isHidden != (hidden || !overlay.isPlaced) {
            overlay.layer.isHidden = hidden || !overlay.isPlaced
        }
        CATransaction.commit()
    }

    /// The frame in the air finished: a tick turned away meanwhile is asked for again.
    private func frameLanded() {
        if gate.landed() { update() }
    }

    private func frameFailed(_ layers: [Int]) {
        // The gate opens before the layers are forgotten, and the update below asks again either way, so the
        // frame drawn next redraws them.
        _ = gate.landed()
        figuresStale = true
        revisions.forget(layers)
        schedule.invalidate(layers)
        // The cache may have been rebuilt in the buffer that failed. A frame encoded before this ran may already have
        // stacked from the half-written cache or layers, as it always could from the layers: it shows for one frame.
        stack.dropCache()
        update()
    }

    private func frameFinished(
        gpuMs: Double, tick: Int, counted: Bool, level: GPUGuard.Level, timing: LayerTimer.Frame?
    ) {
        if counted, level == engine.level { engine.record(gpuMs: gpuMs, tick: tick) }
        if engine.awaitsFirstFrame { engine.firstFrameFinished() }
        stats?.frame(gpuMs: gpuMs)
        if let timing, let layerTimer {
            let passes = layerTimer.finish(timing)
            if hud != nil { meter.timed(passes) }
            if stats != nil, statsCarryPasses { statsMeter.timed(passes) }
        }
        // Last, so that a tick asked for again here is drawn after this frame is counted, at the level it set.
        frameLanded()
    }

    // MARK: Developer view

    /// Shows or hides the developer view as the engine's `hud` says. While it
    /// shows, the frames carry each pass's timestamps, and once a second the
    /// view is laid out from the compositor's plan and what the meter counted.
    func syncHUD() {
        if engine.hud, hud == nil {
            let overlay = HUDOverlay()
            overlay.layer.frame = metalLayer.frame
            layer?.addSublayer(overlay.layer)
            hud = overlay
            meter = HUDMeter(count: engine.content.layers.count)
            layerTimer = LayerTimer(device: engine.renderer.device, content: engine.content)
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.showHUD() }
            timer.tolerance = 0.05
            RunLoop.main.add(timer, forMode: .common)
            hudTimer = timer
            showHUD()
        } else if !engine.hud, let overlay = hud {
            overlay.layer.removeFromSuperlayer()
            hud = nil
            hudTimer?.invalidate()
            hudTimer = nil
            if !timesPasses { layerTimer = nil }
        }
    }

    /// The view's lines and boxes for the second just ended.
    private func showHUD() {
        guard let hud else { return }
        meter.close()
        let rows = SceneHUD.rows(
            specs: engine.content.layers, stack: stack, textures: textures, meter: meter, target: base)
        let held = engine.forcedLevel != nil && engine.forcedLevel != engine.guardLevel ? engine.guardLevel : nil
        let lines = SceneHUD.lines(
            rows: rows, compose: meter.compose, gather: meter.gather, tone: meter.tone, toneGather: meter.toneGather,
            guardLine: SceneHUD.GuardLine(
                level: engine.level, guardsOwn: held, judged: engine.lastJudged, motion: motion))
        hud.show(
            rows: rows, lines: lines, frame: metalLayer.frame, scale: window?.backingScaleFactor ?? 2,
            points: SceneGrid.pointsPerPixel, flipped: layer?.isGeometryFlipped == true)
    }

    // MARK: Cover

    /// Lays the ink over the scene, faded in over `seconds` when the view draws, at once otherwise. Its opacity is
    /// one explicit animation; nothing of the scene is drawn for it.
    func showCover(over seconds: Double) {
        guard let host = layer else { return }
        let cover: CALayer
        if let coverLayer {
            cover = coverLayer
        } else {
            cover = CALayer()
            cover.actions = ["opacity": NSNull(), "bounds": NSNull(), "position": NSNull()]
            let ink = SceneRenderer.ink
            cover.backgroundColor = CGColor(srgbRed: ink.red, green: ink.green, blue: ink.blue, alpha: 1)
            cover.opacity = 0
            cover.frame = host.bounds
            // Over the fireflies and the faint glows, which lie over the figures; under the caption and the
            // developer view.
            host.insertSublayer(cover, above: fireflies.layer)
            coverLayer = cover
        }
        fadeCover(cover, to: 1, over: seconds)
    }

    /// Fades the ink out over `seconds` when the view draws; a view that does not loses it at once.
    func hideCover(over seconds: Double) {
        guard let coverLayer else { return }
        if seconds > 0, drawsFrames {
            fadeCover(coverLayer, to: 0, over: seconds)
        } else {
            removeCover()
        }
    }

    /// Takes the ink out of the layer tree.
    func removeCover() {
        coverLayer?.removeAllAnimations()
        coverLayer?.removeFromSuperlayer()
        coverLayer = nil
    }

    private func fadeCover(_ cover: CALayer, to opacity: Float, over seconds: Double) {
        let from = cover.presentation()?.opacity ?? cover.opacity
        cover.removeAnimation(forKey: "fade")
        cover.opacity = opacity
        guard seconds > 0, drawsFrames, from != opacity else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.toValue = opacity
        fade.duration = seconds
        cover.add(fade, forKey: "fade")
    }

    // MARK: Caption

    /// Shows or hides the caption as the engine's `caption` says. Nothing of it exists without one: no layer and no
    /// timer.
    func syncCaption() {
        if engine.caption != nil {
            if caption == nil {
                let overlay = CaptionOverlay()
                // Above the fireflies and a switch's ink, under the developer view, which stands over everything.
                layer?.insertSublayer(overlay.layer, above: coverLayer ?? fireflies.layer)
                caption = overlay
                let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.showCaption() }
                timer.tolerance = 0.1
                RunLoop.main.add(timer, forMode: .common)
                captionTimer = timer
            }
            showCaption()
        } else if let overlay = caption {
            overlay.layer.removeFromSuperlayer()
            caption = nil
            captionTimer?.invalidate()
            captionTimer = nil
        }
    }

    /// The caption written again with the scene's seconds now.
    private func showCaption() {
        guard let caption, let text = engine.caption else { return }
        let seconds = engine.sceneTime?(engine.now()) ?? engine.now()
        caption.show(
            text, seconds: seconds, size: bounds.size, flipped: layer?.isGeometryFlipped == true,
            scale: window?.backingScaleFactor ?? 2)
    }

    /// What the caption says, nil while there is none.
    var captionText: String? { caption?.text }

    /// The scale a glyph theme is drawn at in a view `height` points high and wide enough not to bind, on this
    /// view's screen; nil for a scene that is no glyph theme.
    public func glyphScale(forHeight height: Double) -> Double? {
        let content = engine.content
        let inner = (content as? LoadedScene)?.content ?? content
        let screen = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        if let forms = inner as? GlyphFormScenes {
            return forms.scale(forHeight: height, pixelsPerPoint: min(forms.pixelsPerPoint, Double(screen)))
        }
        guard let glyphs = inner as? GlyphScene else { return nil }
        return glyphs.scale(forHeight: height, pixelsPerPoint: min(glyphs.pixelsPerPoint, Double(screen)))
    }

    // MARK: State

    /// The window as the app's `state` tells it: what carries it and its window's number, its number, its base grid, its text's right edge, its motion, and
    /// its scene as of its last frame when the content is a doc's (or one under `LoadedScene`), or a glyph scene's
    /// state when it is one.
    func windowState() -> AppState.WindowState {
        let content = engine.content
        let inner = (content as? LoadedScene)?.content ?? content
        return AppState.WindowState(
            number: number, width: base.width, height: base.height, textRight: textRight, motion: Self.name(motion),
            scene: (inner as? DocScene)?.state(view: number),
            glyphs: ((inner as? GlyphScene) ?? (inner as? GlyphFormScenes)?.scene(view: number))?.state(view: number),
            kind: kind.rawValue, window: window?.windowNumber, follows: follows)
    }

    // MARK: Stats

    /// One line a second while the window is not hidden, from a fresh
    /// `SceneStats` each time the timer starts.
    private func syncStatsTimer() {
        let wanted = engine.statsPath != nil && motion != .hidden
        if wanted, statsTimer == nil {
            stats = SceneStats(window: number)
            statsMeter = HUDMeter(count: engine.content.layers.count)
            if timesPasses, layerTimer == nil { layerTimer = LayerTimer(device: engine.renderer.device, content: engine.content) }
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.writeStats() }
            timer.tolerance = 0.05
            RunLoop.main.add(timer, forMode: .common)
            statsTimer = timer
        } else if !wanted, let statsTimer {
            statsTimer.invalidate()
            self.statsTimer = nil
            stats = nil
            if !timesPasses { layerTimer = nil }
        }
    }

    private func writeStats() {
        guard var stats else { return }
        if statsCarryPasses { writePasses(into: &stats) }
        let line = stats.close(at: engine.now(), motion: Self.name(motion), level: Self.name(engine.level))
        self.stats = stats
        engine.appendStats(line)
    }

    /// What a tick that reached `drawDue` tells the stats, so a second is told as resting only when proven: one turned
    /// away while a frame was in the air never looked at its revisions and counts as changed, one that looked at its
    /// due layers counts as rested when their revisions all stood and as changed otherwise. It only counts: what and
    /// when the view draws does not hang on it.
    static func count(still: Bool, busy: Bool, changed: Bool, in stats: inout SceneStats?) {
        guard !still else { return }
        if busy || changed { stats?.changed() } else { stats?.rested() }
    }

    /// Whether the stats line carries the timed passes: with the developer view or `passStats`, never with the
    /// stats alone, so a cost run's line and frames are as they were before the passes were timed.
    static func statsCarryPasses(hud: Bool, passStats: Bool) -> Bool { hud || passStats }

    /// Whether the view's frames carry the per-pass timer: for the developer view, or for stats that carry the passes.
    static func timesPasses(hud: Bool, stats: Bool, passStats: Bool) -> Bool {
        hud || (stats && statsCarryPasses(hud: hud, passStats: passStats))
    }

    private var statsCarryPasses: Bool { Self.statsCarryPasses(hud: hud != nil, passStats: engine.passStats) }
    private var timesPasses: Bool {
        Self.timesPasses(hud: hud != nil, stats: stats != nil, passStats: engine.passStats)
    }

    /// The second's timed passes into the stats line.
    private func writePasses(into stats: inout SceneStats) {
        statsMeter.close()
        func pass(_ key: String, _ counted: HUDMeter.Layer) -> SceneStats.Pass {
            SceneStats.Pass(key: key, ms: counted.msPerDraw, count: counted.timed)
        }
        stats.timed([
            pass("compose", statsMeter.compose), pass("gather", statsMeter.gather), pass("tone", statsMeter.tone),
            pass("tone_gather", statsMeter.toneGather),
        ])
    }

    /// The motion's name in the stats and the app's `state`.
    static func name(_ motion: SceneMotion) -> String {
        switch motion {
        case .hidden: return "hidden"
        case .still: return "still"
        case .moving(light: false): return "moving"
        case .moving(light: true): return "moving-light"
        case .alarm: return "alarm"
        }
    }

    private static func name(_ level: GPUGuard.Level) -> String {
        switch level {
        case .full: return "full"
        case .coarse: return "coarse"
        case .still: return "still"
        }
    }
}
