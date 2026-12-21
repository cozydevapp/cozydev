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

    /// The subpoint and the height keep to SGP4 for a day: within a degree of arc and 20 km of where SGP4 puts the
    /// station at the elements' epoch, six hours and a day after.
    ///
    /// Source: python-sgp4 2.27 (WGS72, bstar 0), run 2026-12-20 on `ShotOptions.issElements` (the same set as
    /// `elements` here) by `iss_sgp4.py`, quoted verbatim in the earth engine's ledger, `references.md`, section "(d)
    /// SGP4 run for ShotOptions.issElements". TEME is turned to the earth by GMST (IAU-82), the latitude is
    /// geocentric and the height is over a sphere of 6 371 km, as `ISSOrbit` gives them.
    @Test func theSubpointFollowsSGP4WithinADegreeForADay() {
        let sgp4: [(hours: Double, latitude: Double, longitude: Double, height: Double)] = [
            (0, 0.0000, -86.2922, 424.901),
            (6, -33.6449, 150.4052, 426.001),
            (24, -0.2051, 87.9348, 430.243),
        ]
        for point in sgp4 {
            let date = elements.epoch.addingTimeInterval(point.hours * 3600)
            let got = ISSOrbit.subpoint(elements, at: date)
            #expect(got != nil, "+\(point.hours) h")
            guard let got else { continue }
            let arc = Self.arc(got, Subpoint(latitude: point.latitude, longitude: point.longitude))
            #expect(arc < 1, "+\(point.hours) h: \(got) is \(arc)° from SGP4's")
            let height = ISSOrbit.altitude(elements, at: date)
            #expect(height.map { abs($0 - point.height) < 20 } == true, "+\(point.hours) h: \(String(describing: height)) km")
        }
    }

    /// Elements outside what a low orbit can be give no satellite, and those just inside its bounds give one.
    @Test func elementsOutsideAnOrbitGiveNoSatellite() {
        let at = elements.epoch.addingTimeInterval(3600)
        func with(_ change: (inout OrbitElements) -> Void) -> OrbitElements {
            var changed = elements
            change(&changed)
            return changed
        }
        let outside: [(String, OrbitElements)] = [
            ("eccentricity 0.1", with { $0.eccentricity = 0.1 }),
            ("mean motion 10.99", with { $0.meanMotion = 10.99 }),
            ("mean motion 17.01", with { $0.meanMotion = 17.01 }),
            ("a NaN inclination", with { $0.inclination = .nan }),
            ("an argument of pericentre of 1 000", with { $0.argOfPericenter = 1000 }),
            ("a meanMotionDot of 0.02", with { $0.meanMotionDot = 0.02 }),
        ]
        for (name, lying) in outside {
            #expect(!lying.plausible, "\(name)")
            #expect(ISSOrbit.subpoint(lying, at: at) == nil, "\(name)")
            #expect(ISSOrbit.altitude(lying, at: at) == nil, "\(name)")
            // The man's themes see no pass from them either.
            #expect(ISSOrbit.pass(lying, at: passMoment, place: Astro.stockholm) == nil, "\(name)")
        }
        let inside: [(String, OrbitElements)] = [
            ("eccentricity 0.0999", with { $0.eccentricity = 0.0999 }),
            ("mean motion 11", with { $0.meanMotion = 11 }),
            ("mean motion 17", with { $0.meanMotion = 17 }),
        ]
        for (name, held) in inside {
            #expect(held.plausible, "\(name)")
            #expect(ISSOrbit.subpoint(held, at: at) != nil, "\(name)")
        }
    }

    /// Elements more than three days from the moment, after their epoch or before it, give no satellite.
    @Test func elementsOlderThanThreeDaysGiveNoSatellite() {
        let age = ISSOrbit.maxElementAge
        #expect(ISSOrbit.subpoint(elements, at: elements.epoch.addingTimeInterval(age + 1)) == nil)
        #expect(ISSOrbit.subpoint(elements, at: elements.epoch.addingTimeInterval(age - 1)) != nil)
        #expect(ISSOrbit.subpoint(elements, at: elements.epoch.addingTimeInterval(-age - 1)) == nil)
        #expect(ISSOrbit.subpoint(elements, at: elements.epoch.addingTimeInterval(-age + 1)) != nil)
        #expect(ISSOrbit.altitude(elements, at: elements.epoch.addingTimeInterval(age + 1)) == nil)
        #expect(ISSOrbit.altitude(elements, at: elements.epoch.addingTimeInterval(-age - 1)) == nil)
    }

    /// The angle between two subpoints over the sphere, in degrees.
    static func arc(_ a: Subpoint, _ b: Subpoint) -> Double {
        let rad = Double.pi / 180
        let cosine =
            sin(a.latitude * rad) * sin(b.latitude * rad)
            + cos(a.latitude * rad) * cos(b.latitude * rad) * cos((a.longitude - b.longitude) * rad)
        return acos(min(1, max(-1, cosine))) / rad
    }
}
