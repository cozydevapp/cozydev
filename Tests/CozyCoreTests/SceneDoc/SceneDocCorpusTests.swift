import Foundation
import Testing
@testable import CozyCore

// JSONTestSuite's test_parsing folder (see THIRD_PARTY_NOTICES.md): valid, invalid and ambiguous JSON.
// No file of it is a scene, so the reader must refuse each one, with a reason, and come back.

private func corpus() throws -> [URL] {
    let folder = Bundle.module.resourceURL!.appendingPathComponent("JSONTestSuite")
    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    return names.filter { $0.hasSuffix(".json") }.sorted().map { folder.appendingPathComponent($0) }
}

@Suite struct SceneDocCorpusTests {
    /// None of the corpus is a scene: the reader refuses every file with at least one error, and comes back.
    @Test(.timeLimit(.minutes(1))) func theReaderRefusesEveryFileOfTheJSONCorpusAndComesBack() throws {
        let files = try corpus()
        try #require(!files.isEmpty)
        for prefix in ["y_", "n_", "i_"] { #expect(files.contains { $0.lastPathComponent.hasPrefix(prefix) }) }
        for file in files {
            let answer = SceneDocReader.read(try Data(contentsOf: file))
            guard case .failure(let refused) = answer else {
                Issue.record("\(file.lastPathComponent) was read as a scene"); continue
            }
            #expect(!refused.errors.isEmpty, "\(file.lastPathComponent) was refused without a reason")
        }
    }
}
