import Testing
import Foundation
@testable import CozyCore
@testable import SceneEngine

/// Sea Railway as the app loads it: the shipped scene file reads, and the train is drawn in front of the man
/// (the pick at the look after stage 1).
@Suite struct SeaRailwayLoadsTests {
    /// The repository's root, from this file's place in it.
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let seaRailway = root.appendingPathComponent("Themes/sea-railway/sea-railway.scene.json")

    @Test func seaRailwayReadsWithTheTrainInFrontOfHim() throws {
        let scene = try DocScene.load(Self.seaRailway, world: { WorldInputs() })
        let names = scene.doc.layers.map(\.name)
        let man = try #require(names.firstIndex(of: "man"), "no man layer: \(names)")
        let train = try #require(names.firstIndex(of: "train"), "no train layer: \(names)")
        #expect(train > man, "the train is drawn behind him: \(names)")
    }
}
