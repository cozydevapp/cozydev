import Foundation
import Testing
@testable import CozyCore

/// The window changes size and he stays put: his x relative to the place he stands at or walks toward changes by at
/// most a point over the resize, and when the place itself leaves the layer he walks, he never jumps.
@Suite struct WalkerResizeTests {
    static let tick = 1.0 / 24

    /// A place from the left, two from the right: the first edge stretches and shrinks with the width.
    static func mixed(_ width: Int, height: Int = 600) -> PlaceGraph {
        PlaceGraph(
            places: [
                "a": Anchor(x: 100, y: 0), "b": Anchor(x: 300, y: 0, fromRight: true),
                "c": Anchor(x: 150, y: 0, fromRight: true),
            ],
            edges: [PathEdge(from: "a", to: "b", kind: .walk), PathEdge(from: "b", to: "c", kind: .walk)],
            width: width, height: height, horizonRow: height * 2 / 3, scriptSeconds: [:])
    }

    static let lighthouseURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")

    static func lighthouse() throws -> SceneDoc { try SceneDocReader.read(Data(contentsOf: lighthouseURL)).get() }

    static func graph(_ doc: SceneDoc, _ width: Int, _ height: Int) -> PlaceGraph {
        PlaceGraph(
            doc: doc, width: width, height: height,
            horizonRow: height - Int((Double(height) * doc.horizon).rounded()))
    }

    /// The sizes a resize goes through after the first: 960 to 600 and back a point at a time, or in one jump each
    /// way, in width and in height.
    static func resizes(from: (Int, Int)) -> [(String, [(Int, Int)])] {
        let (w, h) = from
        let down = Array(stride(from: 959, through: 600, by: -1)), up = Array(stride(from: 601, through: 960, by: 1))
        return [
            ("width a point at a time", (down + up).map { ($0, h) }), ("width in a jump", [(600, h), (960, h)]),
            ("height a point at a time", (down + up).map { (w, $0) }), ("height in a jump", [(w, 600), (w, 960)]),
        ]
    }

    /// His x and row relative to the place.
    static func relative(_ p: ManPlacement, to place: String, on g: PlaceGraph) -> (x: Int, y: Int) {
        let q = g.point(place)!
        return (p.x - q.x, p.feetRow - q.y)
    }

    /// Walking from a toward b, or standing at a, through every resize, held between them so only the resize moves
    /// him: relative to b, or to a, he moves by at most a point over the whole resize, and at most a point a size.
    @Test func heKeepsToHisPlaceOnAnEdgeThatStretches() {
        for (name, sizes) in Self.resizes(from: (960, 900)) {
            for walking in [true, false] {
                var w = Walker(graph: Self.mixed(960, height: 900), at: "a")
                if walking { w.go(to: "b", run: false) }
                var t = 0.0
                var p = w.step(to: t)
                // 360 pt along, 200 short of b: kept that far from it, he stays inside the narrowest layer.
                for _ in 0..<(24 * 30) {
                    t += Self.tick
                    p = w.step(to: t)
                }
                let place = walking ? "b" : "a"
                let start = Self.relative(p, to: place, on: Self.mixed(960, height: 900))
                var last = start
                for (width, height) in sizes {
                    let g = Self.mixed(width, height: height)
                    w.resize(g)
                    p = w.hold(to: t)
                    let r = Self.relative(p, to: place, on: g)
                    #expect(
                        abs(r.x - last.x) <= 1 && abs(r.y - last.y) <= 1,
                        "\(name), walking \(walking): \(last) to \(r) at \(width) × \(height)")
                    last = r
                }
                #expect(
                    abs(last.x - start.x) <= 1 && abs(last.y - start.y) <= 1,
                    "\(name), walking \(walking): \(start) before, \(last) after")
                // He walks on to b from there, a pixel a tick at most.
                var prev = p
                for _ in 0..<(24 * 60) where walking && !w.arrived {
                    t += Self.tick
                    p = w.step(to: t)
                    #expect(max(abs(p.x - prev.x), abs(p.feetRow - prev.feetRow)) <= 1, "\(name): a jump on his way")
                    prev = p
                }
                #expect(w.arrived && p.place == place, "\(name), walking \(walking): ends at \(p.place ?? "nowhere")")
            }
        }
    }

    /// The window narrows past the place he walks to, which leaves the layer and is kept at its edge: each point of
    /// the narrowing moves him a point at most, and he gets there.
    @Test func whenThePlaceLeavesTheLayerHeNeverJumps() {
        var w = Walker(graph: Self.mixed(960), at: "a")
        w.go(to: "b", run: false)
        var t = 0.0
        var p = w.step(to: t)
        for _ in 0..<(24 * 5) {
            t += Self.tick
            p = w.step(to: t)
        }
        for width in stride(from: 959, through: 120, by: -1) {
            w.resize(Self.mixed(width))
            let q = w.hold(to: t)
            #expect(abs(q.x - p.x) <= 1 && abs(q.feetRow - p.feetRow) <= 1, "jumped at \(width): \(p.x) to \(q.x)")
            p = q
        }
        for _ in 0..<(24 * 60) where !w.arrived {
            t += Self.tick
            let q = w.step(to: t)
            #expect(max(abs(q.x - p.x), abs(q.feetRow - p.feetRow)) <= 1)
            p = q
        }
        #expect(w.arrived && p.place == "b" && p.x == Self.mixed(120).point("b")!.x)
    }

    /// Lighthouse anchors every place from the right edge: on every edge he walks, through every resize, he keeps to the place
    /// he walks toward, and at the place he stands at.
    @Test func lighthouseKeepsHimToHisPlace() throws {
        let doc = try Self.lighthouse()
        let walks = doc.paths.filter { $0.kind == .walk }
        #expect(!walks.isEmpty)
        for (name, sizes) in Self.resizes(from: (960, 600)) {
            for edge in walks {
                for walking in [true, false] {
                    var w = Walker(graph: Self.graph(doc, 960, 600), at: edge.from)
                    if walking { w.go(to: edge.to, run: false) }
                    var t = 0.0
                    var p = w.step(to: t)
                    // Halfway or so along the edge, or a short one walked to its end.
                    for _ in 0..<12 {
                        t += Self.tick
                        p = w.step(to: t)
                    }
                    let place = walking && !w.arrived ? edge.to : (p.place ?? edge.from)
                    let start = Self.relative(p, to: place, on: Self.graph(doc, 960, 600))
                    for (width, height) in sizes {
                        let g = Self.graph(doc, width, height)
                        w.resize(g)
                        p = w.hold(to: t)
                    }
                    let (width, height) = sizes.last!
                    let end = Self.relative(p, to: place, on: Self.graph(doc, width, height))
                    #expect(
                        abs(end.x - start.x) <= 1 && abs(end.y - start.y) <= 1,
                        "\(name), \(edge.from) to \(edge.to), walking \(walking): \(start) before, \(end) after")
                }
            }
        }
    }
}

/// The klump stays put too: it moves with him, a beckon or none. Whatever the resize, no tick moves it more than 12 pt,
/// in the window or relative to him.
@Suite struct KlumpResizeTests {
    typealias Sizes = WalkerResizeTests

    /// The third of three tabs, its middle, for a window this wide.
    static func tab(_ width: Int) -> Double {
        let leading = 78.0
        let row = TabRowLayout(width: Double(width), leading: leading, count: 3)
        return leading + row.slotX(2) + row.tabWidth / 2
    }

    enum Moment: String, CaseIterable {
        case home, beckoned
    }

    struct Rig {
        let doc: SceneDoc
        var director: Director
        var t = 0.0
        var signals = SceneSignals()
        var width = 960, height = 600
        var out: DirectorOutput

        init(_ doc: SceneDoc, height: Int) throws {
            self.doc = doc
            self.height = height
            director = Director(doc: doc, graph: Sizes.graph(doc, 960, height))
            out = director.update(world: DirectorTests.world(0), signals: SceneSignals(), at: 0)
        }

        mutating func step() {
            t += Sizes.tick
            if signals.beckon != nil { signals.beckon!.x = KlumpResizeTests.tab(width) }
            out = director.update(world: DirectorTests.world(t), signals: signals, at: t)
        }

        mutating func resize(_ w: Int, _ h: Int) {
            guard w != width || h != height else { return }
            width = w
            height = h
            director.resize(Sizes.graph(doc, w, h))
        }

        mutating func beckon() {
            signals.beckon = Beckon(x: KlumpResizeTests.tab(width), light: .asking, since: DirectorTests.date(t), moving: true)
        }
    }

    /// Into the moment: under his cap once he stands at a place, or the same with a tab that beckons.
    static func rig(at moment: Moment, height: Int) throws -> Rig {
        var r = try Rig(WalkerResizeTests.lighthouse(), height: height)
        for _ in 0..<240 { r.step() }
        for _ in 0..<(24 * 600) where r.out.man.place == nil { r.step() }
        #expect(r.out.man.place != nil && DirectorKlumpTests.underCap(r.out.klump, r.out.man))
        if moment == .beckoned {
            r.beckon()
            for _ in 0..<24 { r.step() }
        }
        return r
    }

    static func step(_ a: KlumpPlacement, _ b: KlumpPlacement, less m: ManPlacement? = nil, _ n: ManPlacement? = nil)
        -> Double
    {
        let dx = Double(b.x - a.x - ((n?.x ?? 0) - (m?.x ?? 0)))
        let dy = Double(b.feetRow - a.feetRow - ((n?.feetRow ?? 0) - (m?.feetRow ?? 0)))
        return (dx * dx + dy * dy).squareRoot()
    }

    /// Under his cap while he stands, it moves with him, the resize's tick included: relative to him it does not
    /// move at all.
    @Test func atHomeItMovesWithHim() throws {
        for (name, sizes) in Sizes.resizes(from: (960, 600)) {
            var r = try Self.rig(at: .home, height: name.hasPrefix("height") ? 960 : 600)
            let before = (x: r.out.klump.x - r.out.man.x, y: r.out.klump.feetRow - r.out.man.feetRow)
            for (w, h) in sizes {
                let place = r.out.man.place
                r.resize(w, h)
                r.step()
                // Only while he stands at rest.
                guard r.out.man.place != nil, r.out.man.place == place, r.out.shown.isEmpty else { break }
                let now = (x: r.out.klump.x - r.out.man.x, y: r.out.klump.feetRow - r.out.man.feetRow)
                #expect(now == before, "\(name) at \(w) × \(h): \(before) to \(now)")
            }
        }
    }

    /// Through every resize, each tick moves it 12 pt at most in the window or relative to him, and once the window is
    /// still it is under his cap.
    @Test func itNeverJumps() throws {
        var sequences = Sizes.resizes(from: (960, 600))
        // A live drag, 15 pt a frame.
        sequences.append(
            ("width dragged", (Array(stride(from: 945, through: 600, by: -15)) + Array(stride(from: 615, through: 960, by: 15)))
                .map { ($0, 600) }))
        for (name, sizes) in sequences {
            for moment in Moment.allCases {
                var r = try Self.rig(at: moment, height: name.hasPrefix("height") ? 960 : 600)
                var prev = r.out
                for (w, h) in sizes + [(Int, Int)](repeating: sizes.last!, count: 24 * 8) {
                    r.resize(w, h)
                    r.step()
                    let window = Self.step(prev.klump, r.out.klump)
                    let him = Self.step(prev.klump, r.out.klump, less: prev.man, r.out.man)
                    #expect(
                        min(window, him) <= 12,
                        "\(name), \(moment): \(window) pt in the window, \(him) from him at \(w) × \(h)")
                    prev = r.out
                }
                let k = r.out.klump, m = r.out.man
                #expect(DirectorKlumpTests.underCap(k, m), "\(name), \(moment): not under his cap, \(k)")
            }
        }
    }
}

/// A ride that ends while the window is dragged sets him down where the ride left him, in the window as it now is.
@Suite struct RideResizeTests {
    typealias Sizes = WalkerResizeTests

    /// The window at frame `k` of a drag 6 pt wider and 4 taller a frame for 90 frames and back, or the other way
    /// first: from 960 × 700 out to 1500 × 1060, or from there in.
    static func dragged(_ doc: SceneDoc, _ k: Int, growingFirst: Bool) -> PlaceGraph {
        let out = 90 - abs(k % 180 - 90)
        let along = growingFirst ? out : 90 - out
        return Sizes.graph(doc, 960 + 6 * along, 700 + 4 * along)
    }

    /// Lighthouse through its director while the window is dragged, every frame a new size: how far from `place` he is, in
    /// pixels, on the first frame after each stretch of frames in one of `poses`.
    static func landings(
        after poses: Set<ManPose>, at place: String, seconds: Int, growingFirst: Bool, storm: Bool,
        events: (Double) -> [ActiveEvent]
    ) throws -> [Int] {
        let doc = try Sizes.lighthouse()
        var director = Director(doc: doc, graph: dragged(doc, 0, growingFirst: growingFirst))
        var t = 0.0, wasRiding = false
        var off: [Int] = []
        for k in 1...(24 * seconds) {
            t += Sizes.tick
            let graph = dragged(doc, k, growingFirst: growingFirst)
            director.resize(graph)
            let out = director.update(
                world: DirectorTests.world(t, wind: storm ? 26 : 3, storm: storm, events: events(t)),
                signals: SceneSignals(), at: t, everyday: true)
            let riding = poses.contains(out.man.pose)
            if wasRiding, !riding, let p = graph.point(place) {
                off.append(max(abs(out.man.x - p.x), abs(out.man.feetRow - p.y)))
            }
            wasRiding = riding
        }
        return off
    }

    /// Lighthouse's storm, a gust every 15 s, each of its three variants once, while the window grows and shrinks: every
    /// gust ends with him at his watch, within the pixel its last frame may be short of the track's end.
    @Test func lighthousesGustsEndAtHisWatchWhileTheWindowIsDragged() throws {
        for growingFirst in [true, false] {
            let off = try Self.landings(
                after: Director.sheltering.subtracting([.brace]), at: "watch", seconds: 45, growingFirst: growingFirst,
                storm: true
            ) { t in
                let slot = Int(t / 15), age = t - Double(slot) * 15 - 2
                return age >= 0 && age < 9.5
                    ? [ActiveEvent(kind: "gust-20", seed: slot, age: age, length: 9.5, slot: slot)] : []
            }
            #expect(off.count == 3 && off.allSatisfy { $0 <= 1 }, "growing first \(growingFirst): \(off) px from his watch")
        }
    }

    /// Lighthouse's surf while the window grows and shrinks: the ride ends with him at its last key, beside his board, and
    /// not some pixels off it, nearest another key, from where he walked back through the water along the wave.
    @Test func lighthousesSurfEndsAtItsLastKeyWhileTheWindowIsDragged() throws {
        for growingFirst in [true, false] {
            let off = try Self.landings(
                after: [.surf], at: "ride16", seconds: 70, growingFirst: growingFirst, storm: false
            ) { t in
                t >= 5 && t < 45 ? [ActiveEvent(kind: "surf", seed: 1, age: t - 5, length: 40)] : []
            }
            #expect(off == [0], "growing first \(growingFirst): \(off) px from the ride's end")
        }
    }
}
