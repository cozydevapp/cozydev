import Foundation
import Testing
@testable import CozyCore

private func moment(_ ms: Double) -> Date {
    Date(timeIntervalSince1970: ms / 1000)
}

private func utc(_ text: String) -> Date {
    ISO8601DateFormatter().date(from: text)!
}

/// CelesTrak's elements for the ISS on 2026-10-24 (sky.test.tsx's ISS_OMM).
private let elements = OrbitElements(
    epoch: moment(1_792_818_071_149), meanMotion: 15.49030149, eccentricity: 0.00068845,
    inclination: 51.6335, raOfAscNode: 21.6229, argOfPericenter: 302.9098, meanAnomaly: 57.1228,
    meanMotionDot: 7.8e-5)

/// Where satellite.js (SGP4) put it from Stockholm: [ms, elevation, azimuth].
private let reference: [(Double, Double, Double)] = [
    (1_792_891_631_149, 11.7, 162.98),
    (1_792_897_271_149, 10.62, 222.38),
    (1_792_903_091_149, 14.61, 228.63),
    (1_792_897_451_149, 20.8, 159.82),
    (1_792_897_511_149, 16.48, 137.48),
]
private let passMoment = moment(1_792_897_451_149)

@Suite struct ISSOrbitTests {
    @Test func epochIsTheElementsEpoch() {
        // 2026-10-24T05:01:11.149Z
        #expect(abs(elements.epoch.timeIntervalSince(utc("2026-10-24T05:01:11Z")) - 0.149) < 0.001)
    }

    @Test func issMatchesReferencePoints() {
        for (ms, elevation, azimuth) in reference {
            let got = ISSOrbit.position(elements, at: moment(ms), place: Astro.stockholm)
            #expect(abs(got.elevation - elevation) < 1.5)
            let across =
                abs((got.azimuth - azimuth + 540).truncatingRemainder(dividingBy: 360) - 180)
                * cos(elevation * .pi / 180)
            #expect(across < 1.5)
        }
    }

    @Test func issShowsOnAVisiblePass() {
        let pass = ISSOrbit.pass(elements, at: passMoment, place: Astro.stockholm)
        #expect(pass != nil)
        #expect(pass?.trail != pass?.position)
        #expect(ISSOrbit.pass(elements, at: utc("2026-10-25T11:00:00Z"), place: Astro.stockholm) == nil)
        #expect(ISSOrbit.pass(elements, at: moment(reference[0].0), place: Astro.stockholm) == nil)
    }

    @Test func issOldElementsShowNothing() {
        let old = passMoment.addingTimeInterval(4 * 86_400)
        #expect(ISSOrbit.pass(elements, at: old, place: Astro.stockholm) == nil)
        let older = elements.epoch.addingTimeInterval(ISSOrbit.maxElementAge + 1)
        #expect(ISSOrbit.pass(elements, at: older, place: Astro.stockholm) == nil)
    }

    @Test func issNeedsDarkAndSunlit() {
        // The pass moment shows: sun well below -6, the station in sunlight.
        #expect(Astro.sun(at: passMoment, place: Astro.stockholm).elevation < -6)
        #expect(ISSOrbit.isSunlit(elements, at: passMoment))
        // In the Earth's shadow (reference[0]) nothing shows.
        #expect(!ISSOrbit.isSunlit(elements, at: moment(reference[0].0)))
        // Scan for a moment where the station is high and sunlit but the sun is
        // between -6 and 0 degrees: a bright sky, so nothing shows.
        var found: Date?
        var date = elements.epoch
        let end = elements.epoch.addingTimeInterval(2.9 * 86_400)
        while date < end {
            let iss = ISSOrbit.position(elements, at: date, place: Astro.stockholm)
            let sun = Astro.sun(at: date, place: Astro.stockholm).elevation
            if iss.elevation > 10, sun > -6, sun < 0, ISSOrbit.isSunlit(elements, at: date) {
                found = date
                break
            }
            date.addTimeInterval(30)
        }
        #expect(found != nil)
        if let found {
            #expect(ISSOrbit.pass(elements, at: found, place: Astro.stockholm) == nil)
        }
    }
}
