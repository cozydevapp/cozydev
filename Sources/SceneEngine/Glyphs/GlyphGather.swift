import Foundation
import Metal
import CozyCore

/// A theme's clouds in characters gathered into the cells (R8), made only for a theme with one (`GlyphTraits.charClouds`)
/// that holds a point: each showing such cloud's points drawn into the cell their centre lies in, the nearest winning,
/// each in its own material's characters (R1, R5), and then, in the cells' pass at the place of the first that shows,
/// each cell a point landed in given the character that point's light has in its material, and its material's ground
/// ink as the cell's ground where the material has one (R6). `GlyphGather.metal` holds its three shaders.
final class GlyphGather {
    /// The gather pass's points, depth-tested, and the cells' pass's full-grid draw.
    private let points: MTLRenderPipelineState
    private let nearest: MTLDepthStencilState
    private let cells: MTLRenderPipelineState
    /// The theme's first `GlyphCaps.materials` materials as `GlyphGatherMaterial` records (R5), made once.
    private let materials: MTLBuffer
    private let materialCount: Int

    /// A view's gather textures, made with its cell textures: one texel a cell of the grid drawn (R4).
    struct Textures {
        /// A cell's nearest point: rgb its ink times `dim + (1 − dim) × light`, alpha its character plus one, plus
        /// 128 when its material has a ground, over 255; 0 alpha where none landed.
        let written: MTLTexture
        /// The winning point's material's ground ink, black without one; alpha 1 wherever a point won.
        let body: MTLTexture
        let depth: MTLTexture
    }

    /// `GlyphGatherDraw` in GlyphGather.metal.
    struct Draw {
        var gather: SIMD4<Float>
    }

    /// The reach a point's depth is counted over: no point of a cloud can stand farther along its view. With r
    /// `GlyphCaps.cloudReach` (512), a point is within r of the origin on each axis (32 768 steps of the largest
    /// unit), so within r√3 of it, and its pivot, three numbers each held within r, is within r√3 too: the point is
    /// within 2 r√3 of its pivot, and a tilt and a turn about the pivot keep that distance, so the posed point stays
    /// within 3 r√3 of the origin, under 2 670. `look` is within r√3 and the eye within 2 r√3 of it, a sway or a
    /// levelling keeping that distance and a drift adding a tenth of it, under 2 840 from the origin. So no point is
    /// 5 600 from the eye, and 16 r is room enough.
    static let far = 16 * GlyphCaps.cloudReach

    /// `inks` is how many inks the theme has: a material's ground outside them is no ground.
    /// `after` is whether a cell can stand after the toned image (`GlyphTraits.cellsOverTone`): the gathered cells then
    /// write the word the cells' pass keeps of it (R8), as every draw of that pass does.
    init(device: MTLDevice, library: MTLLibrary, materials: [GlyphMaterial], inks: Int, after: Bool = false) throws {
        let held = materials.prefix(GlyphCaps.materials)
        // One record at least, so a theme of none still has a buffer to bind; its count says none is there.
        var records = [UInt32]()
        for material in held { records += Self.record(material, inks: inks) }
        if records.isEmpty { records = [UInt32](repeating: 0, count: Self.recordWords) }
        guard
            let buffer = records.withUnsafeBytes({
                device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
            })
        else { throw SceneRendererError.noBuffer("glyph gather materials") }
        buffer.label = "glyph gather materials"
        self.materials = buffer
        materialCount = held.count

        func function(_ name: String) throws -> MTLFunction {
            guard let made = library.makeFunction(name: name) else { throw SceneRendererError.missingFunction(name) }
            return made
        }
        let gather = MTLRenderPipelineDescriptor()
        gather.label = "glyph_gather_fragment"
        gather.vertexFunction = try function("glyph_gather_vertex")
        gather.fragmentFunction = try function("glyph_gather_fragment")
        gather.colorAttachments[0].pixelFormat = .rgba8Unorm
        gather.colorAttachments[1].pixelFormat = .rgba8Unorm
        gather.depthAttachmentPixelFormat = .depth32Float
        points = try device.makeRenderPipelineState(descriptor: gather)

        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .less
        depth.isDepthWriteEnabled = true
        depth.label = "glyph gather nearest"
        guard let nearest = device.makeDepthStencilState(descriptor: depth) else {
            throw SceneRendererError.missingFunction("glyph gather depth state")
        }
        self.nearest = nearest

        // The ink and the mark replaced; the ground blended source-over with the fragment's alpha, 1 where the
        // winning point's material has a ground and 0 where not, so the cell keeps the ground it had (R6).
        let laid = MTLRenderPipelineDescriptor()
        laid.label = "glyph_gather_cells_fragment"
        laid.vertexFunction = try function("glyph_full_vertex")
        let constants = MTLFunctionConstantValues()
        var after = after
        constants.setConstantValue(&after, type: .bool, index: 10)
        laid.fragmentFunction = try library.makeFunction(name: "glyph_gather_cells_fragment", constantValues: constants)
        for i in 0..<3 { laid.colorAttachments[i].pixelFormat = .rgba8Unorm }
        if after { GlyphScene.standsAfter(laid.colorAttachments[3]) }
        let ground = laid.colorAttachments[1]!
        ground.isBlendingEnabled = true
        ground.sourceRGBBlendFactor = .sourceAlpha
        ground.destinationRGBBlendFactor = .oneMinusSourceAlpha
        ground.sourceAlphaBlendFactor = .one
        ground.destinationAlphaBlendFactor = .zero
        cells = try device.makeRenderPipelineState(descriptor: laid)
    }

    /// The gather textures of a grid of `columns` × `rows`: 4 bytes a cell each, the depth one never stored.
    static func textures(columns: Int, rows: Int, device: MTLDevice) -> Textures {
        func texture(_ format: MTLPixelFormat, _ label: String) -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: columns, height: rows, mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = format == .depth32Float ? .renderTarget : [.renderTarget, .shaderRead]
            guard let made = device.makeTexture(descriptor: descriptor) else {
                fatalError("GlyphGather: no \(columns) × \(rows) \(label) texture")
            }
            made.label = label
            return made
        }
        return Textures(
            written: texture(.rgba8Unorm, "glyph gather written"), body: texture(.rgba8Unorm, "glyph gather body"),
            depth: texture(.depth32Float, "glyph gather depth"))
    }

    /// One showing cloud in characters to gather: its points from `first`, `count` of them, seen through `view`; each
    /// point's gain is its material's.
    struct Cloud {
        let view: GlyphCloudView
        let first: Int, count: Int
    }

    /// The gather pass into `textures`: cleared to no point and the farthest depth, then each of `clouds`' points into
    /// its cell, the nearest winning. `frame` is the grid as the glow's emit pass holds it; the inks at vertex texture
    /// 0, the materials at vertex buffer 4. With `timing` the pass is sampled under `LayerTimer.gather`, its own row
    /// (R10). Whether a pass was encoded.
    func encode(
        _ clouds: [Cloud], points buffer: MTLBuffer, frame: GlyphFreeFrame, inks: MTLTexture, textures: Textures,
        timing: LayerTimer.Frame? = nil, into commands: MTLCommandBuffer
    ) -> Bool {
        let pass = MTLRenderPassDescriptor()
        for (i, texture) in [textures.written, textures.body].enumerated() {
            pass.colorAttachments[i].texture = texture
            pass.colorAttachments[i].loadAction = .clear
            pass.colorAttachments[i].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[i].storeAction = .store
        }
        pass.depthAttachment.texture = textures.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        timing?.sample(pass, layer: LayerTimer.gather)
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.label = "glyph gather"
        encoder.setRenderPipelineState(points)
        encoder.setDepthStencilState(nearest)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        var frame = frame
        encoder.setVertexBytes(&frame, length: MemoryLayout<GlyphFreeFrame>.stride, index: 1)
        encoder.setVertexBuffer(materials, offset: 0, index: 4)
        encoder.setVertexTexture(inks, index: 0)
        var draw = Draw(gather: SIMD4(Float(materialCount), Float(Self.far), 0, 0))
        // A pass with no point to draw has no time to give (`LayerTimer`).
        if !clouds.contains(where: { $0.count > 0 }) { timing?.drewNothing(LayerTimer.gather) }
        for cloud in clouds where cloud.count > 0 {
            var view = cloud.view
            encoder.setVertexBytes(&view, length: MemoryLayout<GlyphCloudView>.stride, index: 2)
            encoder.setVertexBytes(&draw, length: MemoryLayout<Draw>.stride, index: 3)
            encoder.drawPrimitives(type: .point, vertexStart: cloud.first, vertexCount: cloud.count)
        }
        encoder.endEncoding()
        return true
    }

    /// The cells' pass's draw of the gathered cells, each in the character the gather wrote for it on its material's
    /// ground: the encoder's pipeline is set here, `written` bound at fragment texture 1, where a still's plate is
    /// bound again before its own draw, and `body` at fragment texture 2, which no other draw of the pass reads.
    func encodeCells(textures: Textures, into encoder: MTLRenderCommandEncoder) {
        encoder.setRenderPipelineState(cells)
        encoder.setFragmentTexture(textures.written, index: 1)
        encoder.setFragmentTexture(textures.body, index: 2)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    /// A material's gain held to `GlyphCaps.cloudCharGain`; one that is not a number is its least.
    static func gain(_ gain: Double) -> Double {
        let range = GlyphCaps.cloudCharGain
        return gain.isNaN ? range.lowerBound : min(max(gain, range.lowerBound), range.upperBound)
    }

    /// The words of one `GlyphGatherMaterial`.
    static let recordWords = 4 + GlyphCaps.chars

    /// `GlyphGatherMaterial` in GlyphGather.metal: the material's gain held as `gain(_:)` holds it, `dim` held to 0…1,
    /// how many characters it has, its ground's ink plus one (0 for none, and for a ground that is none of the theme's
    /// `inks`, before the first or past the last), and its first `GlyphCaps.chars` characters, each held to the
    /// characters a theme can have (one past its own is drawn as no character).
    static func record(_ material: GlyphMaterial, inks: Int) -> [UInt32] {
        let among = material.among.prefix(GlyphCaps.chars)
        let dim = material.dim.isNaN ? 0 : min(max(material.dim, 0), 1)
        var out = [UInt32](repeating: 0, count: recordWords)
        out[0] = Float(gain(material.gain)).bitPattern
        out[1] = Float(dim).bitPattern
        out[2] = UInt32(among.count)
        let inks = min(inks, GlyphCaps.inks)
        if let ground = material.ground, ground >= 0, ground < inks { out[3] = UInt32(ground + 1) }
        for (i, index) in among.enumerated() { out[4 + i] = UInt32(min(max(index, 0), GlyphCaps.chars - 1)) }
        return out
    }
}

/// A theme's clouds in tone gathered to the tone grid (R10), made only for a toned theme with such a cloud that holds
/// a point (`GlyphTraits.toneClouds`): a pass of its own beside the gather to characters, whose points land whatever
/// the theme's materials are. Each showing cloud in tone's drawn points go into the tone cell their centre lies in, the
/// nearest winning, each its tone in its own surface: the light `glyphCloudSee` gives it, plus its surface's gloss,
/// plus the front's lift for the last points it draws, held to 0…1. The tone grid's pass then lays the gathered
/// texture at the first such cloud's place in the stack as full cells of step 1 (`GlyphTones.encodeGrid`).
/// `GlyphGather.metal` holds its shaders.
final class GlyphToneGather {
    private let points: MTLRenderPipelineState
    private let nearest: MTLDepthStencilState

    /// A view's gather to tone: one texel a tone cell of the grid drawn, r the winning point's tone, g its surface plus
    /// one, alpha 1 where a point won and 0 where none did; and the depth it was won by, never stored.
    struct Textures {
        let written: MTLTexture
        let depth: MTLTexture
    }

    /// `GlyphToneGatherDraw` in GlyphGather.metal.
    struct Draw {
        var gather: SIMD4<Float>
        var points: SIMD4<UInt32>
        var look: SIMD4<Float>
    }

    /// One showing cloud in tone to gather: its points from `first` in the buffer, seen through `view`; the first
    /// `drawn` of them are drawn (R24, `points`), and the last `front` of those are its front, raised by `lift`, the
    /// front's lift times its strength. `light` and `gloss` multiply the points' light and their surfaces' gloss.
    struct Cloud: Equatable {
        let view: GlyphCloudView
        let first: Int, drawn: Int, front: Int
        let lift: Double, light: Double, gloss: Double
    }

    /// What a gather to tone drew from (R7): the clouds gathered in order, the tone's surfaces' count and the bit of
    /// each that can be drawn, and of the frame what the gather's shader reads of it: the canvas's right edge and top
    /// (`span.x`, `span.w`), the tone grid's size and origin (`target`) and a tone cell's points across and down
    /// (`look.w`, `place.w`). The points and the surfaces' records stay as the scene was prepared, so two equal keys
    /// gather the same texture, and a view whose textures hold a key equal to its frame's need not gather again.
    struct Key: Equatable {
        let clouds: [Cloud]
        let count: Int, drawn: UInt64
        let canvas: SIMD2<Float>, target: SIMD4<Float>, cell: SIMD2<Float>

        init(_ clouds: [Cloud], frame: GlyphFreeFrame, count: Int, drawn: UInt64) {
            self.clouds = clouds
            self.count = count
            self.drawn = drawn
            canvas = SIMD2(frame.span.x, frame.span.w)
            target = frame.target
            cell = SIMD2(frame.look.w, frame.place.w)
        }
    }

    init(device: MTLDevice, library: MTLLibrary) throws {
        func function(_ name: String) throws -> MTLFunction {
            guard let made = library.makeFunction(name: name) else { throw SceneRendererError.missingFunction(name) }
            return made
        }
        let gather = MTLRenderPipelineDescriptor()
        gather.label = "glyph_tone_gather_fragment"
        gather.vertexFunction = try function("glyph_tone_gather_vertex")
        gather.fragmentFunction = try function("glyph_tone_gather_fragment")
        gather.colorAttachments[0].pixelFormat = .rgba8Unorm
        gather.depthAttachmentPixelFormat = .depth32Float
        points = try device.makeRenderPipelineState(descriptor: gather)

        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .less
        depth.isDepthWriteEnabled = true
        depth.label = "glyph tone gather nearest"
        guard let nearest = device.makeDepthStencilState(descriptor: depth) else {
            throw SceneRendererError.missingFunction("glyph tone gather depth state")
        }
        self.nearest = nearest
    }

    /// The gather to tone's textures for a tone grid of `columns` × `rows` tone cells.
    static func textures(columns: Int, rows: Int, device: MTLDevice) -> Textures {
        let width = max(columns, 1), height = max(rows, 1)
        func texture(_ format: MTLPixelFormat, _ label: String) -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: width, height: height, mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = format == .depth32Float ? .renderTarget : [.renderTarget, .shaderRead]
            guard let made = device.makeTexture(descriptor: descriptor) else {
                fatalError("GlyphToneGather: no \(width) × \(height) \(label) texture")
            }
            made.label = label
            return made
        }
        return Textures(
            written: texture(.rgba8Unorm, "glyph tone gather written"),
            depth: texture(.depth32Float, "glyph tone gather depth"))
    }

    /// The draw `cloud` is gathered by, and its front fed to the glow by (F3): `count` the tone's surfaces and `drawn` a
    /// bit for each that can be drawn, surface k at bit k of 64, its low word in `points.z` and its high one in
    /// `points.w`; every number bounded.
    static func draw(_ cloud: Cloud, count: Int, drawn: UInt64) -> Draw {
        func bounded(_ value: Double, _ range: ClosedRange<Double>) -> Float {
            Float(value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound)
        }
        let drawnPoints = UInt32(clamping: max(cloud.drawn, 0))
        let front = UInt32(clamping: min(max(cloud.front, 0), max(cloud.drawn, 0)))
        return Draw(
            gather: SIMD4(
                Float(min(max(count, 0), GlyphCaps.surfaces)), Float(GlyphGather.far), bounded(cloud.lift, 0...1), 0),
            points: SIMD4(
                drawnPoints, drawnPoints - front, UInt32(truncatingIfNeeded: drawn),
                UInt32(truncatingIfNeeded: drawn >> 32)),
            look: SIMD4(bounded(cloud.light, 0...4), bounded(cloud.gloss, 0...4), 0, 0))
    }

    /// Whole points from a count and a share, the share held to 0…1 (one that is not a number is 0).
    static func share(_ count: Int, _ share: Double) -> Int {
        let held = share.isNaN ? 0 : min(max(share, 0), 1)
        return Int((Double(max(count, 0)) * held).rounded())
    }

    /// The gather to tone into `textures`: cleared to no point and the farthest depth, then each of `clouds`' drawn
    /// points into its tone cell, the nearest winning. `frame` is the tone grid as `GlyphScene.toneFrame` holds it;
    /// `surfaces`, `count` and `drawn` are the tone's surfaces' records, how many there are and a bit for each that can
    /// be drawn: a point of any other surface is not gathered. With `timing` the pass is sampled under
    /// `LayerTimer.toneGather`, its own row (R13). Whether a pass was encoded.
    func encode(
        _ clouds: [Cloud], points buffer: MTLBuffer, frame: GlyphFreeFrame, surfaces: MTLBuffer, count: Int,
        drawn: UInt64, textures: Textures, timing: LayerTimer.Frame? = nil, into commands: MTLCommandBuffer
    ) -> Bool {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = textures.written
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = textures.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        timing?.sample(pass, layer: LayerTimer.toneGather)
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.label = "glyph tone gather"
        encoder.setRenderPipelineState(points)
        encoder.setDepthStencilState(nearest)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        var frame = frame
        encoder.setVertexBytes(&frame, length: MemoryLayout<GlyphFreeFrame>.stride, index: 1)
        encoder.setVertexBuffer(surfaces, offset: 0, index: 4)
        // A pass with no point to draw has no time to give (`LayerTimer`).
        if !clouds.contains(where: { $0.drawn > 0 }) { timing?.drewNothing(LayerTimer.toneGather) }
        for cloud in clouds where cloud.drawn > 0 {
            var view = cloud.view
            var draw = Self.draw(cloud, count: count, drawn: drawn)
            encoder.setVertexBytes(&view, length: MemoryLayout<GlyphCloudView>.stride, index: 2)
            encoder.setVertexBytes(&draw, length: MemoryLayout<Draw>.stride, index: 3)
            encoder.drawPrimitives(type: .point, vertexStart: cloud.first, vertexCount: cloud.drawn)
        }
        encoder.endEncoding()
        return true
    }
}
