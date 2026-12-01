import AppKit
import QuartzCore

/// The developer tools' caption over a window's scene: one line at the scene's lower left, in the developer view's
/// font and colours, with the scene's whole seconds after it, so a run staged in the app says what it shows and how
/// far it has come. Core Animation draws it as any other layer of the window, outside the scene's command buffers.
final class CaptionOverlay {
    let layer = CATextLayer()

    /// Points from the scene's left and bottom edges.
    static let margin: CGFloat = 8

    init() {
        layer.font = HUDOverlay.font
        layer.fontSize = HUDOverlay.font.pointSize
        layer.foregroundColor = NSColor.white.cgColor
        layer.backgroundColor = NSColor.black.withAlphaComponent(0.66).cgColor
        layer.isWrapped = false
        layer.truncationMode = .end
        layer.alignmentMode = .left
    }

    /// What it says: the caption, then the scene's whole seconds.
    static func text(_ caption: String, seconds: Double) -> String {
        let whole = seconds.isFinite ? Int(min(max(seconds, 0), 1e9).rounded(.down)) : 0
        return "\(caption) · \(whole) s"
    }

    /// What it says now, nil before it was first shown.
    var text: String? { layer.string as? String }

    /// Shows the caption at the lower left of a view `size` large, kept inside it; `flipped` says whether the layer
    /// it sits in counts down from the top.
    func show(_ caption: String, seconds: Double, size: CGSize, flipped: Bool, scale: CGFloat) {
        let text = Self.text(caption, seconds: seconds)
        let font = HUDOverlay.font
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        let height = ceil(font.ascender - font.descender + font.leading) + 2
        let fitted = min(ceil(width) + 4, max(size.width - 2 * Self.margin, 0))
        let y = flipped ? size.height - Self.margin - height : Self.margin
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if self.text != text { layer.string = text }
        layer.contentsScale = scale
        layer.frame = CGRect(x: Self.margin, y: y, width: fitted, height: height)
        CATransaction.commit()
    }
}
