import CoreGraphics
import Foundation
import ImageIO

/// The shadow macOS gives the panel, a borderless window whose outer corners are rounded by 12 pt, captured once on
/// the screen against black and white and solved pixel for pixel, so the app can show it as two still pictures:
/// `shadow` outside the panel, in a window of its own behind it, and `rim` inside the panel's edge, over the scene.
/// WindowServer redraws its own shadow of such a window beside a surface that changes, which cost the panel about
/// 60 ms/s of WindowServer's time (prov 10); a picture that never changes costs nothing.
///
/// `scripts/panel-shadow/remake` makes them again, for a macOS whose shadow differs, and checks them against it.
/// Each picture comes for a panel standing right of its window, rounded on the right, and mirrored for one left of it.
/// Their middle band is the one part stretched, the same along every edge, so one picture fits every size.
public enum PanelShadowArt {
    public enum Part: String, Sendable { case shadow, rim }

    /// How far the pictures reach past the panel's frame on every side, in points.
    public static let margin = 24.0
    /// The pictures' pixels to a point.
    public static let scale = 2.0
    /// The stretched band in the picture's unit square: it lies at the middle both ways, so it is the same whichever
    /// way up the layer reads its contents.
    public static let center = CGRect(x: 110.0 / 222, y: 106.0 / 214, width: 2.0 / 222, height: 2.0 / 214)

    nonisolated(unsafe) private static var cache: [String: CGImage] = [:]
    private static let lock = NSLock()

    /// The picture for that part, light and side, or nil when the file is missing.
    public static func image(_ part: Part, dark: Bool, left: Bool) -> CGImage? {
        let name = "panel-\(part.rawValue)-\(dark ? "dark" : "light")\(left ? "-left" : "")@2x"
        lock.lock()
        defer { lock.unlock() }
        if let kept = cache[name] { return kept }
        let bundle = Bundle.main.resourceURL.flatMap { Bundle(url: $0.appendingPathComponent("cozydev_CozyCore.bundle")) }
            ?? Bundle.module
        guard let url = bundle.url(forResource: name, withExtension: "png", subdirectory: "PanelShadow"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        cache[name] = image
        return image
    }
}
