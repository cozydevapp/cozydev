import Testing
import Foundation
@testable import CozyCore

@Suite struct FrameScheduleTests {
    private func schedule(_ c: [LayerCadence], origin: TimeInterval = 1000) -> FrameSchedule {
        FrameSchedule(cadences: c, origin: origin)
    }

    @Test func linkRateFollowsTheFastestCommonTick() {
        #expect(schedule([.everyTicks(1), .everyTicks(3)]).linkRate() == 24)
        #expect(schedule([.everyTicks(2), .everyTicks(3)]).linkRate() == 24)
        #expect(schedule([.everyTicks(2), .everyTicks(6)]).linkRate() == 12)
        #expect(schedule([.everyTicks(48), .everyTicks(1440)]).linkRate() == 1)
        #expect(schedule([.onChange]).linkRate() == nil)
    }

    @Test func oneSecondOfTicks() {
        var s = schedule([.everyTicks(1), .everyTicks(2), .everyTicks(6), .everyTicks(48), .onChange])
        var counts = [0, 0, 0, 0, 0]
        for k in 0..<24 {
            let t = 1000 + Double(k) / 24
            let due = s.layersDue(at: t, moving: true)
            for i in due { counts[i] += 1 }
            s.didDraw(due, at: t)
        }
        #expect(counts == [24, 12, 4, 1, 1])
    }

    @Test func sixtyHertzTicksKeepTheCadences() {
        var s = schedule([.everyTicks(1), .everyTicks(3)])
        var counts = [0, 0]
        for k in 0..<600 {
            let jitter = (k % 2 == 0 ? 1 : -1) * 0.0003
            let t = 1000 + Double(k) / 60 + jitter
            let due = s.layersDue(at: t, moving: true)
            for i in due { counts[i] += 1 }
            s.didDraw(due, at: t)
        }
        #expect(abs(counts[0] - 240) <= 1)
        #expect(abs(counts[1] - 80) <= 1)
    }

    @Test func longGapDrawsEachLayerOnce() {
        var s = schedule([.everyTicks(1), .everyTicks(3)])
        s.didDraw(s.layersDue(at: 1000, moving: true), at: 1000)
        let late = 1000 + 3600.0
        #expect(s.layersDue(at: late, moving: true) == [0, 1])
        s.didDraw([0, 1], at: late)
        #expect(s.layersDue(at: late + 1.0 / 24, moving: true) == [0])
    }

    @Test func stillRedrawsOnceAMinute() {
        var s = schedule([.everyTicks(1), .onChange])
        #expect(s.layersDue(at: 1000, moving: false) == [0, 1])
        s.didDraw([0, 1], at: 1000)
        #expect(s.layersDue(at: 1059, moving: false) == [])
        #expect(s.layersDue(at: 1060, moving: false) == [0])
        #expect(s.nextStillRedraw(after: 1001) == 1060)
        #expect(schedule([.onChange]).nextStillRedraw(after: 1001) == nil)
    }

    @Test func invalidateAllRedrawsEverythingOnce() {
        var s = schedule([.everyTicks(48), .onChange])
        s.didDraw([0, 1], at: 1000)
        #expect(s.layersDue(at: 1000.5, moving: true) == [])
        s.invalidateAll()
        #expect(s.layersDue(at: 1000.5, moving: true) == [0, 1])
        s.didDraw([0, 1], at: 1000.5)
        #expect(s.layersDue(at: 1000.5, moving: true) == [])
    }

    @Test func invalidateRedrawsOnlyThoseLayers() {
        var s = schedule([.everyTicks(48), .onChange, .everyTicks(1440)])
        s.didDraw([0, 1, 2], at: 1000)
        s.invalidate([1, 2, 7])
        #expect(s.layersDue(at: 1000.5, moving: true) == [1, 2])
        s.didDraw([1, 2], at: 1000.5)
        #expect(s.layersDue(at: 1000.5, moving: true) == [])
    }

    /// An on-change layer is looked at with every frame that draws anything, so its revision can say it changed (a
    /// plates layer's palette steps with the day, an item shows as the man comes to its place); moving, that is every
    /// due tick, and still, once a minute. It is never due by itself.
    @Test func onChangeLayersAreLookedAtWithEveryFrame() {
        var s = schedule([.everyTicks(1), .onChange, .everyTicks(48)])
        #expect(s.layersToLook(at: 1000, moving: true) == [0, 1, 2])
        s.didDraw([0, 1, 2], at: 1000)
        #expect(s.layersDue(at: 1000 + 1.0 / 24, moving: true) == [0])
        #expect(s.layersToLook(at: 1000 + 1.0 / 24, moving: true) == [0, 1])
        s.didDraw([0, 1], at: 1000 + 1.0 / 24)
        #expect(s.layersToLook(at: 1000 + 2.0 / 24, moving: true) == [0, 1])
        var still = schedule([.everyTicks(1), .onChange])
        still.didDraw([0, 1], at: 1000)
        #expect(still.layersToLook(at: 1030, moving: false) == [])
        #expect(still.layersToLook(at: 1060, moving: false) == [0, 1])
        // With nothing else due, an on-change layer is looked at only when invalidated.
        var alone = schedule([.onChange])
        #expect(alone.layersToLook(at: 1000, moving: true) == [0])
        alone.didDraw([0], at: 1000)
        #expect(alone.layersToLook(at: 1001, moving: true) == [])
    }

    @Test func onlyTheManIsDue() {
        // 0 sky, 1 sea, 2 plates on change, 3 the man, 4 the lantern every 2 s.
        var s = schedule([.everyTicks(48), .everyTicks(1), .onChange, .everyTicks(1), .everyTicks(48)])
        s.didDraw([0, 1, 2, 3, 4], at: 1000)
        #expect(s.layersDue(at: 1000 + 1.0 / 24, moving: true, only: [3]) == [3])
        #expect(s.layersDue(at: 1000 + 2, moving: true, only: [3]) == [3])
        s.didDraw([3], at: 1000 + 2)
        // The rest are due as in still: once a minute, with the man.
        #expect(s.layersDue(at: 1060, moving: true, only: [3]) == [0, 1, 3, 4])
        // An invalidated layer holds undefined bytes and is due whatever moves.
        s.didDraw([0, 1, 2, 3, 4], at: 1060)
        s.invalidate([1])
        #expect(s.layersDue(at: 1060 + 1.0 / 24, moving: true, only: [3]) == [1, 3])
        // Without `only`, every layer moves as before.
        #expect(s.layersDue(at: 1060 + 2, moving: true, only: nil) == [0, 1, 3, 4])
    }

    /// In the alarm the layers that follow the man are looked at with each of his frames, as an on-change layer is,
    /// so one is drawn on the tick its revision changes (a door he opens, the lantern's beam) and one whose revision
    /// stands is not drawn at all. Every other layer, on-change ones too, is looked at as in still, once a minute.
    @Test func theAlarmLooksAtTheLayersThatFollowTheMan() {
        // 0 sky, 1 beam, 2 plates on change, 3 the man, 4 props, 5 a plates layer with a door, on change.
        var s = schedule([.everyTicks(240), .everyTicks(1), .onChange, .everyTicks(1), .everyTicks(1), .onChange])
        var revisions = LayerRevisions(count: 6)
        s.didDraw([0, 1, 2, 3, 4, 5], at: 1000)
        revisions.didDraw([0, 1, 2, 3, 4, 5], revisions: [10, 11, 12, 13, 14, 15])

        let t = 1000 + 1.0 / 24
        let looked = s.layersToLook(at: t, moving: true, only: [3], follows: [1, 4, 5])
        #expect(looked == [1, 3, 4, 5])
        // The man moved and the props' door swung; the beam and the door plates stand.
        let marks: [Int?] = [11, 23, 24, 15]
        #expect(revisions.toDraw(due: looked, revisions: marks) == [3, 4])
        s.didDraw(looked, at: t)
        // On the minute the rest is looked at too, as in still.
        #expect(s.layersToLook(at: 1060, moving: true, only: [3], follows: [1, 4, 5]) == [0, 1, 2, 3, 4, 5])
        // Nothing is looked at between the man's ticks.
        var slow = schedule([.everyTicks(240), .everyTicks(3), .everyTicks(1)])
        slow.didDraw([0, 1, 2], at: 1000)
        #expect(slow.layersToLook(at: t, moving: true, only: [1], follows: [2]) == [])
        #expect(slow.layersToLook(at: 1000 + 3.0 / 24, moving: true, only: [1], follows: [2]) == [1, 2])
        // Outside the alarm nothing follows.
        #expect(s.layersToLook(at: 1000 + 2.0 / 24, moving: false, follows: [1, 4, 5]) == [])
        #expect(s.layersToLook(at: 1000 + 2.0 / 24, moving: true, follows: [1, 4, 5]) == [1, 2, 3, 4, 5])
    }

    @Test func linkRateOfOnlyTheseLayers() {
        let s = schedule([.everyTicks(1), .onChange, .everyTicks(3), .everyTicks(48)])
        #expect(s.linkRate(only: [2]) == 8)
        #expect(s.linkRate(only: [0, 3]) == 24)
        #expect(s.linkRate(only: [1]) == nil)
        #expect(s.linkRate(only: []) == nil)
        #expect(s.linkRate(only: nil) == 24)
    }

    /// In the alarm a layer that reads the lantern but does not otherwise follow the man (Lighthouse's sea, its glow on the
    /// lens) is looked at on the tick the lantern changes, and not on the ticks between.
    @Test func lanternReadersAreLookedAtWhenTheLanternChanges() {
        var watch = LanternWatch()
        // The first tick looks, since the lantern may have changed while the scene stood still.
        #expect(watch.readers([7], lantern: 1) == [7])
        #expect(watch.readers([7], lantern: 1) == [])
        #expect(watch.readers([7], lantern: 1) == [])
        // Lit, urgent, off: each change is looked at once.
        #expect(watch.readers([7], lantern: 2) == [7])
        #expect(watch.readers([7], lantern: 2) == [])
        #expect(watch.readers([7], lantern: nil) == [7])
        #expect(watch.readers([7], lantern: nil) == [])
        // With no reader there is nothing to look at, and the change is still noted.
        #expect(watch.readers([], lantern: 3) == [])
        #expect(watch.readers([7], lantern: 3) == [])
        #expect(watch.readers([2, 7], lantern: 4) == [2, 7])
    }

    /// A cadence counts ticks of a day at real speed. With the day x times as fast (the remote's `speed`), a layer is
    /// redrawn every n / x ticks, at least every tick, so the sky keeps in step with the clouds and the sea that are
    /// drawn every tick; an on-change layer stays on change, and at real speed or slower nothing changes.
    @Test func cadencesKeepToTheDaysSpeed() {
        #expect(LayerCadence.everyTicks(240).atDaySpeed(1) == .everyTicks(240))
        #expect(LayerCadence.everyTicks(240).atDaySpeed(0.5) == .everyTicks(240))
        #expect(LayerCadence.everyTicks(240).atDaySpeed(10) == .everyTicks(24))
        #expect(LayerCadence.everyTicks(240).atDaySpeed(1800) == .everyTicks(1))
        #expect(LayerCadence.everyTicks(24).atDaySpeed(5) == .everyTicks(4))
        #expect(LayerCadence.everyTicks(1).atDaySpeed(1800) == .everyTicks(1))
        #expect(LayerCadence.onChange.atDaySpeed(1800) == .onChange)
        #expect(LayerCadence.everyTicks(240).atDaySpeed(.nan) == .everyTicks(240))
    }
}
