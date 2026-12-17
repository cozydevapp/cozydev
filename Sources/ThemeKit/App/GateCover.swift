import AppKit

/// A window over the whole main screen for a gate's measured seconds, as another app's window lies over the scene:
/// `blur` is a behind-window visual effect, the material a terminal with a blurred background shows. It floats over
/// every window without taking the front from the measured app, so the case is not disturbed. There is no opaque
/// cover: the app sees its window covered and rests, and a case that rests writes no stats to measure.
public enum GateCover {
    public static let modes = ["blur"]

    /// Shows the cover for `seconds` and returns when it is gone. Runs the app's loop on the main thread.
    public static func run(mode: String, seconds: Double) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let frame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1512, height: 982)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.level = .floating
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        let view = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
        view.blendingMode = .behindWindow
        view.material = .sidebar
        view.state = .active
        window.contentView = view
        window.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { app.terminate(nil) }
        app.run()
    }
}
