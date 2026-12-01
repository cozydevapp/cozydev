import Testing
import Foundation
@testable import CozyCore
@testable import SceneEngine

/// Mountain Hut as the app loads it: the shipped scene file reads, with its sixteen layers in the spec's order (the
/// vision's `behind` gone, and a `front` in front of him in its stead), and everything that falls in it is snow.
@Suite struct MountainHutLoadsTests {
    /// The repository's root, from this file's place in it.
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let mountainHut = root.appendingPathComponent("Themes/mountain-hut/mountain-hut.scene.json")

    @Test func mountainHutReads() throws {
        let scene = try DocScene.load(Self.mountainHut, world: { WorldInputs() })
        #expect(scene.doc.name == "mountain-hut")
        #expect(scene.doc.title == "Mountain Hut")
        #expect(scene.doc.layers.map(\.name) == [
            "sky", "aurora", "stars", "sun", "clouds", "moon", "back", "beam", "land", "lights", "smoke", "life",
            "man", "front", "weather",
        ])
        let weather = try #require(scene.doc.layers.first { $0.name == "weather" })
        guard case .weather(let params)? = weather.params else {
            Issue.record("the weather layer has no weather params")
            return
        }
        #expect(params.falls == .snow)
    }
}
