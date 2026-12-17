import AppKit
import CozyCore

/// Side by side: on a person's choice, another app's main window laid on the left half of its screen and the panel
/// beside it, and the window put back. It is offered only with the developer tools on and its stored switch on, and
/// it is the only part of cozydev that asks for the Accessibility permission, the first time it is chosen in a menu.
final class SideBySideCommand {
    /// The stored switch, and the stored mark that the system's question was put once.
    static let switchKey = "sideBySide"
    static let askedKey = "sideBySideAsked"

    /// How often, and for how long, the permission is looked for after the system's question.
    private static let lookEvery = 1.0, lookFor = 120.0
    /// How often, and how many times, a read of the window list is asked again while another read runs.
    private static let readAgainAfter = 0.05, readTries = 40

    private let settings: SettingsStore
    private let developer: Bool
    private let windowList: WindowListReader
    /// The panel chosen beside that app with side by side's width, and returned.
    var choosePanel: ((PanelAim, Double) -> PanelSurface?)?
    /// The width side by side gave the panel is let go of.
    var clearSideWidth: (() -> Void)?
    /// An alert shown as the app shows its others.
    var present: ((NSAlert, ((NSApplication.ModalResponse) -> Void)?) -> Void)?

    /// The one window that was put side by side, where it stood before, and its app's name.
    private var kept: (window: AccessibilityWindow, before: CGRect, name: String)?
    private var waiting: Timer?

    init(settings: SettingsStore, developer: Bool, windowList: WindowListReader) {
        self.settings = settings
        self.developer = developer
        self.windowList = windowList
    }

    /// Whether the menu and the remote offer it: the developer tools and the stored switch.
    var offered: Bool { developer && settings.defaults.bool(forKey: Self.switchKey) }

    /// The name of the app whose window can be put back, while one is kept.
    var keptName: String? { kept?.name }

    // MARK: The menu

    /// Chosen in a menu: with the permission it runs; without it, the system's question the first time and a wait
    /// for the answer, and every time after an explanation with a way to the setting.
    func choose(_ aim: PanelAim, name: String) {
        let asked = settings.defaults.bool(forKey: Self.askedKey)
        switch SideBySide.step(trusted: AccessibilityWindow.trusted, askedBefore: asked) {
        case .run:
            tell(run(aim, name: name), name: name)
        case .ask:
            settings.set(true, for: Self.askedKey)
            if AccessibilityWindow.ask() { return tell(run(aim, name: name), name: name) }
            waitForPermission(aim, name: name)
        case .explain:
            explain(name)
        }
    }

    /// Put back from the menu; a failure is said in an alert.
    func putBackChosen() {
        guard let name = kept?.name else { return }
        if case .failure(let words) = putBack() {
            say(String(localized: "cozydev could not put \(name)'s window back"), words)
        }
    }

    // MARK: The remote

    /// The remote's `surface side` and `surface back`. The remote never puts the system's question.
    func remote(_ word: SurfaceWord) -> String {
        switch word {
        case .sideBySide(let aim):
            let said = "surface side " + Self.said(aim)
            guard offered else {
                return "error: surface side: side by side is off (setting sideBySide true for a run, "
                    + "defaults write \(Bundle.main.bundleIdentifier ?? "<bundle id>") sideBySide -bool true for an installed app)"
            }
            guard AccessibilityWindow.trusted else { return "error: surface side: cozydev has no Accessibility permission" }
            switch run(aim, name: Self.name(of: aim)) {
            case .success(let actual):
                return "ok \(said) \(Int(actual.minX)),\(Int(actual.minY)) \(Int(actual.width))x\(Int(actual.height))"
            case .failure(let words): return "error: surface side: \(words.text)"
            }
        case .putBack:
            guard offered else { return "error: surface back: side by side is off (setting sideBySide true for a run)" }
            guard kept != nil else { return "error: surface back: no window was put side by side" }
            switch putBack() {
            case .success: return "ok surface back"
            case .failure(let words): return "error: surface back: \(words.text)"
            }
        default:
            return "error: surface: not a word of side by side"
        }
    }

    // MARK: Running

    /// What was said about a window that was not placed or put back.
    struct Words: Error { var text: String }

    /// The app's main window laid on the left half of its screen; on the way, the panel is chosen beside it with
    /// the width left, holding that window once the window list has found it.
    private func run(_ aim: PanelAim, name: String) -> Result<CGRect, Words> {
        guard let pid = Self.pid(of: aim) else { return .failure(Words(text: "\(name) is not running.")) }
        guard let window = AccessibilityWindow(pid: pid) else {
            return .failure(Words(text: "\(name) has no window that cozydev can move."))
        }
        let screens = NSScreen.screens.map { (frame: $0.frame, visible: $0.visibleFrame) }
        guard let frame = window.frame, let visible = PanelPlacement.screen(of: frame, among: screens) else {
            return .failure(Words(text: "\(name)'s window stands on no screen."))
        }
        switch SideBySide.place(window, at: SideBySide.left(of: visible)) {
        case .placed(let actual, let before):
            // Placed again, the same window keeps where it stood first.
            let first = kept.flatMap { $0.window.isSame(window) ? $0.before : nil } ?? before
            kept = (window, first, name)
            hold(actual, pid: pid, aim: aim, width: SideBySide.rest(of: visible, beside: actual), tries: Self.readTries)
            return .success(actual)
        case .refused(let words):
            return .failure(Words(text: words))
        case .failed(let restored, let words):
            let back = restored ? "It was put back where it stood." : "It stands where the last write left it."
            return .failure(Words(text: words + " " + back))
        }
    }

    /// The panel chosen beside the app with the width left, holding the window the list shows with the frame read
    /// back. The list is read off the main thread; while another read runs it is asked again.
    private func hold(_ actual: CGRect, pid: Int32, aim: PanelAim, width: Double, tries: Int) {
        let asked = windowList.read(held: nil) { [weak self] onScreen, _, _ in
            guard let self else { return }
            let found = SideBySide.find(actual, pid: pid, in: onScreen)
            self.choosePanel?(aim, width)?.hold(found?.number)
        }
        guard !asked else { return }
        guard tries > 1 else {
            // The list could not be read: the panel holds the app's frontmost window, which the window now is.
            _ = choosePanel?(aim, width)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.readAgainAfter) { [weak self] in
            self?.hold(actual, pid: pid, aim: aim, width: width, tries: tries - 1)
        }
    }

    /// The kept window put back where it stood, and the panel's width let go of. A window that did not go back is
    /// kept, so it can be tried again.
    private func putBack() -> Result<Void, Words> {
        guard let kept else { return .failure(Words(text: "No window was put side by side.")) }
        switch SideBySide.putBack(kept.window, to: kept.before) {
        case .placed:
            self.kept = nil
            clearSideWidth?()
            return .success(())
        case .refused(let words), .failed(_, let words):
            return .failure(Words(text: words))
        }
    }

    // MARK: The permission

    /// Looks once a second, for up to two minutes, for the permission the system's question asked for, then runs.
    private func waitForPermission(_ aim: PanelAim, name: String) {
        waiting?.invalidate()
        let since = Date()
        let timer = Timer(timeInterval: Self.lookEvery, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            if AccessibilityWindow.trusted {
                timer.invalidate()
                self.waiting = nil
                self.tell(self.run(aim, name: name), name: name)
            } else if Date().timeIntervalSince(since) >= Self.lookFor {
                timer.invalidate()
                self.waiting = nil
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        waiting = timer
    }

    /// Why the command does nothing, with a way to the setting.
    private func explain(_ name: String) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = String(
            localized: "cozydev needs the Accessibility permission to move \(name)'s window. Nothing else uses it.")
        alert.addButton(withTitle: String(localized: "Open Settings"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        present?(alert) { response in
            if response == .alertFirstButtonReturn { NSWorkspace.shared.open(AccessibilityWindow.settingsURL) }
        }
    }

    /// A run chosen in a menu that did not place the window is said in an alert; nothing else changes.
    private func tell(_ result: Result<CGRect, Words>, name: String) {
        if case .failure(let words) = result {
            say(String(localized: "cozydev could not put \(name)'s window beside the scene"), words)
        }
    }

    private func say(_ message: String, _ words: Words) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = message
        alert.informativeText = words.text
        present?(alert, nil)
    }

    // MARK: The app

    private static func pid(of aim: PanelAim) -> Int32? {
        switch aim {
        case .app(let id):
            return NSRunningApplication.runningApplications(withBundleIdentifier: id).first { !$0.isTerminated }?
                .processIdentifier
        case .process(let pid):
            return NSRunningApplication(processIdentifier: pid).flatMap { $0.isTerminated ? nil : pid }
        }
    }

    private static func name(of aim: PanelAim) -> String {
        switch aim {
        case .app(let id):
            return NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.localizedName ?? id
        case .process(let pid):
            return NSRunningApplication(processIdentifier: pid)?.localizedName ?? "pid:\(pid)"
        }
    }

    private static func said(_ aim: PanelAim) -> String {
        switch aim {
        case .app(let id): return id
        case .process(let pid): return "pid:\(pid)"
        }
    }
}
