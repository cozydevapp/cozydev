import CoreGraphics

/// What a double-click on the tab row's empty part does to the window when
/// the Mac is set to fill or zoom: as macOS 15's title bar does, it fills the
/// screen's usable area, and a second double-click puts back the frame the
/// window had before. A window that was already filling it when it opened,
/// restored so from the session, has no frame to go back to, so it becomes a
/// new window's size in the middle of the screen. AppKit's own zoom did
/// nothing for such a window.
public enum TitleBarFill {
    /// A new window's size, as `TerminalWindowController` makes it.
    public static let newWindowSize = CGSize(width: 960, height: 600)

    /// The frame to go to, and the frame to remember for the way back.
    /// `before` is what the last fill remembered.
    public static func toggle(frame: CGRect, visible: CGRect, before: CGRect?) -> (frame: CGRect, before: CGRect?) {
        guard isFilling(frame, visible) else { return (visible, frame) }
        if let before, before.intersects(visible), !isFilling(before, visible) {
            return (before, nil)
        }
        let width = min(newWindowSize.width, visible.width)
        let height = min(newWindowSize.height, visible.height)
        let middle = CGRect(x: visible.minX + (visible.width - width) / 2,
                            y: visible.minY + (visible.height - height) / 2, width: width, height: height)
        return (middle, nil)
    }

    /// Within a point of the usable area on every side.
    private static func isFilling(_ frame: CGRect, _ visible: CGRect) -> Bool {
        abs(frame.minX - visible.minX) <= 1 && abs(frame.minY - visible.minY) <= 1
            && abs(frame.maxX - visible.maxX) <= 1 && abs(frame.maxY - visible.maxY) <= 1
    }
}
