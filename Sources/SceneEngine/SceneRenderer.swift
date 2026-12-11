import Foundation
import Metal
import QuartzCore
import CozyCore

public enum SceneRendererError: Error {
    case noDevice
    case noCommandQueue
    case missingFunction(String)
    case noBuffer(String)
}

/// The app's one Metal device, queue and shader library, and the compositor
/// that stacks a scene's layers onto a drawable.
public final class SceneRenderer {
    /// The ink #0e1430, the colour under every scene, as raw bytes in the
    /// bgra8Unorm target.
    public static let ink = MTLClearColor(red: 0x0e / 255.0, green: 0x14 / 255.0, blue: 0x30 / 255.0, alpha: 1)

    public let device: MTLDevice
    public let queue: MTLCommandQueue
    public let library: MTLLibrary
    /// The pipelines made so far, by name: the one thing here that changes after the renderer is made, so the one
    /// thing behind a lock. The tool draws from several threads at once; the app from one, where the lock is never
    /// waited on.
    private var pipelines: [String: MTLRenderPipelineState] = [:]
    private let pipelinesLock = NSLock()
    private let compose: MTLRenderPipelineState
    /// The compositor's fragment unblended: a copy of the cache into the target.
    private let copy: MTLRenderPipelineState

    public static func make() throws -> SceneRenderer {
        guard let device = MTLCreateSystemDefaultDevice() else { throw SceneRendererError.noDevice }
        guard let queue = device.makeCommandQueue() else { throw SceneRendererError.noCommandQueue }
        return try SceneRenderer(device: device, queue: queue, library: device.makeDefaultLibrary(bundle: shaderBundle()))
    }

    /// The bundle holding default.metallib. In the app it sits in
    /// Contents/Resources, which SwiftPM's generated accessor does not look
    /// in, and that accessor stops the process when it finds no bundle. So
    /// the app's copy is looked for first, and `Bundle.module` (the tests)
    /// only after.
    private static func shaderBundle() -> Bundle {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("cozydev_SceneEngine.bundle"),
           let bundle = Bundle(url: url) {
            return bundle
        }
        return Bundle.module
    }

    private init(device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary) throws {
        self.device = device
        self.queue = queue
        self.library = library
        queue.label = "cozydev scene"
        compose = try Self.makePipeline(device: device, library: library,
                                        vertex: "scene_full_target_vertex", fragment: "scene_compose_fragment", blended: true)
        copy = try Self.makePipeline(device: device, library: library,
                                     vertex: "scene_full_target_vertex", fragment: "scene_compose_fragment", blended: false)
    }

    /// A pipeline drawing into a bgra8Unorm texture, made once per name.
    /// Blended is premultiplied source-over: one, one minus source alpha.
    public func pipeline(vertex: String, fragment: String, blended: Bool) throws -> MTLRenderPipelineState {
        let key = "\(vertex) \(fragment) \(blended)"
        // Made under the lock, so two threads asking for the same new pipeline compile it once.
        return try pipelinesLock.withLock {
            if let cached = pipelines[key] { return cached }
            let made = try Self.makePipeline(device: device, library: library, vertex: vertex, fragment: fragment, blended: blended)
            pipelines[key] = made
            return made
        }
    }

    private static func makePipeline(device: MTLDevice, library: MTLLibrary,
                                     vertex: String, fragment: String, blended: Bool) throws -> MTLRenderPipelineState {
        guard let vertexFunction = library.makeFunction(name: vertex) else { throw SceneRendererError.missingFunction(vertex) }
        guard let fragmentFunction = library.makeFunction(name: fragment) else { throw SceneRendererError.missingFunction(fragment) }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "\(vertex) \(fragment)"
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        if blended {
            attachment.isBlendingEnabled = true
            attachment.rgbBlendOperation = .add
            attachment.alphaBlendOperation = .add
            attachment.sourceRGBBlendFactor = .one
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// Redraws the `due` layers into their textures, then stacks the layers onto `target`, cleared first to
    /// the ink #0e1430 or to `clear`.
    ///
    /// With a `stack`, as the app, `cozydev-theme cost` and the shots draw, it stacks what `stack` says for the
    /// frame at `tick`: no layer that drew nothing, and the layers that stand still from the stack's cache, rebuilt
    /// first in the same buffer when the stack says so. Without one it stacks every layer, which is what the
    /// stack's result equals byte for byte.
    ///
    /// All of it goes in one command buffer, which is returned uncommitted:
    /// the caller adds its handlers and commits. The content must already be
    /// prepared. With `timing`, as the developer view draws, every pass is
    /// timed into it.
    public func encodeFrame(content: SceneContent, textures: LayerTextures, due: [Int],
                            frame: (Int) -> SceneFrame, target: MTLTexture,
                            stack: LayerStack? = nil, tick: Int = 0,
                            clear: MTLClearColor = SceneRenderer.ink,
                            timing: LayerTimer.Frame? = nil) -> MTLCommandBuffer {
        // A content that draws itself draws the whole frame straight into the target: no layer textures, no stack.
        if let drawing = content as? SceneSelfDrawing {
            return drawing.encodeFrame(queue: queue, frame: frame(0), target: target, timing: timing)
        }
        guard let buffer = queue.makeCommandBuffer() else {
            fatalError("SceneEngine: the queue gave no command buffer")
        }
        buffer.label = "scene frame"

        var drawn: [(layer: Int, blank: Bool, box: MTLScissorRect?)] = []
        for layer in due where layer >= 0 && layer < textures.count {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = textures.texture(layer)
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[0].storeAction = .store
            timing?.sample(pass, layer: layer)
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { continue }
            encoder.label = content.layers.indices.contains(layer) ? content.layers[layer].name : "layer \(layer)"
            let layerFrame = frame(layer)
            content.encode(layer: layer, frame: layerFrame, into: encoder)
            encoder.endEncoding()
            let box = content.box(layer: layer, frame: layerFrame).map {
                Self.targetRect($0, texelSize: textures.isCoarse(layer) ? 2 : 1, target: target)
            }
            let blank = content.drawsNothing(layer: layer, frame: layerFrame)
            if blank { timing?.drewNothing(layer) }
            drawn.append((layer, blank, box))
        }

        var layers = Array(0..<textures.count)
        var start: MTLTexture?
        if let stack {
            let step = stack.frame(
                textures: textures, cadences: content.layers.map(\.cadence), drawn: drawn, tick: tick, target: target,
                clear: clear)
            layers = step.frame.stacked
            if let cache = step.cache {
                if let rebuild = step.frame.rebuild {
                    compose(rebuild, textures: textures, boxes: stack.box, onto: cache, clear: clear, label: "cache",
                            timing: timing, in: buffer)
                }
                start = cache
            }
        }
        compose(layers, textures: textures, boxes: stack?.box ?? { _ in nil }, onto: target, from: start, clear: clear,
                label: "compose", timing: timing, in: buffer)
        return buffer
    }

    /// A layer's box in scene pixels as the target's pixels it can reach: rounded out to whole texels of a coarse
    /// layer, whose texel i covers target pixels 2i and 2i + 1, and clamped to the target. It may be empty.
    static func targetRect(_ box: LayerBox, texelSize: Int, target: MTLTexture) -> MTLScissorRect {
        func down(_ v: Int) -> Int { v >= 0 ? v / texelSize * texelSize : 0 }
        func up(_ v: Int) -> Int { (v + texelSize - 1) / texelSize * texelSize }
        let x0 = min(max(down(box.x0), 0), target.width), y0 = min(max(down(box.y0), 0), target.height)
        let x1 = min(max(up(box.x1), x0), target.width), y1 = min(max(up(box.y1), y0), target.height)
        return MTLScissorRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Stacks the layers in order onto `target`, which starts as a copy of `from` or, with none, as `clear`. Each
    /// layer is drawn only inside its box, where `boxes` gives one: outside it the layer is transparent, and
    /// source-over of a transparent pixel leaves the target's bytes as they were.
    private func compose(_ layers: [Int], textures: LayerTextures, boxes: (Int) -> MTLScissorRect?,
                         onto target: MTLTexture, from: MTLTexture? = nil,
                         clear: MTLClearColor, label: String, timing: LayerTimer.Frame? = nil,
                         in buffer: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = from == nil ? .clear : .dontCare
        pass.colorAttachments[0].clearColor = clear
        pass.colorAttachments[0].storeAction = .store
        timing?.sample(pass, layer: -1)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = label
        var texelSize: UInt32 = 1
        var drew = false
        if let from {
            // The copy covers every pixel, so what the target held before does not matter.
            encoder.setRenderPipelineState(copy)
            encoder.setFragmentTexture(from, index: 0)
            encoder.setFragmentBytes(&texelSize, length: MemoryLayout<UInt32>.size, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            drew = true
        }
        encoder.setRenderPipelineState(self.compose)
        let whole = MTLScissorRect(x: 0, y: 0, width: target.width, height: target.height)
        for layer in layers where layer >= 0 && layer < textures.count {
            let box = boxes(layer) ?? whole
            // A layer whose box misses the target adds nothing to it.
            guard box.width > 0, box.height > 0 else { continue }
            encoder.setScissorRect(box)
            // How many target pixels one texel covers on each side.
            texelSize = textures.isCoarse(layer) ? 2 : 1
            encoder.setFragmentTexture(textures.texture(layer), index: 0)
            encoder.setFragmentBytes(&texelSize, length: MemoryLayout<UInt32>.size, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            drew = true
        }
        // A pass that only clears has no time worth showing.
        if !drew { timing?.drewNothing(-1) }
        encoder.endEncoding()
    }

    /// Draws each figure in `only` into its overlay's next drawable at its placement, in the same buffer as the
    /// scene's frame and after it, and returns each draw's drawable for the caller to present: nil where the figure
    /// is not in `only` (its overlay keeps its pixels), its placement is nil (it is outside the view) or no drawable
    /// came. Each overlay reads the layers above the man's layer from `textures`, on whichever grid each one is.
    public func encodeFigures(
        _ draws: [FigureDraw], overlays: [FigureOverlay], placements: [FigureOverlay.Placement?], only: [Int],
        textures: LayerTextures, aboveMan: [Int], into buffer: MTLCommandBuffer
    ) -> [CAMetalDrawable?] {
        let above = aboveMan.filter { $0 >= 0 && $0 < textures.count }.map {
            (texture: textures.texture($0), coarse: textures.isCoarse($0))
        }
        let drawing = Set(only)
        return zip(zip(draws, overlays), placements).enumerated().map { i, figure in
            let ((draw, overlay), placed) = figure
            guard drawing.contains(i) else { return nil }
            return placed.flatMap { overlay.encode(draw, at: $0, above: above, into: buffer) }
        }
    }
}
