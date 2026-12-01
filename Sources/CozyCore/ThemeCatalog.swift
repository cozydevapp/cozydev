import Foundation

/// One theme the menu offers: its id, the title the menu shows and the baked scene file.
public struct ThemeEntry: Equatable, Sendable {
    /// The file's name without ".scene.json".
    public let id: String
    /// As the menu shows it.
    public let title: String
    public let file: URL
    /// True for a theme of the user's own folder; false for a bundled one.
    public let own: Bool
    /// True for a shipped theme someone shared; false for the five and for an own theme.
    public let community: Bool
    /// Who made it, as the menu shows it (`ThemeCatalog.author`). Nil without one.
    public let author: String?

    init(id: String, title: String, file: URL, own: Bool = false, community: Bool = false, author: String? = nil) {
        self.id = id
        self.title = title
        self.file = file
        self.own = own
        self.community = community
        self.author = author
    }
}

/// One row of the Themes menu above its three commands.
public enum ThemeMenuRow: Equatable, Sendable { case theme(ThemeEntry), separator, communityHeader, ownHeader }

/// The themes that ship in the bundle: the rows of `bundled.json` whose scene file lies beside it. The list is
/// the only source of ids, so nothing a file name or a stored choice says ever becomes a path.
public struct ThemeCatalog: Equatable, Sendable {
    public static let listName = "bundled.json"
    public static let fallback = "lighthouse"
    public static let titleLimit = 40
    /// As long as a title, and as long as a GitHub account's name (39), so an alias that is one is never cut.
    public static let authorLimit = 40
    /// The longest id, apart from the title's cut: the choice file, the remote's word and the bundle script hold to it.
    public static let idLimit = 40
    static let listLimit = 64 * 1024

    /// In the list's order.
    public let entries: [ThemeEntry]
    /// The user's own themes as last read, by id; never one with a bundled theme's id.
    public var own: [ThemeEntry] = []
    /// The ids of community rows left out because their author cleaned to nothing; the app logs them.
    public let dropped: [String]

    private struct List: Decodable {
        struct Row: Decodable { let id: String; let title: String; let community: Bool?; let author: String? }
        let themes: [Row]
    }

    /// The bundle's Contents/Resources/themes; nil, a missing or a broken list gives no entries.
    public init(folder: URL?) {
        guard let folder, let data = Self.readList(folder.appendingPathComponent(Self.listName)),
              let list = try? JSONDecoder().decode(List.self, from: data)
        else { entries = []; dropped = []; return }
        var seen = Set<String>()
        var kept: [ThemeEntry] = []
        var dropped: [String] = []
        for row in list.themes where Self.isID(row.id) && !seen.contains(row.id) {
            // A shared theme is shown with the name of who made it, or not at all.
            let community = row.community == true
            let author = community ? Self.author(row.author ?? "") : nil
            if author == "" {
                dropped.append(row.id)
                continue
            }
            let file = folder.appendingPathComponent("\(row.id).scene.json")
            guard Self.isRegularFile(file) else { continue }
            seen.insert(row.id)
            let title = Self.shown(row.title)
            kept.append(ThemeEntry(
                id: row.id, title: title.isEmpty ? row.id : title, file: file, community: community, author: author))
        }
        entries = kept
        self.dropped = dropped
    }

    /// The menu's rows: the five; a separator, the Community header and the shared themes, when there are any; a
    /// separator, the My Themes header and the own themes, when there are any.
    public static func menuRows(bundled: [ThemeEntry], own: [ThemeEntry]) -> [ThemeMenuRow] {
        var rows = bundled.filter { !$0.community }.map(ThemeMenuRow.theme)
        func section(_ header: ThemeMenuRow, _ entries: [ThemeEntry]) {
            guard !entries.isEmpty else { return }
            if !rows.isEmpty { rows.append(.separator) }
            rows.append(header)
            rows += entries.map(ThemeMenuRow.theme)
        }
        section(.communityHeader, bundled.filter(\.community))
        section(.ownHeader, own)
        return rows
    }

    /// A bundled theme first, then an own one: a bundled theme wins its id.
    public func entry(_ id: String) -> ThemeEntry? {
        entries.first { $0.id == id } ?? own.first { $0.id == id }
    }

    /// 1...40 of a-z, 0-9 and "-".
    public static func isID(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        return (1...idLimit).contains(bytes.count)
            && bytes.allSatisfy { ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2D }
    }

    /// The title without control characters or the scalars that reorder or break a line, cut to `titleLimit`
    /// characters. A title with nothing to see in it (white space and format characters only) gives the empty
    /// string, so that the caller shows the id.
    public static func shown(_ title: String) -> String {
        let text = clean(title, characters: titleLimit)
        let blank = text.unicodeScalars.allSatisfy { $0.properties.isWhitespace || $0.properties.generalCategory == .format }
        return blank ? "" : text
    }

    /// An author as it may stand in the menu, the list and git: `shown`, without `<` and `>`, cut to `authorLimit`.
    /// "" when no letter or digit is left: git takes no name of punctuation alone.
    public static func author(_ text: String) -> String {
        let unbracketed = String(String.UnicodeScalarView(text.unicodeScalars.lazy.filter { $0 != "<" && $0 != ">" }))
        let name = clean(unbracketed.trimmingCharacters(in: .whitespaces), characters: authorLimit)
            .trimmingCharacters(in: .whitespaces)
        let named = name.unicodeScalars.contains {
            switch $0.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
                 .decimalNumber, .letterNumber, .otherNumber: return true
            default: return false
            }
        }
        return named ? name : ""
    }

    /// Text out of a file or an error, for a sheet's second line or the log: on one line, without the scalars
    /// `shown` drops, at most `Printable.longestText` characters and four times that many scalars.
    public static func said(_ text: String) -> String { cut(cleaned(text), characters: Printable.longestText) }

    /// `text` on one line and without the scalars `shown` drops, uncut: each line break a space, no control
    /// character, none that reorders or breaks a line.
    public static func cleaned(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.compactMap { scalar -> Unicode.Scalar? in
            if lineBreaks.contains(scalar.value) { return " " }
            if scalar.properties.generalCategory == .control || linebreakers.contains(scalar.value) { return nil }
            return scalar
        }))
    }

    private static let lineBreaks: Set<UInt32> = [0x0A, 0x0D, 0x2028, 0x2029]

    private static let linebreakers: Set<UInt32> = [
        0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069, 0x2028, 0x2029,
    ]

    /// Without control characters and the scalars that reorder or break a line; at most `4 * characters` scalars,
    /// cut on a character's boundary (a character of more scalars than that is cut out whole), then at most
    /// `characters` characters.
    private static func clean(_ text: String, characters: Int) -> String {
        let kept = String.UnicodeScalarView(text.unicodeScalars.lazy.filter {
            $0.properties.generalCategory != .control && !linebreakers.contains($0.value)
        })
        return cut(String(kept), characters: characters)
    }

    /// At most `4 * characters` scalars, cut on a character's boundary, then at most `characters` characters.
    private static func cut(_ kept: String, characters: Int) -> String {
        var out = String.UnicodeScalarView()
        var count = 0
        var scalars = 0
        for character in kept {
            scalars += character.unicodeScalars.count
            if count == characters || scalars > 4 * characters { break }
            out.append(contentsOf: character.unicodeScalars)
            count += 1
        }
        return String(out)
    }

    public enum Pick: Equatable { case take(ThemeEntry), refuse(String) }

    /// What the menu's and the remote's pick of `id` comes to: the entry, or why not on one line (the environment's
    /// COZYDEV_THEME names the doc; the id is not on the list).
    public func pick(_ id: String, environment: [String: String]) -> Pick {
        if let named = environment["COZYDEV_THEME"], !named.isEmpty {
            return .refuse("COZYDEV_THEME names the theme in this run, so a pick is not taken")
        }
        guard let entry = entry(id) else { return .refuse("no theme on the list has the id \(Self.shown(id))") }
        return .take(entry)
    }

    /// The list's bytes, or nil when it is not a plain file or is longer than `listLimit`. Opened without waiting
    /// and without following a link, as the garden file is.
    private static func readList(_ url: URL) -> Data? {
        try? PlainFile.read(url, limit: listLimit, followsLinks: false)
    }

    private static func isRegularFile(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG
    }
}
