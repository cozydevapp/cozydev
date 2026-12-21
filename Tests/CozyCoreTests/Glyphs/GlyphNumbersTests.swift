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

    /// `progress` is the share of the plan's steps that are done, from the true counts though a theme counts at most
    /// twelve; nothing without a plan.
    @Test func progressIsTheShareOfStepsDoneAndNothingWithoutAPlan() {
        var signals = SceneSignals()
        #expect(Self.value(.progress, signals) == 0)
        signals.steps = 5
        signals.stepsDone = 2
        #expect(Self.value(.progress, signals) == 0.4)
        signals.steps = 40
        signals.stepsDone = 30
        #expect(Self.value(.progress, signals) == 0.75)
        // A plan pinned by the studio moves the share with it.
        signals.counts = ["steps": 4, "stepsDone": 1]
        #expect(GlyphConditions(world: Self.world(), signals: signals, at: Self.now).number(.progress) == 0.25)
    }

    /// While a session rests against the limit, `reset` is the minutes until it lets go, and a week when nobody knows,
    /// so a theme whose dawn comes in the last minutes never brings it on a guess; with no limit it is a week too.
    @Test func aResetNobodyKnowsIsAWeekAwaySoNoDawnComesOnAGuess() {
        var signals = SceneSignals()
        #expect(Self.value(.reset, signals) == SceneSignals.longestReset)
        signals.limitedSince = Self.ago(60)
        #expect(Self.value(.reset, signals) == SceneSignals.longestReset)
        signals.limitResetAt = Self.now.addingTimeInterval(45 * 60)
        #expect(Self.value(.reset, signals) == 45)
    }

    /// Once the reset has passed and the session still rests, the dawn has come and stays: nothing, not a week.
    @Test func aResetThatHasPassedStaysAtNothingWhileTheSessionStillRests() {
        var signals = SceneSignals()
        signals.limitedSince = Self.ago(3600)
        signals.limitResetAt = Self.ago(60)
        #expect(Self.value(.reset, signals) == 0)
    }

    /// A stamp after now (a clock set back, a stamp kept across a restart) is no quiet at all, and a reset ahead of
    /// now never gives a negative quiet or reset.
    @Test func aStampAfterNowIsNoQuietAndNoNegativeReset() {
        var signals = SceneSignals()
        signals.quietSince = Self.now.addingTimeInterval(600)
        #expect(Self.value(.quiet, signals) == 0)
        signals.quietSince = Self.ago(5 * 60)
        #expect(Self.value(.quiet, signals) == 5)
        signals.limitedSince = Self.now.addingTimeInterval(600)
        signals.limitResetAt = Self.now.addingTimeInterval(30 * 60)
        #expect(Self.value(.reset, signals) == 30)
        signals.limitResetAt = Self.ago(10)
        #expect(Self.value(.reset, signals) == 0)
    }

    /// The world's bodies are read where they stand over the earth at the moment, the stars' longitude and the season
    /// with them.
    @Test func theWorldsBodiesReadTheirSubpoints() {
        let signals = SceneSignals()
        let sun = Astro.sunSubpoint(at: Self.now), moon = Astro.moonSubpoint(at: Self.now)
        #expect(Self.value(.sunLatitude, signals) == sun.latitude)
        #expect(Self.value(.sunLongitude, signals) == sun.longitude)
        #expect(Self.value(.moonLatitude, signals) == moon.latitude)
        #expect(Self.value(.moonLongitude, signals) == moon.longitude)
        #expect(Self.value(.starsLongitude, signals) == Astro.starsLongitude(at: Self.now))
        #expect(Self.value(.season, signals) == Astro.eclipticLongitude(at: Self.now))
        // None of them is the nothing a number the engine did not work out would read.
        for number in [GlyphNumber.sunLatitude, .sunLongitude, .moonLatitude, .moonLongitude, .starsLongitude, .season] {
            #expect(Self.value(number, signals) != 0, "\(number)")
        }
    }

    @Test func thePlaceIsWhereTheWorldIsSeenFrom() {
        var world = Self.world()
        world.place = Astro.stockholm
        #expect(Self.value(.placeLatitude, SceneSignals(), world: world) == 59.3293)
        #expect(Self.value(.placeLongitude, SceneSignals(), world: world) == 18.0686)
    }

    /// The sun seen from the place is made from the world's sun as the moon's bearing and elevation are from the moon:
    /// the bearing nothing where it stands highest, on either side of the equator.
    @Test func theSunSeenFromThePlaceIsMadeAsTheMoonIs() {
        let signals = SceneSignals()
        for (azimuth, elevation, latitude) in [(180.0, 54.0, 59.0), (135, 20, 59), (0, 70, -34), (315, -10, -34)] {
            var world = Self.world(moon: elevation, azimuth: azimuth, latitude: latitude)
            world.sun = SkyPosition(elevation: elevation, azimuth: azimuth)
            #expect(Self.value(.sunBearing, signals, world: world) == Self.value(.moonBearing, signals, world: world))
            #expect(Self.value(.sunElevation, signals, world: world) == elevation)
        }
        var world = Self.world(latitude: 59)
        world.sun = SkyPosition(elevation: 30, azimuth: 135)
        #expect(Self.value(.sunBearing, signals, world: world) == -45)
    }

    @Test func kpReadsTheFeedsAndNoughtWithoutOne() {
        var world = Self.world()
        world.kp = 4.33
        #expect(Self.value(.kp, SceneSignals(), world: world) == 4.33)
        world.kp = nil
        #expect(Self.value(.kp, SceneSignals(), world: world) == 0)
    }

    /// Each satellite's numbers are where the snapshot has it over the earth.
    @Test func aSatelliteReadsItsSubpointAndItsAtomHolds() {
        var world = Self.world()
        world.satellites = [
            .iss: Subpoint(latitude: 51.2, longitude: -120.5), .hubble: Subpoint(latitude: -28.1, longitude: 33),
            .tiangong: Subpoint(latitude: 40.9, longitude: 179.5),
        ]
        let signals = SceneSignals()
        #expect(Self.value(.issLatitude, signals, world: world) == 51.2)
        #expect(Self.value(.issLongitude, signals, world: world) == -120.5)
        #expect(Self.value(.hubbleLatitude, signals, world: world) == -28.1)
        #expect(Self.value(.hubbleLongitude, signals, world: world) == 33)
        #expect(Self.value(.tiangongLatitude, signals, world: world) == 40.9)
        #expect(Self.value(.tiangongLongitude, signals, world: world) == 179.5)
    }

    /// A satellite the snapshot does not have reads nought in both its numbers, beside one that it has.
    @Test func withoutElementsItsAtomDoesNotHoldAndItsNumbersAreNought() {
        var world = Self.world()
        world.satellites = [.hubble: Subpoint(latitude: -28.1, longitude: 33)]
        let signals = SceneSignals()
        for number in [GlyphNumber.issLatitude, .issLongitude, .tiangongLatitude, .tiangongLongitude] {
            #expect(Self.value(number, signals, world: world) == 0, "\(number)")
        }
        #expect(Self.value(.hubbleLatitude, signals, world: world) == -28.1)
    }

    /// Each planet's numbers are where it stands in the zenith at the moment, and the studio pins them by their names.
    @Test func thePlanetsNumbersAreTheirSubpoints() {
        let signals = SceneSignals()
        let pairs: [(Planet, GlyphNumber, GlyphNumber)] = [
            (.mercury, .mercuryLatitude, .mercuryLongitude), (.venus, .venusLatitude, .venusLongitude),
            (.mars, .marsLatitude, .marsLongitude), (.jupiter, .jupiterLatitude, .jupiterLongitude),
            (.saturn, .saturnLatitude, .saturnLongitude),
        ]
        for (planet, latitude, longitude) in pairs {
            let sub = Planets.subpoint(planet, at: Self.now)
            #expect(Self.value(latitude, signals) == sub.latitude, "\(planet)")
            #expect(Self.value(longitude, signals) == sub.longitude, "\(planet)")
            // Neither is the nothing a number the engine did not work out would read.
            #expect(Self.value(latitude, signals) != 0 && Self.value(longitude, signals) != 0, "\(planet)")
            #expect(latitude.isWorlds && longitude.isWorlds, "\(planet)")
        }
        let parsed = try? SceneSignals.parse("marsLatitude=-12.5,saturnLongitude=170", now: Self.now)
        #expect(parsed != nil, "the studio's words are taken")
        let conditions = GlyphConditions(world: Self.world(), signals: parsed ?? SceneSignals(), at: Self.now)
        #expect(conditions.number(.marsLatitude) == -12.5)
        #expect(conditions.number(.saturnLongitude) == 170)
    }

    /// The studio pins a satellite's place by its numbers' names, over a world without it.
    @Test func aSatellitesPlaceAndAtomArePinned() {
        let parsed = try? SceneSignals.parse("iss,issLatitude=51.6,issLongitude=18", now: Self.now)
        #expect(parsed != nil, "the studio's words are taken")
        let signals = parsed ?? SceneSignals()
        let conditions = GlyphConditions(world: Self.world(), signals: signals, at: Self.now)
        #expect(conditions.number(.issLatitude) == 51.6)
        #expect(conditions.number(.issLongitude) == 18)
        #expect(conditions.number(.hubbleLatitude) == 0)
    }
}
