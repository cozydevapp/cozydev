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

    /// A view in a window of its own, on an engine whose motion state reads fresh defaults (the saver) and nobody
    /// away, so what a test sees does not depend on the Mac's own settings or how long it has been left alone. The
    /// window is made at once and never ordered in.
    @MainActor final class WindowedView {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-windowstate-\(UUID().uuidString)")
        let engine: SceneEngine
        let view: SceneView
        let window: NSWindow

        init(_ engine: (SystemMotionState) async throws -> SceneEngine) async throws {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let defaults = try #require(UserDefaults(suiteName: directory.appendingPathComponent("settings").path))
            self.engine = try await engine(SystemMotionState(defaults: defaults, idleSeconds: { 0 }))
            view = self.engine.makeView()
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 600), styleMask: [.titled],
                              backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
        }

        /// The view leaves its window while the engine is still there: in a window its display link holds it, and
        /// a view left with a freed engine would stop the process at its next frame.
        deinit {
            MainActor.assumeIsolated { window.contentView = nil }
            try? FileManager.default.removeItem(at: directory)
        }
    }

    nonisolated private func makeEngine(system: SystemMotionState) async throws -> SceneEngine {
        let renderer = try SceneRenderer.make()
        let content = try DocScene.load(LighthouseLoadsTests.lighthouse, world: { WorldInputs() })
        return try SceneEngine(renderer: renderer, content: content, system: system)
    }

    /// Seen and behind another app under the saver, a terminal's scene stands still where a surface's moves as
    /// `full` lets it (lighter on battery).
    @Test func aSurfacesViewMovesBehindAnotherAppWhereATerminalsStandsStill() async throws {
        let rig = try await WindowedView { try await makeEngine(system: $0) }
        let view = rig.view
        view.isWindowVisible = true
        view.isWindowInFront = false
        var inputs = rig.engine.system.inputs
        inputs.windowVisible = true
        inputs.windowInFront = false
        #expect(view.windowState().motion == SceneView.name(MotionPolicy.decide(inputs)))
        view.isOutside = true
        inputs.outside = true
        #expect(view.windowState().motion == SceneView.name(MotionPolicy.decide(inputs)))
    }

    /// The remote's `state` says what carries each view and its window's number, so a picture of a surface's window
    /// alone can be taken by it.
    @Test func aViewSaysItsKindAndItsWindowsNumber() async throws {
        let rig = try await WindowedView { try await makeEngine(system: $0) }
        let view = rig.view
        view.kind = .window
        let state = view.windowState()
        #expect(state.kind == "window")
        #expect(state.window == rig.window.windowNumber)
        let loose = rig.engine.makeView()
        #expect(loose.windowState().kind == "terminal")
        #expect(loose.windowState().window == nil)
    }

    /// The remote's `frames <n> <view>` and a staging's `--window <kind>` find a view by its kind as well as its
    /// number, and say so when the app has no view of that kind rather than keeping another's frames.
    @Test func theEngineGivesTheViewOfAKindAndSaysWhenThereIsNone() async throws {
        let rig = try await WindowedView { try await makeEngine(system: $0) }
        let engine = rig.engine, first = rig.view
        let second = engine.makeView()
        second.kind = .panel
        rig.engine.allowCapture(stateFolder: rig.directory)
        #expect(engine.view(.kind(.panel))?.number == second.number)
        #expect(engine.view(.number(first.number))?.number == first.number)
        #expect(engine.view(nil)?.number == first.number)
        #expect(engine.view(.kind(.background)) == nil)
        #expect(engine.capture(frames: 4, view: .kind(.background)).hasPrefix("error: there is no background"))
    }

    /// The world feed fetches while any scene can be seen: the engine says when the first view is seen and when the
    /// last is hidden.
    @Test func theEngineSaysWhenItsLastSeenSceneIsHiddenAndWhenOneIsSeenAgain() async throws {
        let rig = try await WindowedView { try await makeEngine(system: $0) }
        let engine = rig.engine, view = rig.view
        var told = 0
        engine.onSeenChange = { told += 1 }
        view.isWindowVisible = true
        #expect(engine.anySceneSeen)
        #expect(told == 1)
        view.isWindowVisible = false
        #expect(!engine.anySceneSeen)
        #expect(told == 2)
    }

    /// A state written by a build from before the surfaces still reads, with no kind and no window number.
    @Test func aStateFromABuildThatSaysNoKindStillReads() throws {
        let old = #"{"number":1,"width":960,"height":600,"motion":"still"}"#
        let state = try JSONDecoder().decode(AppState.WindowState.self, from: Data(old.utf8))
        #expect(state.kind == nil)
        #expect(state.window == nil)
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
