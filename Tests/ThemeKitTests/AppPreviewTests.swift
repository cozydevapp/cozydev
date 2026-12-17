import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// `cozydev-theme app preview`: the stored preview is written into the state folder the command is given, never the
/// user's own then, and a file that is no glyph theme is refused by name.
@Suite struct AppPreviewTests {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// A fresh folder with the tiny glyph theme baked into it.
    private func bench() throws -> (root: URL, baked: URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("app-preview-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/glyphs/tiny")
        let baked = root.appendingPathComponent("tiny.scene.bin")
        try GlyphFile.write(try GlyphBake.theme(folder: fixture)).write(to: baked)
        return (root, baked)
    }

    /// What lies at the preview's name in the user's own state folder: its bytes, or nil when nothing is there.
    private func usersOwn() -> Data? {
        let folder = SessionPolicy.directory(
            environment: ProcessInfo.processInfo.environment, home: FileManager.default.homeDirectoryForCurrentUser)
        return try? Data(contentsOf: folder.appendingPathComponent(PreviewMode.fileName))
    }

    @Test func thePreviewCommandWritesIntoTheStateFolderItIsGiven() throws {
        let (root, baked) = try bench()
        defer { try? FileManager.default.removeItem(at: root) }
        let state = root.appendingPathComponent("state", isDirectory: true)
        let before = usersOwn()

        _ = try AppCommands.preview(baked, state: state)
        #expect(PreviewMode.file(directory: state) != nil)
        #expect(usersOwn() == before)

        _ = try AppCommands.preview(nil, state: state)
        #expect(PreviewMode.file(directory: state) == nil)
        #expect(usersOwn() == before)
    }

    @Test func thePreviewCommandSaysWhatItRefuses() throws {
        let (root, _) = try bench()
        defer { try? FileManager.default.removeItem(at: root) }
        let doc = Self.repo.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")
        let state = root.appendingPathComponent("state", isDirectory: true)

        let said = #expect(throws: (any Error).self) { try AppCommands.preview(doc, state: state) }
        let text = said.map { "\($0)" } ?? ""
        #expect(text.contains(doc.path))
        #expect(text.contains("is not a glyph theme"))
        #expect(PreviewMode.file(directory: state) == nil)
    }
}
