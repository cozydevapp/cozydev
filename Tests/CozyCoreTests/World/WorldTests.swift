import Foundation
import Testing
@testable import CozyCore

private var stockholm: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
    return calendar
}

private func utc(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
}

private func inputs(_ weather: Weather?, at: Date? = nil) -> WorldInputs {
    var i = WorldInputs()
    i.weather = weather
    i.weatherAt = at
    return i
}

private func windy(_ wind: Double) -> WorldInputs {
    inputs(Weather(temperature: 10, code: 0, cloudCover: 0, wind: wind))
}

private func snap(_ tracker: inout WorldTracker, _ i: WorldInputs, _ date: Date, themes: [SlotSchedule] = [])
    -> WorldSnapshot
{
    tracker.snapshot(i, at: date, calendar: stockholm, themeSchedules: themes)
}

private let noon = utc(2026, 6, 10, 10)
private let night = utc(2026, 12, 10, 22)

@Test func noWeatherIsClearAndCalm() {
    var t = WorldTracker()
    let s = snap(&t, inputs(nil), noon)
    #expect(s.sky == .clear)
    #expect(s.greyness == 0)
    #expect(s.cover == 0.3)
    #expect(s.wind == 3)
    #expect(s.temperature == 10)
    #expect(s.precipitation == 0)
}

@Test func staleWeatherTurnsClear() {
    let rainy = Weather(temperature: 4, code: 63, cloudCover: 90, wind: 5)
    var t = WorldTracker()
    let stale = snap(&t, inputs(rainy, at: noon.addingTimeInterval(-(6 * 3600 + 1))), noon)
    #expect(stale.sky == .clear)
    #expect(stale.wind == 3)
    var u = WorldTracker()
    let kept = snap(&u, inputs(rainy, at: noon.addingTimeInterval(-(5 * 3600 + 59 * 60))), noon)
    #expect(kept.sky == .rain)
    #expect(kept.precipitation == 2)
}

@Test func windFadesOverSixSeconds() {
    var t = WorldTracker()
    _ = snap(&t, windy(4), noon)
    let change = noon.addingTimeInterval(1)
    #expect(snap(&t, windy(12), change).wind == 4)
    #expect(abs(snap(&t, windy(12), change.addingTimeInterval(3)).wind - 8) < 1e-9)
    #expect(abs(snap(&t, windy(12), change.addingTimeInterval(6)).wind - 12) < 1e-9)
}

@Test func stormFadesInOverThreeSeconds() {
    var t = WorldTracker()
    _ = snap(&t, windy(3), noon)
    let arrive = noon.addingTimeInterval(1)
    let a = snap(&t, windy(9.2), arrive)
    #expect(a.stormAmount == 0)
    #expect(a.storm)
    let b = snap(&t, windy(9.2), arrive.addingTimeInterval(1.5))
    #expect(abs(b.stormAmount - 0.5) < 1e-9)
    let c = snap(&t, windy(9.2), arrive.addingTimeInterval(3))
    #expect(abs(c.stormAmount - 1) < 1e-9)
    // The storm holds at 8 (rounded) and goes under it.
    var u = WorldTracker()
    _ = snap(&u, windy(9), noon)
    #expect(snap(&u, windy(8.2), noon.addingTimeInterval(1)).storm)
    #expect(!snap(&u, windy(7.7), noon.addingTimeInterval(2)).storm)
}

@Test func sleepFinishesFades() {
    var t = WorldTracker()
    _ = snap(&t, windy(3), noon)
    _ = snap(&t, windy(10), noon.addingTimeInterval(1))
    let later = snap(&t, windy(10), noon.addingTimeInterval(1 + 2 * 3600))
    #expect(later.wind == 10)
    #expect(later.stormAmount == 1)
    // A change that arrives after a sleep is finished at once too.
    var u = WorldTracker()
    _ = snap(&u, windy(3), noon)
    let after = snap(&u, windy(10), noon.addingTimeInterval(7200))
    #expect(after.wind == 10)
    #expect(after.stormAmount == 1)
}

/// A clock moved back, as the remote's `at` moves the scene's day, finishes the fades as a sleep does: the wind and
/// the storm are the weather's at once, not the wind from before the change until the clock passes it again.
@Test func aClockMovedBackFinishesFades() {
    var t = WorldTracker()
    _ = snap(&t, windy(3), noon)
    _ = snap(&t, windy(14), noon.addingTimeInterval(1))
    let earlier = snap(&t, windy(14), noon.addingTimeInterval(-3600))
    #expect(earlier.wind == 14)
    #expect(earlier.storm)
    #expect(earlier.stormAmount == 1)
    // A change after the step back fades from there as usual.
    let back = noon.addingTimeInterval(-3600)
    #expect(snap(&t, windy(4), back.addingTimeInterval(1)).wind == 14)
    #expect(abs(snap(&t, windy(4), back.addingTimeInterval(4)).wind - 9) < 1e-9)
    // A step back within a tick, as a wall clock may be slewed, is no jump: the fade goes on where it was.
    var u = WorldTracker()
    _ = snap(&u, windy(4), noon)
    _ = snap(&u, windy(12), noon.addingTimeInterval(1))
    #expect(abs(snap(&u, windy(12), noon.addingTimeInterval(4)).wind - 8) < 1e-9)
    #expect(abs(snap(&u, windy(12), noon.addingTimeInterval(3.99)).wind - 8 + 0.01 * 8 / 6) < 1e-6)
}

/// `COZYDEV_WEATHER` with `COZYDEV_SCENE_DATE` on an evening set in the morning: the weather is fresh at the pinned
/// moment, so the evening shows it.
@Test func aGivenWeatherIsFreshAtThePinnedMoment() {
    let rain = Weather(temperature: 4, code: 63, cloudCover: 90, wind: 11)
    let evening = noon.addingTimeInterval(9 * 3600)
    var feed = inputs(nil)
    feed.kp = 1
    let given = feed.overridden(weather: rain, kp: 6, freshAt: evening)
    #expect(given.weather == rain && given.weatherAt == evening && given.kp == 6)
    var t = WorldTracker()
    let shown = snap(&t, given, evening)
    #expect(shown.sky == .rain && shown.wind == 11)
    // Nothing given leaves the feed's inputs as they are.
    #expect(feed.overridden(weather: nil, kp: nil, freshAt: evening) == feed)
}

@Test func auroraOnlyAtNight() {
    var i = inputs(Weather(temperature: 0, code: 0, cloudCover: 0, wind: 2))
    i.kp = 7
    var t = WorldTracker()
    #expect(snap(&t, i, noon).aurora == 0)
    let clear = snap(&t, i, night).aurora
    #expect(clear > 0.5)
    var j = i
    j.weather = Weather(temperature: 0, code: 3, cloudCover: 100, wind: 2)
    var u = WorldTracker()
    #expect(snap(&u, j, night).aurora < clear)
}

@Test func themeEventsJoinEngineEvents() {
    let theme = SlotSchedule(
        kind: "dolphin", salt: 7, slotSeconds: 60, chance: 1, seconds: 30, when: EventCondition())
    var t = WorldTracker()
    var seen = 0
    for s in 0..<60 {
        let snapshot = snap(&t, inputs(nil), noon.addingTimeInterval(Double(s)), themes: [theme])
        if snapshot.events.contains(where: { $0.kind == "dolphin" }) { seen += 1 }
    }
    #expect(seen > 0)
    var u = WorldTracker()
    for s in 0..<60 {
        #expect(!snap(&u, inputs(nil), noon.addingTimeInterval(Double(s))).events.contains { $0.kind == "dolphin" })
    }
}

@Test func fullMoonNeedsMoonUp() {
    var t = WorldTracker()
    let up = snap(&t, inputs(nil), utc(2026, 10, 26, 4))
    #expect(up.moon.illumination > 0.95)
    #expect(up.moon.position.elevation > 0)
    #expect(up.fullMoon)
    // Twelve hours later the moon is under the horizon.
    let down = snap(&t, inputs(nil), utc(2026, 10, 26, 10))
    #expect(down.moon.illumination > 0.9)
    #expect(down.moon.position.elevation < 0)
    #expect(!down.fullMoon)
}

/// The hours in which he yawns: from midnight until he goes to bed at three, by the snapshot's calendar.
@Test func lateNightIsMidnightToThree() {
    var t = WorldTracker()
    // Stockholm is an hour ahead of UTC in December.
    #expect(!snap(&t, inputs(nil), utc(2026, 12, 10, 22, 59)).lateNight)
    #expect(snap(&t, inputs(nil), utc(2026, 12, 10, 23, 0)).lateNight)
    #expect(snap(&t, inputs(nil), utc(2026, 12, 11, 0, 30)).lateNight)
    let last = snap(&t, inputs(nil), utc(2026, 12, 11, 1, 59))
    #expect(last.lateNight && last.activity == .nightOwl)
    let three = snap(&t, inputs(nil), utc(2026, 12, 11, 2, 0))
    #expect(!three.lateNight && three.activity == .sleep)
    #expect(!snap(&t, inputs(nil), noon).lateNight)
}

/// The snapshot places a satellite only from elements an orbit can have and no older than three days: the station from
/// fresh elements is there, Hubble from four-day-old ones and Tiangong from elements no orbit has are not.
@Test func theSnapshotHoldsOnlySatellitesWithFreshElements() {
    let fresh = OrbitElements(
        epoch: noon.addingTimeInterval(-3600), meanMotion: 15.49, eccentricity: 0.0007, inclination: 51.63,
        raOfAscNode: 21.6, argOfPericenter: 302.9, meanAnomaly: 57.1, meanMotionDot: 7.8e-5)
    var stale = fresh
    stale.epoch = noon.addingTimeInterval(-4 * 86_400)
    var lying = fresh
    lying.eccentricity = 0.5
    var i = inputs(nil)
    i.satellites = [.iss: fresh, .hubble: stale, .tiangong: lying]
    var t = WorldTracker()
    let s = snap(&t, i, noon)
    #expect(Array(s.satellites.keys) == [.iss])
    #expect(s.satellites[.iss] == ISSOrbit.subpoint(fresh, at: noon))
    #expect(s.satellites[.iss] != nil)
    // Without elements, none is there.
    var u = WorldTracker()
    #expect(snap(&u, inputs(nil), noon).satellites.isEmpty)
}
