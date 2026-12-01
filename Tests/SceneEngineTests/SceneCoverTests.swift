import Testing
import Foundation
import AppKit
import QuartzCore
@testable import CozyCore
@testable import SceneEngine

/// The dip to ink a theme switch makes: a layer of ink over the scene in every window while the content changes,
/// which is in no layer tree at rest and never waits on a window that does not draw.
///
/// No view here is in a window, and a view outside one never draws: the fade itself and the wait for a frame are
/// seen in the app, not here.
@MainActor @Suite struct SceneCoverTests {
    /// An engine on Lighthouse, whose man gives the views a figure overlay.
    static func engine() throws -> SceneEngine {
        let lighthouse = try DocScene.load(LighthouseLoadsTests.lighthouse, world: { WorldInputs() })
        return try SceneEngine(renderer: try SceneRenderer.make(), content: lighthouse, system: SystemMotionState())
    }

    static func view(_ engine: SceneEngine) -> SceneView {
        let view = engine.makeView()
        view.setFrameSize(NSSize(width: 320, height: 200))
        return view
    }

    @Test func theInkLiesOverTheManAndTheFireflies() throws {
        let engine = try Self.engine()
        let view = Self.view(engine)
        engine.hud = true
        engine.cover(over: 0) {}
        let host = try #require(view.layer)
        let sublayers = try #require(host.sublayers)
        let cover = try #require(view.coverLayer)
        let index = { (layer: CALayer) throws -> Int in try #require(sublayers.firstIndex { $0 === layer }) }
        let coverAt = try index(cover)
        #expect(try index(view.metalLayer) < coverAt)
        #expect(!view.figureOverlays.isEmpty)
        for overlay in view.figureOverlays { #expect(try index(overlay.layer) < coverAt) }
        #expect(try index(view.fireflies.layer) < coverAt)
        #expect(try index(view.fireflies.faintLayer) < coverAt)
        // The developer view stands over the ink, so it reads the switch as it reads any frame.
        #expect(try index(try #require(view.hudLayer)) > coverAt)
    }

    @Test func aCoveredSceneShowsInkAndAnUncoveredOneHasNoCover() throws {
        let engine = try Self.engine()
        let views = [Self.view(engine), Self.view(engine)]
        let ink = SceneRenderer.ink
        let inkColour = CGColor(srgbRed: ink.red, green: ink.green, blue: ink.blue, alpha: 1)
        engine.cover(over: 0) {}
        for view in views {
            let cover = try #require(view.coverLayer)
            #expect(cover.opacity == 1)
            #expect(cover.backgroundColor == inkColour)
        }
        engine.uncover(over: 0) {}
        for view in views {
            #expect(view.coverLayer == nil)
            // Nothing of the cover is left for a frame at rest to compose.
            let host = try #require(view.layer)
            let known = [view.metalLayer, view.fireflies.layer, view.fireflies.faintLayer]
                + view.figureOverlays.map(\.layer)
            #expect(host.sublayers?.allSatisfy { layer in known.contains { $0 === layer } } == true)
        }
    }

    @Test func aHiddenWindowNeverHoldsTheUncovering() throws {
        let engine = try Self.engine()
        _ = [Self.view(engine), Self.view(engine)]
        var covered = false, uncovered = false
        engine.cover(over: 0.2) { covered = true }
        RunLoop.main.run(until: Date())
        #expect(covered)
        engine.uncover(over: 0.3) { uncovered = true }
        RunLoop.main.run(until: Date())
        #expect(uncovered)
    }

    @Test func theCoverFollowsTheWindowsSize() throws {
        let engine = try Self.engine()
        let view = Self.view(engine)
        engine.cover(over: 0) {}
        view.setFrameSize(NSSize(width: 640, height: 400))
        let cover = try #require(view.coverLayer)
        let host = try #require(view.layer)
        #expect(cover.frame == host.bounds)
        #expect(host.bounds.size == CGSize(width: 640, height: 400))
    }

    @Test func aNewWindowDuringACoverIsCoveredToo() throws {
        let engine = try Self.engine()
        _ = Self.view(engine)
        engine.cover(over: 0) {}
        let late = Self.view(engine)
        let cover = try #require(late.coverLayer)
        #expect(cover.opacity == 1)
        engine.uncover(over: 0) {}
        #expect(late.coverLayer == nil)
    }
}
