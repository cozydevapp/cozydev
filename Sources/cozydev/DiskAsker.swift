import AppKit
import CozyCore

/// The question put once, at the first start from Applications that counts (`DiskQuestion.counts`): eject the disk
/// image cozydev came from? It is put after the first frame, and whatever comes after it (the place question) waits
/// until it has been answered. Main thread only.
final class DiskAsker {
    /// The key of the mark that the question has been used up, in the app's settings store, so that a run with its
    /// own state never writes it into the person's defaults.
    static let askedKey = "diskQuestionAsked"

    /// The sheets the question can put up, which the remote's `dialog` shows by name.
    enum Sheet {
        case ask(form: DiskQuestion.Form, homeFolder: Bool)
        case busy
        case notTrashed(name: String)

        /// The sheet a `dialog` name stands for, with a made-up file where the sheet names one.
        init?(dialog name: String) {
            let file = URL(fileURLWithPath: "/cozydev.dmg", isDirectory: false)
            switch name {
            case "disk-trash": self = .ask(form: .ejectAndTrash(file: file), homeFolder: false)
            case "disk-eject": self = .ask(form: .eject(reveal: nil), homeFolder: false)
            case "disk-busy": self = .busy
            case "disk-not-trashed": self = .notTrashed(name: file.lastPathComponent)
            case "disk-home": self = .ask(form: .eject(reveal: nil), homeFolder: true)
            default: return nil
            }
        }

        func make() -> NSAlert {
            let alert = NSAlert()
            alert.alertStyle = .informational
            switch self {
            case .ask(let form, let homeFolder):
                alert.messageText = homeFolder
                    ? String(localized: "cozydev is in the Applications folder in your home folder.")
                    : String(localized: "cozydev is in your Applications folder.")
                switch form {
                case .ejectAndTrash(let file):
                    alert.informativeText = String(
                        localized: "Eject the disk and move \(file.lastPathComponent) to the Trash?")
                    alert.addButton(withTitle: String(localized: "Eject and Trash"))
                case .eject:
                    alert.informativeText = String(localized: "Eject the cozydev disk?")
                    alert.addButton(withTitle: String(localized: "Eject"))
                }
                alert.addButton(withTitle: String(localized: "Keep"))
            case .busy:
                alert.messageText = String(localized: "The disk is in use, so it was left.")
            case .notTrashed(let name):
                alert.messageText = String(localized: "The disk is ejected. \(name) could not be moved to the Trash.")
            }
            return alert
        }
    }

    /// What a look at the disks found, as a counting start judges it.
    struct Look {
        var images: [MountedImage]
        var ours: [MountedImage]
        var step: DiskQuestion.Step
        var seconds: TimeInterval
    }

    private let store: SettingsStore
    /// The window the sheets are put over; without one they are asked as modal alerts.
    private let window: () -> NSWindow?
    private var started = false

    init(store: SettingsStore, window: @escaping () -> NSWindow?) {
        self.store = store
        self.window = window
    }

    /// Gathers the mounted images and judges them as a counting start does, asking nothing and writing nothing.
    /// It blocks: the asker calls it off the main thread, the remote's `disk look` on it.
    static func look(policy: DiskPolicy = .ruled) -> Look {
        let start = Date()
        let bundle = URL(fileURLWithPath: Bundle.main.bundlePath, isDirectory: true)
        let images = DiskImages.mounted(policy: policy)
        guard let running = CodeSigning.identity(of: bundle) else {
            return Look(images: images, ours: [], step: .nothing, seconds: Date().timeIntervalSince(start))
        }
        let downloads = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Downloads", isDirectory: true)
        let step = DiskQuestion.step(
            running: running, images: images, downloads: downloads, policy: policy,
            fileExists: { FileManager.default.fileExists(atPath: $0.path) })
        return Look(images: images, ours: DiskQuestion.ours(running: running, images: images, policy: policy),
                    step: step, seconds: Date().timeIntervalSince(start))
    }

    /// Puts the question if this start counts, then calls `then` on the main thread: at once when there is nothing
    /// to ask, else when the question, and the line that may follow it, have been answered. Only the first call does
    /// anything.
    func run(then: @escaping () -> Void) {
        guard !started else { return }
        started = true
        let environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        let bundlePath = Bundle.main.bundlePath
        let counts = DiskQuestion.counts(
            asks: FirstStart.asks(runOnly: SettingsStore.runOnly(environment: environment), switchOn: Debug.firstStart),
            asked: store.defaults.bool(forKey: Self.askedKey), bundlePath: bundlePath, home: home,
            hasFeed: UpdateFeed(info: Bundle.main.infoDictionary ?? [:]) != nil)
        guard counts else { return then() }
        // Used up before anything is looked at, so a start that finds no disk, or ends before it is answered, does
        // not ask again.
        store.set(true, for: Self.askedKey)
        let homeFolder = (bundlePath as NSString).deletingLastPathComponent == home.path + "/Applications"
        let logs = DeveloperSwitch.isOn(environment: environment)
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let look = Self.look()
            DispatchQueue.main.async {
                if logs {
                    FileHandle.standardError.write(Data("cozydev: disk: \(look.images.count) images, \(look.ours.count) ours -> \(look.step)\n".utf8))
                }
                guard let self, case .ask(let volume, let form) = look.step else { return then() }
                self.show(.ask(form: form, homeFolder: homeFolder)) { answer in
                    guard answer == .alertFirstButtonReturn else { return then() }
                    self.carryOut(form, volume: volume, then: then)
                }
            }
        }
    }

    /// Shows `sheet` over the front window, and hands on the button that was pressed.
    func show(_ sheet: Sheet, then: @escaping (NSApplication.ModalResponse) -> Void = { _ in }) {
        let made = sheet.make()
        if let window = window() {
            made.beginSheetModal(for: window, completionHandler: then)
        } else {
            then(made.runModal())
        }
    }

    /// Ejects off the main thread, then trashes or reveals as the form says, and says what went wrong, if anything.
    private func carryOut(_ form: DiskQuestion.Form, volume: URL, then: @escaping () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome = DiskQuestion.carryOut(
                form, volume: volume, eject: DiskImages.eject,
                // To the Trash, from where it can be put back.
                trash: { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) },
                reveal: { file in DispatchQueue.main.async { NSWorkspace.shared.activateFileViewerSelecting([file]) } })
            DispatchQueue.main.async {
                guard let self else { return then() }
                switch outcome {
                case .done: then()
                case .busy: self.show(.busy) { _ in then() }
                case .notTrashed:
                    guard case .ejectAndTrash(let file) = form else { return then() }
                    self.show(.notTrashed(name: file.lastPathComponent)) { _ in then() }
                }
            }
        }
    }
}
