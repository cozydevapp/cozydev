import Foundation
import Metal
import CozyCore

/// A theme's clouds in characters gathered into the cells (R8), made only for a theme with one (`GlyphTraits.charClouds`)
/// that holds a point: each showing such cloud's points drawn into the cell their centre lies in, the nearest winning,
/// and then, in the cells' pass at the place of the first that shows, each cell a point landed in given the character
/// that point's light has on the ramp. `GlyphGather.metal` holds its three shaders.
final class GlyphGather {
    /// The gather pass's points, depth-tested, and the cells' pass's full-grid draw.
    private let points: MTLRenderPipelineState
    private let nearest: MTLDepthStencilState
    private let cells: MTLRenderPipelineState

    /// A view's gather textures, made with its cell textures: one texel a cell of the grid drawn.
    struct Textures {
        /// A cell's nearest point: its ink's colour, and its light times the gain as alpha; 0 alpha where none landed.
        let colour: MTLTexture
        let depth: MTLTexture
    }

    /// `GlyphGatherDraw` in GlyphGather.metal.
    struct Draw {
        var gather: SIMD4<Float>
    }

    /// The reach a point's depth is counted over: no point of a cloud can stand farther along its view. With r
    /// `GlyphCaps.cloudReach` (512), a point is within r of the origin on each axis (32 768 steps of the largest
    /// unit) and a turn about a pivot as far out swings it to within r + 2√2 r across, under 2 820 from the origin;
    /// `look` is within r√3 and the eye within 2 r√3 of it, a sway or a levelling keeping that distance and a drift
    /// adding a tenth of it, under 2 840 from the origin. So no point is 5 700 from the eye, and 16 r is room enough.
    static let far = 16 * GlyphCaps.cloudReach

    init(device: MTLDevice, library: MTLLibrary) throws {
        func function(_ name: String) throws -> MTLFunction {
            guard let made = library.makeFunction(name: name) else { throw SceneRendererError.missingFunction(name) }
            return made
        }
        let gather = MTLRenderPipelineDescriptor()
        gather.label = "glyph_gather_fragment"
        gather.vertexFunction = try function("glyph_gather_vertex")
        gather.fragmentFunction = try function("glyph_gather_fragment")
        gather.colorAttachments[0].pixelFormat = .rgba8Unorm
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

        // As a tone's cells: the ink and the mark replaced, the ground masked off.
        let laid = MTLRenderPipelineDescriptor()
        laid.label = "glyph_gather_cells_fragment"
        laid.vertexFunction = try function("glyph_full_vertex")
        laid.fragmentFunction = try function("glyph_gather_cells_fragment")
        for i in 0..<3 { laid.colorAttachments[i].pixelFormat = .rgba8Unorm }
        laid.colorAttachments[1].writeMask = []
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
        return Textures(colour: texture(.rgba8Unorm, "glyph gather"), depth: texture(.depth32Float, "glyph gather depth"))
    }

    /// One showing cloud in characters to gather: its points from `first`, `count` of them, seen through `view`.
    struct Cloud {
        let view: GlyphCloudView
        let first: Int, count: Int
        let gain: Double
    }

    /// The gather pass into `textures`: cleared to no point and the farthest depth, then each of `clouds`' points into
    /// its cell, the nearest winning. `frame` is the grid as the glow's emit pass holds it; the inks at vertex texture
    /// 0. Whether a pass was encoded.
    func encode(
        _ clouds: [Cloud], points buffer: MTLBuffer, frame: GlyphFreeFrame, inks: MTLTexture, textures: Textures,
        into commands: MTLCommandBuffer
    ) -> Bool {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = textures.colour
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = textures.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.label = "glyph gather"
        encoder.setRenderPipelineState(points)
        encoder.setDepthStencilState(nearest)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        var frame = frame
        encoder.setVertexBytes(&frame, length: MemoryLayout<GlyphFreeFrame>.stride, index: 1)
        encoder.setVertexTexture(inks, index: 0)
        for cloud in clouds where cloud.count > 0 {
            var view = cloud.view
            var draw = Draw(gather: SIMD4(Float(Self.gain(cloud.gain)), Float(Self.far), 0, 0))
            encoder.setVertexBytes(&view, length: MemoryLayout<GlyphCloudView>.stride, index: 2)
            encoder.setVertexBytes(&draw, length: MemoryLayout<Draw>.stride, index: 3)
            encoder.drawPrimitives(type: .point, vertexStart: cloud.first, vertexCount: cloud.count)
        }
        encoder.endEncoding()
        return true
    }

    /// The cells' pass's draw of the gathered cells in `material`'s characters: the encoder's pipeline is set here,
    /// and the gather's colour bound at fragment texture 1, where a still's plate is bound again before its own draw.
    func encodeCells(_ material: GlyphMaterial, textures: Textures, into encoder: MTLRenderCommandEncoder) {
        var bytes = Self.ramp(material)
        encoder.setRenderPipelineState(cells)
        bytes.withUnsafeMutableBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        encoder.setFragmentTexture(textures.colour, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    /// A material's gain held to `GlyphCaps.cloudCharGain`; one that is not a number is its least.
    static func gain(_ gain: Double) -> Double {
        let range = GlyphCaps.cloudCharGain
        return gain.isNaN ? range.lowerBound : min(max(gain, range.lowerBound), range.upperBound)
    }

    /// `GlyphGatherRamp` in GlyphGather.metal: the material's first `GlyphCaps.chars` characters, each held to the
    /// characters a theme can have (one past its own is drawn as no character), its count, and `dim` held to 0…1.
    static func ramp(_ material: GlyphMaterial) -> [UInt32] {
        let among = material.among.prefix(GlyphCaps.chars)
        let dim = material.dim.isNaN ? 0 : min(max(material.dim, 0), 1)
        var out = [UInt32](repeating: 0, count: 4 + GlyphCaps.chars)
        out[0] = UInt32(among.count)
        out[1] = Float(dim).bitPattern
        for (i, index) in among.enumerated() { out[4 + i] = UInt32(min(max(index, 0), GlyphCaps.chars - 1)) }
        return out
    }
}
