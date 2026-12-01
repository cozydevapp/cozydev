import Testing
@testable import CozyCore

@Suite struct LayerRevisionsTests {
    @Test func noLayerWhenNothingChanged() {
        var revisions = LayerRevisions(count: 3)
        // Nothing is known before the first draw, so every due layer is drawn.
        #expect(revisions.toDraw(due: [0, 1, 2], revisions: [5, 6, 7]) == [0, 1, 2])
        revisions.didDraw([0, 1, 2], revisions: [5, 6, 7])
        #expect(revisions.toDraw(due: [0, 2], revisions: [5, 7]).isEmpty)
        // One that changed is drawn alone.
        #expect(revisions.toDraw(due: [0, 2], revisions: [5, 8]) == [2])
        revisions.didDraw([2], revisions: [8])
        #expect(revisions.toDraw(due: [0, 1, 2], revisions: [5, 6, 8]).isEmpty)
    }

    @Test func nilRevisionAlwaysDraws() {
        var revisions = LayerRevisions(count: 2)
        revisions.didDraw([0, 1], revisions: [nil, 4])
        #expect(revisions.toDraw(due: [0, 1], revisions: [nil, 4]) == [0])
        revisions.didDraw([0], revisions: [nil])
        #expect(revisions.toDraw(due: [0], revisions: [nil]) == [0])
        // A layer that was always redrawn and now gives a number is drawn once with it.
        #expect(revisions.toDraw(due: [0], revisions: [3]) == [0])

        revisions.didDraw([0, 1], revisions: [3, 4])
        #expect(revisions.toDraw(due: [0, 1], revisions: [3, 4]).isEmpty)
        revisions.forget()
        #expect(revisions.toDraw(due: [0, 1], revisions: [3, 4]) == [0, 1])
        revisions.didDraw([0, 1], revisions: [3, 4])
        #expect(revisions.toDraw(due: [0, 1], revisions: [3, 4]).isEmpty)
    }

    @Test func layersOutsideTheCountAreDrawn() {
        let revisions = LayerRevisions(count: 1)
        #expect(revisions.toDraw(due: [0, 3], revisions: [1, 1]) == [0, 3])
    }

    @Test func forgottenLayersAreDrawnAgain() {
        var revisions = LayerRevisions(count: 3)
        revisions.didDraw([0, 1, 2], revisions: [1, 2, 3])
        revisions.forget([1, 9])
        #expect(revisions.toDraw(due: [0, 1, 2], revisions: [1, 2, 3]) == [1])
    }
}
