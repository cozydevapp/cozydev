import Foundation
import Metal
import CozyCore

/// A theme's tone (R3–R6, R11), made only for a theme drawn in tone (`GlyphTraits.tone`): its pipelines, its
/// thresholds' textures and its surfaces' buffer, made once at `prepare`; each view's tone grid of three textures and
/// the plates of its tone stills and parts (`Textures`); the tone grid's pass (`encodeGrid`), which also lays the
/// clouds in tone `GlyphToneGather` gathered, and the toned image's draw in the target (`encodeImage`), which adds the
/// glow's light a surface takes; the glow's emit pass draws the tone grid a surface feeds it from through
/// `GlyphLight.Emitter.tone`. `GlyphTone.metal` holds its shaders. A theme without tone makes none of it.
final class GlyphTones {
    /// A plate, a point a tone cell; tone cells laid into the tone grid from a plate and as points, and a lift's the
    /// same two ways; the toned image.
    private let platePoints, layPlate, layPoints, liftPlate, liftPoints, image: MTLRenderPipelineState
    /// The clouds in tone gathered (R10), laid as full cells of step 1: made only for a theme with a cloud in tone.
    private let layGathered: MTLRenderPipelineState?
    /// The tone fields that write tone, laid as full cells of step 1: made only for a theme with one.
    private let layField: MTLRenderPipelineState?
    /// The tone fields that write tone in a surface the theme can draw, by stack index, with the byte their cells name
    /// it by; one in any other surface, or whose length or tones cannot be drawn, is not laid and does not show (R2).
    let fields: [Int: (field: GlyphTone, named: UInt32)]
    /// A tone field's uniforms, `GlyphFields.tonedUniforms` of them.
    private var fieldUniforms = [SIMD4<Float>](repeating: .zero, count: GlyphFields.tonedUniforms)
    /// The toned image that reads the glow's reaches: made only for a theme with a glow whose surfaces take it or whose
    /// glow has haze. A frame without a glow draws `image`, which reads none of it.
    private let litImage: MTLRenderPipelineState?
    /// The surfaces as `GlyphToneSurface` records, every number bounded (`record`), and the same words, which a frame
    /// whose tone layers' `emit` a number follows scales and hands the glow's emit pass as bytes of its own (F4).
    let surfaces: MTLBuffer
    let records: [UInt32]
    let surfaceCount: Int
    /// A bit for each of the surfaces whose ramp can be drawn, surface k at bit k of 64: a cell of any other is not
    /// laid.
    let drawnSurfaces: UInt64
    /// The thresholds as textures of their ranks: the blue one always (R6, `threshold₃`), Bayer's only for a theme
    /// whose surfaces name it.
    let blue: MTLTexture
    let bayer: MTLTexture?
    /// Whether the theme has tone layers a number moves, whose movers' offsets the toned image reads (R6, F12).
    let moved: Bool

    /// A density's tone layers: their records end to end in one buffer, and each one's frames, by stack index.
    struct Layers {
        struct Layer {
            /// A still, parts, a loop or a clip.
            let kind: GlyphLayer.Kind
            /// Its step in tone cells, 1, 2 or 4.
            let step: Int
            /// Whether its cells add their tone to what lies under them rather than lay a cell.
            let lift: Bool
            /// Each frame's records in the buffer, bounded to those the layer holds.
            let frames: [(first: Int, count: Int)]
            /// A bit for each surface its cells name, surface k at bit k of 64: those an `emit` follow on it scales
            /// (F4).
            var surfaces: UInt64 = 0
        }

        let records: MTLBuffer
        let layers: [Int: Layer]
    }

    /// A theme's tone layers at its own density: their records end to end and each one's frames, by stack index. A
    /// layer whose step is not one of `GlyphCaps.toneSteps` is left out and not drawn.
    static func laid(of theme: GlyphTheme) -> (records: Data, layers: [Int: Layers.Layer]) {
        var all = Data(), layers: [Int: Layers.Layer] = [:]
        for (i, entry) in theme.stack.enumerated() {
            guard case .layer(let layer) = entry, let tone = layer.tone, layer.cloud == nil, !layer.free,
                GlyphCaps.toneSteps.contains(tone.step)
            else { continue }
            let base = all.count / GlyphToneCell.recordBytes
            let held = layer.cells.count / GlyphToneCell.recordBytes
            let frames = layer.frames.map { frame -> (first: Int, count: Int) in
                let first = min(max(frame.first, 0), held)
                return (base + first, min(max(frame.cells, 0), held - first))
            }
            let records = layer.cells.prefix(held * GlyphToneCell.recordBytes)
            // Each cell's surface as the record names it, its sixth bit too.
            var named: UInt64 = 0
            for k in 0..<held { named |= 1 << UInt64(GlyphToneCell.at(k, in: records).surface) }
            layers[i] = Layers.Layer(
                kind: layer.kind, step: tone.step, lift: tone.lift, frames: frames, surfaces: named)
            all.append(records)
        }
        return (all, layers)
    }

    /// `laid` in a buffer of its own; a theme of no tone cells gets one record's worth that nothing reads.
    static func layers(_ laid: (records: Data, layers: [Int: Layers.Layer]), device: MTLDevice, label: String) throws
        -> Layers
    {
        Layers(records: try GlyphScene.buffer(laid.records, device: device, label: label), layers: laid.layers)
    }

    /// `light` is the theme's glow, made before its tone: its reaches are what the toned image reads.
    init(theme: GlyphTheme, traits: GlyphTraits, light: GlyphLight?, device: MTLDevice, library: MTLLibrary) throws {
        let held = theme.surfaces.prefix(GlyphCaps.surfaces)
        var records = [UInt32](), drawn: UInt64 = 0, takes = false
        for (k, surface) in held.enumerated() {
            let record = Self.record(surface, inks: theme.inks.count)
            if record[0] != 0 {
                drawn |= 1 << UInt64(k)
                if Float(bitPattern: record[6]) > 0 { takes = true }
            }
            records += record
        }
        drawnSurfaces = drawn
        var fields: [Int: (field: GlyphTone, named: UInt32)] = [:]
        for i in traits.tonedFields where theme.stack.indices.contains(i) {
            guard case .field(_, .tone(let field), _, _) = theme.stack[i], let toned = field.toned,
                (0..<held.count).contains(toned.surface), drawn >> UInt64(toned.surface) & 1 == 1,
                GlyphFields.lays(field)
            else { continue }
            // The surface plus one, of a step of 1.
            fields[i] = (field, UInt32(toned.surface + 1))
        }
        self.fields = fields
        if records.isEmpty { records = [UInt32](repeating: 0, count: Self.recordWords) }
        self.records = records
        guard
            let buffer = records.withUnsafeBytes({
                device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
            })
        else { throw SceneRendererError.noBuffer("glyph tone surfaces") }
        buffer.label = "glyph tone surfaces"
        surfaces = buffer
        surfaceCount = held.count

        blue = try Self.texture(.blue, device: device)
        bayer = traits.thresholds.contains(.bayer) ? try Self.texture(.bayer, device: device) : nil

        // Whether the toned image reads the movers (F12): only for a theme with tone layers a number moves.
        var moved = !traits.movedToneLayers.isEmpty
        self.moved = moved
        func function(_ name: String, near: Bool = false, wide: Bool = false) throws -> MTLFunction {
            let constants = MTLFunctionConstantValues()
            var near = near, wide = wide
            constants.setConstantValue(&near, type: .bool, index: 11)
            constants.setConstantValue(&wide, type: .bool, index: 12)
            constants.setConstantValue(&moved, type: .bool, index: 13)
            return try library.makeFunction(name: name, constantValues: constants)
        }
        let plate = MTLRenderPipelineDescriptor()
        plate.label = "glyph_tone_plate_fragment"
        plate.vertexFunction = try function("glyph_tone_point_vertex")
        plate.fragmentFunction = try function("glyph_tone_plate_fragment")
        plate.colorAttachments[0].pixelFormat = .rg32Uint
        platePoints = try device.makeRenderPipelineState(descriptor: plate)

        // Each attachment blended by the alpha the fragment gives it: 1 replaces, 0 leaves what lies there. A lift's
        // pipeline leaves `base` and `veil` alone and adds to `lift`'s r, its g and b replaced by the pass's blend
        // colour of (1, 0, 0) on what lies there.
        func lay(_ vertex: String, _ fragment: String, lift: Bool) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = fragment
            descriptor.vertexFunction = try function(vertex)
            descriptor.fragmentFunction = try function(fragment)
            for i in 0..<3 {
                let attachment = descriptor.colorAttachments[i]!
                attachment.pixelFormat = .rgba8Unorm
                if lift && i < 2 {
                    attachment.writeMask = []
                    continue
                }
                attachment.isBlendingEnabled = true
                if lift {
                    attachment.sourceRGBBlendFactor = .one
                    attachment.destinationRGBBlendFactor = .blendColor
                    attachment.sourceAlphaBlendFactor = .one
                    attachment.destinationAlphaBlendFactor = .zero
                } else {
                    attachment.sourceRGBBlendFactor = .sourceAlpha
                    attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
                    attachment.sourceAlphaBlendFactor = .one
                    attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                }
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        layPlate = try lay("glyph_full_vertex", "glyph_tone_plate_lay_fragment", lift: false)
        layPoints = try lay("glyph_tone_point_vertex", "glyph_tone_point_lay_fragment", lift: false)
        liftPlate = try lay("glyph_full_vertex", "glyph_tone_plate_lift_fragment", lift: true)
        liftPoints = try lay("glyph_tone_point_vertex", "glyph_tone_point_lift_fragment", lift: true)
        layGathered = traits.toneClouds.isEmpty
            ? nil : try lay("glyph_full_vertex", "glyph_tone_gathered_lay_fragment", lift: false)
        layField = fields.isEmpty ? nil : try lay("glyph_full_vertex", "glyph_tone_field_lay_fragment", lift: false)

        // Source-over, its alpha 0 where no tone cell lies, so the target shows there.
        func image(near: Bool, wide: Bool) throws -> MTLRenderPipelineState {
            let image = MTLRenderPipelineDescriptor()
            image.label = "glyph_tone_image_fragment"
            image.vertexFunction = try function("glyph_full_vertex")
            image.fragmentFunction = try function("glyph_tone_image_fragment", near: near, wide: wide)
            let target = image.colorAttachments[0]!
            target.pixelFormat = .bgra8Unorm
            target.isBlendingEnabled = true
            target.sourceRGBBlendFactor = .sourceAlpha
            target.destinationRGBBlendFactor = .oneMinusSourceAlpha
            target.sourceAlphaBlendFactor = .one
            target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try device.makeRenderPipelineState(descriptor: image)
        }
        self.image = try image(near: false, wide: false)
        if let light, takes || light.glow.haze > 0 {
            litImage = try image(near: light.glow.near != nil, wide: light.glow.wide != nil)
        } else {
            litImage = nil
        }
    }

    /// A threshold's ranks as an r16Uint texture of its side.
    private static func texture(_ kind: GlyphSurface.Threshold, device: MTLDevice) throws -> MTLTexture {
        let (side, ranks) = GlyphThreshold.ranks(kind)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r16Uint, width: side, height: side, mipmapped: false)
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw SceneRendererError.noBuffer("glyph threshold \(kind.rawValue)")
        }
        texture.label = "glyph threshold \(kind.rawValue)"
        ranks.withUnsafeBytes {
            texture.replace(
                region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: $0.baseAddress!,
                bytesPerRow: side * 2)
        }
        return texture
    }

    // MARK: The surfaces

    /// The words of one `GlyphToneSurface`.
    static let recordWords = 28

    /// `GlyphToneSurface` in GlyphShared.h: how many inks its ramp has, 0 for a ramp whose count is outside
    /// `GlyphCaps.toneRamp` or which names an ink the theme lacks, so its cells are not drawn; its threshold; the reach
    /// it emits to, none for a strength that is not finite or not over 0; whether it has a `lit` ramp, which it has
    /// only when that is as long as its ramp and names only the theme's inks; its dither held to `GlyphCaps.toneDither`,
    /// 1 when it is not a number; its grain the nearest of `GlyphCaps.toneGrains`, 1 when it is not a number; its
    /// `takes` held to `GlyphCaps.toneTakes`, 0 when it is not finite; its emit strength held to
    /// `GlyphCaps.emitStrength`; its ramp's inks and its `lit` ramp's; and its gloss, its strength held to
    /// `GlyphCaps.glossStrength` and its tightness to `GlyphCaps.glossTightness`, a strength of 0 for none.
    static func record(_ surface: GlyphSurface, inks: Int) -> [UInt32] {
        var out = [UInt32](repeating: 0, count: recordWords)
        let inks = min(inks, GlyphCaps.inks)
        let ramp = surface.ramp
        let drawn = GlyphCaps.toneRamp.contains(ramp.count) && ramp.allSatisfy { $0 >= 0 && $0 < inks }
        out[0] = drawn ? UInt32(ramp.count) : 0
        out[1] = surface.threshold == .blue ? 1 : 0
        func bounded(_ value: Double, _ range: ClosedRange<Double>) -> Double {
            value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
        }
        let strength = surface.emits.map { bounded($0.strength, GlyphCaps.emitStrength) } ?? 0
        if let emits = surface.emits, strength > 0 { out[2] = emits.reach == .wide ? 2 : 1 }
        let lit = surface.lit.flatMap { lit in
            drawn && lit.count == ramp.count && lit.allSatisfy { $0 >= 0 && $0 < inks } ? lit : nil
        }
        out[3] = lit == nil ? 0 : 1
        let range = GlyphCaps.toneDither
        let dither = surface.dither.isNaN ? range.upperBound : min(max(surface.dither, range.lowerBound), range.upperBound)
        out[4] = Float(dither).bitPattern
        out[5] = Float(grain(surface.grain)).bitPattern
        out[6] = Float(bounded(surface.takes, GlyphCaps.toneTakes)).bitPattern
        out[7] = Float(strength).bitPattern
        if drawn { for (k, ink) in ramp.enumerated() { out[8 + k] = UInt32(ink) } }
        if let lit { for (k, ink) in lit.enumerated() { out[16 + k] = UInt32(ink) } }
        out[24] = Float(surface.gloss.map { bounded($0.strength, GlyphCaps.glossStrength) } ?? 0).bitPattern
        out[25] = Float(bounded(surface.gloss?.tightness ?? .nan, GlyphCaps.glossTightness)).bitPattern
        return out
    }

    /// A grain held to the nearest of `GlyphCaps.toneGrains`; one that is not a number is 1.
    static func grain(_ grain: Double) -> Double {
        guard !grain.isNaN else { return 1 }
        return GlyphCaps.toneGrains.min { abs($0 - grain) < abs($1 - grain) } ?? 1
    }

    // MARK: A view's textures

    /// A view's tone grid at one size and fit, made with its cell textures: `base`, `veil` and `lift`, one texel a
    /// tone cell of the grid drawn (R3), and by stack index a plate for each frame of a tone still or parts layer.
    final class Textures {
        let base, veil, lift: MTLTexture
        let plates: [Int: [MTLTexture]]
        /// Whether the plates hold their stills yet: drawn in the first frame at this size.
        var platesDrawn = false

        init(base: MTLTexture, veil: MTLTexture, lift: MTLTexture, plates: [Int: [MTLTexture]]) {
            self.base = base
            self.veil = veil
            self.lift = lift
            self.plates = plates
        }
    }

    /// The tone grid of a grid of `columns` × `rows` cells, `tone` tone cells a cell's side, and a plate for each frame
    /// of a tone still or parts layer of `layers`; a loop's and a clip's frames are laid as points and have none. A plate
    /// is the canvas's size, `canvas` cells in the grid's density times `tone`, whatever the window's, so the reader's
    /// cap on the plates (`GlyphCaps.tonePlates`) measures what is made; plates past that cap at `density`, as a theme
    /// made by hand may ask for, and a plate that cannot be made leave their layer out, which is then not drawn.
    static func textures(
        columns: Int, rows: Int, tone: Int, canvas: (columns: Int, rows: Int), density: Double, layers: Layers?,
        theme: GlyphTheme, device: MTLDevice
    ) -> Textures {
        func make(_ format: MTLPixelFormat, _ width: Int, _ height: Int, _ label: String) -> MTLTexture? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: width, height: height, mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = [.renderTarget, .shaderRead]
            let made = device.makeTexture(descriptor: descriptor)
            made?.label = label
            return made
        }
        // At most a texture's side, which a view far past a screen canvas could ask more than.
        let width = min(max(columns * tone, 1), 16_384), height = min(max(rows * tone, 1), 16_384)
        func texture(_ format: MTLPixelFormat, _ label: String) -> MTLTexture {
            guard let made = make(format, width, height, label) else {
                fatalError("GlyphTones: no \(width) × \(height) \(label) texture")
            }
            return made
        }
        let plateWidth = min(max(canvas.columns * tone, 1), 16_384), plateHeight = min(max(canvas.rows * tone, 1), 16_384)
        let plateBytes = 8 * plateWidth * plateHeight
        // The plates' room grows with a screen canvas's area, as the reader's cap does (R12).
        var room = GlyphCaps.tonePlateBytes(at: density, area: GlyphCaps.area(of: theme.canvas))
        var plates: [Int: [MTLTexture]] = [:]
        for (entry, layer) in (layers?.layers ?? [:]).sorted(by: { $0.key < $1.key }) where !layer.frames.isEmpty {
            guard case .layer(let shown) = theme.stack[entry] else { continue }
            let count: Int
            switch layer.kind {
            case .still: count = 1
            case .parts: count = layer.frames.count
            case .loop, .clip: continue
            }
            guard count <= room / plateBytes else { continue }
            let made = (0..<count).compactMap {
                make(.rg32Uint, plateWidth, plateHeight, "glyph tone plate \(shown.name)\(count > 1 ? " \($0)" : "")")
            }
            guard made.count == count else { continue }
            room -= count * plateBytes
            plates[entry] = made
        }
        return Textures(
            base: texture(.rgba8Unorm, "glyph tone base"), veil: texture(.rgba8Unorm, "glyph tone veil"),
            lift: texture(.rgba8Unorm, "glyph tone lift"), plates: plates)
    }

    // MARK: The tone grid's pass

    /// `GlyphTonePlace` in GlyphTone.metal.
    private struct Place {
        var canvas: SIMD4<Int32>
        var grid: SIMD4<Float>
        var layer: SIMD4<UInt32>
    }

    /// `GlyphToneLay` in GlyphTone.metal.
    private struct Lay {
        var layer: SIMD4<UInt32>
        var canvas: SIMD4<Int32>
        var follow: SIMD4<Float>
        var more: SIMD4<UInt32>
    }

    /// How a tone layer is laid this frame by the numbers it follows (R24): its cells' coverage and a lift's tone
    /// times `cover` and `lift`, its place moved by `move` tone cells, and its mover, 0 for a layer no number moves.
    struct Follow: Equatable {
        var cover = 1.0
        var lift = 1.0
        var move = SIMD2<Int32>.zero
        var mover: UInt32 = 0
    }

    /// A step's code in a texel's g, which is `code × 65 + surface + 1` (R9): 0, 1 and 2 for a step of 1, 2 and 4.
    static func stepCode(_ step: Int) -> UInt32 { step >= 4 ? 2 : step >= 2 ? 1 : 0 }

    /// What the tone grid's pass encoded: its render passes, the plates' among them; whether the grid was laid, which
    /// it is only in a frame where a tone entry shows; the stack index of the first tone entry that shows, whose place
    /// the toned image takes (R8), nil where none does; and the tone cells drawn as points.
    struct Encoded {
        var passes = 0
        var laid = false
        var first: Int?
        var cells = 0
    }

    /// The plates of the tone stills and parts in the view's first frame at its size, then, in a frame where a tone
    /// entry of `draws` shows, the tone grid's pass: cleared to no cell, then each showing tone layer laid in stack
    /// order, a still and a part from its plate and a loop's and a clip's frame as points, each by its coverage or as a
    /// lift (R3), a tone field that writes tone by one draw over the whole grid as full cells of step 1, and
    /// `gathered`, the clouds in tone gathered this frame, at the stack place of the first of them that shows, as full
    /// cells of step 1 (R10). `grid` is the frame's grid and `tone` the canvas's tone cells a cell's
    /// side. With `timing` the tone grid's pass, not the plates', is sampled under `LayerTimer.tone` (R13).
    func encodeGrid(
        _ draws: [GlyphDraw], layers: Layers, textures: Textures, grid: GlyphGrid, tone: Int,
        gathered: (first: Int, texture: MTLTexture)? = nil, follows: [Int: Follow] = [:],
        timing: LayerTimer.Frame? = nil, into buffer: MTLCommandBuffer
    ) -> Encoded {
        var encoded = Encoded()
        var place = Place(
            canvas: SIMD4(Int32(clamping: grid.canvasColumn * tone), Int32(clamping: grid.canvasRow * tone), 0, 0),
            grid: SIMD4(Float(textures.base.width), Float(textures.base.height), 0, 0), layer: .zero)
        if !textures.platesDrawn {
            textures.platesDrawn = true
            for (entry, plates) in textures.plates.sorted(by: { $0.key < $1.key }) {
                guard let layer = layers.layers[entry] else { continue }
                // A plate is the canvas's: its cells are laid from its own top-left.
                var onPlate = place
                onPlate.canvas = .zero
                for (plate, frame) in zip(plates, layer.frames) {
                    onPlate.grid = SIMD4(Float(plate.width), Float(plate.height), 0, 0)
                    let pass = MTLRenderPassDescriptor()
                    pass.colorAttachments[0].texture = plate
                    pass.colorAttachments[0].loadAction = .clear
                    pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
                    pass.colorAttachments[0].storeAction = .store
                    guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { continue }
                    encoded.passes += 1
                    encoder.label = "glyph tone plate"
                    if frame.count > 0 {
                        onPlate.layer = SIMD4(UInt32(layer.step), 0, 0, 0)
                        encoder.setRenderPipelineState(platePoints)
                        encoder.setVertexBuffer(layers.records, offset: 0, index: 0)
                        encoder.setVertexBytes(&onPlate, length: MemoryLayout<Place>.stride, index: 1)
                        encoder.drawPrimitives(type: .point, vertexStart: frame.first, vertexCount: frame.count)
                        encoded.cells += frame.count
                    }
                    encoder.endEncoding()
                }
            }
        }
        let showing = draws.filter {
            layers.layers[$0.entry] != nil || $0.entry == gathered?.first || fields[$0.entry] != nil
        }
        guard !showing.isEmpty else { return encoded }
        let pass = MTLRenderPassDescriptor()
        for (i, texture) in [textures.base, textures.veil, textures.lift].enumerated() {
            pass.colorAttachments[i].texture = texture
            pass.colorAttachments[i].loadAction = .clear
            pass.colorAttachments[i].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[i].storeAction = .store
        }
        timing?.sample(pass, layer: LayerTimer.tone)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return encoded }
        encoded.passes += 1
        encoded.laid = true
        encoded.first = showing.map(\.entry).min()
        encoder.label = "glyph tone grid"
        // A lift adds its r to what lies there and replaces its g and b.
        encoder.setBlendColor(red: 1, green: 0, blue: 0, alpha: 0)
        encoder.setVertexBuffer(layers.records, offset: 0, index: 0)
        // Whether the pass drew anything beyond its clears: one that lays nothing has no time to give (`LayerTimer`).
        var drew = false
        for draw in showing {
            if let gathered, draw.entry == gathered.first, let layGathered {
                encoder.setRenderPipelineState(layGathered)
                encoder.setFragmentTexture(gathered.texture, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                drew = true
                continue
            }
            if let (field, named) = fields[draw.entry], let layField {
                GlyphFields.toned(field, surface: named, grid: grid, tone: tone, into: &fieldUniforms)
                encoder.setRenderPipelineState(layField)
                fieldUniforms.withUnsafeBytes {
                    encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0)
                }
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                drew = true
                continue
            }
            guard let layer = layers.layers[draw.entry] else { continue }
            // Each number held again before it reaches the shader; a layer of step over 1 is never moved (R4).
            let follow = follows[draw.entry] ?? Follow()
            func held(_ value: Double) -> Float { Float(value.isFinite ? min(max(value, 0), 1) : 0) }
            let move = layer.step == 1 ? follow.move : .zero
            let mover = layer.step == 1 && !layer.lift ? min(follow.mover, UInt32(GlyphCaps.movedToneLayers)) : 0
            var lay = Lay(
                layer: SIMD4(
                    Self.stepCode(layer.step), UInt32(surfaceCount), UInt32(truncatingIfNeeded: drawnSurfaces), mover),
                canvas: SIMD4(place.canvas.x, place.canvas.y, move.x, move.y),
                follow: SIMD4(held(follow.cover), held(follow.lift), 0, 0),
                more: SIMD4(UInt32(truncatingIfNeeded: drawnSurfaces >> 32), 0, 0, 0))
            encoder.setFragmentBytes(&lay, length: MemoryLayout<Lay>.stride, index: 0)
            if let plates = textures.plates[draw.entry] {
                encoder.setRenderPipelineState(layer.lift ? liftPlate : layPlate)
                // A still's one plate, or the parts that show.
                let shown = layer.kind == .parts ? draw.frames.clamped(to: plates.indices) : plates.indices
                for index in shown {
                    encoder.setFragmentTexture(plates[index], index: 0)
                    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                    drew = true
                }
                continue
            }
            guard layer.kind == .loop || layer.kind == .clip else { continue }
            encoder.setRenderPipelineState(layer.lift ? liftPoints : layPoints)
            place.layer = SIMD4(UInt32(layer.step), 0, 0, 0)
            place.canvas.z = move.x
            place.canvas.w = move.y
            encoder.setVertexBytes(&place, length: MemoryLayout<Place>.stride, index: 1)
            for index in draw.frames where layer.frames.indices.contains(index) {
                let frame = layer.frames[index]
                guard frame.count > 0 else { continue }
                encoder.drawPrimitives(type: .point, vertexStart: frame.first, vertexCount: frame.count)
                encoded.cells += frame.count
                drew = true
            }
        }
        if !drew { timing?.drewNothing(LayerTimer.tone) }
        encoder.endEncoding()
        return encoded
    }

    // MARK: The toned image

    /// `GlyphToneImage` in GlyphTone.metal.
    private struct Image {
        var place: SIMD4<Float>
        var span: SIMD4<Float>
        var origin: SIMD4<Int32>
        var count: SIMD4<UInt32>
        var glow: SIMD4<Float>
    }

    /// The toned image's draw into the marks' pass, under its scissor: one full-target draw that reads the tone grid
    /// (each attachment soft by its step, R4), the surfaces and the thresholds and lays each pixel's ink where a tone
    /// cell lies, toward the text only where the fade's weight is over the pixel's threshold. `glow` is the frame's
    /// glow, its numbers and its textures, in a frame where it ran: its light is then added to the tone a surface takes
    /// and its haze laid over the pixel (R5). The marks' pipeline is left set to this one.
    func encodeImage(
        textures: Textures, grid: GlyphGrid, tone: Int, inks: MTLTexture,
        glow: (glow: GlyphGlow, textures: GlyphLight.Textures)? = nil, movers: [SIMD2<Int32>] = [],
        into encoder: MTLRenderCommandEncoder
    ) {
        let fit = grid.fit
        // Target pixels a theme point; the grid's edges and the canvas's lie on whole pixels.
        let scale = fit.pixelsPerPoint * fit.scale
        let cell = fit.cellPixels
        let left = (grid.left * scale).rounded(), top = (grid.top * scale).rounded()
        let tone = Double(max(tone, 1))
        var image = Image(
            place: SIMD4(Float(left), Float(top), Float(Double(cell.width) / tone), Float(Double(cell.height) / tone)),
            span: SIMD4(Float(scale), Float(grid.sceneLeft - grid.fade), Float(grid.fade), 0),
            origin: SIMD4(
                Int32(clamping: Int(left) + grid.canvasColumn * cell.width),
                Int32(clamping: Int(top) + grid.canvasRow * cell.height),
                Int32(clamping: grid.canvasColumn * Int(tone)), Int32(clamping: grid.canvasRow * Int(tone))),
            count: SIMD4(UInt32(surfaceCount), UInt32(tone), 0, 0),
            glow: SIMD4(
                Float(glow?.glow.near?.gain ?? 0), Float(glow?.glow.wide?.gain ?? 0), Float(glow?.glow.haze ?? 0), 0))
        if let litImage, let glow {
            encoder.setRenderPipelineState(litImage)
            if let near = glow.textures.near { encoder.setFragmentTexture(near.emit, index: 6) }
            if let wide = glow.textures.wide { encoder.setFragmentTexture(wide.blurred, index: 7) }
        } else {
            encoder.setRenderPipelineState(self.image)
        }
        encoder.setFragmentBytes(&image, length: MemoryLayout<Image>.stride, index: 0)
        encoder.setFragmentBuffer(surfaces, offset: 0, index: 1)
        encoder.setFragmentTexture(textures.base, index: 0)
        encoder.setFragmentTexture(inks, index: 1)
        encoder.setFragmentTexture(bayer ?? blue, index: 2)
        encoder.setFragmentTexture(blue, index: 3)
        encoder.setFragmentTexture(textures.veil, index: 4)
        encoder.setFragmentTexture(textures.lift, index: 5)
        if moved {
            // The movers' offsets in target pixels, mover k at k (`GlyphToneMovers`); mover 0 is no move.
            var offsets = [SIMD2<Int32>](repeating: .zero, count: 16)
            for (k, offset) in movers.prefix(GlyphCaps.movedToneLayers).enumerated() { offsets[k + 1] = offset }
            offsets.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 2) }
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    /// The movers' offsets in target pixels (R6), by mover from 1: a mover's move in tone cells times a tone cell's
    /// pixels, the cell's pixels a `tone`th of a cell's as the image places a tone cell: the first pixel whose centre the
    /// image counts in the moved tone cell, so the move matches the grid's lattice either way, also where a tone cell is
    /// not whole pixels (which R12 keeps from a toned theme's fit).
    static func movers(_ moves: [SIMD2<Int32>], grid: GlyphGrid, tone: Int) -> [SIMD2<Int32>] {
        let cell = grid.fit.cellPixels, tone = Double(max(tone, 1))
        func pixels(_ move: Int32, _ side: Int) -> Int32 {
            let value = (Double(move) * Double(side) / tone - 0.5).rounded(.up)
            return value.isFinite ? Int32(min(max(value, -1e6), 1e6)) : 0
        }
        return moves.map { SIMD2(pixels($0.x, cell.width), pixels($0.y, cell.height)) }
    }
}
