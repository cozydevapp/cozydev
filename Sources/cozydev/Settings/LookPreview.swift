import AppKit
import CozyCore
import TerminalKit

/// The Look pane's preview: the theme's still over the background in effect, a scene pixel a point magnified by
/// nearest neighbour as the windows' scene is, and the mute surface over it, which prints the sample. It is made when
/// the pane is shown and let go when it is left (`LookModel`); the mouse passes through it, and it takes no input.
final class LookPreview: NSView {
    /// 600 pt wide and as tall as nineteen rows of the preview's font need.
    static let size = NSSize(width: 600, height: 288)

    /// Where a tab's text would end in a window this wide: the theme keeps the strip right of it for its subject,
    /// so the preview's terminal ends there too, and the still is drawn for it.
    static let textWidth = size.width - TextWidth.defaultGap

    /// Small enough that the sample's longest line (51 cells) fits the text's width.
    static let fontSize: Float = 10

    private let stillLayer = CALayer()

    /// Told after each layout, so a grid first known once the preview is in its window is printed for.
    var onLayout: (() -> Void)?

    /// The ground under the picture: the terminal's background, which shows through the picture's clear pixels.
    var ink: RGB = LookPalette.ink {
        didSet { layer?.backgroundColor = Self.cgColor(ink) }
    }

    var still: CGImage? {
        didSet {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            stillLayer.contents = still
            CATransaction.commit()
        }
    }

    /// The preview's terminal, laid over the picture; a new one takes the old one's place, which is closed.
    var surface: TerminalSurfaceView? {
        didSet {
            guard surface !== oldValue else { return }
            if let oldValue { Self.close(oldValue) }
            if let surface {
                surface.frame = NSRect(x: 0, y: 0, width: Self.textWidth, height: bounds.height)
                surface.autoresizingMask = [.height]
                addSubview(surface)
            }
        }
    }

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        layer?.backgroundColor = Self.cgColor(ink)
        layer?.cornerRadius = 9
        layer?.masksToBounds = true
        stillLayer.contentsGravity = .resize
        stillLayer.magnificationFilter = .nearest
        stillLayer.frame = bounds
        layer?.addSublayer(stillLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stillLayer.frame = bounds
        CATransaction.commit()
        onLayout?()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { onLayout?() }
    }

    /// A click goes to the pane behind.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The surface and its child ended, and the picture dropped. Safe to call twice.
    func letGo() {
        onLayout = nil
        surface = nil
        still = nil
        removeFromSuperview()
    }

    private static func close(_ surface: TerminalSurfaceView) {
        surface.onGridChange = nil
        surface.onEnded = nil
        surface.close()
    }

    private static func cgColor(_ c: RGB) -> CGColor {
        CGColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: 1)
    }
}
