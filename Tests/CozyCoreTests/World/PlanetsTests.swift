import Foundation
import Testing
@testable import CozyCore

private func utc(_ text: String) -> Date {
    ISO8601DateFormatter().date(from: text)!
}

@Suite struct PlanetsTests {
    /// The arc between two places on the sky, in degrees.
    static func arc(_ a: (Double, Double), _ b: (Double, Double)) -> Double {
        let rad = Double.pi / 180
        let (ra1, dec1, ra2, dec2) = (a.0 * rad, a.1 * rad, b.0 * rad, b.1 * rad)
        // The haversine form, which keeps small arcs exact.
        let h = pow(sin((dec2 - dec1) / 2), 2) + cos(dec1) * cos(dec2) * pow(sin((ra2 - ra1) / 2), 2)
        return 2 * asin(min(1, sqrt(h))) / rad
    }

    /// Fifteen places JPL Horizons gives (API 1.2, read 2026-12-20): geocentric (`CENTER='500@399'`), observer
    /// ephemeris, `QUANTITIES='1,2'`, `TIME_TYPE='UT'`, `ANG_FORMAT='DEG'`, `EXTRA_PREC='YES'`, `COMMAND` 199, 299,
    /// 499, 599 and 699, `TLIST='1900-06-01 00:00' '2026-12-21 00:00' '2045-03-01 00:00'`. These are the apparent
    /// right ascension and declination of date (quantity 2), the frame the sidereal angle of date in `Astro` reads.
    static let horizons: [(Planet, String, Double, Double)] = [
        (.mercury, "1900-06-01T00:00:00Z", 70.533241525, 23.121576875),
        (.mercury, "2026-12-21T00:00:00Z", 261.825163052, -24.003759994),
        (.mercury, "2045-03-01T00:00:00Z", 358.233921590, 0.372533453),
        (.venus, "1900-06-01T00:00:00Z", 111.655895649, 24.634552229),
        (.venus, "2026-12-21T00:00:00Z", 221.534075254, -12.754363895),
        (.venus, "2045-03-01T00:00:00Z", 338.627897414, -10.465009302),
        (.mars, "1900-06-01T00:00:00Z", 38.634552636, 14.563722283),
        (.mars, "2026-12-21T00:00:00Z", 160.752734452, 11.268220024),
        (.mars, "2045-03-01T00:00:00Z", 355.716507012, -2.704266146),
        (.jupiter, "1900-06-01T00:00:00Z", 243.718081385, -20.357452027),
        (.jupiter, "2026-12-21T00:00:00Z", 149.446712768, 13.370229712),
        (.jupiter, "2045-03-01T00:00:00Z", 326.847599581, -14.086288648),
        (.saturn, "1900-06-01T00:00:00Z", 273.620772775, -22.390729944),
        (.saturn, "2026-12-21T00:00:00Z", 8.355495262, 0.882178465),
        (.saturn, "2045-03-01T00:00:00Z", 250.187634290, -20.308145870),
    ]

    /// Each planet stands within half a degree of where JPL Horizons puts it, at the turn of the last century, now
    /// and twenty years on.
    @Test func eachPlanetStandsWithinHalfADegreeOfHorizons() {
        for (planet, at, ra, dec) in Self.horizons {
            let place = Planets.equatorial(planet, at: utc(at))
            let arc = Self.arc((place.rightAscension, place.declination), (ra, dec))
            #expect(arc < 0.5, "\(planet) at \(at): \(place) is \(arc)° from Horizons' (\(ra), \(dec))")
        }
    }

    /// Seen from its subpoint a planet stands overhead, by the sidereal angle `Astro.horizontal` reads.
    @Test func aPlanetStandsInTheZenithOverItsSubpoint() {
        for planet in Planet.allCases {
            for at in ["1900-06-01T00:00:00Z", "2026-12-21T00:00:00Z", "2026-12-21T07:30:00Z", "2045-03-01T13:00:00Z"] {
                let date = utc(at)
                let sub = Planets.subpoint(planet, at: date)
                let place = Planets.equatorial(planet, at: date)
                let sky = Astro.horizontal(
                    rightAscension: place.rightAscension, declination: place.declination, at: date,
                    place: Place(name: "", latitude: sub.latitude, longitude: sub.longitude))
                #expect(sky.elevation > 89.9, "\(planet) at \(at): \(sky.elevation)")
            }
        }
    }

    static let planetsNumbers: [GlyphNumber] = [
        .mercuryLatitude, .mercuryLongitude, .venusLatitude, .venusLongitude, .marsLatitude, .marsLongitude,
        .jupiterLatitude, .jupiterLongitude, .saturnLatitude, .saturnLongitude,
    ]

    /// The table is fit to 1800–2050; outside it every planet still has a place, each number finite and within its
    /// span, worked out without being held to it.
    @Test func aDateOutsideTheTableStillGivesAPlace() {
        for at in ["1750-01-01T00:00:00Z", "2100-01-01T00:00:00Z"] {
            for number in Self.planetsNumbers {
                let value = GlyphNumbers.value(
                    number, world: GlyphNumbersTests.world(), signals: SceneSignals(), at: utc(at))
                #expect(value.isFinite && number.span.contains(value), "\(number) at \(at): \(value)")
            }
            for planet in Planet.allCases {
                let place = Planets.equatorial(planet, at: utc(at))
                #expect(place.rightAscension.isFinite && place.declination.isFinite, "\(planet) at \(at)")
            }
        }
    }
}
