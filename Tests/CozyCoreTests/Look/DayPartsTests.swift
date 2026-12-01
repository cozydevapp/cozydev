import Foundation
import Testing
@testable import CozyCore

@Suite struct DayPartsTests {
    static func date(_ s: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: s))
    }

    @Test func aValueSetForDuskDoesNothingAtNoon() {
        let noon = DayParts.weights(elevation: 40, isDay: true, progress: 0.5)
        #expect(noon.day == 1 && noon.dusk == 0)
        let tune = SceneTune(shadow: [.dusk: 0.5], skyDim: [.dusk: 0.4])
        #expect(tune.shadow(at: noon) == 0 && tune.skyDim(at: noon) == 0)
        let sunset = DayParts.weights(elevation: -0.83, isDay: true, progress: 1)
        #expect(abs(tune.shadow(at: sunset) - 0.5) < 1e-9 && sunset.dawn == 0)
    }

    @Test func thePartsOfAMomentAlwaysAddUpToOne() {
        for e in stride(from: -40.0, through: 60, by: 0.5) {
            for (isDay, progress) in [(true, 0.0), (true, 0.5), (true, 0.9), (false, 0.2), (false, 0.5), (false, 1.0)] {
                let w = DayParts.weights(elevation: e, isDay: isDay, progress: progress)
                #expect(abs(w.dawn + w.day + w.dusk + w.night - 1) < 1e-9 && min(w.dawn, w.day, w.dusk, w.night) >= 0)
            }
        }
    }

    @Test func morningTwilightIsDawnAndEveningTwilightIsDusk() {
        #expect(DayParts.weights(elevation: -3, isDay: false, progress: 0.95).dawn > 0.9)
        #expect(DayParts.weights(elevation: -3, isDay: false, progress: 0.05).dusk > 0.9)
    }

    @Test func everyPlaceIsShownEachPartOfTheDayEvenWhereTheDateHasNone() throws {
        let midsummer = try Self.date("2026-06-21T12:00:00Z"), midwinter = try Self.date("2026-12-21T12:00:00Z")
        let kiruna = Place(name: "Kiruna", latitude: 67.86, longitude: 20.23)
        for (place, now) in [(Astro.stockholm, midsummer), (kiruna, midsummer), (kiruna, midwinter)] {
            for part in DayPart.allCases {
                let at = DayParts.previewMoment(part, now: now, place: place)
                #expect(DayParts.weights(at: at, place: place)[part] >= 0.9, "\(place.name) \(part) \(now)")
            }
        }
    }

    @Test func onAnOrdinaryDayThePreviewIsOfToday() throws {
        let now = try Self.date("2026-10-26T09:00:00Z")
        for part in DayPart.allCases {
            #expect(abs(DayParts.previewMoment(part, now: now, place: Astro.stockholm).timeIntervalSince(now)) < 86_400, "\(part)")
        }
    }
}
