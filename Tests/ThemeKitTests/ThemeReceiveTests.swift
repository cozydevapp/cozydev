import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A checkout-shaped folder in a fresh temp folder: `Package.swift`, `scripts/theme`, `Themes/bundled.json` listing
/// Lighthouse with Lighthouse's scene file copied in, and `build/`. Removed when the test ends.
private final class ReceiveCheckout {
    let url: URL
    var home: ToolHome { .checkout(url) }
    var received: URL { url.appendingPathComponent("build/received") }
    var themes: URL { url.appendingPathComponent("Themes") }

    init(list: String = #"{"themes": [{"id": "lighthouse", "title": "Lighthouse"}]}"#) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("receive-\(UUID().uuidString)")
        let manager = FileManager.default
        for folder in ["scripts", "Themes/lighthouse", "build"] {
            try manager.createDirectory(at: url.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        try Data("// swift-tools-version:5.9\n".utf8).write(to: url.appendingPathComponent("Package.swift"))
        try Data("#!/bin/sh\n".utf8).write(to: url.appendingPathComponent("scripts/theme"))
        try Data(list.utf8)
            .write(to: url.appendingPathComponent("Themes/\(ThemeCatalog.listName)"))
        try manager.copyItem(
            at: repo.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json"),
            to: url.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json"))
    }

    /// Every file under `folder` with its bytes, by its path inside it.
    func files(under folder: URL) -> [String: Data] {
        let paths = FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []
        var found: [String: Data] = [:]
        for path in paths {
            if let data = FileManager.default.contents(atPath: folder.appendingPathComponent(path).path) { found[path] = data }
        }
        return found
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

/// A cost run that gives every scene 10 live ms a second, its guard holding.
private func steadyCost(_ scene: URL, _ options: ShotOptions) throws -> CostReport {
    var run = CostTests.fixture(coarse: false, firstStep: nil)
    run.live.ms = 10 * run.live.seconds
    run.live.overheadMs = 0
    return CostReport(width: options.width, height: options.height, run: run)
}

/// What the closures given to `receive` were asked, in order.
private final class Asked {
    var issues: [Int] = [], downloads: [URL] = [], userIDs: [String] = [], pages: [URL] = [], git: [[String]] = []
}

/// A GitHub that serves `issue` and answers a download with `file`, recording what it is asked.
private func github(_ issue: ThemeReceive.Issue, file: Data? = nil, asked: Asked) -> ThemeReceive.GitHub {
    ThemeReceive.GitHub(
        issue: { asked.issues.append($0); return issue },
        download: { url in
            asked.downloads.append(url)
            guard let file else { throw StudioError("HTTP 404") }
            return file
        },
        userID: { asked.userIDs.append($0); return 42 })
}

/// A GitHub that records an issue if it is asked anything at all.
private let noGitHub = ThemeReceive.GitHub(
    issue: { _ in Issue.record("GitHub was asked for an issue"); throw StudioError("no") },
    download: { _ in Issue.record("GitHub was asked for a download"); throw StudioError("no") },
    userID: { _ in Issue.record("GitHub was asked for an id"); throw StudioError("no") })

private let attached = "https://github.com/user-attachments/files/23456789/tiny.share.json"

/// The form's first post as GitHub writes it: the textarea's heading and text, then the boxes' heading and lines.
private func formBody(_ marks: [String] = ["X", "X"], file: String = attached) -> String {
    let labels = ["The theme is my own work, with no one else's figures, pictures or marks", "I share it under MIT"]
    return "### The theme\n\n[tiny.share.json](\(file))\n\n### The rules\n\n"
        + zip(marks, labels).map { "- [\($0)] \($1)" }.joined(separator: "\n")
}

/// Tiny shared once by `share`, as a person would, into a file every test may read; and that file's theme.
private final class GoodFile {
    static let shared = Result { try GoodFile() }

    let folder: URL
    let data: Data
    let theme: SharedTheme

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("receive-share-\(UUID().uuidString)")
        let copy = folder.appendingPathComponent("tiny")
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
        let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/tiny")
        for name in ["manifest.json", "theme.js"] {
            try FileManager.default.copyItem(at: fixture.appendingPathComponent(name), to: copy.appendingPathComponent(name))
        }
        let home = try ReceiveCheckout()
        _ = try ThemeShare.run(
            folder: copy, out: nil, open: false, home: home.home, workingDirectory: folder,
            opener: { _, _ in Issue.record("the form was opened") })
        data = try Data(contentsOf: folder.appendingPathComponent("share/tiny\(SharedTheme.suffix)"))
        theme = try SharedTheme.read(data)
    }

    /// The good file with `change` made to its theme.
    func changed(_ change: (inout SharedTheme) -> Void) throws -> Data {
        var theme = theme
        change(&theme)
        return try theme.encoded()
    }

    deinit { try? FileManager.default.removeItem(at: folder) }
}

/// One good reception of the good file, from an issue by anna with the boxes ticked, into a checkout where an earlier
/// reception of tiny left a stale source. The tests that only look read it.
private final class GoodReception {
    static let shared = Result { try GoodReception() }

    let checkout: ReceiveCheckout
    let output: StudioOutput
    let asked: Asked
    let themesBefore: [String: Data]

    init() throws {
        let file = try GoodFile.shared.get()
        checkout = try ReceiveCheckout(list: Self.list)
        let asked = Asked()
        self.asked = asked
        let stale = checkout.received.appendingPathComponent("tiny/theme")
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
        try Data("// an earlier reception's".utf8).write(to: stale.appendingPathComponent("stale.js"))
        themesBefore = checkout.files(under: checkout.themes)
        let issue = ThemeReceive.Issue(author: "anna", body: formBody(), comments: [])
        output = try ThemeReceive.run(
            source: .issue(7), accept: false, home: checkout.home, github: github(issue, file: file.data, asked: asked),
            cost: steadyCost, page: { _, out in asked.pages.append(out) },
            git: { arguments, _ in asked.git.append(arguments); return "42+anna@users.noreply.github.com\n" })
    }

    /// Lighthouse, and tiny as a shared theme anna shared before.
    static let list = #"{"themes": [{"id": "lighthouse", "title": "Lighthouse"}, {"id": "tiny", "title": "Tiny", "community": true, "author": "Anna"}]}"#

    var folder: URL { checkout.received.appendingPathComponent("tiny") }

    func record() throws -> ThemeReceive.Record {
        try JSONDecoder().decode(ThemeReceive.Record.self, from: Data(contentsOf: folder.appendingPathComponent("record.json")))
    }
}

/// A reception of `data` given as a file, in a checkout of its own.
private func receive(
    _ data: Data, in checkout: ReceiveCheckout, cost: (URL, ShotOptions) throws -> CostReport = steadyCost,
    page: (URL, URL) throws -> Void = { _, _ in }
) throws -> StudioOutput {
    let file = checkout.url.appendingPathComponent("given\(SharedTheme.suffix)")
    try data.write(to: file)
    return try ThemeReceive.run(
        source: .file(file), accept: false, home: checkout.home, github: noGitHub, cost: cost, page: page,
        git: { _, _ in Issue.record("git was asked"); return "" })
}

/// A git that records every call and answers `status` with `status`, and anything else with nothing.
private func scriptedGit(_ asked: Asked, status: String = "") -> ([String], URL) throws -> String {
    { arguments, _ in
        asked.git.append(arguments)
        return arguments.first == "status" ? status : ""
    }
}

/// A reception of `data` in `checkout` that must hold: as a file, or from issue #7 when `issue` is given.
private func received(_ data: Data, in checkout: ReceiveCheckout, from issue: ThemeReceive.Issue? = nil) throws {
    guard let issue else {
        _ = try receive(data, in: checkout)
        return
    }
    _ = try ThemeReceive.run(
        source: .issue(7), accept: false, home: checkout.home, github: github(issue, file: data, asked: Asked()),
        cost: steadyCost, page: { _, _ in }, git: { _, _ in "" })
}

/// `data` given with `--accept`, as a file or from issue #7 when `issue` is given; git is `scriptedGit` unless given.
private func accepted(
    _ data: Data, in checkout: ReceiveCheckout, from issue: ThemeReceive.Issue? = nil, asked: Asked = Asked(),
    status: String = "", git: (([String], URL) throws -> String)? = nil
) throws -> StudioOutput {
    let file = checkout.url.appendingPathComponent("accepted\(SharedTheme.suffix)")
    try data.write(to: file)
    return try ThemeReceive.run(
        source: issue == nil ? .file(file) : .issue(7), accept: true, home: checkout.home,
        github: issue.map { github($0, file: data, asked: asked) } ?? noGitHub,
        cost: { _, _ in Issue.record("--accept measured the cost"); throw StudioError("no") },
        page: { _, _ in Issue.record("--accept made a page") }, git: git ?? scriptedGit(asked, status: status))
}

private let annasIssue = ThemeReceive.Issue(author: "anna", body: formBody(), comments: [])

/// The list's rows.
private func rows(_ checkout: ReceiveCheckout) throws -> [[String: Any]] {
    let list = try JSONSerialization.jsonObject(
        with: Data(contentsOf: checkout.themes.appendingPathComponent(ThemeCatalog.listName))) as? [String: Any]
    return try #require(list?["themes"] as? [[String: Any]])
}

/// The good file with the title and author in tiny's `cozy.theme` replaced, and `change` made after.
private func named(
    title: String = "Tiny", author: String = "cozydev", _ change: (inout SharedTheme) -> Void = { _ in }
) throws -> Data {
    func literal(_ text: String) throws -> String { String(decoding: try JSONEncoder().encode(text), as: UTF8.self) }
    let replaced = "title: \(try literal(title)), author: \(try literal(author))"
    return try GoodFile.shared.get().changed {
        $0.files["theme.js"] = $0.files["theme.js"]?.replacingOccurrences(of: #"title: "Tiny", author: "cozydev""#, with: replaced)
        change(&$0)
    }
}

@Suite struct ThemeReceiveTests {
    @Test func aFileIsBakedAgainInAFolderOfItsOwn() throws {
        let good = try GoodReception.shared.get()
        let file = try GoodFile.shared.get()
        let theme = good.folder.appendingPathComponent("theme")
        for (name, text) in file.theme.files {
            #expect(try String(contentsOf: theme.appendingPathComponent(name), encoding: .utf8) == text, "\(name)")
        }
        #expect(try Data(contentsOf: theme.appendingPathComponent("tiny.scene.json")) == Data(file.theme.scene.utf8))
        let record = try good.record()
        #expect(record.sameBytes)
        #expect(record.id == "tiny" && record.issue == 7 && record.login == "anna" && record.ticked == true, "\(record)")
        #expect(good.checkout.files(under: good.checkout.themes) == good.themesBefore)
        #expect(good.asked.pages == [good.folder.appendingPathComponent("page", isDirectory: true)])
        #expect(good.output.text.hasSuffix("scripts/theme app start build/received/tiny/theme"), "\(good.output.text)")
    }

    /// Review Focus 2: what the reception says and records comes from the bake made here, not the file's scene.
    @Test func aBakeThatDiffersIsSaid() throws {
        let file = try GoodFile.shared.get()
        let lying = try file.changed {
            $0.scene = $0.scene.replacingOccurrences(of: #""title":"Tiny""#, with: #""title":"Borrowed""#)
                .replacingOccurrences(of: #""author":"cozydev""#, with: #""author":"mallory""#)
        }
        #expect(try SharedTheme.read(lying).scene != file.theme.scene, "the scene was changed")
        let checkout = try ReceiveCheckout()
        let output = try receive(lying, in: checkout)
        let record = try JSONDecoder().decode(
            ThemeReceive.Record.self,
            from: Data(contentsOf: checkout.received.appendingPathComponent("tiny/record.json")))
        #expect(record.title == "Tiny" && record.author == "cozydev" && !record.sameBytes, "\(record)")
        #expect(output.text.contains("the bake made here differs from the file's scene"), "\(output.text)")
    }

    @Test func aNameThatIsNoIdOrOneOfTheFivesWritesNothing() throws {
        let file = try GoodFile.shared.get()
        let checkout = try ReceiveCheckout()
        for name in ["../x", "lighthouse"] {
            let data = try file.changed { $0.files["manifest.json"] = #"{"name": "\#(name)", "sources": ["theme.js"]}"# }
            let error = #expect(throws: StudioError.self) { try receive(data, in: checkout) }
            #expect(error?.message.contains("nothing was written") == true, "\(name): \(error?.message ?? "")")
            #expect(!FileManager.default.fileExists(atPath: checkout.received.path), "\(name)")
        }
    }

    @Test func aBakeNamedOtherThanItsManifestIsRefused() throws {
        let file = try GoodFile.shared.get()
        let data = try file.changed {
            $0.files["theme.js"] = $0.files["theme.js"]?.replacingOccurrences(of: #"name: "tiny""#, with: #"name: "other""#)
        }
        let checkout = try ReceiveCheckout()
        let error = #expect(throws: StudioError.self) { try receive(data, in: checkout) }
        let message = error?.message ?? ""
        #expect(message.contains("other") && message.contains("tiny"), "\(message)")
        #expect(!FileManager.default.fileExists(atPath: checkout.received.appendingPathComponent("tiny/record.json").path))
    }

    /// tiny is on the list already, shared by anna: the reception says it is a new version, and asks git whom the
    /// last commit to its folder names.
    @Test func aNewVersionSaysWhetherItsSharerIsTheSame() throws {
        let good = try GoodReception.shared.get()
        #expect(good.asked.git == [["log", "-1", "--format=%ae", "--", "Themes/tiny"]], "\(good.asked.git)")
        #expect(good.output.text.contains("this is a new version"), "\(good.output.text)")
        #expect(good.output.text.contains("names anna, who shared this one too"), "\(good.output.text)")
    }

    @Test func anEarlierReceptionIsReplacedWhole() throws {
        let good = try GoodReception.shared.get()
        #expect(!FileManager.default.fileExists(atPath: good.folder.appendingPathComponent("theme/stale.js").path))
    }

    /// Review Focus 4.
    @Test func onlyTheAuthorsOwnLatestFileIsTaken() throws {
        let later = "https://github.com/user-attachments/files/2/tiny-2.share.json"
        let last = "https://github.com/user-attachments/files/3/theirs.share.json"
        let issue = ThemeReceive.Issue(
            author: "anna", body: formBody(),
            comments: [.init(author: "anna", body: "A new version: [tiny-2.share.json](\(later))"),
                       .init(author: "mallory", body: "Take mine instead [theirs.share.json](\(last))")])
        let found = try #require(ThemeReceive.attachment(in: issue))
        #expect(found.url.absoluteString == later && found.of == 2, "\(found)")

        let theirs = ThemeReceive.Issue(
            author: "anna", body: "### The theme\n\nI'll post it below",
            comments: [.init(author: "mallory", body: "[theirs.share.json](\(last))")])
        #expect(ThemeReceive.attachment(in: theirs) == nil)
        let asked = Asked()
        let checkout = try ReceiveCheckout()
        let error = #expect(throws: StudioError.self) {
            try ThemeReceive.run(
                source: .issue(9), accept: false, home: checkout.home, github: github(theirs, asked: asked),
                cost: steadyCost, page: { _, _ in }, git: { _, _ in "" })
        }
        #expect(error?.message.contains("anna") == true, "\(error?.message ?? "")")
        #expect(asked.downloads.isEmpty)

        for lookalike in [
            "https://github.com.evil.example/user-attachments/files/1/x.json",
            "https://github.com/user-attachments/files/1/x.json.evil",
        ] {
            let issue = ThemeReceive.Issue(author: "anna", body: formBody(file: lookalike), comments: [])
            #expect(ThemeReceive.attachment(in: issue) == nil, "\(lookalike)")
        }
    }

    @Test func theBoxesAreReadFromTheFirstPostAsTheFormWritesThem() {
        #expect(ThemeReceive.ticked(formBody(["X", "X"])))
        #expect(ThemeReceive.ticked(formBody(["x", "x"])))
        #expect(!ThemeReceive.ticked(formBody(["X", " "])))
        #expect(!ThemeReceive.ticked(formBody([])))
    }

    @Test func aLoginThatIsNoLoginIsRefusedBeforeGitHubIsAsked() throws {
        let checkout = try ReceiveCheckout()
        for login in ["a/b", String(repeating: "a", count: 40)] {
            let asked = Asked()
            let issue = ThemeReceive.Issue(author: login, body: formBody(), comments: [])
            #expect(throws: StudioError.self) {
                try ThemeReceive.run(
                    source: .issue(3), accept: false, home: checkout.home, github: github(issue, file: Data(), asked: asked),
                    cost: steadyCost, page: { _, _ in }, git: { _, _ in "" })
            }
            #expect(asked.downloads.isEmpty && asked.userIDs.isEmpty, "\(login)")
        }
    }

    @Test func aLineCopiedFromAShippedThemeIsCountedAndABraceIsNot() throws {
        let lighthouse = try String(contentsOf: repo.appendingPathComponent("Themes/lighthouse/lighthouse.js"), encoding: .utf8)
        let line = try #require(
            lighthouse.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.first { $0.count >= 40 && !$0.hasPrefix("//") })
        let shipped = FileManager.default.temporaryDirectory.appendingPathComponent("receive-shipped-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: shipped) }
        try FileManager.default.createDirectory(at: shipped.appendingPathComponent("lighthouse"), withIntermediateDirectories: true)
        try lighthouse.write(to: shipped.appendingPathComponent("lighthouse/lighthouse.js"), atomically: true, encoding: .utf8)
        let sources = ["main.js": "function generate(input) {\n  " + line + "\n" + String(repeating: "  }\n", count: 30)]
        let found = ThemeReceive.verbatim(sources: sources, shipped: shipped)
        #expect(found.map { "\($0.theme)/\($0.file) \($0.lines)" } == ["lighthouse/lighthouse.js 1"], "\(found)")
    }

    /// The skeleton every theme starts from is no copy: a line two shipped themes share is not counted, a line only
    /// Lighthouse has is, and a line written three times in the received sources counts once.
    @Test func theSharedSkeletonIsNotACopyAndALineCountsOnce() throws {
        let shipped = FileManager.default.temporaryDirectory.appendingPathComponent("receive-shipped-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: shipped) }
        let skeleton = "const t = cozy.theme({name: \"x\", title: \"X\"});"
        let lighthouses = "lantern.ellipse(20, 20, 16, 10, 1); // Lighthouse's own lantern"
        for (theme, text) in [("lighthouse", skeleton + "\n" + lighthouses + "\n"), ("deepwood", "  " + skeleton + "\n")] {
            try FileManager.default.createDirectory(at: shipped.appendingPathComponent(theme), withIntermediateDirectories: true)
            try text.write(to: shipped.appendingPathComponent("\(theme)/main.js"), atomically: true, encoding: .utf8)
        }
        let sources = ["main.js": skeleton + "\n" + lighthouses + "\n" + lighthouses + "\n", "more.js": "  " + lighthouses + "\n"]
        let found = ThemeReceive.verbatim(sources: sources, shipped: shipped)
        #expect(found.map { "\($0.theme)/\($0.file) \($0.lines)" } == ["lighthouse/main.js 1"], "\(found)")
    }

    /// A cost that cannot be measured is a line too.
    @Test func aMomentsFileThatDoesNotReadIsALineAndTheRecordIsStillWritten() throws {
        let data = try GoodFile.shared.get().changed { $0.files[Moments.fileName] = "{" }
        let checkout = try ReceiveCheckout()
        let output = try receive(
            data, in: checkout, cost: { _, _ in throw StudioError("no GPU") },
            page: { _, _ in throw StudioError("the page fell over") })
        let lines = output.text.split(separator: "\n")
        #expect(lines.filter { $0.contains("could not be measured: no GPU") }.count == 2, "\(output.text)")
        #expect(lines.contains { $0.hasPrefix("receive: check") && $0.contains(Moments.fileName) }, "\(output.text)")
        #expect(lines.contains { $0.contains("the page could not be made") && $0.contains("fell over") }, "\(output.text)")
        #expect(FileManager.default.fileExists(atPath: checkout.received.appendingPathComponent("tiny/record.json").path))
    }

    @Test func aDownloadThatFailsSaysHowToGiveTheFile() throws {
        let checkout = try ReceiveCheckout()
        let asked = Asked()
        let issue = ThemeReceive.Issue(author: "anna", body: formBody(), comments: [])
        let error = #expect(throws: StudioError.self) {
            try ThemeReceive.run(
                source: .issue(5), accept: false, home: checkout.home, github: github(issue, asked: asked),
                cost: steadyCost, page: { _, _ in }, git: { _, _ in "" })
        }
        #expect(error?.message.contains("by hand") == true && error?.message.contains("receive <file>") == true,
                "\(error?.message ?? "")")
        #expect(asked.downloads.map(\.absoluteString) == [attached])
        #expect(!FileManager.default.fileExists(atPath: checkout.received.path))
    }

    @Test func aBundlesToolReceivesNothing() throws {
        let bundle = FileManager.default.temporaryDirectory.appendingPathComponent("receive-\(UUID().uuidString)/cozydev.app")
        let error = #expect(throws: StudioError.self) {
            try ThemeReceive.run(
                source: .issue(1), accept: false, home: .bundle(bundle), github: noGitHub, cost: steadyCost,
                page: { _, _ in }, git: { _, _ in "" })
        }
        #expect(error?.message.contains("needs cozydev's repository") == true, "\(error?.message ?? "")")
    }

    // MARK: --accept

    /// Review Focus 2: what ships, and the row, are the bake of the sources made here, never the file's scene.
    @Test func acceptingPutsTheBakeMadeHereOnTheList() throws {
        let file = try GoodFile.shared.get()
        let lying = try file.changed {
            $0.scene = $0.scene.replacingOccurrences(of: #""title":"Tiny""#, with: #""title":"Borrowed""#)
                .replacingOccurrences(of: #""author":"cozydev""#, with: #""author":"mallory""#)
        }
        let checkout = try ReceiveCheckout()
        let list = checkout.themes.appendingPathComponent(ThemeCatalog.listName)
        let before = try Data(contentsOf: list)
        try received(lying, in: checkout)
        _ = try accepted(lying, in: checkout)
        #expect(try Data(contentsOf: checkout.themes.appendingPathComponent("tiny/tiny.scene.json")) == Data(file.theme.scene.utf8))
        let row = try #require(try rows(checkout).last)
        #expect(row["id"] as? String == "tiny" && row["title"] as? String == "Tiny", "\(row)")
        #expect(row["author"] as? String == "cozydev" && row["community"] as? Bool == true, "\(row)")
        // The list was `…{"id": "lighthouse", "title": "Lighthouse"}]}`: all of it up to its last row's brace is as it was.
        let after = try Data(contentsOf: list)
        #expect(after.starts(with: before.dropLast(2)) && after.suffix(2) == before.suffix(2), "\(String(decoding: after, as: UTF8.self))")
        #expect(FileManager.default.fileExists(atPath: checkout.themes.appendingPathComponent("tiny/day.png").path))
    }

    @Test func theThemeIsWrittenFromTheFileAndNotFromTheReceptionsFolder() throws {
        let file = try GoodFile.shared.get()
        let checkout = try ReceiveCheckout()
        try received(file.data, in: checkout)
        let reception = checkout.received.appendingPathComponent("tiny/theme")
        // Still a theme that bakes, so what tells the two apart is only where the sources came from.
        let edited = (file.theme.files["theme.js"] ?? "") + "// edited after the reception\n"
        try edited.write(to: reception.appendingPathComponent("theme.js"), atomically: true, encoding: .utf8)
        try "// slipped in\n".write(to: reception.appendingPathComponent("more.js"), atomically: true, encoding: .utf8)
        _ = try accepted(file.data, in: checkout)
        let shipped = checkout.themes.appendingPathComponent("tiny")
        #expect(try String(contentsOf: shipped.appendingPathComponent("theme.js"), encoding: .utf8) == file.theme.files["theme.js"])
        #expect(!FileManager.default.fileExists(atPath: shipped.appendingPathComponent("more.js").path))
    }

    @Test func theCommitNamesTheOneWhoSharedIt() throws {
        let file = try GoodFile.shared.get()
        let paths = ["Themes/tiny", "Themes/bundled.json", "Themes/COMMUNITY.md"]

        let asked = Asked()
        let issued = try ReceiveCheckout()
        try received(file.data, in: issued, from: annasIssue)
        let fromIssue = try accepted(file.data, in: issued, from: annasIssue, asked: asked)
        #expect(asked.userIDs == ["anna"])
        #expect(asked.git.filter { $0.first == "add" } == [["add", "-A", "--"] + paths], "\(asked.git)")
        let commit = try #require(asked.git.first { $0.first == "commit" })
        let author = try #require(commit.firstIndex(of: "--author"))
        #expect(commit[author + 1] == "cozydev <42+anna@users.noreply.github.com>", "\(commit)")
        #expect(commit.last?.hasPrefix("Tiny by cozydev ships under Community\n") == true, "\(commit)")
        let last = try #require(fromIssue.text.split(separator: "\n").last)
        #expect(last.hasPrefix("gh issue close 7 --repo \(ThemeShare.repository) --comment "), "\(fromIssue.text)")

        let mine = Asked()
        let given = try ReceiveCheckout()
        try received(file.data, in: given)
        let fromFile = try accepted(file.data, in: given, asked: mine)
        #expect(mine.git.filter { $0.first == "add" } == [["add", "-A", "--"] + paths], "\(mine.git)")
        let own = try #require(mine.git.first { $0.first == "commit" })
        #expect(!own.contains("--author") && own.last?.contains("Shared by cozydev") == true, "\(own)")
        #expect(!fromFile.text.contains("gh issue close"), "\(fromFile.text)")
    }

    @Test func aFileChangedSinceItWasReceivedIsRefused() throws {
        let file = try GoodFile.shared.get()
        let checkout = try ReceiveCheckout()
        try received(file.data, in: checkout)
        let themes = checkout.files(under: checkout.themes)
        let changed = try file.changed { $0.files["theme.js"] = ($0.files["theme.js"] ?? "") + "// changed since\n" }
        let asked = Asked()
        let error = #expect(throws: StudioError.self) { try accepted(changed, in: checkout, asked: asked) }
        #expect(error?.message.contains("changed since") == true, "\(error?.message ?? "")")
        #expect(checkout.files(under: checkout.themes) == themes)
        #expect(asked.git.isEmpty, "\(asked.git)")
    }

    @Test func aFileNeverReceivedIsRefused() throws {
        let checkout = try ReceiveCheckout()
        let themes = checkout.files(under: checkout.themes)
        let asked = Asked()
        let error = #expect(throws: StudioError.self) { try accepted(try GoodFile.shared.get().data, in: checkout, asked: asked) }
        #expect(error?.message.contains("has not been received") == true, "\(error?.message ?? "")")
        #expect(checkout.files(under: checkout.themes) == themes)
        #expect(asked.git.isEmpty, "\(asked.git)")
    }

    @Test func anIssueWithoutTheTicksIsRefusedAndAFileWithoutAnIssueIsNot() throws {
        let file = try GoodFile.shared.get()
        let unticked = ThemeReceive.Issue(author: "anna", body: formBody(["X", " "]), comments: [])
        let checkout = try ReceiveCheckout()
        try received(file.data, in: checkout, from: unticked)
        let themes = checkout.files(under: checkout.themes)
        let error = #expect(throws: StudioError.self) { try accepted(file.data, in: checkout, from: unticked) }
        #expect(error?.message.contains("boxes") == true, "\(error?.message ?? "")")
        #expect(checkout.files(under: checkout.themes) == themes)

        let given = try ReceiveCheckout()
        try received(file.data, in: given)
        _ = try accepted(file.data, in: given)
        #expect(try rows(given).contains { $0["id"] as? String == "tiny" })
    }

    /// Review Focus 5.
    @Test func whatStandsInTheWayIsNamedAndNothingIsWritten() throws {
        let file = try GoodFile.shared.get()

        // A record of Lighthouse, which no reception writes, for a file whose manifest says lighthouse.
        let lighthouses = try file.changed { $0.files["manifest.json"] = #"{"name": "lighthouse", "sources": ["theme.js"]}"# }
        let checkout = try ReceiveCheckout()
        let record = ThemeReceive.Record(
            id: "lighthouse", title: "Tiny", author: "cozydev", sha256: ThemeReceive.sha256(lighthouses), issue: nil, login: nil,
            ticked: nil, sameBytes: true)
        let folder = checkout.received.appendingPathComponent("lighthouse")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(record).write(to: folder.appendingPathComponent("record.json"))
        var themes = checkout.files(under: checkout.themes)
        let five = #expect(throws: StudioError.self) { try accepted(lighthouses, in: checkout) }
        #expect(five?.message.contains("lighthouse is the name of a theme cozydev ships") == true, "\(five?.message ?? "")")
        #expect(checkout.files(under: checkout.themes) == themes)

        try received(file.data, in: checkout)
        themes = checkout.files(under: checkout.themes)
        // An untracked file elsewhere stands in nobody's way; each of these does.
        for (status, named) in [
            ("?? notes.txt\0 M Themes/tiny/main.js\0", "Themes/tiny/main.js"),
            ("?? notes.txt\0 M Themes/bundled.json\0", "Themes/bundled.json"),
            ("?? notes.txt\0M  Sources/x.swift\0", "Sources/x.swift"),
        ] {
            let asked = Asked()
            let error = #expect(throws: StudioError.self) { try accepted(file.data, in: checkout, asked: asked, status: status) }
            #expect(error?.message.contains(named) == true && error?.message.contains("nothing was written") == true,
                    "\(error?.message ?? "")")
            #expect(asked.git == [["status", "--porcelain", "-z"]], "\(asked.git)")
            #expect(checkout.files(under: checkout.themes) == themes, "\(named)")
        }
    }

    /// A later receive of the same id writes the record anew, so an acceptance from an issue must be of that issue's
    /// reception, or the commit would credit whoever was received last.
    @Test func anAcceptanceIsOfTheIssueThatWasLastReceived() throws {
        let file = try GoodFile.shared.get()
        let bobs = ThemeReceive.Issue(author: "bob", body: formBody(), comments: [])
        let checkout = try ReceiveCheckout()
        try received(file.data, in: checkout, from: annasIssue)
        var themes = checkout.files(under: checkout.themes)
        let other = #expect(throws: StudioError.self) { try accepted(file.data, in: checkout, from: bobs) }
        #expect(other?.message.contains("last received from issue #7 by anna") == true, "\(other?.message ?? "")")
        #expect(checkout.files(under: checkout.themes) == themes)

        let given = try ReceiveCheckout()
        try received(file.data, in: given)
        themes = given.files(under: given.themes)
        let file2 = #expect(throws: StudioError.self) { try accepted(file.data, in: given, from: annasIssue) }
        #expect(file2?.message.contains("a file with no issue") == true, "\(file2?.message ?? "")")
        #expect(given.files(under: given.themes) == themes)
    }

    /// A folder under Themes/ that is no shared theme on the list, such as a theme being made here, is never replaced
    /// by a stranger's of the same name.
    @Test func aFolderNotOnTheListIsNeverReplaced() throws {
        let file = try GoodFile.shared.get()
        let checkout = try ReceiveCheckout()
        let ours = checkout.themes.appendingPathComponent("tiny")
        try FileManager.default.createDirectory(at: ours, withIntermediateDirectories: true)
        try Data("// ours, being made\n".utf8).write(to: ours.appendingPathComponent("main.js"))
        let output = try receive(file.data, in: checkout)
        #expect(output.text.contains("Themes/tiny/ is there and is no shared theme on the list"), "\(output.text)")
        let themes = checkout.files(under: checkout.themes)
        let asked = Asked()
        let error = #expect(throws: StudioError.self) { try accepted(file.data, in: checkout, asked: asked) }
        #expect(error?.message.contains("Themes/tiny/ is there") == true, "\(error?.message ?? "")")
        #expect(checkout.files(under: checkout.themes) == themes)
        #expect(asked.git == [["status", "--porcelain", "-z"]], "\(asked.git)")
    }

    /// The remote's own words after `theme` are not taken as a theme's name.
    @Test func aRemoteWordIsNoThemesName() throws {
        let checkout = try ReceiveCheckout()
        let named = try GoodFile.shared.get().changed {
            $0.files["manifest.json"] = #"{"name": "share", "sources": ["theme.js"]}"#
        }
        let error = #expect(throws: StudioError.self) { try receive(named, in: checkout) }
        #expect(error?.message.contains("word of cozydev's remote") == true, "\(error?.message ?? "")")
        #expect(!FileManager.default.fileExists(atPath: checkout.received.appendingPathComponent("share").path))
    }

    /// Review Focus 3.
    @Test func anAuthorThatCleansToNothingIsRefused() throws {
        let data = try named(author: "<<-- . -->>")
        let checkout = try ReceiveCheckout()
        try received(data, in: checkout)
        let themes = checkout.files(under: checkout.themes)
        let asked = Asked()
        let error = #expect(throws: StudioError.self) { try accepted(data, in: checkout, asked: asked) }
        #expect(error?.message.contains("leaves no name") == true, "\(error?.message ?? "")")
        #expect(checkout.files(under: checkout.themes) == themes)
        #expect(asked.git.isEmpty, "\(asked.git)")
    }

    /// Review Focus 3: a title and an author stand in COMMUNITY.md as text, with no image and no link in them.
    @Test func aTitleCannotBeMarkupInTheList() throws {
        let data = try named(title: "![](http://x/y.png)", author: "`a` [b](c)")
        let checkout = try ReceiveCheckout()
        try received(data, in: checkout)
        _ = try accepted(data, in: checkout)
        let text = try String(contentsOf: checkout.themes.appendingPathComponent("COMMUNITY.md"), encoding: .utf8)
        let lines = text.split(separator: "\n").map(String.init)
        #expect(lines.contains(#"### \!\[\]\(http\:\/\/x\/y\.png\)"#), "\(text)")
        #expect(lines.contains(#"by \`a\` \[b\]\(c\)"#), "\(text)")
        // The one image and the one link target in the file are the day's picture.
        #expect(text.components(separatedBy: "![").count == 2 && text.components(separatedBy: "](").count == 2, "\(text)")
        #expect(lines.last == #"![\!\[\]\(http\:\/\/x\/y\.png\)](tiny/day.png)"#, "\(text)")
    }

    @Test func aNewVersionReplacesTheFolderAndTheRow() throws {
        let first = try named(title: "Tiny One") {
            $0.files["manifest.json"] = #"{"name": "tiny", "sources": ["theme.js", "extra.js"]}"#
            $0.files["extra.js"] = "// a helper the next version does without\n"
        }
        let second = try GoodFile.shared.get().data
        let checkout = try ReceiveCheckout()
        try received(first, in: checkout)
        _ = try accepted(first, in: checkout)
        #expect(FileManager.default.fileExists(atPath: checkout.themes.appendingPathComponent("tiny/extra.js").path))
        try received(second, in: checkout)
        _ = try accepted(second, in: checkout)
        #expect(!FileManager.default.fileExists(atPath: checkout.themes.appendingPathComponent("tiny/extra.js").path))
        let tinys = try rows(checkout).filter { $0["id"] as? String == "tiny" }
        #expect(tinys.count == 1 && tinys.first?["title"] as? String == "Tiny", "\(tinys)")
        let text = try String(contentsOf: checkout.themes.appendingPathComponent("COMMUNITY.md"), encoding: .utf8)
        #expect(text.split(separator: "\n").filter { $0.hasPrefix("### ") } == ["### Tiny"], "\(text)")
    }

    /// The one test that runs git: in a repository of its own in a temp folder, never the checkout's.
    @Test func aRealRepositoryTakesTheCommit() throws {
        let file = try GoodFile.shared.get()
        let checkout = try ReceiveCheckout()
        let hooks = checkout.url.appendingPathComponent("no-hooks")
        try FileManager.default.createDirectory(at: hooks, withIntermediateDirectories: true)
        try Data("*.scene.map.json\nbuild/\n*.share.json\nno-hooks/\n".utf8).write(to: checkout.url.appendingPathComponent(".gitignore"))
        try Data(ThemeReceive.communityStart.utf8).write(to: checkout.themes.appendingPathComponent("COMMUNITY.md"))
        func git(_ arguments: String...) throws -> String { try ThemeReceive.git(arguments, checkout.url) }
        _ = try git("init", "--quiet")
        _ = try git("config", "user.name", "Maintainer")
        _ = try git("config", "user.email", "maintainer@example.com")
        _ = try git("config", "commit.gpgsign", "false")
        _ = try git("config", "core.hooksPath", hooks.path)
        _ = try git("add", "-A")
        _ = try git("commit", "--quiet", "-m", "The checkout as it was")
        #expect(try git("status", "--porcelain") == "")

        try received(file.data, in: checkout, from: annasIssue)
        _ = try accepted(file.data, in: checkout, from: annasIssue, git: ThemeReceive.git)
        #expect(try git("rev-list", "--count", "HEAD") == "2\n")
        #expect(try git("log", "-1", "--format=%an <%ae>") == "cozydev <42+anna@users.noreply.github.com>\n")
        let paths = try git("show", "--name-only", "--format=", "HEAD").split(separator: "\n").map(String.init)
        #expect(paths.allSatisfy { $0.hasPrefix("Themes/tiny/") || $0 == "Themes/bundled.json" || $0 == "Themes/COMMUNITY.md" }, "\(paths)")
        #expect(paths.contains("Themes/tiny/tiny.scene.json") && paths.contains("Themes/tiny/day.png"), "\(paths)")
        #expect(paths.contains("Themes/bundled.json") && paths.contains("Themes/COMMUNITY.md"), "\(paths)")
        #expect(try git("status", "--porcelain") == "")
    }

    /// A stranger's moments file with a field this reader does not know is still received: the check says it was
    /// passed over, and the moment is judged without it.
    @Test func aReceivedThemesUnknownFieldIsANoteNotARefusal() throws {
        let moments = #"{"moments": [{"name": "m", "at": "2026-10-26T13:00", "size": "full"}]}"#
        let data = try GoodFile.shared.get().changed { $0.files[Moments.fileName] = moments }
        let checkout = try ReceiveCheckout()
        let output = try receive(data, in: checkout)
        #expect(output.text.contains("the studio refuses this file until the field is gone: moments.json: the moment m has no field \"size\""), "\(output.text)")
        #expect(!output.text.contains("is not {\"moments\""), "\(output.text)")
    }
}
