import CoreGraphics
import Foundation

/// Where a window surface's ready places lie on a screen. Every rectangle is in AppKit's screen coordinates.
public enum SurfaceGeometry {
    public static let corner = CGSize(width: 420, height: 280), margin = 16.0

    /// The frame of a ready place in a screen's visible area; nil for `.full`, which is macOS's own full screen.
    public static func frame(_ spot: SurfaceChoice.Spot, in visible: CGRect) -> CGRect? {
        let half = (visible.width / 2).rounded(.down)
        switch spot {
        case .corner:
            return CGRect(
                x: visible.maxX - margin - corner.width, y: visible.minY + margin,
                width: corner.width, height: corner.height)
        case .left: return CGRect(x: visible.minX, y: visible.minY, width: half, height: visible.height)
        case .right: return CGRect(x: visible.maxX - half, y: visible.minY, width: half, height: visible.height)
        case .full: return nil
        }
    }

    /// How much of a frame's top edge a screen must still show for the frame to be taken back.
    static let heldEdge = 40.0

    /// A frame left by hand, when some screen still shows at least 40 pt of its top edge and it is no larger than
    /// the screens together; nil otherwise. A frame from a damaged file (endless, negative, huge) is never taken.
    public static func held(_ frame: CGRect, on screens: [CGRect]) -> CGRect? {
        let all = screens.reduce(CGRect.null) { $0.union($1) }
        guard !all.isNull, [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite),
              frame.width > 0, frame.height > 0, frame.width <= all.width, frame.height <= all.height
        else { return nil }
        // The top edge is where the title bar is: a window whose title bar shows can be dragged back by hand.
        let top = CGRect(x: frame.minX, y: frame.maxY - 1, width: frame.width, height: 1)
        let shows = screens.contains { screen in
            let seen = screen.intersection(top)
            return !seen.isNull && seen.width >= heldEdge
        }
        return shows ? frame : nil
    }
}

/// AppKit's screen coordinates against the top-left ones of CoreGraphics and the Accessibility API.
public enum ScreenFlip {
    /// A top-left rectangle of CoreGraphics or the Accessibility API in AppKit's coordinates, and back.
    /// The primary screen is the one whose top-left corner is the origin of the top-left coordinates and whose
    /// bottom-left corner is AppKit's, so the turn is the same on every screen.
    public static func appKit(fromTopLeft rect: CGRect, primaryHeight: Double) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public static func topLeft(fromAppKit rect: CGRect, primaryHeight: Double) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
