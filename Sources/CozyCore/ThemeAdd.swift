import Foundation

/// A file read and found fit to add: what the question asks about and what a yes writes.
public struct ThemeAddition: Equatable, Sendable {
    /// `already`: the file is the folder's own, so nothing is written.
    public enum Kind: Equatable, Sendable { case new, replaces, already }
    public let id: String
    /// Through `ThemeCatalog.shown`; the id when that is empty.
    public let title: String
    /// As read; these are what is written.
    public let bytes: Data
    public let kind: Kind
}

/// Why a file was not added: for a sheet's two lines, or the remote's one.
public struct ThemeRefusal: Error, Equatable, Sendable {
    /// The file's name through `ThemeCatalog.shown`.
    public let file: String
    /// Through `ThemeCatalog.said`: one line, short.
    public let reason: String
    /// The reader's errors beyond the first; 0 otherwise.
    public let more: Int

    init(file: String, reason: String, more: Int = 0) {
        self.file = ThemeCatalog.shown(file)
        self.reason = ThemeCatalog.said(reason)
        self.more = more
    }
}

extension ThemeFolder {
    /// Why a write failed, in words for the refusal that tells it.
    struct WriteFailure: LocalizedError {
        let why: String
        var errorDescription: String? { why }

        static func errno(_ doing: String) -> WriteFailure {
            WriteFailure(why: "\(doing): \(String(cString: strerror(Foundation.errno)))")
        }
    }

    /// `text` cut to `most` scalars (at `most - 1` with `…` after); a cut that leaves a quotation open closes it.
    private static func quoted(_ text: String, most: Int) -> String {
        let scalars = Array(text.unicodeScalars)
        guard scalars.count > most else { return text }
        var cut = String(String.UnicodeScalarView(scalars[..<(most - 1)])) + "…"
        if cut.filter({ $0 == "\"" }).count % 2 == 1 { cut += "\"" }
        return cut
    }

    /// Off the main thread. Reads and judges `file`; writes nothing.
    /// `gate` judges a file that is new or replaces a theme, and answers a sentence of its own when it refuses it;
    /// it is not asked for a file the reader refuses, nor for one that already lies in the folder.
    /// `pinned`: the stored preview pins the theme in this run, so, as under COZYDEV_THEME, nothing is added.
    public func judge(_ file: URL, bundled: Set<String>, environment: [String: String], pinned: Bool = false,
                      gate: (SceneDoc) -> String? = { _ in nil })
        -> Result<ThemeAddition, ThemeRefusal>
    {
        let name = file.lastPathComponent
        func refuse(_ reason: String, more: Int = 0) -> Result<ThemeAddition, ThemeRefusal> {
            .failure(ThemeRefusal(file: name, reason: reason, more: more))
        }

        if let named = environment["COZYDEV_THEME"], !named.isEmpty {
            return refuse("COZYDEV_THEME names the theme in this run, so no theme is added")
        }
        if pinned { return refuse("the stored preview shows the theme in this run, so no theme is added") }

        // The user chose this file, so a link to a plain file is theirs to choose and is followed; but not one that
        // lies in the themes folder, whose files are never read through a link anywhere else.
        let inFolder = ownID(of: file)
        // A glyph theme is a format this list does not take yet, told by its first bytes before format 1's cap,
        // which a glyph file may well be over.
        if let head = PlainFile.head(file, count: GlyphFile.magic.count, followsLinks: inFolder == nil),
           GlyphFile.isGlyphFile(head) {
            return refuse("needs a newer cozydev")
        }
        let bytes: Data
        do {
            bytes = try PlainFile.read(file, limit: SceneDocReader.Caps.fileBytes, followsLinks: inFolder == nil)
        } catch PlainFile.Refusal.notPlain {
            return refuse("it is not a plain file")
        } catch PlainFile.Refusal.tooLarge {
            return refuse("it is over \(SceneDocReader.Caps.fileBytes) bytes")
        } catch PlainFile.Refusal.missing {
            return refuse("it cannot be read: it is not there")
        } catch PlainFile.Refusal.unreadable(let why) {
            return refuse("it cannot be read: \(why)")
        } catch {
            return refuse("it cannot be read: \(error.localizedDescription)")
        }

        let doc: SceneDoc
        switch SceneDocReader.read(bytes) {
        case .success(let read): doc = read
        case .failure(let errors):
            guard let first = errors.errors.first else { return refuse("it is not a scene file") }
            // cozydev's words first, what the file said after and short: a stranger's text is never the whole reason.
            let message = Self.quoted(first.message, most: 80)
            let path = first.path.isEmpty || first.message.contains("\"\(first.path)\"") ? "" : ", at \(Self.quoted(first.path, most: 40))"
            return refuse(message + path, more: errors.errors.count - 1)
        }

        let id: String
        let already: Bool
        if let own = inFolder {
            id = own
            already = true
        } else if ThemeCatalog.isID(doc.name) {
            id = doc.name
            already = false
        } else if let stem = Self.stem(name), ThemeCatalog.isID(stem) {
            id = stem
            already = false
        } else {
            return refuse("neither its name nor its file name is an id: 1 to 40 of a-z, 0-9 and -")
        }

        if bundled.contains(id) { return refuse("a theme that comes with cozydev has the id \(id)") }

        let kind: ThemeAddition.Kind
        var info = stat()
        if already {
            kind = .already
        } else if let target = self.file(id), lstat(target.path, &info) == 0 {
            kind = .replaces
        } else {
            guard ownCount(bundled: bundled) < Self.most else {
                return refuse("your themes folder holds \(Self.most) themes; remove one there first "
                    + "(cozydev > Themes > Show Themes Folder)")
            }
            kind = .new
        }
        if kind != .already, let why = gate(doc) { return refuse(why) }
        let shown = ThemeCatalog.shown(doc.title)
        return .success(ThemeAddition(id: id, title: shown.isEmpty ? id : shown, bytes: bytes, kind: kind))
    }

    /// Writes the addition's bytes as `<id>.cozytheme`, making the folder if it is not there, and gives its entry.
    /// An `already` writes nothing.
    ///
    /// The bytes go first to a new file in the folder whose name begins with a dot, so no listing takes it for a
    /// theme, and that file is then renamed over the theme's: a link lying there is replaced, never followed, and
    /// a reader sees the old file or the new, never half of one. When anything fails the new file is removed.
    public func write(_ addition: ThemeAddition) throws -> ThemeEntry {
        guard let target = file(addition.id), let entry = entry(addition.id, title: addition.title) else {
            throw WriteFailure(why: "the id is not an id")
        }
        if addition.kind == .already { return entry }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)

        let temporary = url.appendingPathComponent(".adding-\(UUID().uuidString)")
        let descriptor = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { throw WriteFailure.errno("the new file could not be made") }
        var done = false
        defer { if !done { unlink(temporary.path) } }

        // The mode is the file's whatever the umask says, as the folder's other themes would be.
        fchmod(descriptor, 0o644)
        let written = addition.bytes.withUnsafeBytes { buffer -> Bool in
            var offset = 0
            while offset < buffer.count {
                let count = Foundation.write(descriptor, buffer.baseAddress! + offset, buffer.count - offset)
                if count < 0 {
                    if Foundation.errno == EINTR { continue }
                    return false
                }
                offset += count
            }
            return true
        }
        if !written {
            let failure = WriteFailure.errno("the new file could not be written")
            close(descriptor)
            throw failure
        }
        guard close(descriptor) == 0 else { throw WriteFailure.errno("the new file could not be written") }
        guard rename(temporary.path, target.path) == 0 else {
            throw WriteFailure.errno("it could not take the place of \(target.lastPathComponent)")
        }
        done = true
        return entry
    }

    /// The id of a file that lies in this folder itself (its parent, links resolved, is the folder) and is named
    /// `<id>.cozytheme`; nil for any other.
    private func ownID(of file: URL) -> String? {
        let suffix = "." + Self.fileExtension
        let name = file.lastPathComponent
        guard name.hasSuffix(suffix) else { return nil }
        let id = String(name.dropLast(suffix.count))
        guard ThemeCatalog.isID(id), let parent = Self.real(file.deletingLastPathComponent()),
              let folder = Self.real(url), parent == folder
        else { return nil }
        return id
    }

    /// The file's name without the first of `.cozytheme`, `.scene.json` and `.json` that ends it.
    private static func stem(_ name: String) -> String? {
        for suffix in ["." + fileExtension, ".scene.json", ".json"] where name.hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
        }
        return nil
    }

    /// The plain files in the folder named by an id that is not bundled: the own themes a new one counts against.
    private func ownCount(bundled: Set<String>) -> Int {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return 0 }
        let suffix = "." + Self.fileExtension
        return names.filter { name in
            guard name.hasSuffix(suffix) else { return false }
            let id = String(name.dropLast(suffix.count))
            guard ThemeCatalog.isID(id), !bundled.contains(id), let file = file(id) else { return false }
            var info = stat()
            return lstat(file.path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG
        }.count
    }

    private static func real(_ url: URL) -> String? {
        guard let resolved = realpath(url.path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}

/// Takes files into the themes folder one at a time, each through the question. Everything runs on the main
/// thread but the judging and the writing, which run on `queue`; the callbacks come on the main thread.
public final class ThemeAdder {
    private let folder: ThemeFolder
    private let bundled: Set<String>
    private let environment: [String: String]
    private let pinned: Bool
    private let queue: DispatchQueue
    private let gate: @Sendable (SceneDoc) -> String?
    private var waiting: [URL] = []

    /// Asks whether the addition is wanted, and answers through the closure it is given; only the closure's first
    /// call counts. Not asked for `already`. While it is not set the answer is no.
    public var ask: ((ThemeAddition, @escaping (Bool) -> Void) -> Void)?
    /// Says a refusal, and calls the closure when it has been seen. While it is not set the next file comes at once.
    public var tell: ((ThemeRefusal, @escaping () -> Void) -> Void)?
    /// A theme is in the folder: written new, written over its id's, or already there.
    public var onAdded: ((ThemeEntry, ThemeAddition.Kind) -> Void)?
    /// From a file's judging until the last file waiting is done with.
    public private(set) var isBusy = false

    /// `pinned`: the stored preview pins the theme for the whole run, so every file is refused.
    public init(folder: ThemeFolder, bundled: Set<String>, environment: [String: String], pinned: Bool = false,
                queue: DispatchQueue = .global(qos: .userInitiated),
                gate: @escaping @Sendable (SceneDoc) -> String? = { _ in nil })
    {
        self.gate = gate
        self.folder = folder
        self.bundled = bundled
        self.environment = environment
        self.pinned = pinned
        self.queue = queue
    }

    /// The files are taken in order, behind any already waiting.
    public func add(_ files: [URL]) {
        waiting += files
        if !isBusy { takeNext() }
    }

    /// The remote's way: judged and written on the caller's thread with no question; `onAdded` is called.
    public func addNow(_ file: URL) -> Result<ThemeEntry, ThemeRefusal> {
        switch folder.judge(file, bundled: bundled, environment: environment, pinned: pinned, gate: gate) {
        case .failure(let refusal): return .failure(refusal)
        case .success(let addition):
            switch Self.write(addition, to: folder, file: file) {
            case .failure(let refusal): return .failure(refusal)
            case .success(let entry):
                onAdded?(entry, addition.kind)
                return .success(entry)
            }
        }
    }

    private func takeNext() {
        guard !waiting.isEmpty else { isBusy = false; return }
        isBusy = true
        let file = waiting.removeFirst()
        let (folder, bundled, environment, pinned, gate) = (self.folder, self.bundled, self.environment, self.pinned, self.gate)
        queue.async { [weak self] in
            let result = folder.judge(file, bundled: bundled, environment: environment, pinned: pinned, gate: gate)
            Self.onMain { self?.judged(result, file: file) }
        }
    }

    private func judged(_ result: Result<ThemeAddition, ThemeRefusal>, file: URL) {
        switch result {
        case .failure(let refusal): told(refusal)
        case .success(let addition) where addition.kind == .already: write(addition, file: file)
        case .success(let addition):
            guard let ask else { takeNext(); return }
            var answered = false
            ask(addition) { [weak self] yes in
                guard !answered else { return }
                answered = true
                if yes { self?.write(addition, file: file) } else { self?.takeNext() }
            }
        }
    }

    private func told(_ refusal: ThemeRefusal) {
        guard let tell else { takeNext(); return }
        var seen = false
        tell(refusal) { [weak self] in
            guard !seen else { return }
            seen = true
            self?.takeNext()
        }
    }

    private func write(_ addition: ThemeAddition, file: URL) {
        let folder = self.folder
        queue.async { [weak self] in
            let result = Self.write(addition, to: folder, file: file)
            Self.onMain {
                guard let self else { return }
                switch result {
                case .success(let entry):
                    self.onAdded?(entry, addition.kind)
                    self.takeNext()
                case .failure(let refusal):
                    self.told(refusal)
                }
            }
        }
    }

    private static func write(_ addition: ThemeAddition, to folder: ThemeFolder, file: URL)
        -> Result<ThemeEntry, ThemeRefusal>
    {
        do {
            return .success(try folder.write(addition))
        } catch {
            return .failure(ThemeRefusal(
                file: file.lastPathComponent,
                reason: "it could not be written to the themes folder: \(error.localizedDescription)"))
        }
    }

    /// Back on the main run loop in its common modes, so the next step goes on while a menu tracks or a sheet is up,
    /// and also from inside a run of the loop that a block on the main queue made, as a test on the main actor does.
    private static func onMain(_ block: @escaping () -> Void) {
        let main = CFRunLoopGetMain()
        CFRunLoopPerformBlock(main, CFRunLoopMode.commonModes.rawValue, block)
        CFRunLoopWakeUp(main)
    }
}
