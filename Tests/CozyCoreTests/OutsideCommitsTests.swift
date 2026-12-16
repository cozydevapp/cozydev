import Foundation
import Testing
@testable import CozyCore

@Suite struct OutsideCommitsTests {
    let stockholm: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        return calendar
    }()

    func folder() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("outside-commits-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func at(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    @Test func theDaysCommitsOutsideATabAreKeptAcrossARestart() throws {
        let dir = folder()
        let now = at("2026-12-16T10:00:00+01:00")
        let first = OutsideCommitsStore(directory: dir, saves: true, calendar: stockholm) { now }
        #expect(first.commit())
        #expect(first.commit())
        let again = OutsideCommitsStore(directory: dir, saves: true, calendar: stockholm) { now }
        #expect(again.commits == 2)
        // The man's garden is not touched, and the file holds the day and the count alone.
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("garden.json").path))
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: again.fileURL)) as? [String: Any]
        #expect(object.map { Set($0.keys) } == ["day", "commits"])
    }

    @Test func theCommitsOutsideATabStartOverWhenTheDayTurns() {
        let dir = folder()
        var now = at("2026-12-16T22:00:00+01:00")
        let store = OutsideCommitsStore(directory: dir, saves: true, calendar: stockholm) { now }
        store.commit()
        now = at("2026-12-17T05:59:00+01:00")
        #expect(store.commits == 1)
        now = at("2026-12-17T06:00:00+01:00")
        #expect(store.commits == 0)
        #expect(OutsideCommitsStore(directory: dir, saves: true, calendar: stockholm) { now }.commits == 0)
    }

    @Test func pastAFullGardenACommitOutsideShowsNothingMore() {
        let dir = folder()
        let now = at("2026-12-16T10:00:00+01:00")
        let store = OutsideCommitsStore(directory: dir, saves: true, calendar: stockholm) { now }
        for _ in 0..<GardenState.full { #expect(store.commit()) }
        #expect(!store.commit())
        #expect(store.commits == GardenState.full)
    }
}
