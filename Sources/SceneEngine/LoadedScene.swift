import Foundation
import Metal
import CozyCore

/// A scene with one more layer on top that only costs, to push the GPU guard down its steps
/// (`COZYDEV_SCENE_LOAD=<n>`): every pixel runs n iterations of busy work each tick and the layer stays
/// transparent (Load.metal). Every other layer is the wrapped scene's, asked as it would be.
public final class LoadedScene: SceneContent {
    public let content: SceneContent
    public let iterations: Int
    public let layers: [SceneLayerSpec]
    private var load: MTLRenderPipelineState?

    public init(_ content: SceneContent, iterations: Int) {
        self.content = content
        self.iterations = max(iterations, 0)
        layers = content.layers + [SceneLayerSpec(name: "load", cadence: .everyTicks(1), coarsens: true)]
    }

    private var loadLayer: Int { layers.count - 1 }

    public func prepare(_ renderer: SceneRenderer) throws {
        try content.prepare(renderer)
        if load == nil {
            load = try renderer.pipeline(vertex: "scene_full_target_vertex", fragment: "scene_load_fragment", blended: false)
        }
    }

    /// Matches `Load` in Load.metal.
    private struct LoadUniforms {
        var iterations: UInt32
        var zero: Float
    }

    public func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {
        guard layer == loadLayer else {
            content.encode(layer: layer, frame: frame, into: encoder)
            return
        }
        guard let load else { return }
        var uniforms = LoadUniforms(iterations: UInt32(min(iterations, Int(UInt32.max))), zero: 0)
        encoder.setRenderPipelineState(load)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<LoadUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    public func textRim(at date: Date) -> Double { content.textRim(at: date) }

    /// The load layer is drawn every tick and stacked over the whole layer, as plan 3's was.
    public func revision(layer: Int, frame: SceneFrame) -> Int? {
        layer == loadLayer ? nil : content.revision(layer: layer, frame: frame)
    }

    public func drawsNothing(layer: Int, frame: SceneFrame) -> Bool {
        layer == loadLayer ? false : content.drawsNothing(layer: layer, frame: frame)
    }

    public func box(layer: Int, frame: SceneFrame) -> LayerBox? {
        layer == loadLayer ? nil : content.box(layer: layer, frame: frame)
    }

    public func viewClosed(_ view: Int) { content.viewClosed(view) }

    public func worldChanged() { content.worldChanged() }

    public func tuned(_ tune: SceneTune) { content.tuned(tune) }

    public func lantern(view: Int) -> Int? { content.lantern(view: view) }

    public func alarmTail(view: Int) -> (seconds: TimeInterval, rests: Bool)? { content.alarmTail(view: view) }

    public var stillDoc: SceneDoc? { content.stillDoc }

    public func figureDraws(frame: SceneFrame) -> [FigureDraw] {
        content.figureDraws(frame: frame)
    }
}
