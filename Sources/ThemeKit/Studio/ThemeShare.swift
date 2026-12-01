import CozyCore
import Foundation

/// `cozydev-theme share <theme folder> [--out <file>] [--open] [--json]`: a theme a person made, held to the
/// gates and written into one file (`SharedTheme`) that they drop into the repository's issue form.
///
/// The tool never talks to the network: `--open` hands the form's fixed address to `/usr/bin/open`, and that address
/// carries nothing about the theme or the person. Nothing of the computer goes into the file but the theme's own
/// sources, its bake and a report whose text has the person's folders taken out.
public enum ThemeShare {
    /// The repository the form belongs to, and `receive` reads from: its address stands here and nowhere else.
    public static let repository = "cozydevapp/cozydev"
    /// The remote's own words after `theme` (`RemoteCommand`): a shipped theme of such a name could never be picked
    /// over the remote, so neither `share` nor `receive` takes one.
    static let remoteWords: Set<String> = ["make", "share"]

    /// The author the skill's skeleton gives a new theme, which says no one's name; the skill's tests hold the two
    /// together.
    static let placeholderAuthor = "YOUR NAME"

    /// The issue form a shared theme is dropped into.
    public static var form: URL {
        URL(string: "https://github.com/\(repository)/issues/new?template=share-a-theme.yml")!
    }

    public struct Output: Encodable {
        public var id: String, file: String, bytes: Int
        /// Files in the folder that the manifest does not list, and so stayed.
        public var left: [String]
        public var warnings: [String]
        public var opened: Bool
    }

    /// Bakes `folder`, holds it to the gates and writes its shared file at `out`, else at
    /// `<workingDirectory>/share/<id>.share.json`, its folder made. What it costs to draw is measured where it is
    /// received, not here. With `open`, `opener` is given the form and the file once the file is written. A refusal throws, and nothing is written.
    public static func run(
        folder: URL, out: URL?, open: Bool, home: ToolHome, workingDirectory: URL,
        opener: (URL, URL) throws -> Void = ThemeShare.openFormAndReveal
    ) throws -> StudioOutput {
        // As export guards it: without the list the guard against the five's names would hold nothing.
        let rows = AppLaunch.shippedRows(home.bundledList)
        guard !rows.isEmpty else {
            throw StudioError(
                "cannot read the list of the themes cozydev ships at \(Printable.quoted(home.bundledList.path)), "
                    + "or it names none; run share with the app's own cozydev-theme or from inside cozydev's "
                    + "repository, where a broken Themes/bundled.json comes back with git restore")
        }
        let given = folder
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let (scene, baked) = try Origin.baking(try Bake.sceneFile(in: folder)) {
            URL(fileURLWithPath: try Bake.bake(folder: folder).outputPath)
        }
        let origin = Origin(scenes: [baked])
        let sceneData = try Data(contentsOf: scene)
        let doc: SceneDoc
        switch SceneDocReader.read(sceneData) {
        case .success(let read): doc = read
        case .failure(let errors): throw errors
        }

        // The id is the scene's own name, and the manifest's must be the same: the shipped scene lies at
        // Themes/<id>/<id>.scene.json, under the manifest's name.
        let id = doc.name
        guard ThemeCatalog.isID(id) else {
            throw StudioError(
                "the theme's name \(Printable.name(id)) is not an id cozydev takes: lower-case letters, digits and -, "
                    + "1 to \(ThemeCatalog.idLimit) of them; rename the theme (the name in cozy.theme) and share again")
        }
        let manifestName = scene.lastPathComponent.dropLast(".scene.json".count)
        guard manifestName == id else {
            throw StudioError(
                "the manifest's name \(Printable.name(String(manifestName))) is not the theme's, \(id); "
                    + "make the name in manifest.json the one in cozy.theme and share again")
        }
        // A shared theme's id may come again: that is its new version. One of the five's may not.
        guard !rows.contains(where: { $0.id == id && !$0.community }) else {
            throw StudioError(
                "\(id) is the name of a theme cozydev ships; rename the theme (the name in cozy.theme and the "
                    + "manifest's) and share again")
        }
        guard !remoteWords.contains(id) else {
            throw StudioError(
                "\(id) is a word of cozydev's own (theme \(id)), so a theme of that name could not be picked by it; "
                    + "rename the theme (the name in cozy.theme and the manifest's) and share again")
        }

        // The file's texts: the manifest, the moments when there are any, and each listed source, each a plain name.
        var files: [String: String] = [:]
        let sources = try Bake.sourceNames(in: folder)
        for name in sources {
            guard SharedTheme.isFileName(name) else {
                throw StudioError(
                    "the source \(Printable.quoted(name)) is not a plain file name in the theme folder (a source in "
                        + "a subfolder is not shared): name the sources letters, digits, - _ and ., ending in .js, "
                        + "in the folder itself, and share again")
            }
            let data = try Bake.readData(try Bake.source(name, in: folder), cap: Bake.Caps.sourceBytes, label: name)
            files[name] = try Bake.utf8(data, label: name)
        }
        // Read as plain files: a link is refused, so nothing outside the folder is taken in its name. The refusal
        // says so only for a link; any other keeps the read's own reason.
        func plain(_ name: String, cap: Int) throws -> String {
            let url = folder.appendingPathComponent(name)
            var info = stat()
            if lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFLNK {
                throw StudioError(
                    "\(name) is a link; a shared theme's files are plain files of its own folder, and a link is "
                        + "refused so that nothing outside the folder is shared in its name")
            }
            return try Bake.utf8(try Bake.readData(url, cap: cap, label: name), label: name)
        }
        files["manifest.json"] = try plain("manifest.json", cap: Bake.Caps.manifestBytes)
        var info = stat()
        if lstat(folder.appendingPathComponent(Moments.fileName).path, &info) == 0 {
            files[Moments.fileName] = try plain(Moments.fileName, cap: Moments.fileBytes)
        }

        let author = ThemeCatalog.author(doc.author)
        guard !author.isEmpty else {
            throw StudioError(
                "the theme's author \(Printable.quoted(doc.author)) holds no letter or digit; put the name you "
                    + "want shown in cozy.theme's author and share again")
        }
        guard author.lowercased() != placeholderAuthor.lowercased() else {
            throw StudioError(
                "the theme's author is still the skeleton's \(Printable.quoted(placeholderAuthor)); put the name you "
                    + "want shown in cozy.theme's author and share again")
        }
        guard doc.license == "MIT" else {
            throw StudioError(
                "the theme's license is \(Printable.quoted(doc.license)); cozydev takes shared themes under MIT, so "
                    + "set license: \"MIT\" in cozy.theme to share it")
        }

        // On the folder, so the theme's own moments are held, as receiving it holds them.
        var checked: Origin?
        let findings = try Check.run(scene: folder, origin: &checked)
        let fails = findings.filter { $0.severity == .fail }
        guard fails.isEmpty else {
            throw StudioError(
                "\(id) fails check, and a theme that fails is not shared:\n"
                    + fails.map { "FAIL \($0.rule): \($0.detail)" }.joined(separator: "\n"))
        }
        let homeFolder = FileManager.default.homeDirectoryForCurrentUser
        func scrub(_ text: String) -> String {
            ThemeCatalog.said(scrubbed(text, folder: given, workingDirectory: workingDirectory, home: homeFolder))
        }
        let reported = findings.map { scrub("\($0.severity.rawValue.uppercased()) \($0.rule): \($0.detail)") }
        let warnings = findings.filter { $0.severity == .warn }.map { scrub("WARN \($0.rule): \($0.detail)") }

        let theme = SharedTheme(
            files: files, scene: String(decoding: sceneData, as: UTF8.self),
            report: SharedTheme.Report(stamp: home.stamp, warnings: reported))
        let data = try theme.encoded()
        // Read back as receiving reads it, so a theme over a cap is refused here, with the cap named.
        do {
            _ = try SharedTheme.read(data)
        } catch let error as StudioError {
            throw StudioError("\(id) is not shared: \(error.message)")
        }
        let file = (out ?? workingDirectory.appendingPathComponent("share/\(id)\(SharedTheme.suffix)")).standardizedFileURL
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        } catch {
            throw StudioError("\(Printable.quoted(file.path)) cannot be written: \(error.localizedDescription)")
        }

        // What lies in the folder and stays: neither a file of the share nor the bake's own scene and map, nor the
        // theme's export, the bake under the name `export` gives it there, which a first theme's folder holds.
        let made: Set<String> = [
            scene.lastPathComponent, SourceMap.url(forScene: scene).lastPathComponent,
            "\(id).\(ThemeFolder.fileExtension)",
        ]
        let left = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { !$0.hasPrefix(".") && files[$0] == nil && !made.contains($0) }.sorted()

        var lines: [String] = []
        lines += warnings.map { "share: \($0)" }
        if !left.isEmpty {
            // A file's name as the person sees it in the Finder, dots and all; one with other characters in quotes.
            let said = left.map { Printable.atom($0) == $0 ? $0 : Printable.quoted($0) }
            lines.append("share: left out, as the manifest does not list them: \(said.joined(separator: ", "))")
        }
        lines.append("share: wrote \(Origin.shown(file.path)) (\(data.count) bytes)")
        lines.append(
            "share: it holds \(files.keys.sorted().joined(separator: ", ")), the baked scene and check's findings; no path, "
                + "no user name and no picture")
        if open {
            try opener(form, file)
            lines.append("share: opened the form; drop \(Origin.shown(file.path)) into it")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let output = Output(id: id, file: file.path, bytes: data.count, left: left, warnings: warnings, opened: open)
        return StudioOutput(
            text: lines.joined(separator: "\n"), json: String(decoding: try encoder.encode(output), as: UTF8.self),
            origin: origin)
    }

    /// `text` without the theme folder's path, the working folder's and the home folder's, each said as a word
    /// in their place: what goes into the file's report never names a place on the person's computer. Each folder is
    /// taken out as given, standardized and with its links followed (`/var` is `/private/var`), the longest first, so
    /// a folder inside another is named as itself.
    static func scrubbed(_ text: String, folder: URL, workingDirectory: URL, home: URL) -> String {
        var places: [(path: String, word: String)] = []
        for (url, word) in [(folder, "the theme folder"), (workingDirectory, "the working folder"), (home, "the home folder")] {
            for form in [url.path, url.standardizedFileURL.path, url.standardizedFileURL.resolvingSymlinksInPath().path] {
                var path = form
                while path.count > 1, path.hasSuffix("/") { path.removeLast() }
                guard path.count > 1, !places.contains(where: { $0.path == path }) else { continue }
                places.append((path, word))
            }
        }
        var result = text
        for place in places.sorted(by: { $0.path.count > $1.path.count }) {
            result = result.replacingOccurrences(of: place.path, with: place.word)
        }
        return result
    }

    /// `/usr/bin/open <form>`, then `/usr/bin/open -R <file>`: the form in the browser and the file in the Finder.
    public static func openFormAndReveal(_ form: URL, _ file: URL) throws {
        for arguments in [[form.absoluteString], ["-R", file.path]] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            process.arguments = arguments
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw StudioError(
                    "the file is written at \(Printable.quoted(file.path)), but open could not open "
                        + "\(Printable.quoted(arguments.last ?? "")); open the form \(form.absoluteString) yourself")
            }
        }
    }
}
