import AppKit
import CozyCore

/// The move from the disk image to Applications, made by a click on the update mark or from Check for Updates…:
/// it copies cozydev there, ends the one on the disk and opens the copy, in the order `AppMove`'s rules set.
///
/// Nothing is copied before every question that can be cancelled has been answered, and the process that opens the
/// copy is started only once the quit can no longer be cancelled. Main thread only.
final class MoveToApplications {
    enum Entry { case mark, menu }

    /// The alerts the move can put up, which the remote's `dialog` shows by name.
    enum Alert {
        case menu, replace(version: String), running, open, failed

        /// The alert a `dialog` name stands for, with a made-up version where the alert names one.
        init?(dialog name: String) {
            switch name {
            case "move-menu": self = .menu
            case "move-replace": self = .replace(version: "1.0.0")
            case "move-running": self = .running
            case "move-open": self = .open
            case "move-failed": self = .failed
            default: return nil
            }
        }

        func make() -> NSAlert {
            let alert = NSAlert()
            switch self {
            case .menu:
                alert.alertStyle = .informational
                alert.messageText = String(localized: "cozydev can’t update itself from here.")
                alert.addButton(withTitle: String(localized: "Move to Applications"))
                alert.addButton(withTitle: String(localized: "Cancel"))
            case .replace(let version):
                alert.alertStyle = .warning
                alert.messageText = String(localized: "Replace the cozydev in Applications?")
                alert.informativeText = String(localized: "Version \(version) is there now. It goes to the Trash.")
                alert.addButton(withTitle: String(localized: "Replace"))
                alert.addButton(withTitle: String(localized: "Cancel"))
            case .running:
                alert.alertStyle = .warning
                alert.messageText = QuitQuestion.message(for: .move)
                alert.informativeText = QuitQuestion.informative(for: .move)
                alert.addButton(withTitle: String(localized: "Move"))
                alert.addButton(withTitle: String(localized: "Cancel"))
            case .open:
                alert.alertStyle = .informational
                alert.messageText = String(localized: "cozydev is already open from Applications.")
                alert.informativeText = String(localized: "Quit this one and use that.")
            case .failed:
                alert.alertStyle = .informational
                alert.messageText = String(
                    localized: "cozydev can’t update itself from here. Quit it, move it to your Applications folder, and open it again.")
            }
            return alert
        }
    }

    /// The window a question is put over as a sheet; without one it is asked as a modal alert.
    private let window: () -> NSWindow?
    /// Whether a program in a tab would be ended by a quit.
    private let needsConfirmQuit: () -> Bool
    /// A move is between its first click and its end; a second click meanwhile does nothing.
    private var underWay = false
    /// The move has had every answer it needs and is ending the app: the quit asks nothing more.
    private(set) var quitting = false

    init(window: @escaping () -> NSWindow?, needsConfirmQuit: @escaping () -> Bool) {
        self.window = window
        self.needsConfirmQuit = needsConfirmQuit
    }

    /// Whether the bundle's volume says it is read-only, as the updater reads it.
    static func isOnReadOnlyVolume(_ bundle: URL) -> Bool {
        (try? bundle.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
    }

    /// Shows `alert` over the front window, and hands on the button that was pressed.
    func show(_ alert: Alert, then: @escaping (NSApplication.ModalResponse) -> Void = { _ in }) {
        let made = alert.make()
        if let window = window() {
            made.beginSheetModal(for: window, completionHandler: then)
        } else {
            then(made.runModal())
        }
    }

    func start(from entry: Entry) {
        guard !underWay, !quitting else { return }
        underWay = true
        let bundle = URL(fileURLWithPath: Bundle.main.bundlePath)
        // A translocated app cannot find where it really lies without a private call, from either way in.
        guard !AppPlace.isTranslocated(bundle.path) else { return fail() }
        guard entry == .menu else { return look(bundle) }
        show(.menu) { [weak self] answer in
            guard answer == .alertFirstButtonReturn else { self?.underWay = false; return }
            self?.look(bundle)
        }
    }

    /// Reads the running code and what lies in Applications off the main thread, since the strict check of a
    /// signature takes a tenth of a second, then decides on the main thread.
    private func look(_ bundle: URL) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let running = CodeSigning.identity(of: bundle)
            let folder = AppMove.folder(applicationsWritable: FileManager.default.isWritableFile(atPath: "/Applications"),
                                        home: home)
            let target = folder.appendingPathComponent("cozydev.app")
            // Anything under the name counts as there, a file or a link too, so it is never taken for nothing.
            let exists = (try? FileManager.default.attributesOfItem(atPath: target.path)) != nil
            let found = exists ? AppMove.target(at: target, identity: CodeSigning.identity, isValid: CodeSigning.isValid) : nil
            let readOnly = MoveToApplications.isOnReadOnlyVolume(bundle)
            DispatchQueue.main.async {
                self?.decide(bundle: bundle, running: running, folder: folder, target: target, found: found,
                             exists: exists, readOnly: readOnly)
            }
        }
    }

    private func decide(bundle: URL, running: CodeIdentity?, folder: URL, target: URL, found: CodeIdentity?,
                        exists: Bool, readOnly: Bool) {
        guard let running else { return fail() }
        let decision = AppMove.decision(
            translocated: AppPlace.isTranslocated(bundle.path), readOnly: readOnly,
            found: AppMove.found(running: running, target: found, exists: exists), targetRuns: Self.runs(target))
        switch decision {
        case .refuse(.targetRuns):
            underWay = false
            show(.open)
        case .refuse:
            fail()
        case .openExisting:
            finish(opening: target, asked: false)
        case .askReplace:
            show(.replace(version: found?.version ?? "")) { [weak self] answer in
                guard answer == .alertFirstButtonReturn else { self?.underWay = false; return }
                self?.confirm { asked in self?.install(bundle, into: folder, as: running, replacing: true, asked: asked) }
            }
        case .copy:
            confirm { [weak self] asked in self?.install(bundle, into: folder, as: running, replacing: false, asked: asked) }
        }
    }

    /// Whether a cozydev other than this one runs from `target`.
    private static func runs(_ target: URL) -> Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        let wanted = target.resolvingSymlinksInPath().standardizedFileURL
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).contains {
            $0.processIdentifier != getpid() && $0.bundleURL?.resolvingSymlinksInPath().standardizedFileURL == wanted
        }
    }

    /// The quit question for the move, when a program in a tab would be ended; `go` is told whether it was put. A
    /// Cancel ends the move before anything is copied.
    private func confirm(_ go: @escaping (_ asked: Bool) -> Void) {
        guard needsConfirmQuit() else { return go(false) }
        show(.running) { [weak self] answer in
            guard answer == .alertFirstButtonReturn else { self?.underWay = false; return }
            go(true)
        }
    }

    private func install(_ bundle: URL, into folder: URL, as running: CodeIdentity, replacing: Bool, asked: Bool) {
        // The old one goes to the Trash, from where the replace can be undone.
        let mover = AppMover(trash: { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) })
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let copy = try? mover.install(bundle, into: folder, as: running, replacing: replacing)
            DispatchQueue.main.async {
                guard let copy else { self?.fail(); return }
                self?.finish(opening: copy, asked: asked)
            }
        }
    }

    /// Asks the quit question if it was not asked and a program has started in a tab since, then starts the waiter
    /// and ends the app. A Cancel here leaves a finished copy in Applications, which the next click finds the same.
    private func finish(opening app: URL, asked: Bool) {
        if !asked, needsConfirmQuit() {
            show(.running) { [weak self] answer in
                guard answer == .alertFirstButtonReturn else { self?.underWay = false; return }
                self?.finish(opening: app, asked: true)
            }
            return
        }
        let waiter = AppMove.waiter(pid: getpid(), opening: app)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: waiter.launchPath)
        process.arguments = waiter.arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return fail() }
        // From here the quit asks nothing: the waiter is started, and a quit that could be cancelled would leave it
        // waiting behind an app that stays.
        quitting = true
        NSApp.terminate(nil)
    }

    /// Today's alert, and the app stays where it is.
    private func fail() {
        underWay = false
        show(.failed)
    }
}
