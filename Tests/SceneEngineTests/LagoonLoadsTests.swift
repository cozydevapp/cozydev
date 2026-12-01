import Testing
import Foundation
@testable import CozyCore
@testable import SceneEngine

/// Lagoon as the app loads it: the shipped scene file reads, and its layers stand back to front as the theme's design
/// lays them, with the slow lights in `glow` under the lanterns' own in `lights`, and the lanterns, the hammock and
/// what else lives on the spit in `life`, under him; over him only `front`, the hammock's near edge he lies under, and
/// the weather.
@Suite struct LagoonLoadsTests {
    /// The repository's root, from this file's place in it.
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let lagoon = root.appendingPathComponent("Themes/lagoon/lagoon.scene.json")

    @Test func lagoonReads() throws {
        let scene = try DocScene.load(Self.lagoon, world: { WorldInputs() })
        #expect(scene.doc.name == "lagoon")
        #expect(scene.doc.layers.map(\.name) == [
            "sky", "stars", "sun", "clouds", "moon", "sea", "back", "beam", "land", "sway", "glow", "lights", "life", "man",
            "front", "weather",
        ])
    }
}
