import Foundation
import Testing
@testable import CozyCore

@Suite struct RimFollowerTests {
    @Test func firstValueIsAlwaysSet() {
        var rim = RimFollower()
        #expect(rim.update(wanted: 0.9, at: 0) == 0.9)
    }

    @Test func roundsToFiveHundredths() {
        var rim = RimFollower()
        #expect(rim.update(wanted: 0.437, at: 0) == 0.45)
    }

    @Test func waitsAMinuteBetweenChanges() {
        var rim = RimFollower()
        #expect(rim.update(wanted: 0.9, at: 0) == 0.9)
        #expect(rim.update(wanted: 0.5, at: 30) == nil)
        #expect(rim.update(wanted: 0.5, at: 60) == 0.5)
    }

    @Test func aNewScenesRimIsSetAtOnce() {
        var rim = RimFollower()
        #expect(rim.update(wanted: 0.9, at: 0) == 0.9)
        #expect(rim.update(wanted: 0.5, at: 10) == nil)
        rim.restart()
        #expect(rim.update(wanted: 0.5, at: 11) == 0.5)
    }

    @Test func aMinuteBackCountsToo() {
        // The scene's day, which the remote's `at` can move back.
        var rim = RimFollower()
        #expect(rim.update(wanted: 0.9, at: 10_000) == 0.9)
        #expect(rim.update(wanted: 0.2, at: 9_970) == nil)
        #expect(rim.update(wanted: 0.2, at: 3_600) == 0.2)
    }

    @Test func sameRoundedValueIsLeftAlone() {
        var rim = RimFollower()
        #expect(rim.update(wanted: 0.9, at: 0) == 0.9)
        #expect(rim.update(wanted: 0.91, at: 120) == nil)
    }
}
