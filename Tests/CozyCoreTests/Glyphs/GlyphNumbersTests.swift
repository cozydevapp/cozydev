import Foundation
import Testing
@testable import CozyCore

/// The numbers a glyph theme can ask for, worked out from hand-made worlds and signals at a moment.
@Suite struct GlyphNumbersTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static func world(
        moon elevation: Double = 30, azimuth: Double = 180, illumination: Double = 1, waxing: Bool = true,
        cover: Double = 0, latitude: Double = 59
    ) -> WorldSnapshot {
        var world = WorldSnapshot(
            date: now, sun: SkyPosition(elevation: -20, azimuth: 0), arc: nil,
            moon: MoonState(
                position: SkyPosition(elevation: elevation, azimuth: azimuth), illumination: illumination,
                isWaxing: waxing),
            nightness: 1, sky: .clear, greyness: 0, cover: cover, temperature: 10, wind: 0,
            precipitation: 0, storm: false, stormAmount: 0, aurora: 0, events: [], skyDays: [],
            occasion: nil, activity: .work, rainbow: false, comet: nil, iss: nil, fullMoon: false)
        world.place = Place(name: "", latitude: latitude, longitude: 18)
        return world
    }

    static func value(_ number: GlyphNumber, _ signals: SceneSignals, world: WorldSnapshot = world()) -> Double {
        GlyphNumbers.value(number, world: world, signals: signals, at: now)
    }

    static func ago(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(-seconds) }

    @Test func waitedCountsMinutesFromTheWaitsStartToItsSpansEnd() {
        var signals = SceneSignals()
        #expect(Self.value(.waited, signals) == 0)
        signals.waitedSince = Self.ago(12 * 60)
        #expect(Self.value(.waited, signals) == 12)
        signals.waitedSince = Self.ago(10 * 3600)
        #expect(Self.value(.waited, signals) == GlyphNumber.waited.span.upperBound)
    }

    @Test func activityIsNeverUnderItsFloorWhileATabWorksAndNothingWhenNoneDoes() {
        var signals = SceneSignals()
        signals.tabsWorking = true
        signals.activityAt = Self.ago(2)
        let atTwo = Self.value(.activity, signals)
        signals.activityAt = Self.ago(5)
        let atFive = Self.value(.activity, signals)
        #expect(atTwo > atFive)
        signals.activityAt = Self.ago(5 * 60)
        #expect(Self.value(.activity, signals) == GlyphNumbers.activityFloor)
        signals.activityAt = nil
        #expect(Self.value(.activity, signals) == GlyphNumbers.activityFloor)
        // A window none of whose tabs works has no activity, however fresh its last event.
        signals.tabsWorking = false
        signals.activityAt = Self.ago(1)
        #expect(Self.value(.activity, signals) == 0)
    }

    @Test func workedGoesOnBetweenTheStoresUpdates() {
        var signals = SceneSignals()
        signals.worked = 3600
        signals.workedSince = Self.ago(60)
        #expect(abs(Self.value(.worked, signals) - 61.0 / 60) < 1e-9)
        signals.worked = 20 * 3600
        signals.workedSince = Self.ago(10 * 3600)
        #expect(Self.value(.worked, signals) == GlyphNumber.worked.span.upperBound)
    }

    @Test func theMoonsLightIsNothingWhenItIsDownOrNewAndLessUnderCloud() {
        let signals = SceneSignals()
        #expect(Self.value(.moonlight, signals, world: Self.world(moon: -5, illumination: 1)) == 0)
        #expect(Self.value(.moonlight, signals, world: Self.world(moon: 60, illumination: 0)) == 0)
        let clear = Self.value(.moonlight, signals, world: Self.world(moon: 60, illumination: 1, cover: 0))
        let overcast = Self.value(.moonlight, signals, world: Self.world(moon: 60, illumination: 1, cover: 1))
        let low = Self.value(.moonlight, signals, world: Self.world(moon: 10, illumination: 1, cover: 0))
        #expect(clear > overcast)
        #expect(overcast > 0)
        #expect(clear > low)
    }

    @Test func theMoonsPhaseIsHalfAtFullAndGoesOnThroughTheWane() {
        let signals = SceneSignals()
        func phase(_ illumination: Double, waxing: Bool) -> Double {
            Self.value(.moonPhase, signals, world: Self.world(illumination: illumination, waxing: waxing))
        }
        #expect(abs(phase(0.5, waxing: true) - 0.25) < 1e-9)
        #expect(abs(phase(1, waxing: true) - 0.5) < 1e-9)
        #expect(abs(phase(0.5, waxing: false) - 0.75) < 1e-9)
    }

    @Test func theMoonsBearingIsNothingWhereItStandsHighestOnBothHemispheres() {
        let signals = SceneSignals()
        func bearing(_ azimuth: Double, latitude: Double) -> Double {
            Self.value(.moonBearing, signals, world: Self.world(azimuth: azimuth, latitude: latitude))
        }
        #expect(bearing(180, latitude: 59) == 0)
        #expect(bearing(135, latitude: 59) == -45)
        #expect(bearing(0, latitude: -34) == 0)
        #expect(bearing(45, latitude: -34) == 45)
        #expect(bearing(315, latitude: -34) == -45)
    }

    @Test func aPinnedNumberWinsAndIsHeldToItsSpan() {
        var signals = SceneSignals()
        signals.waitedSince = Self.ago(3600)
        func waited() -> Double { GlyphConditions(world: Self.world(), signals: signals, at: Self.now).number(.waited) }
        signals.numbers["waited"] = 12
        #expect(waited() == 12)
        signals.numbers["waited"] = 9000
        #expect(waited() == GlyphNumber.waited.span.upperBound)
        signals.numbers["waited"] = .nan
        #expect(waited() == GlyphNumber.waited.span.lowerBound)
    }

    @Test func aStampAfterNowGivesANumberWithinItsSpan() {
        var signals = SceneSignals()
        let ahead = Self.now.addingTimeInterval(3600)
        signals.waitedSince = ahead
        signals.activityAt = ahead
        signals.workedSince = ahead
        signals.tabsWorking = true
        signals.worked = 3 * 3600
        #expect(Self.value(.waited, signals) == 0)
        #expect(GlyphNumber.activity.span.contains(Self.value(.activity, signals)))
        #expect(Self.value(.worked, signals) >= 3)
        #expect(GlyphNumber.worked.span.contains(Self.value(.worked, signals)))
    }
}
