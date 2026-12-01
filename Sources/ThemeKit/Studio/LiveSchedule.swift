import CozyCore
import Foundation
import SceneEngine

/// The app's decisions for one tick of a moving or a still scene: which layers are looked at and which of them are
/// redrawn. `SceneView.drawDue` makes them in the app; the tool's runs make them here, through the same
/// `FrameSchedule` and `LayerRevisions`.
struct LiveSchedule {
    struct Decision: Equatable {
        var looked: [Int]
        var revisions: [Int?]            // parallel to `looked`
        var changed: [Int]
    }

    private var schedule: FrameSchedule
    private var revisions: LayerRevisions

    init(cadences: [LayerCadence]) {
        schedule = FrameSchedule(cadences: cadences, origin: 0)
        revisions = LayerRevisions(count: cadences.count)
    }

    /// The tick at scene time `t`, counted from 0.
    func decide(at t: TimeInterval, still: Bool, revision: (Int) -> Int?) -> Decision {
        let looked = schedule.layersToLook(at: t, moving: !still)
        let marks = looked.map(revision)
        return Decision(looked: looked, revisions: marks, changed: revisions.toDraw(due: looked, revisions: marks))
    }

    /// The decision's layers were drawn, or none of them needed it.
    mutating func drew(_ decision: Decision, at t: TimeInterval) {
        let byLayer = Dictionary(zip(decision.looked, decision.revisions), uniquingKeysWith: { first, _ in first })
        revisions.didDraw(decision.changed, revisions: decision.changed.map { byLayer[$0] ?? nil })
        if !decision.looked.isEmpty { schedule.didDraw(decision.looked, at: t) }
    }

    /// Every layer is redrawn at the next tick, as after the app's `refresh`.
    mutating func invalidateAll() {
        schedule.invalidateAll()
        revisions.forget()
    }

    /// The frame a layer is drawn for on its own texture, from the tick's frame: as `SceneView` makes it.
    static func layerFrame(_ frame: SceneFrame, width: Int, height: Int, coarse: Bool, still: Bool) -> SceneFrame {
        SceneFrame(
            width: width, height: height, time: frame.time, date: frame.date, still: still,
            light: frame.light, view: frame.view, signals: frame.signals, coarse: coarse,
            everyday: frame.everyday, textRight: frame.textRight,
            everydayCanReturn: frame.everydayCanReturn)
    }
}
