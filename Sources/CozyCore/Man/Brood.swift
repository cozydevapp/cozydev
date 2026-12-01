import Foundation

/// A small klump in sight this tick: its box's left edge and the row of its feet, in scene pixels.
public struct SmallKlump: Equatable, Sendable {
    public var x: Int
    public var feetRow: Int
    public var frame: Int
    public var facingRight: Bool

    public init(x: Int, feetRow: Int, frame: Int, facingRight: Bool) {
        self.x = x
        self.feetRow = feetRow
        self.frame = frame
        self.facingRight = facingRight
    }
}

/// The selected tab's subagents as small klumps, on the klump's clock of 24 ticks a second. When the count rises
/// one leaves every `gap`: out of the top of his cap, down to the ground beside him and away in hops to the exit,
/// where it is gone. When it falls one comes back every `gap` from the exit and hops up into the cap. Away or
/// home they are not in sight: the brood shows only those on their way.
///
/// It is given all it needs each tick and reads nothing else: the count, the tab it is counted in, the top of his
/// cap while he can send and receive them, his ground, and the exit. Without a cap, in a still scene and when the
/// tab changes it takes the count as it is, with no trip. One already on its way finishes: one leaving goes on to
/// the exit it set out for, and one coming home aims at his cap each hop while he has one and goes back to its
/// exit when he has none.
///
/// A trip is the klump's hops, `Klump.hopSeconds` each and `Klump.hopHeight` high, the first from his cap down to
/// the ground and the last, coming home, up into it: at most seven of them, so it ends within `longestTrip`, each
/// as long as the way asks but no longer than `longestHop`. Further off than seven such hops reach, the trip takes
/// more of them and longer. No tick moves a small klump more than `Klump.maxStep`, 12 pt as drawn, whatever his cap
/// does under it.
///
/// Every point here is the middle of a small klump's foot, in scene pixels; `SmallKlump` turns that into its box.
struct Brood {
    static let gap: TimeInterval = 0.3
    static let longestTrip: TimeInterval = 3
    /// The most small klumps there are, and so the most on their way at once: one more waits for a place.
    static let most = 7
    /// A hop on the ground when the exit is near: about two of its own widths.
    static let stride = 14.0
    /// The longest hop: 10 pt a tick along the ground, which with the hop's rise and fall is under `Klump.maxStep`.
    static let longestHop = 96.0
    /// The ticks a hop takes, a whole number of them: 0.4 s is 9.6.
    static let hopTicks = Int((Klump.hopSeconds * Klump.ticksPerSecond).rounded(.up))

    typealias Point = Klump.Point

    /// One small klump on its way.
    private struct Traveller {
        /// Its number, which nothing but a test reads: the list's order changes, and a test follows one by it.
        var id: Int
        var position: Point
        /// The hop it is in: from where, to where, and the tick it began.
        var from: Point
        var to: Point
        var began: Int
        /// The hop it is in goes up into his cap; `to` follows the cap while it does.
        var up = false
        /// On its way home; a leaving one never turns round.
        var returning: Bool
        /// Where it leaves or came in: its own, as it was when it set out, whatever exit is the nearest since.
        var exit: Point
        /// How long its hops along the ground are.
        var stride: Double
        /// The tick its trip is expected to end, which orders the list.
        var due: Int
        var facingRight: Bool
    }

    /// Those on their way, the one expected to end first last (`DirectorOutput.smalls`).
    private var travellers: [Traveller] = []
    /// How many are away or on their way there; the rest are home or on their way home.
    private(set) var out = 0
    /// The tab the count was last taken in.
    private var tab: UUID?
    /// When the next one may set out: `gap` after the last was due to, so they keep time however the ticks fall.
    private var nextStart: TimeInterval = -.infinity
    private var lastTick: Int?
    private var clock = 0
    private var serial = 0

    /// The number of each small klump in sight, in the order `update` last gave them: for the tests, which follow
    /// each one from tick to tick.
    var ids: [Int] { travellers.map(\.id) }

    // MARK: The clock

    /// Advances to the time and returns the small klumps in sight. `agents` is the count wanted away, held to
    /// 0...`most`; `exit` is where one that sets out now leaves or comes in, its feet's point; `cap` is the top
    /// middle of his cap, nil when he cannot send or receive them (walking, out of sight, lifted, in any pose but
    /// a calm one or sitting, no everyday motion); `ground` is the row of his feet. With `still` none is in sight and the count is taken as it
    /// is. A time that is not finite, or lies before the last, moves nobody.
    mutating func update(
        agents: Int, tab: UUID?, cap: (x: Double, y: Double)?, ground: Double,
        exit: (x: Double, y: Double), at t: TimeInterval, still: Bool
    ) -> [SmallKlump] {
        guard t.isFinite else { return shown() }
        let now = Klump.tick(at: t)
        let wanted = min(max(agents, 0), Self.most)
        let cap = cap.map { Point(x: $0.x, y: $0.y) }
        if still {
            // Nothing is seen to move: each is where it belongs at once, away or home.
            travellers = []
            out = wanted
            self.tab = tab
            lastTick = max(now, lastTick ?? now)
            clock = lastTick ?? now
            return []
        }
        if let last = lastTick, now > last {
            var k = last
            while k < now, !travellers.isEmpty {
                clock = k + 1
                step(cap: cap, ground: ground)
                k += 1
            }
        }
        lastTick = max(now, lastTick ?? now)
        clock = lastTick ?? now

        if tab != self.tab || cap == nil {
            out = wanted
            self.tab = tab
        } else if let cap, out != wanted, travellers.count < Self.most, t >= nextStart - 1e-9 {
            // The next is due a gap after this one was, unless this one is the first for a while.
            let tick = 1 / Klump.ticksPerSecond
            nextStart = (nextStart > t - tick ? nextStart : t) + Self.gap
            start(leaving: wanted > out, cap: cap, ground: ground, exit: Point(x: exit.x, y: exit.y))
        }
        return shown()
    }

    /// The layer changed size, and the man moved by `moved` in points: those on their way move as he did, a hop's
    /// ends and their exits with them, as the klump in the air does.
    mutating func resize(moved: (x: Double, y: Double)) {
        guard moved.x.isFinite, moved.y.isFinite else { return }
        func shifted(_ p: Point) -> Point { Point(x: p.x + moved.x, y: p.y + moved.y) }
        for i in travellers.indices {
            travellers[i].position = shifted(travellers[i].position)
            travellers[i].from = shifted(travellers[i].from)
            travellers[i].to = shifted(travellers[i].to)
            travellers[i].exit = shifted(travellers[i].exit)
        }
    }

    // MARK: A trip

    /// The length of the hops along the ground for a way of `distance`: `stride` when that many hops and the one
    /// between his cap and the ground end within `longestTrip`, longer when they must be to do so, and never over
    /// `longestHop`.
    static func stride(over distance: Double) -> (length: Double, hops: Int) {
        let most = Int(longestTrip * Klump.ticksPerSecond) / hopTicks
        var hops = min(max(Int((distance / stride).rounded(.up)), 1), most)
        if distance / Double(hops) > longestHop { hops = Int((distance / longestHop).rounded(.up)) }
        return (min(distance / Double(hops), longestHop), hops)
    }

    /// One sets out: from the top of his cap to the ground a hop toward the exit and on, or in by the exit toward
    /// the ground under his cap.
    private mutating func start(leaving: Bool, cap: Point, ground: Double, exit: Point) {
        let under = Point(x: cap.x, y: ground)
        let way = Self.stride(over: under.distance(to: exit))
        serial += 1
        var one = Traveller(
            id: serial, position: leaving ? cap : exit, from: cap, to: cap, began: clock, returning: !leaving,
            exit: exit, stride: way.length, due: clock + way.hops * Self.hopTicks, facingRight: exit.x >= cap.x)
        if leaving {
            one.to = Self.toward(under, exit, way.length)
        } else {
            one.facingRight = cap.x >= exit.x
            _ = aim(&one, cap: cap, ground: ground)
        }
        out += leaving ? 1 : -1
        // Before the first that ends no later than it: the one that ends first stays last.
        let place = travellers.firstIndex { $0.due <= one.due } ?? travellers.count
        travellers.insert(one, at: place)
    }

    /// From a point toward another, a stride along the straight line, or all the way when that is no further off
    /// than a stride and what the sums of the hops before it left over.
    private static func toward(_ a: Point, _ b: Point, _ stride: Double) -> Point {
        Klump.toward(a, b, stride + 1e-6)
    }

    /// Gives one that stands on the ground its next hop, from the tick that is: toward the ground under his cap,
    /// or up into the cap from a stride off, when it is on its way home and he has a cap; else toward its exit.
    /// False when it stands at its exit, where it is gone.
    private mutating func aim(_ one: inout Traveller, cap: Point?, ground: Double) -> Bool {
        let here = one.position
        one.up = false
        if one.returning, let cap {
            let under = Point(x: cap.x, y: ground)
            if here.distance(to: under) <= one.stride + 1e-6 {
                one.to = cap
                one.up = true
            } else {
                one.to = Self.toward(here, under, one.stride)
            }
        } else {
            if here.distance(to: one.exit) <= 1e-6 { return false }
            one.to = Self.toward(here, one.exit, one.stride)
        }
        one.from = here
        one.began = clock
        return true
    }

    /// One tick for each on its way, as the klump's: along its hop, at most `Klump.maxStep`, and from a hop's end
    /// on to the next. One whose hop into his cap has landed there is home, and one at its exit is away.
    private mutating func step(cap: Point?, ground: Double) {
        var i = 0
        while i < travellers.count {
            var one = travellers[i]
            // Up into his cap it follows the cap; when the cap is gone under it, it comes down where it leapt from.
            if one.up { one.to = cap ?? one.from }
            let e = Double(clock - one.began) / (Klump.hopSeconds * Klump.ticksPerSecond)
            let desired = e >= 1 ? one.to : Klump.hop(one.from, one.to, e)
            let moved = Klump.toward(one.position, desired, Klump.maxStep)
            if abs(moved.x - one.position.x) > 1e-9 { one.facingRight = moved.x > one.position.x }
            one.position = moved
            var gone = false
            // A hop the step's cap held back goes on until it gets there, as the klump's does.
            if e >= 1, moved.distance(to: one.to) <= 1e-6 {
                gone = one.up && cap != nil || !aim(&one, cap: cap, ground: ground)
            }
            if gone {
                travellers.remove(at: i)
            } else {
                travellers[i] = one
                i += 1
            }
        }
    }

    // MARK: Where they are

    private func shown() -> [SmallKlump] {
        let half = Double(ThingSprites.smallKlumpSize.width) / 2
        let frames = ThingSprites.smallKlump.count
        return travellers.map { one in
            let e = Double(clock - one.began) / (Klump.hopSeconds * Klump.ticksPerSecond)
            return SmallKlump(
                x: Int((one.position.x - half).rounded()), feetRow: Int(one.position.y.rounded()),
                frame: frames > 1 && e < 1 && Klump.inTheAir(e) ? 1 : 0, facingRight: one.facingRight)
        }
    }
}
