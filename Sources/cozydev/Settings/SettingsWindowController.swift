import AppKit
import CozyCore
import SwiftUI

/// The settings window: a pane a tab in the toolbar, each a SwiftUI form in its own hosting controller. Everything is
/// made at the first `show(pane:)`; the window is kept when closed, and its model hears nothing until it opens again.
/// The title is the selected pane's name, and the selected pane is kept under `SettingsPane.key` through the store,
/// so a run with its own state keeps it to itself.
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    /// The panes, in the toolbar's order.
    static let panes: [SettingsPane] = [.scene, .text, .look, .tabs, .claude]

    private let model: SettingsModel
    /// The Look pane's, which is told when that pane is shown and when it is no longer.
    let look: LookModel
    private let tabs = SettingsTabs()
    /// Hears cozydev become active while the window is open, to read Claude Code's settings again when its pane is
    /// the one showing: they may have been changed in another app meanwhile.
    private var activation: NSObjectProtocol?

    init(model: SettingsModel, look: LookModel) {
        self.model = model
        self.look = look
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: SettingsLayout.width, height: 200),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .preference
        super.init(window: window)
        tabs.tabStyle = .toolbar
        for pane in Self.panes {
            let host = NSHostingController(rootView: Self.view(for: pane, model: model, look: look))
            host.sizingOptions = [.preferredContentSize]
            host.title = pane.name
            let item = NSTabViewItem(viewController: host)
            item.identifier = pane.rawValue
            item.label = pane.name
            item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.name)
            tabs.addTabViewItem(item)
        }
        tabs.onSelect = { [weak self] pane in self?.selected(pane) }
        window.contentViewController = tabs
        window.delegate = self
        model.window = window
        model.placeLinesChanged = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.shownPane == .scene, self.window?.isVisible == true else { return }
                self.fit(animated: true)
            }
        }
        look.linesChanged = { [weak self] in
            // Once SwiftUI has laid out the line that came or went.
            DispatchQueue.main.async {
                guard let self, self.shownPane == .look, self.window?.isVisible == true else { return }
                self.fit(animated: true)
            }
        }
        model.claudeLinesChanged = { [weak self] in
            // Once SwiftUI has laid out the line that came or went.
            DispatchQueue.main.async {
                guard let self, self.shownPane == .claude, self.window?.isVisible == true else { return }
                self.fit(animated: true)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func view(for pane: SettingsPane, model: SettingsModel, look: LookModel) -> AnyView {
        switch pane {
        case .scene: AnyView(ScenePane(model: model))
        case .look: AnyView(LookPane(model: look))
        case .tabs: AnyView(TabsPane(model: model))
        case .claude: AnyView(ClaudePane(model: model))
        case .text: AnyView(TextPane(model: model))
        }
    }

    /// The pane kept from the last time, or the first.
    private var keptPane: SettingsPane {
        model.store.defaults.string(forKey: SettingsPane.key).flatMap(SettingsPane.init(rawValue:))
            .flatMap { Self.panes.contains($0) ? $0 : nil } ?? Self.panes[0]
    }

    /// The window in front on `pane`, or on the pane it was left on; false when the window has no such pane yet.
    @discardableResult
    func show(pane: SettingsPane? = nil) -> Bool {
        let pane = pane ?? keptPane
        guard let index = Self.panes.firstIndex(of: pane), let window else { return false }
        // Opening is coming from closed: a minimized window is not visible either, and is not opened again.
        let opening = activation == nil
        if opening {
            model.start()
            // Counted as open from here, so the Dock icon is back before the window shows.
            defer { onOpenChange?() }
            activation = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                guard let self, self.shownPane == .claude || self.shownPane == .look else { return }
                self.model.readClaude()
            }
        }
        if pane == .claude { model.readClaude() }
        tabs.selectedTabViewItemIndex = index
        // A window that opens on the pane it was left on selects nothing, so the Look pane is told here too.
        if pane == .look { look.show() }
        window.title = pane.name
        fit(animated: !opening)
        if opening { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        return true
    }

    /// The pane selected in the toolbar.
    private var shownPane: SettingsPane? {
        guard tabs.selectedTabViewItemIndex >= 0 else { return nil }
        return (tabs.tabViewItems[tabs.selectedTabViewItemIndex].identifier as? String).flatMap(SettingsPane.init(rawValue:))
    }

    private func selected(_ pane: SettingsPane) {
        if pane == .claude { model.readClaude() }
        // A selection while the window is closed shows nothing; `show` tells the Look pane once it opens.
        if pane == .look, activation != nil { look.show() } else if pane != .look { look.hide() }
        window?.title = pane.name
        if pane != keptPane { model.store.set(pane.rawValue, for: SettingsPane.key) }
        fit(animated: window?.isVisible == true)
    }

    /// The window as tall as the selected pane's rows, its top edge kept where it is.
    private func fit(animated: Bool) {
        guard let window, tabs.selectedTabViewItemIndex >= 0,
              let controller = tabs.tabViewItems[tabs.selectedTabViewItemIndex].viewController
        else { return }
        let width = shownPane?.width ?? SettingsLayout.width
        // The Look pane's line on top comes and goes before SwiftUI has laid it out, so its height is asked of its
        // views as they now stand.
        let height = shownPane == .look
            ? (controller as? NSHostingController<AnyView>)?.sizeThatFits(in: NSSize(width: width, height: 10_000)).height
            : nil
        let content = NSSize(width: width, height: ceil(height ?? controller.view.fittingSize.height))
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: content))
        // The top edge kept, and the middle when the width changes.
        frame.origin = NSPoint(x: window.frame.midX - frame.width / 2, y: window.frame.maxY - frame.height)
        guard frame != window.frame else { return }
        window.setFrame(frame, display: true, animate: animated)
    }

    /// After a reload the person asked for, while the window is open: the rows the file decides are read again.
    func readFileWins() {
        model.readFileWins()
        look.fileChanged()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window?.isVisible == true else { return }
            self.fit(animated: true)
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let activation { NotificationCenter.default.removeObserver(activation) }
        activation = nil
        look.hide()
        model.stop()
        onOpenChange?()
    }

    /// Whether the window is open, from `show` until it closes: an ordinary window, which keeps the Dock icon.
    var isOpen: Bool { activation != nil }
    /// The window opened or closed.
    var onOpenChange: (() -> Void)?
}

/// Tells its window which pane was chosen in the toolbar.
private final class SettingsTabs: NSTabViewController {
    var onSelect: ((SettingsPane) -> Void)?

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        if let id = tabViewItem?.identifier as? String, let pane = SettingsPane(rawValue: id) { onSelect?(pane) }
    }
}

extension SettingsPane {
    /// The pane's name in the toolbar and the window's title.
    var name: String {
        switch self {
        case .scene: String(localized: "Scene")
        case .text: String(localized: "Text")
        case .look: String(localized: "Look")
        case .tabs: String(localized: "Tabs")
        case .claude: String(localized: "Claude Code & Codex")
        }
    }

    var symbol: String {
        switch self {
        case .scene: "sun.max"
        case .text: "textformat"
        case .look: "circle.lefthalf.filled"
        case .tabs: "rectangle.topthird.inset.filled"
        case .claude: "sparkle"
        }
    }

    /// The pane's width in points: the Look pane's own, the sketch's; every other pane the window's.
    var width: CGFloat {
        self == .look ? 640 : SettingsLayout.width
    }
}
