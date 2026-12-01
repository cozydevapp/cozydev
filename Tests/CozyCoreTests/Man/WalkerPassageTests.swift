import Foundation
import Testing
@testable import CozyCore

/// A script edge is a passage: he stays at its pixel, in sight, for its script's ticks, and each placement on it says
/// which script plays and which of its ticks he is on.
@Suite struct WalkerPassageTests {
    /// `far` on the left, `foot` and `nest` sharing a pixel on its right (at 300 on a layer 960 wide, anchored from the
    /// right so a wider layer moves them); a walk from `far` to `foot` and a passage from `foot` to `nest` playing `in`
    /// going in, `out` coming back and `outQuick` coming back on a run.
    static func graph(width: Int = 960) -> PlaceGraph {
        PlaceGraph(
            places: [
                "far": Anchor(x: 100, y: 0), "foot": Anchor(x: 660, y: 0, fromRight: true),
                "nest": Anchor(x: 660, y: 0, fromRight: true),
            ],
            edges: [
                PathEdge(from: "far", to: "foot", kind: .walk),
                PathEdge(
                    from: "foot", to: "nest", kind: .script,
                    scripts: PathScripts(into: "in", out: "out", outQuick: "outQuick")),
            ],
            width: width, height: 600, horizonRow: 400,
            scriptSeconds: ["in": 0.5, "out": 1.0, "outQuick": 0.25])
    }

    static func walker(at place: String) -> Walker {
        var w = Walker(graph: graph(), at: place)
        _ = w.step(to: 0)
        return w
    }

    /// His placements on ticks `from + 1 ... to`, in order.
    static func play(_ w: inout Walker, from: Int = 0, to: Int) -> [ManPlacement] {
        ((from + 1)...to).map { w.step(to: Double($0) / 24) }
    }

    /// The passages of the placements that have one, in order.
    static func passages(_ seen: [ManPlacement]) -> [Passage] { seen.compactMap(\.passage) }

    @Test func aScriptEdgeHoldsHimForItsScriptAndLeavesHimAtItsFarEnd() {
        var w = Self.walker(at: "foot")
        let x = w.step(to: 0).x
        w.go(to: "nest", run: false)
        let seen = Self.play(&w, to: 48)
        let played = Self.passages(seen)
        #expect(!played.isEmpty)
        #expect(played.allSatisfy { $0.script == "in" && $0.nest == "nest" })
        #expect(played.map(\.tick) == Array(1...(played.first?.ticks ?? 1)))
        #expect(seen.allSatisfy { $0.x == x })
        let after = seen.firstIndex { $0.passage == nil }
        #expect(after == played.count, "the passage plays from his first tick on it")
        #expect(after.map { seen[$0].place } == "nest")
    }

    /// Set down at a passage's pixel (after a ride, or a resize that loses his edge), he stands at its foot: never in
    /// its nest, which is reached by its way in alone, though its name comes first. (A bug the branch's review found.)
    @Test func setDownAtAPassagesPixelHeStandsAtItsFoot() {
        let g = PlaceGraph(
            places: ["far": Anchor(x: 100, y: 0), "bedEdge": Anchor(x: 300, y: 0), "bed": Anchor(x: 300, y: 0)],
            edges: [
                PathEdge(from: "far", to: "bedEdge", kind: .walk),
                PathEdge(from: "bedEdge", to: "bed", kind: .script, scripts: PathScripts(into: "in", out: "out")),
            ],
            width: 960, height: 600, horizonRow: 400, scriptSeconds: ["in": 0.5, "out": 1.0])
        var w = Walker(graph: g, at: "far")
        let spot = try! #require(g.point("bed"))
        w.strand(atX: spot.x, feetRow: spot.y)
        #expect(w.step(to: 0).place == "bedEdge")
    }

    @Test func calledInARunHeTakesTheQuickWayOut() {
        var quick = Self.walker(at: "nest")
        quick.go(to: "far", run: true)
        let quickly = Self.passages(Self.play(&quick, to: 96))
        var slow = Self.walker(at: "nest")
        slow.go(to: "far", run: false)
        let slowly = Self.passages(Self.play(&slow, to: 96))
        #expect(!quickly.isEmpty && quickly.allSatisfy { $0.script == "outQuick" })
        #expect(!slowly.isEmpty && slowly.allSatisfy { $0.script == "out" })
        #expect((quickly.first?.ticks ?? 0) < (slowly.first?.ticks ?? 0))
    }

    @Test func reAimedOnAPassageHeFinishesItFirst() {
        var w = Self.walker(at: "foot")
        w.go(to: "nest", run: false)
        let before = Self.play(&w, to: 3)
        #expect(before.last?.passage?.script == "in" && before.last?.passage?.tick == 3)
        w.go(to: "far", run: true)
        let seen = before + Self.play(&w, from: 3, to: 24 * 10)
        guard let last = seen.lastIndex(where: { $0.passage?.script == "in" }) else {
            Issue.record("the way in never played")
            return
        }
        #expect(seen[last].passage?.tick == seen[last].passage?.ticks, "the way in plays to its last tick")
        #expect(last + 1 < seen.count && seen[last + 1].passage?.script == "outQuick" && seen[last + 1].passage?.tick == 1)
        #expect(seen[...(last + 1)].allSatisfy { $0.passage != nil }, "no tick between the two passages lacks one")
        #expect(seen.last?.place == "far")
    }

    @Test func heldOnAPassageHeStaysOnItsTick() {
        var w = Self.walker(at: "foot")
        w.go(to: "nest", run: false)
        let on = Self.play(&w, to: 5).last?.passage
        #expect(on?.script == "in")
        let held = w.hold(to: 5.0 / 24 + 1)
        #expect(held.passage == on)
        let next = w.step(to: 6.0 / 24 + 1)
        #expect(next.passage?.script == "in" && next.passage?.tick == (on?.tick ?? 0) + 1)
    }

    @Test func aPassageNeverHidesHim() {
        var w = Self.walker(at: "foot")
        w.go(to: "nest", run: false)
        #expect(!w.routeHides(), "a route that is only a passage")
        let seen = Self.play(&w, to: 48)
        #expect(seen.contains { $0.passage != nil })
        for p in seen where p.passage != nil {
            #expect(!p.hidden && !p.inside && !p.wasInside, "tick \(p.passage!.tick)")
        }
    }

    @Test func aResizeLeavesHimOnHisPassage() {
        var w = Self.walker(at: "foot")
        w.go(to: "nest", run: false)
        let on = Self.play(&w, to: 4).last?.passage
        #expect(on?.script == "in" && on?.tick == 4)
        let wide = Self.graph(width: 1920)
        let moved = wide.point("nest")?.x
        #expect(moved != nil && moved != Self.graph().point("nest")?.x, "the resize moves the passage")
        w.resize(wide)
        let after = Self.play(&w, from: 4, to: 48)
        #expect(after.first?.passage?.script == "in" && after.first?.passage?.tick == 5)
        #expect(after.allSatisfy { $0.x == moved }, "he stands at the moved passage")
        let end = after.firstIndex { $0.passage == nil }
        #expect(end.map { after[$0].place } == "nest", "he ends at its far end")
    }

    @Test func fromTheFootTheWayToTheNestStartsWithAPassage() {
        let foot = Self.walker(at: "foot"), far = Self.walker(at: "far"), nest = Self.walker(at: "nest")
        #expect(foot.startsWithPassage(to: "nest", run: false))
        #expect(nest.startsWithPassage(to: "far", run: true))
        #expect(!foot.startsWithPassage(to: "far", run: false))
        #expect(!far.startsWithPassage(to: "nest", run: false), "a walk comes first")
    }
}
