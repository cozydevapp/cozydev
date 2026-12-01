import Testing
import Foundation
import AppKit
@testable import CozyCore
@testable import SceneEngine

/// The menu's switch: a catalogue theme shown in place of the scene in every window, its file read off the main
/// thread, and a file that does not load leaving the scene as it was.
@MainActor @Suite struct ThemeSwitcherTests {
    static func entry(_ id: String) -> ThemeEntry {
        ThemeEntry(
            id: id, title: id, file: LighthouseLoadsTests.root.appendingPathComponent("Themes/\(id)/\(id).scene.json"))
    }

    /// An engine on Lighthouse with two windows, a switcher whose decode runs on a queue the test holds, and what the
    /// switcher said.
    @MainActor final class Rig {
        let engine: SceneEngine
        let views: [SceneView]
        let queue = DispatchQueue(label: "theme-switcher-tests")
        let switcher: ThemeSwitcher
        var shownCalls: [(ThemeEntry, Data)] = []
        var refusedCalls: [(ThemeEntry, String)] = []

        init() throws {
            let lighthouse = try DocScene.load(LighthouseLoadsTests.lighthouse, world: { WorldInputs() })
            let engine = try SceneEngine(renderer: try SceneRenderer.make(), content: lighthouse, system: SystemMotionState())
            self.engine = engine
            views = (0..<2).map { _ in
                let view = engine.makeView()
                view.setFrameSize(NSSize(width: 320, height: 200))
                return view
            }
            switcher = ThemeSwitcher(engine: engine, cover: engine, shown: "lighthouse", queue: queue) { doc in
                DocScene(doc: doc, world: { WorldInputs() })
            }
            switcher.fade = (0, 0)
            switcher.onShown = { [unowned self] in shownCalls.append(($0, $1)) }
            switcher.onRefused = { [unowned self] in refusedCalls.append(($0, $1)) }
        }

        /// The queue's work done, then the main thread's, until no switch runs or ten seconds have passed.
        func drain() {
            let deadline = Date().addingTimeInterval(10)
            repeat {
                queue.sync {}
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            } while switcher.isSwitching && Date() < deadline
        }

        var docName: String? { (engine.content as? DocScene)?.doc.name }
    }

    @Test func aSwitchBetweenTwoThemesLeavesEveryWindowOnTheNewScene() throws {
        let rig = try Rig()
        let lighthouseLayers = rig.engine.content.layers.count
        let deepwood = Self.entry("deepwood")
        rig.switcher.show(deepwood)
        rig.drain()

        #expect(rig.docName == "deepwood")
        // The two scenes differ in layers, so a window left on Lighthouse's would show here.
        #expect(rig.engine.content.layers.count != lighthouseLayers)
        for view in rig.views { #expect(view.layerCount == rig.engine.content.layers.count) }
        #expect(rig.switcher.shown == "deepwood")
        #expect(rig.shownCalls.count == 1)
        #expect(rig.shownCalls.first?.0 == deepwood)
        #expect(rig.shownCalls.first?.1 == (try Data(contentsOf: deepwood.file)))
        #expect(rig.switcher.lastMainStretch != nil)
        #expect(rig.refusedCalls.isEmpty)
    }

    @Test func theFileIsReadOffTheCallersThread() throws {
        let rig = try Rig()
        let lighthouse = rig.engine.content
        rig.queue.suspend()
        rig.switcher.show(Self.entry("deepwood"))
        #expect(rig.switcher.isSwitching)
        #expect(rig.engine.content === lighthouse)
        rig.queue.resume()
        rig.drain()
        #expect(rig.docName == "deepwood")
        #expect(!rig.switcher.isSwitching)
    }

    @Test func aThemeThatDoesNotLoadLeavesTheSceneAndSaysWhy() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("switch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("broken.scene.json")
        try Data("{}".utf8).write(to: file)
        let broken = ThemeEntry(id: "broken", title: "Broken", file: file)

        let rig = try Rig()
        let lighthouse = rig.engine.content
        rig.switcher.show(broken)
        rig.drain()

        #expect(rig.engine.content === lighthouse)
        #expect(rig.switcher.shown == "lighthouse")
        #expect(!rig.switcher.isSwitching)
        #expect(rig.refusedCalls.count == 1)
        #expect(rig.refusedCalls.first?.0 == broken)
        let line = try #require(rig.refusedCalls.first?.1)
        #expect(!line.isEmpty)
        #expect(!line.contains("\n"))
        #expect(rig.shownCalls.isEmpty)
    }

    @Test func pickingWhatIsShownDoesNothing() throws {
        let rig = try Rig()
        let lighthouse = rig.engine.content
        rig.switcher.show(Self.entry("lighthouse"))
        rig.switcher.show(Self.entry("lighthouse"))
        #expect(!rig.switcher.isSwitching)
        rig.drain()
        #expect(rig.engine.content === lighthouse)
        #expect(rig.shownCalls.isEmpty && rig.refusedCalls.isEmpty)
    }

    @Test func twoPicksDuringASwitchEndOnTheLatest() throws {
        let rig = try Rig()
        rig.queue.suspend()
        rig.switcher.show(Self.entry("deepwood"))
        rig.switcher.show(Self.entry("lagoon"))
        rig.switcher.show(Self.entry("sea-railway"))
        rig.queue.resume()
        rig.drain()

        #expect(rig.docName == "sea-railway")
        #expect(rig.switcher.shown == "sea-railway")
        #expect(rig.shownCalls.last?.0.id == "sea-railway")
        #expect(!rig.shownCalls.contains { $0.0.id == "lagoon" })
    }

    @Test func aWindowOpenedDuringASwitchShowsTheNewScene() throws {
        let rig = try Rig()
        rig.queue.suspend()
        rig.switcher.show(Self.entry("deepwood"))
        let third = rig.engine.makeView()
        third.setFrameSize(NSSize(width: 320, height: 200))
        rig.queue.resume()
        rig.drain()

        #expect(rig.docName == "deepwood")
        #expect(third.layerCount == rig.engine.content.layers.count)
    }

    /// A folder holding an own theme's file, a copy of `source`, and its entry.
    private func ownTheme(_ id: String, from source: URL, own: Bool = true) throws -> (entry: ThemeEntry, folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("own-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("\(id).\(ThemeFolder.fileExtension)")
        try FileManager.default.copyItem(at: source, to: file)
        return (ThemeEntry(id: id, title: id, file: file, own: own), folder)
    }

    private func replace(_ file: URL, with source: URL) throws {
        try FileManager.default.removeItem(at: file)
        try FileManager.default.copyItem(at: source, to: file)
    }

    @Test func aReplacedThemeThatIsShownIsReadAgain() throws {
        let (skogen, folder) = try ownTheme("skogen", from: DeepwoodLoadsTests.deepwood)
        defer { try? FileManager.default.removeItem(at: folder) }
        let rig = try Rig()
        rig.switcher.show(skogen)
        rig.drain()
        #expect(rig.docName == "deepwood")
        rig.shownCalls.removeAll()

        try replace(skogen.file, with: SeaRailwayLoadsTests.seaRailway)
        rig.switcher.show(skogen)
        rig.drain()
        #expect(rig.docName == "deepwood")
        #expect(rig.shownCalls.isEmpty)

        rig.switcher.show(skogen, again: true)
        rig.drain()
        #expect(rig.docName == "sea-railway")
        #expect(rig.switcher.shown == "skogen")
        #expect(rig.shownCalls.count == 1)
        #expect(rig.shownCalls.first?.1 == (try Data(contentsOf: SeaRailwayLoadsTests.seaRailway)))
    }

    @Test func aReplacementPickedDuringItsOwnSwitchIsReadAgain() throws {
        let (skogen, folder) = try ownTheme("skogen", from: DeepwoodLoadsTests.deepwood)
        defer { try? FileManager.default.removeItem(at: folder) }
        let rig = try Rig()
        rig.switcher.show(skogen)
        rig.queue.sync {}
        try replace(skogen.file, with: SeaRailwayLoadsTests.seaRailway)
        rig.switcher.show(skogen, again: true)
        rig.drain()
        #expect(rig.docName == "sea-railway")
        #expect(rig.switcher.shown == "skogen")
    }

    @Test func anOwnThemeIsNeverReadThroughALink() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("own-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let link = folder.appendingPathComponent("skogen.\(ThemeFolder.fileExtension)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: DeepwoodLoadsTests.deepwood)

        let rig = try Rig()
        let lighthouse = rig.engine.content
        rig.switcher.show(ThemeEntry(id: "skogen", title: "skogen", file: link, own: true))
        rig.drain()
        #expect(rig.refusedCalls.count == 1)
        #expect(rig.engine.content === lighthouse)

        rig.switcher.show(ThemeEntry(id: "bundled", title: "bundled", file: link, own: false))
        rig.drain()
        #expect(rig.docName == "deepwood")
        #expect(rig.refusedCalls.count == 1)
    }

    @Test func aThemeTakenOutOfTheFolderIsRefusedAndTheSceneStays() throws {
        let (skogen, folder) = try ownTheme("skogen", from: DeepwoodLoadsTests.deepwood)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.removeItem(at: skogen.file)
        let rig = try Rig()
        let lighthouse = rig.engine.content
        rig.switcher.show(skogen)
        rig.drain()
        #expect(rig.engine.content === lighthouse)
        #expect(rig.switcher.shown == "lighthouse")
        #expect(rig.refusedCalls.count == 1)
        #expect(rig.refusedCalls.first?.1.isEmpty == false)
    }

    /// A question asked 20 s before the switch lights the new scene's lantern at once: its 15 s are counted from
    /// the question the signals carry, not from the new scene's first frame. Lagoon, since its man lights the
    /// lantern only when he has reached it or the 15 s are over, where the other themes light it at once. A view
    /// outside a window never draws, so the director is asked here as a frame of the first view would ask it.
    @Test func aQuestionsAgeComesFromTheSignalsNotFromTheSwitch() throws {
        let rig = try Rig()
        let asked = Date().addingTimeInterval(-20)
        rig.engine.adjustSignals = { signals in
            var signals = signals
            signals.waiting = .asking
            signals.waitingSince = asked
            return signals
        }
        rig.switcher.show(Self.entry("lagoon"))
        rig.drain()

        let scene = try #require(rig.engine.content as? DocScene)
        #expect(scene.doc.name == "lagoon")
        let view = rig.views[0]
        let man = try #require(scene.layers.firstIndex { $0.isMan })
        let signals = rig.engine.adjustSignals?(view.signals()) ?? view.signals()
        let frame = SceneFrame(
            width: 320, height: 200, time: rig.engine.now(), date: Date(), still: false, light: false,
            view: view.number, signals: signals)
        _ = scene.revision(layer: man, frame: frame)
        let output = try #require(scene.directorOutput(view: view.number))
        #expect(output.light != .off)
    }
}
