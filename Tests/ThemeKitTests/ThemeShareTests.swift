import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A copy of `Fixtures/tiny` in a fresh temp folder, its JavaScript changed by `change` and `extra` files laid beside
/// it, removed when the test ends. Its `work` folder is the working folder a share is run from.
private final class ShareCopy {
    let url: URL

    init(change: (String) -> String = { $0 }, manifest: String? = nil, extra: [String: String] = [:]) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("share-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url.appendingPathComponent("work"), withIntermediateDirectories: true)
        let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/tiny")
        let theme = try String(contentsOf: fixture.appendingPathComponent("theme.js"), encoding: .utf8)
        try change(theme).write(to: url.appendingPathComponent("theme.js"), atomically: true, encoding: .utf8)
        let listed = try manifest ?? String(contentsOf: fixture.appendingPathComponent("manifest.json"), encoding: .utf8)
        try listed.write(to: url.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        for (name, text) in extra {
            let file = url.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
    }

    /// The theme's name in cozy.theme and the manifest's, set to `name`.
    convenience init(name: String) throws {
        try self.init(
            change: { $0.replacingOccurrences(of: #"name: "tiny""#, with: #"name: "\#(name)""#) },
            manifest: #"{"name": "\#(name)", "sources": ["theme.js"]}"#)
    }

    var work: URL { url.appendingPathComponent("work") }

    /// Every shared file under the copy.
    var shareFiles: [String] {
        (FileManager.default.enumerator(atPath: url.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(SharedTheme.suffix) }
    }

    func share(
        home: ToolHome, open: Bool = false,
        opener: (URL, URL) throws -> Void = { _, _ in Issue.record("the form was opened") }
    ) throws -> StudioOutput {
        try ThemeShare.run(
            folder: url, out: nil, open: open, home: home, workingDirectory: work, opener: opener)
    }

    /// The shared file written for `id`, read as receiving reads it.
    func shared(_ id: String = "tiny") throws -> SharedTheme {
        try SharedTheme.read(Data(contentsOf: work.appendingPathComponent("share/\(id)\(SharedTheme.suffix)")))
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

/// A checkout-shaped home whose list is `list`: by default Lighthouse, one of the five, and tiny, a shared theme.
private func shareHome(
    _ list: String? = #"{"themes": [{"id": "lighthouse", "title": "Lighthouse"}, {"id": "tiny", "title": "Tiny", "community": true, "author": "cozydev"}]}"#
) throws -> ToolHome {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("share-home-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder.appendingPathComponent("Themes"), withIntermediateDirectories: true)
    if let list { try Data(list.utf8).write(to: folder.appendingPathComponent("Themes/\(ThemeCatalog.listName)")) }
    return .checkout(folder)
}

/// One good copy shared once with `open`: a notes file, an unlisted source and the theme's own export beside it. The
/// tests that only look share it.
private final class GoodShare {
    static let shared = Result { try GoodShare() }

    let copy: ShareCopy
    let output: StudioOutput
    /// What the opener was given, and whether the file lay there when it was called.
    let opened: [(form: URL, file: URL, written: Bool)]

    init() throws {
        copy = try ShareCopy(extra: ["notes.txt": "ideas", "old.js": "// an older sky", "tiny.cozytheme": "{}"])
        var opened: [(URL, URL, Bool)] = []
        output = try copy.share(home: try shareHome(), open: true) {
            opened.append(($0, $1, FileManager.default.fileExists(atPath: $1.path)))
        }
        self.opened = opened
    }
}

/// One copy shared once with a `moments.json` whose waiting moment names the copy's folder. The moments file writes the path's slashes escaped, as JSON may: the moment reads the path itself, and
/// so does its line in check, but the file's own text holds no path for the shared file to carry.
private final class PathShare {
    static let shared = Result { try PathShare() }

    let copy: ShareCopy
    let moments: String

    init() throws {
        copy = try ShareCopy()
        let escaped = copy.url.path.replacingOccurrences(of: "/", with: #"\/"#)
        moments = #"{"moments": [{"name": "later", "at": "2026-10-26T13:00", "pending": "waits for \#(escaped)\/sky.js"}]}"#
        try moments.write(to: copy.url.appendingPathComponent("moments.json"), atomically: true, encoding: .utf8)
        _ = try copy.share(home: try shareHome())
    }
}

@Suite struct ThemeShareTests {
    @Test func theFileHoldsTheManifestsSourcesAndTheBake() throws {
        let good = try GoodShare.shared.get()
        let shared = try good.copy.shared()
        let folder = good.copy.url
        #expect(Set(shared.files.keys) == ["manifest.json", "theme.js"])
        for name in ["manifest.json", "theme.js"] {
            #expect(shared.files[name] == (try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)))
        }
        #expect(shared.scene == (try String(contentsOf: folder.appendingPathComponent("tiny.scene.json"), encoding: .utf8)))
        let output = try JSONDecoder().decode(Left.self, from: Data(good.output.json.utf8))
        #expect(output.left == ["notes.txt", "old.js", "work"], "\(output.left)")

        let path = try PathShare.shared.get()
        #expect(try path.copy.shared().files["moments.json"] == path.moments)
    }

    /// The rehearsal (Task 8): a first theme's folder holds the `.cozytheme` its export wrote, and share called it left
    /// out, as if a file of the theme's were missing from the share. It is the bake under another name.
    @Test func theThemesOwnExportIsNotLeftOut() throws {
        let output = try JSONDecoder().decode(Left.self, from: Data(try GoodShare.shared.get().output.json.utf8))
        #expect(!output.left.contains("tiny.cozytheme"), "\(output.left)")
    }

    /// The rehearsal (Task 8): a file left out was said as "watertower\u{2e}cozytheme", its dot escaped as a name's
    /// would be. A file's name is said as the person sees it in the Finder.
    @Test func aFileLeftOutIsSaidByItsPlainName() throws {
        let text = try GoodShare.shared.get().output.text
        #expect(text.contains("left out, as the manifest does not list them: notes.txt, old.js, work"), "\(text)")
    }

    /// Review Focus 1: a message that names the person's folders is scrubbed before it goes into the report.
    @Test func nothingOfTheComputerIsInTheFile() throws {
        let path = try PathShare.shared.get()
        let text = String(decoding: try Data(contentsOf: path.copy.work.appendingPathComponent("share/tiny.share.json")), as: UTF8.self)
        // The report says the moment waits, so it had the path to take out.
        let report = try path.copy.shared().report
        #expect(report.warnings.contains { $0.contains("waits for the theme folder/sky.js") }, "\(report.warnings)")
        for place in [path.copy.url.path, path.copy.url.resolvingSymlinksInPath().path,
                      FileManager.default.homeDirectoryForCurrentUser.path, NSUserName()] {
            #expect(!text.contains(place), "\(place)")
        }
    }

    /// Each of the three folders is taken out of a report's line as its own word, as given and with its links
    /// followed; folders that do not exist stand in for a working folder apart from the theme's and a home folder.
    @Test func eachOfThePersonsFoldersIsSaidAsAWord() {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("scrub-\(UUID().uuidString)")
        let (folder, work, home) = (base.appendingPathComponent("theme"), base.appendingPathComponent("work"),
                                    base.appendingPathComponent("home"))
        let text = "a \(folder.path)/sky.js, b \(work.path)/share, c \(home.path)/notes"
        let said = ThemeShare.scrubbed(text, folder: folder, workingDirectory: work, home: home)
        #expect(said == "a the theme folder/sky.js, b the working folder/share, c the home folder/notes", "\(said)")
    }

    /// Review Focus 1: a moments file that is a link to a file outside the folder is refused, and nothing is written.
    @Test func aMomentsFileThatLinksOutOfTheFolderIsRefused() throws {
        let copy = try ShareCopy()
        let elsewhere = FileManager.default.temporaryDirectory.appendingPathComponent("share-outside-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: elsewhere) }
        let outside = elsewhere.appendingPathComponent("config")
        try #"{"moments": []}"#.write(to: outside, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: copy.url.appendingPathComponent("moments.json"), withDestinationURL: outside)
        // Refused by share's own read, before check (whose moments run refuses a link too) is reached.
        let error = #expect(throws: StudioError.self) { try copy.share(home: try shareHome()) }
        #expect(error?.message.contains("a link is refused") == true, "\(error?.message ?? "")")
        #expect(copy.shareFiles.isEmpty)
    }

    @Test func oneOfTheFivesNamesIsRefusedAndASharedThemesIsNot() throws {
        let lighthouse = try ShareCopy(name: "lighthouse")
        let error = #expect(throws: StudioError.self) { try lighthouse.share(home: try shareHome()) }
        #expect(error?.message.contains("a theme cozydev ships") == true, "\(error?.message ?? "")")
        #expect(lighthouse.shareFiles.isEmpty)
        // tiny is a shared theme's row: GoodShare's list has it, and its file was written.
        #expect(try GoodShare.shared.get().copy.shareFiles == ["work/share/tiny.share.json"])
        // Without a list that names a theme nothing is guarded, so nothing is baked.
        for list in [nil, #"{"themes": []}"#] {
            let copy = try ShareCopy()
            let error = #expect(throws: StudioError.self) { try copy.share(home: try shareHome(list)) }
            #expect(error?.message.contains("list of the themes cozydev ships") == true, "\(error?.message ?? "")")
            #expect(!FileManager.default.fileExists(atPath: copy.url.appendingPathComponent("tiny.scene.json").path))
        }
    }

    /// M4, a rule on the doc alone, as export's test has it: tiny's flipbook made to boil at 2 frames a second.
    @Test func aThemeThatFailsCheckGetsNoFile() throws {
        let copy = try ShareCopy { $0.replacingOccurrences(of: "{fps: 4}", with: "{fps: 2, boil: true}") }
        let error = #expect(throws: StudioError.self) { try copy.share(home: try shareHome()) }
        #expect(error?.message.contains("FAIL M4") == true, "\(error?.message ?? "")")
        #expect(copy.shareFiles.isEmpty)
    }

    @Test func aThemeWhoseOwnMomentFailsGetsNoFile() throws {
        let copy = try ShareCopy(extra: [
            "moments.json": #"{"moments": [{"name": "night-noon", "at": "2026-10-26T01:00", "expect": [{"by": 1, "holds": ["day"]}]}]}"#
        ])
        let error = #expect(throws: StudioError.self) { try copy.share(home: try shareHome()) }
        #expect(error?.message.contains("FAIL moments: night-noon") == true, "\(error?.message ?? "")")
        #expect(copy.shareFiles.isEmpty)
    }

    @Test func theSkeletonsNameAndAnotherLicenceAreRefused() throws {
        // The skeleton's author as the skill gives it, so the tool and the skill cannot drift apart.
        let skill = try String(contentsOf: repo.appendingPathComponent(".claude/skills/cozydev-theme/SKILL.md"), encoding: .utf8)
        let line = try #require(skill.split(separator: "\n").first { $0.contains("cozy.theme({") && $0.contains("author: ") })
        let start = try #require(line.range(of: #"author: ""#))
        let placeholder = String(line[start.upperBound...].prefix { $0 != "\"" })
        for (author, license, said) in [
            (placeholder, "MIT", "skeleton"), ("   ", "MIT", "no letter or digit"), ("cozydev", "CC-BY-4.0", "MIT"),
        ] {
            let copy = try ShareCopy {
                $0.replacingOccurrences(of: #"author: "cozydev""#, with: #"author: "\#(author)""#)
                    .replacingOccurrences(of: #"license: "MIT""#, with: #"license: "\#(license)""#)
            }
            let error = #expect(throws: StudioError.self) { try copy.share(home: try shareHome()) }
            #expect(error?.message.contains(said) == true, "\(author), \(license): \(error?.message ?? "")")
            #expect(copy.shareFiles.isEmpty)
        }
    }

    @Test func aSourceInASubfolderIsRefused() throws {
        let copy = try ShareCopy(
            manifest: #"{"name": "tiny", "sources": ["theme.js", "parts/sky.js"]}"#, extra: ["parts/sky.js": "// the sky"])
        let error = #expect(throws: StudioError.self) { try copy.share(home: try shareHome()) }
        #expect(error?.message.contains("subfolder") == true, "\(error?.message ?? "")")
        #expect(copy.shareFiles.isEmpty)
    }

    /// One name more than the file holds is refused by the read receiving makes; a source over a text's cap stops at
    /// the bake, which reads a source under the same cap.
    @Test func aThemeOverACapGetsNoFile() throws {
        let many = (1..<SharedTheme.mostFiles).map { "part\($0).js" }
        let manifest = #"{"name": "tiny", "sources": ["theme.js", "# + many.map { "\"\($0)\"" }.joined(separator: ", ") + "]}"
        let copy = try ShareCopy(manifest: manifest, extra: Dictionary(uniqueKeysWithValues: many.map { ($0, "// \($0)") }))
        let error = #expect(throws: StudioError.self) { try copy.share(home: try shareHome()) }
        #expect(error?.message.contains("at most \(SharedTheme.mostFiles)") == true, "\(error?.message ?? "")")
        #expect(copy.shareFiles.isEmpty)

        let large = try ShareCopy(
            manifest: #"{"name": "tiny", "sources": ["theme.js", "big.js"]}"#,
            extra: ["big.js": "//" + String(repeating: "x", count: SharedTheme.fileBytes - 1)])
        var opened = 0
        let refused = #expect(throws: (any Error).self) {
            try large.share(home: try shareHome(), open: true) { _, _ in opened += 1 }
        }
        #expect("\(refused.map { "\($0)" } ?? "")".contains("at most \(SharedTheme.fileBytes)"), "\(String(describing: refused))")
        #expect(large.shareFiles.isEmpty)
        #expect(opened == 0, "a refusal opens no form")
    }

    @Test func theFormIsOpenedOnlyWhenAskedAndOnlyAfterTheFileIsWritten() throws {
        let good = try GoodShare.shared.get()
        #expect(good.opened.count == 1)
        let opened = try #require(good.opened.first)
        #expect(opened.form == ThemeShare.form && opened.written)
        #expect(opened.file.path == good.copy.work.appendingPathComponent("share/tiny.share.json").standardizedFileURL.path)
        #expect(good.output.text.hasSuffix("share: opened the form; drop \(Origin.shown(opened.file.path)) into it"))
        // The address carries nothing of the theme or the person: the one query item is the form's template.
        let items = URLComponents(url: ThemeShare.form, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.map(\.name) == ["template"], "\(items)")
        // PathShare was not asked to open, and its opener records an issue if it is called.
        _ = try PathShare.shared.get()
    }
}

/// What the tests read of `ThemeShare.Output`'s JSON.
private struct Left: Decodable {
    var left: [String]
    var warnings: [String]
}
