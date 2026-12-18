import Foundation
import CozyCore

/// The scene file the app shows, and how it loads it: Lighthouse from the bundle's `themes` folder, or the doc that
/// `COZYDEV_THEME=<path>` names. A file that does not load leaves the windows in plain ink, with one line saying
/// which file and why.
public enum SceneFile {
    /// The theme the app ships, `<name>.scene.json` in `Contents/Resources/themes`.
    public static let bundledTheme = "lighthouse"

    /// The file to load: `COZYDEV_THEME` when it is set and not empty, else the bundled theme under `resources`;
    /// nil when there is neither.
    public static func url(environment: [String: String], resources: URL?) -> URL? {
        if let path = environment["COZYDEV_THEME"], !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        }
        return resources?.appendingPathComponent("themes", isDirectory: true)
            .appendingPathComponent("\(bundledTheme).scene.json")
    }

    /// The scene from `url(environment:resources:)`, or nil after one line to `log` naming the file and the
    /// first thing wrong with it. `world` is asked once a tick; `pinnedDate` fixes the clock the world is seen at.
    public static func load(
        environment: [String: String], resources: URL?, world: @escaping () -> WorldInputs,
        pinnedDate: (() -> Date)? = nil, log: (String) -> Void
    ) -> DocScene? {
        guard let url = url(environment: environment, resources: resources) else {
            log("cozydev: no scene, the windows show plain ink: no theme to load (no resources folder)")
            return nil
        }
        do {
            return try DocScene.load(url, world: world, pinnedDate: pinnedDate)
        } catch let error as DocSceneError {
            log("cozydev: no scene, the windows show plain ink: \(Self.oneLine(error.description))")
        } catch {
            log("cozydev: no scene, the windows show plain ink: \(url.path): \(Self.oneLine("\(error)"))")
        }
        return nil
    }

    /// For the developer tools, which watch the doc `COZYDEV_THEME` names: the scene as `load` gives it, or, when it
    /// does not load, `InkContent` in its place after one more line saying the scene waits for a good doc, which
    /// the reload then brings in.
    public static func loadOrWait(
        environment: [String: String], resources: URL?, world: @escaping () -> WorldInputs,
        pinnedDate: (() -> Date)? = nil, log: (String) -> Void
    ) -> SceneContent {
        if let doc = load(environment: environment, resources: resources, world: world, pinnedDate: pinnedDate, log: log) {
            return doc
        }
        let path = url(environment: environment, resources: resources)?.path ?? "the theme"
        log("cozydev: the scene waits for a good doc at \(path): plain ink until then")
        return InkContent()
    }

    /// The scene file at `url` read again for the developer tools' reload, through the same reader and validation as
    /// `load`, or nil after one line to `log` saying the last good scene stays and why.
    public static func reload(
        _ url: URL, world: @escaping () -> WorldInputs, pinnedDate: (() -> Date)? = nil, log: (String) -> Void
    ) -> DocScene? {
        let data: Data
        do {
            data = try DocScene.read(url)
        } catch {
            log("cozydev: reload: kept the last scene: \(Self.oneLine("\(error)"))")
            return nil
        }
        return reload(data, from: url, world: world, pinnedDate: pinnedDate, log: log)
    }

    /// The same for bytes already read with `DocScene.read`, so the developer tools read the doc once a change and
    /// the bytes they compare with the last shown are the bytes the reader is given.
    public static func reload(
        _ data: Data, from url: URL, world: @escaping () -> WorldInputs, pinnedDate: (() -> Date)? = nil,
        log: (String) -> Void
    ) -> DocScene? {
        reloadDoc(data, from: url, log: log).map { DocScene(doc: $0, world: world, pinnedDate: pinnedDate) }
    }

    /// The doc in bytes already read, decoded for a reload through the same reader and validation, or nil after the
    /// same one line `reload` logs: for the app, which makes every scene from a doc in one place.
    public static func reloadDoc(_ data: Data, from url: URL, log: (String) -> Void) -> SceneDoc? {
        do {
            return try DocScene.decode(data, from: url)
        } catch let error as DocSceneError {
            log("cozydev: reload: kept the last scene: \(Self.oneLine(error.description))")
        } catch {
            log("cozydev: reload: kept the last scene: \(url.path): \(Self.oneLine("\(error)"))")
        }
        return nil
    }

    /// What a launch shows.
    public struct Launch {
        /// A `DocScene`, or `InkContent` when nothing loads.
        public let content: SceneContent
        /// The catalogue id shown; nil for `COZYDEV_THEME`'s doc, the stored preview and ink.
        public let shown: String?
        /// The file shown, and its bytes as read; nil for ink. A glyph theme's bytes are nil too, so nothing reloads it.
        public let file: URL?
        public let bytes: Data?
        /// The stored choice, when it is on the list but did not load.
        public let missed: ThemeEntry?
        /// The user's own theme shown, with the title its file gives; nil otherwise.
        public let own: ThemeEntry?
        /// The stored choice names no theme that is there: the caller clears it.
        public let forget: Bool
        /// The environment or the stored preview named the theme, so no pick from the menu is taken.
        public let pinned: Bool
    }

    /// The cap a glyph file is read under (`GlyphFile.fileLimit(of:)`): that of the densities and canvas its head
    /// gives, each head read by its length; for a file of forms its table and every part's cap together; for a file
    /// whose cap cannot be told, a file of one density's, and the reader then says what is wrong with it.
    public static func glyphLimit(of file: URL) -> Int { GlyphFile.fileLimit(of: file) }

    /// An entry's bytes by the way its kind is read: an own theme's never through a link, a bundled one's as before.
    public static func read(_ entry: ThemeEntry) throws -> Data {
        entry.own ? try DocScene.read(entry.file, followsLinks: false) : try DocScene.read(entry.file)
    }

    /// Decides the scene a launch shows: `COZYDEV_THEME`'s doc when it is set (and only it: a doc that does not
    /// load gives ink; a glyph theme, told by its first bytes, is read under its own cap and shown by `makeGlyphs`
    /// only with `COZYDEV_DEV=1`, and refused as needing a newer cozydev without it; a theme with a screen form is shown
    /// as `GlyphFormScenes`, each form made by `makeGlyphs` from its own part), else the stored preview
    /// (`PreviewMode.file`), a glyph theme shown as `COZYDEV_THEME`'s is with the switch on, else the bundled entry
    /// `chosen` names, else the user's own theme of that id whose file is there, else lighthouse. The environment's
    /// doc and the preview pin the theme (`Launch.pinned`), ink included. `make` turns a decoded doc into a scene, so this
    /// builds nothing itself. With `waitsForDoc`, the developer tools' `watchesDoc`, a bad environment doc also
    /// logs the line `loadOrWait` does.
    public static func launch(
        environment: [String: String], resources: URL?, catalog: ThemeCatalog, chosen: String?,
        own: ThemeFolder?, preview: URL?, waitsForDoc: Bool, make: (SceneDoc) -> SceneContent,
        makeGlyphs: @escaping (GlyphTheme, GlyphScene.Denser?) -> GlyphScene, log: (String) -> Void
    ) -> Launch {
        let inkLine = "cozydev: no scene, the windows show plain ink: "
        func ink(missed: ThemeEntry? = nil, forget: Bool = false, pinned: Bool = false) -> Launch {
            Launch(content: InkContent(), shown: nil, file: nil, bytes: nil, missed: missed, own: nil, forget: forget,
                   pinned: pinned)
        }
        var failure = ""
        /// The file read and decoded, or nil with the one-line reason in `failure`.
        func attempt(_ url: URL) -> (doc: SceneDoc, bytes: Data)? {
            do {
                let bytes = try DocScene.read(url)
                return (try DocScene.decode(bytes, from: url), bytes)
            } catch let error as DocSceneError {
                failure = oneLine(error.description)
            } catch {
                failure = "\(url.path): \(oneLine("\(error)"))"
            }
            return nil
        }

        /// A glyph theme's file read under its own cap and made by `makeGlyphs`, or nil with the reason in `failure`.
        func glyphs(_ file: URL) -> Launch? {
            do {
                let limit = glyphLimit(of: file)
                let bytes = try PlainFile.read(file, limit: limit, followsLinks: true)
                // A theme with a screen form shows each view the form it is for, each read from its own part when a
                // view first asks for it; a theme of the strip alone is the one scene it always was.
                if bytes.starts(with: GlyphFile.formsMagic) {
                    let forms = try GlyphFile.forms(of: bytes)
                    let maker: GlyphFormScenes.Maker = { form in
                        let part = try GlyphFile.part(bytes, form: form)
                        let theme = try GlyphFile.read(part, density: 1)
                        var denser: GlyphScene.Denser?
                        if theme.canvas.densities.count > 1 {
                            denser = { @Sendable density in try GlyphFile.read(part, density: density) }
                        }
                        return makeGlyphs(theme, denser)
                    }
                    return Launch(content: GlyphFormScenes(forms: forms, maker: maker), shown: nil, file: file,
                                  bytes: nil, missed: nil, own: nil, forget: false, pinned: true)
                }
                let theme = try GlyphFile.read(bytes, density: 1)
                // The file's other densities are read from its bytes as they were at launch, off the thread that
                // draws; a file of one density keeps none.
                var denser: GlyphScene.Denser?
                if theme.canvas.densities.count > 1 {
                    denser = { @Sendable density in try GlyphFile.read(bytes, density: density) }
                }
                // No bytes: the developer's reload is format 1's, so a rebaked glyph theme is seen by starting the
                // app again.
                return Launch(content: makeGlyphs(theme, denser), shown: nil, file: file, bytes: nil, missed: nil,
                              own: nil, forget: false, pinned: true)
            } catch PlainFile.Refusal.tooLarge {
                failure = "\(file.path): the file is over \(glyphLimit(of: file)) bytes"
            } catch let error as GlyphFileError {
                failure = "\(file.path): \(oneLine(error.description))"
            } catch {
                failure = "\(file.path): cannot be read: \(oneLine("\(error)"))"
            }
            return nil
        }

        if let named = environment["COZYDEV_THEME"], !named.isEmpty {
            let file = URL(fileURLWithPath: (named as NSString).expandingTildeInPath)
            // A glyph theme is told by its first bytes, before format 1's cap, which it may well be over.
            if let head = PlainFile.head(file, count: GlyphFile.magic.count, followsLinks: true),
               GlyphFile.isGlyphFile(head) {
                if environment["COZYDEV_DEV"] == "1" {
                    if let shown = glyphs(file) { return shown }
                } else {
                    failure = "\(file.path): needs a newer cozydev"
                }
                log(inkLine + failure)
                // The developer's reload reads format 1 only, so a glyph file mended is seen at the app's next start.
                if waitsForDoc { log("cozydev: a glyph theme is read when the app starts: start it again once \(file.path) is baked") }
                return ink(pinned: true)
            }
            if let read = attempt(file) {
                return Launch(content: make(read.doc), shown: nil, file: file, bytes: read.bytes, missed: nil,
                              own: nil, forget: false, pinned: true)
            }
            log(inkLine + failure)
            if waitsForDoc { log("cozydev: the scene waits for a good doc at \(file.path): plain ink until then") }
            return ink(pinned: true)
        }

        // The stored preview is a glyph theme kept by `cozydev-theme app preview`, shown without the developer's
        // switch; one that does not read gives ink and pins the theme as the environment's would, until it is
        // kept again or taken away.
        if let preview {
            if let shown = glyphs(preview) { return shown }
            log(inkLine + failure)
            return ink(pinned: true)
        }

        var order: [ThemeEntry] = []
        var missed: ThemeEntry?
        var forget = false
        if let chosen {
            if let bundled = catalog.entries.first(where: { $0.id == chosen }) {
                order.append(bundled)
            } else if let own, let file = own.file(chosen), Self.isPlainFile(file) {
                do {
                    let bytes = try DocScene.read(file, followsLinks: false)
                    let doc = try DocScene.decode(bytes, from: file)
                    if let entry = own.entry(chosen, title: doc.title) {
                        return Launch(content: make(doc), shown: chosen, file: file, bytes: bytes, missed: nil,
                                      own: entry, forget: false, pinned: false)
                    }
                } catch let error as DocSceneError {
                    failure = oneLine(error.description)
                } catch {
                    failure = "\(file.path): \(oneLine("\(error)"))"
                }
                missed = own.entry(chosen, title: chosen)
                log("cozydev: the chosen theme \(chosen) did not load, \(ThemeCatalog.fallback) is tried: "
                    + ThemeCatalog.said(failure))
            } else {
                // Nothing there; with no list at all the bundle is what is missing, not the user's choice.
                forget = !catalog.entries.isEmpty
            }
        }
        if let lighthouse = catalog.entry(ThemeCatalog.fallback), !order.contains(lighthouse) { order.append(lighthouse) }
        var candidates: [(id: String?, file: URL)] = order.map { ($0.id, $0.file) }
        if catalog.entries.isEmpty, let resources {
            candidates.append((nil, resources.appendingPathComponent("themes", isDirectory: true)
                .appendingPathComponent("\(bundledTheme).scene.json")))
        }
        guard !candidates.isEmpty else {
            log(inkLine + (resources == nil ? "no theme to load (no resources folder)"
                : "no theme to load (\(ThemeCatalog.fallback) is not on the theme list)"))
            return ink(forget: forget)
        }

        for (index, candidate) in candidates.enumerated() {
            if let read = attempt(candidate.file) {
                return Launch(content: make(read.doc), shown: candidate.id, file: candidate.file, bytes: read.bytes,
                              missed: missed, own: nil, forget: forget, pinned: false)
            }
            if index == 0, let chosen, candidate.id == chosen {
                missed = order.first
                if candidates.count > 1 {
                    log("cozydev: the chosen theme \(chosen) did not load, \(ThemeCatalog.fallback) is tried: \(failure)")
                }
            }
        }
        log(inkLine + failure)
        return ink(missed: missed, forget: forget)
    }

    /// Whether `lstat` says the path is a plain file: a link, a folder or a pipe is not.
    private static func isPlainFile(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG
    }

    /// The text on one line: a reader's message may quote JSON with its newlines.
    static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
