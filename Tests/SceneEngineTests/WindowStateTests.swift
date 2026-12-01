import Testing
import AppKit
import Metal
import CozyCore
@testable import SceneEngine

/// A content that counts how often it was told the world changed.
private final class WorldCounter: SceneContent {
    let layers = [SceneLayerSpec(name: "only", cadence: .onChange, coarsens: false)]
    var changes = 0
    func prepare(_ renderer: SceneRenderer) throws {}
    func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {}
    func textRim(at date: Date) -> Double { 0 }
    func worldChanged() { changes += 1 }
}

/// What the app's `state` says of its windows, and the caption over them. On the main thread, as AppKit's views and
/// the caption's timer on the main run loop are.
@MainActor @Suite struct WindowStateTests {
    /// An engine over Lighthouse's scene file, as `ReloadTests` makes its engine. It is made off the main thread, which
    /// the shaders and the doc's reading would otherwise hold long enough to keep other suites' main-thread
    /// callbacks waiting.
    nonisolated private func makeEngine() async throws -> SceneEngine {
        let renderer = try SceneRenderer.make()
        let content = try DocScene.load(LighthouseLoadsTests.lighthouse, world: { WorldInputs() })
        return try SceneEngine(renderer: renderer, content: content, system: SystemMotionState())
    }

    @Test func aWindowThatIsNotOnScreenSaysSo() async throws {
        let engine = try await makeEngine()
        let view = engine.makeView()
        view.setFrameSize(NSSize(width: 960, height: 600))
        let states = engine.windowStates()
        #expect(states.count == 1)
        #expect(states[0].number == 1 && states[0].width == 960 && states[0].height == 600)
        #expect(states[0].motion == "hidden" && states[0].scene == nil)
        _ = view
    }

    @Test func theCaptionShowsWithTheScenesSeconds() async throws {
        let engine = try await makeEngine()
        let view = engine.makeView()
        engine.caption = "staged: tea"
        #expect(view.captionText?.hasPrefix("staged: tea · ") == true && view.captionText?.hasSuffix(" s") == true)
        engine.caption = nil
        #expect(view.captionText == nil)
    }

    @Test func aClosedWindowIsNotCounted() async throws {
        let engine = try await makeEngine()
        autoreleasepool { _ = engine.makeView() }            // AppKit may keep the view until the pool drains
        #expect(engine.windowStates().isEmpty)
    }

    /// A window closed while its frames are kept ends the capture and says why, so the next `frames` is not refused
    /// as if one still ran: nothing would tick the capture again once its view is gone.
    @Test func aWindowClosedMidCaptureEndsItsCapture() async throws {
        let engine = try await makeEngine()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("capture-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let capture = FrameCapture(stateFolder: folder)
        let frames = try capture.begin(count: 3, motion: "full", at: Date()).get()
        autoreleasepool {
            let view = engine.makeView()
            view.startCapture(capture, count: 3)
        }
        #expect(!capture.isRunning)
        capture.flush()
        #expect(try String(contentsOf: frames.appendingPathComponent("stopped"), encoding: .utf8).contains("window closed"))
    }

    /// The remote's refresh tells the content the world changed, so a paused scene draws a new place or weather.
    @Test func aRefreshTellsTheContentTheWorldChanged() throws {
        let content = WorldCounter()
        let engine = try SceneEngine(renderer: try SceneRenderer.make(), content: content, system: SystemMotionState())
        engine.refresh()
        #expect(content.changes == 1)
    }
}
