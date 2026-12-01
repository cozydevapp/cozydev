import AppKit
import CozyCore
import TerminalKit

protocol TabBarViewDelegate: AnyObject {
    func tabBar(_ bar: TabBarView, select id: Tab.ID)
    func tabBar(_ bar: TabBarView, close id: Tab.ID)
    func tabBar(_ bar: TabBarView, move id: Tab.ID, to index: Int)
    /// Renaming ended. The name is nil when it was cancelled.
    func tabBar(_ bar: TabBarView, didRename id: Tab.ID, to name: String?)
    func tabBarWantsNewTab(_ bar: TabBarView)
    /// Where the tabs stand in the window may have changed: they were laid
    /// out, one is being dragged, or the row scrolled.
    func tabBarTabsMoved(_ bar: TabBarView)
    /// The update mark's main part was clicked.
    func tabBarWantsUpdate(_ bar: TabBarView)
    /// The update mark's close part was clicked: "Not now".
    func tabBarDismissesUpdate(_ bar: TabBarView)
}

/// cozydev's own tab bar, in the title bar beside the window's buttons
/// (`TabRowLayout` gives the widths). The row scrolls sideways when the tabs
/// would be narrower than their least width, and keeps the selected tab in
/// view. The `+` button follows the last tab, and the empty part after it
/// moves the window. The update mark, when a version waits, sits at the
/// row's right end.
final class TabBarView: NSView {
    /// The title bar's height with a `.unifiedCompact` toolbar on macOS 27,
    /// which centres the window's buttons 20 pt from the top.
    static let height: CGFloat = 40
    private static let spacing = CGFloat(TabRowLayout.spacing)
    private static let plusSize = CGFloat(TabRowLayout.plusSize)
    /// Between the zoom button and the first tab.
    private static let afterButtons: CGFloat = 12
    /// How far the pointer must travel before a press becomes a drag.
    private static let dragThreshold: CGFloat = 4

    weak var delegate: TabBarViewDelegate?
    private(set) var style: TabRowStyle
    private(set) var look: TabLook

    private let scrollView = TabScrollView()
    private let row = TabRowView()
    private let plusButton = HoverButton(
        symbol: "plus", pointSize: 12, weight: .regular, label: String(localized: "New Tab"))
    private let markView: UpdateMarkView
    private var items: [TabItemView] = []
    private var selectedID: Tab.ID?
    private var drag: Drag?

    private struct Drag {
        let item: TabItemView
        /// Where the press began, in the row's coordinates.
        let startX: CGFloat
        /// Where the tab's left edge was then.
        let originX: CGFloat
        var isMoving = false
    }

    init(style: TabRowStyle, look: TabLook) {
        self.style = style
        self.look = look
        markView = UpdateMarkView(style: style, look: look)
        super.init(frame: .zero)
        // The tabs lie on the scene or on dark glass over it, whatever the
        // Mac's own appearance, so their text is always light.
        appearance = NSAppearance(named: .darkAqua)
        // The bar lies on the scene, which changes every frame, so
        // WindowServer would blend each of its dozen layers over it again
        // every frame: 8 to 10 ms/s more in full screen in a storm (M1 Pro,
        // on battery, n = 2). Rasterized, it is one cached bitmap, drawn
        // again only while something in it changes, and costs what the old
        // bar under the title bar did.
        wantsLayer = true
        layer?.shouldRasterize = true

        scrollView.drawsBackground = false
        // The bar lies in the title bar itself; left to itself, the scroll
        // view would push the tabs down by the title bar's height.
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsetsZero
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.horizontalScrollElasticity = .none
        scrollView.verticalScrollElasticity = .none
        scrollView.contentView.drawsBackground = false
        scrollView.documentView = row
        row.bar = self
        addSubview(scrollView)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(rowScrolled), name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView)

        plusButton.target = self
        plusButton.action = #selector(plusClicked)
        addSubview(plusButton)

        markView.isHidden = true
        markView.onUpdate = { [weak self] in
            guard let self else { return }
            delegate?.tabBarWantsUpdate(self)
        }
        markView.onDismiss = { [weak self] in
            guard let self else { return }
            delegate?.tabBarDismissesUpdate(self)
        }
        markView.onOpenChanged = { [weak self] in self?.placeMark() }
        addSubview(markView)

        setAccessibilityRole(.tabGroup)
        setAccessibilityLabel(String(localized: "Tabs"))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: Contents

    /// Shows the tabs in this order with this one selected. Views are kept
    /// per tab, so a tab being renamed or dragged survives the update.
    func show(_ tabs: [Tab], selected: Tab.ID?) {
        let old = items.map(\.id)
        var byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        items = tabs.map { tab in
            let item = byID.removeValue(forKey: tab.id) ?? makeItem(tab.id)
            item.title = tab.displayName
            item.isSelected = tab.id == selected
            return item
        }
        for gone in byID.values {
            if drag?.item === gone { drag = nil }
            // A closed tab's rename is dropped without a word back.
            gone.bar = nil
            gone.endRenaming(keep: false)
            gone.light = .none
            gone.removeFromSuperview()
        }
        updateAnswerDrawing()
        for (i, item) in items.enumerated() {
            item.shortcut = Self.shortcut(position: i, count: items.count)
        }

        let selectionChanged = selectedID != selected
        selectedID = selected
        guard items.map(\.id) != old || selectionChanged else { return }
        if items.count != old.count {
            // Another count means another width for every tab.
            needsLayout = true
            layoutSubtreeIfNeeded()
        } else {
            // While a tab is dragged its neighbours slide into their new
            // places; anything else snaps.
            layoutTabs(animated: drag?.isMoving == true)
        }
        scrollSelectedIntoView()
    }

    /// ⌘1 to ⌘8 on the first eight tabs and ⌘9 on the last, which is the tab
    /// ⌘9 selects. With nine tabs that is ⌘1 to ⌘9 in order.
    private static func shortcut(position: Int, count: Int) -> String? {
        if position == count - 1 && count >= 9 { return "⌘9" }
        if position < 8 { return "⌘\(position + 1)" }
        return nil
    }

    /// Whether indeterminate progress bars sweep: true while the window's
    /// scene moves, so the bars never keep the window compositing when the
    /// scene stands still.
    var sweeps = true {
        didSet {
            guard sweeps != oldValue else { return }
            for item in items { item.sweeps = sweeps }
        }
    }

    /// A new row style and look for the whole bar: every tab is painted again in place, and the tabs, their order, the
    /// selection and what each shows stay as they are.
    func apply(style: TabRowStyle, look: TabLook) {
        guard style != self.style || look != self.look else { return }
        self.style = style
        self.look = look
        for item in items { item.restyle(style: style, look: look) }
        markView.restyle(style: style, look: look)
    }

    /// The mark the row shows; the row makes room for it at once.
    var updateMark: UpdateMark = .none {
        didSet {
            guard updateMark != oldValue else { return }
            markView.mark = updateMark
            needsLayout = true
        }
    }

    /// The form the mark shows in, "full" or "compact", or nil while it shows
    /// none: for the remote's `state`.
    var markFormShown: String? {
        switch rowLayout.markForm {
        case .none: nil
        case .compact: "compact"
        case .full: "full"
        }
    }

    private func makeItem(_ id: Tab.ID) -> TabItemView {
        let item = TabItemView(id: id, style: style, look: look)
        item.sweeps = sweeps
        item.bar = self
        row.addSubview(item)
        return item
    }

    func setProgress(_ progress: ProgressState?, for id: Tab.ID) {
        item(id)?.progress = progress
    }

    func setDot(_ dot: TabDot, for id: Tab.ID) {
        item(id)?.dot = dot
    }

    /// Shows a wait's light on the tab; the same light again changes nothing.
    func setLight(_ light: TabLight, for id: Tab.ID) {
        item(id)?.light = light
    }

    /// True while any tab shows a moving answer.
    var isAnswering: Bool { items.contains { $0.isAnswering } }

    func itemAnsweringChanged(_ item: TabItemView) {
        updateAnswerDrawing()
    }

    /// A rasterized bar would be drawn again into its bitmap on every frame
    /// of an answer, and its scaled text then blurred, so the bar is drawn
    /// live while a tab answers and rasterized again when the answers end.
    ///
    /// The heartbeat grows the tab past its slot, and the first tab past the
    /// row's left edge, where the scroll view clips. While a tab answers in a
    /// row that fits, nothing else lies outside it, so the clip is let go.
    private func updateAnswerDrawing() {
        guard let layer else { return }
        let fits = row.frame.width <= scrollView.contentView.bounds.width
        scrollView.contentView.clipsToBounds = !(isAnswering && fits)
        let rasterize = !isAnswering
        guard layer.shouldRasterize != rasterize else { return }
        layer.shouldRasterize = rasterize
        if rasterize, DeveloperSwitch.isOn(environment: ProcessInfo.processInfo.environment) {
            FileHandle.standardError.write(Data("cozydev: the tab bar's shouldRasterize is on again after the answer\n".utf8))
        }
    }

    func beginRenaming(_ id: Tab.ID) {
        guard let item = item(id) else { return }
        item.scrollToVisible(item.bounds)
        item.beginRenaming()
    }

    var isRenaming: Bool { items.contains { $0.isRenaming } }

    /// The tab's frame in window coordinates, cut to the part that shows. A
    /// tab scrolled out of sight gives a rect no wider than a line at the
    /// edge of the visible row on its side, so whatever points at it points
    /// at the edge it is hidden behind. Nil for a tab the bar does not have.
    func frame(of id: Tab.ID) -> NSRect? {
        guard let item = item(id) else { return nil }
        let visible = item.visibleRect
        if !visible.isEmpty { return item.convert(visible, to: nil) }
        let shown = row.visibleRect
        let edge = item.frame.midX < shown.midX ? shown.minX : shown.maxX
        let line = NSRect(x: edge, y: item.frame.minY, width: 0, height: item.frame.height)
        return row.convert(line, to: nil)
    }

    @objc private func rowScrolled(_ note: Notification) {
        delegate?.tabBarTabsMoved(self)
    }

    private func item(_ id: Tab.ID) -> TabItemView? {
        items.first { $0.id == id }
    }

    // MARK: Layout

    private var rowLayout: TabRowLayout {
        let mark = markView.restWidths
        return TabRowLayout(
            width: Double(bounds.width), leading: Double(leading), count: items.count,
            markFull: Double(mark.full), markCompact: Double(mark.compact))
    }

    private var tabWidth: CGFloat { CGFloat(rowLayout.tabWidth) }

    /// The zoom button's frame in the bar, or nil in full screen, where the
    /// window has no buttons.
    private var zoomButtonFrame: NSRect? {
        guard let window, !window.styleMask.contains(.fullScreen),
              let zoom = window.standardWindowButton(.zoomButton), !zoom.isHidden,
              zoom.window === window
        else { return nil }
        return convert(zoom.convert(zoom.bounds, to: nil), from: nil)
    }

    /// Where the first tab begins: after the window's buttons, or near the
    /// left edge in full screen.
    private var leading: CGFloat {
        zoomButtonFrame.map { $0.maxX + Self.afterButtons } ?? CGFloat(TabRowLayout.trailingInset)
    }

    /// The tabs' middle, level with the window's buttons when they show.
    private var middleY: CGFloat {
        zoomButtonFrame?.midY ?? bounds.midY
    }

    private func slot(_ index: Int) -> NSRect {
        NSRect(
            x: CGFloat(rowLayout.slotX(index)), y: (middleY - TabItemView.height / 2).rounded(),
            width: tabWidth, height: TabItemView.height)
    }

    override func layout() {
        super.layout()
        let layout = rowLayout
        scrollView.frame = NSRect(x: leading, y: 0, width: CGFloat(layout.visibleWidth), height: bounds.height)
        row.frame = NSRect(x: 0, y: 0, width: CGFloat(layout.rowWidth), height: bounds.height)
        plusButton.frame = NSRect(
            x: scrollView.frame.maxX + Self.spacing, y: (middleY - Self.plusSize / 2).rounded(),
            width: Self.plusSize, height: Self.plusSize)
        layoutTabs(animated: false)
        placeMark(layout)
        if drag == nil { scrollSelectedIntoView() }
        updateAnswerDrawing()
    }

    /// The mark at the row's right end, level with the tabs, in the form the
    /// row has room for; open under the pointer, it grows to the left over
    /// the empty part, and the tabs stay where they are.
    private func placeMark(_ layout: TabRowLayout? = nil) {
        let layout = layout ?? rowLayout
        markView.form = layout.markForm
        markView.isHidden = layout.markForm == .none
        guard layout.markForm != .none else { return }
        let grow = markView.isOpen ? UpdateMarkView.closeWidth : 0
        markView.frame = NSRect(
            x: CGFloat(layout.markX) - grow, y: (middleY - UpdateMarkView.height / 2).rounded(),
            width: CGFloat(layout.markWidth) + grow, height: UpdateMarkView.height)
    }

    /// The window entered or left full screen, where its buttons go away.
    func windowButtonsMoved() {
        needsLayout = true
    }

    /// The rasterized bar follows the screen's pixels, so its text stays
    /// sharp on a Retina screen and is not drawn twice too large on another.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        layer?.rasterizationScale = window?.backingScaleFactor ?? 2
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layer?.rasterizationScale = window?.backingScaleFactor ?? 2
    }

    private func layoutTabs(animated: Bool) {
        if !animated {
            for (i, item) in items.enumerated() where item !== drag?.item {
                item.frame = slot(i)
            }
            delegate?.tabBarTabsMoved(self)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            for (i, item) in items.enumerated() where item !== drag?.item {
                item.animator().frame = slot(i)
            }
        } completionHandler: { [weak self] in
            guard let self else { return }
            delegate?.tabBarTabsMoved(self)
        }
    }

    private func scrollSelectedIntoView() {
        guard let selectedID, let item = item(selectedID) else { return }
        row.scrollToVisible(item.frame)
    }

    // MARK: Pointer

    override var mouseDownCanMoveWindow: Bool { false }

    /// The empty part of the bar moves the window, and a double-click there
    /// does what the user set for title bars.
    func emptyAreaMouseDown(_ event: NSEvent) {
        guard let window else { return }
        if event.clickCount == 2 {
            titleBarDoubleClick(window)
        } else {
            window.performDrag(with: event)
        }
    }

    override func mouseDown(with event: NSEvent) {
        emptyAreaMouseDown(event)
    }

    /// The frame the window had before the last double-click filled the
    /// screen, for the next one to put back.
    private var frameBeforeFill: NSRect?

    /// Minimise, nothing, or by default fill the screen and back
    /// (`TitleBarFill`), as the title bar's double-click does on macOS 15
    /// and later, where Fill is the default and the key is then absent.
    private func titleBarDoubleClick(_ window: NSWindow) {
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize":
            window.performMiniaturize(nil)
        case "None":
            break
        default:
            // A full-screen window has no frame of its own to change.
            guard !window.styleMask.contains(.fullScreen), let visible = window.screen?.visibleFrame else { return }
            let step = TitleBarFill.toggle(frame: window.frame, visible: visible, before: frameBeforeFill)
            frameBeforeFill = step.before
            window.setFrame(step.frame, display: true, animate: true)
        }
    }

    func itemMouseDown(_ item: TabItemView, event: NSEvent) {
        guard !item.isRenaming else { return }
        if event.clickCount == 2 {
            drag = nil
            beginRenaming(item.id)
            return
        }
        delegate?.tabBar(self, select: item.id)
        let x = row.convert(event.locationInWindow, from: nil).x
        drag = Drag(item: item, startX: x, originX: item.frame.minX)
    }

    func itemMouseDragged(_ item: TabItemView, event: NSEvent) {
        guard var drag, drag.item === item else { return }
        let x = row.convert(event.locationInWindow, from: nil).x
        if !drag.isMoving {
            guard abs(x - drag.startX) >= Self.dragThreshold else { return }
            drag.isMoving = true
            // The dragged tab rides above its neighbours.
            item.isDragged = true
        }
        self.drag = drag

        let maxX = max(0, row.bounds.width - item.frame.width)
        let left = min(max(drag.originX + x - drag.startX, 0), maxX)
        item.frame.origin.x = left
        delegate?.tabBarTabsMoved(self)

        // The tab takes the place its centre is over; its neighbours make
        // room as it passes them.
        let target = rowLayout.index(forLeft: Double(left))
        if let current = items.firstIndex(where: { $0 === item }), current != target {
            delegate?.tabBar(self, move: item.id, to: target)
        }
        row.autoscroll(with: event)
    }

    func itemMouseUp(_ item: TabItemView, event: NSEvent) {
        guard let drag, drag.item === item else { return }
        self.drag = nil
        if drag.isMoving {
            layoutTabs(animated: true)
            item.isDragged = false
        }
        scrollSelectedIntoView()
    }

    func itemWantsSelection(_ item: TabItemView) {
        delegate?.tabBar(self, select: item.id)
    }

    func itemWantsClose(_ item: TabItemView) {
        delegate?.tabBar(self, close: item.id)
    }

    func itemDidEndRenaming(_ item: TabItemView, name: String?) {
        delegate?.tabBar(self, didRename: item.id, to: name)
    }

    @objc private func plusClicked() {
        delegate?.tabBarWantsNewTab(self)
    }
}

/// The row inside the scroll view that holds the tabs. Its empty parts move
/// the window like the rest of the bar.
private final class TabRowView: NSView {
    weak var bar: TabBarView?

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        bar?.emptyAreaMouseDown(event)
    }
}

/// A sideways scroll view that a plain mouse wheel scrolls too: a vertical
/// wheel turn moves the row sideways, as in Safari's tab bar.
private final class TabScrollView: NSScrollView {
    override var mouseDownCanMoveWindow: Bool { false }

    override func scrollWheel(with event: NSEvent) {
        guard abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
              let document = documentView else {
            super.scrollWheel(with: event)
            return
        }
        let maxX = max(0, document.frame.width - contentView.bounds.width)
        var origin = contentView.bounds.origin
        origin.x = min(max(origin.x - event.scrollingDeltaY, 0), maxX)
        contentView.scroll(to: origin)
        reflectScrolledClipView(contentView)
    }
}
