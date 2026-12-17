import AppKit
import CozyCore

/// The actions cozydev's menus send down the responder chain. The window
/// controller answers them for its window, and the app delegate answers the
/// ones that also make sense with no window open.
@objc protocol TerminalMenuActions {
    @objc optional func newWindow(_ sender: Any?)
    @objc optional func newTab(_ sender: Any?)
    @objc optional func closeSelectedTab(_ sender: Any?)
    @objc optional func closeWindow(_ sender: Any?)
    @objc optional func selectPreviousTab(_ sender: Any?)
    @objc optional func selectNextTab(_ sender: Any?)
    @objc optional func renameSelectedTab(_ sender: Any?)
    /// The sender's tag is the tab's number, 1 to 9.
    @objc optional func selectTabByNumber(_ sender: Any?)
    // Copy, Paste and Select All use AppKit's own selectors, so that a text
    // field being typed in (the find bar, a tab's name) takes them first.
    @objc optional func findInTerminal(_ sender: Any?)
    @objc optional func findNextInTerminal(_ sender: Any?)
    @objc optional func findPreviousInTerminal(_ sender: Any?)
    @objc optional func increaseFontSize(_ sender: Any?)
    @objc optional func decreaseFontSize(_ sender: Any?)
    @objc optional func resetFontSize(_ sender: Any?)
    /// The app delegate answers it for every window at once, and titles
    /// the item Pause Motion or Resume Motion.
    @objc optional func toggleMotion(_ sender: Any?)
    /// With the developer switch only: the app delegate shows or hides the
    /// developer view over every window's scene.
    @objc optional func toggleDeveloperView(_ sender: Any?)
    /// cozydev > Themes: the sender's `representedObject` is the theme's id. The app delegate shows it in every
    /// window, ticks the one shown, and greys them all when no pick can be taken.
    @objc optional func chooseTheme(_ sender: Any?)
    /// cozydev > Themes > Make Your Own Theme…: the app delegate sets up the work folder, `~/cozydev-themes`, and
    /// opens a tab there whose first line starts Claude Code with the theme skill; greyed while `COZYDEV_THEME` names
    /// the doc, and when the bundle carries no studio.
    @objc optional func makeYourOwnTheme(_ sender: Any?)
    /// cozydev > Themes > Share Your Theme…: the same work folder and tab, whose first message goes to the skill's
    /// way of sharing a theme; greyed as Make Your Own Theme… is.
    @objc optional func shareYourTheme(_ sender: Any?)
    /// cozydev > Themes > Add Theme from File…: the app delegate asks for a file and adds it to the user's own
    /// themes; greyed while `COZYDEV_THEME` names the doc.
    @objc optional func addThemeFromFile(_ sender: Any?)
    /// cozydev > Themes > Show Themes Folder: the app delegate opens the user's themes folder in Finder, making it
    /// first when it is not there.
    @objc optional func showThemesFolder(_ sender: Any?)
    /// cozydev > Settings…: the app delegate shows the settings window on the pane it was left on.
    @objc optional func showSettings(_ sender: Any?)
    /// cozydev > Check for Updates…, made only for a package with an updater: the app delegate shows the update,
    /// as a click on the tab row's mark does.
    @objc optional func checkForUpdates(_ sender: Any?)
}

/// cozydev's menu bar.
///
/// The shortcuts are the keys the person's config binds to the same Ghostty actions (`MenuKeys`, set by
/// `apply(keys:)`); the ones the items are made with are Ghostty's defaults (src/config/Config.zig), because a terminal offers a consumed Ghostty
/// binding to this menu before Ghostty runs it: ⌘T, ⌘W, ⌘N, ⌘⇧W, ⌘⇧[ and
/// ⌘⇧], ⌘1 to ⌘8, ⌘9 for the last tab, and ⌘Q. Either way the key ends in the
/// same method. Edit and View hold ⌘C, ⌘V, ⌘A, ⌘F, ⌘G, ⌘⇧G, ⌘+, ⌘− and ⌘0,
/// Ghostty's keys for copy, paste, select all, search and the font size.
/// Ghostty also skips the menu while a key table is active;
/// cozydev's port has no key tables, so there is no such check.
enum MainMenu {
    /// The Themes menu, which its delegate fills anew each time it opens.
    static let themesMenuIdentifier = NSUserInterfaceItemIdentifier("cozydev.themes")

    /// The menu bar; with `developer`, View also holds Developer View, and with `updates` the app menu holds Check
    /// for Updates…. The app menu's Themes starts with the bundled `themes`, and `themesDelegate` fills it anew as it
    /// opens. With `sceneDelegate`, made only when the app offers the scene's places outside the terminal, a Scene
    /// menu stands between View and Window, and the delegate fills it as it opens (`SurfaceMenu.fill`).
    static func make(
        developer: Bool = false, updates: Bool = false, themes: [ThemeEntry] = [], themesDelegate: NSMenuDelegate? = nil,
        sceneDelegate: NSMenuDelegate? = nil
    ) -> NSMenu {
        let bar = NSMenu()
        bar.addItem(submenu(appMenu(updates: updates, themes: themes, delegate: themesDelegate)))
        bar.addItem(submenu(fileMenu()))
        bar.addItem(submenu(editMenu()))
        bar.addItem(submenu(viewMenu(developer: developer)))
        if let sceneDelegate {
            let scene = NSMenu(title: String(localized: "Scene"))
            scene.identifier = SurfaceMenu.menuIdentifier
            scene.delegate = sceneDelegate
            bar.addItem(submenu(scene))
        }
        let window = windowMenu()
        bar.addItem(submenu(window))
        NSApp.windowsMenu = window
        return bar
    }

    private static func submenu(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private static func item(
        _ title: String, _ action: Selector?, _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = .command, ghostty: String? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = key.isEmpty ? [] : modifiers
        // The Ghostty action whose key the item shows, as `apply(keys:)` finds it.
        item.identifier = ghostty.map { NSUserInterfaceItemIdentifier("ghostty:" + $0) }
        return item
    }

    /// Gives every item that names a Ghostty action the key `keys` finds for it, or none. The fixed keys the items
    /// are made with are only what shows until the first call, after the config exists; it runs after `make` and
    /// after every config the terminal is given.
    static func apply(keys: (String) -> MenuKey?, to menu: NSMenu? = NSApp.mainMenu) {
        guard let menu else { return }
        for entry in menu.items {
            if let id = entry.identifier?.rawValue, id.hasPrefix("ghostty:") {
                let key = keys(String(id.dropFirst("ghostty:".count)))
                entry.keyEquivalent = key?.key ?? ""
                var mask: NSEvent.ModifierFlags = []
                if let key {
                    if key.command { mask.insert(.command) }
                    if key.shift { mask.insert(.shift) }
                    if key.option { mask.insert(.option) }
                    if key.control { mask.insert(.control) }
                }
                entry.keyEquivalentModifierMask = mask
            }
            if let sub = entry.submenu { apply(keys: keys, to: sub) }
        }
    }

    /// The Themes menu's items anew: the rows of `ThemeCatalog.menuRows` (the five; Community with the shared
    /// themes; My Themes with the own ones), then a separator, Make Your Own Theme…, Share Your Theme…, Add Theme from File… and Show
    /// Themes Folder. One item a theme, by its title (an own theme's already short and on one line), a shared one's
    /// with its author, and no key: the tick and the greying are the app delegate's. While `previewing`, one disabled
    /// line above the picks says why they are greyed.
    static func fillThemes(_ menu: NSMenu, bundled: [ThemeEntry], own: [ThemeEntry], previewing: Bool = false) {
        menu.removeAllItems()
        if previewing {
            let why = NSMenuItem(
                title: String(localized: "Previewing a glyph theme: change it with cozydev-theme app preview"),
                action: nil, keyEquivalent: "")
            why.isEnabled = false
            menu.addItem(why)
        }
        for row in ThemeCatalog.menuRows(bundled: bundled, own: own) {
            switch row {
            case .theme(let entry):
                let title = entry.author.map { String(localized: "\(entry.title)  by \($0)") } ?? entry.title
                let themeItem = item(title, #selector(TerminalMenuActions.chooseTheme(_:)))
                themeItem.representedObject = entry.id
                menu.addItem(themeItem)
            case .separator: menu.addItem(.separator())
            case .communityHeader: menu.addItem(.sectionHeader(title: String(localized: "Community")))
            case .ownHeader: menu.addItem(.sectionHeader(title: String(localized: "My Themes (not reviewed)")))
            }
        }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        menu.addItem(item(
            String(localized: "Make Your Own Theme…"), #selector(TerminalMenuActions.makeYourOwnTheme(_:))))
        menu.addItem(item(
            String(localized: "Share Your Theme…"), #selector(TerminalMenuActions.shareYourTheme(_:))))
        menu.addItem(item(
            String(localized: "Add Theme from File…"), #selector(TerminalMenuActions.addThemeFromFile(_:))))
        menu.addItem(item(
            String(localized: "Show Themes Folder"), #selector(TerminalMenuActions.showThemesFolder(_:))))
    }

    private static func appMenu(updates: Bool, themes: [ThemeEntry], delegate: NSMenuDelegate?) -> NSMenu {
        let menu = NSMenu(title: "cozydev")
        menu.addItem(item(
            String(localized: "About cozydev"),
            #selector(NSApplication.orderFrontStandardAboutPanel(_:))))
        if updates {
            menu.addItem(item(
                String(localized: "Check for Updates…"), #selector(TerminalMenuActions.checkForUpdates(_:))))
        }
        menu.addItem(.separator())
        // The key is the one the config binds to open_config (⌘, by default), which the settings window takes the
        // place of; `apply(keys:)` sets it.
        menu.addItem(item(
            String(localized: "Settings…"), #selector(TerminalMenuActions.showSettings(_:)), ghostty: "open_config"))
        menu.addItem(.separator())
        let list = NSMenu(title: String(localized: "Themes"))
        list.identifier = themesMenuIdentifier
        list.delegate = delegate
        fillThemes(list, bundled: themes, own: [])
        menu.addItem(submenu(list))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Hide cozydev"), #selector(NSApplication.hide(_:)), "h"))
        menu.addItem(item(
            String(localized: "Hide Others"),
            #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
        menu.addItem(item(String(localized: "Show All"), #selector(NSApplication.unhideAllApplications(_:))))
        menu.addItem(.separator())
        // NSApplication.terminate asks the app delegate, which asks the user
        // when a program would be ended.
        menu.addItem(item(String(localized: "Quit cozydev"), #selector(NSApplication.terminate(_:)), "q", ghostty: "quit"))
        return menu
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "File"))
        menu.addItem(item(String(localized: "New Window"), #selector(TerminalMenuActions.newWindow(_:)), "n", ghostty: "new_window"))
        menu.addItem(item(String(localized: "New Tab"), #selector(TerminalMenuActions.newTab(_:)), "t", ghostty: "new_tab"))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Close Tab"), #selector(TerminalMenuActions.closeSelectedTab(_:)), "w", ghostty: "close_surface"))
        menu.addItem(item(
            String(localized: "Close Window"),
            #selector(TerminalMenuActions.closeWindow(_:)), "w", [.command, .shift], ghostty: "close_window"))
        return menu
    }

    // A text field being typed in answers copy:, paste: and selectAll:
    // itself; otherwise they reach the window, which runs Ghostty's action
    // on the selected terminal.
    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Edit"))
        menu.addItem(item(String(localized: "Copy"), #selector(NSText.copy(_:)), "c"))
        menu.addItem(item(String(localized: "Paste"), #selector(NSText.paste(_:)), "v"))
        menu.addItem(item(String(localized: "Select All"), #selector(NSText.selectAll(_:)), "a"))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Find…"), #selector(TerminalMenuActions.findInTerminal(_:)), "f"))
        menu.addItem(item(String(localized: "Find Next"), #selector(TerminalMenuActions.findNextInTerminal(_:)), "g"))
        menu.addItem(item(
            String(localized: "Find Previous"),
            #selector(TerminalMenuActions.findPreviousInTerminal(_:)), "g", [.command, .shift]))
        return menu
    }

    // ⌘+ is the key Ghostty's own menu shows for a bigger font (its last
    // binding for it); ⌘= does the same through Ghostty's other binding.
    // ⌥⌘P for Pause Motion [mitt] is free in Ghostty 1.4.0's default
    // bindings, whose only P is ⌘⇧P for the command palette.
    private static func viewMenu(developer: Bool) -> NSMenu {
        let menu = NSMenu(title: String(localized: "View"))
        menu.addItem(item(String(localized: "Bigger"), #selector(TerminalMenuActions.increaseFontSize(_:)), "+", ghostty: "increase_font_size:1"))
        menu.addItem(item(String(localized: "Smaller"), #selector(TerminalMenuActions.decreaseFontSize(_:)), "-", ghostty: "decrease_font_size:1"))
        menu.addItem(item(String(localized: "Actual Size"), #selector(TerminalMenuActions.resetFontSize(_:)), "0", ghostty: "reset_font_size"))
        menu.addItem(.separator())
        menu.addItem(item(
            String(localized: "Pause Motion"),
            #selector(TerminalMenuActions.toggleMotion(_:)), "p", [.command, .option]))
        if developer {
            // No key: the item is for the developer switch only, and a key
            // would take one from Ghostty's bindings for that launch alone.
            menu.addItem(item(String(localized: "Developer View"), #selector(TerminalMenuActions.toggleDeveloperView(_:))))
        }
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Window"))
        menu.addItem(item(String(localized: "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"))
        menu.addItem(item(String(localized: "Zoom"), #selector(NSWindow.performZoom(_:))))
        menu.addItem(.separator())
        menu.addItem(item(
            String(localized: "Show Previous Tab"),
            #selector(TerminalMenuActions.selectPreviousTab(_:)), "[", [.command, .shift], ghostty: "previous_tab"))
        menu.addItem(item(
            String(localized: "Show Next Tab"),
            #selector(TerminalMenuActions.selectNextTab(_:)), "]", [.command, .shift], ghostty: "next_tab"))
        menu.addItem(item(String(localized: "Rename Tab…"), #selector(TerminalMenuActions.renameSelectedTab(_:))))
        menu.addItem(.separator())
        for number in 1...9 {
            // ⌘9 is the last tab, whatever the count, as in Safari and Ghostty.
            let title = number == 9
                ? String(localized: "Last Tab")
                : String(localized: "Tab \(number)")
            let tabItem = item(
                title, #selector(TerminalMenuActions.selectTabByNumber(_:)), "\(number)",
                ghostty: number == 9 ? "last_tab" : "goto_tab:\(number)")
            tabItem.tag = number
            menu.addItem(tabItem)
        }
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Bring All to Front"), #selector(NSApplication.arrangeInFront(_:))))
        return menu
    }
}
