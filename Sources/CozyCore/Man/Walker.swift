import Foundation

/// Where the man is and how he is drawn this tick.
public struct ManPlacement: Equatable, Sendable {
    /// His left edge and the row he stands on, in scene pixels, always on his own grid: x and
    /// horizonRow − feetRow whole multiples of `SceneGrid.manScale`. The engine draws each of his pixels as
    /// `manScale` × `manScale` scene pixels from there.
    public var x: Int
    public var feetRow: Int
    public var pose: ManPose
    public var frame: Int
    public var facingRight: Bool
    /// Inside, on a hidden or door edge.
    public var hidden: Bool
    /// The door he is going through, at the first place of a door edge, and how far open it stands, 0...1; nil
    /// while no door swings.
    public var door: DoorSwing?
    /// The place he has arrived at and stands at, by name; nil while he is on his way, turning, back onto the
    /// graph after a resize, or off it at a spot of his own. Two places at one spot are told apart: he is at the one
    /// he walked to.
    public var place: String?
    /// A moment that plays over his pose: its frame is drawn in place of the pose's, where he stands.
    public var moment: MomentFrame?
    /// Where his eyes look.
    public var gaze: ManGaze
    /// Points his feet are lifted over `feetRow`, where he stands, by a script's lift step (up Lighthouse's UFO beam); he is
    /// drawn that much higher, and `feetRow` stays his place's row.
    public var lift: Int
    /// The way he is on, at an end of a hidden or a door edge; nil off a way.
    public var way: WayState?
    /// The walker has him out of sight on a door or a hidden edge; never on a script's hidden step.
    public var inside: Bool
    /// At some tick of the `step` or `hold` that returned this the walker had him out of sight on a door or a hidden
    /// edge, whether or not he still is. `step` catches up every tick of a gap in one call, so `inside` alone can
    /// miss a whole door.
    public var wasInside: Bool
    /// The passage he is on, on every tick of a leg on a script edge; nil off one.
    public var passage: Passage?
    /// On every tick of a leg along an edge, the place he comes from and the one he goes to; at rest at a point along
    /// an edge, its two places in its own order; nil at a place and off the graph.
    public var between: Between?

    public init(
        x: Int, feetRow: Int, pose: ManPose, frame: Int, facingRight: Bool, hidden: Bool, door: DoorSwing? = nil,
        place: String? = nil, moment: MomentFrame? = nil, gaze: ManGaze = .straight, lift: Int = 0,
        way: WayState? = nil, inside: Bool = false, wasInside: Bool = false, passage: Passage? = nil,
        between: Between? = nil
    ) {
        self.x = x
        self.feetRow = feetRow
        self.pose = pose
        self.frame = frame
        self.facingRight = facingRight
        self.hidden = hidden
        self.door = door
        self.place = place
        self.moment = moment
        self.gaze = gaze
        self.lift = lift
        self.way = way
        self.inside = inside
        self.wasInside = wasInside
        self.passage = passage
        self.between = between
    }
}

/// Two places he is between: on a leg, the one he comes from and the one he goes to.
public struct Between: Equatable, Sendable {
    public var from: String
    public var to: String

    public init(from: String, to: String) {
        self.from = from
        self.to = to
    }
}

/// A passage as it plays: the script, the nest of its script edge by name, the tick of the script he is on (1 on its
/// first, `ticks` on its last) and how many it has. He stands at the edge's pixel, in sight, while it plays.
public struct Passage: Equatable, Sendable {
    public var script: String
    public var nest: String
    public var tick: Int
    public var ticks: Int

    public init(script: String, nest: String, tick: Int, ticks: Int) {
        self.script = script
        self.nest = nest
        self.tick = tick
        self.ticks = ticks
    }
}

/// A way he is on, in scene pixels.
public struct WayState: Hashable, Sendable {
    /// The rectangle he is seen through, absolute.
    public var clip: SceneBox
    /// The union of his box at every key of the way, absolute: everywhere he is drawn while it plays.
    public var extent: SceneBox
    /// The way's place: where he goes in or comes out.
    public var place: String
    /// The way has the klump under his cap (`Way.tucked`).
    public var tucked: Bool

    public init(clip: SceneBox, extent: SceneBox, place: String, tucked: Bool = false) {
        self.clip = clip
        self.extent = extent
        self.place = place
        self.tucked = tucked
    }
}

/// A door swinging as the man goes through it: the place its door edge starts from, and how far open it stands.
public struct DoorSwing: Equatable, Sendable {
    public var place: String
    /// 0 shut to 1 wide open.
    public var open: Double

    public init(place: String, open: Double) {
        self.place = place
        self.open = open
    }
}

/// The man walking a `PlaceGraph` on a clock of 24 ticks a second. He moves at most one of his pixels
/// a tick, whatever the time between two `step` calls, and never jumps except across a hidden or door
/// edge, where he is out of sight for the edge's seconds, or when `jump` is asked of him for a still scene.
///
/// A door edge's door is at its first place, and it swings as fyr's does (routine.ts:29-35, 61-67; walk.ts:107).
/// Going in, he stands in the doorway while it opens over 0.6 s, is gone at 1 s, and it shuts from 1.4 to 2 s
/// behind him. Coming out, it opens over the 0.6 s before he steps into the doorway, 0.4 s before the edge ends,
/// and shuts from 0.8 to 1.4 s after it, behind him. A door edge takes at least `doorSeconds`.
///
/// An end of a hidden or a door edge can have a way: a short movement he plays in sight, inside the edge's own
/// seconds, keyed in scene pixels from the end's place. The way in at the leg's start plays from its first tick, and
/// the way out at its end over its last ticks, its last key on the tick he arrives; he is out of sight only between.
/// A way at a door edge's first place takes the place of its doorway, and the door swings as the way's keys say.
public struct Walker {
    /// The least a door edge takes: its door's swing.
    public static let doorSeconds = 2.0

    /// His pixels a second [mitt]: 12 and 24 pt while he is 1 pt a pixel, fyr's keeper's walk being 0.4 s a
    /// second, 12.8 pt at s = 32 (walk.ts:9).
    public static let walkSpeed = 12.0, runSpeed = 24.0

    /// Where he stands at rest. Along a walk edge: the edge's two places in the edge's own order, his pixels from
    /// `from`, and the edge's length when the stop was taken (`PlaceGraph.point(of:)` puts it as far along at another
    /// size). At a place: `from == to`, `steps` and `of` 0. A point on an edge's first or last pixel is the place there.
    public struct Stop: Equatable, Sendable {
        public var from: String
        public var to: String
        public var steps: Int
        public var of: Int

        public init(from: String, to: String, steps: Int, of: Int) {
            self.from = from
            self.to = to
            self.steps = steps
            self.of = of
        }
    }

    static let ticksPerSecond = 24.0
    /// A turn is 0.3 s of the `turn` pose before he walks the other way.
    static let turnTicks = 8
    /// Coming out of a door's own doorway, he is in sight in it from this far into its swing.
    static let inSightInDoorway = 0.6
    static let longestSearch = 24 * 3600

    private struct Leg {
        /// Index into the graph's edges; -1 for the short walk back onto the graph after a resize.
        var edge: Int
        var forward: Bool
        /// Steps taken on a walking leg, ticks spent in a hiding one.
        var done: Int
        /// A walking leg's steps: its edge's length, or fewer on a leg that ends at a point along it.
        var length: Int
        var hides: Bool
        var rejoin: [PlaceGraph.Pixel] = []
        /// On a hiding leg, the ticks of the way in at its start and of the way out at its end; 0 without one.
        var inTicks = 0
        var outTicks = 0
        /// On a script edge's leg, the script it plays and its ticks, chosen as the leg begins: re-aimed on it at
        /// another speed, he still plays the one he began.
        var played: (script: String, ticks: Int)?

        /// The leg moves on a tick at a time, not a step at a time: it hides him or plays a script.
        var ticked: Bool { hides || played != nil }
    }

    /// A way as it plays: its keys in the order played, each on its tick from the way's start.
    private struct PlayedWay {
        var place: String
        var keys: [(tick: Int, key: WayKey)]
        var clip: WayClip
        var tucked: Bool
        var ticks: Int { keys.last?.tick ?? 0 }
        var opens: Bool { keys.contains { $0.key.open > 0 } }
    }

    /// Where a way has him on a tick: his offset from the place, how he is drawn, and how far its door stands open.
    private struct WayFrame {
        var dx: Int
        var dy: Int
        var pose: ManPose
        var facingRight: Bool
        var open: Double
    }

    private var graph: PlaceGraph
    private var at: String
    /// Where he stands when no leg moves him. It differs from the place `at` only when a resize
    /// changed the edges under him (`stray`); `step` then walks him back to `at` by itself.
    private var rest: PlaceGraph.Pixel
    private var stray = false
    private var leg: Leg?
    /// At rest at a point along a walk edge, not at a place: the edge and his pixel on it in its own order, strictly
    /// between its ends. Nil at a place and whenever a leg moves him.
    private var point: (edge: Int, at: Int)?
    private var route: [(edge: Int, forward: Bool)] = []
    /// The stop the route's last leg ends at, short of its edge's end; resolved on the graph as that leg begins.
    private var routeStop: Stop?
    private var run = false
    private var facingRight = true
    private var turning = 0
    private var progress = 0.0
    private var moving = 0
    private var lastTick: Int?
    /// The tick the clock is at while it ticks, so a door left swinging knows when he came out.
    private var clock = 0
    /// Whether a tick of the step or hold being made had him inside; see `ManPlacement.wasInside`.
    private var wasInside = false
    /// The door he last came out of and the tick its edge ended at: it shuts behind him after that.
    private var doorBehind: (place: String, endTick: Int)?
    /// The tick of his clock at which he last came to rest at the end of a run, nil before any: the cap's settle
    /// starts there. A walk's end leaves it as it was.
    public private(set) var runEndTick: Int?
    /// Set by the director each update. While true, a hiding leg whose start has a way does not begin: he stands where
    /// he is, in sight, until it is false.
    public var holdsBeforeWay = false

    public init(graph: PlaceGraph, at place: String) {
        self.graph = graph
        self.at = place
        self.rest = graph.pixel(place) ?? PlaceGraph.Pixel(x: 0, y: 0)
    }

    public var arrived: Bool {
        leg == nil && route.isEmpty && turning == 0 && !stray
    }

    /// The next leg to begin, with none under way, is a hiding one whose way in is tucked: he stands at its start, or
    /// turns or comes back onto the graph before it, and the klump goes under his cap for it. The director has no
    /// reader of this while the klump lives under his cap; it is kept with the format's `tucked`, which it answers.
    public var beforeTuckedWay: Bool {
        guard leg == nil, !stray, let r = route.first else { return false }
        let e = graph.edges[r.edge]
        return e.kind != .walk && (r.forward ? e.ways?.from : e.ways?.to)?.tucked == true
    }

    /// The route he is now on passes a door or a hidden edge that takes him out of sight: the leg he is on, or one
    /// still ahead. A hidden edge whose way stays in sight (`Way.sight`) never does.
    public func routeHides() -> Bool {
        let unseen = { (i: Int) in Self.hides(self.graph.edges[i]) && self.graph.edges[i].ways?.inSight != true }
        return leg.map { $0.edge >= 0 && unseen($0.edge) } == true || route.contains { unseen($0.edge) }
    }

    /// A door or a hidden edge has him out of sight; a walk or a script edge never does.
    private static func hides(_ e: PlaceGraph.Edge) -> Bool { e.kind == .hidden || e.kind == .door }

    /// From where he stands at rest, the first leg of the way to the place is a script edge.
    public func startsWithPassage(to place: String, run: Bool) -> Bool {
        guard leg == nil, point == nil, !stray, let first = shortest(from: at, to: place, run: run)?.path.first
        else { return false }
        return graph.edges[first.edge].kind == .script
    }

    /// The place he stands at when he has arrived, nil while anything still moves him and at a point along an edge.
    public var restingAt: String? { arrived && point == nil ? at : nil }

    /// Where he stands when he has arrived, a place or a point along a walk edge; nil while anything moves him and
    /// while he is off the graph.
    public var stop: Stop? {
        guard arrived else { return nil }
        guard let p = point else { return Stop(from: at, to: at, steps: 0, of: 0) }
        let e = graph.edges[p.edge]
        return Stop(from: e.a, to: e.b, steps: p.at, of: e.length)
    }

    /// On the last ticks of a hiding leg coming out, where he already stands still in sight: out of a way whose keys
    /// no longer move or turn him from the tick before this one to its last, or in a door's own doorway, in sight
    /// since the tick before. The stop he will be at rest on when the leg ends, its far place; nil otherwise.
    public var standingOut: Stop? {
        guard let l = leg, l.hides, l.edge >= 0, !stray else { return nil }
        let e = graph.edges[l.edge]
        let end = l.forward ? e.b : e.a
        if let now = wayNow(l) {
            guard now.out, now.tick > 0 else { return nil }
            let was = Self.frame(of: now.way, at: now.tick - 1)
            let still = now.way.keys.allSatisfy {
                $0.tick < now.tick || $0.key.dx == was.dx && $0.key.dy == was.dy && $0.key.facingRight == was.facingRight
            }
            return still ? Stop(from: end, to: end, steps: 0, of: 0) : nil
        }
        guard let d = doorway(of: l), d.out, d.swing - 1 / Self.ticksPerSecond >= Self.inSightInDoorway else { return nil }
        return Stop(from: end, to: end, steps: 0, of: 0)
    }

    /// Off the theme's graph: on his way back onto it after a resize changed the edges under him.
    public var offGraph: Bool { stray }

    // MARK: Aiming

    /// Re-aims mid-walk from where he is: he finishes the step he is on, then turns round if the
    /// shortest way is back. Inside a hidden or door edge he comes out first, and on a script edge he plays it to its
    /// end. False, and nothing changes, if there is no way to the place. With `walkOnly` the search follows only walk
    /// edges, so he is never taken out of sight; no such way is no way.
    @discardableResult
    public mutating func go(to place: String, run: Bool, walkOnly: Bool = false) -> Bool {
        guard let best = way(to: place, run: run, walkOnly: walkOnly) else { return false }
        self.run = run
        setOff(toward: best.node)
        route = best.path
        routeStop = nil
        return true
    }

    /// To the stop by the shortest whole way. On a leg or at a point on the stop's own edge he goes straight along it,
    /// turning first when it is behind him; from anywhere else by the end of the edge that makes the whole way
    /// shortest, then along it. A stop at a place is `go(to: place, run:)`. False, and nothing changes, when the graph
    /// has no such edge or no way to it.
    @discardableResult
    public mutating func go(to stop: Stop, run: Bool) -> Bool {
        if stop.from == stop.to { return go(to: stop.from, run: run) }
        guard let (i, k) = graph.along(stop) else { return false }
        let e = graph.edges[i]
        if k == 0 { return go(to: e.a, run: run) }
        if k == e.length { return go(to: e.b, run: run) }
        if let here = along(i) {
            self.run = run
            route = []
            routeStop = nil
            point = nil
            if here == k {
                leg = nil
                turning = 0
                progress = 0
                point = (i, k)
            } else {
                let forward = k > here
                leg = Leg(
                    edge: i, forward: forward, done: forward ? here : e.length - here,
                    length: forward ? k : e.length - k, hides: false)
            }
            return true
        }
        let viaA = way(to: e.a, run: run, walkOnly: false).map { ($0, $0.cost + Double(k), true) }
        let viaB = way(to: e.b, run: run, walkOnly: false).map { ($0, $0.cost + Double(e.length - k), false) }
        guard let (best, _, forward) = [viaA, viaB].compactMap({ $0 }).min(by: { $0.1 < $1.1 }) else { return false }
        self.run = run
        setOff(toward: best.node)
        route = best.path + [(i, forward)]
        routeStop = stop
        return true
    }

    /// His pixel along edge `i` in its own order, at a point on it or on a walking leg along it; nil elsewhere.
    private func along(_ i: Int) -> Int? {
        if let p = point { return p.edge == i ? p.at : nil }
        guard let l = leg, l.edge == i, !l.ticked else { return nil }
        return l.forward ? l.done : graph.edges[i].length - l.done
    }

    /// The leg he sets out on, as for a re-aim: the one under way, or from a point the leg along its edge toward its
    /// `b`; nil at a place or off the graph with no leg.
    private func departing() -> Leg? {
        leg ?? point.map { Leg(edge: $0.edge, forward: true, done: $0.at, length: graph.edges[$0.edge].length, hides: false) }
    }

    /// The shortest way to the place from where he is, and the node it leaves from: from a walking leg or a point
    /// either end of its edge, each at its distance; from a hiding or script edge's leg its end; else where he stands.
    private func way(to place: String, run: Bool, walkOnly: Bool)
        -> (path: [(edge: Int, forward: Bool)], cost: Double, node: String)?
    {
        guard graph.pixel(place) != nil else { return nil }
        var options: [(node: String, cost: Double)] = []
        if let l = departing(), l.edge >= 0 {
            let e = graph.edges[l.edge]
            // A walking leg that ends at a point short of its edge's end still leaves by the edge's ends.
            let full = l.ticked ? l.length : e.length
            let end = l.forward ? e.b : e.a, start = l.forward ? e.a : e.b
            options.append((end, Double(full - l.done)))
            if !l.ticked { options.append((start, Double(l.done))) }
        } else if let l = leg {
            options.append((at, Double(l.length - l.done)))
        } else {
            options.append((at, 0))
        }
        var best: (path: [(edge: Int, forward: Bool)], cost: Double, node: String)?
        for o in options {
            guard let p = shortest(from: o.node, to: place, run: run, walkOnly: walkOnly) else { continue }
            let cost = o.cost + p.cost
            if best == nil || cost < best!.cost { best = (p.path, cost, o.node) }
        }
        return best
    }

    /// He sets out toward the node a way leaves from: a walking leg or a point turns into the leg along its edge to
    /// that end, the whole edge; a leg already going there goes on.
    private mutating func setOff(toward node: String) {
        guard let l = departing(), l.edge >= 0 else { return }
        point = nil
        let e = graph.edges[l.edge]
        if l.ticked {
            leg = l
        } else if node == (l.forward ? e.b : e.a) {
            var m = l
            m.length = e.length
            leg = m
        } else {
            leg = Leg(edge: l.edge, forward: !l.forward, done: e.length - l.done, length: e.length, hides: false)
        }
    }

    /// He stops. On a walking leg he stops on the pixel he is on and is at rest there, a turn under way dropped and
    /// facing as he did; on a hiding leg, a script edge's or the short walk back onto the graph he finishes the leg
    /// and stops at its end. The rest of his route is dropped either way.
    public mutating func halt() {
        route = []
        routeStop = nil
        guard let l = leg, l.edge >= 0, !l.ticked else { return }
        let e = graph.edges[l.edge]
        let k = l.forward ? l.done : e.length - l.done
        leg = nil
        turning = 0
        progress = 0
        moving = 0
        // On an end pixel he is at the place the leg left from until he has taken a step, then at the one it goes to;
        // where the two share a pixel only that tells them apart.
        let start = l.forward ? e.a : e.b, goal = l.forward ? e.b : e.a
        comeToRest(onEdge: l.edge, at: k, else: l.done == 0 ? start : goal)
        if run { runEndTick = clock }
    }

    /// He stands at rest at pixel `k` of the edge: at that point strictly between its ends, else at `place`, the end
    /// he is at, which the caller names since an edge's two places may share its one pixel.
    private mutating func comeToRest(onEdge i: Int, at k: Int, else place: String) {
        let e = graph.edges[i]
        if k > 0 && k < e.length {
            point = (i, k)
            rest = e.points[k]
        } else {
            point = nil
            at = place
            rest = graph.pixel(at) ?? rest
        }
    }

    /// For a still scene only, where nothing moves, so nothing is seen to jump: he stands at the place at once, with
    /// no leg, route or turn left. False, and nothing changes, for a place the graph does not have.
    @discardableResult
    public mutating func jump(to place: String) -> Bool {
        guard let p = graph.pixel(place) else { return false }
        settle(at: p)
        at = place
        return true
    }

    /// Sets him down at a pixel, where a ride left him: he stands there, and before he goes anywhere he walks the
    /// straight line back onto the graph at the nearest place an edge touches, as after a resize, so nothing springs
    /// and he is never left at a place no way leads from. At such a place's own pixel he simply stands at it. On a
    /// graph without edges the nearest place of all. Among places as near as the nearest, he stands at the first of
    /// `preferred` (the places the ride's keys name) rather than the first by name, so where two places share a pixel
    /// he is at the one the ride named.
    public mutating func strand(atX x: Int, feetRow: Int, preferring preferred: [String] = []) {
        settle(at: graph.clamped(graph.pixel(atX: x, feetRow: feetRow)))
        let onPaths = Set(graph.edges.filter(\.resolved).flatMap { [$0.a, $0.b] })
        let g = graph, here = rest
        let steps = { (place: String) in g.pixel(place).map { max(abs($0.x - here.x), abs($0.y - here.y)) } }
        let nearest = graph.placesByDistance(to: rest).first(where: { onPaths.contains($0) })
            ?? graph.nearestPlace(to: rest)
        let tied = nearest.flatMap { n in
            preferred.first { steps($0) != nil && steps($0) == steps(n) && (onPaths.contains($0) || !onPaths.contains(n)) }
        }
        if let near = tied ?? nearest {
            at = near
            stray = graph.pixel(near) != rest
        } else {
            stray = false
        }
    }

    private mutating func settle(at p: PlaceGraph.Pixel) {
        leg = nil
        point = nil
        route = []
        routeStop = nil
        turning = 0
        progress = 0
        moving = 0
        stray = false
        // Set down off a leg, he is no longer on a run: a rejoin leg after it is a walk, and its end no run's end.
        run = false
        rest = p
    }

    /// Seconds to reach the place from where he is, running or walking; nil if there is no way.
    public func seconds(to place: String, run: Bool) -> Double? {
        var w = self
        // A held way in waits for the director, which this count does not run.
        w.holdsBeforeWay = false
        guard w.go(to: place, run: run) else { return nil }
        var ticks = 0
        while !w.arrived {
            if ticks >= Self.longestSearch { return nil }
            w.tick()
            ticks += 1
        }
        return Double(ticks) / Self.ticksPerSecond
    }

    /// Faces him as something else drew him, so his next leg turns, or does not, from there: the director, as a
    /// passage's steps face him.
    public mutating func face(right: Bool) { facingRight = right }

    /// The same spot on a graph for a new size, relative to the place he stands at or walks toward: at a place he
    /// stays on it, and on his way he keeps his distance to where the leg ends, which has moved with its anchor, kept
    /// inside the new layer. On the same edge when the edge only moved; when it stretched or shrank under him he
    /// walks straight from there to its end, then on along his route. If the edges themselves changed under him,
    /// the leg and the route are dropped and he stays where he stands, moved inside the new layer; `step` walks him
    /// back onto the graph by itself. At a point along an edge he stays as far along it when the new graph has the
    /// edge, else he is off the graph as there; on his way to such a point it lies as far along.
    public mutating func resize(_ new: PlaceGraph) {
        let old = graph
        func same(_ i: Int) -> Bool {
            i >= 0 && i < old.edges.count && i < new.edges.count && new.edges[i].resolved
                && old.edges[i].same(as: new.edges[i])
        }
        let legOK = leg.map { $0.edge < 0 || same($0.edge) } ?? true
        let routeOK = route.allSatisfy { same($0.edge) }
        let pointOK = point.map { same($0.edge) } ?? true
        if legOK && routeOK && pointOK {
            // A walking leg that ends at a point short of its edge's end: he is aimed at it again on the new graph.
            let aim = leg.flatMap { l -> Stop? in
                guard l.edge >= 0, !l.ticked else { return nil }
                let e = old.edges[l.edge], k = l.forward ? l.length : e.length - l.length
                return k > 0 && k < e.length ? Stop(from: e.a, to: e.b, steps: k, of: e.length) : nil
            }
            // On a hiding or a script edge's leg he stays at the tick he was on.
            if let l = leg, !l.ticked {
                // He keeps his distance to where the leg ends, which has moved with its anchor, kept inside the
                // layer: on the same edge when it only moved, else on a straight walk from there to its end.
                let here = position(), oldEnd = points(of: l).last ?? here
                let e = l.edge >= 0 ? new.edges[l.edge] : nil
                let end = e.map { l.forward ? $0.b : $0.a } ?? at
                if let target = new.pixel(end) {
                    let spot = new.clamped(PlaceGraph.Pixel(x: target.x + here.x - oldEnd.x, y: target.y + here.y - oldEnd.y))
                    let pts = e.map { l.forward ? $0.points : $0.points.reversed() } ?? []
                    let left = (l.edge >= 0 ? old.edges[l.edge].length : l.length) - l.done, done = pts.count - 1 - left
                    if !pts.isEmpty, done >= 0, pts[done] == spot {
                        leg = Leg(edge: l.edge, forward: l.forward, done: done, length: pts.count - 1, hides: false)
                    } else {
                        let line = PlaceGraph.line(spot, target)
                        at = end
                        stray = true
                        leg = Leg(edge: -1, forward: true, done: 0, length: line.count - 1, hides: false, rejoin: line)
                    }
                }
            }
            if stray, leg == nil { rest = new.clamped(rest) }
            graph = new
            if let p = point {
                let e = new.edges[p.edge], k = PlaceGraph.scaled(p.at, of: old.edges[p.edge].length, to: e.length)
                comeToRest(onEdge: p.edge, at: k, else: k == 0 ? e.a : e.b)
            }
            if let aim { go(to: aim, run: run) }
            return
        }
        let here = position()
        graph = new
        leg = nil
        point = nil
        routeStop = nil
        route = []
        turning = 0
        progress = 0
        rest = new.clamped(here)
        if let near = new.nearestPlace(to: rest) {
            at = near
            stray = new.pixel(near) != rest
        } else {
            stray = false
        }
    }

    // MARK: The clock

    /// Advances to the time and returns where he is. A time that is not finite, or that lies before
    /// the last one, moves him nowhere.
    public mutating func step(to t: TimeInterval) -> ManPlacement {
        wasInside = false
        if t.isFinite {
            let now = Int(min(max(t * Self.ticksPerSecond + 1e-9, 0), 1e15).rounded(.down))
            if let last = lastTick, now > last {
                var k = last
                clock = last
                while k < now && !arrived {
                    tick()
                    k += 1
                    if !wasInside && insideNow() { wasInside = true }
                }
            }
            lastTick = max(now, lastTick ?? now)
            clock = lastTick ?? clock
        }
        return placement()
    }

    /// Moves the clock to the time without moving him: while the scene stands still he stays where he
    /// stood, and when it moves again he walks on from there, with no ticks left over to catch up.
    ///
    /// A way is never left half played: held during a way out he is at its place, and during a way in he is gone.
    public mutating func hold(to t: TimeInterval) -> ManPlacement {
        wasInside = false
        if t.isFinite {
            let now = Int(min(max(t * Self.ticksPerSecond + 1e-9, 0), 1e15).rounded(.down))
            lastTick = max(now, lastTick ?? now)
            clock = lastTick ?? clock
        }
        if var l = leg, let now = wayNow(l) {
            if !now.out {
                facingRight = now.way.keys.last?.key.facingRight ?? facingRight
                l.done = l.inTicks + 1
            }
            // On the way out, or a way in with no hidden part after it, the leg is over; so it is once a way in that
            // lasts the whole leg (a way in sight) has played.
            if now.out || wayNow(l) != nil || l.done >= l.length {
                l.done = l.length
                if let last = wayOut(of: l)?.keys.last { facingRight = last.key.facingRight }
                end(l)
            } else {
                leg = l
            }
        }
        return placement()
    }

    private mutating func tick() {
        clock += 1
        if turning > 0 {
            turning -= 1
            if turning == 0 { facingRight.toggle() }
            return
        }
        if leg == nil {
            if stray {
                if let target = graph.pixel(at) {
                    let pts = PlaceGraph.line(rest, target)
                    leg = Leg(edge: -1, forward: true, done: 0, length: pts.count - 1, hides: false, rejoin: pts)
                } else {
                    stray = false
                }
            } else if let r = route.first {
                let e = graph.edges[r.edge]
                if Self.hides(e), holdsBeforeWay, (r.forward ? e.ways?.from : e.ways?.to) != nil {
                    moving = 0
                    return
                }
                route.removeFirst()
                var l = begin(r)
                // The route's last leg ends at the stop it was aimed at, short of its edge's end.
                if route.isEmpty, let s = routeStop {
                    routeStop = nil
                    if let (i, k) = graph.along(s), i == r.edge, !l.ticked {
                        l.length = r.forward ? k : graph.edges[i].length - k
                    }
                }
                leg = l
            }
        }
        guard var l = leg else {
            moving = 0
            return
        }
        if !l.hides, let dir = direction(of: l), dir != facingRight {
            turning = Self.turnTicks
            moving = 0
            return
        }
        moving += 1
        if l.ticked {
            l.done += 1
            // A way faces him as each of its keys is played, the last one on the tick he arrives.
            if let now = wayNow(l) { facingRight = Self.frame(of: now.way, at: now.tick).facingRight }
        } else {
            progress += (run ? Self.runSpeed : Self.walkSpeed) / Self.ticksPerSecond
            if progress >= 1 {
                progress -= 1
                l.done += 1
            }
        }
        if l.done >= l.length {
            end(l)
            // Two passages follow each other with no tick between: the next one's first tick is the tick this one
            // ends on, so he is never seen standing at the nest between the way in and the way out.
            if l.played != nil, let r = route.first, graph.edges[r.edge].kind == .script {
                route.removeFirst()
                var next = begin(r)
                next.done = 1
                leg = next
            }
        } else {
            leg = l
        }
    }

    /// The leg along a route's edge, before its first tick. A hiding leg lasts its edge's ticks and a script edge's
    /// its script's, each with one more on which he stands at the far end; a walking leg its steps.
    private func begin(_ r: (edge: Int, forward: Bool)) -> Leg {
        let e = graph.edges[r.edge]
        if let s = Self.script(of: e, forward: r.forward, run: run) {
            let n = max(1, Int((s.seconds * Self.ticksPerSecond).rounded()))
            return Leg(edge: r.edge, forward: r.forward, done: 0, length: n + 1, hides: false, played: (s.script, n))
        }
        let hides = Self.hides(e)
        var l = Leg(edge: r.edge, forward: r.forward, done: 0, length: hides ? ticks(of: e) + 1 : e.length, hides: hides)
        if hides {
            l.inTicks = wayIn(of: l)?.ticks ?? 0
            l.outTicks = wayOut(of: l)?.ticks ?? 0
        }
        return l
    }

    /// He is at the leg's end and the leg is over.
    private mutating func end(_ l: Leg) {
        if l.edge >= 0, !l.ticked {
            // A walking leg ends at its edge's far place when it runs the whole edge, else at a point short of it, or
            // at the place it left from when a stop that a resize rounded onto that end left it no steps.
            let e = graph.edges[l.edge]
            let whole = l.length >= e.length
            let place = whole == l.forward ? e.b : e.a
            comeToRest(onEdge: l.edge, at: l.forward ? l.length : e.length - l.length, else: place)
        } else if l.edge >= 0 {
            let e = graph.edges[l.edge]
            at = l.forward ? e.b : e.a
            // A door with a way at its place swings as the way's keys say, and is not left swinging behind him.
            if e.kind == .door && !l.forward && e.ways?.from == nil { doorBehind = (e.a, clock) }
            rest = graph.pixel(at) ?? rest
        } else {
            stray = false
            rest = graph.pixel(at) ?? rest
        }
        leg = nil
        if run, route.isEmpty, !stray { runEndTick = clock }
    }

    /// The script a script edge plays the way he goes on it: `into` from its foot, and from its nest `outQuick` on a
    /// run when it has one, else `out`. Nil on every other kind.
    private static func script(of e: PlaceGraph.Edge, forward: Bool, run: Bool) -> PlaceGraph.Timed? {
        e.played.map { forward ? $0.into : (run ? $0.outQuick ?? $0.out : $0.out) }
    }

    /// How many ticks a hiding edge keeps him out of sight: its seconds, rounded.
    private func ticks(of e: PlaceGraph.Edge) -> Int { max(1, Int((e.seconds * Self.ticksPerSecond).rounded())) }

    // MARK: Ways

    /// The way in at a hiding leg's start: the end's `into`, or its `out` played backwards.
    private func wayIn(of l: Leg) -> PlayedWay? {
        guard l.hides, l.edge >= 0 else { return nil }
        let e = graph.edges[l.edge]
        guard let way = l.forward ? e.ways?.from : e.ways?.to else { return nil }
        let keys: [WayKey]
        if let into = way.into {
            keys = into
        } else {
            // A stretch between two keys is drawn in the pose of the key it starts at. Played backwards it starts at
            // the other key, so each key takes the pose and facing of the key before it in `out`, and the stretch is
            // drawn as it was going out.
            let seconds = way.seconds, out = way.out
            keys = out.indices.reversed().map { i in
                var k = out[i]
                k.t = seconds - k.t
                if i > 0 {
                    k.pose = out[i - 1].pose
                    k.facingRight = out[i - 1].facingRight
                }
                return k
            }
        }
        return Self.played(keys, at: l.forward ? e.a : e.b, clip: way.clip, tucked: way.tucked)
    }

    /// The way out at a hiding leg's end.
    private func wayOut(of l: Leg) -> PlayedWay? {
        guard l.hides, l.edge >= 0 else { return nil }
        let e = graph.edges[l.edge]
        guard let way = l.forward ? e.ways?.to : e.ways?.from else { return nil }
        return Self.played(way.out, at: l.forward ? e.b : e.a, clip: way.clip, tucked: way.tucked)
    }

    private static func played(_ keys: [WayKey], at place: String, clip: WayClip, tucked: Bool) -> PlayedWay {
        PlayedWay(
            place: place, keys: keys.map { (max(0, Int(($0.t * ticksPerSecond).rounded())), $0) }, clip: clip,
            tucked: tucked)
    }

    /// The way the leg is on now and its tick: the way in on the leg's first `inTicks` ticks, the way out from
    /// `outTicks` before its end to its end, the end being the tick of its last key.
    private func wayNow(_ l: Leg) -> (way: PlayedWay, tick: Int, out: Bool)? {
        guard l.hides else { return nil }
        if l.inTicks > 0, l.done <= l.inTicks, let way = wayIn(of: l) { return (way, l.done, false) }
        if l.outTicks > 0, l.done >= l.length - l.outTicks, let way = wayOut(of: l) {
            return (way, l.done - (l.length - l.outTicks), true)
        }
        return nil
    }

    /// The way on a tick: straight between the keys either side of it, drawn as the key before it.
    private static func frame(of way: PlayedWay, at tick: Int) -> WayFrame {
        let keys = way.keys
        guard !keys.isEmpty else { return WayFrame(dx: 0, dy: 0, pose: .stand, facingRight: true, open: 0) }
        let i = keys.lastIndex { $0.tick <= tick } ?? 0
        let a = keys[i].key
        guard i + 1 < keys.count, keys[i].tick < tick else {
            return WayFrame(dx: a.dx, dy: a.dy, pose: a.pose, facingRight: a.facingRight, open: a.open)
        }
        let b = keys[i + 1].key
        let f = Double(tick - keys[i].tick) / Double(keys[i + 1].tick - keys[i].tick)
        return WayFrame(
            dx: Int((Double(a.dx) + Double(b.dx - a.dx) * f).rounded()),
            dy: Int((Double(a.dy) + Double(b.dy - a.dy) * f).rounded()),
            pose: a.pose, facingRight: a.facingRight, open: a.open + (b.open - a.open) * f)
    }

    /// The way's clip and the union of his box at every key, absolute, around its place's point.
    private func state(of way: PlayedWay) -> WayState? {
        guard let p = graph.point(way.place) else { return nil }
        let clip = SceneBox(x: p.x + way.clip.x, y: p.y + way.clip.y, width: way.clip.width, height: way.clip.height)
        let dxs = way.keys.map(\.key.dx), dys = way.keys.map(\.key.dy)
        let left = p.x + (dxs.min() ?? 0), right = p.x + (dxs.max() ?? 0) + PlaceGraph.manWidth
        let top = p.y + (dys.min() ?? 0) - PlaceGraph.manHeight, bottom = p.y + (dys.max() ?? 0)
        return WayState(
            clip: clip, extent: SceneBox(x: left, y: top, width: right - left, height: bottom - top), place: way.place,
            tucked: way.tucked)
    }

    private func points(of l: Leg) -> [PlaceGraph.Pixel] {
        if l.edge < 0 { return l.rejoin }
        let pts = graph.edges[l.edge].points
        return l.forward ? pts : pts.reversed()
    }

    /// Whether the leg runs rightwards, nil if it does not move sideways.
    private func direction(of l: Leg) -> Bool? {
        let pts = points(of: l)
        guard let first = pts.first, let last = pts.last else { return nil }
        return last.x == first.x ? nil : last.x > first.x
    }

    // MARK: Where he is

    /// Where he is in scene pixels, his left edge and feet row, as `step` would place him now.
    var spot: (x: Int, y: Int) { graph.scene(position()) }

    private func position() -> PlaceGraph.Pixel {
        guard let l = leg else {
            if let p = point { return graph.edges[p.edge].points[p.at] }
            return stray ? rest : (graph.pixel(at) ?? rest)
        }
        let pts = points(of: l)
        if let now = wayNow(l), let p = graph.point(now.way.place) {
            let f = Self.frame(of: now.way, at: now.tick)
            return graph.pixel(atX: p.x + f.dx, feetRow: p.y + f.dy)
        }
        // Coming out of a door he steps into its doorway, the leg's end, before it ends.
        if l.hides { return ((doorway(of: l)?.out ?? false) ? pts.last : pts.first) ?? rest }
        return pts.isEmpty ? rest : pts[min(l.done, pts.count - 1)]
    }

    /// On a door edge's leg: its door's place, whether he is coming out of it, and where its swing is, in seconds
    /// from when it starts to open (going in, the leg's start; coming out, a second before the leg ends).
    private func doorway(of l: Leg) -> (place: String, out: Bool, swing: Double)? {
        guard l.edge >= 0, l.hides else { return nil }
        let e = graph.edges[l.edge]
        // A way at the door's place takes the place of its doorway.
        guard e.kind == .door, e.ways?.from == nil else { return nil }
        if l.forward { return (e.a, false, Double(l.done) / Self.ticksPerSecond) }
        return (e.a, true, 1 - Double(l.length - l.done) / Self.ticksPerSecond)
    }

    static func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// The door's swing now: on a door edge's leg, or shutting behind him once he has come out.
    private func swing() -> DoorSwing? {
        if let l = leg, let now = wayNow(l), now.way.opens {
            return DoorSwing(place: now.way.place, open: Self.frame(of: now.way, at: now.tick).open)
        }
        if let l = leg, let d = doorway(of: l) {
            let opening = Self.smoothstep(0, 0.6, d.swing)
            return DoorSwing(place: d.place, open: d.out ? opening : opening * (1 - Self.smoothstep(1.4, 2.0, d.swing)))
        }
        if let behind = doorBehind {
            let after = Double(clock - behind.endTick) / Self.ticksPerSecond
            if after < 1.4 { return DoorSwing(place: behind.place, open: 1 - Self.smoothstep(0.8, 1.4, after)) }
        }
        return nil
    }

    /// Whether he is out of sight on a door or a hidden edge now.
    private func insideNow() -> Bool {
        guard let l = leg, l.hides else { return false }
        if wayNow(l) != nil { return false }
        if let d = doorway(of: l) { return d.out ? d.swing < Self.inSightInDoorway : d.swing >= 1 }
        return true
    }

    private func placement() -> ManPlacement {
        var hidden = leg?.hides ?? false
        if let l = leg, let d = doorway(of: l) { hidden = d.out ? d.swing < Self.inSightInDoorway : d.swing >= 1 }
        var pose = ManPose.stand
        var frame = 0
        if turning > 0 {
            pose = .turn
        } else if let l = leg, !l.ticked, l.length > 0 {
            pose = run ? .run : .walk
            let rate = ManSprites.frameRate(pose)
            let count = max(ManSprites.frames(pose).count, 1)
            frame = Int(Double(moving) * rate / Self.ticksPerSecond) % count
        }
        var facing = facingRight
        var way: WayState?
        if let l = leg, let now = wayNow(l) {
            let f = Self.frame(of: now.way, at: now.tick)
            hidden = false
            pose = f.pose
            facing = f.facingRight
            let rate = ManSprites.frameRate(pose)
            let count = max(ManSprites.frames(pose).count, 1)
            frame = Int(Double(moving) * rate / Self.ticksPerSecond) % count
            way = state(of: now.way)
        }
        let passage = leg.flatMap { l in
            l.played.map {
                Passage(script: $0.script, nest: graph.edges[l.edge].b, tick: min(max(l.done, 1), $0.ticks), ticks: $0.ticks)
            }
        }
        var between: Between?
        if let l = leg, l.edge >= 0 {
            let e = graph.edges[l.edge]
            between = l.forward ? Between(from: e.a, to: e.b) : Between(from: e.b, to: e.a)
        } else if let p = point {
            let e = graph.edges[p.edge]
            between = Between(from: e.a, to: e.b)
        }
        let s = graph.scene(position())
        return ManPlacement(
            x: s.x, feetRow: s.y, pose: pose, frame: frame, facingRight: facing, hidden: hidden, door: swing(),
            place: restingAt, way: way, inside: insideNow(), wasInside: wasInside || insideNow(),
            passage: passage, between: between)
    }

    // MARK: Routes

    /// Dijkstra over the resolved edges; a hidden edge costs the pixels he would walk in its seconds
    /// at the speed he goes, a door edge that and its own length too, and a script edge the seconds of the script he
    /// would play on it, as a hidden edge.
    private func shortest(from start: String, to goal: String, run: Bool, walkOnly: Bool = false)
        -> (path: [(edge: Int, forward: Bool)], cost: Double)?
    {
        let speed = run ? Self.runSpeed : Self.walkSpeed
        guard graph.pixel(start) != nil, graph.pixel(goal) != nil else { return nil }
        var dist: [String: Double] = [start: 0]
        var via: [String: (from: String, edge: Int, forward: Bool)] = [:]
        var done = Set<String>()
        while let (node, d) = dist.filter({ !done.contains($0.key) }).min(by: { ($0.value, $0.key) < ($1.value, $1.key) }) {
            if node == goal { break }
            done.insert(node)
            for (i, e) in graph.edges.enumerated() where e.resolved && (!walkOnly || e.kind == .walk) && (e.a == node || e.b == node) {
                let forward = e.a == node
                let next = forward ? e.b : e.a
                let w: Double
                switch e.kind {
                case .walk: w = Double(e.length)
                case .hidden: w = e.seconds * speed
                // A script edge's foot and nest share a pixel, so it weighs only its script's seconds.
                case .script: w = (Self.script(of: e, forward: forward, run: run)?.seconds ?? 0) * speed
                case .door: w = Double(e.length) + e.seconds * speed
                }
                if d + w < (dist[next] ?? .infinity) {
                    dist[next] = d + w
                    via[next] = (node, i, forward)
                }
            }
        }
        guard let total = dist[goal] else { return nil }
        var path: [(edge: Int, forward: Bool)] = []
        var cur = goal
        while cur != start, let v = via[cur] {
            path.append((v.edge, v.forward))
            cur = v.from
        }
        return (path.reversed(), total)
    }
}
