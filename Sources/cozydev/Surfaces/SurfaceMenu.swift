import AppKit
import CozyCore

/// The actions of the scene's menu, answered by the app delegate.
@objc protocol SurfaceMenuActions {
    /// No place outside the terminal.
    func chooseSceneOff(_ sender: Any?)
    /// The scene in a window of its own; the sender's `representedObject` is the spot's raw value.
    func chooseSceneWindow(_ sender: Any?)
    /// The window kept above other apps' windows, or not.
    func toggleSceneOnTop(_ sender: Any?)
}

/// The scene's places outside the terminal as menu items: the menu bar icon's Scene and the main menu's Scene menu
/// are filled by the same items, anew each time they open. Tasks 7 to 9 add the panel and the background here.
enum SurfaceMenu {
    /// The main menu's Scene menu, which the app delegate fills as it opens.
    static let menuIdentifier = NSUserInterfaceItemIdentifier("cozydev.scene")

    /// The spots of the window, in the order the menu shows them.
    private static let spots: [(SurfaceChoice.Spot, String)] = [
        (.corner, String(localized: "Corner")), (.left, String(localized: "Left Half")),
        (.right, String(localized: "Right Half")), (.full, String(localized: "Full Screen")),
    ]

    /// Fills `menu` with the places as the host's choice stands: the chosen one ticked, and under a theme that is no
    /// glyph theme every place greyed below one line that says why. Off can always be chosen, so a kept place can be
    /// let go of under any theme.
    static func fill(_ menu: NSMenu, host: SurfaceHost, target: AnyObject) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        let choice = host.choice
        let glyphs = host.showsGlyphs
        if !glyphs {
            let why = NSMenuItem(
                title: String(localized: "The scene outside the terminal needs a glyph theme"), action: nil,
                keyEquivalent: "")
            why.isEnabled = false
            menu.addItem(why)
        }
        let off = NSMenuItem(
            title: String(localized: "Off"), action: #selector(SurfaceMenuActions.chooseSceneOff(_:)), keyEquivalent: "")
        off.target = target
        off.state = choice.place == .off ? .on : .off
        menu.addItem(off)

        let window = NSMenuItem(title: String(localized: "Window"), action: nil, keyEquivalent: "")
        window.state = choice.place == .window ? .on : .off
        window.isEnabled = glyphs
        let spotsMenu = NSMenu(title: String(localized: "Window"))
        spotsMenu.autoenablesItems = false
        for (spot, title) in spots {
            let item = NSMenuItem(
                title: title, action: #selector(SurfaceMenuActions.chooseSceneWindow(_:)), keyEquivalent: "")
            item.target = target
            item.representedObject = spot.rawValue
            item.state = choice.place == .window && choice.spot == spot ? .on : .off
            item.isEnabled = glyphs
            spotsMenu.addItem(item)
        }
        spotsMenu.addItem(.separator())
        let onTop = NSMenuItem(
            title: String(localized: "Keep on Top"), action: #selector(SurfaceMenuActions.toggleSceneOnTop(_:)),
            keyEquivalent: "")
        onTop.target = target
        onTop.state = choice.keepsOnTop ? .on : .off
        // Only a window can be kept on top, and full screen is a space of its own.
        onTop.isEnabled = glyphs && choice.place == .window && choice.spot != .full
        spotsMenu.addItem(onTop)
        window.submenu = spotsMenu
        menu.addItem(window)
    }
}
