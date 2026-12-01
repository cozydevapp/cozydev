import CozyCore
import Foundation

/// `receive --accept`: a theme received and not changed since goes into `Themes/<id>/` as the maintainer's own bake of its
/// sources, with the day's picture, a community row on the list, an entry in `Themes/COMMUNITY.md` and one commit
/// whose author is the one who shared it. Every refusal comes before anything under `Themes/` is written.
extension ThemeReceive {
    /// The paths an acceptance writes, under the checkout; nothing else is added to its commit.
    static func acceptedPaths(_ id: String) -> [String] {
        ["Themes/\(id)", "Themes/\(ThemeCatalog.listName)", "Themes/\(communityName)"]
    }

    static let communityName = "COMMUNITY.md"

    /// What stands at `Themes/<id>/` when it is no shared theme's folder: a theme not on the list yet (one being made
    /// here) would be replaced by a stranger's. Nil when nothing stands there or the id is a community row.
    static func folderNotShared(
        _ id: String, rows: [(id: String, title: String, community: Bool, author: String?)], checkout: URL
    ) -> String? {
        let folder = checkout.appendingPathComponent("Themes/\(id)")
        let stands = FileManager.default.fileExists(atPath: folder.path)
            || (try? FileManager.default.destinationOfSymbolicLink(atPath: folder.path)) != nil
        guard stands, !rows.contains(where: { $0.id == id && $0.community }) else { return nil }
        return "Themes/\(id)/ is there and is no shared theme on the list; a shared theme of that name would replace it"
    }

    /// What `Themes/COMMUNITY.md` starts with, when it is not there yet; the checked-in file starts the same.
    static let communityStart = """
        # Community themes

        Themes people made and shared, which cozydev ships under Community in its Themes menu.

        """

    /// The answer the closing line posts: fixed text, so nothing out of the file stands in a line the maintainer runs.
    static let closingAnswer =
        "Thank you! It is accepted, and ships under Community in a coming version of cozydev."

    static func accepting(
        _ fetched: Fetched, checkout: URL, home: ToolHome, github: GitHub, git: ([String], URL) throws -> String
    ) throws -> StudioOutput {
        // The refusals, all before a byte is written.
        let (shared, id) = try identified(fetched.data)
        let recordFile = folder(id, in: checkout).appendingPathComponent("record.json")
        guard let recorded = FileManager.default.contents(atPath: recordFile.path),
            let record = try? JSONDecoder().decode(Record.self, from: recorded), record.id == id
        else {
            throw StudioError(
                "\(id) has not been received: there is no record of it in build/received/\(id)/; receive it and look "
                    + "at it first (scripts/theme receive); nothing was written")
        }
        guard record.sha256 == sha256(fetched.data) else {
            throw StudioError(
                "the file is not the one received as \(id): it has changed since (its SHA-256 is not the record's); "
                    + "receive it again and look at it; nothing was written")
        }
        // An acceptance from an issue is of the reception of that issue: the record is what a later receive of the
        // same id wrote last, and it names whom the commit credits.
        if let n = fetched.number, record.issue != n || record.login != fetched.login {
            let from = record.issue.map { "issue #\($0) by \(record.login ?? "nobody")" } ?? "a file with no issue"
            throw StudioError(
                "\(id) was last received from \(from), not from issue #\(n) by \(fetched.login ?? "nobody"); receive "
                    + "issue #\(n) again and look at it; nothing was written")
        }
        if let n = record.issue {
            guard record.ticked == true else {
                throw StudioError(
                    "issue #\(n) does not have the form's boxes ticked in its first post, so it is not accepted; "
                        + "nothing was written")
            }
            guard let login = record.login, isLogin(login) else {
                throw StudioError("the record of issue #\(n) names no GitHub login; receive it again; nothing was written")
            }
        }
        guard !ThemeCatalog.author(record.author).isEmpty else {
            throw StudioError(
                "the theme's author \(Printable.quoted(ThemeCatalog.said(record.author))) leaves no name once cleaned "
                    + "(letters or digits, at most \(ThemeCatalog.authorLimit) characters), and a shared theme ships with "
                    + "its maker's name; nothing was written")
        }
        let rows = try shippedRows(home)
        guard !rows.contains(where: { $0.id == id && !$0.community }) else {
            throw StudioError("\(id) is the name of a theme cozydev ships; nothing was written")
        }
        if let standing = try inTheWay(of: id, status: git(["status", "--porcelain", "-z"], checkout)) {
            throw StudioError(standing + "; commit or restore it first; nothing was written")
        }
        // After git's word, so a folder a stopped acceptance left untracked is named as that, to restore.
        if let standing = folderNotShared(id, rows: rows, checkout: checkout) {
            throw StudioError(standing + "; nothing was written")
        }
        let sharer: (login: String, id: Int)?
        if let n = record.issue, let login = record.login {
            do {
                sharer = (login, try github.userID(login))
            } catch {
                throw StudioError(
                    "the id of \(login), who opened issue #\(n), could not be read (\(ThemeCatalog.said("\(error)"))); "
                        + "nothing was written")
            }
        } else {
            sharer = nil
        }

        // From here on, what goes wrong leaves files under Themes/ that git shows and nothing commits.
        let target = checkout.appendingPathComponent("Themes/\(id)", isDirectory: true)
        var lines = [fetched.line]
        let doc: SceneDoc
        let baked: Origin.Scene
        let subject: String
        do {
            // 1. The folder anew, from the file just verified, not from the reception's folder.
            let manager = FileManager.default
            if manager.fileExists(atPath: target.path) || (try? manager.destinationOfSymbolicLink(atPath: target.path)) != nil {
                try manager.removeItem(at: target)
            }
            try shared.write(into: target)

            // 2. The bake there, in the sandbox, and the day's picture with the text over.
            let sceneFile: URL
            (sceneFile, baked) = try Origin.baking(try Bake.sceneFile(in: target)) {
                URL(fileURLWithPath: try Bake.bake(folder: target).outputPath)
            }
            switch SceneDocReader.read(try Data(contentsOf: sceneFile)) {
            case .success(let read): doc = read
            case .failure(let errors): throw errors
            }
            guard doc.name == id else {
                throw StudioError("the bake names the theme \(Printable.name(doc.name)), not \(id)")
            }
            let author = ThemeCatalog.author(doc.author)
            guard !author.isEmpty else { throw StudioError("the bake here leaves no author once cleaned") }
            let shown = ThemeCatalog.shown(doc.title), title = shown.isEmpty ? id : shown
            var day = ShotOptions(at: Check.dayDate)
            day.text = true
            try Shot.png(scene: sceneFile, options: day).write(to: target.appendingPathComponent("day.png"), options: .atomic)
            lines.append(
                "receive: wrote Themes/\(id)/ from the file and baked it there: \(Printable.quoted(title)) by "
                    + "\(Printable.quoted(author)), with the day's picture, day.png")

            // 3. The row and the entry.
            let list = try Data(contentsOf: home.bundledList)
            try listing(list, id: id, title: title, author: author).write(to: home.bundledList, options: .atomic)
            let communityFile = checkout.appendingPathComponent("Themes/\(communityName)")
            let before = (try? String(contentsOf: communityFile, encoding: .utf8)) ?? communityStart
            try Data(community(before, id: id, title: title, author: author).utf8).write(to: communityFile, options: .atomic)
            lines.append("receive: \(id) is a community row on Themes/\(ThemeCatalog.listName) and has its entry in Themes/\(communityName)")

            // 4. One commit of the three paths, whose author is the one who shared it.
            subject = ThemeCatalog.said("\(title) by \(author) ships under Community")
            _ = try git(["add", "-A", "--"] + acceptedPaths(id), checkout)
            var commit = ["commit", "--quiet"]
            let message: String
            if let sharer, let n = record.issue {
                commit += ["--author", "\(author) <\(sharer.id)+\(sharer.login)@users.noreply.github.com>"]
                message = subject + "\n\nShared in issue #\(n) of \(ThemeShare.repository)."
            } else {
                message = subject + "\n\nShared by \(author), in a file with no issue."
            }
            _ = try git(commit + ["-m", message], checkout)
            lines.append(
                "receive: committed \(Printable.quoted(subject))"
                    + (sharer.map { ", its author \(author) <\($0.id)+\($0.login)@users.noreply.github.com>" } ?? ", as yours"))
        } catch {
            throw StudioError(
                "accepting \(id) stopped: \(ThemeCatalog.said("\(error)")); what it wrote under Themes/ is not "
                    + "committed, and git status shows it")
        }

        if let n = record.issue {
            lines.append("receive: the line that closes issue #\(n) with an answer, on your word (it is not run here):")
            lines.append("gh issue close \(n) --repo \(ThemeShare.repository) --comment \"\(closingAnswer)\"")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let output = Output(folder: target.path, record: record)
        return StudioOutput(
            text: lines.joined(separator: "\n"), json: String(decoding: try encoder.encode(output), as: UTF8.self),
            origin: Origin(scenes: [baked]))
    }

    /// What `git status --porcelain -z` shows that stands in the way of accepting `id`, said; nil when nothing does.
    /// A change git has not committed under `Themes/<id>/`, at the list or at `COMMUNITY.md` (or an untracked folder
    /// that holds one of them) would go into the commit unseen, and so would anything already staged anywhere.
    static func inTheWay(of id: String, status: String) -> String? {
        let ours = acceptedPaths(id)
        func isOurs(_ path: String) -> Bool {
            ours.contains { path == $0 || path.hasPrefix($0 + "/") || (path.hasSuffix("/") && ($0 + "/").hasPrefix(path)) }
        }
        var fields = status.split(separator: "\0", omittingEmptySubsequences: true).map(String.init)[...]
        while let entry = fields.popFirst() {
            guard entry.count > 3 else { continue }
            let staged = entry[entry.startIndex], path = String(entry.dropFirst(3))
            // A rename or a copy is followed by the path it came from.
            var paths = [path]
            if staged == "R" || staged == "C", let from = fields.popFirst() { paths.append(from) }
            for path in paths {
                let said = Printable.quoted(ThemeCatalog.said(path))
                if staged != " " && staged != "?" && staged != "!" {
                    return "\(said) is staged already, and a commit would take it along"
                }
                if isOurs(path) { return "\(said) has changes git has not committed" }
            }
        }
        return nil
    }

    /// `list` with the row for a shared theme spliced in after the last row, or in place of the row its id has;
    /// every other byte of the list as it was (the checked-in list is one line, and stays one).
    static func listing(_ list: Data, id: String, title: String, author: String) throws -> Data {
        guard (try? JSONSerialization.jsonObject(with: list)) is [String: Any] else {
            throw StudioError("Themes/\(ThemeCatalog.listName) is not a JSON object; git restore brings it back")
        }
        let bytes = [UInt8](list)
        // The rows of the top object's `themes` array, by their bytes' ranges, and where the array opens.
        var stack: [UInt8] = []
        var inString = false, escaped = false, stringStart = 0
        var lastString: Range<Int>?, key: String?
        var opened: Int?, closed = false, rowStart: Int?
        var rows: [ClosedRange<Int>] = []
        for (i, byte) in bytes.enumerated() {
            if inString {
                if escaped {
                    escaped = false
                } else if byte == UInt8(ascii: "\\") {
                    escaped = true
                } else if byte == UInt8(ascii: "\"") {
                    inString = false
                    if stack == [UInt8(ascii: "{")] { lastString = stringStart..<(i + 1) }
                }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""):
                inString = true
                stringStart = i
            case UInt8(ascii: ":"):
                if stack == [UInt8(ascii: "{")], let name = lastString {
                    key = try? JSONDecoder().decode(String.self, from: Data(bytes[name]))
                }
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                if byte == UInt8(ascii: "["), stack == [UInt8(ascii: "{")], key == "themes", opened == nil { opened = i }
                if byte == UInt8(ascii: "{"), stack == [UInt8(ascii: "{"), UInt8(ascii: "[")], opened != nil, !closed {
                    rowStart = i
                }
                stack.append(byte)
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                stack.removeLast()
                if byte == UInt8(ascii: "}"), stack == [UInt8(ascii: "{"), UInt8(ascii: "[")], opened != nil, !closed,
                    let start = rowStart
                {
                    rows.append(start...i)
                    rowStart = nil
                }
                if byte == UInt8(ascii: "]"), stack == [UInt8(ascii: "{")], opened != nil { closed = true }
            default:
                break
            }
        }
        guard let opened, closed else {
            throw StudioError("Themes/\(ThemeCatalog.listName) has no themes array; git restore brings it back")
        }
        struct Row: Decodable { let id: String?; let community: Bool? }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        func quoted(_ text: String) throws -> String { String(decoding: try encoder.encode(text), as: UTF8.self) }
        let row = Array(
            "{\"id\": \(try quoted(id)), \"title\": \(try quoted(title)), \"community\": true, \"author\": \(try quoted(author))}"
                .utf8)
        var spliced = bytes
        if let mine = rows.first(where: { (try? JSONDecoder().decode(Row.self, from: Data(bytes[$0])))?.id == id }) {
            guard (try? JSONDecoder().decode(Row.self, from: Data(bytes[mine])))?.community == true else {
                throw StudioError("\(id) is the name of a theme cozydev ships")
            }
            spliced.replaceSubrange(mine, with: row)
        } else if let last = rows.last {
            spliced.insert(contentsOf: Array(", ".utf8) + row, at: last.upperBound + 1)
        } else {
            spliced.insert(contentsOf: row, at: opened + 1)
        }
        return Data(spliced)
    }

    /// `text` with what Markdown would read as markup escaped, for a title or an author in COMMUNITY.md.
    static func markdown(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar.value {
            // Every ASCII punctuation mark may be escaped, and an escaped one is only itself: no emphasis, code,
            // link, image, tag, entity or autolink starts from it.
            case 0x21...0x2F, 0x3A...0x40, 0x5B...0x60, 0x7B...0x7E:
                out.append("\\")
                out.append(scalar)
            // A line break would start a block of its own.
            case 0x0A, 0x0D, 0x2028, 0x2029:
                out.append(" ")
            default:
                out.append(scalar)
            }
        }
        return String(out)
    }

    /// `text` (COMMUNITY.md) with the entry of `id` put in place of the one it has, or after the last: a heading of
    /// the title, a line of its author and the day's picture. An entry is found by its picture's address, which no
    /// escaped title or author can hold.
    static func community(_ text: String, id: String, title: String, author: String) -> String {
        let entry = ["### \(markdown(title))", "", "by \(markdown(author))", "", "![\(markdown(title))](\(id)/day.png)"]
        var lines = text.components(separatedBy: "\n")
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        let headings = lines.indices.filter { lines[$0].hasPrefix("### ") }
        func end(of start: Int) -> Int { headings.first { $0 > start } ?? lines.count }
        let picture = "](\(id)/day.png)"
        if let start = headings.first(where: { start in lines[start..<end(of: start)].contains { $0.hasSuffix(picture) } }) {
            var stop = end(of: start)
            while stop > start + 1, lines[stop - 1].trimmingCharacters(in: .whitespaces).isEmpty { stop -= 1 }
            lines.replaceSubrange(start..<stop, with: entry)
        } else {
            lines += [""] + entry
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
