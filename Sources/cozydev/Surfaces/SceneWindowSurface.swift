import AppKit
import CozyCore
import SceneEngine

/// One window that carries a scene with no terminal.
protocol Surface: AnyObject {
    var kind: SurfaceKind { get }
    var sceneView: SceneView { get }
    var window: NSWindow { get }
    /// Whether macOS counts it as an ordinary window: the Dock icon and the remote's `size` follow it.
    var isOrdinary: Bool { get }
    func close()
}

/// The scene in an ordinary window of its own: titled, closable, miniaturizable and resizable, its whole content the
/// scene under a title bar that draws nothing. It is seen by the rule a terminal window is seen by, and never counts
/// as in front, so it moves as a surface does whether or not it has the keys.
final class SceneWindowSurface: NSObject, Surface, NSWindowDelegate {
    let kind = SurfaceKind.window
    let sceneView: SceneView
    let window: NSWindow
    var isOrdinary: Bool { true }

    /// The window was closed by its own button, not by the host.
    var onClosedByHand: (() -> Void)?
    /// The window was left in this frame by hand, once a move or a resize ended.
    var onFrameLeft: ((CGRect) -> Void)?

    /// The least the scene's window may be made by hand.
    static let leastSize = NSSize(width: 200, height: 150)
    /// How long a window must stand still after a move before its frame counts as left there.
    static let moveSettles: TimeInterval = 0.5

    /// The frame last laid or written, so a move that ends where it began writes nothing.
    private var lastFrame: CGRect?
    /// A place waiting for the window to leave full screen, worked out then: inside full screen the screen's visible
    /// area has no Dock and no menu bar.
    private var pendingFrame: (() -> CGRect?)?
    /// The window is going into or out of full screen, or is in it: its frames then are macOS's, not the person's.
    private var inFullScreen = false
    private var closing = false
    private var moveTimer: Timer?

    init(engine: SceneEngine, signals: @escaping () -> SceneSignals) {
        sceneView = engine.makeView()
        sceneView.kind = .window
        sceneView.isOutside = true
        sceneView.textRight = nil
        sceneView.signals = signals
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: SurfaceGeometry.corner),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.title = String(localized: "Scene")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.contentMinSize = Self.leastSize
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.contentView = sceneView
        window.delegate = self
    }

    /// Lays the window in the frame `place` works out, or in macOS's own full screen with `full`, kept above other
    /// apps' windows with `onTop`, and shows it without taking the keys.
    func show(place: @escaping () -> CGRect?, full: Bool, onTop: Bool) {
        window.level = onTop ? .floating : .normal
        let isFull = window.styleMask.contains(.fullScreen)
        pendingFrame = nil
        if !full {
            if isFull {
                pendingFrame = place
            } else if let frame = place() {
                lastFrame = frame
                window.setFrame(frame, display: true)
            }
        }
        // An app that is not active brings no window in front with `orderFront`: the remote's choice comes from
        // outside, and the window still never takes the keys.
        if NSApp.isActive { window.orderFront(nil) } else { window.orderFrontRegardless() }
        if full != isFull { window.toggleFullScreen(nil) }
        syncVisibility()
    }

    func close() {
        closing = true
        moveTimer?.invalidate()
        moveTimer = nil
        sceneView.isWindowVisible = false
        window.delegate = nil
        window.close()
        // The view leaves the window, as a terminal window's does when it closes, so it is freed with the surface.
        window.contentView = nil
    }

    // MARK: Seen

    /// On screen, not minimised, and visible as macOS says: the rule a terminal window's scene follows.
    private func syncVisibility() {
        sceneView.isWindowVisible = window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible)
    }

    func windowDidChangeOcclusionState(_ notification: Notification) { syncVisibility() }
    func windowDidMiniaturize(_ notification: Notification) { syncVisibility() }
    func windowDidDeminiaturize(_ notification: Notification) { syncVisibility() }

    func windowWillClose(_ notification: Notification) {
        guard !closing else { return }
        closing = true
        moveTimer?.invalidate()
        sceneView.isWindowVisible = false
        // AppKit is still closing the window; the host lets go after.
        DispatchQueue.main.async { [weak self] in self?.onClosedByHand?() }
    }

    // MARK: Left by hand

    func windowDidMove(_ notification: Notification) {
        guard !inFullScreen, !closing else { return }
        // A drag may say it moved at every step: the frame is written once the window has stood still a moment.
        moveTimer?.invalidate()
        moveTimer = Timer.scheduledTimer(withTimeInterval: Self.moveSettles, repeats: false) { [weak self] _ in
            self?.frameMayHaveBeenLeft()
        }
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard !inFullScreen, !closing else { return }
        frameMayHaveBeenLeft()
    }

    /// The app itself laid the window where it stands now (the remote's `size`): that frame is not one left by
    /// hand, and a move it set off writes nothing.
    func frameLaidByTheApp() {
        moveTimer?.invalidate()
        moveTimer = nil
        lastFrame = window.frame
    }

    private func frameMayHaveBeenLeft() {
        moveTimer = nil
        let frame = window.frame
        guard !inFullScreen, !closing, frame != lastFrame else { return }
        lastFrame = frame
        onFrameLeft?(frame)
    }

    func windowWillEnterFullScreen(_ notification: Notification) { inFullScreen = true }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { inFullScreen = false }

    func windowDidExitFullScreen(_ notification: Notification) {
        inFullScreen = false
        if let place = pendingFrame {
            pendingFrame = nil
            if let frame = place() {
                lastFrame = frame
                window.setFrame(frame, display: true)
            }
        } else {
            // Back where it was before full screen: that frame is not new.
            lastFrame = window.frame
        }
        syncVisibility()
    }
}
