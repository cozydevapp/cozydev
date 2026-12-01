import CozyCore
import Darwin
import Foundation
import Testing
@testable import ThemeKit

/// A copy of `Fixtures/tiny` in a fresh temp folder, its theme's name in cozy.theme set to `name` and its
/// JavaScript changed by `change`, removed when the test ends.
private final class ExportCopy {
    let url: URL

    init(name: String = "tiny", change: (String) -> String = { $0 }) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/tiny")
        try FileManager.default.copyItem(at: fixture.appendingPathComponent("manifest.json"), to: url.appendingPathComponent("manifest.json"))
        let theme = try String(contentsOf: fixture.appendingPathComponent("theme.js"), encoding: .utf8)
        let renamed = theme.replacingOccurrences(of: #"name: "tiny""#, with: #"name: "\#(name)""#)
        try change(renamed).write(to: url.appendingPathComponent("theme.js"), atomically: true, encoding: .utf8)
    }

    /// Every `.cozytheme` under the copy.
    var themeFiles: [String] {
        (FileManager.default.enumerator(atPath: url.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".cozytheme") }
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

/// A checkout-shaped home whose Themes/bundled.json lists lighthouse.
private func checkoutHome() throws -> (home: ToolHome, folder: URL) {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("export-home-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder.appendingPathComponent("Themes"), withIntermediateDirectories: true)
    try Data(#"{"themes": [{"id": "lighthouse", "title": "Lighthouse"}]}"#.utf8)
        .write(to: folder.appendingPathComponent("Themes/\(ThemeCatalog.listName)"))
    return (.checkout(folder), folder)
}

/// One good copy exported once with `add`, the order its stop and open came in, and what open was given: the suite's
/// tests that only read a good export share it.
private final class GoodExport {
    static let shared = Result { try GoodExport() }

    let copy: ExportCopy
    let home: ToolHome
    let output: StudioOutput
    let calls: [String]
    let opened: (bundle: URL, file: URL)?

    init() throws {
        copy = try ExportCopy()
        (home, _) = try checkoutHome()
        var calls: [String] = []
        var opened: (URL, URL)?
        output = try ThemeExport.run(
            folder: copy.url, out: nil, add: true, home: home, apps: copy.url.appendingPathComponent("no-apps"),
            stop: { _, _ in calls.append("stop"); return [] },
            open: { bundle, file in calls.append("open"); opened = (bundle, file) })
        self.calls = calls
        self.opened = opened
    }
}

@Suite struct ThemeExportTests {
    @Test func theThemeFileHasTheSceneFilesBytes() throws {
        let good = try GoodExport.shared.get()
        let folder = good.copy.url.resolvingSymlinksInPath()
        let file = folder.appendingPathComponent("tiny.cozytheme")
        #expect(good.copy.themeFiles == ["tiny.cozytheme"])
        #expect(try Data(contentsOf: file) == Data(contentsOf: folder.appendingPathComponent("tiny.scene.json")))
    }

    @Test func aThemeNamedAsABundledOneGetsNoThemeFile() throws {
        let copy = try ExportCopy(name: "lighthouse")
        let (home, homeFolder) = try checkoutHome()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        #expect(throws: StudioError.self) {
            try ThemeExport.run(folder: copy.url, out: nil, add: false, home: home)
        }
        #expect(copy.themeFiles.isEmpty)
    }

    /// Review Focus 2: an underscore is a manifest's and the skill's, but no id the app takes.
    @Test func aNameThatIsNotAnIdIsRefusedWithTheRule() throws {
        let copy = try ExportCopy(name: "my_theme")
        let (home, homeFolder) = try checkoutHome()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        let error = #expect(throws: StudioError.self) {
            try ThemeExport.run(folder: copy.url, out: nil, add: false, home: home)
        }
        let message = error?.message ?? ""
        #expect(message.contains("my_theme") && message.contains("lower-case letters, digits and -"), "\(message)")
        #expect(copy.themeFiles.isEmpty)
    }

    /// Review Focus 1: the app's reader never runs check, so a fail is stopped here. The cheapest fail is M4, a rule
    /// on the doc alone: tiny's flipbook made to boil at 2 frames a second, below the 4 a boil holds to.
    @Test func aThemeThatFailsCheckGetsNoThemeFile() throws {
        let copy = try ExportCopy { $0.replacingOccurrences(of: "{fps: 4}", with: "{fps: 2, boil: true}") }
        let (home, homeFolder) = try checkoutHome()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        let error = #expect(throws: StudioError.self) {
            try ThemeExport.run(folder: copy.url, out: nil, add: false, home: home)
        }
        #expect(error?.message.contains("FAIL M4") == true, "\(error?.message ?? "")")
        #expect(copy.themeFiles.isEmpty)
    }

    /// Ruling R-b: a theme reaches the person's own themes folder only through the app's question, so an --out there,
    /// a link to it included, is refused before anything is baked, and nothing is stopped or opened.
    @Test func aThemeFileIsNeverWrittenIntoThePersonsThemesFolder() throws {
        let copy = try ExportCopy()
        let (home, homeFolder) = try checkoutHome()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        let state = copy.url.appendingPathComponent("state", isDirectory: true)
        let themes = ThemeExport.themesFolder(state)
        try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
        let link = copy.url.appendingPathComponent("mine")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: themes)
        var calls: [String] = []
        for out in [themes.appendingPathComponent("tiny.cozytheme"), link.appendingPathComponent("tiny.cozytheme")] {
            let error = #expect(throws: StudioError.self) {
                try ThemeExport.run(
                    folder: copy.url, out: out, add: true, home: home, apps: copy.url.appendingPathComponent("no-apps"),
                    state: state, stop: { _, _ in calls.append("stop"); return [] }, open: { _, _ in calls.append("open") })
            }
            #expect(error?.message.contains("--add") == true, "\(error?.message ?? "")")
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: themes.path).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: copy.url.appendingPathComponent("tiny.scene.json").path))
        #expect(calls.isEmpty)
    }

    /// The review's finding: in a studio's tab COZYDEV_STATE_DIR names the studio's state folder, and the person's own
    /// themes folder must still be refused.
    @Test func thePersonsThemesFolderIsRefusedWhateverStateFolderTheEnvironmentNames() throws {
        let copy = try ExportCopy()
        let (home, homeFolder) = try checkoutHome()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        let studio = copy.url.appendingPathComponent("studio-state", isDirectory: true)
        let person = copy.url.appendingPathComponent("person-state", isDirectory: true)
        let themes = ThemeExport.themesFolder(person)
        try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
        #expect(throws: StudioError.self) {
            try ThemeExport.run(
                folder: copy.url, out: themes.appendingPathComponent("tiny.cozytheme"), add: false, home: home,
                state: studio, person: person)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: themes.path).isEmpty)
    }

    /// The review's finding: a checkout's tool run outside its repository finds no bundled list, and without it a
    /// bundled theme's name would pass; so it writes nothing.
    @Test func withoutTheBundledListNoThemeFileIsWritten() throws {
        let copy = try ExportCopy(name: "lighthouse")
        let bare = FileManager.default.temporaryDirectory.appendingPathComponent("export-bare-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: bare, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bare) }
        let error = #expect(throws: StudioError.self) {
            try ThemeExport.run(folder: copy.url, out: nil, add: false, home: .checkout(bare))
        }
        #expect(error?.message.contains("list of the themes cozydev ships") == true, "\(error?.message ?? "")")
        #expect(copy.themeFiles.isEmpty)
    }

    /// A list that is there but names no theme, empty or broken, guards no name either: a bundled theme's name went
    /// through it (review round 2).
    @Test(arguments: ["", "{\"themes\": []}", "not json"])
    func aListThatNamesNoThemeWritesNoThemeFile(list: String) throws {
        let copy = try ExportCopy(name: "lighthouse")
        let bare = FileManager.default.temporaryDirectory.appendingPathComponent("export-empty-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: bare) }
        let home = ToolHome.checkout(bare)
        try FileManager.default.createDirectory(
            at: home.bundledList.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(list.utf8).write(to: home.bundledList)
        let error = #expect(throws: StudioError.self) {
            try ThemeExport.run(folder: copy.url, out: nil, add: false, home: home)
        }
        #expect(error?.message.contains("list of the themes cozydev ships") == true, "\(error?.message ?? "")")
        #expect(copy.themeFiles.isEmpty)
    }

    /// What export stopped is said in its text, the output an agent reads: in the first sitting the agent could not
    /// tell whether the studio window was closed, as only the JSON named it.
    @Test(arguments: [(["main"], "export: stopped the studio's window main"), ([], "export: stopped no studio window")])
    func theTextSaysWhichStudioWindowWasStopped(stopped: [String], line: String) throws {
        let copy = try ExportCopy()
        let (home, homeFolder) = try checkoutHome()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        let output = try ThemeExport.run(
            folder: copy.url, out: nil, add: true, home: home, apps: copy.url.appendingPathComponent("no-apps"),
            stop: { _, _ in stopped }, open: { _, _ in })
        #expect(output.text.split(separator: "\n").map(String.init).contains(line), "\(output.text)")
    }

    @Test func theStudioIsStoppedBeforeTheFileIsOpened() throws {
        let good = try GoodExport.shared.get()
        #expect(good.calls == ["stop", "open"])
        let opened = try #require(good.opened)
        #expect(opened.bundle.standardizedFileURL.path == good.home.path + "/build/cozydev.app")
        #expect(opened.file.resolvingSymlinksInPath() == good.copy.url.resolvingSymlinksInPath().appendingPathComponent("tiny.cozytheme"))
    }

    @Test func aRefusedThemeStopsAndOpensNothing() throws {
        let copy = try ExportCopy(name: "lighthouse")
        let (home, homeFolder) = try checkoutHome()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        var calls: [String] = []
        _ = try? ThemeExport.run(
            folder: copy.url, out: nil, add: true, home: home, apps: copy.url.appendingPathComponent("no-apps"),
            stop: { _, _ in calls.append("stop"); return [] }, open: { _, _ in calls.append("open") })
        #expect(calls.isEmpty)
    }

    /// The caller is spared as a process in `spared`, the tool's ancestry: the tab an export runs in may be an app of the
    /// studio's. Two sleepers stand in for apps, so a regression ends a child, never the test run.
    @Test func stoppingTheStudioEndsItsAppsAndNeverTheCaller() throws {
        // A short root, as an app's folder holds a socket.
        let apps = URL(fileURLWithPath: "/private/tmp/ex-\(UUID().uuidString.prefix(8))", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: apps) }
        var sleepers: [Process] = []
        defer { for sleeper in sleepers where sleeper.isRunning { kill(sleeper.processIdentifier, SIGKILL) } }
        for name in ["studio", "caller"] {
            let sleeper = Process()
            sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
            sleeper.arguments = ["60"]
            try sleeper.run()
            sleepers.append(sleeper)
            try AppCommands.write(
                AppRecord(pid: sleeper.processIdentifier, binary: "/bin/sleep", checkout: "", theme: "", values: [:], digest: "",
                          started: Date()),
                to: try AppFolder(name: name, root: apps))
        }
        let (studio, caller) = (sleepers[0], sleepers[1])

        let stopped = ThemeExport.stopStudio(
            binary: URL(fileURLWithPath: "/bin/sleep"), apps: apps, spared: [getpid(), caller.processIdentifier])
        #expect(stopped == ["studio"])
        let end = Date().addingTimeInterval(5)
        while studio.isRunning, Date() < end { Thread.sleep(forTimeInterval: 0.05) }
        #expect(!studio.isRunning)
        #expect(caller.isRunning)
    }

    /// What `stopStudio` spares by default: this process and the one that started it, the shell of the tab and so on.
    @Test func theCallersAncestryHoldsItselfAndItsParent() {
        let ancestry = ThemeExport.ancestry()
        #expect(ancestry.contains(getpid()) && ancestry.contains(getppid()), "\(ancestry)")
    }

    /// The themes folder named in another case is the same folder on a volume that ignores case, and is refused as it.
    /// (A comparison of paths holds only while links are resolved: realpath gives the folder's own case.)
    @Test func theThemesFolderInAnotherCaseIsRefusedToo() throws {
        let copy = try ExportCopy()
        let (home, homeFolder) = try checkoutHome()
        defer { try? FileManager.default.removeItem(at: homeFolder) }
        let state = copy.url.appendingPathComponent("state", isDirectory: true)
        let themes = ThemeExport.themesFolder(state)
        try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
        let other = state.appendingPathComponent(themes.lastPathComponent.uppercased(), isDirectory: true)
        guard FileManager.default.fileExists(atPath: other.path) else {
            // A volume that tells case apart has no such folder: there is nothing to bypass the guard with.
            print("theThemesFolderInAnotherCaseIsRefusedToo: the temp volume tells case apart, so the case is not tried")
            return
        }
        #expect(throws: StudioError.self) {
            try ThemeExport.run(folder: copy.url, out: other.appendingPathComponent("tiny.cozytheme"), add: false, home: home, state: state)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: themes.path).isEmpty)
    }
}
