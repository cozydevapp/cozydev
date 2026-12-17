import AppKit
import CozyCore
import UniformTypeIdentifiers

// The three ways a person's theme files come in (Add Theme from File…, a double-click in Finder, a drop on the Dock
// icon) and the sheets that ask about each and say why one was not added, and the sheet that says why the work folder
// of Make Your Own Theme… could not be set up. A sheet comes when a file is opened with the app, by a person or by a
// program (`cozydev-theme export --add` does), so no key answers yes to the question: Cancel is first and Add Theme
// or Replace has no key. The sheets show in every launch, the developer switch's and a script's too, and never go
// through `say`.
extension AppDelegate {
    /// Files from Finder or the Dock icon. cozydev has no `NSDocument` class, so AppKit gives them here and calls
    /// neither `openFiles:` nor `openFile:`. A file that launched the app comes before the launch has finished, and
    /// is kept until its end, when the adder can be made.
    func application(_ application: NSApplication, open urls: [URL]) {
        if openedBeforeLaunch != nil {
            openedBeforeLaunch?.append(contentsOf: urls)
        } else {
            addThemes(urls)
        }
    }

    /// The one way a person's files come in, from the panel, Finder or the icon.
    func addThemes(_ files: [URL]) {
        adder.add(files)
    }

    /// cozydev > Themes > Add Theme from File…: a panel on the front terminal window, for one file or several.
    @objc func addThemeFromFile(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        // The app's own type, not a JSON one: it is data, so that Finder draws its badge and not its text. The
        // extension too, for a copy whose type the system has not registered (or holds in an older form).
        panel.allowedContentTypes = [UTType(exportedAs: "io.cozydev.theme"),
                                     UTType(filenameExtension: ThemeFolder.fileExtension, conformingTo: .data), .json]
            .compactMap { $0 }
        let chosen: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard response == .OK else { return }
            self?.addThemes(panel.urls)
        }
        // With no terminal window open (the menu bar's Theme), the panel is a window of its own.
        if let window = windowForSheet() {
            panel.beginSheetModal(for: window, completionHandler: chosen)
        } else {
            NSApp.activate()
            panel.begin(completionHandler: chosen)
        }
    }

    /// The question for a file fit to add. The title and the id are already short and on one line
    /// (`ThemeCatalog.shown`, `ThemeCatalog.isID`).
    func askToAdd(_ addition: ThemeAddition, answer: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        let detail = String(localized: "This theme has not been reviewed by cozydev.")
        let yes: String
        switch addition.kind {
        case .replaces:
            if let there = catalog.own.first(where: { $0.id == addition.id })?.title {
                alert.messageText = String(localized: "Replace \"\(there)\" with \"\(addition.title)\"?")
            } else {
                alert.messageText = String(localized: "Replace the theme \(addition.id) with \"\(addition.title)\"?")
            }
            alert.informativeText = String(localized: "Both have the id \(addition.id).") + " " + detail
            yes = String(localized: "Replace")
        case .new, .already:
            alert.messageText = String(localized: "Add \"\(addition.title)\" to your themes?")
            alert.informativeText = detail
            yes = String(localized: "Add Theme")
        }
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: yes)
        if developer != nil {
            Self.log("cozydev: theme add: asks about \(addition.id) (\(addition.kind == .replaces ? "replaces" : "new"))")
        }
        show(alert) { response in answer(response == .alertSecondButtonReturn) }
    }

    /// A file that was not added, with why. The file's name and the reason are already short and on one line
    /// (`ThemeCatalog.shown`, `ThemeCatalog.said`).
    func tellRefused(_ refusal: ThemeRefusal, seen: @escaping () -> Void) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "\"\(refusal.file)\" could not be added.")
        alert.informativeText = refusal.more > 0
            ? refusal.reason + String(localized: " (and \(refusal.more) more)")
            : refusal.reason
        if developer != nil {
            Self.log("cozydev: theme add: refused \(refusal.file): \(refusal.reason)")
        }
        show(alert) { _ in seen() }
    }

    /// The work folder could not be set up: what stands in the way and why, which says to move it away and choose
    /// Make Your Own Theme… again. The path may come out of the marker, so both go through `ThemeCatalog.said`.
    func tellStudioRefused(_ refusal: StudioFolder.Refusal, folder: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Could not set up \(ThemeCatalog.said(folder))")
        alert.informativeText = ThemeCatalog.said(refusal.path) + " " + ThemeCatalog.said(refusal.why)
        alert.addButton(withTitle: String(localized: "OK"))
        show(alert) { _ in }
    }

    /// The terminal window in front; with none open, one opened for the sheet as a click on the Dock icon opens one,
    /// as in 1.0, unless the app offers the places outside the terminal: then nil, and the sheet is a window of its
    /// own beside the scene.
    private func windowForSheet() -> NSWindow? {
        if let window = frontTerminalWindow { return window }
        return host == nil ? openWindow(inheritingFrom: nil).window : nil
    }

    /// The alert as a sheet on the terminal window in front, its answer given once: from the sheet, or nil when the
    /// window under it closes first (a terminal window closes by itself when its shell exits, and the adder goes on
    /// only when the answer comes). With no terminal window open it is an alert of its own.
    private func show(_ alert: NSAlert, answered: @escaping (NSApplication.ModalResponse?) -> Void) {
        guard let window = windowForSheet() else { return present(alert, then: { answered($0) }) }
        var done = false
        var closing: NSObjectProtocol?
        func finish(_ response: NSApplication.ModalResponse?) {
            guard !done else { return }
            done = true
            if let closing { NotificationCenter.default.removeObserver(closing) }
            closing = nil
            answered(response)
        }
        closing = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { _ in finish(nil) }
        // A window with a sheet already up queues this one behind it.
        alert.beginSheetModal(for: window) { response in finish(response) }
    }
}
