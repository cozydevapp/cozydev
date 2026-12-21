import Foundation
import Metal
import CozyCore

/// A glyph theme's glow: what its feeding lights and emitting puts give, spread over the cells around them and laid
/// onto the cells' ink and ground in linear light, at cell resolution (GlyphLight.metal). Made only for a theme with a
/// glow and something to feed it, with pipelines for the reaches the glow declares; it encodes its passes only in a
/// frame where an emitter shows (`GlyphScene.encodeFrame`), and its textures are made for a view the first frame they
/// are needed.
///
/// Its first pass, the emit pass, is open to whatever feeds the glow: `encode` hands it to the caller as an `Emitter`,
/// which draws each showing emitter into it.
final class GlyphLight {
    /// The glow with every number held to its bounds: the engine never trusts a number it did not bound.
    let glow: GlyphGlow
    private let emitPoints, emitPlate, blur, lit: MTLRenderPipelineState
    /// The wide reach's horizontal pass, which halves the grid as it blurs: made only for a glow with a wide reach.
    private let blurDown: MTLRenderPipelineState?
    /// The grains of a free field that feeds the glow, a tent of two cells a side each: made only for a theme with one.
    private let emitGrains: MTLRenderPipelineState?
    /// The shining points of a cloud, a tent of two cells a side each: made only for a theme with a cloud that shines.
    let emitClouds: MTLRenderPipelineState?
    /// The front of a cloud in tone, as shining points are drawn but in its surfaces' ramp inks at its tone (F3): made
    /// only for a theme with a cloud in tone whose front feeds the glow.
    let emitFronts: MTLRenderPipelineState?
    /// The tone grid's draw, one a reach a surface feeds (R9): made only for a theme whose surfaces emit to a reach the
    /// glow has (`GlyphTraits.toneEmits`).
    private let emitTone: MTLRenderPipelineState?
    /// The reaches the tone grid feeds, each one the glow has: a draw each.
    let toneReaches: [GlyphReach]

    static let emitFormat = MTLPixelFormat.rgba16Float
    /// The most passes `encode` makes: the emit pass, two for each reach, the lit pass.
    static let mostPasses = 6

    /// `GlyphEmitDraw` in GlyphLight.metal.
    struct EmitDraw {
        var put: SIMD4<Float>
    }

    /// `GlyphBlur` in GlyphLight.metal.
    private struct Blur {
        var step: SIMD4<Float>
    }

    /// `GlyphLit` in GlyphLight.metal.
    private struct Lit {
        var look: SIMD4<Float>
        var span: SIMD4<Float>
    }

    /// A reach's two half kernels, across and down, the centre's weight first.
    struct Kernel {
        let across: [Float], down: [Float]
    }

    /// One view's light textures at its grid's size: each declared reach's emit texture and the blur's, and the lit
    /// ink and ground the marks' pass reads in a frame with a glow; and the glow's numbers for the grid's cell.
    final class Textures {
        /// Each declared reach's kernels, counted for the grid's cell: a texel is a cell for the near reach and two
        /// for the wide one, which is blurred at half the grid's size, each side by its own.
        let kernels: [GlyphReach: Kernel]
        /// What a grain or a cloud's shining point lays into a texel is weighed by the texel's area, `GlyphGrid.unit`²
        /// over the cell's, so a light is as bright in every cell.
        let pointWeight: Float
        /// The near reach's emit texture, which ends the frame holding its blur, and the horizontal pass's.
        let near: (emit: MTLTexture, across: MTLTexture)?
        /// The wide reach's emit texture at the grid's size, and its two passes' at half of it, the last holding its
        /// blur.
        let wide: (emit: MTLTexture, across: MTLTexture, blurred: MTLTexture)?
        let ink, ground: MTLTexture

        init(
            near: (emit: MTLTexture, across: MTLTexture)?,
            wide: (emit: MTLTexture, across: MTLTexture, blurred: MTLTexture)?, ink: MTLTexture, ground: MTLTexture,
            kernels: [GlyphReach: Kernel], pointWeight: Float
        ) {
            self.kernels = kernels
            self.pointWeight = pointWeight
            self.near = near
            self.wide = wide
            self.ink = ink
            self.ground = ground
        }
    }

    /// The emit pass as the caller draws into it: its encoder, whose fragment texture 0 is the inks, and the draws
    /// of an emitter layer's cells. The caller sets the vertex stage's cells and place (`glyph_point_vertex`).
    struct Emitter {
        let encoder: MTLRenderCommandEncoder
        fileprivate let light: GlyphLight
        /// The textures' `pointWeight`.
        fileprivate let pointWeight: Float

        /// Cells `first..<first + count` of the cells' buffer, a point a cell: its feeding lights and, at `emit`,
        /// its emitting puts.
        func points(first: Int, count: Int, emit: GlyphEmit?) {
            guard count > 0 else { return }
            var draw = light.draw(emit)
            encoder.setRenderPipelineState(light.emitPoints)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<EmitDraw>.stride, index: 0)
            encoder.drawPrimitives(type: .point, vertexStart: first, vertexCount: count)
        }

        /// A free field's grains that feed the glow at `emit`, each at the latest place of its tail, its light shared
        /// between the cells around it by how near it is.
        func grains(_ field: GlyphFields.GrainUniforms, emit: GlyphEmit?) {
            guard let pipeline = light.emitGrains, field.drawn > 0 else { return }
            var draw = light.draw(emit)
            draw.put.w = pointWeight
            var uniforms = field
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<GlyphFields.GrainUniforms>.stride, index: 2)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<EmitDraw>.stride, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<GlyphFields.GrainUniforms>.stride, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: field.drawn)
        }

        /// A cloud's first `count` points from `first` in `points`, its shining ones, seen through `view`: each its ink
        /// times its own light, the fog and `back`, times the emit's strength, to the emit's reach, shared between the
        /// cells around it by how near it is, as a grain's is. It carries no fade: the lit pass weighs every cell by
        /// it. `frame` holds the grid for this pass: the canvas's right edge and top in `span`, the grid's columns and
        /// rows and its column 0's left edge and row 0's top in `target`, points a cell across in `look.w` and down in
        /// `place.w`. The points are bound at vertex buffer index 3, the view at 4 and the frame at 5, so the cells and
        /// their place, which the caller binds at 0 and 1 for every cell emitter, stay bound.
        func cloud(
            _ view: GlyphCloudView, frame: GlyphFreeFrame, points: MTLBuffer, first: Int, count: Int, emit: GlyphEmit?
        ) {
            guard let pipeline = light.emitClouds, count > 0 else { return }
            var draw = light.draw(emit)
            draw.put.w = pointWeight
            var view = view, frame = frame
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(points, offset: 0, index: 3)
            encoder.setVertexBytes(&view, length: MemoryLayout<GlyphCloudView>.stride, index: 4)
            encoder.setVertexBytes(&frame, length: MemoryLayout<GlyphFreeFrame>.stride, index: 5)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<EmitDraw>.stride, index: 0)
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count, baseInstance: first)
        }

        /// The front of a cloud in tone, its points `first..<first + count` of `points`, seen through `view` as the
        /// gather to tone sees them by `draw` (`GlyphToneGather.draw`): each its tone times the emit's strength in its
        /// surface's ramp ink at that tone (F3, as R9 for a surface), to the emit's reach, shared between the cells
        /// around it as a shining point's is. `surfaces` are the tone's surfaces' records. The same buffers as `cloud`,
        /// and the draw at vertex buffer 6 and the surfaces at 7.
        func front(
            _ view: GlyphCloudView, frame: GlyphFreeFrame, points: MTLBuffer, first: Int, count: Int, emit: GlyphEmit?,
            draw gather: GlyphToneGather.Draw, surfaces: MTLBuffer
        ) {
            guard let pipeline = light.emitFronts, count > 0 else { return }
            var draw = light.draw(emit)
            draw.put.w = pointWeight
            var view = view, frame = frame, gather = gather
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(points, offset: 0, index: 3)
            encoder.setVertexBytes(&view, length: MemoryLayout<GlyphCloudView>.stride, index: 4)
            encoder.setVertexBytes(&frame, length: MemoryLayout<GlyphFreeFrame>.stride, index: 5)
            encoder.setVertexBytes(&gather, length: MemoryLayout<GlyphToneGather.Draw>.stride, index: 6)
            encoder.setVertexBuffer(surfaces, offset: 0, index: 7)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<EmitDraw>.stride, index: 0)
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count, baseInstance: first)
        }

        /// The tone grid's cells whose surface emits, a draw a reach it feeds, each emit texel the mean of the light of
        /// the tone cells it covers, `tone` a cell's side (R9): `surfaces` and `count` are the tone's surfaces. `scaled`
        /// is the surfaces' records with the strengths a number scales this frame (F4), handed as bytes of the frame's
        /// own so a frame still in the air keeps its own; nil reads `surfaces`. How many draws it made.
        func tone(
            _ textures: GlyphTones.Textures, surfaces: MTLBuffer, scaled: [UInt32]? = nil, count: Int, tone: Int
        ) -> Int {
            guard let pipeline = light.emitTone else { return 0 }
            encoder.setRenderPipelineState(pipeline)
            if let scaled, !scaled.isEmpty, scaled.count * MemoryLayout<UInt32>.stride <= GlyphScene.PlaceBuffers.bytesLimit {
                scaled.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 1) }
            } else {
                encoder.setFragmentBuffer(surfaces, offset: 0, index: 1)
            }
            encoder.setFragmentTexture(textures.base, index: 1)
            encoder.setFragmentTexture(textures.veil, index: 2)
            for reach in light.toneReaches {
                var head = SIMD4<UInt32>(UInt32(max(tone, 1)), UInt32(count), reach == .wide ? 1 : 0, 0)
                encoder.setFragmentBytes(&head, length: MemoryLayout<SIMD4<UInt32>>.stride, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            }
            return light.toneReaches.count
        }

        /// A still's cells from its plate, over the whole grid.
        func plate(_ plate: MTLTexture, emit: GlyphEmit?) {
            var draw = light.draw(emit)
            encoder.setRenderPipelineState(light.emitPlate)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<EmitDraw>.stride, index: 0)
            encoder.setFragmentTexture(plate, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
    }

    /// `grains`: whether a free field of the theme feeds the glow, so its grains' emit pipeline is made; `clouds`:
    /// whether a cloud of the theme has shining points, so their emit pipeline is made; `fronts`: whether a cloud in
    /// tone's front feeds it, so the fronts' emit pipeline is made; `tone`: the reaches the theme's surfaces feed from
    /// tone, so the tone grid's emit pipeline is made for those of them the glow has.
    init(
        glow given: GlyphGlow, grains: Bool = false, clouds: Bool = false, fronts: Bool = false,
        tone: (near: Bool, wide: Bool) = (false, false),
        device: MTLDevice, library: MTLLibrary
    ) throws {
        func bounded(_ value: Double, _ range: ClosedRange<Double>) -> Double {
            value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
        }
        func spread(_ reach: GlyphReach) -> GlyphGlow.Spread? {
            given.spread(reach).map {
                .init(reach: bounded($0.reach, GlyphCaps.reach(reach)), gain: bounded($0.gain, GlyphCaps.glowGain))
            }
        }
        // A glow of neither reach is refused by the reader; one made by hand gets the near reach's least.
        var glow = GlyphGlow(near: spread(.near), wide: spread(.wide), haze: bounded(given.haze, GlyphCaps.haze))
        if glow.near == nil && glow.wide == nil { glow.near = .init(reach: GlyphCaps.nearReach.lowerBound, gain: 0) }
        self.glow = glow

        enum Blend { case none, add }
        func make(
            _ vertex: String, _ fragment: String, _ formats: [(MTLPixelFormat, Blend)],
            constants: MTLFunctionConstantValues? = nil
        ) throws -> MTLRenderPipelineState {
            guard let v = library.makeFunction(name: vertex) else { throw SceneRendererError.missingFunction(vertex) }
            let made = try constants.map { try library.makeFunction(name: fragment, constantValues: $0) }
                ?? library.makeFunction(name: fragment)
            guard let f = made else { throw SceneRendererError.missingFunction(fragment) }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = fragment
            descriptor.vertexFunction = v
            descriptor.fragmentFunction = f
            for (i, (format, blend)) in formats.enumerated() {
                let attachment = descriptor.colorAttachments[i]!
                attachment.pixelFormat = format
                if blend == .add {
                    attachment.isBlendingEnabled = true
                    attachment.sourceRGBBlendFactor = .one
                    attachment.destinationRGBBlendFactor = .one
                    attachment.sourceAlphaBlendFactor = .one
                    attachment.destinationAlphaBlendFactor = .zero
                }
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        let pair = glow.near != nil && glow.wide != nil
        let emits = Array(repeating: (Self.emitFormat, Blend.add), count: pair ? 2 : 1)
        emitPoints = try make("glyph_point_vertex", pair ? "glyph_emit_pair_fragment" : "glyph_emit_fragment", emits)
        emitPlate = try make(
            "glyph_full_vertex", pair ? "glyph_emit_plate_pair_fragment" : "glyph_emit_plate_fragment", emits)
        emitGrains = grains
            ? try make(
                "glyph_grain_emit_vertex", pair ? "glyph_grain_emit_pair_fragment" : "glyph_grain_emit_fragment", emits)
            : nil
        emitClouds = clouds
            ? try make(
                "glyph_cloud_emit_vertex", pair ? "glyph_cloud_emit_pair_fragment" : "glyph_cloud_emit_fragment", emits)
            : nil
        emitFronts = fronts
            ? try make(
                "glyph_cloud_tone_emit_vertex",
                pair ? "glyph_cloud_tone_emit_pair_fragment" : "glyph_cloud_tone_emit_fragment", emits)
            : nil
        toneReaches = [
            tone.near && glow.near != nil ? GlyphReach.near : nil, tone.wide && glow.wide != nil ? .wide : nil,
        ].compactMap { $0 }
        emitTone = toneReaches.isEmpty
            ? nil
            : try make(
                "glyph_full_vertex", pair ? "glyph_tone_emit_pair_fragment" : "glyph_tone_emit_fragment", emits)
        blur = try make("glyph_full_vertex", "glyph_blur_fragment", [(Self.emitFormat, .none)])
        blurDown = glow.wide == nil
            ? nil : try make("glyph_full_vertex", "glyph_blur_down_fragment", [(Self.emitFormat, .none)])
        let constants = MTLFunctionConstantValues()
        var near = glow.near != nil, wide = glow.wide != nil
        constants.setConstantValue(&near, type: .bool, index: 1)
        constants.setConstantValue(&wide, type: .bool, index: 2)
        lit = try make(
            "glyph_full_vertex", "glyph_lit_fragment", [(.rgba8Unorm, .none), (.rgba8Unorm, .none)],
            constants: constants)
    }

    /// A Gaussian's half kernel for a reach in points over texels of `texel` points: sigma a third of the reach, taps
    /// out to three sigmas, the centre's weight first, the weights summing to one over the whole kernel (the centre
    /// once, each other weight twice). The reach is bounded before it is counted in taps.
    static func kernel(reach: Double, texel: Double) -> [Float] {
        let bounded = reach.isFinite ? min(max(reach, GlyphCaps.nearReach.lowerBound), GlyphCaps.wideReach.upperBound)
            : GlyphCaps.nearReach.lowerBound
        let sigma = bounded / 3 / texel
        let taps = Int((3 * sigma).rounded(.up))
        let raw = (0...taps).map { exp(-Double($0 * $0) / (2 * sigma * sigma)) }
        let sum = raw[0] + 2 * raw.dropFirst().reduce(0, +)
        return raw.map { Float($0 / sum) }
    }

    /// The draw's uniforms for an emitter layer whose puts emit at `emit`.
    fileprivate func draw(_ emit: GlyphEmit?) -> EmitDraw {
        let strength = emit.map {
            $0.strength.isFinite ? min(max($0.strength, GlyphCaps.emitStrength.lowerBound), GlyphCaps.emitStrength.upperBound) : 0
        } ?? 0
        return EmitDraw(put: SIMD4(
            Float(strength), emit?.reach == .wide ? 1 : 0, glow.near == nil ? 1 : 0, 0))
    }

    /// Each declared reach's kernels for a cell of `cellWidth` × `cellHeight` points.
    func kernels(cellWidth: Double, cellHeight: Double) -> [GlyphReach: Kernel] {
        var kernels: [GlyphReach: Kernel] = [:]
        for (reach, spread, texels) in [(GlyphReach.near, glow.near, 1.0), (.wide, glow.wide, 2.0)] {
            guard let spread else { continue }
            kernels[reach] = Kernel(
                across: Self.kernel(reach: spread.reach, texel: texels * cellWidth),
                down: Self.kernel(reach: spread.reach, texel: texels * cellHeight))
        }
        return kernels
    }

    /// A view's light textures for a grid of `columns` × `rows` cells of `cellWidth` × `cellHeight` points, which the
    /// glow's kernels and its points' weight are counted for.
    func textures(
        columns: Int, rows: Int, cellWidth: Double = GlyphGrid.unit, cellHeight: Double = GlyphGrid.unit,
        device: MTLDevice
    ) -> Textures {
        func texture(_ format: MTLPixelFormat, _ width: Int, _ height: Int, _ label: String) -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: width, height: height, mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = [.renderTarget, .shaderRead]
            guard let made = device.makeTexture(descriptor: descriptor) else {
                fatalError("GlyphLight: no \(width) × \(height) \(label) texture")
            }
            made.label = label
            return made
        }
        let halfColumns = (columns + 1) / 2, halfRows = (rows + 1) / 2
        return Textures(
            near: glow.near == nil ? nil : (
                texture(Self.emitFormat, columns, rows, "glyph glow near"),
                texture(Self.emitFormat, columns, rows, "glyph glow near across")),
            wide: glow.wide == nil ? nil : (
                texture(Self.emitFormat, columns, rows, "glyph glow wide"),
                texture(Self.emitFormat, halfColumns, halfRows, "glyph glow wide across"),
                texture(Self.emitFormat, halfColumns, halfRows, "glyph glow wide blurred")),
            ink: texture(.rgba8Unorm, columns, rows, "glyph lit ink"),
            ground: texture(.rgba8Unorm, columns, rows, "glyph lit ground"),
            kernels: kernels(cellWidth: cellWidth, cellHeight: cellHeight),
            pointWeight: Float(GlyphGrid.unit * GlyphGrid.unit / (cellWidth * cellHeight)))
    }

    /// The glow into `textures`' lit ink and ground from the cells' `ink` and `ground`: the emit pass, whose draws
    /// `emit` makes, each reach's blur and the lit pass. `span` is the fade's, as `GlyphFade` holds it. Each pass is
    /// sampled into `timing` as the scene's layer, 0, as the cells' pass is. How many passes it encoded.
    func encode(
        into buffer: MTLCommandBuffer, textures: Textures, ink: MTLTexture, ground: MTLTexture, inks: MTLTexture,
        span: SIMD4<Float>, timing: LayerTimer.Frame? = nil, emit: (Emitter) -> Void
    ) -> Int {
        var passes = 0
        // 1. Emit.
        let pass = MTLRenderPassDescriptor()
        for (i, target) in [textures.near?.emit, textures.wide?.emit].compactMap({ $0 }).enumerated() {
            pass.colorAttachments[i].texture = target
            pass.colorAttachments[i].loadAction = .clear
            pass.colorAttachments[i].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[i].storeAction = .store
        }
        timing?.sample(pass, layer: 0)
        if let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) {
            passes += 1
            encoder.label = "glyph glow emit"
            encoder.setFragmentTexture(inks, index: 0)
            emit(Emitter(encoder: encoder, light: self, pointWeight: textures.pointWeight))
            encoder.endEncoding()
        }

        // 2. Blur.
        func blurPass(
            _ pipeline: MTLRenderPipelineState, from: MTLTexture, to: MTLTexture, step: SIMD2<Float>, kernel: [Float],
            label: String
        ) {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = to
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .store
            timing?.sample(pass, layer: 0)
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            passes += 1
            encoder.label = label
            var blur = Blur(step: SIMD4(step.x, step.y, Float(kernel.count - 1), 0))
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&blur, length: MemoryLayout<Blur>.stride, index: 0)
            kernel.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 1) }
            encoder.setFragmentTexture(from, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        if let near = textures.near, let kernel = textures.kernels[.near] {
            blurPass(
                blur, from: near.emit, to: near.across, step: SIMD2(1, 0), kernel: kernel.across,
                label: "glyph glow near across")
            blurPass(
                blur, from: near.across, to: near.emit, step: SIMD2(0, 1), kernel: kernel.down,
                label: "glyph glow near down")
        }
        if let wide = textures.wide, let kernel = textures.kernels[.wide], let blurDown {
            blurPass(
                blurDown, from: wide.emit, to: wide.across, step: SIMD2(1, 0), kernel: kernel.across,
                label: "glyph glow wide across")
            blurPass(
                blur, from: wide.across, to: wide.blurred, step: SIMD2(0, 1), kernel: kernel.down,
                label: "glyph glow wide down")
        }

        // 3. Lit.
        let litPass = MTLRenderPassDescriptor()
        for (i, target) in [textures.ink, textures.ground].enumerated() {
            litPass.colorAttachments[i].texture = target
            litPass.colorAttachments[i].loadAction = .dontCare
            litPass.colorAttachments[i].storeAction = .store
        }
        timing?.sample(litPass, layer: 0)
        if let encoder = buffer.makeRenderCommandEncoder(descriptor: litPass) {
            passes += 1
            encoder.label = "glyph glow lit"
            var uniforms = Lit(
                look: SIMD4(Float(glow.near?.gain ?? 0), Float(glow.wide?.gain ?? 0), Float(glow.haze), 0), span: span)
            encoder.setRenderPipelineState(lit)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Lit>.stride, index: 0)
            encoder.setFragmentTexture(ink, index: 0)
            encoder.setFragmentTexture(ground, index: 1)
            if let near = textures.near { encoder.setFragmentTexture(near.emit, index: 2) }
            if let wide = textures.wide { encoder.setFragmentTexture(wide.blurred, index: 3) }
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        return passes
    }
}
