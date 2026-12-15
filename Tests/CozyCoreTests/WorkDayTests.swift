import Foundation
import Testing
@testable import CozyCore

private let stockholm: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
    return calendar
}()

/// A moment in Stockholm in November, written as the wall clock shows it: `on("2026-11-11", "09:30")`.
private func on(_ day: String, _ time: String) -> Date {
    ISO8601DateFormatter().date(from: "\(day)T\(time):00+01:00")!
}

private func minutes(_ count: Double) -> Double { count * 60 }

/// A work day moved through the updates the app would give it, in Stockholm.
private struct Day {
    var state = WorkDay()

    @discardableResult
    mutating func work(_ working: Bool, started: Bool = false, at moment: Date) -> Bool {
        state.update(working: working, started: started, at: moment, calendar: stockholm)
    }
}

@Test func workedCountsOnlyWhileATabWorks() {
    var day = Day()
    day.work(true, started: true, at: on("2026-11-11", "09:00"))
    day.work(false, at: on("2026-11-11", "09:30"))
    #expect(day.state.worked(at: on("2026-11-11", "09:50")) == minutes(30))
    day.work(true, started: true, at: on("2026-11-11", "10:00"))
    #expect(day.state.worked(at: on("2026-11-11", "10:15")) == minutes(45))
}

@Test func aSleepWithATabAtWorkCountsNothing() {
    var day = Day()
    day.work(true, started: true, at: on("2026-11-11", "09:00"))
    // The Mac sleeps: the app tells the day no tab is at work.
    day.work(false, at: on("2026-11-11", "09:10"))
    // It wakes with the tab still at work, which did not start anew.
    let turned1 = day.work(true, at: on("2026-11-11", "11:00"))
    #expect(!turned1)
    #expect(day.state.worked(at: on("2026-11-11", "11:05")) == minutes(15))

    // A sleep through 06:00 with a tab at work: the wake does not turn the day, the next start does, once.
    var night = Day()
    night.work(true, started: true, at: on("2026-11-11", "23:00"))
    night.work(false, at: on("2026-11-11", "23:10"))
    let turned2 = night.work(true, at: on("2026-11-12", "08:00"))
    #expect(!turned2)
    #expect(night.state.day == "2026-11-11")
    #expect(night.state.worked(at: on("2026-11-12", "08:20")) == minutes(30))
    let turned3 = night.work(true, started: true, at: on("2026-11-12", "08:30"))
    #expect(turned3)
    let turned4 = night.work(true, started: true, at: on("2026-11-12", "09:00"))
    #expect(!turned4)
    #expect(night.state.worked(at: on("2026-11-12", "09:00")) == minutes(30))
}

@Test func theClockSetBackCountsNothing() {
    var day = Day()
    day.work(true, started: true, at: on("2026-11-11", "09:00"))
    day.work(true, at: on("2026-11-11", "10:00"))
    #expect(day.state.worked(at: on("2026-11-11", "10:00")) == minutes(60))
    // The clock goes back half an hour while the tab works.
    day.work(true, at: on("2026-11-11", "09:30"))
    #expect(day.state.worked(at: on("2026-11-11", "09:30")) == minutes(60))
    // A moment before the count's start is asked: nothing is taken away, and nothing is negative.
    #expect(day.state.worked(at: on("2026-11-11", "08:00")) == minutes(60))
    // From the new time on the work counts again.
    #expect(day.state.worked(at: on("2026-11-11", "09:45")) == minutes(75))
}

@Test func theDayTurnsAtTheFirstWorkAfterSixAndNotBefore() {
    var day = Day()
    // Three hours of work on Tuesday the 10th.
    day.work(true, started: true, at: on("2026-11-10", "10:00"))
    day.work(false, at: on("2026-11-10", "13:00"))
    // A tab that starts at 05:50 on the 11th works on Tuesday's day, and stops past six.
    let turned5 = day.work(true, started: true, at: on("2026-11-11", "05:50"))
    #expect(!turned5)
    day.work(false, at: on("2026-11-11", "06:10"))
    // At seven, with no work, the day is still Tuesday's.
    #expect(day.state.worked(at: on("2026-11-11", "07:00")) == minutes(200))
    #expect(day.state.weekday(calendar: stockholm) == 2)
    #expect(day.state.day == "2026-11-10")
    // The first start after six turns it to Wednesday.
    let turn = on("2026-11-11", "08:10")
    let turned6 = day.work(true, started: true, at: turn)
    #expect(turned6)
    #expect(day.state.worked(at: turn) == 0)
    #expect(day.state.weekday(calendar: stockholm) == 3)
    #expect(day.state.turnedAt == turn)

    var signals = SceneSignals()
    day.state.signals(into: &signals)
    #expect(signals.workDay == "2026-11-11")
    #expect(signals.weekday == 3)
    #expect(signals.newDayAt == turn)
    #expect(signals.workedSince == turn)
}

@Test func workAcrossSixStaysYesterdaysUntilTheNextStart() {
    var day = Day()
    day.work(true, started: true, at: on("2026-11-11", "05:00"))
    #expect(day.state.day == "2026-11-10")
    let turned7 = day.work(true, at: on("2026-11-11", "06:30"))
    #expect(!turned7)
    #expect(day.state.day == "2026-11-10")
    #expect(day.state.worked(at: on("2026-11-11", "06:30")) == minutes(90))
    let turned8 = day.work(true, started: true, at: on("2026-11-11", "06:40"))
    #expect(turned8)
    #expect(day.state.day == "2026-11-11")
}

/// The clock a store is given, moved by the test.
private final class TestClock {
    var now: Date
    init(_ now: Date) { self.now = now }
}

/// Each test gets its own temp folder, removed afterwards: the user's own `workday.json` is never touched.
@Suite final class WorkDayStoreTests {
    let folder: URL
    var file: URL { folder.appendingPathComponent("workday.json") }
    private let clock = TestClock(on("2026-11-11", "14:00"))

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-workday-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    func store(saves: Bool = true) -> WorkDayStore {
        WorkDayStore(directory: folder, saves: saves, calendar: stockholm, now: { [clock] in clock.now })
    }

    @Test func theWorkDaySurvivesARestart() {
        let first = store()
        for (working, started, time) in [(true, true, "09:00"), (false, false, "09:30"), (true, true, "10:00")] {
            clock.now = on("2026-11-11", time)
            first.update(working: working, started: started, at: clock.now)
        }
        clock.now = on("2026-11-11", "10:15")
        first.save()

        let second = store()
        #expect(second.state.day == "2026-11-11")
        #expect(second.state.seconds == minutes(45))
        #expect(second.state.since == nil)
        // A launch that must not save leaves the file as it was.
        let quiet = store(saves: false)
        quiet.update(working: true, started: true, at: on("2026-11-11", "11:00"))
        quiet.update(working: false, started: false, at: on("2026-11-11", "12:00"))
        quiet.save()
        #expect(store().state.seconds == minutes(45))
    }

    enum Damage: String, CaseIterable, Sendable {
        case notJSON, link, negative, million, yearAhead
    }

    @Test(arguments: Damage.allCases)
    func aWorkDayFileThatDoesNotReadStartsTheDayAtNothing(_ damage: Damage) throws {
        func write(_ text: String, to url: URL) throws { try Data(text.utf8).write(to: url) }
        let whole = #"{"day":"2026-11-11","seconds":3600}"#
        switch damage {
        case .notJSON: try write("{\"day\":\"2026-11-11\",\"sec", to: file)
        case .link:
            let elsewhere = folder.appendingPathComponent("elsewhere.json")
            try write(whole, to: elsewhere)
            try FileManager.default.createSymbolicLink(at: file, withDestinationURL: elsewhere)
        case .negative: try write(#"{"day":"2026-11-11","seconds":-5}"#, to: file)
        case .million: try write(#"{"day":"2026-11-11","seconds":1000000}"#, to: file)
        case .yearAhead: try write(#"{"day":"2027-11-11","seconds":3600}"#, to: file)
        }
        let state = store().state
        switch damage {
        case .notJSON, .link, .yearAhead:
            #expect(state == WorkDay())
        case .negative:
            #expect(state.day == "2026-11-11")
            #expect(state.seconds == 0)
        case .million:
            #expect(state.day == "2026-11-11")
            #expect(state.seconds == WorkDay.longest)
        }
        let worked = state.worked(at: clock.now)
        #expect(worked >= 0 && worked <= WorkDay.longest)
    }
}

@Test func aClockSetBackAcrossSixDoesNotTurnTheDayBack() {
    var day = Day()
    let turn = on("2026-11-11", "06:30")
    day.work(true, started: true, at: turn)
    day.work(false, at: on("2026-11-11", "07:00"))
    // The clock goes back to 05:30, yesterday's by the garden's day, and a tab starts.
    let turned = day.work(true, started: true, at: on("2026-11-11", "05:30"))
    #expect(!turned)
    #expect(day.state.day == "2026-11-11")
    #expect(day.state.seconds == minutes(30))
    #expect(day.state.turnedAt == turn)
}
