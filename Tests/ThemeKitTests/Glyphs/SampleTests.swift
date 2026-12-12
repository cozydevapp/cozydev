import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The sample scenes (Samples/), drawn for the tests, the studio and the cost cases rather than for the app: each bakes,
/// fits every cap, and passes its check, its own moments of the question and the urgency included.
@Suite struct SampleTests {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let glade = repo.appendingPathComponent("Samples/glade")

    @Test func theGladeBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.glade)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let fails = try GlyphCheck.run(folder: Self.glade).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }
}
