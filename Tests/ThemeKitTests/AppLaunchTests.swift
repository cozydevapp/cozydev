import CozyCore
import Darwin
import Foundation
import Testing
@testable import ThemeKit

@Suite struct AppLaunchTests {
    private func tempDir() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("app-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A root that does not exist yet, under a folder of its own.
    private func tempRoot() throws -> URL { try tempDir().appendingPathComponent("root", isDirectory: true) }

    @Test func eachNamedAppsSocketFitsUnderTheRealRoot() throws {
        let longest = String(repeating: "a", count: 16)
        #expect(AppFolder.socketPath(name: longest, root: AppFolder.root).utf8.count <= 103)
        for bad in ["", "a/b", "..", "Main", String(repeating: "a", count: 17)] {
            #expect(throws: (any Error).self) { try AppFolder(name: bad, root: tempRoot()) }
        }
    }

    @Test func aFolderThatIsNotTheUsersOwnIsRefused() throws {
        // The target is the user's own and mode 700, so only the refusal of a link can stop the root.
        let target = try tempDir()
        chmod(target.path, 0o700)
        let link = try tempDir().appendingPathComponent("root")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        #expect(throws: (any Error).self) { try AppFolder(name: "main", root: link) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
        let open = try tempDir()
        chmod(open.path, 0o755)
        let error = #expect(throws: (any Error).self) { try AppFolder(name: "main", root: open) }
        #expect("\(error!)".contains(open.lastPathComponent))
    }

    @Test func aFolderIsMadeForTheUserAloneAndKnownAgain() throws {
        let root = try tempRoot()
        let first = try AppFolder(name: "main", root: root)
        var info = stat()
        #expect(lstat(first.url.path, &info) == 0 && info.st_mode & 0o777 == 0o700)
        #expect(try AppFolder(name: "main", root: root) == first)
    }

    @Test func aStaleRecordNeverSignalsAnotherProgram() throws {
        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeper.arguments = ["30"]
        try sleeper.run()
        defer { sleeper.terminate() }
        let folder = try AppFolder(name: "stale", root: tempRoot())
        let record = AppRecord(
            pid: sleeper.processIdentifier, binary: "/x/cozydev.app/Contents/MacOS/cozydev", checkout: "/x", theme: "t",
            values: [:], digest: "", started: Date())
        try JSONEncoder().encode(record).write(to: folder.record)
        #expect(!AppLaunch.isRunning(record))
        let out = try AppCommands.stop(name: "stale", root: folder.url.deletingLastPathComponent())
        #expect(out.text.contains("was not running") && sleeper.isRunning)
    }

    @Test func theAppIsStartedWithOnlyTheToolsOwnSwitches() throws {
        let env = AppLaunch.environment(
            base: ["PATH": "/bin", "COZYDEV_SCENE_DATE": "x", "COZYDEV_SHOT": "y"],
            set: ["COZYDEV_DEV": "1", "COZYDEV_STATE_DIR": "/s"])
        #expect(env == ["PATH": "/bin", "COZYDEV_DEV": "1", "COZYDEV_STATE_DIR": "/s"])
    }

    /// `app start --bundled` starts the app on the bundle's own themes: no doc is named, so the theme menu stays on,
    /// and the dip becomes a cut only when asked, since the caller's own COZYDEV_ variables never reach the app.
    @Test func aStartOnTheBundlesOwnThemesNamesNoDoc() throws {
        let base = ["PATH": "/bin", "COZYDEV_THEME": "/elsewhere.scene.json", "COZYDEV_THEME_FADE": "0"]
        let bundled = AppCommands.environment(state: "/s", scene: nil, cut: false, base: base)
        #expect(bundled["COZYDEV_THEME"] == nil)
        #expect(bundled["COZYDEV_DEV"] == "1" && bundled["COZYDEV_STATE_DIR"] == "/s" && bundled["COZYDEV_WORLD"] == "offline")
        #expect(bundled["COZYDEV_THEME_FADE"] == nil)
        #expect(bundled["PATH"] == "/bin")
        let cut = AppCommands.environment(state: "/s", scene: nil, cut: true, base: base)
        #expect(cut["COZYDEV_THEME_FADE"] == "0" && cut["COZYDEV_THEME"] == nil)
        let folder = AppCommands.environment(state: "/s", scene: "/s/scene.json", cut: false, base: base)
        #expect(folder["COZYDEV_THEME"] == "/s/scene.json")
    }

    /// `app start --satellites` gives the app the studio's three satellites, which the caller's own environment never
    /// does, as every COZYDEV_ variable of the caller's is stripped.
    @Test func theSatellitesReachTheAppThroughStart() throws {
        let base = ["PATH": "/bin", "COZYDEV_SCENE_SATELLITES": "1"]
        let with = AppCommands.environment(state: "/s", scene: "/s/theme.scene.bin", cut: false, satellites: true, base: base)
        #expect(with["COZYDEV_SCENE_SATELLITES"] == "1")
        let without = AppCommands.environment(state: "/s", scene: "/s/theme.scene.bin", cut: false, base: base)
        #expect(without["COZYDEV_SCENE_SATELLITES"] == nil)
    }

    /// The pinned day, lapse and satellites an app was started with are kept in its record, so what it shows can be
    /// read back after the start, and the start's line says them; a record from before they were kept reads as none.
    @Test func aStartKeepsItsPinnedClockInTheRecord() throws {
        let folder = try AppFolder(name: "fp5", root: tempRoot())
        let record = AppRecord(
            pid: 1, binary: "/b", checkout: "/c", theme: "globe", values: [:], digest: "d", started: Date(),
            at: "2026-12-21T13:00", lapse: 4320, satellites: true)
        try AppCommands.write(record, to: folder)
        let read = try #require(AppCommands.read(folder))
        #expect(read.at == "2026-12-21T13:00" && read.lapse == 4320 && read.satellites == true, "\(read)")
        let line = AppCommands.clockLine(name: "fp5", record: read) ?? ""
        #expect(line.contains("2026-12-21T13:00") && line.contains("4320") && line.contains("satellites"), "\(line)")

        let old = #"{"pid": 1, "binary": "/b", "checkout": "/c", "theme": "globe", "values": {}, "digest": "d", "started": "2026-12-01T00:00:00Z"}"#
        try Data(old.utf8).write(to: folder.record)
        let oldRead = try #require(AppCommands.read(folder))
        #expect(oldRead.at == nil && oldRead.lapse == nil && oldRead.satellites == nil)
        #expect(AppCommands.clockLine(name: "fp5", record: oldRead) == nil)
    }

    /// Every theme the bundle ships is copied in by scripts/bundle.sh, so a newer list or a newer scene file on it
    /// means the bundle shows an old theme; a theme that is not on the list does not count.
    @Test func aBundleIsStaleWhenAnyBundledThemeIsNewer() throws {
        let checkout = try tempDir()
        let manager = FileManager.default
        let binary = AppLaunch.binary(in: checkout)
        let list = checkout.appendingPathComponent("Themes/bundled.json")
        let deepwood = checkout.appendingPathComponent("Themes/deepwood/deepwood.scene.json")
        let lighthouse = checkout.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")
        let other = checkout.appendingPathComponent("Themes/other/other.scene.json")
        for file in [binary, list, deepwood, lighthouse, other] {
            try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: file)
        }
        try Data(#"{"themes": [{"id": "lighthouse", "title": "Lighthouse"}, {"id": "deepwood", "title": "Deepwood"}]}"#.utf8).write(to: list)
        let now = Date()
        let built = now.addingTimeInterval(3600)
        let later = built.addingTimeInterval(60)
        for file in [list, deepwood, lighthouse, other] {
            try manager.setAttributes([.modificationDate: now], ofItemAtPath: file.path)
        }
        try manager.setAttributes([.modificationDate: built], ofItemAtPath: binary.path)
        #expect(!AppLaunch.isStale(checkout: checkout))
        try manager.setAttributes([.modificationDate: later], ofItemAtPath: other.path)
        #expect(!AppLaunch.isStale(checkout: checkout))
        try manager.setAttributes([.modificationDate: later], ofItemAtPath: deepwood.path)
        #expect(AppLaunch.isStale(checkout: checkout))
        try manager.setAttributes([.modificationDate: now], ofItemAtPath: deepwood.path)
        try manager.setAttributes([.modificationDate: later], ofItemAtPath: list.path)
        #expect(AppLaunch.isStale(checkout: checkout))
    }

    /// The bundle script copies a shared theme's scene file but not its sources, so the rows say which they are.
    @Test func theRowsSayWhichThemesAreShared() throws {
        let list = try tempDir().appendingPathComponent("bundled.json")
        try Data(#"""
            {"themes": [{"id": "lighthouse", "title": "Lighthouse"}, {"id": "../x", "title": "X", "community": true, "author": "B"},
                        {"id": "sjoboden", "title": "Sjöboden", "community": true, "author": "Anna"}]}
            """#.utf8).write(to: list)
        let rows = AppLaunch.shippedRows(list)
        #expect(rows.map(\.id) == ["lighthouse", "sjoboden"])
        #expect(rows.map(\.community) == [false, true])
    }

    /// A record written before `bundled` existed is still read, as an app started on a folder.
    @Test func aRecordFromBeforeBundledStillReads() throws {
        let old = #"{"binary":"/b","checkout":"/c","digest":"d","pid":7,"started":"2026-11-20T10:00:00Z","theme":"lighthouse","values":{}}"#
        let record = try JSONDecoder().decode(AppRecord.self, from: Data(old.utf8))
        #expect(record.bundled == nil && record.theme == "lighthouse")
        var bundled = record
        bundled.bundled = true
        #expect(try JSONDecoder().decode(AppRecord.self, from: JSONEncoder().encode(bundled)).bundled == true)
    }

    @Test func onlyAChangeToTheAppsOwnSourcesMakesTheBundleStale() throws {
        let checkout = try tempDir()
        let manager = FileManager.default
        let binary = AppLaunch.binary(in: checkout)
        let engine = checkout.appendingPathComponent("Sources/SceneEngine/a.swift")
        let kit = checkout.appendingPathComponent("Sources/ThemeKit/b.swift")
        for file in [binary, engine, kit] {
            try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: file)
        }
        let hour = Date().addingTimeInterval(3600)
        try manager.setAttributes([.modificationDate: hour], ofItemAtPath: binary.path)
        #expect(!AppLaunch.isStale(checkout: checkout))
        try manager.setAttributes([.modificationDate: hour.addingTimeInterval(60)], ofItemAtPath: kit.path)
        #expect(!AppLaunch.isStale(checkout: checkout))
        try manager.setAttributes([.modificationDate: hour.addingTimeInterval(60)], ofItemAtPath: engine.path)
        #expect(AppLaunch.isStale(checkout: checkout))
    }

    /// Every bake of Lighthouse writes its scene file again, byte for byte the same: that is no reason to build the bundle
    /// again and stop a running app (found in the branch's review).
    @Test func lighthouseBakedAgainTheSameDoesNotMakeTheBundleStale() throws {
        let checkout = try tempDir()
        let manager = FileManager.default
        let binary = AppLaunch.binary(in: checkout)
        let lighthouse = checkout.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")
        let bundled = checkout.appendingPathComponent("build/cozydev.app/Contents/Resources/themes/lighthouse.scene.json")
        let list = checkout.appendingPathComponent("Themes/bundled.json")
        for file in [binary, lighthouse, bundled, list] {
            try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: file)
        }
        try Data(#"{"themes": [{"id": "lighthouse", "title": "Lighthouse"}]}"#.utf8).write(to: list)
        let hour = Date().addingTimeInterval(3600)
        try manager.setAttributes([.modificationDate: hour], ofItemAtPath: binary.path)
        try manager.setAttributes([.modificationDate: hour.addingTimeInterval(60)], ofItemAtPath: lighthouse.path)
        #expect(!AppLaunch.isStale(checkout: checkout))
        try Data("{\"x\":1}".utf8).write(to: lighthouse)
        try manager.setAttributes([.modificationDate: hour.addingTimeInterval(60)], ofItemAtPath: lighthouse.path)
        #expect(AppLaunch.isStale(checkout: checkout))
    }

    @Test func theTabsProgramIsQuotedSoNoWordIsRead() throws {
        #expect(AppLaunch.shellLine(["/bin/echo", "it's $HOME"]) == #"'/bin/echo' 'it'\''s $HOME'"#)
    }

    /// `app start` on a running app says at once that the app refused the new bake, rather than waiting out its
    /// seconds; a refusal of another bake (an earlier one, read before the app's file watch fired) is waited through.
    @Test func aBakeTheAppRefusesIsSaidAtOnce() throws {
        func state(refused digest: String) -> AppState {
            var app = AppState(seconds: 0, day: Date(), level: "1pt", guards: "1pt", caption: nil, doc: "bundled", reloads: 0,
                               windows: [], digest: "old")
            app.refused = AppState.Refusal(digest: digest, why: "the layer sky has no kind")
            return app
        }
        let began = Date()
        do {
            try AppLaunch.waitForDigest("new", seconds: 10) { state(refused: "new") }
            Issue.record("a refused bake was waited for")
        } catch {
            #expect("\(error)".contains("the layer sky has no kind"), "\(error)")
        }
        #expect(Date().timeIntervalSince(began) < 2)

        let waited = Date()
        do {
            try AppLaunch.waitForDigest("new", seconds: 0.6) { state(refused: "earlier") }
            Issue.record("an app that shows the old scene was taken for the new")
        } catch {
            #expect(!"\(error)".contains("the layer sky has no kind"), "\(error)")
        }
        #expect(Date().timeIntervalSince(waited) >= 0.6)
    }

    /// A start that leaves out the day, lapse and satellites after one that gave them launches the app anew: the app
    /// reads them only at launch, so a reload would keep it pinned with nothing said (Neon, 2026-12-21). A start
    /// after a plain one, giving none, reloads as before.
    @Test func aPlainStartAfterAPinnedOneRestartsTheApp() {
        let plain = AppRecord(pid: 0, binary: "/b", checkout: "/c", theme: "t", values: [:], digest: "", started: Date())
        var pinned = plain
        pinned.at = "2026-10-24T13:00"
        var satellited = plain
        satellited.satellites = true
        #expect(AppCommands.clocked(previous: pinned, at: nil, lapse: nil, satellites: false))
        #expect(AppCommands.clocked(previous: satellited, at: nil, lapse: nil, satellites: false))
        #expect(!AppCommands.clocked(previous: plain, at: nil, lapse: nil, satellites: false))
        #expect(!AppCommands.clocked(previous: nil, at: nil, lapse: nil, satellites: false))
    }
}
