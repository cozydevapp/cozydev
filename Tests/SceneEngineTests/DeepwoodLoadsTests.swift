import Testing
import Foundation
@testable import CozyCore
@testable import SceneEngine

/// Deepwood as the app loads it: the shipped scene file reads, with its sixteen layers in the spec's order, save that the
/// moon stands in front of `back` (checkpoint B: the far trunks' dots are not laid over its disc).
@Suite struct DeepwoodLoadsTests {
    /// The repository's root, from this file's place in it.
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let deepwood = root.appendingPathComponent("Themes/deepwood/deepwood.scene.json")

    @Test func deepwoodReads() throws {
        let scene = try DocScene.load(Self.deepwood, world: { WorldInputs() })
        #expect(scene.doc.name == "deepwood")
        #expect(scene.doc.title == "Deepwood")
        #expect(scene.doc.layers.map(\.name) == [
            "sky", "aurora", "stars", "sun", "clouds", "back", "moon", "beam", "land", "lights", "props", "smoke",
            "man", "front", "weather",
        ])
        let lights = try #require(scene.doc.layers.first { $0.name == "lights" })
        guard case .lights(let params)? = lights.params else {
            Issue.record("the lights layer has no lights params")
            return
        }
        #expect(params.lights.count == 6)
    }
}
