import Foundation

/// The user's own themes: the folder `themes` in the state folder, holding `<id>.cozytheme` files whose content is a
/// `.scene.json`'s. An id out of a file name never becomes a path outside the folder, and nothing in a file is
/// shown before it has passed the reader.
public struct ThemeFolder: Equatable, Sendable {
    public static let folderName = "themes"
    public static let fileExtension = "cozytheme"
    /// The most own themes read; the rest wait.
    public static let most = 64

    public let url: URL

    public init(stateDirectory: URL) {
        url = stateDirectory.appendingPathComponent(Self.folderName, isDirectory: true)
    }

    /// `<url>/<id>.cozytheme`; nil for anything that is not an id, so no other text becomes a path.
    public func file(_ id: String) -> URL? {
        guard ThemeCatalog.isID(id) else { return nil }
        return url.appendingPathComponent("\(id).\(Self.fileExtension)")
    }

    /// An own theme's entry: its file in this folder, the title through `shown` (the id when that is empty), and
    /// `own` true. Nil for anything that is not an id. The one way any module makes an own entry.
    public func entry(_ id: String, title: String) -> ThemeEntry? {
        guard let file = file(id) else { return nil }
        let shown = ThemeCatalog.shown(title)
        return ThemeEntry(id: id, title: shown.isEmpty ? id : shown, file: file, own: true)
    }

    public struct Stamp: Equatable, Sendable {
        public let size: Int64
        public let modified: Double
    }

    public struct Listing: Equatable, Sendable {
        /// Those the reader took, by id, at most `most`.
        public var entries: [ThemeEntry]
        /// What this or an earlier listing judged, by id (lstat).
        public var stamps: [String: Stamp]
        /// Files past `most`, not judged.
        public var left: Int
        /// One line for each file newly found not to be shown.
        public var notes: [String]
        /// The files this listing read anew.
        public var read: Int

        public static let empty = Listing(entries: [], stamps: [:], left: 0, notes: [], read: 0)
    }

    /// Off the main thread. A file whose stamp is as `known` has it is not read again and gives no note again.
    public func list(known: Listing = .empty, bundled: Set<String>) -> Listing {
        var listing = Listing.empty
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return listing }
        let suffix = "." + Self.fileExtension
        let ids = names.compactMap { name -> String? in
            guard name.hasSuffix(suffix) else { return nil }
            let id = String(name.dropLast(suffix.count))
            return ThemeCatalog.isID(id) ? id : nil
        }.sorted()
        let before = Dictionary(known.entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var judged = 0
        for id in ids {
            guard let file = file(id) else { continue }
            let name = file.lastPathComponent
            var info = stat()
            guard lstat(file.path, &info) == 0 else { continue }
            let stamp = Stamp(
                size: Int64(info.st_size),
                modified: Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1e9)

            if bundled.contains(id) || info.st_mode & S_IFMT != S_IFREG {
                listing.stamps[id] = stamp
                if known.stamps[id] != stamp {
                    let why = bundled.contains(id) ? "a bundled theme has this id" : "not a plain file"
                    listing.notes.append(Self.note(name, why))
                }
                continue
            }
            judged += 1
            if judged > Self.most { listing.left += 1; continue }

            if known.stamps[id] == stamp {
                listing.stamps[id] = stamp
                if let entry = before[id] { listing.entries.append(entry) }
                continue
            }
            listing.read += 1
            listing.stamps[id] = stamp
            autoreleasepool {
                switch Self.take(file) {
                case .success(let title): if let entry = entry(id, title: title) { listing.entries.append(entry) }
                case .failure(let why): listing.notes.append(Self.note(name, why.text))
                }
            }
        }
        if listing.left > 0, listing.left != known.left {
            listing.notes.append(Self.note(nil, "\(listing.left) more files than the \(Self.most) shown, left unread"))
        }
        return listing
    }

    private struct Why: Error { let text: String }

    private static func take(_ file: URL) -> Result<String, Why> {
        let data: Data
        do {
            data = try PlainFile.read(file, limit: SceneDocReader.Caps.fileBytes, followsLinks: false)
        } catch PlainFile.Refusal.tooLarge {
            return .failure(Why(text: "the file is longer than \(SceneDocReader.Caps.fileBytes) bytes"))
        } catch PlainFile.Refusal.notPlain {
            return .failure(Why(text: "not a plain file"))
        } catch PlainFile.Refusal.missing {
            return .failure(Why(text: "the file went away"))
        } catch PlainFile.Refusal.unreadable(let reason) {
            return .failure(Why(text: "could not be read: \(reason)"))
        } catch {
            return .failure(Why(text: "could not be read"))
        }
        switch SceneDocReader.read(data) {
        case .success(let doc): return .success(doc.title)
        case .failure(let errors):
            guard let first = errors.errors.first else { return .failure(Why(text: "not a scene file")) }
            let more = errors.errors.count > 1 ? " (and \(errors.errors.count - 1) more)" : ""
            let at = first.path.isEmpty ? "" : "\(first.path): "
            return .failure(Why(text: "\(at)\(first.message)\(more)"))
        }
    }

    private static func note(_ name: String?, _ text: String) -> String {
        "cozydev: themes folder: " + ThemeCatalog.said(name.map { "\($0): \(text)" } ?? text)
    }
}
