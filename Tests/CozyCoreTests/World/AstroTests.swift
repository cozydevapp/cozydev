import Foundation
import Testing
@testable import CozyCore

private func utc(_ text: String) -> Date {
    ISO8601DateFormatter().date(from: text)!
}

private var stockholmCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
    return calendar
}

/// Local midnight of a day in Stockholm.
private func localMidnight(_ year: Int, _ month: Int, _ day: Int) -> Date {
    stockholmCalendar.date(from: DateComponents(year: year, month: month, day: day))!
}

@Suite struct AstroTests {
    @Test func sunAtStockholmMidsummerNoon() {
        let sun = Astro.sun(at: utc("2026-06-21T11:00:00Z"), place: Astro.stockholm)
        #expect(sun.elevation.rounded() == 54)
    }

    @Test func sunDeepAtMidwinterMidnight() {
        let sun = Astro.sun(at: utc("2026-12-21T00:00:00Z"), place: Astro.stockholm)
        #expect(sun.elevation < -40)
    }

    @Test func fullMoonOn26October() {
        let moon = Astro.moon(at: utc("2026-10-26T04:00:00Z"), place: Astro.stockholm)
        #expect(moon.illumination > 0.97)
    }

    @Test func moonUpOn24OctoberEvening() {
        let moon = Astro.moon(at: utc("2026-10-24T20:00:00Z"), place: Astro.stockholm)
        #expect(moon.position.elevation > 5)
    }

    @Test func polarisAtStockholmLatitude() {
        let polaris = Astro.horizontal(
            rightAscension: 37.95, declination: 89.26,
            at: utc("2026-10-24T20:00:00Z"), place: Astro.stockholm)
        #expect(abs(polaris.elevation - 59.3) <= 1.2)
    }

    @Test func twoFlipsOn3November() {
        let start = localMidnight(2026, 11, 3)
        var flips = 0
        var previous: Bool?
        for i in 0...96 {
            let at = start.addingTimeInterval(Double(i) * 900)
            let arc = Astro.dayArc(at: at, place: Astro.stockholm)
            #expect(arc != nil)
            if let previous, let arc, previous != arc.isDay { flips += 1 }
            previous = arc?.isDay
        }
        #expect(flips == 2)
    }

    @Test func kirunaMidsummerHasNoArc() {
        let kiruna = Place(name: "Kiruna", latitude: 67.85, longitude: 20.22)
        #expect(Astro.dayArc(at: utc("2026-06-21T12:00:00Z"), place: kiruna) == nil)
    }

    @Test func svalbardNovemberHasNoArc() {
        let svalbard = Place(name: "Longyearbyen", latitude: 78.22, longitude: 15.65)
        #expect(Astro.dayArc(at: utc("2026-11-16T12:00:00Z"), place: svalbard) == nil)
    }

    @Test func progressRunsZeroToOne() {
        let start = localMidnight(2026, 10, 24)
        var previous: DayArc?
        var rises = 0
        for i in 0..<96 {
            let at = start.addingTimeInterval(Double(i) * 900)
            let arc = Astro.dayArc(at: at, place: Astro.stockholm)!
            #expect((0...1).contains(arc.progress))
            if let previous, previous.isDay == arc.isDay {
                #expect(arc.progress > previous.progress)
                rises += 1
            }
            previous = arc
        }
        #expect(rises > 90)
    }

    /// A star on the meridian at the zenith: sin² + cos² of the latitude rounds past 1 at some latitudes, and the
    /// elevation must still be 90°, never NaN, as for the sun and the moon through the same conversion.
    @Test func theZenithIsNinetyDegreesAtEveryLatitude() {
        let date = utc("2026-06-21T12:00:00Z")
        let ms = date.timeIntervalSince1970 * 1000
        for tenth in -900...900 {
            let latitude = Double(tenth) / 10
            let place = Place(name: "", latitude: latitude, longitude: 0)
            let star = Astro.horizontal(
                rightAscension: Astro.gmstDegrees(ms), declination: latitude, at: date, place: place)
            #expect(!star.elevation.isNaN, "latitude \(latitude)")
            #expect(abs(star.elevation - 90) < 1e-5, "latitude \(latitude): \(star.elevation)")
        }
        for place in [Place(name: "", latitude: 90, longitude: 0), Place(name: "", latitude: -90, longitude: 0)] {
            #expect(!Astro.sun(at: date, place: place).elevation.isNaN)
            #expect(!Astro.moon(at: date, place: place).position.elevation.isNaN)
        }
    }

    /// The sun's longitude of date, which the meteors' showers are timed by: nothing at the March equinox of 2026 and
    /// a quarter at its June solstice, the moments the almanac gives.
    @Test func theSunsLongitudeIsNothingAtTheMarchEquinoxAndAQuarterAtTheJuneSolstice() {
        let equinox = Astro.sunLongitude(at: utc("2026-03-20T14:46:00Z"))
        #expect(min(equinox, 360 - equinox) < 0.1, "\(equinox)")
        let solstice = Astro.sunLongitude(at: utc("2026-06-21T08:24:00Z"))
        #expect(abs(solstice - 90) < 0.1, "\(solstice)")
    }

    @Test func nightnessEnds() {
        #expect(Astro.nightness(sunElevation: -5) == 0)
        #expect(Astro.nightness(sunElevation: -13) == 1)
        #expect((0.4...0.6).contains(Astro.nightness(sunElevation: -9)))
        #expect(Astro.nightness(sunElevation: 10) == 0)
    }
}
