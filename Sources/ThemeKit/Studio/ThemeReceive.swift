import CozyCore
import CryptoKit
import Foundation

/// `cozydev-theme receive <issue number | file> [--accept] [--json]`, in a checkout only.
///
/// A shared theme (`SharedTheme`) comes from an issue of `ThemeShare.repository`, fetched with `gh`, or from a file
/// given. It is written only under `build/received/<id>/`, baked again there in the bake's sandbox, held to `check`,
/// measured against Lighthouse and given a page. Everything out of the file is a stranger's text: it is shown cleaned, and
/// the id, the title and the author are those of the bake made here, never the file's own.
public enum ThemeReceive {
    public enum Source: Equatable { case issue(Int), file(URL) }

    public struct Issue: Equatable {
        /// The login.
        public var author: String
        public var body: String
        /// Oldest first.
        public var comments: [Comment]

        public struct Comment: Equatable {
            public var author: String, body: String

            public init(author: String, body: String) {
                self.author = author
                self.body = body
            }
        }

        public init(author: String, body: String, comments: [Comment]) {
            self.author = author
            self.body = body
            self.comments = comments
        }
    }

    /// What `gh` is asked, all of it reading: an issue of `ThemeShare.repository`, the bytes at an attachment's
    /// address, a login's id.
    public struct GitHub {
        public var issue: (Int) throws -> Issue
        public var download: (URL) throws -> Data
        public var userID: (String) throws -> Int

        public init(
            issue: @escaping (Int) throws -> Issue, download: @escaping (URL) throws -> Data,
            userID: @escaping (String) throws -> Int
        ) {
            self.issue = issue
            self.download = download
            self.userID = userID
        }

        /// `gh issue view`, `gh auth token` handed to curl for the attachment, and `gh api users/<login>`.
        public static let gh = GitHub(issue: ghIssue, download: ghDownload, userID: ghUserID)
    }

    /// What a reception left for `--accept`: `build/received/<id>/record.json`.
    public struct Record: Codable, Equatable {
        /// From the bake made here.
        public var id: String, title: String, author: String
        /// Of the received file.
        public var sha256: String
        public var issue: Int?, login: String?
        /// Nil for a file with no issue.
        public var ticked: Bool?
        /// The bake here against the file's `scene`.
        public var sameBytes: Bool

        public init(
            id: String, title: String, author: String, sha256: String, issue: Int?, login: String?, ticked: Bool?,
            sameBytes: Bool
        ) {
            self.id = id
            self.title = title
            self.author = author
            self.sha256 = sha256
            self.issue = issue
            self.login = login
            self.ticked = ticked
            self.sameBytes = sameBytes
        }
    }

    /// The reception's folder under the checkout.
    static func folder(_ id: String, in checkout: URL) -> URL {
        checkout.appendingPathComponent("build/received/\(id)", isDirectory: true)
    }

    // MARK: What is read out of an issue

    static let attachmentPrefix = "https://github.com/user-attachments/files/"

    /// The address of the latest attachment that the issue's author posted, in the body or a comment of theirs,
    /// and how many of theirs there were; nil when there is none. An address counts only when the whole of it is
    /// `https://github.com/user-attachments/files/<digits>/<a plain file name>.json`.
    public static func attachment(in issue: Issue) -> (url: URL, of: Int)? {
        let theirs = [issue.body] + issue.comments.filter { $0.author == issue.author }.map(\.body)
        let found = theirs.flatMap(addresses)
        guard let last = found.last, let url = URL(string: last) else { return nil }
        return (url, found.count)
    }

    /// The attachments' addresses in a post, in their order. A post is cut into words at white space and at the
    /// marks Markdown sets round a link, and a word counts only when it is an address whole.
    static func addresses(in text: String) -> [String] {
        let breaks = Set("()<>[]\"'`".unicodeScalars)
        let words = text.unicodeScalars.split { $0.properties.isWhitespace || breaks.contains($0) }
        return words.map { String(String.UnicodeScalarView($0)) }.filter(isAttachment)
    }

    static func isAttachment(_ word: String) -> Bool {
        guard word.hasPrefix(attachmentPrefix) else { return false }
        let parts = word.dropFirst(attachmentPrefix.count).split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let (number, name) = (parts[0], parts[1])
        guard (1...20).contains(number.count), number.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }) else {
            return false
        }
        let stem = name.dropLast(".json".count)
        guard name.hasSuffix(".json"), (1...128).contains(stem.count), stem.first != "." else { return false }
        return stem.unicodeScalars.allSatisfy {
            ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "-" || $0 == "_"
                || $0 == "."
        }
    }

    /// Whether the form's boxes are ticked in the issue's first post: two or more task lines (`- [x]` or
    /// `- [X]`), none of them open.
    public static func ticked(_ body: String) -> Bool {
        var ticks = 0
        for line in body.split(whereSeparator: \.isNewline) {
            let text = line.drop { $0 == " " || $0 == "\t" }
            guard text.hasPrefix("- ["), text.count >= 5 else { continue }
            let mark = text[text.index(text.startIndex, offsetBy: 3)]
            let close = text[text.index(text.startIndex, offsetBy: 4)]
            guard close == "]" else { continue }
            switch mark {
            case "x", "X": ticks += 1
            case " ": return false
            default: continue
            }
        }
        return ticks >= 2
    }

    /// A GitHub login: 1 to 39 of a-z, A-Z, 0-9 and `-`.
    static func isLogin(_ text: String) -> Bool {
        let scalars = text.unicodeScalars
        return (1...39).contains(scalars.count) && scalars.allSatisfy {
            ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "-"
        }
    }

    /// The shortest line, trimmed, that is counted as copied: shorter ones (a brace, `return t;`) stand in any code.
    static let copiedLine = 12

    /// The lines of `sources` that stand word for word in a shipped theme's source, by shipped file: a line counts
    /// when, trimmed, it has 12 characters or more. Each distinct line of `sources` counts once in a file, however
    /// often it is written, and a line that stands in two or more of the shipped themes is left out: that is the
    /// skeleton every theme starts from (`const t = cozy.theme({`), not a copy.
    public static func verbatim(sources: [String: String], shipped: URL) -> [(theme: String, file: String, lines: Int)] {
        func lines(_ text: String) -> Set<String> {
            Set(text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.count >= copiedLine })
        }
        let received = sources.values.reduce(into: Set<String>()) { $0.formUnion(lines($1)) }
        guard !received.isEmpty else { return [] }
        let manager = FileManager.default
        // Each shipped theme's files, with their lines.
        var themes: [(theme: String, files: [(name: String, lines: Set<String>)])] = []
        for theme in ((try? manager.contentsOfDirectory(atPath: shipped.path)) ?? []).sorted() where !theme.hasPrefix(".") {
            let folder = shipped.appendingPathComponent(theme, isDirectory: true)
            var isFolder: ObjCBool = false
            guard manager.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else { continue }
            var files: [(name: String, lines: Set<String>)] = []
            for file in ((try? manager.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() where file.hasSuffix(".js") {
                guard let text = try? String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8) else { continue }
                files.append((file, lines(text)))
            }
            themes.append((theme, files))
        }
        // How many themes each received line stands in.
        var standsIn: [String: Int] = [:]
        for theme in themes {
            let all = theme.files.reduce(into: Set<String>()) { $0.formUnion($1.lines) }
            for line in received.intersection(all) { standsIn[line, default: 0] += 1 }
        }
        let copied = received.filter { standsIn[$0] == 1 }
        var found: [(theme: String, file: String, lines: Int)] = []
        for theme in themes {
            for file in theme.files {
                let count = copied.intersection(file.lines).count
                if count > 0 { found.append((theme.theme, file.name, count)) }
            }
        }
        return found
    }

    // MARK: The run

    /// What `--json` gives: the reception's folder and its record.
    struct Output: Encodable {
        var folder: String
        var record: Record
    }

    /// The window sizes the cost is measured at, each a run by day.
    static var costOptions: [(label: String, options: ShotOptions)] {
        var full = ShotOptions(at: Check.dayDate)
        (full.width, full.height) = ShotOptions.fullSize
        return [("960 × 600", ShotOptions(at: Check.dayDate)), ("full", full)]
    }

    public static func run(
        source: Source, accept: Bool, home: ToolHome, github: GitHub = .gh,
        cost: (URL, ShotOptions) throws -> CostReport = ThemeReceive.measured,
        page: (URL, URL) throws -> Void = ThemeReceive.page,
        git: ([String], URL) throws -> String = ThemeReceive.git
    ) throws -> StudioOutput {
        // A stranger's moments file is read leniently: an unknown field in it is a note in the check's lines, not a
        // refusal of the whole reception.
        try Moments.leniently {
            try receive(source: source, accept: accept, home: home, github: github, cost: cost, page: page, git: git)
        }
    }

    private static func receive(
        source: Source, accept: Bool, home: ToolHome, github: GitHub,
        cost: (URL, ShotOptions) throws -> CostReport, page: (URL, URL) throws -> Void,
        git: ([String], URL) throws -> String
    ) throws -> StudioOutput {
        let checkout = try home.checkout(for: "receive")
        let fetched = try fetch(source, github: github)
        if accept { return try accepting(fetched, checkout: checkout, home: home, github: github, git: git) }
        var lines = [fetched.line]
        let (data, issue, number, login) = (fetched.data, fetched.issue, fetched.number, fetched.login)

        // 2. Read under the caps; the id is the manifest's name, checked before anything is written.
        let (shared, id) = try identified(data)
        let rows = try shippedRows(home)
        guard !rows.contains(where: { $0.id == id && !$0.community }) else {
            throw StudioError("\(id) is the name of a theme cozydev ships; nothing was written")
        }

        // 3. The reception's folder, anew.
        let folder = folder(id, in: checkout)
        let theme = folder.appendingPathComponent("theme", isDirectory: true)
        let manager = FileManager.default
        if manager.fileExists(atPath: folder.path) || (try? manager.destinationOfSymbolicLink(atPath: folder.path)) != nil {
            try manager.removeItem(at: folder)
        }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try shared.write(into: theme)

        // 4. The bake, in the sandbox; its name must be the manifest's.
        let (sceneFile, baked) = try Origin.baking(try Bake.sceneFile(in: theme)) {
            URL(fileURLWithPath: try Bake.bake(folder: theme).outputPath)
        }
        let sceneData = try Data(contentsOf: sceneFile)
        let doc: SceneDoc
        switch SceneDocReader.read(sceneData) {
        case .success(let read): doc = read
        case .failure(let errors): throw errors
        }
        guard doc.name == id else {
            throw StudioError(
                "the bake names the theme \(Printable.name(doc.name)) (in cozy.theme) and its manifest \(id); a theme's "
                    + "two names are one, so it is not received")
        }
        let title = ThemeCatalog.shown(doc.title), author = ThemeCatalog.author(doc.author)
        lines.append(
            "receive: baked \(id) again in \(Origin.shown(theme.path)): "
                + "\(Printable.quoted(title.isEmpty ? id : title)) by \(author.isEmpty ? "no name" : Printable.quoted(author))")

        // 5. The bake made here against the file's scene.
        let sameBytes = sceneData == Data(shared.scene.utf8)
        if sameBytes {
            lines.append("receive: the bake made here is byte for byte the file's scene")
        } else {
            let stamp = shared.report.stamp.map { "a bundle stamped \(Printable.quoted($0))" } ?? "a checkout, with no stamp"
            var said = "receive: the bake made here differs from the file's scene, which came from \(stamp)"
            if case .success(let theirs) = SceneDocReader.read(Data(shared.scene.utf8)) {
                said += "; its scene says \(Printable.name(theirs.name)), "
                    + "\(Printable.quoted(ThemeCatalog.shown(theirs.title))) by \(Printable.quoted(ThemeCatalog.author(theirs.author)))"
            }
            lines.append(said + ". The bake made here is what would ship")
        }

        // 6. check on the folder, and the cost against lighthouse: a line each, never an end of the run.
        do {
            var checked: Origin?
            let findings = try Check.run(scene: theme, origin: &checked)
            let shown = findings.filter { $0.severity != .info }
            let fails = findings.filter { $0.severity == .fail }.count
            lines.append(
                "receive: check: " + (fails == 0 ? "no fail" : "\(fails) fail\(fails == 1 ? "" : "s")")
                    + (shown.count > fails ? ", \(shown.count - fails) warning\(shown.count - fails == 1 ? "" : "s")" : ""))
            lines += shown.map { "receive: check: \(ThemeCatalog.said("\($0.severity.rawValue.uppercased()) \($0.rule): \($0.detail)"))" }
        } catch {
            lines.append("receive: check could not run: \(ThemeCatalog.said("\(error)"))")
        }
        let lighthouse = home.shippedScene("lighthouse")
        for (label, options) in costOptions {
            do {
                let ours = try cost(sceneFile, options)
                let theirs = try cost(lighthouse, options)
                let ratio = Cost.compare(ours, against: theirs).ratio
                lines.append(
                    "receive: cost at \(label): \(String(format: "%.1f", ours.run.live.msPerSecond)) ms a second, lighthouse's "
                        + "\(String(format: "%.1f", theirs.run.live.msPerSecond)) in the same run "
                        + "(\(String(format: "%.2f", ratio)) ×), the guard \(ours.guardHolds ? "holds" : "steps"); "
                        + "guiding, a run each")
            } catch {
                lines.append("receive: the cost at \(label) could not be measured: \(ThemeCatalog.said("\(error)"))")
            }
        }

        // 7. What a look does not give.
        if let row = rows.first(where: { $0.id == id }) {
            var said = "receive: \(id) is on the list already, \(Printable.quoted(ThemeCatalog.shown(row.title)))"
                + (row.author.map { " by \(Printable.quoted(ThemeCatalog.author($0)))" } ?? "") + ": this is a new version"
            if let login {
                do {
                    let named = try git(["log", "-1", "--format=%ae", "--", "Themes/\(id)"], checkout)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if named.isEmpty {
                        said += "; no commit has touched Themes/\(id)/"
                    } else if named.lowercased().hasSuffix("+\(login.lowercased())@users.noreply.github.com") {
                        said += "; the commit that last touched Themes/\(id)/ names \(login), who shared this one too"
                    } else {
                        said += "; the commit that last touched Themes/\(id)/ names \(Printable.quoted(named)), not \(login)"
                    }
                } catch {
                    said += "; who shared it last could not be read: \(ThemeCatalog.said("\(error)"))"
                }
            }
            lines.append(said)
        } else if let standing = folderNotShared(id, rows: rows, checkout: checkout) {
            lines.append("receive: \(standing), so --accept refuses it until the theme is renamed or the folder moved")
        } else {
            lines.append("receive: \(id) is a new id on the list")
        }
        if !title.isEmpty,
            let other = rows.first(where: { $0.id != id && ThemeCatalog.shown($0.title).lowercased() == title.lowercased() })
        {
            lines.append("receive: the title \(Printable.quoted(title)) is \(other.id)'s on the list already")
        }
        let sources = shared.files.filter { $0.key.hasSuffix(".js") }
        let copied = verbatim(sources: sources, shipped: checkout.appendingPathComponent("Themes")).filter { $0.theme != id }
        if copied.isEmpty {
            lines.append("receive: no line of \(copiedLine) characters or more stands word for word in a shipped theme")
        } else {
            lines.append(
                "receive: lines that stand word for word in a shipped theme: "
                    + copied.map { "\($0.theme)/\($0.file) \($0.lines)" }.joined(separator: ", "))
        }
        let boxes = issue.map { ticked($0.body) }
        switch boxes {
        case true?: lines.append("receive: the form's boxes are ticked in the issue's first post")
        case false?: lines.append("receive: the form's boxes are not all ticked in the issue's first post; --accept will refuse it")
        case nil: lines.append("receive: a file with no issue has no boxes; accepting it is your word")
        }

        // 8. The page.
        let pageFolder = folder.appendingPathComponent("page", isDirectory: true)
        do {
            try page(theme, pageFolder)
            lines.append("receive: the page is \(Origin.shown(pageFolder.appendingPathComponent("index.html").path))")
        } catch {
            lines.append("receive: the page could not be made: \(ThemeCatalog.said("\(error)"))")
        }

        // 9. The record, whatever check, the cost and the page gave.
        let record = Record(
            id: id, title: doc.title, author: doc.author,
            sha256: sha256(data),
            issue: number, login: login, ticked: boxes, sameBytes: sameBytes)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(record).write(to: folder.appendingPathComponent("record.json"), options: .atomic)
        lines.append("receive: stage it with scripts/theme app start build/received/\(id)/theme")

        let output = Output(folder: folder.path, record: record)
        return StudioOutput(
            text: lines.joined(separator: "\n"), json: String(decoding: try encoder.encode(output), as: UTF8.self),
            origin: Origin(scenes: [baked]))
    }

    /// The file's bytes and where they came from.
    struct Fetched {
        var data: Data
        var issue: Issue?, number: Int?, login: String?
        /// What the output says of it.
        var line: String
    }

    /// 1. The file's bytes: the latest attachment the issue's author posted, or the file given.
    static func fetch(_ source: Source, github: GitHub) throws -> Fetched {
        switch source {
        case .issue(let n):
            let read = try github.issue(n)
            guard isLogin(read.author) else {
                throw StudioError(
                    "issue #\(n)'s author \(Printable.quoted(read.author)) is not a GitHub login; nothing was fetched")
            }
            guard let found = attachment(in: read) else {
                throw StudioError(
                    "issue #\(n) holds no shared theme that its author, \(read.author), attached; a file someone else "
                        + "attached is never taken")
            }
            let data: Data
            do {
                data = try github.download(found.url)
            } catch {
                throw StudioError(
                    "the attachment \(found.url.absoluteString) could not be fetched (\(ThemeCatalog.said("\(error)"))); "
                        + "save it from issue #\(n) by hand and give the file: scripts/theme receive <file>")
            }
            return Fetched(
                data: data, issue: read, number: n, login: read.author,
                line: "receive: issue #\(n) by \(read.author): took "
                    + (found.of == 1 ? "the file they attached" : "the latest of the \(found.of) files they attached")
                    + ", \(found.url.absoluteString)")
        case .file(let url):
            // Its size before it is read, as `SharedTheme.read` would refuse it after.
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard let values, values.isRegularFile == true, let size = values.fileSize else {
                throw StudioError("\(Printable.quoted(url.path)) is missing or not a file")
            }
            guard size <= SharedTheme.allBytes else {
                throw StudioError("the file is \(size) bytes, at most \(SharedTheme.allBytes) are read")
            }
            guard let read = try? Data(contentsOf: url) else {
                throw StudioError("\(Printable.quoted(url.path)) could not be read")
            }
            return Fetched(data: read, line: "receive: the file \(Origin.shown(url.path)), with no issue")
        }
    }

    /// 2. The file read under the caps, and its id: the manifest's name, which must be one cozydev takes.
    static func identified(_ data: Data) throws -> (shared: SharedTheme, id: String) {
        let shared = try SharedTheme.read(data)
        struct Named: Decodable { var name: String }
        guard let manifest = shared.files["manifest.json"],
            let id = (try? JSONDecoder().decode(Named.self, from: Data(manifest.utf8)))?.name
        else {
            throw StudioError("the file has no manifest.json with a name; nothing was written")
        }
        guard ThemeCatalog.isID(id) else {
            throw StudioError(
                "the manifest's name \(Printable.name(id)) is not an id cozydev takes: lower-case letters, digits and -, "
                    + "1 to \(ThemeCatalog.idLimit) of them; nothing was written")
        }
        guard !ThemeShare.remoteWords.contains(id) else {
            throw StudioError("\(id) is a word of cozydev's remote (theme \(id)), not a theme's name; nothing was written")
        }
        return (shared, id)
    }

    /// The list's rows, or a refusal when it is missing or names none, as `share` refuses it.
    static func shippedRows(_ home: ToolHome) throws -> [(id: String, title: String, community: Bool, author: String?)] {
        let rows = listRows(home.bundledList)
        guard !rows.isEmpty else {
            throw StudioError(
                "cannot read the list of the themes cozydev ships at \(Printable.quoted(home.bundledList.path)), or it "
                    + "names none; a broken Themes/bundled.json comes back with git restore")
        }
        return rows
    }

    /// The hex SHA-256 of `data`.
    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// The list's rows that are ids, with their titles and, for a shared theme, its author.
    static func listRows(_ list: URL) -> [(id: String, title: String, community: Bool, author: String?)] {
        struct List: Decodable {
            struct Row: Decodable { let id: String; let title: String?; let community: Bool?; let author: String? }
            let themes: [Row]
        }
        guard let data = FileManager.default.contents(atPath: list.path),
            let read = try? JSONDecoder().decode(List.self, from: data)
        else { return [] }
        return read.themes.filter { ThemeCatalog.isID($0.id) }.map { ($0.id, $0.title ?? "", $0.community == true, $0.author) }
    }

    // MARK: What runs by default

    /// A run by day for 10 s at the options' size, as `cost` runs one.
    public static func measured(_ scene: URL, _ options: ShotOptions) throws -> CostReport {
        try Cost.measure(scene: scene, options: options, seconds: 10)
    }

    /// The page's own moments, named so that none is the theme's: the day, dusk and night, and the alarm's three
    /// states at dusk, as stills of the whole frame; and the asking and the day again for the clips, over the strip.
    static var pageMoments: [Moment] {
        let watch = Moment.Watch(from: 0, to: 12)
        func signal(_ word: String) -> [Moment.Step] { [Moment.Step(at: 0, do: "signal \(word)")] }
        // The clips watch the strip a theme keeps its subject in, right of the text: its 240 points at 960 × 600
        // (a scene pixel a point there), from the frame's top, as up 600 is cut to it whatever the horizon, to its
        // foot, so the subject, the sky over it, the lantern and the man all show wherever the theme puts its
        // horizon. A clip moment of its own, as a still of a moment with regions would show the region and not the
        // whole frame.
        let strip = [Moment.Region.rect(fromRight: 240, up: 600, width: 240, height: 1200)]
        return [
            Moment(name: "received-day", at: "2026-10-26T13:00", watch: watch),
            Moment(name: "received-dusk", at: "2026-10-26T16:30", watch: watch),
            Moment(name: "received-night", at: "2026-10-26T22:00", watch: watch),
            Moment(name: "received-asking", at: "2026-10-26T16:30", steps: signal("asking"), watch: Moment.Watch(from: 0, to: 16)),
            Moment(name: "received-urgent", at: "2026-10-26T16:30", steps: signal("urgent"), watch: Moment.Watch(from: 0, to: 16)),
            Moment(name: "received-done", at: "2026-10-26T16:30", steps: signal("done"), watch: Moment.Watch(from: 0, to: 16)),
            Moment(
                name: "received-asking-moving", at: "2026-10-26T16:30", steps: signal("asking"),
                watch: Moment.Watch(from: 0, to: 16, regions: strip)),
            Moment(name: "received-day-moving", at: "2026-10-26T13:00", watch: Moment.Watch(from: 0, to: 12, regions: strip)),
        ]
    }

    /// The page of one column, the bake in `theme`, written into `out`: stills of the day, dusk, night and the
    /// alarm's three states, and the asking and the day in motion over the subject's strip. The stills have no text
    /// over them, as a moment cannot ask for it; the page's cost row says "not measured", as receive's own lines carry
    /// the cost.
    public static func page(_ theme: URL, _ out: URL) throws {
        let scene = try Bake.sceneFile(in: theme)
        let title: String
        switch SceneDocReader.read(try Data(contentsOf: scene)) {
        case .success(let doc): title = ThemeCatalog.shown(doc.title).isEmpty ? doc.name : ThemeCatalog.shown(doc.title)
        case .failure(let errors): throw errors
        }
        func row(_ moment: String, _ label: String, clip: Bool = false) -> PageSpec.Row {
            PageSpec.Row(moment: moment, label: label, note: nil, night: nil, clip: clip)
        }
        let spec = PageSpec(
            title: "Mottaget: \(title)",
            intro: ["Ett delat tema, bakat här ur sina källor. Stillbilderna i 2× är 2 px per punkt; rörelsen i helskärm är appens."],
            columns: [PageSpec.Column(title: title, scene: theme.lastPathComponent, tag: nil, facts: nil, text: nil)],
            rows: [
                row("received-day", "Dag"), row("received-dusk", "Skymning"), row("received-night", "Natt"),
                row("received-asking", "Frågar"), row("received-urgent", "Brådskande"), row("received-done", "Klar"),
                row("received-asking-moving", "Frågar, i rörelse", clip: true),
                row("received-day-moving", "Dagen, i rörelse", clip: true),
            ],
            closing: nil, moments: pageMoments)
        _ = try Page.make(spec, base: theme.deletingLastPathComponent(), out: out, cost: false, open: false)
    }

    /// `git <arguments>` in `checkout`: its stdout, or a throw with its stderr.
    public static func git(_ arguments: [String], _ checkout: URL) throws -> String {
        try output(of: URL(fileURLWithPath: "/usr/bin/git"), ["-C", checkout.path] + arguments, label: "git")
    }

    // MARK: gh

    static func gh(_ arguments: [String], input: Data? = nil) throws -> Data {
        try data(of: URL(fileURLWithPath: "/usr/bin/env"), ["gh"] + arguments, input: input, label: "gh")
    }

    static func ghIssue(_ number: Int) throws -> Issue {
        struct Read: Decodable {
            struct Author: Decodable { let login: String }
            struct Comment: Decodable { let author: Author?; let body: String }
            let author: Author?
            let body: String
            let comments: [Comment]
        }
        let data = try gh(["issue", "view", String(number), "--repo", ThemeShare.repository, "--json", "author,body,comments"])
        let read: Read
        do {
            read = try JSONDecoder().decode(Read.self, from: data)
        } catch {
            throw StudioError("gh gave issue #\(number) in a shape this tool does not read: \(error.localizedDescription)")
        }
        return Issue(
            author: read.author?.login ?? "", body: read.body,
            comments: read.comments.map { Issue.Comment(author: $0.author?.login ?? "", body: $0.body) })
    }

    /// The attachment's bytes with `gh`'s token: `gh auth token`, handed to curl as a header on its stdin so it
    /// stands in no process's arguments. curl follows GitHub's redirect to its storage over https only, and sends
    /// the header to github.com alone.
    static func ghDownload(_ url: URL) throws -> Data {
        guard isAttachment(url.absoluteString) else {
            throw StudioError("\(Printable.quoted(url.absoluteString)) is not an attachment's address")
        }
        let token = String(decoding: try gh(["auth", "token"]), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty, !token.contains(where: \.isNewline) else { throw StudioError("gh auth token gave no token") }
        return try data(
            of: URL(fileURLWithPath: "/usr/bin/curl"),
            [
                // -q first: no ~/.curlrc, so nothing there (a trusted location, a proxy) changes where the token goes.
                "-q", "--fail", "--silent", "--show-error", "--location", "--proto", "=https", "--proto-redir", "=https",
                "--max-time", "120", "--max-filesize", String(SharedTheme.allBytes), "--header", "@-", url.absoluteString,
            ],
            input: Data("Authorization: token \(token)\n".utf8), label: "curl", cap: SharedTheme.allBytes)
    }

    static func ghUserID(_ login: String) throws -> Int {
        guard isLogin(login) else { throw StudioError("\(Printable.quoted(login)) is not a GitHub login") }
        let text = String(decoding: try gh(["api", "users/\(login)", "--jq", ".id"]), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = Int(text), id > 0 else { throw StudioError("gh gave no id for \(login)") }
        return id
    }

    // MARK: Processes

    static func output(of program: URL, _ arguments: [String], label: String) throws -> String {
        String(decoding: try data(of: program, arguments, input: nil, label: label), as: UTF8.self)
    }

    /// A program's stdout, at most `cap` bytes when one is given, or a throw that says its stderr.
    static func data(of program: URL, _ arguments: [String], input: Data?, label: String, cap: Int? = nil) throws -> Data {
        let process = Process()
        process.executableURL = program
        process.arguments = arguments
        let out = Pipe(), err = Pipe(), into = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = input == nil ? FileHandle.nullDevice : into
        do {
            try process.run()
        } catch {
            throw StudioError("\(label) could not be started: \(error.localizedDescription)")
        }
        if let input {
            into.fileHandleForWriting.write(input)
            try? into.fileHandleForWriting.close()
        }
        // stderr is read beside stdout, so neither pipe fills while the other is read.
        var errors = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            errors = err.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let said = ThemeCatalog.said(String(decoding: errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
            throw StudioError("\(label) exited \(process.terminationStatus)\(said.isEmpty ? "" : ": \(said)")")
        }
        if let cap, data.count > cap { throw StudioError("\(label) gave \(data.count) bytes, at most \(cap) are read") }
        return data
    }
}
