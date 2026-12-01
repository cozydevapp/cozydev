import Foundation
import Testing
@testable import CozyCore

private let stockholm: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
    return calendar
}()

/// A moment written with its offset, like `2026-11-11T05:59:59+01:00`.
private func at(_ text: String) -> Date {
    ISO8601DateFormatter().date(from: text)!
}

/// The clock a store is given, moved by the test.
private final class TestClock {
    var now: Date
    init(_ text: String) { now = at(text) }
}

@Test func theDayTurnsAtSix() {
    func name(_ text: String) -> String { GardenDay.name(at: at(text), calendar: stockholm) }
    #expect(name("2026-11-11T05:59:59+01:00") == "2026-11-10")
    #expect(name("2026-11-11T06:00:00+01:00") == "2026-11-11")
    #expect(name("2026-11-11T23:59:59+01:00") == "2026-11-11")
    #expect(name("2026-11-12T00:00:00+01:00") == "2026-11-11")
    // The first morning of a month and of a year belongs to the day before.
    #expect(name("2027-01-01T03:00:00+01:00") == "2026-12-31")
    // The night the clocks go back, 25 October 2026: 02:30 comes twice and 05:59:59 is seven hours after midnight.
    #expect(name("2026-10-25T02:30:00+02:00") == "2026-10-24")
    #expect(name("2026-10-25T02:30:00+01:00") == "2026-10-24")
    #expect(name("2026-10-25T05:59:59+01:00") == "2026-10-24")
    #expect(name("2026-10-25T06:00:00+01:00") == "2026-10-25")
    // The night they go forward, 29 March 2026.
    #expect(name("2026-03-29T05:59:59+02:00") == "2026-03-28")
    #expect(name("2026-03-29T06:00:00+02:00") == "2026-03-29")

    func next(_ text: String) -> Date { GardenDay.next(after: at(text), calendar: stockholm) }
    #expect(next("2026-11-11T05:59:59+01:00") == at("2026-11-11T06:00:00+01:00"))
    // At 06:00 itself the next one is tomorrow's.
    #expect(next("2026-11-11T06:00:00+01:00") == at("2026-11-12T06:00:00+01:00"))
    #expect(next("2026-11-11T14:20:00+01:00") == at("2026-11-12T06:00:00+01:00"))
    // A day of 25 hours and one of 23: 06:00 is still 06:00 on the wall.
    #expect(next("2026-10-24T06:00:00+02:00") == at("2026-10-25T06:00:00+01:00"))
    #expect(next("2026-03-28T06:00:00+01:00") == at("2026-03-29T06:00:00+02:00"))
}

/// Each test gets its own temp folder, removed afterwards.
@Suite final class GardenTests {
    let folder: URL
    var file: URL { folder.appendingPathComponent("garden.json") }
    /// A Wednesday afternoon in Stockholm: the day is "2026-11-11".
    private let clock = TestClock("2026-11-11T14:00:00+01:00")

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-garden-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    func store(saves: Bool = true) -> GardenStore {
        GardenStore(directory: folder, saves: saves, calendar: stockholm, now: { [clock] in clock.now })
    }

    func write(_ text: String) throws {
        try Data(text.utf8).write(to: file)
    }

    /// The file as any JSON object, or nil when it is not one.
    func object() throws -> [String: Any]? {
        try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
    }

    func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    @Test func aCommitIsCountedAndKept() {
        let first = store()
        #expect(first.commits == 0)
        #expect(!first.welcomed)
        first.commit()
        first.commit()
        first.welcome()
        #expect(first.commits == 2)
        #expect(first.welcomed)
        // A restart the same day.
        let second = store()
        #expect(second.commits == 2)
        #expect(second.welcomed)
        second.commit()
        #expect(store().commits == 3)
    }

    @Test func anotherDaysFileIsAnEmptyGarden() throws {
        try write(#"{"day": "2026-11-10", "commits": 7, "welcomed": true}"#)
        let yesterdays = store()
        #expect(yesterdays.commits == 0)
        #expect(!yesterdays.welcomed)
        // A file written by a clock that has since gone back is a day that has not come: empty too, and replaced.
        try write(#"{"day": "2026-11-12", "commits": 7, "welcomed": true}"#)
        let tomorrows = store()
        #expect(tomorrows.commits == 0)
        #expect(!tomorrows.welcomed)
        tomorrows.commit()
        #expect(try object()?["day"] as? String == "2026-11-11")
        #expect(try object()?["commits"] as? Int == 1)
        #expect(try object()?["welcomed"] as? Bool == false)
        // A day that is no date at all is only another day.
        try write(#"{"day": "../../etc", "commits": 7, "welcomed": true}"#)
        #expect(store().commits == 0)
    }

    @Test func aCutFileIsAnEmptyGardenAndIsReplaced() throws {
        try write(#"{"day": "2026-11-11", "commi"#)
        let store = store()
        #expect(store.commits == 0)
        #expect(!store.welcomed)
        store.commit()
        #expect(try object()?["commits"] as? Int == 1)
        #expect(self.store().commits == 1)
        // Nothing is kept beside it.
        #expect(try names() == ["garden.json"])
    }

    @Test func aCountOutOfRangeIsHeld() throws {
        try write(#"{"day": "2026-11-11", "commits": -3, "welcomed": false}"#)
        #expect(store().commits == 0)
        try write(#"{"day": "2026-11-11", "commits": 99999, "welcomed": false}"#)
        let most = store()
        #expect(most.commits == 10_000)
        // The count stops there, and a commit past it says nothing grew.
        #expect(!most.commit())
        #expect(most.commits == 10_000)
    }

    @Test func whatIsNoGardenReadsAsEmptyAndNeverTraps() throws {
        let odd = [
            "", "null", "[]", "7", #""2026-11-11""#, "{}", #"{"day": "2026-11-11"}"#,
            #"{"day": "2026-11-11", "commits": 3}"#,
            #"{"day": "2026-11-11", "commits": 1e99, "welcomed": false}"#,
            #"{"day": "2026-11-11", "commits": 3.5, "welcomed": false}"#,
            #"{"day": "2026-11-11", "commits": 9223372036854775808, "welcomed": false}"#,
            #"{"day": "2026-11-11", "commits": "3", "welcomed": false}"#,
            #"{"day": "2026-11-11", "commits": 3, "welcomed": 1}"#,
            #"{"day": 20261111, "commits": 3, "welcomed": false}"#,
            #"{"day": null, "commits": 3, "welcomed": false}"#,
            String(repeating: "[", count: 3000),
        ]
        for text in odd {
            try write(text)
            let store = store()
            #expect(store.commits == 0, "\(text.prefix(60))")
            #expect(!store.welcomed, "\(text.prefix(60))")
        }
        // The largest count an Int holds is held like any other.
        try write(#"{"day": "2026-11-11", "commits": 9223372036854775807, "welcomed": false}"#)
        #expect(store().commits == 10_000)
        // A whole garden padded past what is read is not read.
        let padded = #"{"day": "2026-11-11", "commits": 3, "welcomed": true}"# + String(repeating: " ", count: 5000)
        try write(padded)
        #expect(store().commits == 0)
        // A link is not followed: what it points at is not the garden's.
        let elsewhere = folder.appendingPathComponent("elsewhere.json")
        try Data(#"{"day": "2026-11-11", "commits": 3, "welcomed": true}"#.utf8).write(to: elsewhere)
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: elsewhere)
        let linked = store()
        #expect(linked.commits == 0)
        // The next commit replaces the link, and leaves what it pointed at.
        linked.commit()
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType == .typeRegular)
        #expect(try Data(contentsOf: elsewhere) == Data(#"{"day": "2026-11-11", "commits": 3, "welcomed": true}"#.utf8))
        // A folder where the file should be: empty, and the commits are still counted for the run.
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        let blocked = store()
        #expect(blocked.commits == 0)
        blocked.commit()
        #expect(blocked.commits == 1)
    }

    @Test func theGardenEmptiesAtSixWithoutARestart() throws {
        let store = store()
        for _ in 0..<5 { store.commit() }
        store.welcome()
        clock.now = at("2026-11-12T05:59:59+01:00")
        #expect(store.commits == 5)
        #expect(store.welcomed)
        clock.now = at("2026-11-12T06:00:00+01:00")
        #expect(store.commits == 0)
        #expect(!store.welcomed)
        // The new day's first commit is the first mushroom, and the file is the new day's.
        #expect(store.commit())
        #expect(store.commits == 1)
        #expect(try object()?["day"] as? String == "2026-11-12")
        #expect(try object()?["commits"] as? Int == 1)
        #expect(try object()?["welcomed"] as? Bool == false)
        // A clock that goes back to the day before does not bring its garden back.
        clock.now = at("2026-11-11T14:00:00+01:00")
        #expect(store.commits == 0)
    }

    @Test func aGardenNothingChangedIsNeverWritten() throws {
        // No file, and a quit: still no file.
        let untouched = store()
        #expect(untouched.commits == 0)
        untouched.save()
        #expect(try names() == [])
        // A cut file and yesterday's are left as they are until something changes.
        for text in [#"{"day": "2026-11-11", "commi"#, #"{"day": "2026-11-10", "commits": 7, "welcomed": true}"#] {
            try write(text)
            let store = store()
            #expect(store.commits == 0)
            store.save()
            #expect(try Data(contentsOf: file) == Data(text.utf8))
        }
    }

    @Test func nothingIsWrittenWithoutSaves() throws {
        let quiet = store(saves: false)
        quiet.commit()
        quiet.welcome()
        quiet.save()
        // It still counts for the run.
        #expect(quiet.commits == 1)
        #expect(quiet.welcomed)
        #expect(try names() == [])
        // A garden that is there is read and left as it is.
        let before = #"{"day": "2026-11-11", "commits": 4, "welcomed": false}"#
        try write(before)
        let reading = store(saves: false)
        #expect(reading.commits == 4)
        reading.commit()
        reading.welcome()
        reading.save()
        #expect(reading.commits == 5)
        #expect(try Data(contentsOf: file) == Data(before.utf8))
        #expect(try names() == ["garden.json"])
    }

    @Test func theFileHoldsADayACountAndAFlag() throws {
        let store = store()
        store.commit()
        let first = try #require(try object())
        #expect(Set(first.keys) == ["day", "commits", "welcomed"])
        #expect(first["day"] as? String == "2026-11-11")
        #expect(first["commits"] as? Int == 1)
        #expect(first["welcomed"] as? Bool == false)
        store.welcome()
        let second = try #require(try object())
        #expect(Set(second.keys) == ["day", "commits", "welcomed"])
        #expect(second["welcomed"] as? Bool == true)
        // Whatever else a file held is not carried on.
        try write(#"{"day": "2026-11-11", "commits": 2, "welcomed": true, "command": "git commit -m secret"}"#)
        let other = self.store()
        #expect(other.commits == 2)
        other.commit()
        #expect(Set(try #require(try object()).keys) == ["day", "commits", "welcomed"])
    }

    @Test func moreCommitsThanTheGardenHoldsShowTheFullGarden() {
        let store = store()
        #expect(store.shown == 0)
        for n in 1...GardenState.full {
            store.commit()
            #expect(store.shown == n)
        }
        store.commit()
        #expect(store.commits == 25)
        #expect(store.shown == GardenState.full)
        for _ in 26...9_999 { store.commit() }
        #expect(store.commits == 9_999)
        #expect(store.shown == GardenState.full)
    }

    @Test func theDaysWelcomeIsTakenOnce() {
        let first = store()
        #expect(!first.welcomed)
        #expect(first.takeWelcome())
        #expect(first.welcomed)
        #expect(!first.takeWelcome())
        // Another window's store on the same folder, the same day: the welcome was taken and kept.
        #expect(!store().takeWelcome())
    }

    @Test func aCommitSaysWhetherTheGardenGrew() {
        let store = store()
        for n in 1...GardenState.full {
            #expect(store.commit(), "commit \(n)")
        }
        // Commit 25 and every one after it show the full garden: nothing grows.
        #expect(!store.commit())
        #expect(store.commits == 25)
        #expect(!store.commit())
    }

    @Test func aFloodIsWrittenOnceASecondAndWhatWaitsIsSavedOnQuit() throws {
        let store = store()
        // Every commit the garden shows is written at once, however fast they come.
        for _ in 0..<GardenState.full { store.commit() }
        #expect(try object()?["commits"] as? Int == 24)
        // Past the full garden nothing shows, and the file is written at most once a second.
        for _ in 0..<500 { store.commit() }
        #expect(store.commits == 524)
        #expect(try object()?["commits"] as? Int == 24)
        clock.now += 0.5
        store.commit()
        #expect(try object()?["commits"] as? Int == 24)
        clock.now += 0.5
        store.commit()
        #expect(try object()?["commits"] as? Int == 526)
        store.commit()
        #expect(try object()?["commits"] as? Int == 526)
        // What waits is written when the app quits.
        store.save()
        #expect(try object()?["commits"] as? Int == 527)
        #expect(self.store().commits == 527)
        // The welcome is written at once.
        clock.now += 0.1
        store.commit()
        store.welcome()
        #expect(try object()?["commits"] as? Int == 528)
        #expect(try object()?["welcomed"] as? Bool == true)
        // A clock that has gone back holds no write up.
        clock.now -= 3600
        store.commit()
        #expect(try object()?["commits"] as? Int == 529)
    }
}
