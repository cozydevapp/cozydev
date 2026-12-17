import CoreGraphics
import Foundation

/// Another app's window as side by side needs it. Frames are AppKit's.
public protocol MovableWindow: AnyObject {
    var frame: CGRect? { get }
    var canMove: Bool { get }
    var canResize: Bool { get }
    var isFullScreen: Bool { get }
    /// True when the write was taken.
    func set(size: CGSize) -> Bool
    func set(origin: CGPoint) -> Bool
}

/// Side by side: another app's window laid on the left half of its screen, on a person's choice, and put back.
public enum SideBySide {
    public enum Outcome: Equatable, Sendable {
        /// The window stands where it could; `before` is where it stood.
        case placed(actual: CGRect, before: CGRect)
        /// Nothing was written.
        case refused(String)
        /// A write failed on the way; `restored` says whether the one try to put the frame back took.
        case failed(restored: Bool, String)
    }

    public enum Step: Equatable, Sendable { case ask, explain, run }

    /// What choosing the command does: with the permission, run; without it, the system's question once, and an
    /// explanation with a way to the setting every time after.
    public static func step(trusted: Bool, askedBefore: Bool) -> Step {
        if trusted { return .run }
        return askedBefore ? .explain : .ask
    }

    /// The left half of a screen's visible area.
    public static func left(of visible: CGRect) -> CGRect {
        CGRect(x: visible.minX, y: visible.minY, width: (visible.width / 2).rounded(.down), height: visible.height)
    }

    /// The width that is left right of where the window really stands.
    public static func rest(of visible: CGRect, beside actual: CGRect) -> Double {
        max(0, visible.maxX - actual.maxX)
    }

    /// Size, origin, size, then the frame read back.
    ///
    /// A window that cannot be moved or resized, stands in a full screen of its own or gives no frame is not written
    /// to. The size is written twice because a screen's edge can hold the first back before the move. When a write
    /// is not taken, the frame from before is written once more, and no more: an app that stopped answering would
    /// keep each further write waiting.
    public static func place(_ window: MovableWindow, at wanted: CGRect) -> Outcome {
        guard let before = window.frame else { return .refused("The window gives no position.") }
        if window.isFullScreen { return .refused("The window is in a full screen of its own: leave it first.") }
        guard window.canMove, window.canResize else { return .refused("The window cannot be moved and resized.") }
        guard writes(window, wanted) else {
            return .failed(restored: tryBack(window, to: before), "The window did not take its new place.")
        }
        guard let actual = window.frame else {
            return .failed(restored: tryBack(window, to: before), "The window gave no position after it was moved.")
        }
        return .placed(actual: actual, before: before)
    }

    /// Puts a window back where it stood, by the same three writes.
    public static func putBack(_ window: MovableWindow, to before: CGRect) -> Outcome {
        guard let now = window.frame else { return .refused("The window gives no position.") }
        if window.isFullScreen { return .refused("The window is in a full screen of its own: leave it first.") }
        guard window.canMove, window.canResize else { return .refused("The window cannot be moved and resized.") }
        // A window that took the writes but stands elsewhere (its screen gone, a size it keeps) is not back: it stays
        // kept, so it can be tried again.
        guard writes(window, before), let actual = window.frame, within(1, actual, before) else {
            return .failed(restored: false, "The window did not go back to where it stood.")
        }
        return .placed(actual: actual, before: now)
    }

    /// The listed window that side by side placed: the app's, with the frame read back, within a point.
    public static func find(_ actual: CGRect, pid: Int32, in windows: [ListedWindow]) -> ListedWindow? {
        windows.first { $0.pid == pid && within(1, $0.frame, actual) }
    }

    /// Size, origin and size again, stopping at the first write that is not taken.
    private static func writes(_ window: MovableWindow, _ frame: CGRect) -> Bool {
        window.set(size: frame.size) && window.set(origin: frame.origin) && window.set(size: frame.size)
    }

    /// The one try to put a window back: true when every write was taken and the frame read back is within a point
    /// of where it stood.
    private static func tryBack(_ window: MovableWindow, to before: CGRect) -> Bool {
        guard writes(window, before), let frame = window.frame else { return false }
        return within(1, frame, before)
    }

    private static func within(_ points: Double, _ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= points && abs(a.minY - b.minY) <= points
            && abs(a.width - b.width) <= points && abs(a.height - b.height) <= points
    }
}
