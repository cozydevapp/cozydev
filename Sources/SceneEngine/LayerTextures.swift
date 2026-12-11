import Metal

/// One texture per scene layer. A layer keeps its pixels between frames, so
/// one that is not due is only stacked again, never redrawn.
public final class LayerTextures {
    private let device: MTLDevice
    private var textures: [MTLTexture] = []
    private var coarse: [Bool] = []
    /// Counts the changes `resize` made, so a `LayerStack` can tell its layers are new.
    public private(set) var generation = 0

    public init(device: MTLDevice) {
        self.device = device
    }

    /// Makes one bgra8Unorm texture per layer: the base grid, or the coarse grid
    /// for a layer that coarsens while `coarse` is true. Returns whether anything changed.
    ///
    /// A layer whose size stays the same keeps its texture, so asking again
    /// with the same arguments changes nothing. When it returns true, the
    /// caller redraws every layer (`FrameSchedule.invalidateAll()`) before
    /// the next frame is stacked: a new texture holds undefined bytes, and a
    /// layer that changed grids has to be drawn on its new one.
    ///
    /// With `drawsItself`, the content draws its whole frame itself (`SceneSelfDrawing`) and never into a layer's
    /// texture, so none is made and `count` is 0.
    @discardableResult
    public func resize(base: (width: Int, height: Int), coarse coarseSize: (width: Int, height: Int),
                       specs: [SceneLayerSpec], useCoarse: Bool, drawsItself: Bool = false) -> Bool {
        let specs = drawsItself ? [] : specs
        var changed = specs.count != textures.count
        var newTextures: [MTLTexture] = []
        var newCoarse: [Bool] = []
        for (i, spec) in specs.enumerated() {
            let isCoarse = spec.coarsens && useCoarse
            let size = isCoarse ? coarseSize : base
            let width = max(size.width, 1), height = max(size.height, 1)
            if i < textures.count, textures[i].width == width, textures[i].height == height {
                newTextures.append(textures[i])
            } else {
                newTextures.append(makeTexture(width: width, height: height))
                changed = true
            }
            if i >= coarse.count || coarse[i] != isCoarse { changed = true }
            newCoarse.append(isCoarse)
        }
        textures = newTextures
        coarse = newCoarse
        if changed { generation += 1 }
        return changed
    }

    public var count: Int { textures.count }

    public func texture(_ layer: Int) -> MTLTexture { textures[layer] }

    /// Whether the layer is on the coarse grid, two target pixels a texel.
    public func isCoarse(_ layer: Int) -> Bool { coarse[layer] }

    private func makeTexture(width: Int, height: Int) -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            fatalError("SceneEngine: no \(width) × \(height) layer texture")
        }
        texture.label = "scene layer"
        return texture
    }
}
