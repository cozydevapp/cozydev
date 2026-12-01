import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// What may not be merged in a shipped theme. A theme task's implementer runs that theme's group and not this one, so
/// a moment marked as waiting during a task is caught here, before the branch is merged.
@Suite struct ShippedThemesTests {
    /// A moment waits only while a task rewrites it: none of the five has one. A shared theme on the list
    /// (`community`) is not one of the five, and their gates do not judge it.
    @Test func noShippedThemeHasAMomentThatWaits() throws {
        let waiting = try Self.waiting(in: repo.appendingPathComponent("Themes"))
        #expect(waiting.isEmpty, "\(waiting)")
    }

    /// The gate above holds the five to it and leaves a shared theme alone, whose moments wait or do not even read.
    @Test func theWaitingGateReadsTheFiveAndNotASharedTheme() throws {
        let themes = FileManager.default.temporaryDirectory.appendingPathComponent("shipped-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: themes) }
        let waits = #"{"moments": [{"name": "later", "at": "2026-10-26T13:00", "pending": "a task rewrites it"}]}"#
        for (id, moments) in [("five", waits), ("shared", waits), ("broken", "{")] {
            try FileManager.default.createDirectory(at: themes.appendingPathComponent(id), withIntermediateDirectories: true)
            try moments.write(to: themes.appendingPathComponent("\(id)/moments.json"), atomically: true, encoding: .utf8)
        }
        let list = #"{"themes": [{"id": "five", "title": "Five"}, "#
            + #"{"id": "shared", "title": "Shared", "community": true, "author": "Anna"}, "#
            + #"{"id": "broken", "title": "Broken", "community": true, "author": "Anna"}]}"#
        try list.write(to: themes.appendingPathComponent(ThemeCatalog.listName), atomically: true, encoding: .utf8)
        #expect(try Self.waiting(in: themes) == ["five: later waits: a task rewrites it"])
    }

    /// Each waiting moment of the list's rows without `community`, as "<id>: <name> waits: <why>".
    static func waiting(in themes: URL) throws -> [String] {
        let five = AppLaunch.shippedRows(themes.appendingPathComponent(ThemeCatalog.listName)).filter { !$0.community }
        try #require(!five.isEmpty)
        return try five.flatMap { row in
            try Moments.load(theme: themes.appendingPathComponent(row.id)).filter { $0.pending != nil }
                .map { "\(row.id): \($0.name) waits: \($0.pending ?? "")" }
        }
    }

    /// No shipped theme flashes past the standard, but for the things named here, which have been looked at.
    @Test func theShippedThemesPassTheFlashGate() throws {
        let known: [String: Set<String>] = [:]   // theme id → the items a known finding names
        for theme in ["lighthouse", "deepwood", "mountain-hut", "sea-railway", "lagoon"] {
            let failing = Set(FlashGate.judged(doc: try Shot.doc(try shipped(theme).file)).filter(\.fails).map(\.item))
            #expect(failing == known[theme, default: []], "\(theme): \(failing.sorted())")
        }
    }
}
