import Metal
import CozyCore

/// What the compositor keeps for one target from frame to frame: which layers drew something at their last draw
/// and where, and the cache, one texture of the target's size and format holding the stacked layers that stand
/// still (`StackPlan` says which, and when it is rebuilt).
///
/// One stack serves one target, one set of layer textures and one clear colour. It starts over by itself when
/// the textures change (`LayerTextures.generation`, a resize or the guard's level), and drops its cache when the
/// target's size or the clear colour changes; its owner calls `invalidate()` whenever it redraws every layer for
/// another reason, such as a change of look, and `dropCache()` when a frame did not complete. The cache's texture
/// is kept while it goes unused for a while, and let go after `StackPlan.staleTicks` without use.
public final class LayerStack {
    private let device: MTLDevice
    private var plan = StackPlan(cadences: [])
    private var cadences: [LayerCadence] = []
    private var cache: MTLTexture?
    private var lastUsed: Int?
    private var generation: Int?
    private var clear: MTLClearColor?
    /// Each layer's box at its last draw, in the target's pixels; nil for the whole target.
    private var boxes: [MTLScissorRect?] = []
    /// Whether each layer's last draw since the plan was made or invalidated was blank; nil when not drawn since.
    private var blanks: [Bool?] = []
    /// What the last frame did, for the tests and `cozydev-theme cost`.
    public private(set) var lastFrame: StackPlan.Frame?
    /// The layers the cache holds now.
    public private(set) var cachedLayers: [Int] = []

    public init(device: MTLDevice) {
        self.device = device
    }

    /// Every layer is redrawn before it is stacked again, and the next frame builds no cache.
    public func invalidate() {
        plan.invalidate()
        blanks = Array(repeating: nil, count: blanks.count)
    }

    /// The cache is rebuilt before it is used again.
    public func dropCache() {
        plan.dropCache()
    }

    /// The bytes the cache's texture holds now: none, or the target's width × height × 4.
    public var cacheBytes: Int {
        cache.map { $0.width * $0.height * 4 } ?? 0
    }

    /// The layer's box at its last draw, in the target's pixels: where the compositor stacks it. Nil stacks it over
    /// the whole target.
    public func box(_ layer: Int) -> MTLScissorRect? {
        boxes.indices.contains(layer) ? boxes[layer] : nil
    }

    /// Whether the layer's last draw drew nothing, so the compositor skips it; nil when it has not been drawn since
    /// the plan was made or invalidated.
    public func drewNothing(_ layer: Int) -> Bool? {
        blanks.indices.contains(layer) ? blanks[layer] : nil
    }

    /// Everything a later frame's plan depends on, so `cozydev-theme cost` can time the compositor as one of its
    /// live frames left it.
    public struct Snapshot {
        var plan: StackPlan
        var boxes: [MTLScissorRect?]
        var cachedLayers: [Int]
    }

    public func snapshot() -> Snapshot {
        Snapshot(plan: plan, boxes: boxes, cachedLayers: cachedLayers)
    }

    public func restore(_ snapshot: Snapshot) {
        plan = snapshot.plan
        boxes = snapshot.boxes
        cachedLayers = snapshot.cachedLayers
    }

    /// The frame at `tick` onto `target`, `drawn` having just been redrawn, each with whether it drew nothing and
    /// its box in the target's pixels, and the cache it starts from, which is non-nil exactly when the frame does.
    /// A cache texture made new here, at the target's size, always comes with layers to rebuild it from.
    func frame(
        textures: LayerTextures, cadences: [LayerCadence], drawn: [(layer: Int, blank: Bool, box: MTLScissorRect?)],
        tick: Int, target: MTLTexture, clear: MTLClearColor
    ) -> (frame: StackPlan.Frame, cache: MTLTexture?) {
        let count = textures.count
        let layerCadences = (0..<count).map { cadences.indices.contains($0) ? cadences[$0] : .onChange }
        if generation != textures.generation || plan.count != count || self.cadences != layerCadences {
            generation = textures.generation
            self.cadences = layerCadences
            plan = StackPlan(cadences: layerCadences)
            boxes = Array(repeating: nil, count: count)
            blanks = Array(repeating: nil, count: count)
        }
        for draw in drawn where boxes.indices.contains(draw.layer) {
            boxes[draw.layer] = draw.box
            blanks[draw.layer] = draw.blank
        }
        let fits = cache.map {
            $0.width == target.width && $0.height == target.height && $0.pixelFormat == target.pixelFormat
        } ?? false
        let sameClear = self.clear.map {
            $0.red == clear.red && $0.green == clear.green && $0.blue == clear.blue && $0.alpha == clear.alpha
        } ?? false
        if !fits || !sameClear { plan.dropCache() }
        self.clear = clear
        let frame = plan.frame(drawn: drawn.map { ($0.layer, $0.blank) }, tick: tick)
        lastFrame = frame
        guard frame.fromCache else {
            cachedLayers = []
            // A still image, or a scene with nothing worth caching for a while, does not hold the cache's memory.
            if let lastUsed, tick - lastUsed < StackPlan.staleTicks, tick >= lastUsed { return (frame, nil) }
            cache = nil
            lastUsed = nil
            return (frame, nil)
        }
        lastUsed = tick
        if let rebuild = frame.rebuild { cachedLayers = rebuild }
        if !fits { cache = makeCache(like: target) }
        return (frame, cache)
    }

    private func makeCache(like target: MTLTexture) -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: target.pixelFormat, width: target.width, height: target.height, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            fatalError("SceneEngine: no \(target.width) × \(target.height) cache texture")
        }
        texture.label = "scene cache"
        return texture
    }
}
