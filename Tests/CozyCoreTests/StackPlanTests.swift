import Testing
@testable import CozyCore

@Suite struct StackPlanTests {
    private func drawn(_ layers: [Int], blank: Set<Int> = []) -> [(layer: Int, blank: Bool)] {
        layers.map { ($0, blank.contains($0)) }
    }

    private static let slow = LayerCadence.everyTicks(240)
    private static let fast = LayerCadence.everyTicks(1)

    @Test func blankLayersAreNotStacked() {
        var plan = StackPlan(cadences: [Self.fast, Self.fast, Self.fast])
        #expect(plan.frame(drawn: drawn([0, 1, 2], blank: [1]), tick: 0).stacked == [0, 2])
        // Drawn blank, a layer stops showing on that frame; drawn again with something, it shows on that frame.
        #expect(plan.frame(drawn: drawn([2], blank: [2]), tick: 1).stacked == [0])
        #expect(plan.frame(drawn: drawn([1]), tick: 2).stacked == [0, 1])
        #expect(plan.frame(drawn: drawn([2]), tick: 3).stacked == [0, 1, 2])
    }

    @Test func undrawnLayersAreNotStacked() {
        var plan = StackPlan(cadences: [Self.fast, Self.fast, Self.fast])
        #expect(plan.frame(drawn: drawn([1]), tick: 0).stacked == [1])
        plan.invalidate()
        #expect(plan.frame(drawn: drawn([0, 2]), tick: 1).stacked == [0, 2], "an invalidated layer holds nothing yet")
    }

    @Test func theCacheHoldsWhatStandsStill() {
        var plan = StackPlan(cadences: [Self.slow, .onChange, Self.fast, Self.fast, Self.fast])
        // The first frame redraws everything, which says nothing about what moves: no cache.
        let first = plan.frame(drawn: drawn([0, 1, 2, 3, 4]), tick: 0)
        #expect(first == StackPlan.Frame(rebuild: nil, fromCache: false, stacked: [0, 1, 2, 3, 4]))
        #expect(plan.cachedBelow == nil)
        // For a second the fast layers that show may move: the split is the lowest of them.
        let second = plan.frame(drawn: drawn([3]), tick: 1)
        #expect(second == StackPlan.Frame(rebuild: [0, 1], fromCache: true, stacked: [2, 3, 4]))
        #expect(plan.frame(drawn: drawn([3]), tick: 2) == StackPlan.Frame(rebuild: nil, fromCache: true, stacked: [2, 3, 4]))
        // A second after the invalidation layer 2, never redrawn, stands still: the split rises to 3.
        for tick in 3...23 { _ = plan.frame(drawn: drawn([3]), tick: tick) }
        #expect(plan.frame(drawn: drawn([3]), tick: 24) == StackPlan.Frame(rebuild: [0, 1, 2], fromCache: true, stacked: [3, 4]))
        #expect(plan.cachedBelow == 3)
        #expect(plan.frame(drawn: drawn([3]), tick: 25).rebuild == nil)
        // A layer above it moving changes nothing under it.
        #expect(plan.frame(drawn: drawn([4]), tick: 26) == StackPlan.Frame(rebuild: nil, fromCache: true, stacked: [3, 4]))
        // Layer 2 starts moving: the split drops to it.
        #expect(plan.frame(drawn: drawn([2, 3]), tick: 27) == StackPlan.Frame(rebuild: [0, 1], fromCache: true, stacked: [2, 3, 4]))
        // A second after its last redraw it stands still again, and the split rises.
        for tick in 28...50 { _ = plan.frame(drawn: drawn([3]), tick: tick) }
        #expect(plan.frame(drawn: drawn([3]), tick: 51) == StackPlan.Frame(rebuild: [0, 1, 2], fromCache: true, stacked: [3, 4]))
    }

    @Test func aSlowLayerRebuildsTheCacheInPlace() {
        // A sky redrawn every 10 s, stars once a second and clouds every 3 ticks: the sky and the stars stay in the
        // cache, which is rebuilt when either is redrawn, and the split stays at the clouds.
        var plan = StackPlan(cadences: [Self.slow, .everyTicks(24), .everyTicks(3), Self.fast])
        _ = plan.frame(drawn: drawn([0, 1, 2, 3]), tick: 0)
        var rebuilds: [Int] = []
        for tick in 1...240 {
            var due: [Int] = []
            if tick % 240 == 0 { due.append(0) }
            if tick % 24 == 0 { due.append(1) }
            if tick % 3 == 0 { due.append(2) }
            guard !due.isEmpty else { continue }
            let frame = plan.frame(drawn: drawn(due), tick: tick)
            #expect(frame.fromCache && frame.stacked == [2, 3], "tick \(tick)")
            if let rebuild = frame.rebuild {
                #expect(rebuild == [0, 1])
                rebuilds.append(tick)
            }
        }
        // Built once, then rebuilt in place at each redraw of the stars and the one of the sky.
        #expect(rebuilds == [3] + Array(stride(from: 24, through: 240, by: 24)))
        #expect(plan.cachedBelow == 2)

        // A layer of a slow cadence that turns out to change often is moving after all.
        #expect(plan.frame(drawn: drawn([1]), tick: 241) == StackPlan.Frame(rebuild: nil, fromCache: false, stacked: [0, 1, 2, 3]))
    }

    @Test func aFastCadenceThatRarelyChangesIsSlow() {
        // An item layer drawn every tick whose pixels change every 2 s, over a fast layer: after its first gap it
        // stays in the cache.
        var plan = StackPlan(cadences: [Self.slow, Self.fast, Self.fast])
        _ = plan.frame(drawn: drawn([0, 1, 2]), tick: 0)
        for tick in 1...48 { _ = plan.frame(drawn: drawn([2]), tick: tick) }
        _ = plan.frame(drawn: drawn([1, 2]), tick: 49)
        for tick in 50...96 { _ = plan.frame(drawn: drawn([2]), tick: tick) }
        let frame = plan.frame(drawn: drawn([1, 2]), tick: 97)
        #expect(frame == StackPlan.Frame(rebuild: [0, 1], fromCache: true, stacked: [2]))
    }

    @Test func blankLayersStayOutOfTheCache() {
        var plan = StackPlan(cadences: [Self.slow, Self.slow, Self.slow, Self.slow, Self.fast])
        _ = plan.frame(drawn: drawn([0, 1, 2, 3, 4], blank: [1]), tick: 0)
        let frame = plan.frame(drawn: drawn([4]), tick: 1)
        #expect(frame == StackPlan.Frame(rebuild: [0, 2, 3], fromCache: true, stacked: [4]))
    }

    @Test func theCacheIsInvalidated() {
        var plan = StackPlan(cadences: [Self.slow, Self.slow, Self.slow, Self.fast])
        _ = plan.frame(drawn: drawn([0, 1, 2, 3]), tick: 0)
        #expect(plan.frame(drawn: drawn([3]), tick: 1).rebuild == [0, 1, 2])
        #expect(plan.frame(drawn: drawn([3]), tick: 2).rebuild == nil)

        // A resize or a change of the guard's level: every layer is redrawn, and that frame builds no cache.
        plan.invalidate()
        #expect(plan.cachedBelow == nil)
        let redrawn = plan.frame(drawn: drawn([0, 1, 2, 3]), tick: 3)
        #expect(redrawn == StackPlan.Frame(rebuild: nil, fromCache: false, stacked: [0, 1, 2, 3]))
        #expect(plan.frame(drawn: drawn([3]), tick: 4).rebuild == [0, 1, 2])

        // A frame that failed may have left the cache half written.
        plan.dropCache()
        #expect(plan.cachedBelow == nil)
        #expect(plan.frame(drawn: drawn([3]), tick: 5).rebuild == [0, 1, 2])

        // A lower layer redrawn is rebuilt into the cache; one that keeps changing moves the split under it.
        #expect(plan.frame(drawn: drawn([1]), tick: 6).rebuild == [0, 1, 2])
        let lower = plan.frame(drawn: drawn([1]), tick: 7)
        #expect(lower == StackPlan.Frame(rebuild: nil, fromCache: false, stacked: [0, 1, 2, 3]))
    }

    @Test func stillFramesBuildNoCache() {
        var plan = StackPlan(cadences: [Self.slow, Self.slow, Self.slow, Self.fast])
        _ = plan.frame(drawn: drawn([0, 1, 2, 3]), tick: 0)
        // A still image is drawn about once a minute: a cache would be rebuilt each time and never used.
        for minute in 1...3 {
            let frame = plan.frame(drawn: drawn([3]), tick: minute * 1440)
            #expect(!frame.fromCache && frame.rebuild == nil, "minute \(minute)")
            #expect(frame.stacked == [0, 1, 2, 3])
        }
    }

    @Test func aFrameWithNothingDrawnKeepsTheCache() {
        // Cost's compose row stacks again at a live frame's tick with nothing redrawn.
        var plan = StackPlan(cadences: [Self.slow, Self.slow, Self.slow, Self.fast])
        _ = plan.frame(drawn: drawn([0, 1, 2, 3]), tick: 0)
        _ = plan.frame(drawn: drawn([3]), tick: 1)
        #expect(plan.frame(drawn: [], tick: 1) == StackPlan.Frame(rebuild: nil, fromCache: true, stacked: [3]))
    }
}
