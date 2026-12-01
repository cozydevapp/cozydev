import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

@Suite struct SceneFilesTests {
    @Test func aSceneFileIsDecodedOnceAndAgainWhenItChanges() throws {
        let files = SceneFiles()
        let file = try Self.copyOfMinimal()
        let first = try files.doc(file)
        #expect(try files.doc(file) == first && files.decodes == 1)
        try Self.rename(aPlaceIn: file)
        #expect(try files.doc(file) != first && files.decodes == 2)
    }

    /// A refusal is not kept: the file is read and refused again, with the same errors.
    @Test func aRefusedSceneIsRefusedAgainTheSameWay() throws {
        let files = SceneFiles()
        let file = Self.temp("refused.scene.json")
        try Data("{".utf8).write(to: file)
        let first = #expect(throws: DocSceneError.self) { try files.doc(file) }
        let second = #expect(throws: DocSceneError.self) { try files.doc(file) }
        #expect(first?.errors == second?.errors && files.decodes == 2)
    }

    @Test func anOldSceneIsLetGoWhenManyHaveBeenRead() throws {
        let files = SceneFiles(most: 2)
        func read(_ name: String) throws {
            let file = try Self.copyOfMinimal()
            try Self.rename(aPlaceIn: file, to: name)
            _ = try files.doc(file)
        }
        try read("a")
        try read("b")
        try read("c")
        #expect(files.decodes == 3)
        try read("a")  // a was the oldest, so it was let go
        #expect(files.decodes == 4)
        try read("c")  // c is still kept
        #expect(files.decodes == 4)
    }

    // MARK: Helpers

    /// A fresh file in a temp folder of its own.
    static func temp(_ name: String) -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("scenefiles-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(name)
    }

    /// CozyCoreTests' minimal scene, copied to a temp file.
    static func copyOfMinimal() throws -> URL {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("CozyCoreTests/SceneDoc/Fixtures/minimal.scene.json")
        let file = temp("minimal.scene.json")
        try FileManager.default.copyItem(at: source, to: file)
        return file
    }

    /// Renames the scene's one place, which the reader still takes, so the file has other bytes.
    static func rename(aPlaceIn file: URL, to name: String = "cliffs") throws {
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(text.contains("rocks"))
        let renamed = text.replacingOccurrences(of: "\"rocks\"", with: "\"\(name)\"")
        try Data(renamed.utf8).write(to: file)
    }
}
