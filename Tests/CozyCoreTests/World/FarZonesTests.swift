import Foundation
import Testing
@testable import CozyCore

/// The plan's places at the edges of the world, the two time zones furthest from Stockholm's: Apia at UTC+13 and
/// Pago Pago at UTC−11, a few hundred kilometres apart on either side of the date line. The sky is reckoned from the
/// moment and the place, so it needs no zone; the man's hours and the Swedish days are read on the local calendar,
/// and that is what these pin.
struct FarZone {
    var zone: String
    var place: Place

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    func local(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    static let apia = FarZone(zone: "Pacific/Apia", place: Place(name: "Apia", latitude: -13.83, longitude: -171.76))
    static let pagoPago = FarZone(
        zone: "Pacific/Pago_Pago", place: Place(name: "Pago Pago", latitude: -14.28, longitude: -170.70))
    static let both = [apia, pagoPago]
}

@Suite struct FarZonesTests {
    @Test func theZonesAreWhereThePlanPutsThem() {
        let moment = ISO8601DateFormatter().date(from: "2026-12-31T07:00:00Z")!
        #expect(TimeZone(identifier: FarZone.apia.zone)!.secondsFromGMT(for: moment) == 13 * 3600)
        #expect(TimeZone(identifier: FarZone.pagoPago.zone)!.secondsFromGMT(for: moment) == -11 * 3600)
    }

    /// He keeps his hours by the local clock, and stays up all New Year's night there.
    @Test func theMansDayIsTheLocalClocks() {
        for far in FarZone.both {
            let calendar = far.calendar
            func act(_ h: Int) -> DayActivity { ManDay.activity(at: far.local(2026, 10, 25, h), calendar: calendar) }
            #expect(act(3) == .sleep, "\(far.zone)")
            #expect(act(6) == .earlyBird, "\(far.zone)")
            #expect(act(8) == .coffee, "\(far.zone)")
            #expect(act(12) == .work, "\(far.zone)")
            #expect(act(16) == .vibe, "\(far.zone)")
            #expect(act(22) == .nightOwl, "\(far.zone)")
            #expect(act(2) == .nightOwl, "\(far.zone)")

            func occasion(_ date: Date) -> Occasion? { SwedishCalendar.occasion(at: date, calendar: calendar) }
            #expect(occasion(far.local(2026, 12, 31, 20)) == .newYear, "\(far.zone)")
            #expect(occasion(far.local(2027, 1, 1, 1, 59)) == .newYear, "\(far.zone)")
            #expect(occasion(far.local(2027, 1, 1, 2)) == .christmas, "\(far.zone)")
            #expect(ManDay.activity(at: far.local(2027, 1, 1, 4), calendar: calendar) == .nightOwl, "\(far.zone)")
            #expect(ManDay.activity(at: far.local(2027, 1, 2, 4), calendar: calendar) == .sleep, "\(far.zone)")
        }
    }

    /// One moment is New Year's Eve in Apia and the day before in Pago Pago, a day apart on the calendar, and the
    /// world's snapshot says so in each.
    @Test func oneMomentIsTwoDaysAcrossTheDateLine() {
        let moment = ISO8601DateFormatter().date(from: "2026-12-31T07:00:00Z")!
        var inputs = WorldInputs()
        inputs.place = FarZone.apia.place
        var apia = WorldTracker()
        let there = apia.snapshot(inputs, at: moment, calendar: FarZone.apia.calendar, themeSchedules: [])
        #expect(there.occasion == .newYear)
        #expect(there.activity == .vibe)
        inputs.place = FarZone.pagoPago.place
        var pagoPago = WorldTracker()
        let here = pagoPago.snapshot(inputs, at: moment, calendar: FarZone.pagoPago.calendar, themeSchedules: [])
        #expect(here.occasion == .christmas)
        #expect(here.activity == .vibe)
        // The same sky over both: the sun is a few degrees apart, below the horizon at 20:00 local in both.
        #expect(there.sun.elevation < 0 && here.sun.elevation < 0)
        #expect(abs(there.sun.elevation - here.sun.elevation) < 3)
    }

    /// Through a local day at midsummer and midwinter the day's arc is never missing and runs 0...1, the sun rises
    /// and sets once, and it stands up at local noon and down at local midnight.
    @Test func theSunRisesAndSetsOnceEachLocalDay() {
        for far in FarZone.both {
            for (month, day) in [(6, 21), (12, 21)] {
                let midnight = far.local(2026, month, day, 0)
                var previous: Bool?
                var flips = 0
                for i in 0..<96 {
                    let at = midnight.addingTimeInterval(Double(i) * 900)
                    guard let arc = Astro.dayArc(at: at, place: far.place) else {
                        Issue.record("\(far.zone) \(month)-\(day) at \(i * 15) min: no arc")
                        continue
                    }
                    #expect((0...1).contains(arc.progress), "\(far.zone) \(month)-\(day) at \(i * 15) min")
                    if let previous, previous != arc.isDay { flips += 1 }
                    previous = arc.isDay
                }
                #expect(flips == 2, "\(far.zone) \(month)-\(day): \(flips) flips")
                #expect(Astro.sun(at: far.local(2026, month, day, 12), place: far.place).elevation > 30)
                #expect(Astro.sun(at: midnight, place: far.place).elevation < -30)
            }
        }
    }
}
