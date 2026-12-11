import Foundation
import Testing
@testable import CozyCore

/// The themes folder and a glyph theme: no glyph file is added, with or without the developer's switch, and the
/// refusal says why in the words a newer format gets.
@Suite struct GlyphAddTests {
    static func theme() -> GlyphTheme {
        func still(_ name: String, _ cell: GlyphCell, when: [String] = []) -> GlyphEntry {
            var data = Data()
            cell.append(to: &data)
            return .layer(GlyphLayer(
                name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 1)], cells: data,
                when: when))
        }
        func dot(_ column: Int) -> GlyphCell {
            .put(column: column, row: 0, mark: .dot, size: 63, ink: 1, through: 0, ground: 0)
        }
        return GlyphTheme(
            name: "pond", title: "Pond", author: "test", license: "MIT", version: "1",
            canvas: GlyphCanvas(columns: 8, rows: 8, anchor: .top), rim: [RimStop(elevation: 0, alpha: 0.5)],
            inks: GlyphInks(stops: [.init(elevation: 0, side: .both, colours: [RGB(r: 0, g: 0, b: 0), RGB(r: 9, g: 9, b: 9)])]),
            stack: [still("ground", dot(0)), still("q", dot(1), when: ["asking"]), still("alarm", dot(2), when: ["urgent"])])
    }

    @Test func theThemesFolderRefusesAGlyphFileByName() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-add-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("pond.cozytheme")
        try GlyphFile.write(Self.theme()).write(to: file)
        let folder = ThemeFolder(stateDirectory: root)

        for environment in [[:], ["COZYDEV_DEV": "1"]] {
            let judged = folder.judge(file, bundled: [], environment: environment)
            guard case .failure(let refusal) = judged else {
                Issue.record("a glyph file was taken with \(environment)")
                continue
            }
            #expect(refusal.reason == "needs a newer cozydev")
        }
    }
}
