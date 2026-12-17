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
    /// The panel beside an app's window; the sender's `representedObject` is the app's bundle id.
    func chooseScenePanel(_ sender: Any?)
    /// That app's window and the scene side by side; the sender's `representedObject` is the app's bundle id.
    func putSceneSideBySide(_ sender: Any?)
    /// The window side by side moved, put back where it stood.
    func putSideBySideBack(_ sender: Any?)
    /// The scene as the desktop background; the sender's `representedObject` is a screen's display UUID, or nil for
    /// every screen.
    func chooseSceneBackground(_ sender: Any?)
}

/// The scene's places outside the terminal as menu items: the menu bar icon's Scene and the main menu's Scene menu
/// are filled by the same items, anew each time they open.
enum SurfaceMenu {
    /// The main menu's Scene menu, which the app delegate fills as it opens.
    static let menuIdentifier = NSUserInterfaceItemIdentifier("cozydev.scene")
    /// Beside a Window's own menu, filled by the app delegate as it opens from the window list's latest answer.
    static let panelMenuIdentifier = NSUserInterfaceItemIdentifier("cozydev.scene.panel")

    /// Side by side's two items, when it is offered: the app it would put beside the scene, if there is one, and the
    /// name of the app whose window it can put back, while one is kept.
    struct SideBySideItems {
        var app: (id: String, name: String)?
        var back: String?
    }

    /// The spots of the window, in the order the menu shows them.
    private static let spots: [(SurfaceChoice.Spot, String)] = [
        (.corner, String(localized: "Corner")), (.left, String(localized: "Left Half")),
        (.right, String(localized: "Right Half")), (.full, String(localized: "Full Screen")),
    ]

    /// Fills `menu` with the places as the host's choice stands: the chosen one ticked, and under a theme that is no
    /// glyph theme every place greyed below one line that says why. Off can always be chosen, so a kept place can be
    /// let go of under any theme.
    ///
    /// `screens` are the connected screens by display UUID and name, which Desktop Background lists.
    static func fill(
        _ menu: NSMenu, host: SurfaceHost, screens: [(id: String, name: String)], sideBySide: SideBySideItems? = nil,
        target: AnyObject
    ) {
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

        let panel = NSMenuItem(title: String(localized: "Beside a Window"), action: nil, keyEquivalent: "")
        panel.state = choice.place == .panel ? .on : .off
        panel.isEnabled = glyphs
        let appsMenu = NSMenu(title: String(localized: "Beside a Window"))
        appsMenu.identifier = panelMenuIdentifier
        appsMenu.delegate = target as? NSMenuDelegate
        panel.submenu = appsMenu
        menu.addItem(panel)

        let background = NSMenuItem(title: String(localized: "Desktop Background"), action: nil, keyEquivalent: "")
        background.state = choice.place == .background ? .on : .off
        background.isEnabled = glyphs
        let screensMenu = NSMenu(title: String(localized: "Desktop Background"))
        screensMenu.autoenablesItems = false
        let all = NSMenuItem(
            title: String(localized: "All Screens"), action: #selector(SurfaceMenuActions.chooseSceneBackground(_:)),
            keyEquivalent: "")
        all.target = target
        all.state = choice.place == .background && choice.screens == nil ? .on : .off
        all.isEnabled = glyphs
        screensMenu.addItem(all)
        for screen in screens {
            let item = NSMenuItem(
                title: screen.name, action: #selector(SurfaceMenuActions.chooseSceneBackground(_:)), keyEquivalent: "")
            item.target = target
            item.representedObject = screen.id
            item.state = choice.place == .background && choice.screens?.contains(screen.id) == true ? .on : .off
            item.isEnabled = glyphs
            screensMenu.addItem(item)
        }
        background.submenu = screensMenu
        menu.addItem(background)

        guard let sideBySide, sideBySide.app != nil || sideBySide.back != nil else { return }
        menu.addItem(.separator())
        if let app = sideBySide.app {
            let side = NSMenuItem(
                title: String(localized: "Put \(app.name) and the Scene Side by Side"),
                action: #selector(SurfaceMenuActions.putSceneSideBySide(_:)), keyEquivalent: "")
            side.target = target
            side.representedObject = app.id
            side.isEnabled = glyphs
            menu.addItem(side)
        }
        if let name = sideBySide.back {
            let back = NSMenuItem(
                title: String(localized: "Put \(name) Back"), action: #selector(SurfaceMenuActions.putSideBySideBack(_:)),
                keyEquivalent: "")
            back.target = target
            menu.addItem(back)
        }
    }

    /// Fills Beside a Window's menu: the apps with a window on screen, known terminals first, the chosen one ticked;
    /// one disabled line when the window list gives no frames, and one when it shows no app yet.
    static func fillApps(
        _ menu: NSMenu, apps: [(id: String, name: String)], gaveFrames: Bool, choice: SurfaceChoice, enabled: Bool,
        target: AnyObject
    ) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        guard gaveFrames else {
            let why = NSMenuItem(
                title: String(localized: "macOS gives no window positions: the scene cannot follow a window"),
                action: nil, keyEquivalent: "")
            why.isEnabled = false
            menu.addItem(why)
            return
        }
        if apps.isEmpty {
            let none = NSMenuItem(title: String(localized: "No App Has a Window Open"), action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        }
        for app in apps {
            let item = NSMenuItem(
                title: app.name, action: #selector(SurfaceMenuActions.chooseScenePanel(_:)), keyEquivalent: "")
            item.target = target
            item.representedObject = app.id
            item.state = choice.place == .panel && choice.app == app.id ? .on : .off
            item.isEnabled = enabled
            menu.addItem(item)
        }
    }
}
