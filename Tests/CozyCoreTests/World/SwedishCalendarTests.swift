import Foundation
import Testing
@testable import CozyCore

private var stockholm: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
    return calendar
}

private func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 12, _ mi: Int = 0, _ s: Int = 0) -> Date {
    stockholm.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s))!
}

private func days(_ date: Date, elevation: Double = 30) -> [ActiveSkyDay] {
    SwedishCalendar.skyDays(at: date, sunElevation: elevation, calendar: stockholm)
}

private func kinds(_ date: Date, elevation: Double = 30) -> [SkyDay] {
    days(date, elevation: elevation).map(\.day)
}

/// Whether a kind is up at some minute from `from` up to but not including `to`.
private func someMinute(_ from: Date, _ to: Date, _ kind: SkyDay) -> Bool {
    var t = from
    while t < to {
        if kinds(t).contains(kind) { return true }
        t.addTimeInterval(60)
    }
    return false
}

@Suite struct SwedishCalendarTests {
    @Test func easterDates() {
        #expect(SwedishCalendar.easter(year: 2026) == (4, 5))
        #expect(SwedishCalendar.easter(year: 2027) == (3, 28))
    }

    @Test func occasions() {
        func occ(_ date: Date) -> Occasion? { SwedishCalendar.occasion(at: date, calendar: stockholm) }
        #expect(occ(at(2026, 12, 13)) == .lucia)
        #expect(occ(at(2026, 12, 24)) == .christmas)
        #expect(occ(at(2026, 6, 19)) == .midsummer)
        #expect(occ(at(2027, 2, 9)) == .semla)
        #expect(occ(at(2026, 10, 25)) == nil)
        #expect(occ(at(2026, 12, 31, 20)) == .newYear)
        #expect(occ(at(2027, 1, 1, 1, 59)) == .newYear)
        #expect(occ(at(2027, 1, 1, 2, 0)) == .christmas)
    }

    @Test func witchOnMaundyThursdayEvening() {
        #expect(someMinute(at(2026, 4, 2, 19), at(2026, 4, 2, 23), .witch))
        #expect(!kinds(at(2026, 4, 2, 18, 59)).contains(.witch))
    }

    @Test func witchAcrossClockChange() {
        #expect(someMinute(at(2027, 3, 25, 19), at(2027, 3, 25, 23), .witch))
        // Easter Sunday 28 March 2027: summer time from 02:00 local (01:00 UTC).
        let midnightUTC = ISO8601DateFormatter().date(from: "2027-03-28T00:00:00Z")!
        #expect(kinds(midnightUTC.addingTimeInterval(30 * 60)).contains(.feathers))
        #expect(kinds(midnightUTC.addingTimeInterval(150 * 60)).contains(.feathers))
        #expect(kinds(at(2027, 3, 29, 23, 59).addingTimeInterval(120)).isEmpty)
    }

    @Test func luciaTrainNeedsDark() {
        #expect(kinds(at(2026, 12, 13, 6), elevation: -10).contains(.luciaTrain))
        #expect(!kinds(at(2026, 12, 13, 6), elevation: 1).contains(.luciaTrain))
    }

    @Test func sleighAtThree() {
        let sleigh = days(at(2026, 12, 24, 15, 0, 30)).first { $0.day == .sleigh }
        #expect(sleigh?.age == 30)
        #expect(sleigh?.length == 120)
    }

    @Test func fireworksStrength() {
        func strength(_ date: Date) -> Double? { days(date).first { $0.day == .fireworks }?.strength }
        #expect(strength(at(2026, 12, 31, 18)) == 0.15)
        #expect(strength(at(2026, 12, 31, 23, 50)) == 1)
        #expect(strength(at(2027, 1, 1, 0, 15)) == 1)
        #expect(strength(at(2027, 1, 1, 0, 22, 30)) == 0.5)
        #expect(strength(at(2027, 1, 1, 0, 40)) == nil)
    }

    @Test func noSkyOnHalloweenBunsOrSemla() {
        for (y, m, d) in [(2026, 10, 31), (2026, 10, 4), (2027, 2, 9)] {
            for hour in 0..<24 { #expect(kinds(at(y, m, d, hour)).isEmpty) }
        }
    }

    @Test func manDayHours() {
        func act(_ h: Int) -> DayActivity { ManDay.activity(at: at(2026, 10, 25, h), calendar: stockholm) }
        #expect(act(3) == .sleep)
        #expect(act(6) == .earlyBird)
        #expect(act(8) == .coffee)
        #expect(act(12) == .work)
        #expect(act(16) == .vibe)
        #expect(act(22) == .nightOwl)
        #expect(act(2) == .nightOwl)
    }

    @Test func newYearNightNeverSleeps() {
        #expect(ManDay.activity(at: at(2027, 1, 1, 4), calendar: stockholm) == .nightOwl)
    }

    @Test func luciaUpAtFive() {
        #expect(ManDay.activity(at: at(2026, 12, 13, 5), calendar: stockholm) == .earlyBird)
        #expect(ManDay.activity(at: at(2026, 12, 12, 5), calendar: stockholm) == .sleep)
    }
}
