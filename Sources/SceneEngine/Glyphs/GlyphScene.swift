import Foundation
import Metal
import CozyCore

/// What one frame of a glyph scene encoded, for the tests and the studio to see what a frame cost.
public struct GlyphFrameStats: Equatable, Sendable {
    /// The render passes the frame encoded: the stills' plates when they were drawn, the cells, the glow's, the marks.
    public var passes: Int
    /// Whether the marks were drawn by the rich marks fragment, which draws lenses, squares, rings and tiles.
    public var richMarks: Bool
    /// The glow's passes among them: none in a frame where nothing feeding the glow shows.
    public var glowPasses: Int
    /// Whether the view holds light textures after the frame: made the first frame the glow runs.
    public var lightTextures: Bool
    /// The free marks' instanced draws in the marks' pass: one a showing free layer's frame that holds marks, and one
    /// a showing free particles field with grains to draw.
    public var freeDraws: Int
    /// The clouds' instanced draws, counted beside the free draws: one a showing cloud that holds points.
    public var cloudDraws: Int
    /// The frame's fit: screen points a theme point, and the density drawn.
    public var scale: Double
    public var density: Double
    /// The draws of cells from the cells' buffer, into the stills' plates and the cells' pass (a light's draw over its
    /// layer's shades among them), and the cells those draws cover.
    public var cellDraws: Int
    public var cellsDrawn: Int
    /// Whether the marks' pass bound the theme's characters' texture: only a scene that made one binds it.
    public var characters: Bool
    /// The gather passes the frame encoded, 0 or 1: one in a frame where a cloud in characters shows (R8).
    public var gathers: Int
    /// The tone grid's passes the frame encoded, 0 or 1: one in a toned theme's frame where a tone entry shows (R7).
    public var tonePasses: Int
    /// The tone cells the frame drew as points: into the plates of the tone stills and parts in the first frame at a
    /// size, and every frame the cells of each showing tone loop's and clip's frame, laid into the tone grid.
    public var toneCells: Int
    /// Whether the view holds the tone grid's textures after the frame: only a toned theme's view does.
    public var toneTextures: Bool
    /// The tone grid's draws into the glow's emit pass (R9): one a reach a surface feeds, in a frame where the glow
    /// runs and the tone grid was laid; none in a theme whose surfaces do not emit.
    public var toneEmits: Int
    /// The second marks' draws over the toned image (R8), 0 or 1: one in a frame where the image is drawn and a cell
    /// entry after its place shows, in a theme where such an entry can (`GlyphTraits.cellsOverTone`).
    public var marksAfter: Int
    /// Whether the view holds the texture that says, a cell, before or after the toned image: only a view drawn by a
    /// density whose cells can stand after it (`GlyphTraits.cellsOverTone`) does, and only its cells' pipelines write it.
    public var afterTexture: Bool
    /// The gathered tone pictures the frame laid, 0 or 1: one in a frame where a cloud in tone shows (R10), whether
    /// its gather ran in this frame or was kept from an earlier one.
    public var toneGathers: Int
    /// Whether the frame encoded the gather to tone's pass: only when what it gathers differs from what the view's
    /// textures hold (R7).
    public var toneGathered: Bool
    /// Whether the view holds the gather to tone's textures after the frame: only a view of a toned theme with a
    /// cloud in tone that holds a point does.
    public var toneGatherTextures: Bool
    /// The follows the frame asked the view's `GlyphFollowing` (R24): one a follow of each entry that showed, a parts
    /// layer's `count` and `pick` left to its player and today's pairs to the moment (F13).
    public var follows: Int
    /// The particles the frame's grid particles fields were walked with, each field's count as the world moved it in
    /// the density drawn, held to its canvas's cap; those that fall off the grid among them.
    public var particles: Int

    public init(
        passes: Int = 0, richMarks: Bool = false, glowPasses: Int = 0, lightTextures: Bool = false, freeDraws: Int = 0,
        cloudDraws: Int = 0, scale: Double = 1, density: Double = 1, cellDraws: Int = 0, cellsDrawn: Int = 0,
        characters: Bool = false, gathers: Int = 0, tonePasses: Int = 0, toneCells: Int = 0, toneTextures: Bool = false,
        toneEmits: Int = 0, marksAfter: Int = 0, afterTexture: Bool = false, toneGathers: Int = 0,
        toneGatherTextures: Bool = false, toneGathered: Bool = false, follows: Int = 0, particles: Int = 0
    ) {
        self.toneGathered = toneGathered
        self.follows = follows
        self.particles = particles
        self.passes = passes
        self.richMarks = richMarks
        self.glowPasses = glowPasses
        self.lightTextures = lightTextures
        self.freeDraws = freeDraws
        self.cloudDraws = cloudDraws
        self.scale = scale
        self.density = density
        self.cellDraws = cellDraws
        self.cellsDrawn = cellsDrawn
        self.characters = characters
        self.gathers = gathers
        self.tonePasses = tonePasses
        self.toneCells = toneCells
        self.toneTextures = toneTextures
        self.toneEmits = toneEmits
        self.marksAfter = marksAfter
        self.afterTexture = afterTexture
        self.toneGathers = toneGathers
        self.toneGatherTextures = toneGatherTextures
    }
}

/// One free draw's frame, `GlyphFreeDraw` in GlyphShared.h: where the canvas lies, the fade, the grid the glow is held
/// in and the glow's look, and the salt a free layer's marks are kept or dropped by. The free marks, the grains and the
/// clouds read it at vertex and fragment buffer index 1.
struct GlyphFreeFrame {
    var place: SIMD4<Float>
    var span: SIMD4<Float>
    var target: SIMD4<Float>
    var look: SIMD4<Float>
    var salt: SIMD4<UInt32>
}

/// A glyph theme as a scene: a grid of cells right of the text, each one mark in one ink, drawn in the window's own
/// pixels at the window's fit (`GlyphGrid`): the theme's points times its scale, its fade toward the text 160 screen
/// points at every scale. It draws its whole frame itself (`SceneSelfDrawing`), in the three steps `Glyphs.metal`
/// names: the fields, the cells, the marks.
///
/// The world is one snapshot a tick, shared by every window, and gives the inks their colours by the sun. What
/// differs between windows is kept by the frame's `view`: each view's player (which layers show, which clip plays)
/// and its cell textures, made for its size and the text's edge and made again when either changes. The cells
/// themselves are in a Metal buffer a density that every view drawing it draws from, and nowhere else once the scene
/// is prepared; a view draws the densest density its window has room for once it is read (`GlyphDensities`).
public final class GlyphScene: SceneSelfDrawing {
    /// The theme, without its layers' cells once they are in the scene's buffer.
    public let theme: GlyphTheme
    /// What the theme uses that is drawn only for a theme that uses it, read from its cells before they are stripped.
    public let traits: GlyphTraits
    /// The stack index of the cloud each riding cloud rides, by the rider's index.
    let ridden: [Int: Int]
    public let layers = [SceneLayerSpec(name: "glyphs", cadence: .everyTicks(1), coarsens: false)]
    /// Marks are drawn sharp at a Retina screen's pixels; the view gives no more than the screen has.
    public var pixelsPerPoint: Double { 2 }
    /// The glow's passes, timed as the scene's layer beside the cells' pass: room for them only in a theme that has a
    /// glow and something to feed it; the gather's pass, timed by itself (R10), in a theme with a cloud in
    /// characters; and in a toned theme the tone grid's pass and, with a cloud in tone, the gather to tone, each timed
    /// by itself (R13).
    /// The most `timedPasses` any glyph scene reports: a timer made once for a content whose scene may change has room
    /// for any theme's passes.
    public static var mostTimedPasses: Int { GlyphLight.mostPasses + 3 }

    public var timedPasses: Int {
        (Self.feedsGlow(traits, theme.glow) ? GlyphLight.mostPasses : 0) + (traits.charClouds.isEmpty ? 0 : 1)
            + (traits.tone ? 1 : 0) + (traits.toneClouds.isEmpty ? 0 : 1)
    }

    private let world: () -> WorldInputs
    private let pinnedDate: (() -> Date)?
    private let calendar = Calendar.current
    private let rim: [RimStop]
    /// The density the theme was given in: its own, bounded to 1...4. A view draws it until another is loaded.
    let density: Double
    /// The densities the scene holds, and which each view draws and wants. Internal for the tests.
    let densities: GlyphDensities
    /// The theme's own density's cell layers: their frames as runs of cells, by stack index (a free layer and a cloud
    /// have none), and every layer's cells end to end, until `prepare` makes them its first density; nil after.
    private var pending: (runs: [Int: [[Run]]], cells: Data)?
    /// Where each free layer's marks begin in the free marks' buffer, in marks, and how many it holds, by stack index:
    /// a frame is drawn only as far as its layer's marks reach, whatever its count says.
    private let firstFree: [Int: (first: Int, held: Int)]
    /// Every free layer's marks end to end until `prepare` puts them in `freeMarks`; nil after.
    private var pendingFree: Data?
    /// The free marks: made only for a theme with a free layer that holds any.
    private var freeMarks: MTLBuffer?
    /// Each cloud's points by stack index until `prepare` puts them in `clouds`; nil after.
    private var pendingClouds: [Int: Data]?
    /// The clouds' points: made only for a theme with a cloud that holds a point.
    var clouds: GlyphClouds?
    /// The gather of the clouds in characters (R8): made only for a theme with such a cloud that holds a point.
    private var gather: GlyphGather?
    /// The gather of the clouds in tone (R10): made only for a toned theme with such a cloud that holds a point.
    private var toneGather: GlyphToneGather?
    /// The theme's own density's tone layers until `prepare` makes them its first density's; nil after, and for a theme
    /// without tone.
    private var pendingTones: (records: Data, layers: [Int: GlyphTones.Layers.Layer])?
    /// The theme's tone: made only for a theme drawn in tone (`GlyphTraits.tone`).
    private var tones: GlyphTones?
    private var device: MTLDevice?
    /// The theme's characters as the marks' pass samples them (`GlyphCharAtlas`), made once at `prepare` and drawn
    /// with by every density and view; nil for a theme without characters, or whose images do not fit its cell.
    private var characters: MTLTexture?
    /// The theme's own density, made at `prepare`.
    private var first: GlyphDensity?
    /// The theme's own density's glow: made only for a theme with one and a layer that feeds it. Internal for the tests.
    var light: GlyphLight? { first?.light }

    private var tracker = WorldTracker()
    private var moment: Moment?
    /// The world's inputs changed since `moment` was made: the next frame asks it again on the same tick.
    private var momentIsStale = false
    /// The inks' colours as last written, and the `count × 1` texture holding them.
    private var inks: (colours: [RGB], texture: MTLTexture)?
    private var views: [Int: ViewState] = [:]
    /// Each waves field's own seconds, by stack index: its seconds times its liveliness, summed tick by tick, and the
    /// tick they were summed to. Summed so that a wind that changes `live` changes the water's pace, not its place.
    private var flows: [Int: (tick: Int, flow: Double)] = [:]
    /// The inertia of a waves field's `live` that follows a number of the world in the new form (F7): kept with the
    /// flows, since the water's pace is the scene's, not a view's. Empty for a theme with no such follow.
    private var worldFollowing = GlyphFollowing()
    /// A waves field's uniforms, written in place for each draw (`setFragmentBytes` copies them).
    private var wavesUniforms = [SIMD4<Float>](repeating: .zero, count: GlyphFields.wavesUniforms)
    /// A tone's uniforms, and a particles field's cells, the same way.
    private var toneUniforms = [SIMD4<Float>](repeating: .zero, count: GlyphFields.toneUniforms)
    private var particlePlaces: [UInt32] = []
    /// A particles field's points with their looks, for one that fades, trails, turns or sways.
    private var particlePoints: [SIMD2<UInt32>] = []
    /// The particles the frame being encoded has walked, for its stats.
    private var particlesWalked = 0
    /// The buffers a grid field's places go to the shader in when they are more than `setVertexBytes` takes. Internal
    /// for the tests.
    let placeBuffers = PlaceBuffers()

    /// Buffers kept between frames for a grid field's places past 4 KiB, as a denser density's rain has: one is lent
    /// to a draw and given back when its frame's command buffer has completed, so a frame still in the air keeps its
    /// own and no frame makes one once there are enough. A buffer is made a power of two long, so a count that grows a
    /// little does not make a new one each frame.
    final class PlaceBuffers: @unchecked Sendable {
        /// What `setVertexBytes` takes.
        static let bytesLimit = 4096
        private let lock = NSLock()
        private var free: [MTLBuffer] = []
        /// How many buffers it has made, for the tests.
        private(set) var made = 0

        /// A buffer holding `bytes`, lent until `buffer` completes; nil when none could be made.
        func lend(_ bytes: UnsafeRawBufferPointer, device: MTLDevice, until buffer: MTLCommandBuffer) -> MTLBuffer? {
            guard let base = bytes.baseAddress, bytes.count > 0 else { return nil }
            lock.lock()
            let found = free.indices.filter { free[$0].length >= bytes.count }.min { free[$0].length < free[$1].length }
            var lent = found.map { free.remove(at: $0) }
            lock.unlock()
            if lent == nil {
                var length = Self.bytesLimit * 2
                while length < bytes.count { length *= 2 }
                lent = device.makeBuffer(length: length, options: .storageModeShared)
                lent?.label = "glyph field places"
                if lent != nil {
                    lock.lock()
                    made += 1
                    lock.unlock()
                }
            }
            guard let lent else { return nil }
            lent.contents().copyMemory(from: base, byteCount: bytes.count)
            buffer.addCompletedHandler { [weak self] _ in self?.giveBack(lent) }
            return lent
        }

        private func giveBack(_ buffer: MTLBuffer) {
            lock.lock()
            free.append(buffer)
            lock.unlock()
        }
    }

    /// `bytes` to the vertex stage at `index`: as bytes up to 4 KiB, past it in a buffer lent until `buffer`
    /// completes. Whether they were bound.
    private func bindPlaces(
        _ bytes: UnsafeRawBufferPointer, index: Int, encoder: MTLRenderCommandEncoder, buffer: MTLCommandBuffer
    ) -> Bool {
        guard let base = bytes.baseAddress, bytes.count > 0 else { return false }
        if bytes.count <= PlaceBuffers.bytesLimit {
            encoder.setVertexBytes(base, length: bytes.count, index: index)
            return true
        }
        guard let device, let lent = placeBuffers.lend(bytes, device: device, until: buffer) else { return false }
        encoder.setVertexBuffer(lent, offset: 0, index: index)
        return true
    }

    /// The world at one tick: its snapshot and the inks' colours at its sun.
    private struct Moment {
        let tick: Int
        let date: Date
        let world: WorldSnapshot
        let colours: [RGB]
        /// Each field's numbers that follow the world, by stack index, rounded to two decimals.
        let followed: [Int: [String: Double]]
        /// Each waves field's own seconds at this tick, by stack index.
        let flows: [Int: Double]
    }

    /// What one view keeps between frames.
    private final class ViewState {
        var player: GlyphPlayer
        var cells: CellTextures?
        /// When the question in the view's last frame was asked: the selected tab's wait on the scene's day, another
        /// tab's beckon on the wall clock, as `AlarmMotion.read` times them; nil when none was asked.
        var asked = Asked()
        /// What the theme's conditions read in the view's last frame, for the app's `state`.
        var conditions: GlyphConditions?
        /// What the view's last frame encoded.
        var stats: GlyphFrameStats?
        /// The target's pixels a point in the view's last frame: what a still frame's revision counts its fit with.
        var pixels: Double?
        /// How each cloud is drawn in this view, by stack index; a cloud not here is drawn whole.
        var drawn: [Int: CloudDrawn] = [:]
        /// The inertia of the view's follows (R24): made the first frame a theme that follows a number asks it, and
        /// never for a theme that follows none.
        var following: GlyphFollowing?
        /// What each showing layer's follows give this frame, by stack index, each held to its target's values.
        var values: [Int: [GlyphFollowTarget: Double]] = [:]
        /// Each showing field's numbers that follow in the new form this frame, by stack index (F7), rounded as a
        /// field's followed numbers are.
        var fieldNumbers: [Int: [String: Double]] = [:]
        /// How many follows the frame asked.
        var followsAsked = 0
        /// Whether a follow of the view's last frame is still on its way (R8): one with an inertia farther from its
        /// target than half its target's step, or one of a pulse whose source reads over 0, a field's follows among
        /// them. A view on its way is drawn every tick.
        var onTheWay = false

        init(player: GlyphPlayer) { self.player = player }
    }

    /// How a cloud is drawn in a view: the share of its points drawn, its front's strength, and what its points' light
    /// and its surfaces' gloss are multiplied by. Each is 1 until a number follows it (R24); a cloud not in tone has
    /// only the share and the light. Its pose is the turn, tilt and light's elevation its numbers give, at their steps,
    /// none until one follows.
    struct CloudDrawn: Equatable {
        var share = 1.0
        var front = 1.0
        var light = 1.0
        var gloss = 1.0
        var pose = GlyphCloudPose()
    }

    /// One view's cells at one size and fit: the grid, its three textures, and each still layer's plate by stack index.
    /// The key of the last gather to tone whose command buffer failed, noted from Metal's completion thread and taken
    /// by the next frame drawn, under a lock.
    final class FailedGathers: @unchecked Sendable {
        private let lock = NSLock()
        private var key: GlyphToneGather.Key?

        func note(_ key: GlyphToneGather.Key) { lock.withLock { self.key = key } }

        /// The key noted since the last take, if any, and none noted after.
        func take() -> GlyphToneGather.Key? {
            lock.withLock {
                defer { key = nil }
                return key
            }
        }
    }

    private final class CellTextures {
        let width: Int, height: Int, textRight: Double?
        /// The grid they were made for, its fit among it.
        let grid: GlyphGrid
        let ink, ground, mark: MTLTexture
        let plates: [Int: MTLTexture]
        /// Whether the plates hold their stills yet: drawn in the first frame at this size.
        var platesDrawn = false
        /// The glow's textures at this size, made the first frame the glow runs.
        var light: GlyphLight.Textures?
        /// The gather's textures, made with the others only for a scene that gathers.
        let gather: GlyphGather.Textures?
        /// The tone grid and the plates of the tone stills and parts, made with the others only for a theme drawn in
        /// tone.
        let tone: GlyphTones.Textures?
        /// The gather to tone's textures, made with the others only for a scene that gathers to tone.
        let toneGather: GlyphToneGather.Textures?
        /// What the gather to tone's texture holds (R7): the key of the last gather written into it, nil when it holds
        /// none, and forgotten in a frame where no cloud in tone shows. New textures, as at a new size or density, hold
        /// none.
        var toneGatherKey: GlyphToneGather.Key?
        /// The key of a gather whose command buffer failed, noted by its completion handler.
        let failedGathers = FailedGathers()
        /// Whether what a cell holds stands after the toned image (R8), one texel a cell: made the first frame drawn by
        /// a density whose cells can stand after it.
        var after: MTLTexture?

        init(
            width: Int, height: Int, textRight: Double?, grid: GlyphGrid, ink: MTLTexture, ground: MTLTexture,
            mark: MTLTexture, plates: [Int: MTLTexture], gather: GlyphGather.Textures?, tone: GlyphTones.Textures?,
            toneGather: GlyphToneGather.Textures?
        ) {
            self.width = width
            self.height = height
            self.textRight = textRight
            self.grid = grid
            self.ink = ink
            self.ground = ground
            self.mark = mark
            self.plates = plates
            self.gather = gather
            self.tone = tone
            self.toneGather = toneGather
        }
    }

    struct Pipelines {
        let put, shade, plate, platePut, plateShade, fade, marks, waves, tone, particles: MTLRenderPipelineState
        /// The marks with the lens, the square, the ring and the tile: made only for a theme that has one of them.
        let marksRich: MTLRenderPipelineState?
        /// A frame's lights and a still's lights from its plate: made only for a theme with a light that lays.
        let light, plateLight: MTLRenderPipelineState?
        /// The free marks, and the free marks of a frame with a glow: made only for a theme with a free layer, the lit
        /// one only for a theme whose glow has something to feed it.
        let free, freeLit: MTLRenderPipelineState?
        /// A free particles field's grains, and its grains in a frame with a glow: made only for a theme with a free
        /// field, the lit one as the free marks' is.
        let grain, grainLit: MTLRenderPipelineState?
        /// The particles that fade, trail, turn or sway, their ink laid over by how much they show: made only for a
        /// theme with such a field.
        let particlesLook: MTLRenderPipelineState?
        /// The second marks' draw over the toned image, of the cells that stand after it, and its rich one: made only
        /// in a theme where a cell can (`GlyphTraits.cellsOverTone`, R8), whose cells' pipelines then also write the
        /// word that says before or after into a fourth attachment.
        let marksAfter, marksRichAfter: MTLRenderPipelineState?
    }

    /// The format of the texture that says, a cell, whether what it holds stands after the toned image (R8).
    static let afterFormat = MTLPixelFormat.r8Unorm

    /// A cells' pass pipeline's fourth attachment, which says before or after: the fragment writes 1 and the blend lays
    /// the encoder's blend colour in its place, 1 for a draw after the toned image and 0 for one before.
    static func standsAfter(_ attachment: MTLRenderPipelineColorAttachmentDescriptor) {
        attachment.pixelFormat = afterFormat
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .blendColor
        attachment.destinationRGBBlendFactor = .zero
        attachment.sourceAlphaBlendFactor = .blendAlpha
        attachment.destinationAlphaBlendFactor = .zero
    }

    /// `GlyphLayerPlace` in Glyphs.metal.
    private struct LayerPlace {
        var canvas: SIMD2<Int32>
        var grid: SIMD2<Float>

        /// The place of a tile whose origin is `origin`: the canvas's offset in the grid and the tile's within it.
        func tile(_ origin: SIMD2<Int32>) -> LayerPlace { LayerPlace(canvas: canvas &+ origin, grid: grid) }
    }

    /// A run of one frame's cells in one tile (R1): its shades or its puts, from `first` in the cells' buffer, drawn
    /// with the tile's origin added to the layer's offset.
    struct Run: Equatable {
        let origin: SIMD2<Int32>
        let first: Int, count: Int
        let shades: Bool
    }

    /// A layer's frames as runs, its cells beginning at `base` in the buffer, on a density's canvas of `columns` ×
    /// `rows`: every tile's shades, then every tile's puts, as the cells lie. A frame of one tile has its counts in
    /// `shades` and `puts`; one of several, in `tiles`. Every count is bounded to the cells the layer holds, a run
    /// to what is left of them after the runs before it, and a tile the canvas does not have is passed over; an empty
    /// run is left out, so an empty tile is not drawn.
    static func runs(of layer: GlyphLayer, base: Int, columns: Int, rows: Int) -> [[Run]] {
        let held = layer.cells.count / GlyphCell.bytes
        let across = GlyphTiles.across(columns), tiles = GlyphTiles.count(columns: columns, rows: rows)
        func bounded(_ n: Int) -> Int { min(max(n, 0), held) }
        return layer.frames.map { frame in
            let counts = frame.tiles.isEmpty ? [GlyphFrame.Tile(shades: frame.shades, puts: frame.puts)] : frame.tiles
            var at = bounded(frame.first), out: [Run] = []
            for shades in [true, false] {
                for (t, tile) in counts.enumerated() {
                    let n = min(bounded(shades ? tile.shades : tile.puts), held - at)
                    defer { at += n }
                    guard n > 0, t < tiles else { continue }
                    let origin = GlyphTiles.origin(t, across: across)
                    out.append(Run(
                        origin: SIMD2(Int32(origin.column), Int32(origin.row)), first: base + at, count: n,
                        shades: shades))
                }
            }
            return out
        }
    }

    /// `GlyphFade` in Glyphs.metal.
    private struct Fade {
        var ink0: SIMD4<Float>
        var span: SIMD4<Float>
        var grid: SIMD4<Float>
    }

    /// `GlyphMarks` in Glyphs.metal.
    private struct Marks {
        var place: SIMD4<Float>
        var grid: SIMD4<Float>
    }

    /// What reads a theme's other densities: its theme at the density asked, or why not.
    public typealias Denser = @Sendable (Double) throws -> GlyphTheme

    /// `world` is asked once a tick; `pinnedDate` fixes the clock the world is seen at, as a studio render's is.
    /// `theme` is the density the scene starts with; `denser` reads another its canvas lists, off the thread that
    /// draws (`GlyphDensities`). Without it the scene draws the density it was given at every scale.
    public init(
        theme: GlyphTheme, world: @escaping () -> WorldInputs, pinnedDate: (() -> Date)? = nil,
        denser: Denser? = nil
    ) {
        self.world = world
        self.pinnedDate = pinnedDate
        rim = theme.rim.sorted { $0.elevation < $1.elevation }
        traits = GlyphTraits(of: theme)
        ridden = Self.ridden(in: theme)
        let density = theme.density.isFinite ? min(max(theme.density, 1), GlyphCaps.densest) : 1
        self.density = density
        densities = GlyphDensities(given: density, reader: denser, log: Self.log)
        var stripped = theme
        var free = Data()
        var firstFree: [Int: (first: Int, held: Int)] = [:], points: [Int: Data] = [:]
        // A free mark's record is its form's: eight bytes in a strip, twelve in a screen (R11).
        let markBytes = GlyphFreeMark.bytes(for: theme.canvas.form)
        pending = Self.cellLayers(of: theme, density: density)
        pendingTones = traits.tone ? GlyphTones.laid(of: theme) : nil
        for (i, entry) in theme.stack.enumerated() {
            guard case .layer(var layer) = entry else { continue }
            if layer.cloud != nil {
                // A cloud's records are points, kept apart from the cells and never read as one.
                points[i] = layer.cells
            } else if layer.free {
                firstFree[i] = (free.count / markBytes, layer.cells.count / markBytes)
                free.append(layer.cells)
            }
            layer.cells = Data()
            stripped.stack[i] = .layer(layer)
        }
        self.theme = stripped
        self.firstFree = firstFree
        pendingFree = free
        pendingClouds = points
    }

    /// One line to the standard error, as the app logs.
    private static let log: @Sendable (String) -> Void = { line in
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }

    /// A theme's cell layers at `density`: each one's frames as runs of cells, by stack index, and their cells end to
    /// end, in stack order. A free layer, a cloud and a tone layer are not cells, and have none.
    static func cellLayers(of theme: GlyphTheme, density: Double) -> (runs: [Int: [[Run]]], cells: Data) {
        let columns = theme.canvas.columns(at: density), rows = theme.canvas.rows(at: density)
        var all = Data(), runs: [Int: [[Run]]] = [:]
        for (i, entry) in theme.stack.enumerated() {
            guard case .layer(let layer) = entry, layer.cloud == nil, !layer.free, layer.tone == nil else { continue }
            runs[i] = Self.runs(of: layer, base: all.count / GlyphCell.bytes, columns: columns, rows: rows)
            all.append(layer.cells)
        }
        return (runs, all)
    }

    /// A buffer holding `data`; a theme of no cells gets one cell's worth that nothing reads, since a buffer of no
    /// length cannot be made.
    static func buffer(_ data: Data, device: MTLDevice, label: String) throws -> MTLBuffer {
        let buffer = data.isEmpty
            ? device.makeBuffer(length: GlyphCell.bytes, options: .storageModeShared)
            : data.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: data.count, options: .storageModeShared) }
        guard let buffer else { throw SceneRendererError.noBuffer(label) }
        buffer.label = label
        return buffer
    }

    /// The reaches GlyphLight makes textures for: a glow of neither, made by hand, gets the near one.
    static func reaches(_ glow: GlyphGlow?) -> (near: Bool, wide: Bool) {
        (glow?.near != nil || glow?.wide == nil, glow?.wide != nil)
    }

    /// Whether a theme with `traits` and `glow` has a glow and something to feed it: an entry that feeds it, or a
    /// surface that emits from tone to a reach the glow has. Only then is its glow made.
    static func feedsGlow(_ traits: GlyphTraits, _ glow: GlyphGlow?) -> Bool {
        guard glow != nil else { return false }
        let reaches = reaches(glow)
        return !traits.emitters.isEmpty || (traits.toneEmits.near && reaches.near)
            || (traits.toneEmits.wide && reaches.wide)
    }

    /// What of `theme` feeds its glow, so `GlyphLight` makes the draws for it: a free field's grains; a cloud's
    /// shining points; a front of a cloud in tone that emits, drawn as shining points are in its surfaces' inks (F3);
    /// and the reaches its surfaces emit to from the tone grid, its fronts' left out, since a front feeds the glow as a
    /// cloud's points do.
    static func glowFeeds(_ theme: GlyphTheme, _ traits: GlyphTraits)
        -> (grains: Bool, clouds: Bool, fronts: Bool, tone: (near: Bool, wide: Bool))
    {
        let grains = traits.grains.contains { traits.emitters.contains($0) }
        let shining = traits.clouds.contains { traits.emitters.contains($0) }
        let fronts = traits.toneClouds.contains { frontEmit(theme, $0) != nil }
        let reaches = traits.tone ? theme.surfaces.compactMap(\.emits?.reach) : []
        return (grains, shining, fronts, (reaches.contains(.near), reaches.contains(.wide)))
    }

    /// The emit of the front of the cloud at stack entry `entry`, nil when it is not a cloud with a front that has one.
    static func frontEmit(_ theme: GlyphTheme, _ entry: Int) -> GlyphEmit? {
        guard theme.stack.indices.contains(entry), case .layer(let layer) = theme.stack[entry] else { return nil }
        return layer.cloud?.front?.emit
    }

    // MARK: SceneContent

    /// The pipelines and the buffer of cells, once: the theme's own density, and what a read of another needs.
    public func prepare(_ renderer: SceneRenderer) throws {
        guard first == nil else { return }
        let device = renderer.device, library = renderer.library
        let glows = Self.feedsGlow(traits, theme.glow)
        let (near, wide) = Self.reaches(theme.glow)
        characters = theme.chars.flatMap { GlyphCharAtlas.texture(of: $0, cell: theme.canvas.cell, device: device) }
        // Whether the written hides the light before it (R8): only in a theme with a cloud in characters, read from
        // the traits since the pipelines are made before the clouds and their gather.
        let hides = !traits.charClouds.isEmpty
        let pipelines = try Self.pipelines(
            traits: traits, glow: theme.glow, ground: theme.canvas.ground, chars: characters != nil,
            freeLayers: !firstFree.isEmpty, hides: hides, device: device, library: library)
        let laid = pending ?? ([:], Data())
        let cells = try Self.buffer(laid.cells, device: device, label: "glyph cells")
        pending = nil
        if traits.free, let marks = pendingFree, !marks.isEmpty {
            let made = marks.withUnsafeBytes {
                device.makeBuffer(bytes: $0.baseAddress!, length: marks.count, options: .storageModeShared)
            }
            guard let made else { throw SceneRendererError.noBuffer("glyph free marks") }
            made.label = "glyph free marks"
            freeMarks = made
        }
        pendingFree = nil
        if !traits.clouds.isEmpty, let points = pendingClouds {
            clouds = try GlyphClouds(
                theme: theme, points: points, device: device, library: library, lit: glows ? (near, wide) : nil)
        }
        pendingClouds = nil
        if let clouds, traits.charClouds.contains(where: { clouds.first[$0] != nil }) {
            gather = try GlyphGather(
                device: device, library: library, materials: theme.materials, inks: theme.inks.count,
                after: traits.cellsOverTone)
        }
        if let clouds, traits.toneClouds.contains(where: { clouds.first[$0] != nil }) {
            toneGather = try GlyphToneGather(device: device, library: library)
        }
        var light: GlyphLight?
        if glows, let glow = theme.glow {
            let feeds = Self.glowFeeds(theme, traits)
            light = try GlyphLight(
                glow: glow, grains: feeds.grains, clouds: feeds.clouds, fronts: feeds.fronts, tone: feeds.tone,
                device: device, library: library)
        }
        if traits.tone {
            tones = try GlyphTones(theme: theme, traits: traits, light: light, device: device, library: library)
        }
        let toneLayers = try pendingTones.map {
            try GlyphTones.layers($0, device: device, label: "glyph tone cells")
        }
        pendingTones = nil
        self.device = device
        let made = GlyphDensity(
            number: density, runs: laid.runs, cells: cells, traits: traits, pipelines: pipelines, light: light,
            tones: toneLayers)
        first = made
        densities.prepared(made, maker: GlyphDensities.Maker(
            shape: theme, chars: characters != nil, freeLayers: !firstFree.isEmpty, hides: hides, device: device,
            library: library, light: light, cloudsUnlit: clouds != nil && !glows))
    }

    /// The pipelines a density's cells use (`traits`), with the theme's glow, ground, characters (whether the scene
    /// holds their texture) and free layers: those the theme does not use are not made. `hides` is whether the free
    /// marks' and the grains' fragments let the written hide light before it (R8), the scene's, not the density's.
    static func pipelines(
        traits: GlyphTraits, glow: GlyphGlow?, ground: GlyphCanvas.Ground, chars: Bool, freeLayers: Bool,
        hides: Bool, device: MTLDevice, library: MTLLibrary
    ) throws -> Pipelines {
        enum Blend { case none, through, multiply, add, over, masked, after }
        // The fragments' function constants: the shades' `glyphLights`, whether the theme holds a light at all, and
        // the marks' `glyphHardGround`, whether each cell's ground is its own from edge to edge, `glyphChars`,
        // whether they take the characters' texture and draw a character from it, and the cells' `glyphTones`, whether
        // a cell can stand after the toned image (R8).
        let constants = MTLFunctionConstantValues()
        let over = traits.cellsOverTone
        var anyLight = traits.anyLight, hard = ground == .hard, chars = chars, toned = over
        constants.setConstantValue(&anyLight, type: .bool, index: 0)
        constants.setConstantValue(&hard, type: .bool, index: 7)
        constants.setConstantValue(&chars, type: .bool, index: 8)
        constants.setConstantValue(&toned, type: .bool, index: 10)
        func make(
            _ vertex: String, _ fragment: String, _ formats: [(MTLPixelFormat, Blend)], constant: Bool = false
        ) throws -> MTLRenderPipelineState {
            guard let v = library.makeFunction(name: vertex) else { throw SceneRendererError.missingFunction(vertex) }
            let made = constant
                ? try library.makeFunction(name: fragment, constantValues: constants)
                : library.makeFunction(name: fragment)
            guard let f = made else { throw SceneRendererError.missingFunction(fragment) }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = fragment
            descriptor.vertexFunction = v
            descriptor.fragmentFunction = f
            for (i, (format, blend)) in formats.enumerated() {
                let attachment = descriptor.colorAttachments[i]!
                attachment.pixelFormat = format
                switch blend {
                case .none: break
                case .after: standsAfter(attachment)
                case .masked: attachment.writeMask = []
                case .through, .multiply, .add, .over:
                    attachment.isBlendingEnabled = true
                    attachment.sourceAlphaBlendFactor = .one
                    attachment.destinationAlphaBlendFactor = .zero
                    switch blend {
                    case .through:
                        attachment.sourceRGBBlendFactor = .oneMinusSourceAlpha
                        attachment.destinationRGBBlendFactor = .sourceAlpha
                    case .multiply:
                        attachment.sourceRGBBlendFactor = .destinationColor
                        attachment.destinationRGBBlendFactor = .zero
                    case .add:
                        attachment.sourceRGBBlendFactor = .one
                        attachment.destinationRGBBlendFactor = .one
                    default:
                        attachment.sourceRGBBlendFactor = .sourceAlpha
                        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
                    }
                }
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        let cell = MTLPixelFormat.rgba8Unorm
        // A cells' pass pipeline's attachments, with the fourth that says before or after where a cell can stand after
        // the toned image: written by every draw but the fade's, which leaves it alone.
        func cells(_ formats: [(MTLPixelFormat, Blend)], keeps: Bool = false) -> [(MTLPixelFormat, Blend)] {
            over ? formats + [(afterFormat, keeps ? .masked : .after)] : formats
        }
        let put = cells([(cell, Blend.through), (cell, .through), (cell, .none)])
        let shade = cells([(cell, Blend.multiply), (cell, .multiply), (cell, .masked)])
        let light = cells([(cell, Blend.add), (cell, .add), (cell, .masked)])
        let lights = !traits.lights.isEmpty
        // The free marks' and the grains' pipelines, their vertex stage told which reaches of the glow it reads and
        // their fragment whether the written hides it.
        func free(_ vertex: String, near: Bool, wide: Bool) throws -> MTLRenderPipelineState {
            let values = MTLFunctionConstantValues()
            var near = near, wide = wide, hides = hides
            values.setConstantValue(&near, type: .bool, index: 3)
            values.setConstantValue(&wide, type: .bool, index: 4)
            values.setConstantValue(&hides, type: .bool, index: 9)
            let v = try library.makeFunction(name: vertex, constantValues: values)
            let f = try library.makeFunction(name: "glyph_free_fragment", constantValues: values)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = "glyph_free_fragment"
            descriptor.vertexFunction = v
            descriptor.fragmentFunction = f
            let attachment = descriptor.colorAttachments[0]!
            attachment.pixelFormat = .bgra8Unorm
            attachment.isBlendingEnabled = true
            attachment.sourceRGBBlendFactor = .one
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        let glows = feedsGlow(traits, glow)
        let grains = !traits.grains.isEmpty
        let (near, wide) = reaches(glow)
        let whole = cells([(cell, Blend.none), (cell, .none), (cell, .none)])
        let markOnly = cells([(cell, Blend.none), (cell, .masked), (cell, .none)])
        let fade = cells([(cell, Blend.over), (cell, .over), (cell, .over)], keeps: true)
        let target = [(MTLPixelFormat.bgra8Unorm, Blend.none)]
        return Pipelines(
            put: try make("glyph_point_vertex", "glyph_put_fragment", put, constant: true),
            shade: try make("glyph_point_vertex", "glyph_shade_fragment", shade, constant: true),
            plate: try make("glyph_point_vertex", "glyph_plate_fragment", [(.rg32Uint, .none)]),
            platePut: try make("glyph_full_vertex", "glyph_plate_put_fragment", put, constant: true),
            plateShade: try make("glyph_full_vertex", "glyph_plate_shade_fragment", shade, constant: true),
            fade: try make("glyph_full_vertex", "glyph_fade_fragment", fade, constant: true),
            marks: try make("glyph_full_vertex", "glyph_marks_fragment", target, constant: true),
            waves: try make("glyph_full_vertex", "glyph_waves_fragment", whole, constant: true),
            tone: try make("glyph_full_vertex", "glyph_tone_fragment", markOnly, constant: true),
            particles: try make("glyph_particle_vertex", "glyph_particle_fragment", markOnly, constant: true),
            marksRich: traits.rich.isEmpty
                ? nil
                : try make("glyph_full_vertex", "glyph_marks_rich_fragment", target, constant: true),
            light: lights ? try make("glyph_point_vertex", "glyph_light_fragment", light, constant: true) : nil,
            plateLight: lights
                ? try make("glyph_full_vertex", "glyph_plate_light_fragment", light, constant: true) : nil,
            free: freeLayers ? try free("glyph_free_vertex", near: false, wide: false) : nil,
            freeLit: freeLayers && glows ? try free("glyph_free_vertex", near: near, wide: wide) : nil,
            grain: grains ? try free("glyph_grain_vertex", near: false, wide: false) : nil,
            grainLit: grains && glows ? try free("glyph_grain_vertex", near: near, wide: wide) : nil,
            particlesLook: traits.animatedParticles
                ? try make("glyph_particle_look_vertex", "glyph_particle_look_fragment", cells([
                    (cell, .over), (cell, .masked), (cell, .none),
                ]), constant: true) : nil,
            marksAfter: over
                ? try make("glyph_full_vertex", "glyph_marks_after_fragment", target, constant: true) : nil,
            marksRichAfter: over && !traits.rich.isEmpty
                ? try make("glyph_full_vertex", "glyph_marks_rich_after_fragment", target, constant: true) : nil)
    }

    /// Never asked: the renderer hands the scene its whole frame (`encodeFrame`).
    public func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {}

    /// The theme's rim at the sun of the tick's snapshot; when no frame was drawn in the last minute, at the sun of a
    /// snapshot made for the date, on a copy of the tracker.
    public func textRim(at date: Date) -> Double {
        let when = pinnedDate?() ?? date
        if let moment, abs(moment.date.timeIntervalSince(when)) < 60 {
            return DocScene.rimAlpha(rim, elevation: moment.world.sun.elevation)
        }
        var tracker = self.tracker
        let snapshot = tracker.snapshot(world(), at: when, calendar: calendar, themeSchedules: [])
        return DocScene.rimAlpha(rim, elevation: snapshot.sun.elevation)
    }

    /// Moving, the tick, or in coarse mode every second tick, so the view draws 12 frames a second; loops and clips
    /// still read the tick, so they keep their pace and show every second frame. Light mode keeps the pace and drops
    /// the particles (`encodeFrame`). Still, what the frame shows: the player's revision (which steps it for the frame
    /// first; the frame's own step after is the same tick with the same input, and changes nothing), the inks' colours
    /// and the fields' followed numbers, so a still scene is drawn again when the question comes, when the sun has moved the
    /// inks and when the wind or the cover has moved a field. A moving frame in which nothing moves by the clock rests
    /// (R8, `rests`): its revision is the still frame's, so it too is drawn again only when something changed.
    public func revision(layer: Int, frame: SceneFrame) -> Int? {
        let moment = moment(for: frame)
        let state = viewState(frame.view)
        let read = conditions(moment, frame)
        let draws = state.player.step(tick: moment.tick, conditions: read, still: frame.still)
        follow(state, draws: draws, conditions: read, tick: moment.tick)
        state.asked = Asked(frame.signals)
        state.conditions = read
        // A density read since the last frame is taken here, at the top of the frame, as `encodeFrame` takes it.
        densities.drain()
        let pixels = state.pixels ?? pixelsPerPoint
        let drawn = choose(frame, pixelsPerPoint: pixels)
        guard frame.still || rests(state, draws: draws, frame: frame) else {
            return frame.coarse ? moment.tick >> 1 : moment.tick
        }
        // A still frame is drawn again when a resize passes a step of the scale, as its cells are laid anew, and when
        // the density its window wants lands.
        let fit = grid(for: frame, pixelsPerPoint: pixels, drawn: drawn).fit
        var hasher = Hasher()
        hasher.combine(fit.scale)
        hasher.combine(fit.density)
        hasher.combine(state.player.revision)
        hasher.combine(moment.colours)
        hasher.combine(moment.followed)
        if traits.follows { Self.combine(followed: state, counts: clouds?.count ?? [:], into: &hasher) }
        return hasher.finalize()
    }

    /// A view's followed values into a still frame's revision, each in its steps (R25): a 255th for a strength, a whole
    /// one for a place, a whole point of the `counts` its cloud holds for its points, a sixteenth of a degree for an
    /// angle, and a field's number as the moment's are.
    private static func combine(followed state: ViewState, counts: [Int: Int], into hasher: inout Hasher) {
        for (entry, held) in state.values.sorted(by: { $0.key < $1.key }) {
            hasher.combine(entry)
            for what in GlyphFollowTarget.allCases {
                guard let value = held[what] else { continue }
                hasher.combine(what)
                hasher.combine(step(value, of: what, points: counts[entry] ?? 0))
            }
        }
        for (entry, numbers) in state.fieldNumbers.sorted(by: { $0.key < $1.key }) {
            hasher.combine(entry)
            for (param, value) in numbers.sorted(by: { $0.key < $1.key }) {
                hasher.combine(param)
                hasher.combine(value)
            }
        }
    }

    /// The stack index of the cloud each riding cloud of `theme` rides, by the rider's index: the first layer of the
    /// name it rides that is a cloud.
    static func ridden(in theme: GlyphTheme) -> [Int: Int] {
        var found: [Int: Int] = [:]
        for (i, entry) in theme.stack.enumerated() {
            guard case .layer(let layer) = entry, let rides = layer.cloud?.rides else { continue }
            found[i] = theme.stack.firstIndex {
                if case .layer(let other) = $0 { other.name == rides && other.cloud != nil } else { false }
            }
        }
        return found
    }

    /// The step a followed value stands at (R25): for `points` the whole points drawn of the `points` its cloud holds,
    /// for `turn` and `tilt` the sixteenth of a degree within one turn, and for `lightElevation` the sixteenth of a
    /// degree within −90…90 (R6).
    static func step(_ value: Double, of what: GlyphFollowTarget, points: Int = 0) -> Int {
        guard value.isFinite else { return 0 }
        switch what {
        case .count, .pick, .column, .row: return Int(value.rounded())
        case .points: return GlyphToneGather.share(points, value)
        case .cover, .lift, .emit, .light, .gloss, .front: return Int((value * 255).rounded(.down))
        case .turn, .tilt: return GlyphAngle.step(value)
        case .lightElevation: return Int((min(max(value, -90), 90) * Double(GlyphAngle.stepsADegree)).rounded())
        }
    }

    /// The size of a target's step, in its value's own units (R25): a 255th for a strength, 1 for a place, a sixteenth
    /// of a degree for an angle and `1 / points` for `points`, as `step(_:of:points:)` steps them.
    static func stepSize(of what: GlyphFollowTarget, points: Int) -> Double {
        switch what {
        case .count, .pick, .column, .row: return 1
        case .points: return points > 0 ? 1 / Double(points) : 1
        case .cover, .lift, .emit, .light, .gloss, .front: return 1.0 / 255
        case .turn, .tilt, .lightElevation: return 1 / Double(GlyphAngle.stepsADegree)
        }
    }

    /// The step of a field's followed number: the hundredth `GlyphFields.rounded` holds it to.
    static let fieldStep = 0.01

    /// Whether a follow whose value is `value` this frame is still on its way (R8): it has an inertia and stands
    /// farther from its target than half of `step`, or it reads a pulse that is over 0.
    static func onTheWay(_ follow: GlyphFollow, value: Double, step: Double, conditions: GlyphConditions) -> Bool {
        if case .pulse = follow.of, conditions.value(of: follow.of) > 0 { return true }
        guard follow.heldInertia > 0 else { return false }
        let target = follow.target(conditions.value(of: follow.of))
        return !(abs(value - target) <= step / 2)
    }

    /// Whether a view's frame rests (R8): nothing it shows moves by the clock, so its revision may be the still frame's.
    /// It moves when its player shows a loop of more than one frame or a clip in play, when a follow is on its way,
    /// and when it shows a waves or a particles field or a cloud whose camera has a motion (a rider's camera carries the
    /// motion of the cloud it rides). A tone field is a ramp and does not move. Light mode and the guard's levels change
    /// nothing in the rule: a particles field that light mode drops still counts as moving.
    private func rests(_ state: ViewState, draws: [GlyphDraw], frame: SceneFrame) -> Bool {
        guard !state.player.clocked, !state.onTheWay else { return false }
        return !draws.contains { draw in
            guard theme.stack.indices.contains(draw.entry) else { return false }
            switch theme.stack[draw.entry] {
            case .field(_, .waves, _, _), .field(_, .particles, _, _): return true
            case .field(_, .tone, _, _): return false
            case .layer(let layer): return layer.cloud?.camera.motion != nil
            }
        }
    }

    /// The key of a field's follow, the `index`th of its follows, apart from every layer follow's (which are 0 or more).
    static func fieldKey(entry: Int, _ index: Int) -> Int { -1 - (entry << 8 | min(max(index, 0), 255)) }

    /// A layer follow's value held to its target's values (R24): a share 0…1 for `cover`, `lift`, `front` and `points`,
    /// a strength 0…4 for `emit`, `light` and `gloss`, for `count` and `pick` a strip canvas's cells times the canvas's
    /// area, and for `column` and `row` a whole number of the theme's cells within its columns or rows, held to its
    /// form's cap; a value that is not finite is its lowest. A `turn` and a `tilt` are drawn at their step (R3, R5): the
    /// degrees of the sixteenth of a degree they stand at within one turn, 0 for a value that is not finite; and a
    /// `lightElevation` at the sixteenth of a degree it stands at within −90…90 (R6), 0 for one that is not finite.
    static func held(_ value: Double, _ what: GlyphFollowTarget, canvas: GlyphCanvas) -> Double {
        func bounded(_ range: ClosedRange<Double>) -> Double {
            value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
        }
        switch what {
        case .cover, .lift, .front, .points: return bounded(0...1)
        case .emit, .light, .gloss: return bounded(0...4)
        case .count, .pick:
            return bounded(0...Double(GlyphCaps.columns * GlyphCaps.rows) * GlyphCaps.area(of: canvas)).rounded()
        case .column:
            let most = Double(min(max(canvas.columns, 0), GlyphCaps.canvas(for: canvas.form).columns))
            return value.isFinite ? min(max(value, -most), most).rounded() : 0
        case .row:
            let most = Double(min(max(canvas.rows, 0), GlyphCaps.canvas(for: canvas.form).rows))
            return value.isFinite ? min(max(value, -most), most).rounded() : 0
        case .turn, .tilt: return GlyphAngle.degrees(step: GlyphAngle.step(value))
        case .lightElevation: return GlyphAngle.degrees(step: step(value, of: .lightElevation))
        }
    }

    /// The follows of the entries `draws` shows, each asked once of the view's `GlyphFollowing` at the tick's seconds
    /// (R24), kept in the view for the frame's draws and its revision: a layer's values but a parts layer's `count`
    /// and `pick`, which its player asks; how its cloud is drawn; and a field's numbers that follow in the new form, but
    /// a waves field's `live`, which the moment works out with the flow (F7). A theme that follows no number asks none
    /// and keeps nothing.
    private func follow(_ state: ViewState, draws: [GlyphDraw], conditions: GlyphConditions, tick: Int) {
        state.onTheWay = false
        guard traits.follows else { return }
        var following = state.following ?? GlyphFollowing()
        let seconds = Double(tick) / Double(GlyphCaps.ticksASecond)
        var values: [Int: [GlyphFollowTarget: Double]] = [:], numbers: [Int: [String: Double]] = [:]
        var drawn: [Int: CloudDrawn] = [:], asked = 0, onTheWay = false
        for draw in draws where theme.stack.indices.contains(draw.entry) {
            switch theme.stack[draw.entry] {
            case .layer(let layer):
                var held: [GlyphFollowTarget: Double] = [:]
                var ownTurn: Double?
                for follow in layer.follows where follow.what != .count && follow.what != .pick {
                    // A target twice, which the reader refuses, is asked once: its first follow.
                    guard held[follow.what] == nil else { continue }
                    let value = following.value(
                        follow.follow, key: GlyphFollowing.key(entry: draw.entry, follow.what), conditions: conditions,
                        seconds: seconds)
                    held[follow.what] = Self.held(value, follow.what, canvas: theme.canvas)
                    if follow.what == .turn { ownTurn = value }
                    asked += 1
                    if !onTheWay {
                        let step = Self.stepSize(of: follow.what, points: clouds?.count[draw.entry] ?? 0)
                        onTheWay = Self.onTheWay(follow.follow, value: value, step: step, conditions: conditions)
                    }
                }
                // A parts layer's `count` and `pick` are asked by its player, whose revision changes with the parts
                // they show; a pulse among them still keeps the view going while it is over 0.
                for follow in layer.follows where follow.what == .count || follow.what == .pick {
                    if case .pulse = follow.follow.of, conditions.value(of: follow.follow.of) > 0 { onTheWay = true }
                }
                // A rider of a cloud that turns by a number turns by the step of the sum of the two numbers as they
                // are asked, so that the two cannot pass their steps apart (R4). The ridden's follow is asked by its
                // own key whether or not it shows. A ridden that turns by its camera's motion leaves the rider's own
                // turn stepped alone: the motion's angle is added unstepped when the cloud is seen.
                if let ridden = ridden[draw.entry], case .layer(let other) = theme.stack[ridden],
                    let turn = other.follows.first(where: { $0.what == .turn })
                {
                    let value = following.value(
                        turn.follow, key: GlyphFollowing.key(entry: ridden, .turn), conditions: conditions,
                        seconds: seconds)
                    held[.turn] = Self.held((ownTurn ?? 0) + value, .turn, canvas: theme.canvas)
                    asked += 1
                }
                guard !held.isEmpty else { continue }
                values[draw.entry] = held
                if layer.cloud != nil {
                    drawn[draw.entry] = CloudDrawn(
                        share: held[.points] ?? 1, front: held[.front] ?? 1, light: held[.light] ?? 1,
                        gloss: held[.gloss] ?? 1, pose: GlyphCloudPose(
                            turn: held[.turn], tilt: held[.tilt] ?? 0, elevation: held[.lightElevation]))
                }
            case .field(_, let field, _, let follows):
                var out: [String: Double] = [:]
                for (k, follow) in follows.enumerated() where follow.pair == nil && out[follow.param] == nil {
                    if case .waves = field, follow.param == "live" { continue }
                    let value = following.value(
                        follow.effective, key: Self.fieldKey(entry: draw.entry, k), conditions: conditions,
                        seconds: seconds)
                    out[follow.param] = GlyphFields.rounded(value)
                    asked += 1
                    if !onTheWay {
                        onTheWay = Self.onTheWay(
                            follow.effective, value: value, step: Self.fieldStep, conditions: conditions)
                    }
                }
                if !out.isEmpty { numbers[draw.entry] = out }
            }
        }
        state.following = following
        state.values = values
        state.fieldNumbers = numbers
        state.drawn = drawn
        state.followsAsked = asked
        state.onTheWay = onTheWay
    }

    /// While the question in the view's last frame is younger than `Director.sweep`, the time a wait keeps a man's
    /// alarm moving (`TabAgent.alarm(at:)`): a resting scene then moves for the question's first while. A wait is
    /// timed on the scene's day (`day`), another tab's beckon on the wall clock (`now`), as `AlarmMotion.read` does.
    public func alarmMoves(view: Int, now: Date, day: Date) -> Bool {
        guard let asked = views[view]?.asked else { return false }
        if let waited = asked.waited, day.timeIntervalSince(waited) < Director.sweep { return true }
        if let beckoned = asked.beckoned, now.timeIntervalSince(beckoned) < Director.sweep { return true }
        return false
    }

    /// When the frame's question was asked, each on its own clock. A question is what the theme's `asking` reads
    /// (`GlyphConditions`): the selected tab's wait, or another tab's beckon whose light asks or is urgent, timed from
    /// its `since` as `AlarmMotion.read` times a beckon's.
    struct Asked {
        var waited: Date?
        var beckoned: Date?
        init() {}
        init(_ signals: SceneSignals) {
            waited = signals.waiting == .asking ? signals.waitingSince : nil
            beckoned = signals.beckon.flatMap { $0.light == .asking || $0.light == .urgent ? $0.since : nil }
        }
    }

    /// A glyph scene grows with its window, so the text leaves it room by the window's height.
    public var scalesWithWindow: Bool { true }

    /// The scale `GlyphFit` picks for a view `height` points high with no text, wide enough that its width does not
    /// bind, on a screen of `pixelsPerPoint`: what a panel as high as another app's window is drawn at.
    public func scale(forHeight height: Double, pixelsPerPoint: Double) -> Double {
        // At the ceiling the core is this wide; one more point leaves the height alone to bind.
        let wide = Int((GlyphGrid.core.width * GlyphFit.ceiling).rounded(.up)) + 1
        let high = height.isFinite ? Int(max(0, height).rounded()) : 0
        return GlyphGrid(
            width: wide, height: high, textRight: nil, canvas: theme.canvas, pixelsPerPoint: pixelsPerPoint
        ).fit.scale
    }

    /// Whether the theme reads a number the agent layer's stamps move: it follows one in the new form, or one of its
    /// conditions asks one (`in:<number>:<from>:<to>`, or `stalled`, which turns by `quiet`; negated or not).
    public var readsNumbers: Bool {
        traits.follows || theme.stack.contains { entry in
            entry.when.contains { word in
                switch GlyphAtom.parse(word)?.atom {
                case .within?, .stalled?: return true
                default: return false
                }
            }
        }
    }

    /// `redraw` is called on the main thread when a density some view wants has landed, so a still window draws it
    /// at once.
    public func whenChanged(_ redraw: @escaping () -> Void) {
        densities.onLanded = redraw
    }

    /// The views this scene keeps a state for, for the tests.
    var viewsKept: Set<Int> { Set(views.keys) }

    public func viewClosed(_ view: Int) {
        views[view] = nil
        densities.viewClosed(view)
    }

    public func worldChanged() {
        momentIsStale = true
    }

    /// What the person's look sets per part of the day, as the engine last handed it; kept, though nothing a glyph
    /// scene draws reads it yet.
    public private(set) var tune: SceneTune?

    public func tuned(_ tune: SceneTune) {
        self.tune = tune
    }

    // MARK: What it shows

    /// What the theme's conditions read for a frame: the tick's world and the frame's signals.
    public func conditions(frame: SceneFrame) -> GlyphConditions {
        conditions(moment(for: frame), frame)
    }

    /// The layers and fields that showed in the view's last frame, clips playing left out.
    public func shown(view: Int) -> [String] { views[view]?.player.shown ?? [] }

    /// The clips playing in the view's last frame.
    public func playing(view: Int) -> [String] { views[view]?.player.playing ?? [] }

    /// What the view's last frame encoded; nil before its first frame.
    public func stats(view: Int) -> GlyphFrameStats? { views[view]?.stats }

    /// The view's state for a frame, as a moment's expectations read it: the atoms of the theme's conditions that hold
    /// for the frame (as `GlyphAtom` names them, with every `tool:<kind>` that holds), the wind as `wind:<m/s>`, each
    /// number as `number:<name>=<value>`, then `shows:<name>` for each layer and field that showed in the view's last
    /// frame and `playing:<name>` for each clip that played. Ask it after the frame's `revision`, which steps the view's
    /// player for the frame.
    public func state(view: Int, frame: SceneFrame) -> [String] {
        Self.state(conditions(frame: frame), shown: shown(view: view), playing: playing(view: view))
    }

    /// The view's state as of its last frame, as the app's `state` tells it; nil before its first frame. Read from what
    /// that frame kept, so it asks the world nothing and changes nothing. A frame that was drawn adds its fit, as
    /// `scale <n>` and `density <n>`, and a density its window wants that is being read adds `reading <n>`.
    public func state(view: Int) -> [String]? {
        guard let conditions = views[view]?.conditions else { return nil }
        let fit = views[view]?.stats.map { ["scale " + Self.number($0.scale), "density " + Self.number($0.density)] }
        let reading = densities.reading(for: view).map { ["reading " + Self.number($0)] }
        return Self.state(conditions, shown: shown(view: view), playing: playing(view: view)) + (fit ?? [])
            + (reading ?? [])
    }

    /// A scale or a density as the state gives it: up to three decimals, no trailing zeros (`2`, `1.5`, `1.167`).
    static func number(_ value: Double) -> String {
        let rounded = (value * 1000).rounded() / 1000
        guard rounded.isFinite else { return "0" }
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var text = String(format: "%.3f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        return text
    }

    /// The atoms `state` asks, in the order it gives them: every atom a theme's `when` may use but `windAtLeast:`.
    static let stateAtoms = [
        "asking", "urgent", "done", "working", "compacting", "agents", "beckon", "failed", "limited", "stalled", "planned",
    ]
        + ToolKind.allCases.map { "tool:\($0.rawValue)" }
        + ["day", "dark", "wet", "rain", "snow", "storm", "aurora", "fullMoon", "kpKnown"]
        + Satellite.allCases.map(\.rawValue)

    /// How the state gives the wind, which `windAtLeast:<m/s>` is read against.
    public static let windPrefix = "wind:"
    /// How the state gives a number, `number:<name>=<value>`, which `in:<number>:<from>:<to>` is read against.
    public static let numberPrefix = "number:"

    static func state(_ conditions: GlyphConditions, shown: [String], playing: [String]) -> [String] {
        let wind = (conditions.world.wind * 100).rounded() / 100
        let numbers = GlyphNumber.allCases.map { numberPrefix + $0.rawValue + "=" + number(conditions.number($0)) }
        return stateAtoms.filter { conditions.holds([$0]) } + [windPrefix + "\(wind)"] + numbers
            + shown.map { "shows:" + $0 } + playing.map { "playing:" + $0 }
    }

    /// The theme's own events and the share of the sky it sees go with the world and the signals, for the stamps of
    /// its events and its meteors.
    private func conditions(_ moment: Moment, _ frame: SceneFrame) -> GlyphConditions {
        GlyphConditions(world: moment.world, signals: frame.signals, at: moment.date, events: theme.events, sky: theme.sky)
    }

    /// The frame's tick: its seconds times 24, rounded down, the scene's one clock.
    static func tick(_ frame: SceneFrame) -> Int {
        let time = frame.time.isFinite ? min(max(frame.time, -1e12), 1e12) : 0
        return Int((time * Double(FrameSchedule.ticksPerSecond) + 1e-9).rounded(.down))
    }

    /// The snapshot for a frame, made once a tick: a second window drawing the same tick takes the same one.
    private func moment(for frame: SceneFrame) -> Moment {
        let date = pinnedDate?() ?? frame.date
        let tick = Self.tick(frame)
        if !momentIsStale, let moment, moment.tick == tick,
            abs(moment.date.timeIntervalSince(date)) < 1 / Double(FrameSchedule.ticksPerSecond)
        {
            return moment
        }
        let snapshot = tracker.snapshot(world(), at: date, calendar: calendar, themeSchedules: [])
        let colours = theme.inks.colours(elevation: snapshot.sun.elevation, rising: snapshot.sun.azimuth < 180)
        var followed: [Int: [String: Double]] = [:], flowsNow: [Int: Double] = [:]
        for (i, entry) in theme.stack.enumerated() {
            guard case .field(_, let field, _, let follows) = entry else { continue }
            // Today's pairs, the world's alone, are the moment's; any other follow is a view's, but a waves field's
            // `live`, which follows only the world's numbers (F7) and moves the flow the scene sums.
            var numbers = GlyphFields.followed(
                follows.filter { $0.pair != nil }, wind: snapshot.wind, cover: snapshot.cover)
            if case .waves = field,
                let k = follows.firstIndex(where: { $0.pair == nil && $0.param == "live" })
            {
                let read = GlyphConditions(
                    world: snapshot, signals: frame.signals, at: date, events: theme.events, sky: theme.sky)
                numbers["live"] = GlyphFields.rounded(worldFollowing.value(
                    follows[k].effective, key: Self.fieldKey(entry: i, k), conditions: read,
                    seconds: Double(tick) / Double(GlyphCaps.ticksASecond)))
            }
            if !numbers.isEmpty { followed[i] = numbers }
            guard case .waves(let waves) = field else { continue }
            let live = numbers["live"] ?? waves.live
            // A tick before the last one (a restart, a step back) begins the sum again from the tick itself.
            let flow = flows[i].flatMap { tick >= $0.tick ? $0.flow + live * Double(tick - $0.tick) / 24 : nil }
                ?? live * Double(tick) / 24
            flows[i] = (tick, flow)
            flowsNow[i] = flow
        }
        let made = Moment(
            tick: tick, date: date, world: snapshot, colours: colours, followed: followed, flows: flowsNow)
        moment = made
        momentIsStale = false
        return made
    }

    /// The frame's grid on a screen of `pixelsPerPoint`: its window, its text's edge and the theme's canvas, in the
    /// density drawn (R6: the scale is a step of the density drawn).
    private func grid(for frame: SceneFrame, pixelsPerPoint: Double, drawn: Double) -> GlyphGrid {
        GlyphGrid(
            width: frame.width, height: frame.height, textRight: frame.textRight, inStrip: frame.inStrip,
            canvas: theme.canvas, pixelsPerPoint: pixelsPerPoint, drawn: drawn)
    }

    /// The density the frame's window wants on a screen of `pixelsPerPoint`: a screen canvas outside a strip the one
    /// it covers the view in (`GlyphFit.cover`), any other canvas the densest of its own not over the window's desired
    /// scale (Task 1), among those a density may be; the scene's own when the canvas lists none of them.
    private func wanted(_ frame: SceneFrame, pixelsPerPoint: Double) -> Double {
        let listed = theme.canvas.densities.filter { $0.isFinite && $0 >= 1 && $0 <= GlyphCaps.densest }
        guard !listed.isEmpty else { return density }
        if theme.canvas.form == .screen && !frame.inStrip {
            return GlyphFit.cover(
                width: Double(frame.width), height: Double(frame.height), canvas: theme.canvas,
                pixelsPerPoint: pixelsPerPoint
            ).density
        }
        let desired = GlyphFit.desired(
            width: Double(frame.width), height: Double(frame.height), textRight: frame.textRight)
        return GlyphFit.density(desired: desired, of: listed)
    }

    /// The density the frame's view draws (`GlyphDensities.choose`), the wanted one asked for.
    @discardableResult
    private func choose(_ frame: SceneFrame, pixelsPerPoint: Double) -> Double {
        densities.choose(view: frame.view, wanted: wanted(frame, pixelsPerPoint: pixelsPerPoint))?.number
            ?? densities.drawn(by: frame.view)
    }

    private func viewState(_ view: Int) -> ViewState {
        if let state = views[view] { return state }
        let state = ViewState(player: GlyphPlayer(theme: theme))
        views[view] = state
        return state
    }

    // MARK: The frame

    public func encodeFrame(queue: MTLCommandQueue, frame: SceneFrame, target: MTLTexture, timing: LayerTimer.Frame?)
        -> MTLCommandBuffer
    {
        guard let device, let first else { fatalError("GlyphScene: drawn before it was prepared") }
        guard let buffer = queue.makeCommandBuffer() else { fatalError("GlyphScene: the queue gave no command buffer") }
        buffer.label = "glyph frame"
        // A density read since the last frame is taken at the top of this one, never within it; the frame then
        // draws one density throughout.
        densities.drain()
        // The target's pixels a point, which the density a screen canvas wants is counted in.
        let pixels = Double(target.width) / Double(max(frame.width, 1))
        let drawing = densities.choose(view: frame.view, wanted: wanted(frame, pixelsPerPoint: pixels)) ?? first
        let traits = drawing.traits, pipelines = drawing.pipelines, cells = drawing.cells, runs = drawing.runs
        particlesWalked = 0
        let moment = moment(for: frame)
        let state = viewState(frame.view)
        let read = conditions(moment, frame)
        let draws = state.player.step(tick: moment.tick, conditions: read, still: frame.still)
        follow(state, draws: draws, conditions: read, tick: moment.tick)
        state.asked = Asked(frame.signals)
        state.conditions = read
        // Each field's followed numbers this frame: the moment's, and the view's in the new form over them.
        let followed = state.fieldNumbers.isEmpty
            ? moment.followed : moment.followed.merging(state.fieldNumbers) { $0.merging($1) { _, view in view } }
        let ink0 = moment.colours.first ?? RGB(r: 0, g: 0, b: 0)
        let clear = MTLClearColor(
            red: Double(ink0.r) / 255, green: Double(ink0.g) / 255, blue: Double(ink0.b) / 255, alpha: 1)

        // The grid once, for the target's pixels a point; every pass reads the window, the cell, the fade and the
        // pixels a theme point from it.
        state.pixels = pixels
        let grid = grid(for: frame, pixelsPerPoint: pixels, drawn: drawing.number)
        guard grid.columns > 0, grid.rows > 0 else {
            // No strip: ink 0 over the whole target and nothing else.
            _ = encodeMarks(
                nil, using: drawing, rich: false, frame: frame, tick: moment.tick, clear: clear, target: target,
                timing: timing, into: buffer)
            state.stats = GlyphFrameStats(passes: 1, richMarks: false, scale: grid.fit.scale, density: grid.fit.density)
            return buffer
        }
        // The rich marks pass draws the frame when an entry with a rich mark or a tile is drawn in it; particles are
        // not drawn in light mode.
        let rich = !traits.rich.isEmpty && draws.contains { draw in
            guard traits.rich.contains(draw.entry) else { return false }
            if frame.light, case .field(_, .particles, _, _) = theme.stack[draw.entry] { return false }
            return true
        }
        var passes = 0
        let textures = cellTextures(state, frame: frame, grid: grid, tones: drawing.tones, device: device)
        let inks = inkTexture(moment.colours, device: device)
        var place = LayerPlace(
            canvas: SIMD2(Int32(grid.canvasColumn), Int32(grid.canvasRow)),
            grid: SIMD2(Float(grid.columns), Float(grid.rows)))

        let span = Self.fadeSpan(grid)

        // A cloud's pose is that of the tick the frame's revision names: in coarse mode the even tick before it. Its
        // points, its gathered cells and its glow are all posed by it.
        let cloudTick = frame.coarse ? (moment.tick >> 1) << 1 : moment.tick

        // The clouds in characters that show and hold points, gathered into their cells before the cells' pass; the
        // first of them is laid in that pass at its place in the stack. Each point is drawn in its own material; a
        // theme without materials gathers nothing.
        var gathered: (first: Int, textures: GlyphGather.Textures)?
        if let gather, let clouds, let gatherTextures = textures.gather, !theme.materials.isEmpty {
            var showing: [GlyphGather.Cloud] = [], first: Int?
            // By the scene's own traits, as the free pass leaves them out by the scene's own theme.
            for draw in draws where self.traits.charClouds.contains(draw.entry) {
                guard let start = clouds.first[draw.entry], let count = clouds.count[draw.entry],
                    case .layer(let layer) = theme.stack[draw.entry], let cloud = layer.cloud, cloud.chars
                else { continue }
                if first == nil { first = draw.entry }
                let view = GlyphClouds.view(
                    of: cloud, canvas: theme.canvas, first: start, tick: cloudTick, still: frame.still,
                    pose: state.drawn[draw.entry]?.pose ?? GlyphCloudPose())
                showing.append(GlyphGather.Cloud(view: view, first: start, count: count))
            }
            if let first, gather.encode(
                showing, points: clouds.buffer, frame: Self.gridFrame(grid), inks: inks, textures: gatherTextures,
                timing: timing, into: buffer)
            {
                passes += 1
                gathered = (first, gatherTextures)
            }
        }

        // The clouds in tone that show and draw points, gathered to the tone grid after the clouds in characters (R7,
        // R10); the first of them is laid in the tone grid's pass at its place in the stack. Each holds its own drawn
        // share and front's strength in this view.
        var toneGathered: (first: Int, texture: MTLTexture)?
        var toneGatherEncoded = false
        var fronts: [(entry: Int, first: Int, count: Int, strength: Double, cloud: GlyphToneGather.Cloud)] = []
        if let toneGather, let tones, let clouds, let gatherTextures = textures.toneGather {
            var showing: [GlyphToneGather.Cloud] = [], first: Int?
            for draw in draws where self.traits.toneClouds.contains(draw.entry) {
                guard let start = clouds.first[draw.entry], let count = clouds.count[draw.entry],
                    case .layer(let layer) = theme.stack[draw.entry], let cloud = layer.cloud, cloud.tone
                else { continue }
                let shown = state.drawn[draw.entry] ?? CloudDrawn()
                let drawn = GlyphToneGather.share(count, shown.share)
                guard drawn > 0 else { continue }
                if first == nil { first = draw.entry }
                let front = min(max(cloud.front?.points ?? 0, 0), drawn)
                let strength = shown.front.isFinite ? min(max(shown.front, 0), 1) : 0
                let view = GlyphClouds.view(
                    of: cloud, canvas: theme.canvas, first: start, tick: cloudTick, still: frame.still, pose: shown.pose)
                let gathered = GlyphToneGather.Cloud(
                    view: view, first: start, drawn: drawn, front: front,
                    lift: (cloud.front?.lift ?? 0) * strength, light: shown.light, gloss: shown.gloss)
                showing.append(gathered)
                if front > 0, cloud.front?.emit != nil {
                    fronts.append((draw.entry, start + drawn - front, front, strength, gathered))
                }
            }
            // The gather runs only when what it would gather differs from what its texture holds; otherwise the
            // texture's picture is laid as it stands, the same a fresh gather would write.
            let toneFrame = Self.toneFrame(grid, tone: theme.canvas.drawnTone)
            if let first {
                let key = GlyphToneGather.Key(
                    showing, frame: toneFrame, count: tones.surfaceCount, drawn: tones.drawnSurfaces)
                // A gather whose buffer failed left its texture holding anything: its key is forgotten before it is
                // matched, so this frame gathers again instead of laying it.
                if let failed = textures.failedGathers.take(), failed == textures.toneGatherKey {
                    textures.toneGatherKey = nil
                }
                if textures.toneGatherKey == key {
                    toneGathered = (first, gatherTextures.written)
                } else if toneGather.encode(
                    showing, points: clouds.buffer, frame: toneFrame, surfaces: tones.surfaces,
                    count: tones.surfaceCount, drawn: tones.drawnSurfaces, textures: gatherTextures, timing: timing,
                    into: buffer)
                {
                    passes += 1
                    toneGatherEncoded = true
                    toneGathered = (first, gatherTextures.written)
                    textures.toneGatherKey = key
                    // A buffer that fails is noted on the thread Metal calls back on, and the next frame drawn,
                    // whichever thread draws it, forgets the key if it is still this one (above).
                    let failedGathers = textures.failedGathers
                    buffer.addCompletedHandler { buffer in
                        if buffer.status != .completed { failedGathers.note(key) }
                    }
                } else {
                    textures.toneGatherKey = nil
                }
            } else {
                textures.toneGatherKey = nil
            }
        }

        // The tone grid's pass (R7): the plates of the tone stills and parts in the first frame at this size, then
        // every showing tone entry laid into the tone grid, in a frame where one shows; the toned image is drawn from it
        // in the marks' pass.
        var toned = GlyphTones.Encoded()
        // The tone layers' followed cover, lift and place (R24), and each mover's move in tone cells (R6).
        let laid = toneFollows(state, grid: grid)
        if let tones, let toneTextures = textures.tone, let toneLayers = drawing.tones {
            toned = tones.encodeGrid(
                draws, layers: toneLayers, textures: toneTextures, grid: grid, tone: theme.canvas.drawnTone,
                gathered: toneGathered, follows: laid.follows, timing: timing, into: buffer)
            passes += toned.passes
        }

        var drawnCells = (draws: 0, cells: 0)
        if !textures.platesDrawn {
            textures.platesDrawn = true
            passes += encodePlates(
                textures, place: place, using: drawing, drawn: &drawnCells, into: buffer)
        }

        // The toned image's place in the stack (R8): the first tone entry that shows, nil in a frame where none does.
        let split = toned.laid ? toned.first : nil
        // Whether this density's cells' pipelines write, a cell, whether what it holds stands after the toned image.
        let ordered = pipelines.marksAfter != nil
        if ordered, textures.after == nil {
            textures.after = Self.cellTexture(Self.afterFormat, "glyph after", grid: grid, device: device)
        }

        // 2. The cells.
        let pass = MTLRenderPassDescriptor()
        let cellTargets = [textures.ink, textures.ground, textures.mark]
            + (ordered ? [textures.after].compactMap { $0 } : [])
        for (i, texture) in cellTargets.enumerated() {
            pass.colorAttachments[i].texture = texture
            pass.colorAttachments[i].loadAction = .clear
            // The clear: ink 0 in every cell, no cell has a mark, and every cell stands before the toned image.
            pass.colorAttachments[i].clearColor = i < 2 ? clear : MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[i].storeAction = .store
        }
        timing?.sample(pass, layer: 0)
        if let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) {
            passes += 1
            encoder.label = "glyph cells"
            encoder.setVertexBuffer(cells, offset: 0, index: 0)
            encoder.setVertexBytes(&place, length: MemoryLayout<LayerPlace>.stride, index: 1)
            // The tile whose origin the place bound holds.
            var origin = SIMD2<Int32>.zero
            encoder.setFragmentTexture(inks, index: 0)
            // Particles drawn over the layers, by stack index, after them.
            var over: [Int] = []
            // The word every draw of an entry writes, by the blend colour: after the toned image or before it.
            var word: Bool?
            func stand(_ entry: Int) {
                guard ordered else { return }
                let after = split.map { entry > $0 } ?? false
                guard after != word else { return }
                word = after
                let value = after ? 1.0 : 0.0
                encoder.setBlendColor(red: Float(value), green: 0, blue: 0, alpha: Float(value))
            }
            for draw in draws {
                stand(draw.entry)
                // 1. A field, in its place in the stack.
                if case .field(_, let field, _, _) = theme.stack[draw.entry] {
                    switch field {
                    case .waves(let waves):
                        GlyphFields.waves(
                            waves, flow: moment.flows[draw.entry] ?? 0, tick: moment.tick, grid: grid,
                            canvas: theme.canvas, into: &wavesUniforms)
                        encoder.setRenderPipelineState(pipelines.waves)
                        wavesUniforms.withUnsafeBytes {
                            encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0)
                        }
                        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                    case .tone(let tone):
                        // A field that writes tone is laid in the tone grid's pass, and writes no cell.
                        guard tone.toned == nil else { continue }
                        GlyphFields.tone(tone, grid: grid, into: &toneUniforms)
                        encoder.setRenderPipelineState(pipelines.tone)
                        toneUniforms.withUnsafeBytes {
                            encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0)
                        }
                        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                    case .particles(let particles):
                        // A free field's grains are the marks' pass's; light mode keeps its pace and lets the grid's
                        // particles go.
                        guard particles.free == nil, !frame.light else { continue }
                        if particles.over {
                            over.append(draw.entry)
                        } else {
                            encodeParticles(
                                particles, entry: draw.entry, moment: moment, followed: followed[draw.entry] ?? [:],
                                grid: grid, pipelines: pipelines, buffer: buffer, into: encoder)
                        }
                    }
                    continue
                }
                // The clouds in characters gathered, at the first one's place.
                if let gathered, draw.entry == gathered.first, let gather {
                    gather.encodeCells(textures: gathered.textures, into: encoder)
                    continue
                }
                // A free layer's marks are the marks' pass's; a cloud's points and a tone layer's tone cells are not cells.
                guard case .layer(let layer) = theme.stack[draw.entry], !layer.free, layer.cloud == nil, layer.tone == nil
                else { continue }
                // A layer's lights that lay, drawn after its shades and before its puts; nil for any other layer.
                let light = traits.lights.contains(draw.entry) ? pipelines.light : nil
                if layer.kind == .still, let plate = textures.plates[draw.entry] {
                    encoder.setFragmentTexture(plate, index: 1)
                    encoder.setRenderPipelineState(pipelines.plateShade)
                    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                    if light != nil, let plateLight = pipelines.plateLight {
                        encoder.setRenderPipelineState(plateLight)
                        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                    }
                    encoder.setRenderPipelineState(pipelines.platePut)
                    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                    continue
                }
                guard let frames = runs[draw.entry] else { continue }
                for index in draw.frames where frames.indices.contains(index) {
                    // Each tile's run with the tile's origin added to the layer's offset: a tile's shades, then its
                    // lights over them, and after every tile's shades every tile's puts.
                    for run in frames[index] {
                        if run.origin != origin {
                            origin = run.origin
                            var tile = place.tile(origin)
                            encoder.setVertexBytes(&tile, length: MemoryLayout<LayerPlace>.stride, index: 1)
                        }
                        encoder.setRenderPipelineState(run.shades ? pipelines.shade : pipelines.put)
                        encoder.drawPrimitives(type: .point, vertexStart: run.first, vertexCount: run.count)
                        drawnCells.draws += 1
                        drawnCells.cells += run.count
                        if run.shades, let light {
                            encoder.setRenderPipelineState(light)
                            encoder.drawPrimitives(type: .point, vertexStart: run.first, vertexCount: run.count)
                            drawnCells.draws += 1
                            drawnCells.cells += run.count
                        }
                    }
                }
            }
            for entry in over {
                guard case .field(_, .particles(let particles), _, _) = theme.stack[entry] else { continue }
                stand(entry)
                encodeParticles(
                    particles, entry: entry, moment: moment, followed: followed[entry] ?? [:], grid: grid,
                    pipelines: pipelines, buffer: buffer, into: encoder)
            }
            // The fade, over the columns that start left of the scene's area.
            // A screen canvas drawn over the whole view has no fade, and its cells may begin left of the view.
            let fading = grid.fade > 0
                ? min(grid.columns, max(0, Int(((grid.sceneLeft - grid.left) / grid.cellWidth).rounded(.up)))) : 0
            if fading > 0 {
                var fade = Fade(
                    ink0: SIMD4(Float(clear.red), Float(clear.green), Float(clear.blue), 1), span: span,
                    grid: SIMD4(Float(grid.columns), Float(grid.rows), 0, 0))
                encoder.setScissorRect(MTLScissorRect(x: 0, y: 0, width: fading, height: grid.rows))
                encoder.setRenderPipelineState(pipelines.fade)
                encoder.setFragmentBytes(&fade, length: MemoryLayout<Fade>.stride, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            }
            encoder.endEncoding()
        }

        // Each showing free field's numbers for the frame, which its grains' draws and their glow read.
        var grains: [Int: GlyphFields.GrainUniforms] = [:]
        for draw in draws where traits.grains.contains(draw.entry) {
            guard case .field(_, .particles(let field), _, _) = theme.stack[draw.entry] else { continue }
            let followed = followed[draw.entry] ?? [:]
            // Bounded before it is made a whole number, to its canvas's cap, which grows with a screen canvas's area
            // as the reader's does (R12).
            let canvasArea = GlyphCaps.area(of: theme.canvas)
            let count = followed["count"].flatMap {
                $0.isFinite ? Int(min(max($0, 0), Double(GlyphCaps.grains(area: canvasArea))).rounded()) : nil
            } ?? field.count
            grains[draw.entry] = GlyphFields.grains(
                field, count: count, speed: followed["velocity"] ?? 1, salt: draw.entry, tick: moment.tick, grid: grid,
                light: frame.light, canvasArea: canvasArea)
        }

        // The glow, in a frame where an entry that feeds it shows, where the tone grid was laid in a theme whose
        // surfaces feed it, or where a cloud in tone whose front feeds it was gathered; its lit ink and ground are what
        // the marks read, and its light what the toned image takes.
        var glowPasses = 0, toneEmits = 0
        var lit: Lit?
        let fromTone = toned.laid && !(drawing.light?.toneReaches.isEmpty ?? true)
        if let light = drawing.light,
            fromTone || !fronts.isEmpty || draws.contains(where: { traits.emitters.contains($0.entry) })
        {
            let lightTextures = textures.light ?? light.textures(
                columns: grid.columns, rows: grid.rows, cellWidth: grid.cellWidth, cellHeight: grid.cellHeight,
                device: device)
            textures.light = lightTextures
            glowPasses = light.encode(
                into: buffer, textures: lightTextures, ink: textures.ink, ground: textures.ground, inks: inks,
                span: span, timing: timing
            ) { emitter in
                encodeEmitters(
                    draws, grains: grains, textures: textures, place: place, using: drawing, grid: grid, frame: frame,
                    tick: cloudTick, state: state, into: emitter)
                // The fronts of the clouds in tone, each fed as a cloud's shining points are, at its emit times the
                // front's strength, in its surfaces' ramp inks at the tone the gather gave its points (R10, F3).
                if let clouds, let tones {
                    for front in fronts {
                        guard case .layer(let layer) = theme.stack[front.entry], let emit = layer.cloud?.front?.emit
                        else { continue }
                        let fed = Self.emit(emit, times: front.strength * (state.values[front.entry]?[.emit] ?? 1))
                        emitter.front(
                            front.cloud.view, frame: Self.gridFrame(grid), points: clouds.buffer, first: front.first,
                            count: front.count, emit: fed,
                            draw: GlyphToneGather.draw(
                                front.cloud, count: tones.surfaceCount, drawn: tones.drawnSurfaces),
                            surfaces: tones.surfaces)
                    }
                }
                // The tone grid a surface feeds the glow from, after the cells' emitters (R9).
                if fromTone, let tones, let toneTextures = textures.tone {
                    // Scaled records past what `setFragmentBytes` takes, as 37 surfaces and more make them, are lent
                    // a buffer of the frame's own instead.
                    var scaled = scaledSurfaces(state, draws: draws, tones: tones, layers: drawing.tones)
                    var surfaces = tones.surfaces
                    if let words = scaled, words.count * MemoryLayout<UInt32>.stride > PlaceBuffers.bytesLimit,
                        let lent = words.withUnsafeBytes({ placeBuffers.lend($0, device: device, until: buffer) })
                    {
                        surfaces = lent
                        scaled = nil
                    }
                    toneEmits = emitter.tone(
                        toneTextures, surfaces: surfaces, scaled: scaled, count: tones.surfaceCount,
                        tone: theme.canvas.drawnTone)
                }
            }
            lit = Lit(light: light, textures: lightTextures)
        }

        // 3. The marks, the free draws before the toned image, the image, the marks of the cells after it and the free
        // draws after it (R7, R8). With no tone entry showing, the marks and every free draw, and nothing of tone.
        let image = split.flatMap { first in textures.tone.map { (textures: $0, first: first) } }
        let cellsAfter = image.map { image in
            ordered && draws.contains { $0.entry > image.first && writesCells($0.entry, light: frame.light) }
        } ?? false
        let marked = encodeMarks(
            textures, using: drawing, lit: lit, rich: rich, draws: draws, grains: grains,
            written: gathered.map { ($0.first, $0.textures.body) }, toned: image, cellsAfter: cellsAfter,
            movers: GlyphTones.movers(laid.moves, grid: grid, tone: theme.canvas.drawnTone), drawn: state.drawn,
            frame: frame, tick: cloudTick, clear: clear, inks: inks, target: target, timing: timing, into: buffer)
        state.stats = GlyphFrameStats(
            passes: passes + glowPasses + 1, richMarks: rich, glowPasses: glowPasses,
            lightTextures: textures.light != nil, freeDraws: marked.free, cloudDraws: marked.clouds,
            scale: grid.fit.scale, density: grid.fit.density, cellDraws: drawnCells.draws, cellsDrawn: drawnCells.cells,
            characters: marked.characters, gathers: gathered == nil ? 0 : 1, tonePasses: toned.laid ? 1 : 0,
            toneCells: toned.cells, toneTextures: textures.tone != nil, toneEmits: toneEmits,
            marksAfter: marked.after ? 1 : 0, afterTexture: textures.after != nil,
            toneGathers: toneGathered == nil ? 0 : 1, toneGatherTextures: textures.toneGather != nil,
            toneGathered: toneGatherEncoded, follows: state.followsAsked, particles: particlesWalked)
        return buffer
    }

    /// `emit` with its strength times `times`, held to `GlyphCaps.emitStrength` (R24); nil stays nil.
    static func emit(_ emit: GlyphEmit?, times: Double) -> GlyphEmit? {
        guard let emit else { return nil }
        guard times != 1 else { return emit }
        let range = GlyphCaps.emitStrength
        let strength = emit.strength * (times.isFinite ? max(times, 0) : 0)
        return GlyphEmit(
            strength: strength.isFinite ? min(max(strength, 0), range.upperBound) : 0, reach: emit.reach)
    }

    /// How the view's tone layers are laid this frame by the numbers they follow (R24), by stack index, and each
    /// mover's move in tone cells, mover k + 1 at k (R6): a move of so many of the theme's cells is that many times the
    /// density drawn's cells a theme cell and the canvas's tone, rounded to a whole tone cell. Empty for a theme that
    /// follows nothing.
    private func toneFollows(_ state: ViewState, grid: GlyphGrid)
        -> (follows: [Int: GlyphTones.Follow], moves: [SIMD2<Int32>])
    {
        guard traits.tone, !state.values.isEmpty else { return ([:], []) }
        var follows: [Int: GlyphTones.Follow] = [:]
        var moves = [SIMD2<Int32>](repeating: .zero, count: traits.movedToneLayers.count)
        let cells = (grid.fit.density.isFinite ? grid.fit.density : 1) * Double(theme.canvas.drawnTone)
        func toneCells(_ value: Double?) -> Int32 {
            let n = (value ?? 0) * cells
            return n.isFinite ? Int32(min(max(n, -1e6), 1e6).rounded()) : 0
        }
        for (entry, held) in state.values {
            var follow = GlyphTones.Follow()
            if let cover = held[.cover] { follow.cover = cover }
            if let lift = held[.lift] { follow.lift = lift }
            if let k = traits.movedToneLayers.firstIndex(of: entry) {
                follow.move = SIMD2(toneCells(held[.column]), toneCells(held[.row]))
                follow.mover = UInt32(k + 1)
                moves[k] = follow.move
            }
            if follow != GlyphTones.Follow() { follows[entry] = follow }
        }
        return (follows, moves)
    }

    /// The tone's surfaces' records with each strength an `emit` follow of a showing tone layer scales (F4): every
    /// surface that layer's cells name, its strength times the follow's value, held to `GlyphCaps.emitStrength`; nil
    /// when no showing tone layer's emit follows a number, so the surfaces' buffer is read as it stands.
    private func scaledSurfaces(
        _ state: ViewState, draws: [GlyphDraw], tones: GlyphTones, layers: GlyphTones.Layers?
    ) -> [UInt32]? {
        guard !state.values.isEmpty, let layers else { return nil }
        var records: [UInt32]?
        for draw in draws {
            guard let times = state.values[draw.entry]?[.emit], let layer = layers.layers[draw.entry] else { continue }
            var words = records ?? tones.records
            for k in 0..<min(tones.surfaceCount, GlyphCaps.surfaces) where layer.surfaces >> UInt64(k) & 1 == 1 {
                let at = k * GlyphTones.recordWords + 7
                guard at < words.count else { continue }
                let strength = Double(Float(bitPattern: words[at])) * times
                let held = strength.isFinite ? min(max(strength, 0), GlyphCaps.emitStrength.upperBound) : 0
                words[at] = Float(held).bitPattern
            }
            records = words
        }
        return records
    }

    /// Whether an entry writes cells when it shows: a layer of cells, a field of marks in the grid, a cloud in
    /// characters. A free layer, a free field, a cloud of points, a tone layer, a tone field that writes tone and, in
    /// light mode, a particles field write none.
    private func writesCells(_ entry: Int, light: Bool) -> Bool {
        switch theme.stack[entry] {
        case .field(_, .particles(let particles), _, _): return particles.free == nil && !light
        case .field(_, .tone(let tone), _, _): return tone.toned == nil
        case .field: return true
        case .layer(let layer):
            if let cloud = layer.cloud { return cloud.chars }
            return !layer.free && layer.tone == nil
        }
    }

    /// The grid as the glow's emit pass and the gather hold it, a cloud's point found in its cell by it: the canvas's
    /// right edge (`GlyphGrid.canvasRight`, a strip's the window's) and top in the theme's points, the grid's size in
    /// cells and its top-left in the theme's points, and a cell's sides.
    static func gridFrame(_ grid: GlyphGrid) -> GlyphFreeFrame {
        let canvasTop = grid.top + Double(grid.canvasRow) * grid.cellHeight
        return GlyphFreeFrame(
            place: SIMD4(0, 0, 0, Float(grid.cellHeight)),
            span: SIMD4(Float(grid.canvasRight), 0, 0, Float(canvasTop)),
            target: SIMD4(Float(grid.columns), Float(grid.rows), Float(grid.left), Float(grid.top)),
            look: SIMD4(0, 0, 0, Float(grid.cellWidth)), salt: .zero)
    }

    /// The tone grid as the gather to tone holds it, as `gridFrame` holds the grid: `tone` tone cells a cell's side, so
    /// the grid's size is `tone` times its cells' and a tone cell's sides a `tone`th of a cell's.
    static func toneFrame(_ grid: GlyphGrid, tone: Int) -> GlyphFreeFrame {
        var frame = gridFrame(grid)
        let tone = Float(max(tone, 1))
        frame.target.x *= tone
        frame.target.y *= tone
        frame.look.w /= tone
        frame.place.w /= tone
        return frame
    }

    /// Each showing entry that feeds the glow drawn again into the glow's emit pass: a still from its plate, a loop's
    /// or clip's frames as points, as the cells' pass draws them, a free field's grains by its frame's numbers, and a
    /// cloud's shining points posed at `tick`, as the marks' pass poses them.
    private func encodeEmitters(
        _ draws: [GlyphDraw], grains: [Int: GlyphFields.GrainUniforms], textures: CellTextures,
        place: LayerPlace, using drawing: GlyphDensity, grid: GlyphGrid, frame: SceneFrame, tick: Int,
        state: ViewState, into emitter: GlyphLight.Emitter
    ) {
        let traits = drawing.traits, runs = drawing.runs
        emitter.encoder.setVertexBuffer(drawing.cells, offset: 0, index: 0)
        var bound = place
        emitter.encoder.setVertexBytes(&bound, length: MemoryLayout<LayerPlace>.stride, index: 1)
        var origin = SIMD2<Int32>.zero
        for draw in draws where traits.emitters.contains(draw.entry) {
            // What a number makes of the entry's emit this frame (R24): 1 until one follows it.
            let times = state.values[draw.entry]?[.emit] ?? 1
            if let clouds, let first = clouds.first[draw.entry], case .layer(let layer) = theme.stack[draw.entry],
                let cloud = layer.cloud
            {
                let held = Self.gridFrame(grid)
                let view = GlyphClouds.view(
                    of: cloud, canvas: theme.canvas, first: first, tick: tick, still: frame.still,
                    pose: state.drawn[draw.entry]?.pose ?? GlyphCloudPose())
                // Its shining points among the share of its points drawn.
                let drawnPoints = GlyphToneGather.share(clouds.count[draw.entry] ?? 0, state.drawn[draw.entry]?.share ?? 1)
                emitter.cloud(
                    view, frame: held, points: clouds.buffer, first: first,
                    count: min(clouds.shining(cloud, entry: draw.entry), drawnPoints),
                    emit: Self.emit(layer.emit, times: times))
                continue
            }
            if case .field(_, .particles(let field), _, _) = theme.stack[draw.entry], let uniforms = grains[draw.entry] {
                emitter.grains(uniforms, emit: field.free?.glow)
                continue
            }
            guard case .layer(let layer) = theme.stack[draw.entry] else { continue }
            if layer.kind == .still, let plate = textures.plates[draw.entry] {
                emitter.plate(plate, emit: Self.emit(layer.emit, times: times))
                continue
            }
            guard let frames = runs[draw.entry] else { continue }
            for index in draw.frames where frames.indices.contains(index) {
                // A tile's shades and puts in one draw where they lie end to end, as in a frame of one tile.
                for run in Self.joined(frames[index]) {
                    if run.origin != origin {
                        origin = run.origin
                        var tile = place.tile(origin)
                        emitter.encoder.setVertexBytes(&tile, length: MemoryLayout<LayerPlace>.stride, index: 1)
                    }
                    emitter.points(first: run.first, count: run.count, emit: Self.emit(layer.emit, times: times))
                }
            }
        }
    }

    /// A particles field's points into the cells' pass: its count and speed as the world moves them, each particle's
    /// cell from its number and the tick. Its places go to the shader as bytes up to 4 KiB and past it in a buffer
    /// lent until `buffer` completes.
    private func encodeParticles(
        _ field: GlyphParticles, entry: Int, moment: Moment, followed: [String: Double], grid: GlyphGrid,
        pipelines: Pipelines, buffer: MTLCommandBuffer, into encoder: MTLRenderCommandEncoder
    ) {
        // Bounded to its canvas's cap before it is made a whole number; the walk bounds it again to the density's.
        let area = GlyphCaps.area(of: theme.canvas)
        let count = followed["count"].flatMap {
            $0.isFinite ? Int(min(max($0, 0), Double(GlyphCaps.particles(at: 1, area: area))).rounded()) : nil
        } ?? field.count
        particlesWalked += GlyphFields.walked(count: count, density: grid.fit.density, area: area)
        if field.animated, let pipeline = pipelines.particlesLook {
            encodeParticlePoints(
                field, count: count, speed: followed["velocity"] ?? 1, entry: entry, moment: moment, grid: grid,
                area: area, pipeline: pipeline, buffer: buffer, into: encoder)
            return
        }
        GlyphFields.particles(
            field, count: count, speed: followed["velocity"] ?? 1, salt: entry, tick: moment.tick, grid: grid,
            area: area, into: &particlePlaces)
        guard !particlePlaces.isEmpty else { return }
        var look = GlyphFields.particleLook(field, grid: grid)
        encoder.setRenderPipelineState(pipelines.particles)
        let bound = particlePlaces.withUnsafeBytes { bindPlaces($0, index: 2, encoder: encoder, buffer: buffer) }
        guard bound else { return }
        encoder.setVertexBytes(&look, length: MemoryLayout<GlyphFields.ParticleLook>.stride, index: 3)
        encoder.setFragmentBytes(&look, length: MemoryLayout<GlyphFields.ParticleLook>.stride, index: 0)
        encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: particlePlaces.count)
    }

    /// A particles field that fades, trails, turns or sways into the cells' pass: a point a place, its ink laid over by
    /// how much it shows.
    private func encodeParticlePoints(
        _ field: GlyphParticles, count: Int, speed: Double, entry: Int, moment: Moment, grid: GlyphGrid, area: Double,
        pipeline: MTLRenderPipelineState, buffer: MTLCommandBuffer, into encoder: MTLRenderCommandEncoder
    ) {
        GlyphFields.particlePoints(
            field, count: count, speed: speed, salt: entry, tick: moment.tick, grid: grid, area: area,
            into: &particlePoints)
        guard !particlePoints.isEmpty else { return }
        var look = GlyphFields.particleLook(field, grid: grid)
        encoder.setRenderPipelineState(pipeline)
        // Up to 4 KiB as bytes; a longer tail's points in a buffer kept between frames.
        let bound = particlePoints.withUnsafeBytes { bindPlaces($0, index: 2, encoder: encoder, buffer: buffer) }
        guard bound else { return }
        encoder.setVertexBytes(&look, length: MemoryLayout<GlyphFields.ParticleLook>.stride, index: 3)
        encoder.setFragmentBytes(&look, length: MemoryLayout<GlyphFields.ParticleLook>.stride, index: 0)
        encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: particlePoints.count)
    }

    /// The view's cell textures for this size, text edge and fit: those it has, or new ones whose plates are drawn in
    /// this frame.
    private func cellTextures(
        _ state: ViewState, frame: SceneFrame, grid: GlyphGrid, tones toneLayers: GlyphTones.Layers?, device: MTLDevice
    ) -> CellTextures {
        if let made = state.cells, made.width == frame.width, made.height == frame.height,
            made.textRight == frame.textRight, made.grid == grid
        {
            return made
        }
        func texture(_ format: MTLPixelFormat, _ label: String) -> MTLTexture {
            Self.cellTexture(format, label, grid: grid, device: device)
        }
        var plates: [Int: MTLTexture] = [:]
        for (i, entry) in theme.stack.enumerated() {
            if case .layer(let layer) = entry, layer.kind == .still, !layer.free, layer.cloud == nil, layer.tone == nil,
                !layer.frames.isEmpty
            {
                plates[i] = texture(.rg32Uint, "glyph plate \(layer.name)")
            }
        }
        let made = CellTextures(
            width: frame.width, height: frame.height, textRight: frame.textRight, grid: grid,
            ink: texture(.rgba8Unorm, "glyph ink"), ground: texture(.rgba8Unorm, "glyph ground"),
            mark: texture(.rgba8Unorm, "glyph mark"), plates: plates,
            gather: gather.map { _ in GlyphGather.textures(columns: grid.columns, rows: grid.rows, device: device) },
            tone: tones.map { _ in
                GlyphTones.textures(
                    columns: grid.columns, rows: grid.rows, tone: theme.canvas.drawnTone,
                    canvas: (theme.canvas.columns(at: grid.fit.density), theme.canvas.rows(at: grid.fit.density)),
                    density: grid.fit.density, layers: toneLayers, theme: theme, device: device)
            },
            toneGather: toneGather.map { _ in
                // A tone cell a texel, at most a texture's side, as the tone grid's textures are held.
                GlyphToneGather.textures(
                    columns: min(grid.columns * theme.canvas.drawnTone, 16_384),
                    rows: min(grid.rows * theme.canvas.drawnTone, 16_384), device: device)
            })
        state.cells = made
        return made
    }

    /// A texture of one texel a cell of `grid`, drawn into and read by the passes.
    private static func cellTexture(_ format: MTLPixelFormat, _ label: String, grid: GlyphGrid, device: MTLDevice)
        -> MTLTexture
    {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format, width: grid.columns, height: grid.rows, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        guard let made = device.makeTexture(descriptor: descriptor) else {
            fatalError("GlyphScene: no \(grid.columns) × \(grid.rows) \(label) texture")
        }
        made.label = label
        return made
    }

    /// The inks' colours as a `count × 1` texture, made anew when the rounded colours change, so a frame still in the
    /// air keeps the one it was encoded with.
    private func inkTexture(_ colours: [RGB], device: MTLDevice) -> MTLTexture {
        if let inks, inks.colours == colours { return inks.texture }
        let count = max(colours.count, 1)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: count, height: 1, mipmapped: false)
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            fatalError("GlyphScene: no texture for \(count) inks")
        }
        texture.label = "glyph inks"
        var bytes = [UInt8](repeating: 0, count: count * 4)
        for (i, colour) in colours.enumerated() {
            bytes[i * 4] = colour.r
            bytes[i * 4 + 1] = colour.g
            bytes[i * 4 + 2] = colour.b
            bytes[i * 4 + 3] = 255
        }
        texture.replace(region: MTLRegionMake2D(0, 0, count, 1), mipmapLevel: 0, withBytes: bytes, bytesPerRow: count * 4)
        inks = (colours, texture)
        return texture
    }

    /// A frame's runs with each run that begins where the one before it ends, in the same tile, joined to it.
    static func joined(_ runs: [Run]) -> [Run] {
        var out: [Run] = []
        for run in runs {
            if let last = out.last, last.origin == run.origin, last.first + last.count == run.first {
                out[out.count - 1] = Run(
                    origin: last.origin, first: last.first, count: last.count + run.count, shades: last.shades)
            } else {
                out.append(run)
            }
        }
        return out
    }

    /// Each still layer's one frame into its plate, a point a cell, each tile with its origin added to the layer's
    /// offset; how many passes it encoded, its draws and cells counted into `drawn`.
    private func encodePlates(
        _ textures: CellTextures, place: LayerPlace, using drawing: GlyphDensity,
        drawn: inout (draws: Int, cells: Int), into buffer: MTLCommandBuffer
    ) -> Int {
        let cells = drawing.cells, pipeline = drawing.pipelines.plate, runs = drawing.runs
        var passes = 0
        for (entry, plate) in textures.plates.sorted(by: { $0.key < $1.key }) {
            guard case .layer(let layer) = theme.stack[entry], let still = runs[entry]?.first else { continue }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = plate
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[0].storeAction = .store
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { continue }
            passes += 1
            encoder.label = "glyph plate \(layer.name)"
            let joined = Self.joined(still)
            if !joined.isEmpty {
                encoder.setRenderPipelineState(pipeline)
                encoder.setVertexBuffer(cells, offset: 0, index: 0)
            }
            for run in joined {
                var tile = place.tile(run.origin)
                encoder.setVertexBytes(&tile, length: MemoryLayout<LayerPlace>.stride, index: 1)
                encoder.drawPrimitives(type: .point, vertexStart: run.first, vertexCount: run.count)
                drawn.draws += 1
                drawn.cells += run.count
            }
            encoder.endEncoding()
        }
        return passes
    }

    /// A frame's glow, as the marks and the free marks read it.
    private struct Lit {
        let light: GlyphLight
        let textures: GlyphLight.Textures
    }

    /// The marks into the target, scissored to the grid's columns, by the rich marks pass when `rich`, from the
    /// glow's lit ink and ground when the frame has them; the rest is the pass's clear, ink 0. Without cells (no
    /// strip), the clear alone. Then, under the same scissor, each showing free layer's frame and each showing cloud:
    /// how many draws of each, and whether the marks were drawn a second time. `written` is the stack index of the
    /// frame's first showing cloud in characters and the gather's body, which hides the light that stands before it
    /// (R8); nil in a frame where nothing was gathered. `toned` is the view's tone grid and the toned image's place in
    /// the stack, in a frame where a tone entry shows (R8): the free draws before that place are drawn, then the image
    /// over them and the marks, then, with `cellsAfter`, the marks of the cells that stand after it, and then the free
    /// draws after it.
    private func encodeMarks(
        _ textures: CellTextures?, using drawing: GlyphDensity, lit: Lit? = nil, rich: Bool, draws: [GlyphDraw] = [],
        grains: [Int: GlyphFields.GrainUniforms] = [:], written: (first: Int, body: MTLTexture)? = nil,
        toned: (textures: GlyphTones.Textures, first: Int)? = nil, cellsAfter: Bool = false,
        movers: [SIMD2<Int32>] = [], drawn: [Int: CloudDrawn] = [:], frame: SceneFrame,
        tick: Int, clear: MTLClearColor, inks: MTLTexture? = nil, target: MTLTexture,
        timing: LayerTimer.Frame?, into buffer: MTLCommandBuffer
    ) -> (free: Int, clouds: Int, characters: Bool, after: Bool) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = clear
        pass.colorAttachments[0].storeAction = .store
        timing?.sample(pass, layer: -1)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return (0, 0, false, false) }
        encoder.label = "glyph marks"
        defer { encoder.endEncoding() }
        let pipelines = drawing.pipelines
        guard let textures else {
            timing?.drewNothing(-1)
            return (0, 0, false, false)
        }
        let grid = textures.grid
        // Target pixels a theme point.
        let scale = grid.fit.pixelsPerPoint * grid.fit.scale
        let left = grid.left * scale
        let x0 = min(max(Int((left + 1e-6).rounded(.down)), 0), target.width)
        guard x0 < target.width else { return (0, 0, false, false) }
        let marksScissor = MTLScissorRect(x: x0, y: 0, width: target.width - x0, height: target.height)
        encoder.setScissorRect(marksScissor)
        // The characters' level, worked out only for a scene that holds them.
        let level = characters == nil ? 0 : Self.characterLevel(cell: theme.canvas.cell, across: grid.cellWidth * scale)
        var marks = Marks(
            place: SIMD4(
                Float(left), Float(grid.top * scale), Float(grid.cellWidth * scale), Float(grid.cellHeight * scale)),
            grid: SIMD4(Float(grid.columns), Float(grid.rows), Float(scale), Float(level)))
        // The marks' draw: every cell, or with `after` those that stand after the toned image alone.
        func drawMarks(_ pipeline: MTLRenderPipelineState, after: MTLTexture? = nil) {
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&marks, length: MemoryLayout<Marks>.stride, index: 0)
            encoder.setFragmentTexture(lit?.textures.ink ?? textures.ink, index: 0)
            encoder.setFragmentTexture(lit?.textures.ground ?? textures.ground, index: 1)
            encoder.setFragmentTexture(textures.mark, index: 2)
            // The characters, which every density's marks were made to take when the scene holds them.
            if let characters { encoder.setFragmentTexture(characters, index: 3) }
            if let after { encoder.setFragmentTexture(after, index: 4) }
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        drawMarks(rich ? pipelines.marksRich ?? pipelines.marks : pipelines.marks)
        let bound = characters != nil
        // A cloud in characters is the cells' and one in tone the tone grid's: neither draws anything here.
        let showsCloud = clouds.map { clouds in
            draws.contains { draw in
                guard clouds.first[draw.entry] != nil, case .layer(let layer) = theme.stack[draw.entry] else {
                    return false
                }
                return layer.cloud.map { !$0.chars && !$0.tone } ?? false
            }
        } ?? false
        // A free mark or a cloud's point is weighed by the fade at its centre, but its quad reaches further: nothing of
        // it is drawn left of where the fade begins, 160 screen points left of the scene's area at every scale.
        // Counted back from the theme's points, where 1 350 px may come out as 1 349.999…: a millionth of a pixel is
        // let go before it is rounded down.
        let fadeStart = Int((max(0, grid.sceneLeft - grid.fade) * scale + 1e-6).rounded(.down))
        let xFree = min(max(x0, fadeStart), target.width)
        let freeShows = (freeMarks != nil || !grains.isEmpty || showsCloud) && inks != nil && xFree < target.width
        // The free draws of `shown`, under their own scissor.
        func drawFree(_ shown: [GlyphDraw]) -> (free: Int, clouds: Int) {
            guard freeShows, let inks, !shown.isEmpty else { return (0, 0) }
            encoder.setScissorRect(MTLScissorRect(x: xFree, y: 0, width: target.width - xFree, height: target.height))
            return encodeFree(
                shown, records: freeMarks, grains: grains, lit: lit, written: written, pipelines: pipelines,
                cloudsLit: drawing.cloudsLit, drawn: drawn, grid: grid, frame: frame, tick: tick, scale: scale,
                inks: inks, target: target, into: encoder)
        }
        guard let toned, let tones, let inks else {
            let free = drawFree(draws)
            return (free.free, free.clouds, bound, false)
        }
        // The free draws before the toned image's place, hidden by it where it shows tone (R8).
        let before = drawFree(draws.filter { $0.entry < toned.first })
        encoder.setScissorRect(marksScissor)
        tones.encodeImage(
            textures: toned.textures, grid: grid, tone: theme.canvas.drawnTone, inks: inks,
            glow: lit.map { ($0.light.glow, $0.textures) }, movers: movers, into: encoder)
        // The cells that stand after it, drawn whole over it, their ground with them.
        var again = false
        if cellsAfter, let after = textures.after,
            let pipeline = rich ? pipelines.marksRichAfter ?? pipelines.marksAfter : pipelines.marksAfter
        {
            drawMarks(pipeline, after: after)
            again = true
        }
        let afterFree = drawFree(draws.filter { $0.entry > toned.first })
        return (before.free + afterFree.free, before.clouds + afterFree.clouds, bound, again)
    }

    /// The characters' level a cell of `across` target pixels samples: the log2 of their largest level's width (drawn
    /// for `cell`, density 1's) over the cell's pixels, so a cell as many pixels across as a level is that level texel
    /// for pixel; held to the levels the images have, and to the largest for anything not finite.
    static func characterLevel(cell: GlyphCellSize, across: Double) -> Double {
        let largest = Double(GlyphChars.side(of: cell, level: 0).width)
        guard across.isFinite, across > 0 else { return 0 }
        let level = log2(largest / across)
        return level.isFinite ? min(max(level, 0), Double(GlyphChars.levels - 1)) : 0
    }

    /// Each showing free layer's frame that holds marks, one instanced draw of a four-vertex strip a mark, each
    /// showing free field with grains to draw, one instanced draw of a strip a grain at each place of its tail, and
    /// each showing cloud, one instanced draw of a strip a point, in stack order; read lit by the frame's glow when it
    /// has one, and hidden where the written lies when they stand before it (`written`, R8). How many free draws and
    /// cloud draws it encoded.
    private func encodeFree(
        _ draws: [GlyphDraw], records: MTLBuffer?, grains: [Int: GlyphFields.GrainUniforms], lit: Lit?,
        written: (first: Int, body: MTLTexture)?, pipelines: Pipelines, cloudsLit: MTLRenderPipelineState?,
        drawn: [Int: CloudDrawn], grid: GlyphGrid, frame: SceneFrame, tick: Int, scale: Double, inks: MTLTexture,
        target: MTLTexture, into encoder: MTLRenderCommandEncoder
    ) -> (free: Int, clouds: Int) {
        // The canvas's right edge in the theme's points: a strip's is the window's, a screen's where its last column
        // ends.
        let width = grid.canvasRight
        // A free mark's record: eight bytes in a strip, twelve in a screen (R11); the shader is told its words.
        let markBytes = GlyphFreeMark.bytes(for: theme.canvas.form)
        let canvasTop = grid.top + Double(grid.canvasRow) * grid.cellHeight
        let glow = lit?.light.glow
        var uniforms = GlyphFreeFrame(
            place: SIMD4(Float(width * scale), Float(canvasTop * scale), Float(scale), Float(grid.cellHeight)),
            span: SIMD4(Float(width), Float(grid.sceneLeft - grid.fade), Float(grid.fade), Float(canvasTop)),
            target: SIMD4(Float(target.width), Float(target.height), Float(grid.left), Float(grid.top)),
            look: SIMD4(
                Float(glow?.near?.gain ?? 0), Float(glow?.wide?.gain ?? 0), Float(glow?.haze ?? 0),
                Float(grid.cellWidth)),
            salt: .zero)
        var count = 0, cloudCount = 0
        var current: MTLRenderPipelineState?
        // The gather's body, which every draw's fragment reads in a theme that hides, bound once over the marks'
        // cells at fragment texture 0; the marks' own draw is already encoded.
        if let written { encoder.setFragmentTexture(written.body, index: 0) }
        // Whether a draw stands before the written this frame, set before each draw binds the frame, so that no draw
        // keeps an earlier one's.
        func before(_ entry: Int) -> UInt32 { written.map { entry < $0.first ? 1 : 0 } ?? 0 }
        // The textures every free draw and every cloud reads, bound once.
        var bound = false
        func bind() {
            guard !bound else { return }
            encoder.setVertexTexture(inks, index: 0)
            if let lit {
                if let near = lit.textures.near { encoder.setVertexTexture(near.emit, index: 1) }
                if let wide = lit.textures.wide { encoder.setVertexTexture(wide.blurred, index: 2) }
            }
            bound = true
        }
        // The pipeline for a draw, lit in a frame with a glow.
        func use(_ plain: MTLRenderPipelineState, _ litPipeline: MTLRenderPipelineState?) {
            let pipeline = lit != nil ? litPipeline ?? plain : plain
            bind()
            if pipeline !== current {
                encoder.setRenderPipelineState(pipeline)
                current = pipeline
            }
        }
        for draw in draws {
            if let clouds, let first = clouds.first[draw.entry], case .layer(let layer) = theme.stack[draw.entry],
                let cloud = layer.cloud
            {
                // A cloud in characters was gathered into the cells, and one in tone to the tone grid.
                if cloud.chars || cloud.tone { continue }
                // A cloud sets its own pipeline and binds its points at vertex buffer index 0, where a free layer's
                // records are bound again before its next draw.
                bind()
                uniforms.salt.y = before(draw.entry)
                encoder.setVertexBytes(&uniforms, length: MemoryLayout<GlyphFreeFrame>.stride, index: 1)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<GlyphFreeFrame>.stride, index: 1)
                let shown = drawn[draw.entry] ?? CloudDrawn()
                let view = GlyphClouds.view(
                    of: cloud, canvas: theme.canvas, first: first, tick: tick, still: frame.still, pose: shown.pose)
                clouds.encode(
                    entry: draw.entry, view: view, lit: lit != nil, litPipeline: cloudsLit,
                    salt: UInt32(truncatingIfNeeded: draw.entry) &* 0x9E37_79B1, share: shown.share,
                    light: shown.light, into: encoder)
                current = nil
                cloudCount += 1
                continue
            }
            if var field = grains[draw.entry], let plain = pipelines.grain {
                guard field.instances > 0 else { continue }
                use(plain, pipelines.grainLit)
                uniforms.salt.y = before(draw.entry)
                encoder.setVertexBytes(&uniforms, length: MemoryLayout<GlyphFreeFrame>.stride, index: 1)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<GlyphFreeFrame>.stride, index: 1)
                encoder.setVertexBytes(&field, length: MemoryLayout<GlyphFields.GrainUniforms>.stride, index: 2)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: field.instances)
                count += 1
                continue
            }
            guard case .layer(let layer) = theme.stack[draw.entry], layer.free, let free = firstFree[draw.entry],
                let records, let plain = pipelines.free
            else { continue }
            let (base, held) = free
            for index in draw.frames where layer.frames.indices.contains(index) {
                let shown = layer.frames[index]
                // A frame made by hand may claim marks its layer does not hold; it draws those it does.
                let marks = min(shown.cells, held - shown.first)
                guard shown.first >= 0, marks > 0 else { continue }
                use(plain, pipelines.freeLit)
                uniforms.salt = SIMD4(
                    UInt32(truncatingIfNeeded: draw.entry) &* 0x9E37_79B1, before(draw.entry), UInt32(markBytes / 4), 0)
                encoder.setVertexBuffer(records, offset: (base + shown.first) * markBytes, index: 0)
                encoder.setVertexBytes(&uniforms, length: MemoryLayout<GlyphFreeFrame>.stride, index: 1)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<GlyphFreeFrame>.stride, index: 1)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: marks)
                count += 1
            }
        }
        return (count, cloudCount)
    }
}

extension GlyphScene {
    /// Where the fade begins and how wide it is, as the fade, the glow's lit pass and a free mark weigh a cell by it
    /// (`glyphFadeWeight`): x the grid's left edge, y where the fade begins, z its width, w a cell's width. A grid with
    /// no fade (a screen canvas's) weighs every cell whole: the fade is laid far to the left, one point wide.
    static func fadeSpan(_ grid: GlyphGrid) -> SIMD4<Float> {
        guard grid.fade > 0 else {
            return SIMD4(Float(grid.left), -Float.greatestFiniteMagnitude / 2, 1, Float(grid.cellWidth))
        }
        return SIMD4(Float(grid.left), Float(grid.sceneLeft - grid.fade), Float(grid.fade), Float(grid.cellWidth))
    }
}
