import Foundation

/// The theme's places and the edges between them, resolved for a layer of one size. Every place sits
/// on the man's own grid (`SceneGrid.manScale` scene pixels a step) and inside the layer; every walkable
/// edge is the straight line between its places, one of his pixels at a time.
public struct PlaceGraph {
    struct Pixel: Equatable {
        var x: Int
        var y: Int
    }

    /// A script and how long it plays.
    struct Timed: Equatable {
        var script: String
        var seconds: Double
    }

    /// The scripts a script edge plays each way, with their seconds.
    struct Played: Equatable {
        var into: Timed
        var out: Timed
        var outQuick: Timed?
    }

    struct Edge {
        var a: String
        var b: String
        var kind: EdgeKind
        var seconds: Double
        /// The ways at its ends, on a hidden or a door edge.
        var ways: PathWays?
        /// The scripts a script edge plays and their seconds: `into` from its foot `a` to its nest `b`, `out` back, and
        /// `outQuick` back on a run when it has one. Nil on every other kind, and on a script edge whose `into` or
        /// `out` has no seconds, which is then left unresolved.
        var played: Played?
        /// From `a` to `b`, in his pixels (x from the left, y rows of his pixels above the horizon row); one
        /// point per step, so at most one of his pixels apart on either axis. Empty if a place is unknown.
        var points: [Pixel]

        var resolved: Bool { !points.isEmpty }
        /// Steps along a walk or door edge, ticks' worth of distance for a hidden one; none for a script edge.
        var length: Int { max(points.count - 1, 0) }

        /// The same edge for the walker: the same places, kind, ways and scripts with the same seconds.
        func same(as o: Edge) -> Bool {
            a == o.a && b == o.b && kind == o.kind && ways == o.ways && played == o.played
        }
    }

    /// His grid, and his size in scene pixels: his box in points, a point a scene pixel.
    static let step = SceneGrid.manScale
    static let manWidth = Int((Double(ManSprites.pointSize.width) / SceneGrid.pointsPerPixel).rounded(.up))
    static let manHeight = Int((Double(ManSprites.pointSize.height) / SceneGrid.pointsPerPixel).rounded(.up))

    let horizonRow: Int
    /// The layer's size in scene pixels.
    let width: Int, height: Int
    let edges: [Edge]
    private let pixels: [String: Pixel]
    /// The places at the far end of a script edge, reached only by its way in: never the nearest place he is set
    /// down at, since its foot shares its pixel.
    private let nests: Set<String>
    /// Each place as its anchor lies for this size, on his grid but not held inside the layer.
    private let unclamped: [String: Pixel]
    private let minRow: Int, maxRow: Int, maxX: Int

    /// The doc's places and paths resolved for a layer of this size, each script edge with the seconds of the scripts
    /// it names. Every graph built from a doc is built here, so none misses its scripts' seconds.
    public init(doc: SceneDoc, width: Int, height: Int, horizonRow: Int) {
        var seconds: [String: Double] = [:]
        for name in doc.passageScripts { seconds[name] = doc.seconds(ofScript: name) }
        self.init(
            places: doc.places, edges: doc.paths, width: width, height: height, horizonRow: horizonRow,
            scriptSeconds: seconds)
    }

    /// Places resolved for a layer of this size in scene pixels; anchors from the right edge count from
    /// `width`, and a result off his grid is moved left onto it. Edges are walked in his pixels. A script edge's foot
    /// and nest share a pixel, its one point; it plays as long as `scriptSeconds` says its scripts take.
    public init(
        places: [String: Anchor], edges: [PathEdge], width: Int, height: Int, horizonRow: Int,
        scriptSeconds: [String: Double]
    ) {
        self.horizonRow = horizonRow
        self.width = width
        self.height = height
        // The rows he may stand on: his feet at `feetRow`, his head `manHeight` rows above it, both inside.
        // Rows keep horizonRow - feetRow a whole number of his pixels. On a layer too small for him the
        // topmost row wins.
        let step = Self.step
        let minRow = horizonRow - step * Int((Double(horizonRow - Self.manHeight) / Double(step)).rounded(.down))
        let maxRow = horizonRow - step * Int((Double(horizonRow - height) / Double(step)).rounded(.up))
        let maxX = max(0, width - Self.manWidth) / step * step
        self.minRow = minRow
        self.maxRow = max(minRow, maxRow)
        self.maxX = maxX
        var resolved: [String: Pixel] = [:]
        var loose: [String: Pixel] = [:]
        for (name, anchor) in places {
            var x = anchor.fromRight ? width - anchor.x : anchor.x
            x -= ((x % step) + step) % step
            var row = horizonRow - anchor.y
            let off = ((horizonRow - row) % step + step) % step
            if off != 0 { row += off }
            loose[name] = Pixel(x: x / step, y: (horizonRow - row) / step)
            x = min(max(x, 0), maxX)
            row = min(max(row, minRow), self.maxRow)
            resolved[name] = Pixel(x: x / step, y: (horizonRow - row) / step)
        }
        pixels = resolved
        unclamped = loose
        nests = Set(edges.filter { $0.kind == .script }.map(\.to))
        self.edges = edges.map { e in
            var points: [Pixel] = []
            var played: Played?
            if e.kind == .script {
                func timed(_ name: String?) -> Timed? {
                    guard let name, let s = scriptSeconds[name] else { return nil }
                    return Timed(script: name, seconds: max(s, 0))
                }
                if let scripts = e.scripts, let into = timed(scripts.into), let out = timed(scripts.out) {
                    played = Played(into: into, out: out, outQuick: timed(scripts.outQuick))
                    if let p = resolved[e.from], resolved[e.to] != nil { points = [p] }
                }
            } else if let p = resolved[e.from], let q = resolved[e.to] {
                points = Self.line(p, q)
            }
            return Edge(
                a: e.from, b: e.to, kind: e.kind, seconds: max(e.seconds ?? 0, 0), ways: e.ways, played: played,
                points: points)
        }
    }

    /// Scene pixels: his left edge and his feet row, both on his grid.
    public func point(_ place: String) -> (x: Int, y: Int)? {
        guard let p = pixels[place] else { return nil }
        return scene(p)
    }

    /// Scene pixels of a stop on this graph: a place's own, or `steps × length / of` along its edge, rounded, so a stop
    /// taken at another size lies as far along. Nil for an edge this graph has no walk edge for.
    public func point(of stop: Walker.Stop) -> (x: Int, y: Int)? {
        if stop.from == stop.to { return point(stop.from) }
        guard let s = along(stop) else { return nil }
        return scene(edges[s.edge].points[s.at])
    }

    /// The walk edge a stop along an edge lies on, and its pixel there in the edge's own order; nil for a stop at a
    /// place, or one whose edge this graph has no walk edge for.
    func along(_ stop: Walker.Stop) -> (edge: Int, at: Int)? {
        guard stop.from != stop.to, stop.of > 0,
            let i = edges.firstIndex(where: { $0.kind == .walk && $0.resolved && $0.a == stop.from && $0.b == stop.to })
        else { return nil }
        return (i, Self.scaled(stop.steps, of: stop.of, to: edges[i].length))
    }

    /// Pixels as far along an edge `length` long as `steps` were along one `of` long, rounded, on the edge.
    static func scaled(_ steps: Int, of: Int, to length: Int) -> Int {
        guard of > 0 else { return 0 }
        return min(max(Int((Double(steps) * Double(length) / Double(of)).rounded()), 0), length)
    }

    /// Scene pixels of the place as its anchor lies for this size, on his grid as `point` is but not held inside the
    /// layer: a rigid ride's keys are placed from these (`Track.spot(at:clamped:unclamped:)`).
    public func unclampedPoint(_ place: String) -> (x: Int, y: Int)? {
        guard let p = unclamped[place] else { return nil }
        return scene(p)
    }

    /// The nearest position inside this layer, for a spot that came from another size.
    func clamped(_ p: Pixel) -> Pixel {
        let row = min(max(horizonRow - p.y * Self.step, minRow), maxRow)
        return Pixel(x: min(max(p.x, 0), maxX / Self.step), y: (horizonRow - row) / Self.step)
    }

    func nearestPlace(to p: Pixel) -> String? { placesByDistance(to: p).first }

    /// Every place, the nearest first: by the steps he takes to it, a diagonal one counting as one, then a nest after
    /// the foot that shares its pixel, then by name.
    func placesByDistance(to p: Pixel) -> [String] {
        func distance(_ q: Pixel) -> Int { max(abs(q.x - p.x), abs(q.y - p.y)) }
        func nest(_ name: String) -> Int { nests.contains(name) ? 1 : 0 }
        return pixels.sorted {
            (distance($0.value), nest($0.key), $0.key) < (distance($1.value), nest($1.key), $1.key)
        }.map(\.key)
    }

    func pixel(_ place: String) -> Pixel? { pixels[place] }

    func scene(_ p: Pixel) -> (x: Int, y: Int) { (x: p.x * Self.step, y: horizonRow - p.y * Self.step) }

    /// The pixel of his grid at a scene spot, his left edge and his feet's row, rounded onto the grid.
    func pixel(atX x: Int, feetRow: Int) -> Pixel {
        Pixel(x: Int((Double(x) / Double(Self.step)).rounded()), y: Int((Double(horizonRow - feetRow) / Double(Self.step)).rounded()))
    }

    /// A straight line, one point a step, each step at most one pixel on either axis (a diagonal
    /// counts as one).
    static func line(_ p: Pixel, _ q: Pixel) -> [Pixel] {
        let dx = q.x - p.x, dy = q.y - p.y
        let n = max(abs(dx), abs(dy))
        if n == 0 { return [p] }
        return (0...n).map { k in
            Pixel(
                x: p.x + Int((Double(dx) * Double(k) / Double(n)).rounded()),
                y: p.y + Int((Double(dy) * Double(k) / Double(n)).rounded()))
        }
    }
}
