import AppKit
import CozyCore
import SceneEngine

/// A panel that never becomes key or main, so it never takes the keys from the window it stands beside.
private final class FollowingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// A still picture of the panel's shadow, stretched along its middle band; it takes the picture for its side and for
/// the light it is shown in again whenever either changes.
private final class ShadowArtView: NSView, NSViewLayerContentScaleDelegate {
    let part: PanelShadowArt.Part
    var left = false { didSet { if left != oldValue { load() } } }

    init(_ part: PanelShadowArt.Part) {
        self.part = part
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.contentsGravity = .resize
        layer?.contentsScale = PanelShadowArt.scale
        layer?.contentsCenter = PanelShadowArt.center
        load()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// The pictures are drawn two pixels a point on every screen; AppKit may set a view's layer to its window's
    /// scale when the window moves to another screen, which would draw them twice their size on a 1x one.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        layer?.contentsScale = PanelShadowArt.scale
    }

    func layer(_ layer: CALayer, shouldInheritContentsScale newScale: CGFloat, from window: NSWindow) -> Bool {
        false
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        load()
    }

    private func load() {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        layer?.contents = PanelShadowArt.image(part, dark: dark, left: left)
    }
}

/// Calls the panel from the display link without the link holding the panel.
private final class LinkTarget: NSObject {
    weak var panel: PanelSurface?
    init(_ panel: PanelSurface) { self.panel = panel }
    @objc func tick(_ link: CADisplayLink) { panel?.tick() }
}

/// The scene in a borderless panel beside another app's window, which it follows by reading the window list. It
/// never touches that window, asks for no permission, never takes the keys or a click, and is never an ordinary
/// window. It hides while it has nothing to stand beside or no room to stand in, and comes back by itself.
final class PanelSurface: NSObject, Surface, NSWindowDelegate {
    let kind = SurfaceKind.panel
    let sceneView: SceneView
    let window: NSWindow
    var isOrdinary: Bool { false }

    private let reader: WindowListReader
    private let aim: PanelAim
    private let sideWidth: Double?
    private let content = NSView()
    /// The panel's own shadow, drawn as macOS draws it: `shade` is a still window behind the panel holding the part
    /// outside it, and `rim` the part inside its edge, over the scene. macOS's own shadow of the panel cost about
    /// 60 ms/s of WindowServer's time beside the moving scene (prov 10); these never change once laid.
    private let shade: NSWindow
    private let shadow = ShadowArtView(.shadow)
    private let rim = ShadowArtView(.rim)
    private var app: NSRunningApplication?
    /// The followed app's process and the frontmost app's, kept from the notifications that change them: each
    /// `NSRunningApplication.processIdentifier` and `frontmostApplication` asks LaunchServices, and asked with every
    /// frame of a drag they made the dragged window and the panel stutter.
    private var pid: pid_t?
    private var frontPID: pid_t?
    /// The window followed, by its system number; nil takes the app's frontmost.
    private var held: Int?
    /// Counts the holds made, so an answer read before a hold is not judged against it.
    private var holds = 0
    private var side: PanelSide?
    private var pace = FollowPace()
    private var link: CADisplayLink?
    private var restTimer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var closed = false

    static let cornerRadius = 12.0

    init(engine: SceneEngine, signals: @escaping () -> SceneSignals, reader: WindowListReader, aim: PanelAim,
         sideWidth: Double?) {
        self.reader = reader
        self.aim = aim
        self.sideWidth = sideWidth
        sceneView = engine.makeView()
        sceneView.kind = .panel
        sceneView.isOutside = true
        sceneView.textRight = nil
        sceneView.signals = signals
        let panel = FollowingPanel(
            contentRect: NSRect(x: 0, y: 0, width: PanelPlacement.narrowest, height: 400),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = false
        panel.hidesOnDeactivate = false
        panel.level = .normal
        // As the probe's: out of the window cycle, and never in a full screen of its own or another's. Under Stage
        // Manager a window of cozydev's own is put in cozydev's group, which stands in the strip while another
        // app is in front: the panel takes no part in Stage Manager's layout, so it can stand beside that app.
        panel.collectionBehavior = [.ignoresCycle, .canJoinAllApplications, .fullScreenNone]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        window = panel
        let shade = FollowingPanel(
            contentRect: panel.frame.insetBy(dx: -PanelShadowArt.margin, dy: -PanelShadowArt.margin),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        shade.isReleasedWhenClosed = false
        shade.hidesOnDeactivate = false
        shade.collectionBehavior = panel.collectionBehavior
        shade.ignoresMouseEvents = true
        shade.isOpaque = false
        shade.backgroundColor = .clear
        shade.hasShadow = false
        shade.contentView = shadow
        self.shade = shade
        super.init()
        // The scene inside a view whose layer rounds the panel's outer corners, the rim over it unclipped, reaching
        // past the panel as the shadow does so the two pictures lie on the same grid.
        let frame = NSView()
        content.wantsLayer = true
        content.layer?.cornerRadius = Self.cornerRadius
        content.layer?.masksToBounds = true
        content.frame = frame.bounds
        content.autoresizingMask = [.width, .height]
        sceneView.frame = content.bounds
        sceneView.autoresizingMask = [.width, .height]
        content.addSubview(sceneView)
        frame.addSubview(content)
        let m = PanelShadowArt.margin
        rim.frame = frame.bounds.insetBy(dx: -m, dy: -m)
        rim.autoresizingMask = [.width, .height]
        frame.addSubview(rim)
        panel.contentView = frame
        // A child below the panel moves with it in the same frame and is ordered and hidden with it.
        panel.addChildWindow(shade, ordered: .below)
        panel.delegate = self

        let workspace = NSWorkspace.shared.notificationCenter
        listen(workspace, NSWorkspace.didLaunchApplicationNotification) { panel, _ in panel.findApp() }
        listen(workspace, NSWorkspace.didTerminateApplicationNotification) { panel, note in
            let gone = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let gone, gone.processIdentifier == panel.pid { panel.findApp() }
        }
        listen(workspace, NSWorkspace.didActivateApplicationNotification) { panel, note in
            panel.frontPID = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            panel.pacing()
        }
        listen(NotificationCenter.default, WindowListReader.quietChanged) { panel, _ in panel.pacing() }
        findApp()
    }

    /// Follows that window of the app from now on, or with nil the app's frontmost.
    func hold(_ number: Int?) {
        held = number
        holds += 1
        read()
    }

    func close() {
        guard !closed else { return }
        closed = true
        for (center, observer) in observers { center.removeObserver(observer) }
        observers = []
        stopLink()
        restTimer?.invalidate()
        restTimer = nil
        sceneView.isWindowVisible = false
        sceneView.follows = nil
        window.delegate = nil
        window.removeChildWindow(shade)
        shade.orderOut(nil)
        shade.close()
        window.orderOut(nil)
        window.close()
        // The view leaves the panel, as a terminal window's does when it closes, so it is freed with the surface.
        sceneView.removeFromSuperview()
        window.contentView = nil
    }

    private func listen(
        _ center: NotificationCenter, _ name: Notification.Name, _ heard: @escaping (PanelSurface, Notification) -> Void
    ) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
            guard let self, !self.closed else { return }
            heard(self, note)
        }
        observers.append((center, observer))
    }

    // MARK: Following

    /// The followed app, found again only when an app starts or quits, never with every frame.
    private func findApp() {
        let found: NSRunningApplication?
        switch aim {
        case .app(let id):
            found = NSRunningApplication.runningApplications(withBundleIdentifier: id).first { !$0.isTerminated }
        case .process(let pid):
            found = NSRunningApplication(processIdentifier: pid).flatMap { $0.isTerminated ? nil : $0 }
        }
        let foundPID = found?.processIdentifier
        if foundPID != pid { pace = FollowPace() }
        app = found
        pid = foundPID
        frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if app == nil { hide() }
        pacing()
        read()
    }

    /// The display link runs only while the window moves; at rest one timer reads every `FollowPace.rest`; nothing
    /// runs while the reader is quiet or the app is not running.
    private func pacing() {
        guard !closed, app != nil, !reader.isQuiet else {
            stopLink()
            restTimer?.invalidate()
            restTimer = nil
            return
        }
        let moving = pace.everyFrame(
            buttonDown: NSEvent.pressedMouseButtons != 0,
            appInFront: frontPID != nil && frontPID == pid,
            at: Date())
        if moving {
            restTimer?.invalidate()
            restTimer = nil
            if link == nil { startLink() }
        } else {
            stopLink()
            if restTimer == nil {
                let timer = Timer(timeInterval: FollowPace.rest, repeats: true) { [weak self] _ in self?.tick() }
                timer.tolerance = FollowPace.rest / 10
                RunLoop.main.add(timer, forMode: .common)
                restTimer = timer
            }
        }
    }

    private func startLink() {
        guard let screen = window.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let made = screen.displayLink(target: LinkTarget(self), selector: #selector(LinkTarget.tick(_:)))
        made.add(to: .main, forMode: .common)
        link = made
    }

    private func stopLink() {
        link?.invalidate()
        link = nil
    }

    /// One beat of the link or the timer: the list is read, and the pace chosen again.
    fileprivate func tick() {
        read()
        pacing()
    }

    private func read() {
        guard !closed, app != nil else { return }
        let asked = held, holdsThen = holds
        reader.read(held: asked) { [weak self] onScreen, open, gaveFrames in
            guard let self else { return }
            // A hold made while the list was read is judged by the next read, which it asks for itself.
            guard self.holds == holdsThen else { return self.read() }
            self.answer(onScreen, asked: asked, open: open, gaveFrames: gaveFrames)
        }
    }

    /// One answer of the list, read for the window `asked` held then.
    private func answer(_ onScreen: [ListedWindow], asked: Int?, open: Set<Int>?, gaveFrames: Bool) {
        guard !closed, let app else { return }
        // A frame that changed sets the link going at once, not at the timer's next beat.
        defer { pacing() }
        guard gaveFrames else { return hide() }
        let screens = NSScreen.screens
        if PanelTarget.missionControlIsOpen(onScreen, screens: screens.map(\.frame)) { return hide() }
        let target = PanelTarget.choose(
            onScreen: onScreen, isOpen: { open?.contains($0) ?? true }, pid: pid ?? app.processIdentifier, held: asked)
        // A held window that is in no list at all is closed: let go of it, so an app left with no window does not
        // cost a read of every window at each beat.
        if let asked, let open, !open.contains(asked) { held = nil }
        guard case .window(let followed) = target else { return hide() }
        held = followed.number
        pace.saw(followed.frame, at: Date())
        if PanelTarget.isInStageManagersStrip(followed, in: onScreen) { return hide() }
        guard let visible = PanelPlacement.screen(
            of: followed.frame, among: screens.map { (frame: $0.frame, visible: $0.visibleFrame) })
        else { return hide() }
        let width = PanelPlacement.width(
            scale: sceneView.glyphScale(forHeight: followed.frame.height) ?? 1, sideBySide: sideWidth)
        guard let placed = PanelPlacement.place(beside: followed.frame, in: visible, width: width, keeping: side)
        else { return hide() }
        if placed.side != side {
            side = placed.side
            // Only the corners away from the window are rounded.
            content.layer?.maskedCorners = placed.side == .right
                ? [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
                : [.layerMinXMinYCorner, .layerMinXMaxYCorner]
            rim.left = placed.side == .left
            shadow.left = placed.side == .left
        }
        // A window dragged moves the panel with every frame: its origin alone, so the scene's grid and drawable are
        // laid out again only when its size changes.
        if window.frame.size != placed.frame.size {
            window.setFrame(placed.frame, display: true)
            shade.setFrame(placed.frame.insetBy(dx: -PanelShadowArt.margin, dy: -PanelShadowArt.margin), display: true)
        } else if window.frame.origin != placed.frame.origin {
            window.setFrameOrigin(placed.frame.origin)
        }
        sceneView.follows = followed.number
        keepBehind(followed, in: onScreen)
        syncVisibility()
    }

    /// Straight in behind the followed window, so it never flashes in front of anything else, and again whenever
    /// the list shows another window between the two or the window has come forward.
    private func keepBehind(_ followed: ListedWindow, in onScreen: [ListedWindow]) {
        if window.isVisible,
           let mine = onScreen.firstIndex(where: { $0.number == window.windowNumber }),
           let theirs = onScreen.firstIndex(where: { $0.number == followed.number }),
           mine == theirs + 1
        {
            return
        }
        window.order(.below, relativeTo: followed.number)
    }

    private func hide() {
        sceneView.follows = nil
        if window.isVisible { window.orderOut(nil) }
        syncVisibility()
    }

    // MARK: Seen

    /// Ordered in, and visible as macOS says.
    private func syncVisibility() {
        sceneView.isWindowVisible = !closed && window.isVisible && window.occlusionState.contains(.visible)
    }

    func windowDidChangeOcclusionState(_ notification: Notification) { syncVisibility() }

    func windowDidChangeScreen(_ notification: Notification) {
        // The link beats with the screen the panel stands on.
        if link != nil {
            stopLink()
            startLink()
        }
    }
}
