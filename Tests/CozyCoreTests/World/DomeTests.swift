import Foundation
import Testing
@testable import CozyCore

@Suite struct DomeTests {
    private let horizon = 0.62
    private var zenithY: Double { horizon - 90 * (horizon / 130) }

    @Test func domeZenithAndHorizon() {
        let zenith = Dome.point(SkyPosition(elevation: 90, azimuth: 0), horizon: horizon, zenithY: zenithY)
        #expect(abs(zenith.y - zenithY) < 1e-6)
        let south = Dome.point(SkyPosition(elevation: 0, azimuth: 180), horizon: horizon, zenithY: zenithY)
        #expect(abs(south.y - horizon) < 1e-6)
        #expect(abs(south.x) < 1e-6)
    }

    @Test func eastIsLeftWestIsRight() {
        #expect(Dome.point(SkyPosition(elevation: 0, azimuth: 90), horizon: horizon, zenithY: zenithY).x < 0)
        #expect(Dome.point(SkyPosition(elevation: 0, azimuth: 270), horizon: horizon, zenithY: zenithY).x > 0)
    }

    @Test func polarisIsHighInTheNorth() {
        // Polaris from Stockholm: north, about 59 degrees up.
        let evening = ISO8601DateFormatter().date(from: "2026-10-24T20:00:00Z")!
        let polaris = Astro.horizontal(
            rightAscension: 37.95, declination: 89.26, at: evening, place: Astro.stockholm)
        #expect(abs(polaris.elevation - 59.3) < 1.2)
        let at = Dome.point(polaris, horizon: horizon, zenithY: zenithY)
        #expect(abs(at.x) < 0.02)
        #expect(at.y > 0)
        #expect(at.y < zenithY)
    }
}

@Suite struct StarCatalogTests {
    @Test func catalogHasLineStars() {
        let known = Set(StarCatalog.stars.map(\.hr))
        for (_, pairs) in StarCatalog.lines {
            for (a, b) in pairs {
                #expect(known.contains(a))
                #expect(known.contains(b))
            }
        }
        #expect(StarCatalog.lines.count == 6)
        #expect(StarCatalog.stars.count == 289)
    }
}
