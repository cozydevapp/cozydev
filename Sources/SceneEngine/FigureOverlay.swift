import Foundation
import Metal
import QuartzCore
import CozyCore
import os

/// The room an overlay leaves around its figure's box, in scene pixels, and where a new one puts the figure.
public struct FigurePadding: Equatable, Sendable {
    public var x: Int
    /// The room over the box, and under it unless `below` says otherwise.
    public var y: Int
    /// The room under the box.
    public var below: Int
    /// A new box after the figure left the old one is laid out ahead of it: on each side it left by, the figure
    /// stands `x / 2` (or `y / 2`) inside the edge it came in by, so 1.5 times the margin lies ahead of it. For a
    /// figure that travels far in one direction; a figure that turns back keeps the box centred on it.
    public var leads: Bool

    public init(x: Int, y: Int, below: Int? = nil, leads: Bool = false) {
        self.x = x
        self.y = y
        self.below = below ?? y
        self.leads = leads
    }

    /// The man's: wide, since he walks sideways and every point he walks inside it costs nothing on the main
    /// thread, and low, since his feet seldom change row: over his box what a frame reaches up (8 pt, a raised arm or
    /// his cap thrown), and under it what his skis reach (`ManSprites.reachBelow`). With his 23 × 22 pt box that is
    /// 151 × 39 pt: about 5 900 pixels in the drawable at 1 pixel a point, and 23 600 device pixels for the window
    /// server to composite on a Retina screen; a strip the view's width at his height would be about 154 000 at 2400
    /// device pixels wide, composited every frame.
    public static let man = FigurePadding(
        x: 64, y: ManSprites.maxSprite.height - ManSprites.pointSize.height, below: ManSprites.reachBelow)
    /// The klump's: it rises out of his cap and sinks back into it, 16 pt, and what it can do besides (a hop onto
    /// his cap from beside him and back, 22 pt up or down with a 6 pt arc on top) fits too: a margin of 64 pt across
    /// and 32 pt up and down keeps the glide and every such hop inside the overlay. With its 15 × 19 pt
    /// box that is 143 × 83 pt: about 11 900 pixels in the drawable.
    public static let klump = FigurePadding(x: 64, y: 32)
}

/// A figure as its overlay draws it: his box in scene pixels, on a way the way's extent, which alone places the
/// overlay; the sprite of palette indices, drawn a pixel a scene pixel over `spriteRect`, which is his own box or,
/// for a pose that reaches out of it, larger; the palette as 0xRRGGBBAA (straight alpha), index 0 transparent; the room its overlay leaves around
/// the box; and, on a way, the clip he is seen through.
public struct FigureDraw: Equatable, Sendable {
    public var box: SceneBox
    /// Where the sprite is drawn, in scene pixels: its size, and its top left turned the way he faces.
    public var spriteRect: SceneBox
    public var sprite: IndexedSprite
    public var paletteRGBA: [UInt32]
    public var mirrored: Bool
    public var padding: FigurePadding
    /// The rectangle of scene pixels the figure is seen through, half-open; nil draws all of it. Only the sprite's
    /// pixels inside it are drawn, in the overlay and in the shots alike.
    public var clip: SceneBox?

    /// A figure whose sprite is drawn over `spriteRect`, or over its box when none is given, through `clip` when
    /// one is given.
    public init(
        box: SceneBox, sprite: IndexedSprite, paletteRGBA: [UInt32], mirrored: Bool, padding: FigurePadding = .man,
        spriteRect: SceneBox? = nil, clip: SceneBox? = nil
    ) {
        self.box = box
        self.spriteRect = spriteRect ?? box
        self.sprite = sprite
        self.paletteRGBA = paletteRGBA
        self.mirrored = mirrored
        self.padding = padding
        self.clip = clip
    }

    /// Where a sprite of this size is drawn whose top left is `origin` from the box's top left as the sheet has it,
    /// facing right: facing left it is mirrored about the box's middle, so what reaches out on one side of the
    /// sheet reaches out on the other.
    public static func spriteRect(
        box: SceneBox, origin: (x: Int, y: Int), width: Int, height: Int, mirrored: Bool
    ) -> SceneBox {
        let x = mirrored ? box.x + box.width - origin.x - width : box.x + origin.x
        return SceneBox(x: x, y: box.y + origin.y, width: width, height: height)
    }
}

/// Which figures' overlays a frame draws again: each keeps its pixels until its own draw, its placement or a layer
/// above it changes.
public enum FigureRedraw {
    /// The indices of `draws` whose overlay is drawn this frame, in order. `draws` and `placements` are this
    /// frame's, `drawn` and `placed` what each overlay last showed, index by index (shorter when there were fewer
    /// figures). A figure is drawn when it has a placement (some of it is in view) and `all` is set (the overlays
    /// are stale or the man's layer was redrawn), it is new, its draw or its placement differs from what its overlay
    /// shows, or `hit` says a changed layer above the man meets its box now or met the box it was drawn with.
    public static func indices(
        draws: [FigureDraw], drawn: [FigureDraw], placements: [FigureOverlay.Placement?],
        placed: [FigureOverlay.Placement?], all: Bool, hit: (Int) -> Bool
    ) -> [Int] {
        draws.indices.filter { i in
            guard i < placements.count, let placement = placements[i] else { return false }
            return all || i >= drawn.count || draws[i] != drawn[i] || i >= placed.count || placed[i] != placement
                || hit(i)
        }
    }
}

/// Matches `FigurePlace` in Figure.metal.
struct FigurePlace {
    /// The target's top left pixel in the view's own pixels, at the backing scale.
    var offset: SIMD2<Int32>
    /// The sprite's top left in the view's pixels.
    var origin: SIMD2<Int32>
    var size: SIMD2<UInt32>
    /// The view's pixels one scene pixel, and so one of the sprite's pixels, covers on each side: the backing scale.
    var backing: UInt32
    var mirrored: UInt32
    var colors: UInt32
    var aboveCount: UInt32
    /// Bit i is set when layer i above the figure is on the coarse grid, two scene pixels a texel.
    var coarse: UInt32
}

/// One figure's own small `CAMetalLayer`, over the scene's layer and the size of the part of his box that is
/// inside the view, a pixel a point like the scene: the figure is drawn from its sheets, a pixel a point, on every
/// screen and a Retina screen shows each pixel as 2 × 2 (Checkpoint A). Its pixels are the
/// sprite's, with the scene's layers above the man's layer blended over them, so the railing and the rain still pass in front of him; everywhere else it is transparent and the scene shows.
///
/// The layer never coarsens with the guard: only the layers above him that it reads from may be coarse.
public final class FigureOverlay {
    /// Metal reads at most this many layers above the figure; Lighthouse has three.
    static let maxAbove = 16
    /// What `setFragmentBytes` takes at most, which the sprite's indices are sent with.
    static let maxSpriteBytes = 4096
    /// Whether an over-cap sprite was logged yet; the tool's threads draw at once, so it is read and set under a lock.
    private static let warnedOverCap = OSAllocatedUnfairLock(initialState: false)

    public let layer = CAMetalLayer()
    private let pipeline: MTLRenderPipelineState

    /// Where an overlay stands: a box around the figure with a margin on each side (its `padding`), kept while the
    /// figure stays inside it, so a step moves only the sprite inside the overlay and never the overlay; the part of
    /// that box inside the view's scene grid, which the layer covers; and the backing scale. A new placement, which
    /// moves or sizes the layer, comes only when he leaves the box, jumps, or the view or its scale changes.
    public struct Placement: Equatable {
        /// The box around the figure, in scene pixels, before the view clips it.
        public var padded: SceneBox
        /// The part of `padded` inside the view: the layer's frame.
        public var visible: SceneBox
        public var scale: Int
        /// The view's scene grid that `visible` was clipped to.
        var gridWidth: Int
        var gridHeight: Int

        /// The drawable's size in the view's pixels.
        var drawableSize: CGSize { CGSize(width: visible.width * scale, height: visible.height * scale) }
    }

    /// Where the overlay stands since the last `place`, or nil when it is hidden.
    public private(set) var placement: Placement?

    /// The layer presents with the scene's command buffer (`buffer.present`) in a frame that leaves its placement
    /// as it was, and with the Core Animation transaction that moves it in one that does not
    /// (`presentsWithTransaction`), which the caller sets before presenting: then the buffer is committed and waited
    /// on until it is scheduled, and `present()` called in the transaction that calls `place`.
    public init(renderer: SceneRenderer) throws {
        pipeline = try Self.pipeline(renderer)
        layer.device = renderer.device
        layer.pixelFormat = .bgra8Unorm
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.isOpaque = false
        layer.framebufferOnly = true
        layer.magnificationFilter = .nearest
        layer.isHidden = true
    }

    /// The figure's pipeline: premultiplied source-over, as the compositor's.
    public static func pipeline(_ renderer: SceneRenderer) throws -> MTLRenderPipelineState {
        try renderer.pipeline(vertex: "scene_full_target_vertex", fragment: "scene_figure_fragment", blended: true)
    }

    /// Whether the last `place` gave a figure inside the view.
    public var isPlaced: Bool { placement != nil }

    /// Where a draw's overlay stands in a view of `viewSize` points: `current` while the draw's box and sprite are
    /// inside its padded box, at the same scale and in the same grid, else a new box with the draw's padding around its box
    /// (laid out ahead of it when the padding `leads` and it left `current`); nil when there is no draw or none of
    /// its box is inside the view.
    public static func placement(
        for draw: FigureDraw?, keeping current: Placement?, viewSize: CGSize, backingScale: CGFloat
    ) -> Placement? {
        guard let draw else { return nil }
        let grid = SceneGrid.pixels(
            width: Double(viewSize.width), height: Double(viewSize.height), pointsPerPixel: SceneGrid.pointsPerPixel)
        let scale = max(Int(backingScale.rounded()), 1)
        let box = draw.box
        guard intersection(box, width: grid.width, height: grid.height) != nil else { return nil }
        let margin = draw.padding
        let width = box.width + 2 * margin.x, height = box.height + margin.y + margin.below
        var padded = SceneBox(x: box.x - margin.x, y: box.y - margin.y, width: width, height: height)
        if let current, current.scale == scale, current.gridWidth == grid.width, current.gridHeight == grid.height {
            let old = current.padded
            func inside(_ b: SceneBox) -> Bool {
                b.x >= old.x && b.y >= old.y && b.x + b.width <= old.x + old.width
                    && b.y + b.height <= old.y + old.height
            }
            // His sprite must lie inside it too, or a pose that reaches out after he moved inside the box would be
            // cut at the drawable's edge; a new placement is still laid out from his box.
            if inside(box), inside(draw.spriteRect), old.width == width, old.height == height {
                return current
            }
            // Ahead of a figure that left on a side: it stands half its margin inside the edge it came in by.
            if margin.leads, old.width == width, old.height == height {
                if box.x + box.width > old.x + old.width {
                    padded.x = box.x - margin.x / 2
                } else if box.x < old.x {
                    padded.x = box.x + box.width + margin.x / 2 - width
                }
                if box.y + box.height > old.y + old.height {
                    padded.y = box.y - margin.y / 2
                } else if box.y < old.y {
                    padded.y = box.y + box.height + margin.below / 2 - height
                }
            }
        }
        guard let visible = intersection(padded, width: grid.width, height: grid.height) else { return nil }
        return Placement(padded: padded, visible: visible, scale: scale, gridWidth: grid.width, gridHeight: grid.height)
    }

    /// The part of a box inside a grid of this size, or nil when none of it is.
    private static func intersection(_ box: SceneBox, width: Int, height: Int) -> SceneBox? {
        let x0 = max(box.x, 0), y0 = max(box.y, 0)
        let x1 = min(box.x + box.width, width), y1 = min(box.y + box.height, height)
        guard x1 > x0, y1 > y0 else { return nil }
        return SceneBox(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Puts the layer over the draw's placement (the current one kept while he stays inside it), or hides it when
    /// there is no draw or none of it is inside the view. `viewSize` is the view's in points.
    public func place(_ draw: FigureDraw?, viewSize: CGSize, backingScale: CGFloat) {
        place(
            Self.placement(for: draw, keeping: placement, viewSize: viewSize, backingScale: backingScale),
            viewHeight: viewSize.height)
    }

    /// Puts the layer at a placement, or hides it for nil. A layer's y counts up from the bottom of a host that is
    /// not flipped. The caller holds the transaction, with actions off, and presents in it the drawable `encode`
    /// drew at the same placement.
    public func place(_ placed: Placement?, viewHeight: CGFloat) {
        guard let placed else {
            placement = nil
            layer.isHidden = true
            return
        }
        placement = placed
        apply(placed, viewHeight: viewHeight)
        if layer.contentsScale != CGFloat(placed.scale) { layer.contentsScale = CGFloat(placed.scale) }
        layer.isHidden = false
    }

    /// Keeps the overlay where it was placed, in scene pixels from the view's top left, when the view's height
    /// changes: the same pixels at the same distance below the top edge, as the scene's own layer keeps them.
    public func keepPlace(viewHeight: CGFloat) {
        guard let placement else { return }
        apply(placement, viewHeight: viewHeight)
    }

    private func apply(_ placed: Placement, viewHeight: CGFloat) {
        let visible = placed.visible
        let points = CGFloat(SceneGrid.pointsPerPixel)
        let width = CGFloat(visible.width) * points, height = CGFloat(visible.height) * points
        let flipped = layer.superlayer?.isGeometryFlipped == true
        let y = flipped ? CGFloat(visible.y) * points : viewHeight - CGFloat(visible.y) * points - height
        let frame = CGRect(x: CGFloat(visible.x) * points, y: y, width: width, height: height)
        if layer.frame != frame { layer.frame = frame }
    }

    /// Draws the figure at a placement into the layer's next drawable, of that placement's size, in `buffer`, and
    /// returns it for the caller to present; nil when no drawable came. The layer's frame is left as it is: only
    /// `place` moves it, so a drawable of another size or pixels for another spot never show in the old frame.
    public func encode(
        _ draw: FigureDraw, at placed: Placement, above: [(texture: MTLTexture, coarse: Bool)],
        into buffer: MTLCommandBuffer
    ) -> CAMetalDrawable? {
        if layer.drawableSize != placed.drawableSize { layer.drawableSize = placed.drawableSize }
        guard let drawable = layer.nextDrawable() else { return nil }
        encode(draw, placement: placed, above: above, into: buffer, target: drawable.texture)
        return drawable
    }

    /// Draws the figure at a placement into a target the placement's drawable size, cleared first to transparent.
    func encode(
        _ draw: FigureDraw, placement: Placement, above: [(texture: MTLTexture, coarse: Bool)],
        into buffer: MTLCommandBuffer, target: MTLTexture
    ) {
        let offset = SIMD2(
            Int32(clamping: placement.visible.x * placement.scale), Int32(clamping: placement.visible.y * placement.scale))
        Self.encode(
            draw, above: above, scale: placement.scale, offset: offset, pipeline: pipeline, into: buffer, target: target,
            load: .clear)
    }

    /// Draws the figure into `target`, whose top left pixel is `offset` in the view's pixels at `scale` view
    /// pixels a scene pixel, only inside the figure's sprite and its clip: the shots draw straight onto the whole
    /// image, loading what is there, as a cost run does, and an overlay onto its own drawable, cleared. A figure
    /// wholly outside its clip draws nothing, the target still loaded or cleared. With `timing` the pass is
    /// sampled into it as the figures', as `encodeFrame` samples the layers'.
    public static func encode(
        _ draw: FigureDraw, above: [(texture: MTLTexture, coarse: Bool)], scale: Int, offset: SIMD2<Int32>,
        pipeline: MTLRenderPipelineState, into buffer: MTLCommandBuffer, target: MTLTexture, load: MTLLoadAction,
        timing: LayerTimer.Frame? = nil
    ) {
        let sprite = draw.sprite
        // A sprite too big for `setFragmentBytes` would vanish without a word, so it stops a debug build and is
        // logged once in a release one; the sheets' tests keep every frame inside it.
        if sprite.width * sprite.height > maxSpriteBytes {
            assertionFailure("FigureOverlay: a \(sprite.width) × \(sprite.height) sprite is over \(maxSpriteBytes) bytes")
            let first = Self.warnedOverCap.withLock { warned in
                defer { warned = true }
                return !warned
            }
            if first {
                FileHandle.standardError.write(
                    Data("cozydev: a \(sprite.width) × \(sprite.height) figure is over \(maxSpriteBytes) bytes and is not drawn\n".utf8))
            }
            return
        }
        guard sprite.width > 0, sprite.height > 0, sprite.pixels.count >= sprite.width * sprite.height,
            !draw.paletteRGBA.isEmpty
        else { return }
        // The sprite's rectangle in the target's pixels, clamped to it: a pose that reaches past the overlay or
        // the view is cut there.
        let rect = draw.spriteRect
        let x0 = rect.x * scale - Int(offset.x), y0 = rect.y * scale - Int(offset.y)
        var x1 = min(x0 + rect.width * scale, target.width), y1 = min(y0 + rect.height * scale, target.height)
        var cx0 = min(max(x0, 0), target.width), cy0 = min(max(y0, 0), target.height)
        // On a way only what is inside the clip is drawn: the scissor is cut to it too.
        if let clip = draw.clip {
            let kx = clip.x * scale - Int(offset.x), ky = clip.y * scale - Int(offset.y)
            cx0 = max(cx0, kx)
            cy0 = max(cy0, ky)
            x1 = min(x1, kx + clip.width * scale)
            y1 = min(y1, ky + clip.height * scale)
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = load
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        timing?.sample(pass, layer: LayerTimer.figures)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "figure"
        defer { encoder.endEncoding() }
        guard x1 > cx0, y1 > cy0 else {
            timing?.drewNothing(LayerTimer.figures)
            return
        }
        encoder.setScissorRect(MTLScissorRect(x: cx0, y: cy0, width: x1 - cx0, height: y1 - cy0))

        let layers = above.prefix(maxAbove)
        var coarse: UInt32 = 0
        for (i, layer) in layers.enumerated() where layer.coarse { coarse |= 1 << UInt32(i) }
        var place = FigurePlace(
            offset: offset, origin: SIMD2(Int32(clamping: rect.x * scale), Int32(clamping: rect.y * scale)),
            size: SIMD2(UInt32(sprite.width), UInt32(sprite.height)), backing: UInt32(max(scale, 1)),
            mirrored: draw.mirrored ? 1 : 0, colors: UInt32(draw.paletteRGBA.count), aboveCount: UInt32(layers.count),
            coarse: coarse)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&place, length: MemoryLayout<FigurePlace>.stride, index: 0)
        // Bounded by the guards above: the pixels hold at least width × height, which is at most `maxSpriteBytes`; a
        // theme's own part of a figure is a carried thing, at most `CarriedThing.ledMost`, and the garden is held too.
        sprite.pixels.withUnsafeBytes {
            encoder.setFragmentBytes($0.baseAddress!, length: sprite.width * sprite.height, index: 1)
        }
        // Bounded by the palette's own count, which the shader reads under: the man's fixed colours and, for a carried
        // thing, at most `Caps.colors` of the theme's, far under `setFragmentBytes`'s 4 KB.
        draw.paletteRGBA.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 2) }
        if !layers.isEmpty {
            encoder.setFragmentTextures(layers.map(\.texture), range: 0..<layers.count)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }
}
