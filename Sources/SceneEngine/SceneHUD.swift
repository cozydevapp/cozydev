import Foundation
import Metal
import CozyCore

/// What one window's scene did over the last whole second, for the developer view: each layer's redraws and the
/// GPU time its passes took, and the compositor's. A view keeps one while the view is on; frames drawn while it is
/// off are not counted.
public struct HUDMeter: Equatable {
    public struct Layer: Equatable {
        public var redraws = 0
        /// The passes timed, and their GPU ms added up.
        public var timed = 0
        public var ms = 0.0

        /// The mean GPU ms of a timed pass, or nil when none was timed.
        public var msPerDraw: Double? { timed > 0 ? ms / Double(timed) : nil }
    }

    private var open: [Layer]
    private var openCompose = Layer()
    /// The last second closed; zeros before the first.
    public private(set) var layers: [Layer]
    public private(set) var compose = Layer()

    public init(count: Int) {
        open = Array(repeating: Layer(), count: count)
        layers = open
    }

    /// The layers a frame redrew.
    public mutating func drew(_ redrawn: [Int]) {
        for layer in redrawn where open.indices.contains(layer) { open[layer].redraws += 1 }
        openCompose.redraws += 1
    }

    /// A frame's passes as `LayerTimer.finish` gives them; -1 is the compositor's.
    public mutating func timed(_ passes: [(layer: Int, ms: Double?)]) {
        for pass in passes {
            guard let ms = pass.ms else { continue }
            if pass.layer < 0 {
                openCompose.ms += ms
            } else if open.indices.contains(pass.layer) {
                open[pass.layer].timed += 1
                open[pass.layer].ms += ms
            }
        }
        if passes.contains(where: { $0.layer < 0 && $0.ms != nil }) { openCompose.timed += 1 }
    }

    /// Ends the second: what it counted becomes `layers` and `compose`, and the next starts at zero.
    public mutating func close() {
        layers = open
        compose = openCompose
        open = Array(repeating: Layer(), count: open.count)
        openCompose = Layer()
    }
}

/// One row of the developer view: a layer as the compositor's plan has it and as the meter counted it.
public struct HUDRow: Equatable {
    /// Where the compositor stacks the layer, in scene pixels of the base grid.
    public struct Box: Equatable {
        public var x: Int, y: Int, width: Int, height: Int
    }

    public enum State: String, Equatable {
        /// Not drawn since the plan was made or invalidated: its texture holds nothing yet.
        case unseen
        /// Its last draw drew nothing, so the compositor skips it.
        case blank
        /// Stacked from the compositor's cache of the layers that stand still.
        case cached
        /// Stacked on its own, each frame.
        case stacked
    }

    public var index: Int
    public var name: String
    public var cadence: LayerCadence
    public var coarse: Bool
    /// The box it is stacked in; nil when it is not stacked.
    public var box: Box?
    public var state: State
    public var redraws: Int
    public var msPerDraw: Double?
}

/// The developer view's numbers, read from a view's `LayerStack`, the one the compositor plans its frames with,
/// and its `HUDMeter`; and the lines it shows them in.
public enum SceneHUD {
    /// Each layer's row. `target` is the drawable's size in base-grid pixels, the box of a layer stacked whole.
    public static func rows(
        specs: [SceneLayerSpec], stack: LayerStack, textures: LayerTextures?, meter: HUDMeter,
        target: (width: Int, height: Int)
    ) -> [HUDRow] {
        let frame = stack.lastFrame
        return specs.enumerated().map { index, spec in
            let state: HUDRow.State
            switch stack.drewNothing(index) {
            case nil: state = .unseen
            case true?: state = .blank
            case false?:
                state = frame?.fromCache == true && stack.cachedLayers.contains(index) ? .cached : .stacked
            }
            var box: HUDRow.Box?
            if state == .cached || state == .stacked {
                let rect = stack.box(index)
                box = rect.map { HUDRow.Box(x: $0.x, y: $0.y, width: $0.width, height: $0.height) }
                    ?? HUDRow.Box(x: 0, y: 0, width: target.width, height: target.height)
            }
            let counted = meter.layers.indices.contains(index) ? meter.layers[index] : HUDMeter.Layer()
            let coarse = textures.map { $0.count > index && $0.isCoarse(index) } ?? false
            return HUDRow(
                index: index, name: spec.name, cadence: spec.cadence, coarse: coarse, box: box, state: state,
                redraws: counted.redraws, msPerDraw: counted.msPerDraw)
        }
    }

    /// What the guard says, for the view's first lines.
    public struct GuardLine: Equatable {
        /// The level the scene is drawn at, and the guard's own when the remote holds it elsewhere.
        public var level: GPUGuard.Level
        public var guardsOwn: GPUGuard.Level?
        public var judged: GPUGuard.Judged?
        public var motion: SceneMotion

        public init(level: GPUGuard.Level, guardsOwn: GPUGuard.Level?, judged: GPUGuard.Judged?, motion: SceneMotion) {
            self.level = level
            self.guardsOwn = guardsOwn
            self.judged = judged
            self.motion = motion
        }
    }

    /// The view's text, one line a layer under the guard's and the compositor's.
    public static func lines(rows: [HUDRow], compose: HUDMeter.Layer, guardLine: GuardLine) -> [String] {
        var lines: [String] = []
        let level = SceneOverrides.name(guardLine.level)
        let held = guardLine.guardsOwn.map { " (held; the guard says \(SceneOverrides.name($0)))" } ?? ""
        let budget = guardLine.judged.map {
            String(format: "%.1f of %.0f ms/s (%.0f%%), %d long, longest %.2f ms", $0.ms, GPUGuard.secondBudgetMs,
                   100 * $0.ms / GPUGuard.secondBudgetMs, $0.longFrames, $0.maxMs)
        } ?? "no second judged yet"
        lines.append("guard \(level)\(held) · \(budget) · motion \(SceneOverrides.name(guardLine.motion))")
        let composeMs = compose.msPerDraw.map { String(format: "%.3f ms", $0) } ?? "-"
        lines.append("compose \(compose.redraws)/s \(composeMs)")
        for row in rows {
            let cadence: String
            switch row.cadence {
            case .everyTicks(let n): cadence = "c\(n)"
            case .onChange: cadence = "c-"
            }
            let box = row.box.map { "\($0.x),\($0.y) \($0.width)x\($0.height)" } ?? "-"
            let ms = row.msPerDraw.map { String(format: "%.3f ms", $0) } ?? "-"
            lines.append(
                "\(row.index) \(row.name) \(cadence)\(row.coarse ? " 2pt" : "") · \(row.redraws)/s \(ms) · "
                    + "\(row.state.rawValue) \(box)")
        }
        return lines
    }
}
