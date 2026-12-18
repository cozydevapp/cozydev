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
}
