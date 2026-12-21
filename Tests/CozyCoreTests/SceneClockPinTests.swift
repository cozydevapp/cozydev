import Foundation
import Testing
@testable import CozyCore

private let utc: Calendar = {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    return utc
}()

/// The scene's clock as the environment pins it, read once when the app starts.
@Suite struct SceneClockPinTests {
    /// A date pins the clock at its moment whatever the hour says and whenever it is asked.
    @Test func aPinnedDateSupersedesAnHour() {
        let pin = SceneClockPin(environment: ["COZYDEV_SCENE_DATE": "2026-12-13T07:30:00+01:00", "COZYDEV_SCENE_HOUR": "23"])
        #expect(pin.date == Date(timeIntervalSince1970: 1_797_143_400))
        #expect(pin.moment(now: Date(timeIntervalSince1970: 0), calendar: utc) == Date(timeIntervalSince1970: 1_797_143_400))
    }

    /// The hour alone means today at that hour, so a pinned evening stays an evening as the days pass.
    @Test func aPinnedHourIsTodayAtThatHourAndMovesWithTheDay() {
        let pin = SceneClockPin(environment: ["COZYDEV_SCENE_HOUR": "23"])
        #expect(pin.moment(now: Date(timeIntervalSince1970: 1_797_156_000), calendar: utc) == Date(timeIntervalSince1970: 1_797_202_800))
        #expect(pin.moment(now: Date(timeIntervalSince1970: 1_797_242_400), calendar: utc) == Date(timeIntervalSince1970: 1_797_289_200))
    }

    @Test func anInvalidDateOrHourLeavesTheClock() {
        #expect(SceneClockPin(environment: [:]).moment(now: Date(), calendar: utc) == nil)
        #expect(SceneClockPin(environment: ["COZYDEV_SCENE_DATE": "x", "COZYDEV_SCENE_HOUR": "25"]).moment(now: Date(), calendar: utc) == nil)
        // An invalid date with a valid hour is the hour, as before.
        let hourOnly = SceneClockPin(environment: ["COZYDEV_SCENE_DATE": "x", "COZYDEV_SCENE_HOUR": "13"])
        #expect(hourOnly.moment(now: Date(timeIntervalSince1970: 1_797_156_000), calendar: utc) == Date(timeIntervalSince1970: 1_797_166_800))
    }

    /// With the developer's switch, a pinned date runs at its lapse from the moment the pin was made: 4 320 world
    /// seconds a wall second take noon to 13:12 in one second.
    @Test func aPinnedDayRunsAtItsLapse() {
        let pin = SceneClockPin(environment: [
            "COZYDEV_DEV": "1", "COZYDEV_SCENE_DATE": "2026-12-21T12:00:00Z", "COZYDEV_SCENE_LAPSE": "4320",
        ])
        #expect(pin.lapse == 4320)
        let made = Date(timeIntervalSince1970: 1_000)
        let noon = Date(timeIntervalSince1970: 1_797_854_400)
        #expect(pin.moment(now: made, calendar: utc, since: made) == noon)
        #expect(pin.moment(now: made.addingTimeInterval(1), calendar: utc, since: made) == noon.addingTimeInterval(72 * 60))
    }

    /// A lapse is read only with the developer's switch and a pinned date: without the date, or without the switch,
    /// the pinned moment stands as before.
    @Test func aLapseWithoutThePinIsNotRead() {
        let made = Date(timeIntervalSince1970: 1_000), later = made.addingTimeInterval(1)
        let hourOnly = SceneClockPin(environment: ["COZYDEV_DEV": "1", "COZYDEV_SCENE_HOUR": "12", "COZYDEV_SCENE_LAPSE": "4320"])
        #expect(hourOnly.lapse == 1)
        #expect(hourOnly.moment(now: later, calendar: utc, since: made) == hourOnly.moment(now: later, calendar: utc))
        let released = SceneClockPin(environment: ["COZYDEV_SCENE_DATE": "2026-12-21T12:00:00Z", "COZYDEV_SCENE_LAPSE": "4320"])
        #expect(released.lapse == 1)
        #expect(released.moment(now: later, calendar: utc, since: made) == Date(timeIntervalSince1970: 1_797_854_400))
        let outside = SceneClockPin(environment: [
            "COZYDEV_DEV": "1", "COZYDEV_SCENE_DATE": "2026-12-21T12:00:00Z", "COZYDEV_SCENE_LAPSE": "0",
        ])
        #expect(outside.lapse == 1)
    }
}
