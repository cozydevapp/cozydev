import Foundation
import Testing
@testable import CozyCore

private func utc(_ text: String) -> Date {
    ISO8601DateFormatter().date(from: text)!
}

private func shower(_ name: String) -> Meteors.Shower {
    Meteors.showers.first { $0.name == name }!
}

/// A clear, dark sky over Stockholm with no moon, all of it seen.
private func clearRate(at date: Date, nightness: Double = 1, moonlight: Double = 0, cover: Double = 0) -> Double {
    Meteors.rate(
        at: date, place: Astro.stockholm, nightness: nightness, moonlight: moonlight, cover: cover, sky: 1)
}

@Suite struct MeteorsTests {
    /// Each of the nine showers peaks where the IMO's calendar for 2026 puts its maximum: within three hours of the
    /// moment it gives, or on the day it gives where it gives a day alone. The peak is found from the sun's longitude,
    /// so it moves with the calendar from year to year: the Perseids of 2030 still peak on 12 or 13 August.
    @Test func eachShowersPeakFallsWhereTheCalendarPutsIt() {
        let moments: [(String, String)] = [
            ("Quadrantids", "2026-01-03T21:00:00Z"),
            ("April Lyrids", "2026-04-22T19:40:00Z"),
            ("Perseids", "2026-08-13T03:00:00Z"),
            ("Leonids", "2026-11-17T23:45:00Z"),
            ("Geminids", "2026-12-14T14:00:00Z"),
            ("Ursids", "2026-12-22T22:00:00Z"),
        ]
        let days: [(String, String)] = [
            ("η-Aquariids", "2026-05-06T00:00:00Z"),
            ("Southern δ-Aquariids", "2026-07-31T00:00:00Z"),
            ("Orionids", "2026-10-21T00:00:00Z"),
        ]
        #expect(Set(Meteors.showers.map(\.name)) == Set((moments + days).map(\.0)))
        for (name, moment) in moments {
            let peak = Meteors.peak(of: shower(name), year: 2026)
            let off = peak.timeIntervalSince(utc(moment)) / 3600
            #expect(abs(off) <= 3, "\(name): \(peak), \(off) hours off")
        }
        for (name, day) in days {
            let peak = Meteors.peak(of: shower(name), year: 2026)
            let into = peak.timeIntervalSince(utc(day))
            #expect(into >= 0 && into < 86_400, "\(name): \(peak)")
        }
        let perseids2030 = Meteors.peak(of: shower("Perseids"), year: 2030)
        #expect(
            perseids2030 >= utc("2030-08-12T00:00:00Z") && perseids2030 < utc("2030-08-14T00:00:00Z"),
            "\(perseids2030)")
    }

    @Test func noMeteorComesOutsideAShowerByDayOrUnderAnOvercastSky() {
        #expect(clearRate(at: utc("2026-05-31T22:00:00Z")) == 0)
        let perseids = Meteors.peak(of: shower("Perseids"), year: 2026)
        #expect(clearRate(at: perseids, nightness: 0) == 0)
        #expect(clearRate(at: perseids, cover: 1) == 0)
        #expect(clearRate(at: perseids) > 0)
    }

    /// The Perseids' radiant never sets over Stockholm, so the moon alone thins them there. The η-Aquariids' radiant
    /// lies near the equator and is under Stockholm's horizon for much of a day; no other shower is near its peak
    /// then, so the rate at their peak is their share alone.
    @Test func aBrightMoonAndARadiantUnderTheHorizonThinTheMeteors() {
        let perseids = Meteors.peak(of: shower("Perseids"), year: 2026)
        #expect(clearRate(at: perseids, moonlight: 1) < clearRate(at: perseids, moonlight: 0))

        let aquariids = shower("η-Aquariids")
        let peak = Meteors.peak(of: aquariids, year: 2026)
        let hours = (-12...12).map { peak.addingTimeInterval(Double($0) * 3600) }
        func elevation(_ date: Date) -> Double {
            Astro.horizontal(
                rightAscension: aquariids.rightAscension, declination: aquariids.declination, at: date,
                place: Astro.stockholm
            ).elevation
        }
        let under = hours.first { elevation($0) < -5 }
        let over = hours.first { elevation($0) > 5 }
        #expect(under != nil && over != nil)
        if let under { #expect(clearRate(at: under) == 0) }
        if let over { #expect(clearRate(at: over) > 0) }
    }

    /// The meteors are the date's: asked again, the same moments come, as many as the rate says, each within the
    /// last forty seconds of its asking and none after it.
    @Test func theSameDateGivesTheSameMeteors() {
        let start = utc("2026-08-13T00:00:00Z")
        func ask() -> [Date?] {
            (0..<3600).map {
                Meteors.latest(at: start.addingTimeInterval(Double($0)), within: 40, rate: { _ in 60 })
            }
        }
        let first = ask()
        #expect(first == ask())
        for (second, moment) in first.enumerated() {
            guard let moment else { continue }
            let asked = start.addingTimeInterval(Double(second))
            #expect(moment <= asked && asked.timeIntervalSince(moment) <= 40, "at \(second): \(moment)")
        }
        let meteors = Set(first.compactMap { $0 })
        #expect((30...90).contains(meteors.count), "\(meteors.count)")
    }

    /// Seen from above, a shower at its maximum gives the theme its whole ZHR times the share of the sky it sees,
    /// whatever the night or the radiant's height at any place, and the sporadic floor on top.
    @Test func atAShowersPeakTheRateIsAtLeastItsZHRTimesTheShare() {
        let perseids = shower("Perseids")
        let rate = Meteors.rateBelow(at: Meteors.peak(of: perseids, year: 2026), sky: 0.25)
        #expect(rate >= perseids.zhr * 0.25, "\(rate)")
    }

    /// Far from every shower's maximum only the sporadic meteors fall from above, thinned by the theme's share:
    /// at the start of March, seeing half the sky, three an hour.
    @Test func farFromEveryShowerItIsTheSporadicFloorTimesTheShare() {
        #expect(Meteors.rateBelow(at: utc("2026-03-01T00:00:00Z"), sky: 0.5) == 3)
    }

    /// The meteors seen from above are the date's too: asked each second of an hour at the Perseids' peak, the same
    /// moments come on a second asking, some come, and each lies within the last forty seconds of its asking.
    @Test func theSameDateGivesTheSameFalls() {
        let start = Meteors.peak(of: shower("Perseids"), year: 2026)
        func ask() -> [Date?] {
            (0..<3600).map {
                Meteors.latest(at: start.addingTimeInterval(Double($0)), within: 40) { Meteors.rateBelow(at: $0, sky: 1) }
            }
        }
        let first = ask()
        #expect(first == ask())
        #expect(!first.compactMap { $0 }.isEmpty)
        for (second, moment) in first.enumerated() {
            guard let moment else { continue }
            let asked = start.addingTimeInterval(Double(second))
            #expect(moment <= asked && asked.timeIntervalSince(moment) <= 40, "at \(second): \(moment)")
        }
    }

    /// A theme's own event comes once in each of its slots, at a moment the date and its name settle: asked each
    /// second of an hour, an event every 240 s gives one stamp a slot, the same on a second asking and none after its
    /// asking; an event of another name comes at other moments.
    @Test func anEventAfterTimeComesAtMomentsTheDateSettles() {
        let start = utc("2026-08-13T00:00:00Z")
        func ask(_ event: GlyphTimedEvent) -> [Date?] {
            (0..<3600).map { event.stamp(at: start.addingTimeInterval(Double($0))) }
        }
        let owl = GlyphTimedEvent(name: "owl", every: 240)
        let first = ask(owl)
        #expect(first == ask(owl))
        #expect(first.allSatisfy { $0 != nil }, "an asking without a stamp")
        for (second, stamp) in first.enumerated() {
            guard let stamp else { continue }
            #expect(stamp <= start.addingTimeInterval(Double(second)), "at \(second): \(stamp)")
        }
        let stamps = Set(first.compactMap { $0 })
        let slots = stamps.map { Int(($0.timeIntervalSince1970 / 240).rounded(.down)) }
        #expect(Set(slots).count == stamps.count, "two stamps in one slot")
        // An hour holds 15 slots; the first asking may still show the slot before the hour began.
        #expect((15...16).contains(stamps.count), "\(stamps.count)")
        let other = Set(ask(GlyphTimedEvent(name: "fox", every: 240)).compactMap { $0 })
        #expect(stamps.isDisjoint(with: other))
    }
}
