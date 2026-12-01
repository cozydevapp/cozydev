import CozyCore
import Foundation
import Testing
@testable import ThemeKit

@Suite struct LiveScheduleTests {
    /// 48 ticks of three layers (every tick, every sixth, on change) decided by LiveSchedule and by the two types it
    /// wraps, with revisions that change on a script.
    @Test func itDecidesAsTheScheduleAndTheRevisionsDo() {
        let cadences: [LayerCadence] = [.everyTicks(1), .everyTicks(6), .onChange]
        func revision(_ layer: Int, _ tick: Int) -> Int? { [tick, tick / 6, tick / 10][layer] }
        var live = LiveSchedule(cadences: cadences)
        var schedule = FrameSchedule(cadences: cadences, origin: 0)
        var revisions = LayerRevisions(count: 3)
        for tick in 0..<48 {
            let t = Double(tick) / 24
            let decision = live.decide(at: t, still: false) { revision($0, tick) }
            let due = schedule.layersToLook(at: t, moving: true)
            let marks = due.map { revision($0, tick) }
            let changed = revisions.toDraw(due: due, revisions: marks)
            #expect(decision == LiveSchedule.Decision(looked: due, revisions: marks, changed: changed), "tick \(tick)")
            live.drew(decision, at: t)
            let by = Dictionary(uniqueKeysWithValues: zip(due, marks))
            revisions.didDraw(changed, revisions: changed.map { by[$0] ?? nil })
            if !due.isEmpty { schedule.didDraw(due, at: t) }
        }
    }

    @Test func afterAnInvalidationEveryLayerIsRedrawn() {
        var live = LiveSchedule(cadences: [.everyTicks(1), .everyTicks(240), .onChange])
        let first = live.decide(at: 0, still: false) { _ in 7 }
        #expect(first.changed == [0, 1, 2])
        live.drew(first, at: 0)
        #expect(live.decide(at: 1.0 / 24, still: false) { _ in 7 }.changed.isEmpty)
        live.invalidateAll()
        #expect(live.decide(at: 2.0 / 24, still: false) { _ in 7 }.changed == [0, 1, 2])
    }
}
