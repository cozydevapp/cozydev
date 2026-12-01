import Foundation
import Testing
@testable import CozyCore

/// One window's count of the garden: what stands, what rises and what waits for him.
@Suite struct GardenTallyTests {
    /// A moment on the wall clock; the tests count seconds from it.
    static let d = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// A sprout of two frames, a quarter of a second each: `OwnScripts.conjureSprout` in all.
    static let frameSeconds = 0.25, frames = 2

    /// A tally that has seen `commits` standing at `d`.
    static func tally(_ commits: Int) -> GardenTally {
        var tally = GardenTally()
        tally.see(commits: commits, up: nil, commitAt: nil, at: d)
        return tally
    }

    /// When the tally's rising has settled.
    static func end(_ tally: GardenTally) -> TimeInterval {
        tally.show?.settledAt(frameSeconds: frameSeconds, frames: frames) ?? .nan
    }

    @Test func nothingIsShownBeforeACountIsSeen() {
        var tally = GardenTally()
        #expect(tally.show == nil)
        #expect(tally.waiting == 0)
        #expect(!tally.wantsHim(at: Self.d))
        #expect(!tally.waitedOut(at: Self.d))
        tally.rise(at: 0, conjured: true)
        tally.settle(at: 10, frameSeconds: Self.frameSeconds, frames: Self.frames)
        tally.showAll()
        #expect(tally.show == nil)
    }

    @Test func theFirstCountStandsAsItIs() {
        var tally = GardenTally()
        tally.see(commits: 7, up: nil, commitAt: Self.d, at: Self.d)
        #expect(tally.show == GardenShow(up: 7))
        #expect(tally.waiting == 0)
        #expect(tally.waitingSince == nil)
        #expect(!tally.wantsHim(at: Self.d))
    }

    @Test func theSignalsCanSayFewerAreUp() {
        var tally = GardenTally()
        tally.see(commits: 12, up: 0, commitAt: Self.d, at: Self.d)
        #expect(tally.show?.up == 0)
        #expect(tally.waiting == 12)
        #expect(tally.waitingSince == Self.d)

        // What the signals say is held to the count.
        var more = GardenTally()
        more.see(commits: 3, up: 9, commitAt: nil, at: Self.d)
        #expect(more.show?.up == 3)
        #expect(more.waiting == 0)
        var fewer = GardenTally()
        fewer.see(commits: 3, up: -2, commitAt: nil, at: Self.d)
        #expect(fewer.show?.up == 0)
        #expect(fewer.waiting == 3)
    }

    @Test func aCommitWaits() {
        var tally = Self.tally(7)
        let now = Self.d + 30
        tally.see(commits: 8, up: nil, commitAt: now, at: now)
        #expect(tally.show == GardenShow(up: 7))
        #expect(tally.waiting == 1)
        #expect(tally.waitingSince == now)
        #expect(tally.wantsHim(at: now))
        #expect(!tally.waitedOut(at: now))
    }

    @Test func commitsWhileOthersWaitKeepTheOldestMoment() {
        var tally = Self.tally(7)
        tally.see(commits: 8, up: nil, commitAt: Self.d + 10, at: Self.d + 10)
        tally.see(commits: 10, up: nil, commitAt: Self.d + 50, at: Self.d + 50)
        #expect(tally.waiting == 3)
        #expect(tally.waitingSince == Self.d + 10)
        // The same count seen again changes nothing.
        tally.see(commits: 10, up: nil, commitAt: Self.d + 50, at: Self.d + 60)
        #expect(tally.waiting == 3)
        #expect(tally.waitingSince == Self.d + 10)
        // What the signals say is the first count's only.
        tally.see(commits: 10, up: 0, commitAt: Self.d + 50, at: Self.d + 70)
        #expect(tally.show == GardenShow(up: 7))
        #expect(tally.waiting == 3)
    }

    @Test func withinTenMinutesOfSettingOffHeIsNotWanted() {
        var tally = Self.tally(7)
        tally.setOff(at: Self.d)
        // The window is drawn all along, so the count is seen just before the commit too.
        tally.see(commits: 7, up: nil, commitAt: nil, at: Self.d + 598)
        tally.see(commits: 8, up: nil, commitAt: Self.d + 599, at: Self.d + 599)
        #expect(!tally.wantsHim(at: Self.d + 599))
        #expect(tally.wantsHim(at: Self.d + 600))
        // A clock that has gone back holds him up no longer than the wait does.
        #expect(tally.wantsHim(at: Self.d - 5))
        // The remote's conjure forgets the ten minutes.
        tally.forgetSetOff()
        #expect(tally.lastSetOff == nil)
        #expect(tally.wantsHim(at: Self.d + 599))
    }

    @Test func aWaitOfTwoMinutesIsWaitedOut() {
        var tally = Self.tally(7)
        tally.see(commits: 8, up: nil, commitAt: Self.d, at: Self.d)
        #expect(!tally.waitedOut(at: Self.d + 119))
        #expect(tally.waitedOut(at: Self.d + 120))

        // A clock that jumped: the commit has no moment, or one that is still to come.
        var unknown = Self.tally(7)
        unknown.see(commits: 8, up: nil, commitAt: nil, at: Self.d)
        #expect(unknown.waitingSince == nil)
        #expect(unknown.waitedOut(at: Self.d))

        var ahead = Self.tally(7)
        ahead.see(commits: 8, up: nil, commitAt: Self.d + 1.5, at: Self.d)
        #expect(ahead.waitedOut(at: Self.d))
        var barelyAhead = Self.tally(7)
        barelyAhead.see(commits: 8, up: nil, commitAt: Self.d + 0.5, at: Self.d)
        #expect(!barelyAhead.waitedOut(at: Self.d))

        // With nothing waiting nothing is waited out.
        #expect(!Self.tally(7).waitedOut(at: Self.d + 1000))
    }

    @Test func commitsWhileTheyRiseWaitForTheNextRise() {
        var tally = Self.tally(7)
        tally.see(commits: 10, up: nil, commitAt: Self.d + 1, at: Self.d + 1)
        tally.rise(at: 5, conjured: true)
        let three = GardenShow(up: 7, rising: .init(to: 10, since: 5, step: 0.3, conjured: true))
        #expect(tally.show == three)
        #expect(tally.waiting == 0)
        #expect(tally.waitingSince == nil)

        tally.see(commits: 11, up: nil, commitAt: Self.d + 2, at: Self.d + 2)
        #expect(tally.show == three)
        #expect(tally.waiting == 1)
        #expect(tally.waitingSince == Self.d + 2)

        // A rise before the three have settled changes nothing, and neither does settling too early.
        tally.rise(at: 5.5, conjured: false)
        tally.settle(at: Self.end(tally) - 0.01, frameSeconds: Self.frameSeconds, frames: Self.frames)
        tally.rise(at: 5.6, conjured: false)
        #expect(tally.show == three)
        #expect(tally.waiting == 1)

        let end = Self.end(tally)
        tally.settle(at: end, frameSeconds: Self.frameSeconds, frames: Self.frames)
        #expect(tally.show == GardenShow(up: 10))
        #expect(tally.waiting == 1)
        tally.rise(at: end, conjured: false)
        #expect(tally.show == GardenShow(up: 10, rising: .init(to: 11, since: end, step: 0.3, conjured: false)))
        #expect(tally.waiting == 0)
    }

    @Test func manyRiseWithAShorterStep() {
        var tally = GardenTally()
        tally.see(commits: 12, up: 0, commitAt: Self.d, at: Self.d)
        tally.rise(at: OwnScripts.conjureRiseAfter, conjured: true)
        #expect(tally.show?.rising?.to == 12)
        #expect(abs((tally.show?.rising?.step ?? 0) - 0.1) < 1e-9)
        #expect(abs(Self.end(tally) - OwnScripts.conjureArms) < 1e-9)
    }

    @Test func afterALongGapEverythingStands() {
        var tally = Self.tally(7)
        tally.see(commits: 12, up: nil, commitAt: Self.d + 91, at: Self.d + 121)
        #expect(tally.show == GardenShow(up: 12))
        #expect(tally.waiting == 0)
        #expect(tally.waitingSince == nil)

        var drawn = Self.tally(7)
        drawn.see(commits: 12, up: nil, commitAt: Self.d + 89, at: Self.d + 119)
        #expect(drawn.show == GardenShow(up: 7))
        #expect(drawn.waiting == 5)

        // What waited and what rose when the window was last drawn stand too, with no new count.
        var rising = Self.tally(7)
        rising.see(commits: 9, up: nil, commitAt: Self.d, at: Self.d)
        rising.rise(at: 5, conjured: true)
        rising.see(commits: 10, up: nil, commitAt: Self.d + 1, at: Self.d + 1)
        rising.see(commits: 10, up: nil, commitAt: Self.d + 1, at: Self.d + 200)
        #expect(rising.show == GardenShow(up: 10))
        #expect(rising.waiting == 0)
    }

    @Test func aCountThatFallsIsShownAtOnce() {
        var tally = Self.tally(10)
        tally.see(commits: 14, up: nil, commitAt: Self.d, at: Self.d)
        tally.rise(at: 5, conjured: true)
        tally.see(commits: 15, up: nil, commitAt: Self.d + 1, at: Self.d + 1)
        #expect(tally.show?.up == 10)
        #expect(tally.show?.rising?.to == 14)
        #expect(tally.waiting == 1)

        tally.see(commits: 2, up: nil, commitAt: nil, at: Self.d + 2)
        #expect(tally.show == GardenShow(up: 2, rising: nil))
        #expect(tally.waiting == 0)
        #expect(tally.waitingSince == nil)
        #expect(!tally.wantsHim(at: Self.d + 2))

        // A count under what was seen but over what stands is shown at once too.
        var between = Self.tally(10)
        between.see(commits: 14, up: nil, commitAt: Self.d, at: Self.d)
        between.rise(at: 5, conjured: true)
        between.see(commits: 12, up: nil, commitAt: nil, at: Self.d + 1)
        #expect(between.show == GardenShow(up: 12))
        #expect(between.waiting == 0)

        // A count under nothing is an empty garden.
        between.see(commits: -3, up: nil, commitAt: nil, at: Self.d + 2)
        #expect(between.show == GardenShow(up: 0))
    }

    @Test func pastTheFullGardenNothingWaits() {
        var full = Self.tally(24)
        full.see(commits: 30, up: nil, commitAt: Self.d, at: Self.d)
        #expect(full.show == GardenShow(up: 24))
        #expect(full.waiting == 0)
        #expect(!full.wantsHim(at: Self.d))

        var twenty = Self.tally(20)
        twenty.see(commits: 30, up: nil, commitAt: Self.d, at: Self.d)
        #expect(twenty.waiting == 4)

        // A first count past the full garden is a full garden.
        #expect(Self.tally(9_999).show == GardenShow(up: 24))
    }

    @Test func settlingMakesTheRisenStand() {
        var tally = Self.tally(7)
        tally.see(commits: 9, up: nil, commitAt: Self.d, at: Self.d)
        tally.sparks(since: 4.6)
        tally.rise(at: 5, conjured: true)
        // The second begins at 5.3 and has grown at 5.8.
        tally.settle(at: 5.79, frameSeconds: Self.frameSeconds, frames: Self.frames)
        #expect(tally.show?.up == 7)
        #expect(tally.show?.rising != nil)
        tally.settle(at: 5.81, frameSeconds: Self.frameSeconds, frames: Self.frames)
        // His gesture is his own: it lasts until it is said to be over.
        #expect(tally.show == GardenShow(up: 9, rising: nil, sparksSince: 4.6))
        tally.sparks(since: nil)
        #expect(tally.show == GardenShow(up: 9))
        // With nothing rising there is nothing to settle.
        tally.settle(at: 100, frameSeconds: Self.frameSeconds, frames: Self.frames)
        #expect(tally.show == GardenShow(up: 9))
    }

    /// A scene clock that is no number cannot hold a rising, or what waits behind it, for ever.
    @Test func aClockThatIsNoNumberHoldsNothingUp() {
        var tally = Self.tally(7)
        tally.see(commits: 9, up: nil, commitAt: Self.d, at: Self.d)
        tally.rise(at: .nan, conjured: true)
        #expect(tally.show == GardenShow(up: 9))
        #expect(tally.waiting == 0)

        tally.see(commits: 11, up: nil, commitAt: Self.d, at: Self.d)
        tally.rise(at: 5, conjured: true)
        tally.settle(at: .nan, frameSeconds: Self.frameSeconds, frames: Self.frames)
        #expect(tally.show == GardenShow(up: 11))
    }

    @Test func showAllStandsEverythingSeen() {
        var tally = Self.tally(7)
        tally.see(commits: 10, up: nil, commitAt: Self.d, at: Self.d)
        tally.rise(at: 5, conjured: true)
        tally.see(commits: 12, up: nil, commitAt: Self.d + 1, at: Self.d + 1)
        tally.showAll()
        #expect(tally.show == GardenShow(up: 12))
        #expect(tally.waiting == 0)
        #expect(tally.waitingSince == nil)
        #expect(!tally.wantsHim(at: Self.d + 1))

        var waiting = Self.tally(7)
        waiting.see(commits: 8, up: nil, commitAt: Self.d, at: Self.d)
        waiting.showAll()
        #expect(waiting.show == GardenShow(up: 8))
        #expect(waiting.waiting == 0)
    }

    /// Commits in bursts and at the wrong moments: at every step what stands, rises and waits is together the
    /// count held to a full garden, each commit in one of the three, and what stands only ever grows.
    @Test func everyCommitEndsUpOnce() {
        var tally = GardenTally()
        var count = 0
        var wall = Self.d
        var stood = 0
        func check(_ what: String) {
            guard let show = tally.show else { return }
            let seen = min(count, GardenState.full)
            #expect(show.up >= stood, "\(what)")
            #expect(show.up <= (show.rising?.to ?? show.up), "\(what)")
            #expect((show.rising?.to ?? show.up) + tally.waiting == seen, "\(what)")
            #expect(tally.waiting >= 0, "\(what)")
            // Before, after and no number at all, and, while some rise, moments inside the rising: there some sprout.
            var probes = [0, 50, 1e6, TimeInterval.nan]
            if let rising = show.rising {
                probes += (0..<24).map { rising.since + 0.01 + Double($0) * 0.13 }
                let first = show.state(at: rising.since + 0.01, frameSeconds: Self.frameSeconds, frames: Self.frames)
                #expect(first.sprouting.map(\.commit) == [show.up + 1], "\(what)")
            }
            for t in probes {
                let state = show.state(at: t, frameSeconds: Self.frameSeconds, frames: Self.frames)
                #expect(state.commits <= seen, "\(what)")
                #expect(Set(state.sprouting.map(\.commit)).count == state.sprouting.count, "\(what)")
                #expect(state.sprouting.allSatisfy { $0.commit > show.up && $0.commit <= state.commits }, "\(what)")
            }
            stood = show.up
        }
        func see(_ commits: Int) {
            count = commits
            wall += 1
            tally.see(commits: commits, up: nil, commitAt: wall, at: wall)
            check("seen \(commits)")
        }
        func rise(_ t: TimeInterval) {
            tally.rise(at: t, conjured: true)
            check("rise at \(t)")
        }
        func settle(_ t: TimeInterval) {
            tally.settle(at: t, frameSeconds: Self.frameSeconds, frames: Self.frames)
            check("settle at \(t)")
        }

        see(0)
        // Three while he walks.
        see(1); see(2); see(3)
        rise(10)
        #expect(tally.show?.rising?.to == 3)
        // One while his arms are up: it rises after the three.
        see(4)
        rise(10.5)
        settle(10.5)
        #expect(tally.show?.up == 0)
        settle(11.2)
        #expect(tally.show?.up == 3)
        rise(11.2)
        settle(11.8)
        #expect(tally.show == GardenShow(up: 4))
        // A jump to the full garden, and past it while they rise.
        see(24)
        #expect(tally.waiting == 20)
        rise(20)
        see(30)
        #expect(tally.waiting == 0)
        settle(21)
        #expect(tally.show?.up == 4)
        settle(22)
        #expect(tally.show == GardenShow(up: 24))
        rise(23)
        settle(30)
        see(31)
        tally.showAll()
        check("showAll")
        #expect(tally.show == GardenShow(up: 24))
        #expect(tally.waiting == 0)

        // From nothing to the full garden in one count.
        var jump = GardenTally()
        jump.see(commits: 0, up: nil, commitAt: nil, at: Self.d)
        jump.see(commits: 24, up: nil, commitAt: Self.d, at: Self.d)
        #expect(jump.waiting == 24)
        jump.rise(at: 0.4, conjured: true)
        #expect(jump.show?.state(at: 1e6, frameSeconds: Self.frameSeconds, frames: Self.frames).commits == 24)
        jump.settle(at: 2, frameSeconds: Self.frameSeconds, frames: Self.frames)
        #expect(jump.show == GardenShow(up: 24))
    }
}
