import CoreGraphics
import Foundation

/// Which side of the followed window the panel stands on.
public enum PanelSide: Sendable { case right, left }

/// What the panel stands beside, as one read of the window list shows it.
public enum PanelTarget: Equatable, Sendable {
    case window(ListedWindow)
    /// The held window is still open and not on screen: minimised, hidden, on another desktop.
    case hidden
    /// The app has no ordinary window to stand beside.
    case gone

    /// The window to follow: the held one while it is on screen; while it is open elsewhere, none; once it is
    /// closed or with none held, the app's frontmost ordinary window (layer 0).
    public static func choose(onScreen: [ListedWindow], isOpen: (Int) -> Bool, pid: Int32, held: Int?) -> PanelTarget {
        // Menus, tooltips and floating panels stand on other layers.
        let ordinary = onScreen.filter { $0.pid == pid && $0.layer == 0 }
        if let held {
            if let window = ordinary.first(where: { $0.number == held }) { return .window(window) }
            if isOpen(held) { return .hidden }
        }
        return ordinary.first.map(PanelTarget.window) ?? .gone
    }

    /// macOS's own windows in the list carry this owner's name.
    static let windowManager = "WindowManager"
    /// How far apart two frames read from the list may be and still be one.
    static let slack = 0.5

    /// Whether Mission Control is open: the list holds a window of `WindowManager` at layer 19 whose frame is a whole
    /// screen (P2). Showing the desktop lays one at layer 18, which is not it.
    public static func missionControlIsOpen(_ windows: [ListedWindow], screens: [CGRect]) -> Bool {
        windows.contains { window in
            window.owner == windowManager && window.layer == 19
                && screens.contains { same(window.frame, $0) }
        }
    }

    /// Whether the window stands in Stage Manager's strip: scaled to a thumbnail there, it has a window of
    /// `WindowManager` at layer 0 on exactly its frame (P4).
    public static func isInStageManagersStrip(_ target: ListedWindow, in windows: [ListedWindow]) -> Bool {
        windows.contains { window in
            window.number != target.number && window.owner == windowManager && window.layer == 0
                && same(window.frame, target.frame)
        }
    }

    static func same(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= slack && abs(a.minY - b.minY) <= slack
            && abs(a.maxX - b.maxX) <= slack && abs(a.maxY - b.maxY) <= slack
    }
}

/// Where the panel stands. Every rectangle is in AppKit's screen coordinates.
public enum PanelPlacement {
    public static let narrowest = 200.0, widest = 400.0

    /// The theme's core (240 of its points) at `scale`, within the limits; side by side's width stands over both.
    public static func width(scale: Double, sideBySide: Double?) -> Double {
        if let sideBySide, sideBySide.isFinite, sideBySide > 0 { return sideBySide }
        let core = 240 * (scale.isFinite ? scale : 1)
        return min(max(core, narrowest), widest)
    }

    /// Beside `target` in its screen's visible area: right when there is room, else left, else nil; the side it
    /// had is kept while that side has room. The window's top edge and height.
    public static func place(beside target: CGRect, in visible: CGRect, width: Double, keeping: PanelSide?)
        -> (frame: CGRect, side: PanelSide)?
    {
        // A window's frame may stand a fraction of a point past the visible area's edge.
        let fitsRight = target.maxX + width <= visible.maxX + PanelTarget.slack
        let fitsLeft = target.minX - width >= visible.minX - PanelTarget.slack
        let side: PanelSide
        if keeping == .left, fitsLeft {
            side = .left
        } else if fitsRight {
            side = .right
        } else if fitsLeft {
            side = .left
        } else {
            return nil
        }
        let x = side == .right ? target.maxX : target.minX - width
        return (CGRect(x: x, y: target.minY, width: width, height: target.height), side)
    }

    /// The visible area of the screen that shows most of `target`; nil when none shows any of it.
    public static func screen(of target: CGRect, among screens: [(frame: CGRect, visible: CGRect)]) -> CGRect? {
        var best: (area: Double, visible: CGRect)?
        for screen in screens {
            let shared = screen.frame.intersection(target)
            guard !shared.isNull else { continue }
            let area = shared.width * shared.height
            if area > 0, area > (best?.area ?? 0) { best = (area, screen.visible) }
        }
        return best?.visible
    }
}

/// How often the panel reads the window list: with every frame while the followed window moves, and seldom at rest.
public struct FollowPace: Sendable {
    /// Seconds between two reads at rest, and how long after a changed frame the window still counts as moving.
    public static let rest = 0.2, lately = 0.6

    private var frame: CGRect?
    private var changedAt: Date?

    public init() {}

    /// The followed window's frame as one read gave it.
    public mutating func saw(_ frame: CGRect?, at now: Date) {
        if let frame, let before = self.frame, frame != before { changedAt = now }
        if frame != nil { self.frame = frame }
    }

    /// Whether the list is read with every frame now: a mouse button is down while the followed app is in front,
    /// or the frame changed lately.
    public func everyFrame(buttonDown: Bool, appInFront: Bool, at now: Date) -> Bool {
        if buttonDown && appInFront { return true }
        guard let changedAt else { return false }
        return now.timeIntervalSince(changedAt) < Self.lately
    }
}
