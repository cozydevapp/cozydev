import Testing
import Foundation
import Metal
import CozyCore
@testable import SceneEngine

/// A content whose shaders do not build.
private final class UnpreparedContent: SceneContent {
    struct NoShaders: Error {}
    let layers = [SceneLayerSpec(name: "only", cadence: .everyTicks(1), coarsens: false)]
    func prepare(_ renderer: SceneRenderer) throws { throw NoShaders() }
    func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {}
    func textRim(at date: Date) -> Double { 0 }
}

/// The developer tools' reload: the doc read again through the reader, and shown in place in every window.
@Suite struct ReloadTests {
    @Test func aReloadReadsThroughTheReaderAndAFailureKeepsTheLastScene() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("reload-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("lighthouse.scene.json")
        try FileManager.default.copyItem(at: LighthouseLoadsTests.lighthouse, to: file)

        var lines: [String] = []
        let scene = SceneFile.reload(file, world: { WorldInputs() }) { lines.append($0) }
        #expect(scene?.doc.name == "lighthouse")
        #expect(lines.isEmpty)

        // A doc the reader refuses: no scene, and one line saying the last one stays.
        try Data(#"{"format": 1, "name": "lighthouse"}"#.utf8).write(to: file, options: .atomic)
        #expect(SceneFile.reload(file, world: { WorldInputs() }) { lines.append($0) } == nil)
        #expect(lines.count == 1)
        #expect(lines[0].hasPrefix("cozydev: reload: kept the last scene: \(file.path): "))
        #expect(!lines[0].contains("\n"))
    }

    /// The reload reads the doc once, with the reader's cap, as a launch does: what is not a regular file (a FIFO,
    /// which would block the read, or `/dev/zero`, which never ends) is refused before it is opened, and the bytes
    /// read are the ones the reader is given.
    @Test func aReloadReadsTheDocOnceWithTheCap() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("capped-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let fifo = folder.appendingPathComponent("fifo.scene.json")
        #expect(mkfifo(fifo.path, 0o600) == 0)
        for url in [fifo, URL(fileURLWithPath: "/dev/zero"), folder] {
            #expect(throws: DocSceneError.self, "\(url.path)") { try DocScene.read(url) }
            var lines: [String] = []
            #expect(SceneFile.reload(url, world: { WorldInputs() }) { lines.append($0) } == nil)
            #expect(lines.count == 1 && lines[0].contains("not a regular file"), "\(lines)")
        }

        // A doc linked from elsewhere is read through its link.
        let link = folder.appendingPathComponent("link.scene.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: LighthouseLoadsTests.lighthouse)
        let bytes = try DocScene.read(link)
        #expect(bytes == (try Data(contentsOf: LighthouseLoadsTests.lighthouse)))
        let scene = SceneFile.reload(bytes, from: link, world: { WorldInputs() }) { _ in }
        #expect(scene?.doc.name == "lighthouse")

        // Bytes past the cap are refused with the cap named, whatever the file holds.
        let big = folder.appendingPathComponent("big.scene.json")
        try Data(count: SceneDocReader.Caps.fileBytes + 1).write(to: big)
        #expect(throws: DocSceneError.self) { try DocScene.read(big) }
    }

    @Test func theEngineShowsANewContentInPlaceOrKeepsItsOwn() throws {
        let renderer = try SceneRenderer.make()
        let first = try DocScene.load(LighthouseLoadsTests.lighthouse, world: { WorldInputs() })
        let engine = try SceneEngine(renderer: renderer, content: first, system: SystemMotionState())
        let view = engine.makeView()
        view.setFrameSize(NSSize(width: 320, height: 200))

        var rims: [Double] = []
        engine.onTextRim = { rims.append($0) }
        let second = try DocScene.load(LighthouseLoadsTests.lighthouse, world: { WorldInputs() })
        try engine.replace(content: second)
        #expect(engine.content === second)
        // The rim is asked again of the new scene.
        #expect(rims.count == 2)

        #expect(throws: UnpreparedContent.NoShaders.self) { try engine.replace(content: UnpreparedContent()) }
        #expect(engine.content === second)
        withExtendedLifetime(view) {}
    }

    @Test func aDocThatDoesNotLoadAtLaunchWaitsInInkForAGoodOne() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("wait-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("lighthouse.scene.json")
        let environment = ["COZYDEV_THEME": file.path]

        // Missing, as before watch's first bake: ink, with the launch's line and one saying it waits.
        var lines: [String] = []
        let waiting = SceneFile.loadOrWait(environment: environment, resources: nil, world: { WorldInputs() }) {
            lines.append($0)
        }
        #expect(waiting is InkContent)
        #expect(lines.count == 2)
        #expect(lines.last == "cozydev: the scene waits for a good doc at \(file.path): plain ink until then")
        let ink = InkContent()
        let frame = SceneFrame(width: 8, height: 8, time: 0, date: Date(), still: false, light: false)
        #expect(ink.layers.count == 1 && ink.drawsNothing(layer: 0, frame: frame))

        // The engine runs on the ink, and the first good doc brings the scene in.
        let renderer = try SceneRenderer.make()
        let engine = try SceneEngine(renderer: renderer, content: waiting, system: SystemMotionState())
        let view = engine.makeView()
        view.setFrameSize(NSSize(width: 320, height: 200))
        try FileManager.default.copyItem(at: LighthouseLoadsTests.lighthouse, to: file)
        let doc = try #require(SceneFile.reload(file, world: { WorldInputs() }) { lines.append($0) })
        try engine.replace(content: doc)
        #expect(engine.content === doc)
        withExtendedLifetime(view) {}

        // A doc that loads is the scene, with no line.
        lines = []
        #expect(SceneFile.loadOrWait(environment: environment, resources: nil, world: { WorldInputs() }) {
            lines.append($0)
        } is DocScene)
        #expect(lines.isEmpty)
    }

    /// On the main thread, whose run loop the engine's rim timer is on.
    @MainActor @Test func theRimFollowsTheScenesDayAMinuteAtATime() throws {
        /// A scene whose rim says which day it was asked at.
        final class DayRim: SceneContent {
            let layers = [SceneLayerSpec(name: "only", cadence: .onChange, coarsens: false)]
            var asked: [Date] = []
            func prepare(_ renderer: SceneRenderer) throws {}
            func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {}
            func textRim(at date: Date) -> Double {
                asked.append(date)
                return 0.5
            }
        }
        let content = DayRim()
        let engine = try SceneEngine(renderer: try SceneRenderer.make(), content: content, system: SystemMotionState())
        // A day running 1800 times as fast as the wall clock, from a winter morning.
        let start = Date(), morning = Date(timeIntervalSince1970: 1_797_143_400)
        engine.sceneDate = { real in morning.addingTimeInterval(real.timeIntervalSince(start) * 1800) }
        engine.onTextRim = { _ in }
        #expect(content.asked.count == 1)
        #expect(abs(content.asked[0].timeIntervalSince(morning)) < 60)
        // Within a second and a half of the wall clock, the scene's day has moved some 45 minutes: the rim is asked
        // again, at the scene's day.
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        #expect(content.asked.count >= 2)
        #expect((content.asked.last?.timeIntervalSince(morning) ?? 0) > 60)
    }

    @Test func theRemotesKnobsReachTheEngine() throws {
        let renderer = try SceneRenderer.make()
        let engine = try SceneEngine(
            renderer: renderer, content: try DocScene.load(LighthouseLoadsTests.lighthouse, world: { WorldInputs() }),
            system: SystemMotionState())
        #expect(engine.level == .full)
        engine.forcedLevel = .coarse
        #expect(engine.level == .coarse)
        #expect(engine.guardLevel == .full)
        engine.forcedLevel = nil
        #expect(engine.level == .full)
    }
}
