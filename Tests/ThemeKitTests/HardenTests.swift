import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The driver: a seeded mutator makes hostile variants of a scene file, and the trial runs each through the reader
/// and, when it is taken, through the engine.
@Suite struct HardenTests {
    /// How many cases of tiny, and then of Sea Railway, the short run tries: about 3.5 s of the debug build on
    /// the owner's Mac (2026-11-24), under the six the suite gives the run.
    static let tinyCases = 100
    static let shippedCases = 16
    /// Sea Railway's committed scene file, the smallest of the shipped five.
    static let seaRailway = repo.appendingPathComponent("Themes/sea-railway/sea-railway.scene.json")
    /// The cases a long run kept, which the suite replays.
    static var hostileFolder: URL {
        get throws { try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/hostile") }
    }

    let tiny: BakedTiny
    let base: Data

    init() throws {
        tiny = try BakedTiny.shared.get()
        base = try Data(contentsOf: tiny.file)
    }

    func isJSONObject(_ data: Data) -> Bool {
        (try? JSONSerialization.jsonObject(with: data)) is [String: Any]
    }

    /// A case is made again from its seed and index, by a mutator made afresh: that is how a case that fells a child
    /// is kept.
    @Test func aCaseIsMadeAgainFromItsSeedAndIndex() throws {
        for index in 0..<30 {
            #expect(
                try SceneMutator(base: base).make(seed: 7, index: index).data
                    == SceneMutator(base: base).make(seed: 7, index: index).data)
        }
        #expect(
            try SceneMutator(base: base).make(seed: 7, index: 1).data
                != SceneMutator(base: base).make(seed: 8, index: 1).data)
    }

    /// The driver makes both kinds: fine cases stay JSON objects and some change more than one thing, and among the
    /// coarse ones some are JSON still and some are not.
    @Test func theDriverMakesBothKinds() throws {
        let mutator = try SceneMutator(base: base)
        let cases = (0..<90).map { mutator.make(seed: 3, index: $0) }
        let fine = cases.filter { $0.kind == .fine }, coarse = cases.filter { $0.kind == .coarse }
        #expect(fine.count >= 9 && coarse.count >= 9)
        #expect(fine.allSatisfy { isJSONObject($0.data) && (1...3).contains($0.changes) })
        #expect(fine.contains { $0.changes > 1 })
        #expect(coarse.contains { isJSONObject($0.data) } && coarse.contains { !isJSONObject($0.data) })
    }

    /// A mutated scene is refused or drawn: the short run comes to its end, and has both among its cases, of tiny
    /// and of the smallest shipped scene.
    @Test(.timeLimit(.minutes(1))) func aMutatedSceneIsRefusedOrDrawn() throws {
        for (file, count) in [(tiny.file, Self.tinyCases), (Self.seaRailway, Self.shippedCases)] {
            let mutator = try SceneMutator(base: Data(contentsOf: file))
            let outcomes = try (0..<count).map { try SceneTrial.run(mutator.make(seed: 20261124, index: $0).data) }
            let undrawn = outcomes.indices.filter { outcomes[$0].accepted && !outcomes[$0].drawn }
            #expect(
                outcomes.allSatisfy { !$0.accepted || $0.drawn },
                "\(file.lastPathComponent): cases \(undrawn) are taken and not drawn")
            #expect(outcomes.contains { $0.drawn } && outcomes.contains { !$0.accepted }, "\(file.lastPathComponent)")
        }
    }

    /// Every case the long run kept is refused or drawn now.
    @Test(.timeLimit(.minutes(1))) func everyKeptCaseIsRefusedOrDrawn() throws {
        let cases = try KeptCases.load(Self.hostileFolder)
        try #require(!cases.isEmpty)
        for kept in cases {
            let outcome = try SceneTrial.run(kept.data)
            #expect(!outcome.accepted || outcome.drawn, "\(kept.name)")
        }
    }

    /// A kept case that cannot be unpacked is an error that names it, not a case passed over.
    @Test func aKeptCaseThatCannotBeUnpackedIsAnError() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("hostile-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("not a packed scene".utf8).write(to: folder.appendingPathComponent("x.scene.json.lzfse"))
        #expect { try KeptCases.load(folder) } throws: { "\($0)".contains("x.scene.json.lzfse") }
    }

    /// The fullest file is one the reader takes, at the file's cap, and says which cap stopped its growth.
    @Test func theFullestFileIsTakenAndSaysWhatStoppedIt() throws {
        let tinyDoc = try SceneDocReader.read(base).get()
        let full = try SceneMutator(base: base).fullest()
        #expect(full.data.count == SceneDocReader.Caps.fileBytes)
        let doc = try SceneDocReader.read(full.data).get()
        let stopped = try #require(CapUses.of(doc, fileBytes: full.data.count).first { $0.name == full.stoppedAt })
        #expect(stopped.used > stopped.cap / 2)
        #expect(doc.sprites.count > tinyDoc.sprites.count && doc.plates.count > tinyDoc.plates.count)
    }
}

