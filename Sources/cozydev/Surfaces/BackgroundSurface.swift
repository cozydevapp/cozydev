import AppKit
import CozyCore
import SceneEngine

/// A window that never becomes key or main, so the desktop it lies on keeps every key and click.
private final class DesktopWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The scene as the desktop background of one screen: a borderless window over the screen's whole frame at the
/// desktop's own level, above the desktop picture and under Finder's icons, on every Space. It never takes a key or
/// a click and changes neither the desktop picture nor any setting. It is seen while macOS says it is visible and
/// other windows leave enough of the screen bare (`CoverRest`); while it rests it draws nothing and keeps its last
/// picture.
///
/// What the pass's own probe found under "Click wallpaper to reveal desktop" and Stage Manager
/// (`docs/research/2026-12-17-scenen-utanfor-terminalen/07-passets-prov.md`, P4): the window stays at its level and
/// macOS calls it visible in both; only the counting of cover had to change, and it leaves WindowManager's windows
/// out (`Coverage.covering`). Nothing else is built for them here.
final class BackgroundSurface: NSObject, Surface, NSWindowDelegate {
    /// The stored switch "Rest when covered": on unless stored off.
    static let restsKey = "backgroundRests"

    let kind = SurfaceKind.background
    let sceneView: SceneView
    let window: NSWindow
    var isOrdinary: Bool { false }
    /// The screen's display, by its UUID, and its frame in AppKit's coordinates.
    let display: String
    let screenFrame: CGRect

    private let cover: BackgroundCover
    private var rest = CoverRest()
    /// Whether the scene was seen at the last look, so the link is made again only on the way from hidden to seen.
    private var seen = false
    private var closed = false

    init(engine: SceneEngine, signals: @escaping () -> SceneSignals, display: String, screen: NSScreen,
         cover: BackgroundCover) {
        self.display = display
        screenFrame = screen.frame
        self.cover = cover
        sceneView = engine.makeView()
        sceneView.kind = .background
        sceneView.isOutside = true
        sceneView.textRight = nil
        sceneView.signals = signals
        let desktop = DesktopWindow(
            contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        desktop.isReleasedWhenClosed = false
        // The desktop's level as the system names it, never as a number: above the desktop picture and
        // WindowManager's own desktop window, under Finder's icons and the widgets.
        desktop.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        desktop.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        desktop.ignoresMouseEvents = true
        desktop.hasShadow = false
        desktop.animationBehavior = .none
        desktop.isOpaque = true
        desktop.backgroundColor = .black
        window = desktop
        super.init()
        sceneView.frame = NSRect(origin: .zero, size: screen.frame.size)
        sceneView.autoresizingMask = [.width, .height]
        desktop.contentView = sceneView
        desktop.delegate = self
        desktop.setFrame(screen.frame, display: false)
        desktop.orderFront(nil)
        cover.add(self)
        syncVisibility()
    }

    func close() {
        guard !closed else { return }
        closed = true
        cover.remove(self)
        sceneView.isWindowVisible = false
        window.delegate = nil
        window.orderOut(nil)
        window.close()
        // The view leaves the window, as a terminal window's does when it closes, so it is freed with the surface.
        window.contentView = nil
    }

    /// Whether macOS shows the window: ordered in, and visible as it says. A background it hides is not read for cover.
    var shownByMacOS: Bool { !closed && window.isVisible && window.occlusionState.contains(.visible) }

    /// One reading of how much of the screen other windows cover; with `enabled` false it never rests for cover.
    func take(cover fraction: Double, enabled: Bool) {
        guard !closed else { return }
        let was = rest.resting
        if rest.take(fraction, enabled: enabled) != was { syncVisibility() }
    }

    /// Seen when macOS shows it and it does not rest; from hidden to seen the display link is made again.
    private func syncVisibility() {
        let now = shownByMacOS && !rest.resting
        if now, !seen { sceneView.remakeLink() }
        seen = now
        sceneView.isWindowVisible = now
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        syncVisibility()
        cover.shownChanged()
    }

    // MARK: Screens

    /// The connected screens by their display's UUID, in `NSScreen.screens`' order. A screen whose display gives no
    /// UUID is left out.
    static func displays() -> [(id: String, screen: NSScreen)] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue(),
                  let id = CFUUIDCreateString(nil, uuid) as String?
            else { return nil }
            return (id, screen)
        }
    }
}

/// How much other windows cover each background, read from the window list once a second while one of them is shown,
/// on a timer of its own and never with the display link. Every background of one choice shares it.
final class BackgroundCover {
    private let reader: WindowListReader
    /// The stored switch "Rest when covered", read at every reading.
    private let rests: () -> Bool
    /// The window numbers of the surfaces, which never cover a background.
    private let own: () -> Set<Int>
    private var backgrounds: [ObjectIdentifier: Weak] = [:]
    private var timer: Timer?

    private struct Weak { weak var surface: BackgroundSurface? }

    init(reader: WindowListReader, rests: @escaping () -> Bool, own: @escaping () -> Set<Int>) {
        self.reader = reader
        self.rests = rests
        self.own = own
    }

    deinit { timer?.invalidate() }

    fileprivate func add(_ background: BackgroundSurface) {
        backgrounds[ObjectIdentifier(background)] = Weak(surface: background)
        shownChanged()
    }

    fileprivate func remove(_ background: BackgroundSurface) {
        backgrounds[ObjectIdentifier(background)] = nil
        shownChanged()
    }

    private var shown: [BackgroundSurface] { backgrounds.values.compactMap(\.surface).filter(\.shownByMacOS) }

    /// The timer runs while macOS shows a background, and stops when it shows none.
    fileprivate func shownChanged() {
        if shown.isEmpty {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.read() }
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            read()
        }
    }

    private func read() {
        guard !shown.isEmpty else { return shownChanged() }
        // A read dropped while another runs, or while the displays sleep or the screen is locked, waits for the next.
        reader.read(held: nil) { [weak self] onScreen, _, gaveFrames in
            guard let self else { return }
            // A list that gave no frames counts as nothing covered.
            let covering = gaveFrames ? Coverage.covering(onScreen, surfaces: self.own()) : []
            let enabled = self.rests()
            for background in self.backgrounds.values.compactMap(\.surface) {
                background.take(cover: Coverage.fraction(of: background.screenFrame, by: covering), enabled: enabled)
            }
        }
    }
}
