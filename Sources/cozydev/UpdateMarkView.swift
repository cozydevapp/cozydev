import AppKit
import CozyCore

/// The tab row's update mark: a split piece of the tabs' own glass at the
/// row's right end. At rest it is one part, a blue dot and a line of text;
/// under the pointer a close part ("Not now") opens at its right end and
/// the mark grows to the left by that much, so the tabs never move. A click
/// on the main part shows the update, on the close part puts the mark out.
/// `.move` has no close part: it stays until the app is moved.
final class UpdateMarkView: NSView {
    static let height: CGFloat = TabItemView.height
    /// How far the mark grows to the left under the pointer.
    static let closeWidth: CGFloat = 20
    private static let cornerRadius: CGFloat = 7
    private static let leadingPad: CGFloat = 9
    private static let dotSize: CGFloat = 7
    private static let gap: CGFloat = 7
    private static let trailingPad: CGFloat = 10
    private static let font = NSFont.systemFont(ofSize: 12)
    private static let blue = NSColor(srgbRed: 0x4e / 255.0, green: 0xa1 / 255.0, blue: 1, alpha: 1)

    /// The mark shown; `.none` shows nothing.
    var mark: UpdateMark = .none {
        didSet {
            guard mark != oldValue else { return }
            if mark == .none || mark == .move { setHovering(false) }
            if mark == .none { forgetPointer() }
            updateText()
        }
    }

    /// The form the row has room for: full text or the short one.
    var form: TabRowLayout.MarkForm = .full {
        didSet {
            guard form != oldValue else { return }
            updateText()
        }
    }

    /// The main part was clicked.
    var onUpdate: (() -> Void)?
    /// The close part was clicked.
    var onDismiss: (() -> Void)?
    /// The close part opened or closed: the bar places the mark again.
    var onOpenChanged: (() -> Void)?

    /// True while the pointer is over a mark that has a close part.
    var isOpen: Bool { hovering && mark != .move && mark != .none }

    private var style: TabRowStyle
    private var look: TabLook
    private var hovering = false
    private let main = MarkPart(hoverFill: 0.07)
    private let close = MarkPart(hoverFill: 0.12)
    private let dot = CALayer()
    private let label = NSTextField(labelWithString: "")
    private let divider = CALayer()
    private let cross = NSImageView()

    init(style: TabRowStyle, look: TabLook) {
        self.style = style
        self.look = look
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Self.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1

        main.wantsLayer = true
        main.onClick = { [weak self] in self?.onUpdate?() }
        addSubview(main)
        dot.backgroundColor = Self.blue.cgColor
        dot.cornerRadius = Self.dotSize / 2
        dot.shadowColor = Self.blue.cgColor
        dot.shadowOpacity = 0.7
        // A CSS glow of 6 pt blurs over about twice Core Animation's radius.
        dot.shadowRadius = 3
        dot.shadowOffset = .zero
        main.layer?.addSublayer(dot)
        label.font = Self.font
        label.textColor = .white
        label.lineBreakMode = .byClipping
        label.setAccessibilityElement(false)
        main.addSubview(label)

        close.wantsLayer = true
        close.onClick = { [weak self] in self?.onDismiss?() }
        close.onHover = { [weak self] over in self?.cross.contentTintColor = .white.withAlphaComponent(over ? 1 : 0.75) }
        close.setAccessibilityLabel(String(localized: "Not now"))
        close.isHidden = true
        divider.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
        close.layer?.addSublayer(divider)
        let image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)
        cross.image = image?.withSymbolConfiguration(.init(pointSize: 8, weight: .semibold))
        cross.contentTintColor = .white.withAlphaComponent(0.75)
        cross.setAccessibilityElement(false)
        close.addSubview(cross)
        addSubview(close)

        updateText()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Another row style or look: the mark takes the unselected tab's glass in it.
    func restyle(style: TabRowStyle, look: TabLook) {
        self.style = style
        self.look = look
        needsDisplay = true
    }

    // MARK: Text and widths

    /// The full and the short text of a mark, nil for `.none`.
    static func texts(for mark: UpdateMark) -> (full: String, compact: String)? {
        switch mark {
        case .none: return nil
        case let .available(version): return (String(localized: "Update \(version)"), String(localized: "Update"))
        case let .ready(version):
            return (String(localized: "Restart to update \(version)"), String(localized: "Restart"))
        case .move:
            let text = String(localized: "Move to Applications")
            return (text, text)
        }
    }

    private static func textWidth(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    private static func restWidth(_ text: String) -> CGFloat {
        leadingPad + dotSize + gap + textWidth(text) + trailingPad
    }

    /// The mark's width at rest in its full and its short form, which the row
    /// makes room for; 0 and 0 for `.none`.
    var restWidths: (full: CGFloat, compact: CGFloat) {
        guard let texts = Self.texts(for: mark) else { return (0, 0) }
        return (Self.restWidth(texts.full), Self.restWidth(texts.compact))
    }

    private var shownText: String {
        guard let texts = Self.texts(for: mark) else { return "" }
        return form == .compact ? texts.compact : texts.full
    }

    private func updateText() {
        label.stringValue = shownText
        main.setAccessibilityLabel(Self.sentence(for: mark))
        main.setAccessibilityCustomActions(isClosable ? [
            NSAccessibilityCustomAction(name: String(localized: "Not now")) { [weak self] in
                self?.onDismiss?()
                return true
            },
        ] : nil)
        needsLayout = true
    }

    private var isClosable: Bool { mark != .move && mark != .none }

    /// What VoiceOver says for the main part: the whole sentence, in either form.
    private static func sentence(for mark: UpdateMark) -> String {
        switch mark {
        case .none: return ""
        case let .available(version): return String(localized: "New version available: \(version)")
        case let .ready(version): return String(localized: "Update \(version) installs when cozydev restarts")
        case .move: return String(localized: "cozydev can't update itself from here")
        }
    }

    // MARK: Look

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = TabItemView.restingFill(style: style, look: look).cgColor
        layer?.borderColor = NSColor.white.withAlphaComponent(0.05).cgColor
    }

    override func layout() {
        super.layout()
        let rest = Self.restWidth(shownText)
        main.frame = NSRect(x: 0, y: 0, width: rest, height: bounds.height)
        close.frame = NSRect(x: rest, y: 0, width: Self.closeWidth, height: bounds.height)
        close.isHidden = !isOpen
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dot.frame = NSRect(
            x: Self.leadingPad, y: (bounds.height - Self.dotSize) / 2, width: Self.dotSize, height: Self.dotSize)
        divider.frame = NSRect(x: 0, y: 0, width: 1, height: bounds.height)
        CATransaction.commit()
        // The field's cell keeps 2 pt on each side of its text.
        let textX = Self.leadingPad + Self.dotSize + Self.gap
        let labelHeight: CGFloat = 16
        label.frame = NSRect(
            x: textX - 2, y: (bounds.height - labelHeight) / 2,
            width: Self.textWidth(shownText) + 4, height: labelHeight)
        cross.frame = NSRect(x: 1, y: (bounds.height - 12) / 2, width: Self.closeWidth - 1, height: 12)
    }

    // MARK: Pointer

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) { setHovering(true) }
    override func mouseExited(with event: NSEvent) { setHovering(false) }

    /// A hidden mark forgets the pointer, so it does not come back open.
    override var isHidden: Bool {
        didSet {
            if isHidden {
                setHovering(false)
                forgetPointer()
            }
        }
    }

    /// Both parts lose their fill: a mark that goes out under a still pointer hears no exit, and would come back
    /// lit.
    private func forgetPointer() {
        main.forgetPointer()
        close.forgetPointer()
    }

    private func setHovering(_ value: Bool) {
        let wasOpen = isOpen
        hovering = value
        guard isOpen != wasOpen else { return }
        needsLayout = true
        onOpenChanged?()
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // Between the parts there is nothing, but the mark's own frame takes its clicks.
    override func mouseDown(with event: NSEvent) {}
}

/// One part of the update mark: a fill of white under the pointer, and a
/// click when the press ends over it.
private final class MarkPart: NSView {
    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    private let hoverFill: CGFloat
    private var hovering = false

    init(hoverFill: CGFloat) {
        self.hoverFill = hoverFill
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) { setHovering(true, fading: true) }
    override func mouseExited(with event: NSEvent) { setHovering(false, fading: true) }

    override var isHidden: Bool {
        didSet { if isHidden { forgetPointer() } }
    }

    /// The fill goes at once, as when the part is hidden.
    func forgetPointer() { setHovering(false, fading: false) }

    private func setHovering(_ value: Bool, fading: Bool) {
        guard hovering != value, let layer else { return }
        hovering = value
        let color = NSColor.white.withAlphaComponent(value ? hoverFill : 0).cgColor
        Fade.set(layer, "backgroundColor", to: color, fading: fading) { layer.backgroundColor = color }
        onHover?(value)
    }

    /// The text, the dot and the cross are part of the part: a click on them is a click on it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}

    /// The press counts when it ends over the part, as a button's does.
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick?()
    }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }
}
