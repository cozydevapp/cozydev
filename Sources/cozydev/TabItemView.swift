import AppKit
import CozyCore
import TerminalKit

/// One tab in cozydev's tab bar: a slot for plan 4's dot, the name, the
/// shortcut that selects it (or a close button under the pointer), and a
/// thin progress bar along the bottom. Clicks, drags and renames go to the
/// bar, which owns the order.
///
/// On the scene each tab is a small piece of dark glass, the same all day,
/// so that its name reads against dawn, a bright noon or lightning; on the
/// glass row it is only a lighter patch of that row, as in Safari.
final class TabItemView: NSView, NSTextFieldDelegate {
    static let height: CGFloat = 26
    private static let cornerRadius: CGFloat = 7
    private static let dotSlot = NSRect(x: 9, y: 9, width: 8, height: 8)
    private static let trailingSlot: CGFloat = 22
    private static let progressHeight: CGFloat = 2

    let id: Tab.ID
    private(set) var style: TabRowStyle {
        didSet { if style != oldValue { needsDisplay = true } }
    }
    /// How the tab looks when selected on the scene.
    private(set) var look: TabLook {
        didSet { if look != oldValue { needsDisplay = true } }
    }
    weak var bar: TabBarView?

    var title: String = "" {
        didSet {
            guard title != oldValue else { return }
            label.stringValue = title
            toolTip = title
            updateAccessibilityLabel()
        }
    }

    /// What the tab's agent shows in the dot slot. Nothing here animates.
    var dot: TabDot = .none {
        didSet {
            guard dot != oldValue else { return }
            updateDot()
            updateAccessibilityLabel()
        }
    }

    /// The key equivalent that selects this tab, such as ⌘1, or nil.
    var shortcut: String? {
        didSet {
            guard shortcut != oldValue else { return }
            hint.stringValue = shortcut ?? ""
            updateTrailing()
        }
    }

    var isSelected = false {
        didSet {
            guard isSelected != oldValue else { return }
            setAccessibilitySelected(isSelected)
            needsDisplay = true
        }
    }

    var progress: ProgressState? {
        didSet {
            guard progress != oldValue else { return }
            updateProgress()
        }
    }

    /// Whether an indeterminate bar sweeps. Otherwise its segment stands
    /// still in the middle of the track.
    var sweeps = true {
        didSet {
            guard sweeps != oldValue else { return }
            updateProgress()
        }
    }

    private let label = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "")
    /// The tint and the arc of a waiting tab's light, under the name and the dot.
    private let lightLayer = TabLightLayer(cornerRadius: TabItemView.cornerRadius)
    private var answerEnd: Timer?
    /// When the moving answer began, in media time, while it runs.
    private var answerBegin: CFTimeInterval?
    private let closeButton = HoverButton(
        symbol: "xmark", pointSize: 9, weight: .semibold, label: String(localized: "Close Tab"))
    private let progressTrack = CALayer()
    private let progressFill = CALayer()
    /// The ring or disc of a dot; a symbol dot uses `dotSymbol` instead.
    private let dotShape = CAShapeLayer()
    private let dotRing = CAShapeLayer()
    private let dotSymbol = NSImageView()
    private var hovering = false
    /// Set when the pointer came or went, so the next paint fades.
    private var fadeNextPaint = false
    private var field: NSTextField?

    var isRenaming: Bool { field != nil }

    /// The light the tab shows for a wait in it (`TabLightLayer`).
    var light: TabLight = .none {
        didSet {
            guard light != oldValue else { return }
            applyLight()
        }
    }

    /// True while the tab shows a moving answer: its arc turns and it beats.
    private(set) var isAnswering = false

    /// Set by the bar while the tab is dragged.
    var isDragged = false {
        didSet { updateRaise() }
    }

    /// Another row style or look, painted at once.
    func restyle(style: TabRowStyle, look: TabLook) {
        self.style = style
        self.look = look
    }

    /// The colours of the tab and its text come from `paint`, in `updateLayer`.
    init(id: Tab.ID, style: TabRowStyle, look: TabLook) {
        self.id = id
        self.style = style
        self.look = look
        super.init(frame: NSRect(x: 0, y: 0, width: 160, height: Self.height))
        wantsLayer = true
        layer?.cornerRadius = Self.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.addSublayer(lightLayer)

        label.font = .systemFont(ofSize: 12)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.cell?.truncatesLastVisibleLine = true
        addSubview(label)

        hint.font = .systemFont(ofSize: 11)
        hint.alignment = .right
        addSubview(hint)

        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        closeButton.isHidden = true
        addSubview(closeButton)

        progressTrack.isHidden = true
        progressTrack.masksToBounds = true
        progressTrack.addSublayer(progressFill)
        layer?.addSublayer(progressTrack)

        for shape in [dotShape, dotRing] {
            shape.frame = Self.dotSlot
            shape.isHidden = true
            layer?.addSublayer(shape)
        }
        dotSymbol.frame = Self.dotSlot
        dotSymbol.imageScaling = .scaleProportionallyDown
        dotSymbol.isHidden = true
        // The tab's label says what the dot means; VoiceOver should not also say "image".
        dotSymbol.setAccessibilityElement(false)
        addSubview(dotSymbol)

        setAccessibilityRole(.radioButton)
        setAccessibilitySubrole(.tabButtonSubrole)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        answerEnd?.invalidate()
        settleEnd?.invalidate()
    }

    // MARK: Look

    override var wantsUpdateLayer: Bool { true }

    /// What a tab looks like in one state: its fill, its edge, its name and
    /// shortcut, and whether the text has a soft shadow to read on the sky.
    private struct Paint {
        var fill: NSColor
        var edge: NSColor
        var edgeWidth: CGFloat = 0.5
        var text: NSColor
        var hint: NSColor
        var shadow = false
    }

    private static func white(_ alpha: CGFloat) -> NSColor { NSColor.white.withAlphaComponent(alpha) }

    /// The tab as it is now: on the scene by `look` (`TabLook`), on the glass
    /// row as a lighter patch of the row. With Reduce Transparency the glass
    /// on the scene is all but solid.
    private var paint: Paint {
        Self.paint(style: style, look: look, selected: isSelected, hovering: hovering)
    }

    /// An unselected tab's glass at rest, in this style and look: the update
    /// mark sits in the same glass.
    static func restingFill(style: TabRowStyle, look: TabLook) -> NSColor {
        paint(style: style, look: look, selected: false, hovering: false).fill
    }

    private static func paint(style: TabRowStyle, look: TabLook, selected isSelected: Bool, hovering: Bool) -> Paint {
        let white = Self.white
        if style == .glassRow {
            return isSelected
                ? Paint(fill: white(0.165), edge: white(0.13), text: .white, hint: white(0.5))
                : Paint(fill: white(hovering ? 0.09 : 0.055), edge: .clear, text: white(0.72), hint: white(0.38))
        }
        let solid = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let dark = NSColor(srgbRed: 0.043, green: 0.059, blue: 0.165, alpha: solid ? 0.94 : 0.55)
        let darkFill = hovering ? dark.blended(withFraction: 0.25, of: .white) ?? dark : dark
        let other = Paint(fill: darkFill, edge: white(0.11), text: white(0.72), hint: white(0.38))
        switch look {
        case .lighter:
            if isSelected {
                return Paint(fill: NSColor(srgbRed: 0.27, green: 0.33, blue: 0.62, alpha: solid ? 0.97 : 0.88),
                             edge: white(0.38), text: .white, hint: white(0.6))
            }
            return Paint(fill: darkFill, edge: white(0.11), text: white(0.6), hint: white(0.32))
        case .light:
            guard isSelected else { return other }
            let ink = NSColor(srgbRed: 0.07, green: 0.09, blue: 0.22, alpha: 1)
            return Paint(fill: white(solid ? 0.95 : 0.86), edge: .clear, edgeWidth: 0, text: ink,
                         hint: ink.withAlphaComponent(0.5))
        case .outline:
            guard isSelected else { return other }
            return Paint(fill: NSColor(srgbRed: 0.165, green: 0.192, blue: 0.376, alpha: solid ? 0.96 : 0.69),
                         edge: white(0.8), edgeWidth: 1.5, text: .white, hint: white(0.6))
        case .clear:
            // No glass at all: the sky shows through every tab as it does at
            // night, the selected one a faint light veil with a clearer edge.
            if isSelected {
                return Paint(fill: white(solid ? 0.3 : 0.16), edge: white(0.55), text: .white, hint: white(0.7),
                             shadow: true)
            }
            return Paint(fill: white(hovering ? 0.1 : 0), edge: white(0.28), text: white(0.85), hint: white(0.55),
                         shadow: true)
        case .nameOnly:
            if isSelected {
                return Paint(fill: NSColor(srgbRed: 0.043, green: 0.059, blue: 0.165, alpha: solid ? 0.95 : 0.75),
                             edge: white(0.22), text: .white, hint: white(0.5))
            }
            return Paint(fill: hovering ? white(0.12) : .clear, edge: .clear, edgeWidth: 0, text: white(0.9),
                         hint: white(0.6), shadow: true)
        }
    }

    private static let textShadow: NSShadow = {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.6)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = .zero
        return shadow
    }()

    override func updateLayer() {
        let paint = paint
        // The pointer coming or going fades the tab; anything else, such as
        // a new selection, changes it at once.
        let fading = fadeNextPaint
        fadeNextPaint = false
        if let layer {
            let fill = paint.fill.cgColor, edge = paint.edge.cgColor
            Fade.set(layer, "backgroundColor", to: fill, fading: fading) { layer.backgroundColor = fill }
            Fade.set(layer, "borderColor", to: edge, fading: fading) { layer.borderColor = edge }
            layer.borderWidth = paint.edgeWidth
        }
        label.textColor = paint.text
        hint.textColor = paint.hint
        closeButton.restingTint = paint.text
        let shadow = paint.shadow ? Self.textShadow : nil
        label.shadow = shadow
        hint.shadow = shadow
        progressTrack.backgroundColor = NSColor.labelColor.withAlphaComponent(0.12).cgColor
        progressFill.backgroundColor = progressColor.cgColor
        applyDotColors()
    }

    // MARK: Dot

    private var dotColor: NSColor {
        switch dot {
        case .none: return .clear
        case .working: return .systemBlue
        case .asking, .urgent: return .systemOrange
        case .done: return .systemGreen
        case .failed: return .systemRed
        }
    }

    private static func symbolName(for kind: ToolKind) -> String? {
        switch kind {
        case .none: return nil
        case .command: return "terminal"
        case .edit: return "pencil"
        case .read: return "doc.text"
        case .web: return "globe"
        case .other: return "ellipsis"
        }
    }

    private func updateDot() {
        let slot = CGRect(origin: .zero, size: Self.dotSlot.size)
        // Hiding is inside the transaction too, so a sublayer does not fade.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dotShape.isHidden = true
        dotRing.isHidden = true
        dotSymbol.isHidden = true
        switch dot {
        case .none:
            break
        case .working(let kind):
            if let name = Self.symbolName(for: kind) {
                showSymbol(name, weight: .regular)
            } else {
                // A ring, 1.5 pt, drawn inside the slot.
                dotShape.path = CGPath(ellipseIn: slot.insetBy(dx: 0.75, dy: 0.75), transform: nil)
                dotShape.lineWidth = 1.5
                dotShape.isHidden = false
            }
        case .asking, .urgent:
            dotShape.path = CGPath(ellipseIn: slot.insetBy(dx: 1, dy: 1), transform: nil)
            dotShape.lineWidth = 0
            dotShape.isHidden = false
            if dot == .urgent {
                // The disc has radius 3 (the slot inset by 1). The ring's
                // path is at radius 4.5, so its 1 pt stroke spans 4 to 5:
                // 1 pt of space between the disc's edge and the ring.
                dotRing.path = CGPath(ellipseIn: slot.insetBy(dx: -0.5, dy: -0.5), transform: nil)
                dotRing.lineWidth = 1
                dotRing.fillColor = nil
                dotRing.isHidden = false
            }
        case .done:
            showSymbol("checkmark", weight: .bold)
        case .failed:
            showSymbol("xmark", weight: .bold)
        }
        CATransaction.commit()
        applyDotColors()
    }

    private func showSymbol(_ name: String, weight: NSFont.Weight) {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        dotSymbol.image = image?.withSymbolConfiguration(.init(pointSize: 8, weight: weight))
        dotSymbol.isHidden = false
    }

    /// The system colours are dynamic; a layer takes them as the view's
    /// appearance resolves them, so they are resolved with it current, here
    /// as in `updateLayer`, which calls this again when the appearance changes.
    private func applyDotColors() {
        var color = NSColor.clear.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { color = self.dotColor.cgColor }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        switch dot {
        case .working(.none):
            dotShape.strokeColor = color
            dotShape.fillColor = nil
        case .asking, .urgent:
            dotShape.fillColor = color
            dotShape.strokeColor = nil
            dotRing.strokeColor = color
        default:
            break
        }
        CATransaction.commit()
        dotSymbol.contentTintColor = dotColor
    }

    private var dotAccessibilityText: String? {
        switch dot {
        case .none: return nil
        case .working: return String(localized: "Working")
        case .asking: return String(localized: "Waiting for you")
        case .urgent: return String(localized: "Urgent")
        case .done: return String(localized: "Done")
        case .failed: return String(localized: "Failed")
        }
    }

    private func updateAccessibilityLabel() {
        if let state = dotAccessibilityText {
            setAccessibilityLabel("\(title), \(state)")
        } else {
            setAccessibilityLabel(title)
        }
    }

    override func layout() {
        super.layout()
        let oldSize = lightLayer.bounds.size
        lightLayer.fit(bounds)
        // The heartbeat's frames are built for one size; a tab that changes
        // size in its answer, or whose animation AppKit dropped, joins it
        // again where it is now.
        if let answerBegin, bounds.size != oldSize || layer?.animation(forKey: Self.heartbeatKey) == nil {
            addHeartbeat(begin: answerBegin)
        }
        let leading = Self.dotSlot.maxX + 6
        let trailing = Self.trailingSlot + 6
        let labelHeight: CGFloat = 16
        label.frame = NSRect(
            x: leading, y: (bounds.height - labelHeight) / 2,
            width: max(0, bounds.width - leading - trailing), height: labelHeight)
        hint.frame = NSRect(
            x: bounds.width - Self.trailingSlot - 6, y: (bounds.height - 14) / 2,
            width: Self.trailingSlot, height: 14)
        closeButton.frame = NSRect(x: bounds.width - 22, y: (bounds.height - 16) / 2, width: 16, height: 16)
        if let field {
            field.frame = NSRect(x: 4, y: (bounds.height - 20) / 2, width: bounds.width - 8, height: 20)
        }
        let oldTrackWidth = progressTrack.bounds.width
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        progressTrack.frame = NSRect(
            x: Self.cornerRadius, y: 0,
            width: max(0, bounds.width - 2 * Self.cornerRadius), height: Self.progressHeight)
        layoutProgressFill()
        CATransaction.commit()
        // The sweep runs across the track, so it starts again only when the
        // track's width has changed, not on every layout.
        if progressTrack.bounds.width != oldTrackWidth { startSweep() }
    }

    /// The close button replaces the shortcut while the pointer is over the
    /// tab.
    private func updateTrailing() {
        closeButton.isHidden = !hovering || isRenaming
        hint.isHidden = hovering || isRenaming || shortcut == nil
    }

    // MARK: Progress

    private var progressColor: NSColor {
        switch progress {
        case .error: return .systemRed
        case .paused: return .systemYellow
        default: return .controlAccentColor
        }
    }

    /// The fraction filled, or nil when the program gave no percentage.
    private var progressFraction: CGFloat? {
        switch progress {
        case .set(let p): return CGFloat(min(max(p, 0), 100)) / 100
        case .error(let p?), .paused(let p?): return CGFloat(min(max(p, 0), 100)) / 100
        case .error(nil), .paused(nil): return 1
        case .indeterminate, nil: return nil
        }
    }

    private func updateProgress() {
        progressTrack.isHidden = progress == nil
        progressFill.backgroundColor = progressColor.cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layoutProgressFill()
        CATransaction.commit()
        startSweep()
    }

    /// Without a percentage, a short segment sweeps across. Core Animation
    /// runs it in the render server, so it costs the app nothing per frame,
    /// but it still has the window composited for every frame it runs. A
    /// thin bar needs no more than the scene's 24 frames a second [mitt], so
    /// it does not keep a 120 Hz display compositing at full rate. It sweeps
    /// only while the window's scene moves; otherwise the segment stands
    /// still in the middle of the track.
    private func startSweep() {
        progressFill.removeAnimation(forKey: "sweep")
        guard progress == .indeterminate, progressTrack.bounds.width > 0 else { return }
        guard sweeps else { return }
        let sweep = CABasicAnimation(keyPath: "position.x")
        sweep.fromValue = -progressFill.bounds.width / 2
        sweep.toValue = progressTrack.bounds.width + progressFill.bounds.width / 2
        sweep.duration = 1.5
        sweep.repeatCount = .infinity
        sweep.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 24, preferred: 24)
        progressFill.add(sweep, forKey: "sweep")
    }

    private func layoutProgressFill() {
        let width = progressTrack.bounds.width
        let height = progressTrack.bounds.height
        if let fraction = progressFraction {
            progressFill.frame = NSRect(x: 0, y: 0, width: width * fraction, height: height)
        } else {
            let segment = width * 0.3
            let x = sweeps ? 0 : (width - segment) / 2
            progressFill.frame = NSRect(x: x, y: 0, width: segment, height: height)
        }
    }

    // MARK: Light

    private static let heartbeatKey = "heartbeat"

    /// Shows the tab's light. A faint light eases from wherever the light is shown over `fadeSeconds`: down from
    /// an answer dropped mid-way, or back from a fade-out it interrupts. The heartbeat eases back with it. While
    /// anything eases the tab stays raised and drawn live, as in its answer; with Reduce Motion, or when nothing
    /// is off its place, as at an answer's natural end, it is there at once.
    private func applyLight() {
        answerEnd?.invalidate()
        answerEnd = nil
        let animated = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        switch light {
        case .none:
            stopAnswer(easing: animated)
            lightLayer.hide(animated: animated)
        case .faint(let alarm):
            // The tab is let go only once it is known whether anything eases, so the bar is rasterised once.
            let beat = stopAnswer(easing: animated, deciding: true)
            let settled = lightLayer.settle(alarm, strength: LightTimeline.faintStrength, animated: animated)
            if beat || settled {
                holdAnswering()
            } else {
                setAnswering(false)
            }
        case .answer(let alarm, let start, let still):
            let elapsed = max(0, Date().timeIntervalSince(start))
            let left = LightTimeline.answerSeconds - elapsed
            guard left > 0 else {
                stopAnswer()
                lightLayer.showStill(alarm, strength: LightTimeline.faintStrength)
                return
            }
            if still {
                stopAnswer()
                lightLayer.showStill(alarm, strength: 1)
            } else {
                let begin = CACurrentMediaTime() - elapsed
                lightLayer.showAnswer(alarm, begin: lightLayer.convertTime(begin, from: nil))
                startAnswer(begin: begin)
            }
            // Both end on the faint glow, which stays until the light changes.
            let timer = Timer(timeInterval: left, repeats: false) { [weak self] _ in
                self?.stopAnswer()
                self?.lightLayer.showStill(alarm, strength: LightTimeline.faintStrength)
            }
            // In the common modes, so a window being resized still settles.
            RunLoop.main.add(timer, forMode: .common)
            answerEnd = timer
        }
    }

    private func startAnswer(begin: CFTimeInterval) {
        answerBegin = begin
        addHeartbeat(begin: begin)
        setAnswering(true)
    }

    /// Ends the answer's heartbeat. With `easing` a tab caught mid-beat shrinks back from the scale it has over
    /// `fadeSeconds` rather than snapping, and stays raised and drawn live until it is back. With `deciding` the
    /// caller decides when the tab is let go. Returns whether it eases.
    @discardableResult
    private func stopAnswer(easing: Bool = false, deciding: Bool = false) -> Bool {
        answerBegin = nil
        settleEnd?.invalidate()
        settleEnd = nil
        var eased = false
        if let layer, layer.animation(forKey: Self.heartbeatKey) != nil {
            let shown = layer.presentation()?.transform ?? layer.transform
            layer.removeAnimation(forKey: Self.heartbeatKey)
            if easing, !Self.near(shown, layer.transform) {
                let back = CABasicAnimation(keyPath: "transform")
                back.fromValue = NSValue(caTransform3D: shown)
                back.toValue = NSValue(caTransform3D: layer.transform)
                back.duration = LightTimeline.fadeSeconds
                back.timingFunction = CAMediaTimingFunction(name: .easeOut)
                back.preferredFrameRateRange = TabLightLayer.answerFrameRange
                layer.add(back, forKey: Self.heartbeatKey)
                eased = true
            }
        }
        if deciding {
            return eased
        }
        if eased {
            holdAnswering()
        } else {
            setAnswering(false)
        }
        return eased
    }

    /// Whether two transforms differ by less than a thousandth in scale and a hundredth of a point in place:
    /// a beat that is over leaves nothing to ease.
    private static func near(_ a: CATransform3D, _ b: CATransform3D) -> Bool {
        abs(a.m11 - b.m11) < 1e-3 && abs(a.m22 - b.m22) < 1e-3 && abs(a.m41 - b.m41) < 1e-2 && abs(a.m42 - b.m42) < 1e-2
    }

    /// Ends after an ease back from an answer: the tab is lowered and the bar rasterised again once, when it is over.
    private var settleEnd: Timer?

    /// Keeps the tab answering, raised over its neighbours and the bar drawn live and unclipped, for `fadeSeconds`
    /// while its light or its scale eases back, then lets it go.
    private func holdAnswering() {
        setAnswering(true)
        settleEnd?.invalidate()
        let timer = Timer(timeInterval: LightTimeline.fadeSeconds, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.settleEnd = nil
            if self.answerBegin == nil { self.setAnswering(false) }
        }
        RunLoop.main.add(timer, forMode: .common)
        settleEnd = timer
    }

    private func setAnswering(_ value: Bool) {
        guard isAnswering != value else { return }
        isAnswering = value
        updateRaise()
        bar?.itemAnsweringChanged(self)
    }

    /// An answering or dragged tab lies over its neighbours, so its growth or
    /// its passing is never under them. The layer is raised rather than the
    /// view moved in the hierarchy, which could cost a drag its events.
    private func updateRaise() {
        layer?.zPosition = isAnswering || isDragged ? 1 : 0
    }

    /// The heartbeat scales the tab about its centre, an added animation on
    /// the layer's transform whose model value stays AppKit's. AppKit anchors
    /// a view's layer at its corner, so each frame moves the centre to the
    /// anchor, scales, and moves it back; the frames sample
    /// `LightTimeline.heartbeat` 60 times a second over the answer.
    private func addHeartbeat(begin: CFTimeInterval) {
        guard let layer, bounds.width > 0 else { return }
        let seconds = LightTimeline.answerSeconds
        let cx = (0.5 - layer.anchorPoint.x) * bounds.width
        let cy = (0.5 - layer.anchorPoint.y) * bounds.height
        let frames = Int(seconds * 60)
        let beat = CAKeyframeAnimation(keyPath: "transform")
        beat.values = (0...frames).map { i in
            let scale = 1 + LightTimeline.heartbeat(Double(i) / 60)
            var t = CATransform3DMakeTranslation(cx, cy, 0)
            t = CATransform3DScale(t, scale, scale, 1)
            t = CATransform3DTranslate(t, -cx, -cy, 0)
            return NSValue(caTransform3D: t)
        }
        beat.calculationMode = .linear
        beat.duration = seconds
        beat.beginTime = layer.convertTime(begin, from: nil)
        beat.preferredFrameRateRange = TabLightLayer.answerFrameRange
        layer.add(beat, forKey: Self.heartbeatKey)
    }

    // MARK: Pointer

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self))
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) {
        setHovering(true)
    }

    override func mouseExited(with event: NSEvent) {
        setHovering(false)
    }

    private func setHovering(_ value: Bool) {
        guard hovering != value else { return }
        hovering = value
        updateTrailing()
        fadeNextPaint = true
        needsDisplay = true
    }

    /// The name and the shortcut are part of the tab: a click on them is a
    /// click on the tab. The close button and the rename field take their own.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === label || hit === hint ? self : hit
    }

    // A click selects a tab even in a window that is not yet key, as
    // Safari's tabs do.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        bar?.itemMouseDown(self, event: event)
    }

    override func mouseDragged(with event: NSEvent) {
        bar?.itemMouseDragged(self, event: event)
    }

    override func mouseUp(with event: NSEvent) {
        bar?.itemMouseUp(self, event: event)
    }

    // The middle button closes a tab, as in every browser.
    override func otherMouseUp(with event: NSEvent) {
        guard event.buttonNumber == 2, bounds.contains(convert(event.locationInWindow, from: nil)) else {
            super.otherMouseUp(with: event)
            return
        }
        bar?.itemWantsClose(self)
    }

    override func accessibilityPerformPress() -> Bool {
        bar?.itemWantsSelection(self)
        return true
    }

    @objc private func closeClicked() {
        bar?.itemWantsClose(self)
    }

    // MARK: Renaming

    /// Shows an editable field over the tab with the current name selected.
    func beginRenaming() {
        guard field == nil, let window else { return }
        let field = NSTextField(string: title)
        field.font = .systemFont(ofSize: 12)
        field.alignment = .center
        field.bezelStyle = .roundedBezel
        field.controlSize = .small
        field.lineBreakMode = .byClipping
        field.cell?.isScrollable = true
        field.delegate = self
        field.setAccessibilityLabel(String(localized: "Tab name"))
        self.field = field
        addSubview(field)
        label.isHidden = true
        updateTrailing()
        needsLayout = true
        layoutSubtreeIfNeeded()
        window.makeFirstResponder(field)
        field.currentEditor()?.selectAll(nil)
    }

    /// Ends renaming; the bar hears the new name only when it is kept.
    func endRenaming(keep: Bool) {
        guard let field else { return }
        self.field = nil
        let name = field.stringValue
        field.delegate = nil
        field.removeFromSuperview()
        label.isHidden = false
        updateTrailing()
        bar?.itemDidEndRenaming(self, name: keep ? name : nil)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            endRenaming(keep: true)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            endRenaming(keep: false)
            return true
        default:
            return false
        }
    }

    // Clicking elsewhere keeps the name typed so far, as Finder does.
    func controlTextDidEndEditing(_ notification: Notification) {
        endRenaming(keep: true)
    }
}
