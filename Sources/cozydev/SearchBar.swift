// The behaviour follows Ghostty's own search overlay (SurfaceSearchOverlay in
// macos/Sources/Ghostty/Surface View/SurfaceView.swift, and the needle
// debounce in SurfaceView_AppKit.swift), at the tag in ghostty/VERSION.
// Ghostty is MIT licensed; see THIRD_PARTY_NOTICES.md.
import AppKit
import CozyCore

protocol SearchBarDelegate: AnyObject {
    /// Runs one of Ghostty's binding actions on the bar's terminal.
    func searchBar(_ bar: SearchBar, perform action: String)
    /// Esc or the close button.
    func searchBarWantsToClose(_ bar: SearchBar)
}

/// The find bar at the top right of a terminal. Ghostty does the searching
/// and the highlighting; the bar sends it the text and the navigation, and
/// shows the counter Ghostty reports back.
final class SearchBar: NSView, NSTextFieldDelegate {
    weak var delegate: SearchBarDelegate?

    private let field = NSTextField()
    private let counter = NSTextField(labelWithString: "")
    private var selected: Int?
    private var total: Int?

    /// The text Ghostty last searched for, so the same text is not sent twice.
    private var sentNeedle: String?
    /// A short needle waits a moment: searching for one or two characters
    /// costs Ghostty the most and is mostly a step on the way to more.
    private var pendingNeedle: DispatchWorkItem?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func build() {
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 0.5
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        self.shadow = shadow
        setAccessibilityRole(.group)
        setAccessibilityLabel(String(localized: "Find"))

        field.placeholderString = String(localized: "Find")
        field.bezelStyle = .roundedBezel
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.delegate = self
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.cell?.usesSingleLineMode = true
        field.setAccessibilityLabel(String(localized: "Find"))

        counter.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        counter.textColor = .secondaryLabelColor
        counter.alignment = .right

        // Ghostty's order and meaning: up is the next match, further back in
        // the scrollback, and down the previous one.
        let next = button("chevron.up", String(localized: "Next Match"), #selector(nextMatch))
        let previous = button("chevron.down", String(localized: "Previous Match"), #selector(previousMatch))
        let close = button("xmark", String(localized: "Close"), #selector(closeBar))

        let row = NSStackView(views: [field, counter, next, previous, close])
        row.orientation = .horizontal
        row.spacing = 4
        row.edgeInsets = NSEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            field.widthAnchor.constraint(equalToConstant: 180),
            counter.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
    }

    private func button(_ symbol: String, _ label: String, _ action: Selector) -> NSButton {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage()
        let button = NSButton(image: image, target: self, action: action)
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.widthAnchor.constraint(equalToConstant: 22).isActive = true
        return button
    }

    // A plain, nearly opaque panel: cheaper than a blur over the scene, and
    // it reads the same over any of it.
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.96).cgColor
        layer?.borderColor = NSColor.separatorColor.cgColor
    }

    // MARK: What Ghostty reports

    func setSelected(_ value: Int?) {
        selected = value
        counter.stringValue = SearchCounter.text(selected: selected, total: total)
    }

    func setTotal(_ value: Int?) {
        total = value
        counter.stringValue = SearchCounter.text(selected: selected, total: total)
    }

    // MARK: Focus

    /// Puts the cursor in the field with its text selected, ready to be
    /// typed over, as ⌘F does in any Mac app.
    func focus() {
        window?.makeFirstResponder(field)
        field.currentEditor()?.selectAll(nil)
    }

    /// True while the field is being typed in.
    var hasFocus: Bool {
        guard let editor = field.currentEditor() else { return false }
        return window?.firstResponder === editor
    }

    // MARK: The needle

    /// Sets the text as if typed, for Ghostty's "use selection for find".
    func setNeedle(_ text: String) {
        field.stringValue = text
        needleChanged()
    }

    func controlTextDidChange(_ notification: Notification) {
        needleChanged()
    }

    private func needleChanged() {
        pendingNeedle?.cancel()
        pendingNeedle = nil
        let needle = field.stringValue
        if needle.isEmpty || needle.count >= 3 {
            send(needle)
            return
        }
        let work = DispatchWorkItem { [weak self] in self?.send(needle) }
        pendingNeedle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    /// Sends a waiting needle now, before a navigation that needs it.
    private func flushNeedle() {
        guard pendingNeedle != nil else { return }
        pendingNeedle?.cancel()
        pendingNeedle = nil
        send(field.stringValue)
    }

    private func send(_ needle: String) {
        pendingNeedle = nil
        guard needle != sentNeedle else { return }
        sentNeedle = needle
        delegate?.searchBar(self, perform: "search:\(needle)")
    }

    // MARK: Keys and buttons

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertLineBreak(_:)):
            // Return goes to the next match, ⇧Return to the previous one.
            if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                previousMatch()
            } else {
                nextMatch()
            }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            closeBar()
            return true
        default:
            return false
        }
    }

    @objc func nextMatch() {
        flushNeedle()
        delegate?.searchBar(self, perform: "navigate_search:next")
    }

    @objc func previousMatch() {
        flushNeedle()
        delegate?.searchBar(self, perform: "navigate_search:previous")
    }

    @objc private func closeBar() {
        pendingNeedle?.cancel()
        pendingNeedle = nil
        delegate?.searchBarWantsToClose(self)
    }
}
