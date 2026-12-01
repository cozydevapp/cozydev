import AppKit

/// A small round symbol button for the tab bar, the `+` and a tab's close
/// button. Under the pointer a disc of its own colour fades in behind the
/// symbol and the symbol brightens; while pressed the disc is stronger.
final class HoverButton: NSButton {
    /// The symbol's colour at rest; under the pointer it is fully opaque.
    var restingTint: NSColor = NSColor.white.withAlphaComponent(0.85) {
        didSet { applyLook(fading: false) }
    }

    private var hovering = false
    private var pressing = false

    init(symbol: String, pointSize: CGFloat, weight: NSFont.Weight, label: String) {
        super.init(frame: .zero)
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        self.image = image?.withSymbolConfiguration(.init(pointSize: pointSize, weight: weight))
        isBordered = false
        bezelStyle = .regularSquare
        imagePosition = .imageOnly
        toolTip = label
        wantsLayer = true
        applyLook(fading: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = min(bounds.width, bounds.height) / 2
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        applyLook(fading: true)
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        applyLook(fading: true)
    }

    /// NSButton tracks the press in its own loop inside `super`, so the
    /// pressed look holds for exactly as long as the press.
    override func mouseDown(with event: NSEvent) {
        pressing = true
        applyLook(fading: false)
        super.mouseDown(with: event)
        pressing = false
        hovering = bounds.contains(convert(window?.mouseLocationOutsideOfEventStream ?? .zero, from: nil))
        applyLook(fading: true)
    }

    /// A hidden button forgets the pointer, so it does not come back lit.
    override var isHidden: Bool {
        didSet {
            guard isHidden, hovering || pressing else { return }
            hovering = false
            pressing = false
            applyLook(fading: false)
        }
    }

    private func applyLook(fading: Bool) {
        let disc = pressing ? 0.26 : hovering ? 0.16 : 0
        contentTintColor = hovering || pressing ? restingTint.withAlphaComponent(1) : restingTint
        guard let layer else { return }
        let color = restingTint.withAlphaComponent(disc).cgColor
        Fade.set(layer, "backgroundColor", to: color, fading: fading) { layer.backgroundColor = color }
    }
}

/// Short fades for the tab bar's hover changes. With Reduce Motion the
/// change is immediate.
enum Fade {
    static let duration: CFTimeInterval = 0.15

    /// Sets a layer property through `apply`, fading from what shows now when
    /// `fading` is true.
    static func set(_ layer: CALayer, _ key: String, to value: Any, fading: Bool, apply: () -> Void) {
        let from = layer.presentation()?.value(forKeyPath: key) ?? layer.value(forKeyPath: key)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        apply()
        CATransaction.commit()
        guard fading, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            layer.removeAnimation(forKey: key)
            return
        }
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = value
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(animation, forKey: key)
    }
}
