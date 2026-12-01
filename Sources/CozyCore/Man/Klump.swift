import Foundation

/// Where the klump is and how it is drawn this tick.
public struct KlumpPlacement: Equatable, Sendable {
    /// Its box's left edge in scene pixels (1 pt each), the box being `ManSprites.klumpPointSize`.
    public var x: Int
    /// The scene row of its feet, `ManSprites.klumpFeet` in its box, in every pose: its box's top row is
    /// `feetRow − klumpFeet.y`.
    public var feetRow: Int
    public var pose: KlumpPose
    public var frame: Int
    /// Under the man's cap, out of sight.
    public var hidden: Bool
    public var facingRight: Bool
    /// The way the man is on, for the klump: his clip, which it is seen through as he is, and his extent grown by
    /// `Klump.wayGrowth`, room for it on his cap at every key; nil while he is on no way.
    public var way: WayState?
    /// How many points it is sunk into his cap: 0 seated on it, `Klump.sunk` with nothing of it drawn. It is drawn
    /// that much lower than `feetRow` says, which stays the cap's top row while it is on or under the cap.
    public var depth: Int
    /// The scene row under which nothing of it is drawn, the lowest row it draws seated on his cap, while it is
    /// wanted on or under the cap; nil anywhere else.
    public var cut: Int?

    public init(
        x: Int, feetRow: Int, pose: KlumpPose, frame: Int, hidden: Bool, facingRight: Bool, way: WayState? = nil,
        depth: Int = 0, cut: Int? = nil
    ) {
        self.x = x
        self.feetRow = feetRow
        self.pose = pose
        self.frame = frame
        self.hidden = hidden
        self.facingRight = facingRight
        self.way = way
        self.depth = depth
        self.cut = cut
    }
}

/// The man's klump, moving on a clock of 24 ticks a second as the walker does. What follows is all it can do; the
/// director asks only for under his cap and on it (see `Want`). It keeps to him: beside him, on his
/// cap, asleep beside him or hidden under the cap. When the place it wants changes it hops there, 0.4 s a hop, and as
/// he walks it keeps to its place on him. At his tea it sits across the table from him, or on the railing beside him
/// where he leans with his mug.
///
/// It never jumps in sight apart from him: whatever the want does, no tick moves it more than 12 pt as drawn, along
/// a path that does not break. At rest on or under his cap it is carried with the cap, however far
/// he is put at once (a ride's jump), since he jumps as far. A new want re-aims it from where it is, mid-hop. Only a still scene puts it somewhere new at once, where
/// nothing is seen to move, and a resize moves it on the ground with him, as his place moves with the scene.
///
/// While the walker has him inside a door or a hidden edge it is carried with him, unseen, and on the update he
/// shows again it is at the place it wants then (`carried`): on his cap when he comes out by a way (under it by a
/// tucked one), and beside him, in sight with him, when a hidden edge without a way ends his route there. On a way it
/// does not hop: on his cap it rides with the cap, and off it it keeps to its place on him at `maxStep` a tick.
///
/// Between on his cap and under it lies only its depth: it sinks through the cap's top `sinkStep` points a tick until
/// nothing of it is drawn, and rises the same way, at the cap's spot all the while and going with the cap wherever
/// the cap goes.
///
/// Every point here is its feet, `ManSprites.klumpFeet`, in scene pixels; `KlumpPlacement` turns that into its box.
public struct Klump {
    /// Where it can be. Since the klump moved into his hat the director asks only for `onCap` and `underCap`;
    /// the other places are kept here
    /// with their tests for the day it comes out again. Asked for one of them from under the cap it is whole on one
    /// tick, as it was before it could glide.
    public enum Want: Equatable, Sendable {
        /// On the ground just right of his box, or left of it where the layer ends.
        case besideMan(ManPlacement)
        /// On the cap's top row, his box's top, centred on him.
        case onCap(ManPlacement)
        /// Beside him, asleep.
        case asleep(ManPlacement)
        /// Under his cap, hidden; it goes there by the cap's top and comes out the same way.
        case underCap(ManPlacement)
        /// Sitting on the ground at his back side, away from the water or the grill, clear of his box and on his
        /// feet's row, and watching his line or his fire past him: `watch`, looking the way he faces (rulings R10,
        /// R15). Where the layer ends behind him, on his other side.
        case onStone(ManPlacement)
        /// Leaning against his side: `lean`, toward him.
        case leaning(ManPlacement)
        /// On the ground across the tea table from him, `tableReach` points from his middle on the side he faces,
        /// facing him. `row` is the ground's row there, which the director knows and his placement does not.
        case acrossTable(ManPlacement, row: Int)
        /// On the top of the railing beside him while he leans there with his mug, `railReach` points from his middle
        /// on his back side (his elbow's side), looking the way he does. `row` is the row over the rail's top, which
        /// the director works out from his feet.
        case onRail(ManPlacement, row: Int)
    }

    /// How far from his middle its foot's middle is across the tea table: clear of the table, his book and his cup.
    static let tableReach = 28.0

    /// The x of its feet across the table from him.
    static func feetAcrossTable(from m: ManPlacement) -> Double {
        Double(m.x) + Double(ManSprites.pointSize.width) / 2 + (m.facingRight ? tableReach : -tableReach)
    }

    /// How far from his middle its foot's middle is on the rail beside him: clear of his elbow in `cup` and `sip`.
    static let railReach = 20.0
    /// How far over his feet its feet are on the rail: the row over a railing 6 tall.
    static let railTall = ManReach.teaRail

    /// The x of its feet on the rail beside him, on his back side.
    static func feetOnRail(from m: ManPlacement) -> Double {
        Double(m.x) + Double(ManSprites.pointSize.width) / 2 + (m.facingRight ? -railReach : railReach)
    }

    /// How far into his box the klump leans: its glow and its outline's first column overlap his box, so its body
    /// touches his side.
    static let leanInto = 2.0

    /// The depth at which nothing of it is drawn: its 15 drawn rows, rounded up to whole steps.
    public static let sunk = 16
    /// How far it sinks or rises a tick, in points.
    public static let sinkStep = 2
    /// The lowest row it draws seated is its feet's row plus this: its outline and glow under its foot.
    public static let cutUnderFeet = 1

    static let ticksPerSecond = 24.0
    /// The hop between two places on him.
    static let hopSeconds = 0.4
    static let hopHeight = 6.0
    /// The most it moves a tick, in pt. Drawn on whole points, its box can move a point more in x and in y, so
    /// 10.5 here keeps every drawn step under the plan's 12 pt.
    static let maxStep = 10.5
    /// A way moves him at most this a tick as drawn; on his cap the klump moves with him by as much.
    static let wayStep = 12.0
    /// A place on him that lies further than this is hopped to; a nearer one, as he walks, is kept to.
    static let keepStep = 6.0
    /// How much the man's extent on a way grows for the klump on his cap: its box reaches 16 pt over his top, and 19
    /// leaves it 3 pt to lag behind him on a way down; its 15 pt box centred on his 23 is inside his width, and 8 pt a
    /// side gives it room to lag sideways.
    static let wayGrowth = (up: 19, side: 8)

    /// A point of the scene, a small klump's feet as well as its own (`Brood`).
    struct Point: Equatable {
        var x: Double
        var y: Double

        func distance(to p: Point) -> Double { ((p.x - x) * (p.x - x) + (p.y - y) * (p.y - y)).squareRoot() }
    }

    /// The tick of its clock a finite time falls in.
    static func tick(at t: TimeInterval) -> Int {
        Int(min(max(t * ticksPerSecond + 1e-9, 0), 1e15).rounded(.down))
    }

    /// One hop from a point to the place on him.
    private struct Hop {
        var from: Point
        var start: Int
    }

    private var position: Point
    private var want: Want?
    private var hop: Hop?
    private var facingRight = true
    /// How deep in his cap it is, 0...`sunk`. A new klump is under the cap.
    private var depth = Klump.sunk
    /// At rest on or under his cap at the end of the last update: it goes with the cap wherever the cap goes while
    /// it is still wanted there.
    private var sheltered = false
    private var lastTick: Int?
    private var clock = 0
    private var layerWidth: Int?

    /// A klump with its feet at the spot: x that point's x, feetRow its row.
    public init(at spot: ManSpot) {
        position = Point(x: Double(spot.x), y: Double(spot.feetRow))
    }

    /// At the place its want asks, with no hop left.
    public var arrived: Bool {
        guard let want else { return true }
        return atGoal(want) && (Self.depthTarget(want) ?? depth) == depth
    }

    /// Wanted under his cap and wholly there: at the cap's spot with nothing of it drawn and no hop left.
    public var underHisCap: Bool {
        if case .underCap? = want { return arrived }
        return false
    }

    /// At its want's spot with no hop left, whatever its depth.
    private func atGoal(_ want: Want) -> Bool { hop == nil && position.distance(to: goal(want)) < 1e-6 }

    /// The depth a want asks: full under the cap, none on it, and nil for a place that is not the cap.
    private static func depthTarget(_ want: Want) -> Int? {
        switch want {
        case .underCap: return sunk
        case .onCap: return 0
        default: return nil
        }
    }

    // MARK: The clock

    /// Advances to the time with this want and returns where it is. A new want re-aims it from where it is. With
    /// `still` it is at the want's place at once. A time that is not finite, or lies before the last, moves it nowhere.
    ///
    /// `carried`: the walker hides him, or hid him at the last update. It is at the want's place at once, unseen, with
    /// no hop left, and hidden while the want's man is: on the update he shows again it is where it wants to be then,
    /// on his cap when he comes out by a way, so it comes out with him and never flies after him alone.
    public mutating func update(want new: Want, at t: TimeInterval, still: Bool, carried: Bool) -> KlumpPlacement {
        guard t.isFinite else { return placement() }
        let now = Self.tick(at: t)
        if lastTick == nil {
            lastTick = now
            clock = now
        }
        want = new
        if Self.depthTarget(new) == nil { depth = 0 }
        // He is out of sight where he stands (a script's hidden step) and it is wanted under his cap: it is wholly
        // under at once, with him, rather than sinking on alone where his cap was. Never the other way: nothing
        // puts it whole on the cap of a man nobody sees.
        if Self.depthTarget(new) == Self.sunk, Self.man(of: new).hidden { depth = Self.sunk }
        if still || carried {
            hop = nil
            position = goal(new)
            depth = Self.depthTarget(new) ?? 0
            lastTick = max(now, lastTick ?? now)
            clock = lastTick ?? now
            var placed = placement()
            if carried, Self.man(of: new).hidden { placed.hidden = true }
            sheltered = shelteredNow()
            return placed
        }
        if let last = lastTick, now > last {
            var k = last
            while k < now {
                tick()
                k += 1
                if arrived { break }
            }
        }
        lastTick = max(now, lastTick ?? now)
        clock = lastTick ?? clock
        sheltered = shelteredNow()
        return placement()
    }

    /// It starts where it sits, as he strikes at a bite: a hop in place from the tick of `t`, `hopHeight` up and down
    /// again in `hopSeconds`, after which it sits on in its pose. On the stone it keeps looking the way he faces. Only
    /// at rest: a startle during a hop is none, and so is one while it is in his cap or gliding through its top,
    /// where a hop would be drawn through the cut.
    public mutating func startle(at t: TimeInterval) {
        guard t.isFinite, hop == nil, let want else { return }
        if let target = Self.depthTarget(want), depth != 0 || target != 0 { return }
        let now = Self.tick(at: t)
        hop = Hop(from: position, start: max(now, lastTick ?? now))
        if case let .onStone(m) = want { facingRight = m.facingRight }
    }

    /// The layer changed size, and the man, his place having moved with its anchor, moved by `manMoved` in points.
    /// It moves as he did, a hop's start with it, so it stays where it was beside him. Nothing is pulled inside the
    /// layer here, which would be a jump; every place it goes to is inside.
    public mutating func resize(layerWidth: Int, manMoved: (x: Double, y: Double) = (0, 0)) {
        guard layerWidth > 0 else { return }
        self.layerWidth = layerWidth
        guard manMoved.x.isFinite, manMoved.y.isFinite else { return }
        func moved(_ p: Point) -> Point { Point(x: p.x + manMoved.x, y: p.y + manMoved.y) }
        position = moved(position)
        if let hop { self.hop = Hop(from: moved(hop.from), start: hop.start) }
    }

    // MARK: Aiming

    /// At rest on or under his cap, at any depth, he in sight or not: the only place it is carried from, so from
    /// anywhere else his cap is still hopped to.
    private func shelteredNow() -> Bool {
        guard let want, Self.depthTarget(want) != nil else { return false }
        return atGoal(want)
    }

    /// The man a want is about.
    static func man(of want: Want) -> ManPlacement {
        switch want {
        case let .besideMan(m), let .onCap(m), let .asleep(m), let .underCap(m), let .onStone(m), let .leaning(m),
            let .acrossTable(m, _), let .onRail(m, _):
            return m
        }
    }

    /// The man's way as the klump has it: his clip, and his extent grown by `wayGrowth` up and to each side.
    static func way(for man: ManPlacement) -> WayState? {
        guard let way = man.way else { return nil }
        let e = way.extent, g = wayGrowth
        return WayState(
            clip: way.clip,
            extent: SceneBox(x: e.x - g.side, y: e.y - g.up, width: e.width + 2 * g.side, height: e.height + g.up),
            place: way.place, tucked: way.tucked)
    }

    /// The point its feet go to for a want.
    private func goal(_ want: Want) -> Point {
        let manWidth = Double(ManSprites.pointSize.width), manHeight = Double(ManSprites.pointSize.height)
        switch want {
        case let .besideMan(m), let .asleep(m):
            return Point(x: side(of: m, right: true, into: 0), y: Double(m.feetRow))
        case let .onStone(m):
            return Point(x: side(of: m, right: !m.facingRight, into: 0), y: Double(m.feetRow))
        case let .leaning(m):
            return Point(x: side(of: m, right: true, into: Self.leanInto), y: Double(m.feetRow))
        case let .onCap(m), let .underCap(m):
            // His cap is as high as he is drawn: a script's lift raises it with him, and one under 0 is none.
            return Point(x: Double(m.x) + manWidth / 2, y: Double(m.feetRow) - manHeight - Double(max(m.lift, 0)))
        case let .acrossTable(m, row):
            return Point(x: Self.feetAcrossTable(from: m), y: Double(row))
        case let .onRail(m, row):
            return Point(x: Self.feetOnRail(from: m), y: Double(row))
        }
    }

    /// The x of its feet beside his box, on the side asked or, where the layer ends there, the other; its box `into`
    /// points over his.
    private func side(of m: ManPlacement, right: Bool, into: Double) -> Double {
        let manWidth = Double(ManSprites.pointSize.width)
        let feet = ManSprites.klumpFeet, box = Double(ManSprites.klumpPointSize.width)
        let rightX = Double(m.x) + manWidth - into, leftX = Double(m.x) - box + into
        let rightFits = layerWidth.map { rightX + box <= Double($0) } ?? true
        if right { return (rightFits ? rightX : leftX) + feet.x }
        return (leftX >= 0 ? leftX : rightX) + feet.x
    }

    /// Whether its want's place is right of the man's middle.
    private func rightOfHim(_ m: ManPlacement) -> Bool {
        guard let want else { return true }
        return goal(want).x >= Double(m.x) + Double(ManSprites.pointSize.width) / 2
    }

    // MARK: A tick

    private func seconds(since start: Int) -> Double { Double(clock - start) / Self.ticksPerSecond }

    private mutating func tick() {
        clock += 1
        guard let want else { return }
        let g = goal(want)
        // On or under his cap it moves with the cap at once, as far as he is put (a ride's jump, a lift that ends
        // as a script hides him), rather than hopping after him.
        if sheltered, hop == nil, Self.depthTarget(want) != nil {
            position = g
            glide(want)
            return
        }
        // On a way he moves faster than a hop could follow. On his cap it moves as the cap does, a step no longer than
        // his; anywhere else it keeps to its place on him at its fastest step.
        if Self.man(of: want).way != nil {
            hop = nil
            let onCap: Bool
            switch want {
            case .onCap, .underCap: onCap = true
            default: onCap = false
            }
            let moved = onCap && position.distance(to: g) <= Self.wayStep ? g : Self.toward(position, g, Self.maxStep)
            if abs(moved.x - position.x) > 1e-9 { facingRight = moved.x > position.x }
            position = moved
            glide(want)
            return
        }
        var desired = position
        var finished = false
        if let current = hop {
            let e = seconds(since: current.start) / Self.hopSeconds
            if e >= 1 {
                desired = g
                finished = true
            } else {
                desired = Self.hop(current.from, g, e)
            }
        } else if position.distance(to: g) <= Self.keepStep {
            desired = g
        } else {
            // It hops whole: a hop is never seen through the cap's cut.
            depth = 0
            hop = Hop(from: position, start: clock - 1)
            desired = Self.hop(position, g, 1 / (Self.ticksPerSecond * Self.hopSeconds))
        }
        let moved = Self.toward(position, desired, Self.maxStep)
        if abs(moved.x - position.x) > 1e-9 { facingRight = moved.x > position.x }
        position = moved
        // A hop whose time is up but which the step's cap held back from its end goes on until it gets there, in its
        // own pose: ended early, the next tick would find it short of its goal at rest and hop it on, a single
        // tick's rest between two hops.
        if finished, moved.distance(to: desired) <= 1e-6 { hop = nil }
        glide(want)
    }

    /// One tick of sinking or rising, only at the cap's spot with no hop left.
    private mutating func glide(_ want: Want) {
        guard let target = Self.depthTarget(want), atGoal(want) else { return }
        depth += min(max(target - depth, -Self.sinkStep), Self.sinkStep)
    }

    // MARK: Paths

    /// From a point toward another, at most `step` along the straight line.
    static func toward(_ a: Point, _ b: Point, _ step: Double) -> Point {
        let d = a.distance(to: b)
        if d <= step { return b }
        let f = step / d
        return Point(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
    }

    static func lerp(_ a: Point, _ b: Point, _ s: Double) -> Point {
        Point(x: a.x + (b.x - a.x) * s, y: a.y + (b.y - a.y) * s)
    }

    /// One hop, `s` from 0 to 1: the straight line lifted by a parabola `hopHeight` high.
    static func hop(_ a: Point, _ b: Point, _ s: Double) -> Point {
        let s = min(max(s, 0), 1)
        var p = lerp(a, b, s)
        p.y -= 4 * hopHeight * s * (1 - s)
        return p
    }

    // MARK: Where it is

    private func placement() -> KlumpPlacement {
        var pose = KlumpPose.rest
        var frame = 0
        var hidden = false
        var facing = facingRight
        if let hop {
            pose = .hop
            frame = Self.hopFrame(seconds(since: hop.start) / Self.hopSeconds)
        } else {
            switch want {
            case .asleep?: pose = .sleep
            case .underCap?: hidden = arrived
            case let .onStone(m)? where arrived:
                pose = .watch
                facing = m.facingRight
            case let .leaning(m)? where arrived:
                // Its lean is drawn toward its left: right of him it faces right, left of him it turns round.
                pose = .lean
                facing = rightOfHim(m)
            case let .acrossTable(m, _)? where arrived:
                // It sits on the side he faces, looking back at him.
                facing = !m.facingRight
            case let .onRail(m, _)? where arrived:
                // It looks out the way he does.
                facing = m.facingRight
            default: break
            }
        }
        let feet = ManSprites.klumpFeet
        let onOrUnderCap = want.map { Self.depthTarget($0) != nil } ?? false
        return KlumpPlacement(
            x: Int((position.x - feet.x).rounded()), feetRow: Int(position.y.rounded()), pose: pose, frame: frame,
            hidden: hidden, facingRight: facing, way: want.flatMap { Self.way(for: Self.man(of: $0)) },
            depth: depth, cut: onOrUnderCap ? Int(position.y.rounded()) + Self.cutUnderFeet : nil)
    }

    /// The hop's second frame, stretched, while it is in the air; the first, squashed, as it leaves and lands.
    private static func hopFrame(_ k: Double) -> Int {
        ManSprites.klumpFrames(.hop).count > 1 && inTheAir(k) ? 1 : 0
    }

    /// Whether a hop `k` of its length in is in the air, between leaving the ground and landing.
    static func inTheAir(_ k: Double) -> Bool {
        let s = k - k.rounded(.down)
        return s >= 0.2 && s < 0.8
    }
}
