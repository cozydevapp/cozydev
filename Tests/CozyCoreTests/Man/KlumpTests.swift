import Foundation
import Testing
@testable import CozyCore

@Suite struct KlumpTests {
    static func man(x: Int = 100, feetRow: Int = 400) -> ManPlacement {
        ManPlacement(x: x, feetRow: feetRow, pose: .stand, frame: 0, facingRight: true, hidden: false)
    }

    /// Where its feet stand beside the man: its box just right of his.
    static func besideSpot(_ m: ManPlacement) -> ManSpot {
        ManSpot(x: m.x + ManSprites.pointSize.width + Int(ManSprites.klumpFeet.x), feetRow: m.feetRow)
    }

    /// Its box's middle in x.
    static func middle(_ p: KlumpPlacement) -> Double { Double(p.x) + ManSprites.klumpFeet.x }

    static func step(_ p: KlumpPlacement, _ q: KlumpPlacement) -> Double {
        let dx = Double(p.x - q.x), dy = Double(p.feetRow - q.feetRow)
        return (dx * dx + dy * dy).squareRoot()
    }

    struct Rng {
        var s: UInt64
        mutating func next(_ n: Int) -> Int {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return Int((s >> 33) % UInt64(n))
        }
    }

    /// A klump beside the man, settled there at t = 0.
    static func besideKlump(_ m: ManPlacement = man()) -> Klump {
        var k = Klump(at: besideSpot(m))
        _ = k.update(want: .besideMan(m), at: 0, still: false, carried: false)
        return k
    }

    /// Whatever the want does from tick to tick, no tick moves it more than 12 pt, and it ends at the last want's place.
    @Test func neverJumps() {
        var rng = Rng(s: 7)
        for _ in 0..<50 {
            let m = Self.man(x: rng.next(900), feetRow: 300 + rng.next(200))
            let wants: [Klump.Want] = [.besideMan(m), .onCap(m), .asleep(m), .underCap(m)]
            var k = Klump(at: Self.besideSpot(m))
            var prev = k.update(want: .besideMan(m), at: 0, still: false, carried: false)
            var want = wants[0]
            for tick in 1...(24 * 14) {
                if tick % 17 == 0 { want = wants[rng.next(wants.count)] }
                if tick > 24 * 12 { want = wants[0] }
                let p = k.update(want: want, at: Double(tick) / 24, still: false, carried: false)
                #expect(Self.step(p, prev) <= 12, "tick \(tick): \(prev) to \(p)")
                prev = p
            }
            #expect(k.arrived)
            #expect(prev.x == m.x + ManSprites.pointSize.width && prev.feetRow == m.feetRow && prev.pose == .rest)
        }
    }

    /// A new place on him is hopped to in 0.4 s, two poses and no more: the hop, then rest.
    @Test func hopsBetweenPlacesOnHim() {
        let m = Self.man()
        var k = Self.besideKlump(m)
        var poses: [KlumpPose] = []
        for tick in 1...24 {
            let pose = k.update(want: .onCap(m), at: Double(tick) / 24, still: false, carried: false).pose
            if poses.last != pose { poses.append(pose) }
        }
        #expect(poses == [.hop, .rest])
        #expect(k.arrived)
    }

    @Test func stillJumps() {
        var k = Self.besideKlump()
        let m = Self.man(x: 500, feetRow: 300)
        let p = k.update(want: .onCap(m), at: 0.5, still: true, carried: false)
        #expect(abs(Self.middle(p) - 511.5) <= 0.5)
        #expect(p.feetRow == 300 - ManSprites.pointSize.height)
        #expect(p.pose == .rest)
        #expect(k.arrived)
    }

    @Test func onCapWhileWalking() {
        // From beside him it hops up onto the cap, then rides it as he walks.
        var m = Self.man()
        var k = Self.besideKlump(m)
        var prev = k.update(want: .besideMan(m), at: 0, still: false, carried: false)
        for tick in 1...(24 * 3) {
            if tick > 24 { m.x += 1 }
            let p = k.update(want: .onCap(m), at: Double(tick) / 24, still: false, carried: false)
            #expect(Self.step(p, prev) <= 12)
            prev = p
            if tick > 24 {
                #expect(p.feetRow == m.feetRow - ManSprites.pointSize.height)
                #expect(abs(Self.middle(p) - (Double(m.x) + Double(ManSprites.pointSize.width) / 2)) <= 0.5)
                #expect(p.pose == .rest && !p.hidden)
            }
        }
    }

    @Test func asleepBesideHim() {
        let m = Self.man()
        var k = Self.besideKlump(m)
        let p = k.update(want: .asleep(m), at: 1.0 / 24, still: false, carried: false)
        #expect(p.pose == .sleep)
        #expect(p.x == m.x + ManSprites.pointSize.width && p.feetRow == m.feetRow)
    }

    /// Hidden under his cap as he is put somewhere else at once, a ride's jump of 20 pt and back, it goes with the cap
    /// and stays hidden on every tick, never hopping out after him; wanted beside him again it comes out from where
    /// the cap is now.
    @Test func underTheCapItGoesWhereHeIsPutUnseen() {
        let m = Self.man()
        var k = Self.besideKlump(m)
        for tick in 1...24 { _ = k.update(want: .underCap(m), at: Double(tick) / 24, still: false, carried: false) }
        #expect(k.arrived)
        var tick = 24
        for (dx, dy) in [(20, -9), (-3, 6), (-17, 3)] {
            let put = Self.man(x: m.x + dx, feetRow: m.feetRow + dy)
            for _ in 0..<12 {
                tick += 1
                let p = k.update(want: .underCap(put), at: Double(tick) / 24, still: false, carried: false)
                #expect(p.hidden && p.pose == .rest, "tick \(tick) at \(dx),\(dy): \(p)")
            }
            #expect(k.arrived)
        }
        // Out again it shows on the cap first, where the cap is now.
        tick += 1
        let out = k.update(want: .besideMan(m), at: Double(tick) / 24, still: false, carried: false)
        #expect(!out.hidden)
        let cap = m.x - 17 + ManSprites.pointSize.width / 2 - Int(ManSprites.klumpFeet.x)
        #expect(abs(out.x - cap) <= 11, "\(out.x) from the cap at \(cap)")
    }

    @Test func hiddenUnderCap() {
        let m = Self.man()
        var k = Self.besideKlump(m)
        var p = k.update(want: .underCap(m), at: 0, still: false, carried: false)
        for tick in 1...24 { p = k.update(want: .underCap(m), at: Double(tick) / 24, still: false, carried: false) }
        #expect(p.hidden)
        var s = Self.besideKlump(m)
        #expect(s.update(want: .underCap(m), at: 0.5, still: true, carried: false).hidden)
        // Out from under the cap it shows on the cap first and hops down, never jumping.
        var prev = p
        for tick in 25...72 {
            let q = k.update(want: .besideMan(m), at: Double(tick) / 24, still: false, carried: false)
            #expect(!q.hidden)
            #expect(Self.step(q, prev) <= 12)
            prev = q
        }
    }

    /// A resize moves it on the ground with him, so it stays beside him and never jumps.
    @Test func resizeMovesItWithHim() {
        var m = Self.man()
        var k = Self.besideKlump(m)
        m.x += 40
        m.feetRow += 25
        k.resize(layerWidth: 1200, manMoved: (40, 25))
        let p = k.update(want: .besideMan(m), at: 1.0 / 24, still: false, carried: false)
        #expect(p.x == m.x + ManSprites.pointSize.width && p.feetRow == m.feetRow && p.pose == .rest)
        #expect(k.arrived)
    }
    /// A startle is a hop where it is: up `hopHeight` and back on its row ten ticks later, at the same x, facing as it
    /// faced; it sits on in its pose afterwards. A startle during a hop changes nothing.
    @Test func aStartleHopsWhereItSits() {
        var m = Self.man()
        m.facingRight = false
        var k = Klump(at: Self.besideSpot(m))
        let sat = k.update(want: .onStone(m), at: 0, still: true, carried: false)
        #expect(sat.pose == .watch && !sat.facingRight)
        k.startle(at: 1)
        let first = k.update(want: .onStone(m), at: 1, still: false, carried: false)
        #expect(first.pose == .hop && first.x == sat.x && first.feetRow == sat.feetRow && !first.facingRight)
        var highest = 0
        var last = first
        for tick in 1...10 {
            last = k.update(want: .onStone(m), at: 1 + Double(tick) / 24, still: false, carried: false)
            #expect(last.x == sat.x && !last.facingRight, "tick \(tick)")
            highest = max(highest, sat.feetRow - last.feetRow)
        }
        #expect(highest == Int(Klump.hopHeight))
        #expect(last.feetRow == sat.feetRow && last.pose == .watch)
        // Mid-hop to another place a startle is not a second hop.
        var moving = Self.besideKlump(m)
        _ = moving.update(want: .onCap(m), at: 0.1, still: false, carried: false)
        moving.startle(at: 0.1)
        var p = moving.update(want: .onCap(m), at: 0.15, still: false, carried: false)
        for tick in 1...24 { p = moving.update(want: .onCap(m), at: 0.15 + Double(tick) / 24, still: false, carried: false) }
        #expect(moving.arrived && p.feetRow == m.feetRow - ManSprites.pointSize.height)
    }

    // MARK: Carried with him, and on his way

    /// The man as the walker has him inside a door or a hidden edge.
    static func inside(x: Int, feetRow: Int) -> ManPlacement {
        ManPlacement(x: x, feetRow: feetRow, pose: .stand, frame: 0, facingRight: true, hidden: true, inside: true)
    }

    /// Its feet's distance from the top middle of his cap.
    static func fromCap(_ p: KlumpPlacement, _ m: ManPlacement) -> Double {
        let dx = Double(p.x) + ManSprites.klumpFeet.x - (Double(m.x) + Double(ManSprites.pointSize.width) / 2)
        let dy = Double(p.feetRow - (m.feetRow - ManSprites.pointSize.height))
        return (dx * dx + dy * dy).squareRoot()
    }

    /// Carried, it is under the cap of the hidden man where he is, in one tick, hidden: it never flies after him.
    @Test func carriedItIsOnTheCapAtOnceAndHidden() {
        var k = Self.besideKlump(Self.man(x: 100, feetRow: 300))
        let gone = Self.inside(x: 100, feetRow: 136)
        let p = k.update(want: .underCap(gone), at: 1.0 / 24, still: false, carried: true)
        #expect(p.x == 104 && p.feetRow == 114 && p.hidden && p.pose == .rest, "\(p)")
        #expect(k.arrived)
        // Whatever it was asked, it is hidden while he is.
        var beside = Self.besideKlump(Self.man(x: 100, feetRow: 300))
        #expect(beside.update(want: .besideMan(gone), at: 1.0 / 24, still: false, carried: true).hidden)
    }

    /// The update he shows again it is on his cap where he is, in sight, and goes on from there without a jump.
    @Test func theTickAfterHeShowsItStartsFromTheCap() {
        var k = Self.besideKlump(Self.man(x: 100, feetRow: 300))
        _ = k.update(want: .underCap(Self.inside(x: 100, feetRow: 136)), at: 1.0 / 24, still: false, carried: true)
        let shown = Self.man(x: 123, feetRow: 136)
        let out = k.update(want: .onCap(shown), at: 2.0 / 24, still: false, carried: true)
        #expect(out.x == 127 && out.feetRow == 114 && !out.hidden, "\(out)")
        let next = k.update(want: .besideMan(shown), at: 3.0 / 24, still: false, carried: false)
        #expect(Self.step(out, next) <= Klump.maxStep, "\(out) to \(next)")
        #expect(!next.hidden)
    }

    /// Not carried, a hidden man's cap is hopped to as before, from where it is: no tick moves it more than 12 pt.
    @Test func uncarriedItHopsAsBefore() {
        var k = Self.besideKlump(Self.man(x: 100, feetRow: 300))
        var prev = k.update(want: .besideMan(Self.man(x: 100, feetRow: 300)), at: 0, still: false, carried: false)
        let gone = Self.inside(x: 100, feetRow: 136)
        var poses: [KlumpPose] = []
        for tick in 1...48 {
            let p = k.update(want: .underCap(gone), at: Double(tick) / 24, still: false, carried: false)
            #expect(Self.step(p, prev) <= 12, "tick \(tick)")
            if poses.last != p.pose { poses.append(p.pose) }
            prev = p
        }
        #expect(poses.first == .hop)
    }

    /// On a way it does not hop: it keeps to his cap at `maxStep` a tick. On the launch's way, 53 pt up in 7 ticks,
    /// it stays on the cap but for a point of rounding; at 12 pt a tick it falls 1.5 pt more behind each tick, 10.5
    /// after 7 (11 as drawn), where a hop would start at 6 pt and fall 18 behind. Either way inside 16 pt of the cap.
    @Test func onAWayTheKlumpDoesNotHop() {
        let way = WayState(
            clip: SceneBox(x: 0, y: 0, width: 300, height: 400), extent: SceneBox(x: 100, y: 200, width: 23, height: 100),
            place: "deck")
        // On his cap it rides with the cap, so even a way at its fastest, 12 pt a tick for as long as a way may, never
        // leaves it behind (at its own fastest step, 10.5, it would fall 1.5 pt further behind each tick).
        let ways: [(rise: (Int) -> Int, ticks: Int)] = [({ Int((53 * Double($0) / 7).rounded()) }, 7), ({ 12 * $0 }, 24)]
        for (rise, ticks) in ways {
            let start = Self.man(x: 100, feetRow: 300)
            var k = Klump(at: Self.besideSpot(start))
            _ = k.update(want: .onCap(start), at: 0, still: true, carried: false)
            for tick in 1...ticks {
                var m = start
                m.feetRow -= rise(tick)
                m.way = way
                let p = k.update(want: .onCap(m), at: Double(tick) / 24, still: false, carried: false)
                #expect(p.pose != .hop, "tick \(tick)")
                #expect(Self.fromCap(p, m) <= 1e-9, "tick \(tick): \(Self.fromCap(p, m))")
            }
        }
    }

    /// On a way it is seen through his clip, and its overlay's box is his extent grown 19 up and 8 to each side.
    @Test func itsWayIsHisClipAndHisExtentGrown() {
        let way = WayState(
            clip: SceneBox(x: -10, y: 20, width: 300, height: 40), extent: SceneBox(x: 100, y: 200, width: 35, height: 75),
            place: "deck")
        var m = Self.man()
        var k = Self.besideKlump(m)
        #expect(k.update(want: .onCap(m), at: 1.0 / 24, still: false, carried: false).way == nil)
        m.way = way
        let p = k.update(want: .onCap(m), at: 2.0 / 24, still: false, carried: false)
        #expect(p.way == WayState(
            clip: way.clip, extent: SceneBox(x: 92, y: 181, width: 51, height: 94), place: "deck"))
    }

    // MARK: Through the cap's top

    static func capWant(_ under: Bool, _ m: ManPlacement) -> Klump.Want { under ? .underCap(m) : .onCap(m) }

    /// A klump at rest on his cap at tick 24, in sight.
    static func onCapKlump(_ m: ManPlacement = man()) -> Klump {
        var k = besideKlump(m)
        for tick in 1...24 { _ = k.update(want: .onCap(m), at: Double(tick) / 24, still: false, carried: false) }
        return k
    }

    /// From its seat on the cap it sinks 2 pt a tick and is hidden when nothing of it is left, 8 ticks later; all the
    /// way it is at rest at the cap's spot, cut at the row under its feet.
    @Test func itSinksIntoTheCapTwoPointsATick() {
        let m = Self.man()
        var k = Self.onCapKlump(m)
        let sat = k.update(want: .onCap(m), at: 1, still: false, carried: false)
        #expect(sat.depth == 0 && !sat.hidden && sat.cut == sat.feetRow + 1 && k.arrived)
        for n in 1...8 {
            let p = k.update(want: .underCap(m), at: Double(24 + n) / 24, still: false, carried: false)
            #expect(p.depth == 2 * n, "tick \(n): \(p)")
            #expect(p.hidden == (n == 8), "tick \(n)")
            #expect(k.arrived == (n == 8), "tick \(n)")
            #expect(p.pose == .rest && p.feetRow == sat.feetRow && p.x == sat.x, "tick \(n): \(p)")
            #expect(p.cut == p.feetRow + 1)
        }
    }

    /// Out of the cap it rises as it sank, in sight from the first tick and arrived only when it sits.
    @Test func itRisesOutOfTheCapTwoPointsATick() {
        let m = Self.man()
        var k = Self.onCapKlump(m)
        var p = k.update(want: .underCap(m), at: 2, still: false, carried: false)
        #expect(p.depth == Klump.sunk && p.hidden)
        for n in 1...8 {
            p = k.update(want: .onCap(m), at: 2 + Double(n) / 24, still: false, carried: false)
            #expect(p.depth == 16 - 2 * n, "tick \(n): \(p)")
            #expect(!p.hidden && p.pose == .rest, "tick \(n)")
            #expect(k.arrived == (n == 8), "tick \(n)")
        }
    }

    /// Wanted under the cap from beside him it hops up whole, and sinks only when the hop has ended.
    @Test func aHopToTheCapEndsBeforeItSinks() {
        let m = Self.man()
        var k = Self.besideKlump(m)
        var depths: [Int] = []
        var hopped = false
        for tick in 1...30 {
            let p = k.update(want: .underCap(m), at: Double(tick) / 24, still: false, carried: false)
            if p.pose == .hop {
                hopped = true
                #expect(p.depth == 0 && !p.hidden && depths.isEmpty, "tick \(tick): \(p)")
            } else if depths.last != Klump.sunk {
                depths.append(p.depth)
                #expect(p.hidden == (p.depth == Klump.sunk), "tick \(tick): \(p)")
            } else {
                #expect(p.hidden && p.depth == Klump.sunk)
            }
        }
        #expect(hopped)
        #expect(depths.filter { $0 > 0 } == [2, 4, 6, 8, 10, 12, 14, 16], "\(depths)")
    }

    /// An update that spans many ticks moves it by the ticks that passed and ends at its target; a time that is not
    /// finite or lies before the last moves nothing.
    @Test func anUpdateOverManyTicksEndsAtItsTarget() {
        let m = Self.man()
        var k = Self.onCapKlump(m)
        var p = k.update(want: .underCap(m), at: 1 + 5.0 / 24, still: false, carried: false)
        #expect(p.depth == 10 && !p.hidden)
        #expect(k.update(want: .underCap(m), at: .nan, still: false, carried: false).depth == 10)
        #expect(k.update(want: .underCap(m), at: 0.5, still: false, carried: false).depth == 10)
        p = k.update(want: .underCap(m), at: 3 + 5.0 / 24, still: false, carried: false)
        #expect(p.depth == 16 && p.hidden)
        p = k.update(want: .underCap(m), at: .infinity, still: false, carried: false)
        #expect(p.depth == 16 && p.hidden)
        p = k.update(want: .underCap(m), at: 1, still: false, carried: false)
        #expect(p.depth == 16 && p.hidden)
    }

    /// A scene that goes still mid-glide has it at its target at once: on the cap or wholly under.
    @Test func aStillSceneNeverShowsItHalfSunk() {
        let m = Self.man()
        for under in [true, false] {
            var k = Self.onCapKlump(m)
            let mid = k.update(want: .underCap(m), at: 1 + 3.0 / 24, still: false, carried: false)
            #expect(mid.depth == 6)
            let p = k.update(want: Self.capWant(under, m), at: 1 + 4.0 / 24, still: true, carried: false)
            #expect(p.depth == (under ? 16 : 0) && p.hidden == under && k.arrived, "\(p)")
        }
    }

    /// A cap that is put far away under a gliding klump takes it along on that tick, and it glides on.
    @Test func theCapTakesItAlongWhileItGlides() {
        let m = Self.man()
        var k = Self.onCapKlump(m)
        _ = k.update(want: .underCap(m), at: 1 + 3.0 / 24, still: false, carried: false)
        let put = Self.man(x: m.x + 200, feetRow: m.feetRow - 30)
        let p = k.update(want: .underCap(put), at: 1 + 4.0 / 24, still: false, carried: false)
        #expect(Self.fromCap(p, put) <= 0.5, "\(p)")
        #expect(p.depth == 8 && p.pose == .rest && !p.hidden)
        // Sitting on it, too.
        var sat = Self.onCapKlump(m)
        let q = sat.update(want: .onCap(put), at: 1 + 1.0 / 24, still: false, carried: false)
        #expect(Self.fromCap(q, put) <= 0.5 && q.depth == 0 && q.pose == .rest, "\(q)")
    }

    /// He goes out of sight where he stands, on a script's hidden step, while it glides down: it is wholly under at
    /// once, with him, and never sinks alone in the air.
    @Test func whenHeIsHiddenMidGlideItIsUnderAtOnce() {
        let m = Self.man()
        var k = Self.onCapKlump(m)
        #expect(k.update(want: .underCap(m), at: 1 + 3.0 / 24, still: false, carried: false).depth == 6)
        var gone = m
        gone.hidden = true
        let p = k.update(want: .underCap(gone), at: 1 + 4.0 / 24, still: false, carried: false)
        #expect(p.depth == Klump.sunk && p.hidden && k.arrived, "\(p)")
        // Wanted on the cap of a man out of sight, which the director never asks, it is not put whole in sight
        // at once: it rises as ever.
        var rising = Self.onCapKlump(m)
        _ = rising.update(want: .underCap(m), at: 2, still: false, carried: false)
        #expect(rising.update(want: .onCap(m), at: 2 + 2.0 / 24, still: false, carried: false).depth == 12)
        #expect(rising.update(want: .onCap(gone), at: 2 + 3.0 / 24, still: false, carried: false).depth == 10)
    }

    /// A script lifts him while it glides: the cap it is in is as high as he is drawn, so it goes up with him and
    /// glides on, cut at that cap's top.
    @Test func theCapItRidesIsAsHighAsHeIsLifted() {
        let m = Self.man()
        var k = Self.onCapKlump(m)
        let mid = k.update(want: .underCap(m), at: 1 + 3.0 / 24, still: false, carried: false)
        var lifted = m
        lifted.lift = 10
        let p = k.update(want: .underCap(lifted), at: 1 + 4.0 / 24, still: false, carried: false)
        #expect(p.feetRow == mid.feetRow - 10 && p.x == mid.x, "\(p)")
        #expect(p.depth == 8 && p.cut == p.feetRow + 1 && p.pose == .rest)
        // A lift under 0 is none, as he is drawn.
        var sunkLift = m
        sunkLift.lift = -3
        var low = Self.onCapKlump(m)
        #expect(low.update(want: .onCap(sunkLift), at: 1 + 1.0 / 24, still: false, carried: false).feetRow == mid.feetRow)
        // Under his cap too, and seated on it.
        for under in [true, false] {
            var s = Klump(at: Self.besideSpot(m))
            let q = s.update(want: Self.capWant(under, lifted), at: 0, still: true, carried: false)
            #expect(q.feetRow == m.feetRow - ManSprites.pointSize.height - 10 && q.hidden == under, "\(q)")
        }
    }

    /// He turns under it while it glides, as he does to walk back from his conjuring: it does not turn with him, so
    /// it is never mirrored half sunk on a tick.
    @Test func itDoesNotTurnWhenHeDoesWhileItGlides() {
        var m = Self.man()
        var k = Self.onCapKlump(m)
        let seated = k.update(want: .onCap(m), at: 1, still: false, carried: false)
        m.facingRight.toggle()
        for n in 1...8 {
            let p = k.update(want: .underCap(m), at: 1 + Double(n) / 24, still: false, carried: false)
            #expect(p.facingRight == seated.facingRight, "tick \(n): \(p)")
        }
        m.facingRight.toggle()
        #expect(k.update(want: .onCap(m), at: 2, still: false, carried: false).facingRight == seated.facingRight)
    }

    /// In his cap or on its way through the cap's top nothing startles it: a hop there would be drawn through the
    /// cut, or count as in sight with nothing drawn.
    @Test func nothingStartlesItInHisCap() {
        let m = Self.man()
        var under = Klump(at: Self.besideSpot(m))
        _ = under.update(want: .underCap(m), at: 0, still: true, carried: false)
        under.startle(at: 1)
        let p = under.update(want: .underCap(m), at: 1, still: false, carried: false)
        #expect(p.hidden && p.pose == .rest && under.arrived, "\(p)")
        var gliding = Self.onCapKlump(m)
        _ = gliding.update(want: .underCap(m), at: 1 + 3.0 / 24, still: false, carried: false)
        gliding.startle(at: 1 + 3.0 / 24)
        let q = gliding.update(want: .underCap(m), at: 1 + 4.0 / 24, still: false, carried: false)
        #expect(q.pose == .rest && q.depth == 8, "\(q)")
    }

    /// Any other place than the cap has it whole at once, with no cut.
    @Test func awayFromTheCapItIsWholeAndUncut() {
        let m = Self.man()
        var k = Self.onCapKlump(m)
        _ = k.update(want: .underCap(m), at: 2, still: false, carried: false)
        let p = k.update(want: .besideMan(m), at: 2 + 1.0 / 24, still: false, carried: false)
        #expect(p.depth == 0 && p.cut == nil && !p.hidden)
    }

    /// The cut lies on the lowest row it draws seated, and at full depth every row it draws is under the cut.
    @Test func theCutIsUnderWhatItDrawsOnTheCap() throws {
        let sprite = try #require(ManSprites.klumpFrames(.rest).first).sprite
        let lit = (0..<sprite.height).filter { row in
            sprite.pixels[(row * sprite.width)..<((row + 1) * sprite.width)].contains { $0 != 0 }
        }
        let lowest = try #require(lit.last), highest = try #require(lit.first)
        #expect(lowest == Int(ManSprites.klumpFeet.y) + Klump.cutUnderFeet)
        #expect(highest + Klump.sunk > lowest)
        #expect(Klump.sunk % Klump.sinkStep == 0)
        #expect(Double(Klump.sunk / Klump.sinkStep) / 24 < OwnScripts.conjureRiseAfter)
    }
}
