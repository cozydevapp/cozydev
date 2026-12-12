import Foundation
import Metal
import CozyCore

/// An image read back from the GPU: RGBA, four bytes a pixel, the top row first, premultiplied as the layers
/// hold it.
public struct RGBAImage: Equatable {
    public var width: Int
    public var height: Int
    public var pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

extension RGBAImage {
    /// Pixels whose alpha is neither 0 nor 255 and none of whose 8 neighbours has alpha 0 or 255: an area
    /// faded by alpha rather than a shape's antialiased edge. Tasks 14–16 and Task 18's M2 count them.
    /// A pixel on the image's border has only the neighbours inside it.
    public func partialAlphaAwayFromEdges() -> Int {
        partialAlphaAwayFromEdges(ignoring: { _, _ in false })
    }

    /// The same, leaving out the pixels `ignoring` names: where a light fades by alpha (ruling R23), which
    /// `lightFadesSmoothly` reads instead. The pixels left out still count as neighbours.
    public func partialAlphaAwayFromEdges(ignoring: (Int, Int) -> Bool) -> Int {
        guard width > 0, height > 0, pixels.count >= width * height * 4 else { return 0 }
        func alpha(_ x: Int, _ y: Int) -> UInt8 { pixels[(y * width + x) * 4 + 3] }
        var count = 0
        for y in 0..<height {
            for x in 0..<width {
                let a = alpha(x, y)
                guard a != 0 && a != 255, !ignoring(x, y) else { continue }
                var nearSolid = false
                for dy in -1...1 where !nearSolid {
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                        let b = alpha(nx, ny)
                        if b == 0 || b == 255 {
                            nearSolid = true
                            break
                        }
                    }
                }
                if !nearSolid { count += 1 }
            }
        }
        return count
    }

    /// Light that fades by alpha as solar-clawd's does (ruling R23), read along lines of pixels running outward
    /// from it (rays from a moon or a star, a curtain's column from its brightest pixel), each ending at its first
    /// pixel off the image: nil when along every line alpha never rises by more than 1 from one pixel to the next,
    /// never falls by more than `step` (the steepest the light's own falloff allows), and at least `least` of the
    /// lines' pixels are partly covered; otherwise what failed. A fade by dither fails all three: its pixels are 0
    /// or 255 in a 4 × 4 pattern, so along a line they jump by 255 every few pixels, rising as often as falling,
    /// and none is partly covered. So does a light that is smooth near its source and dithered in its tail.
    public func lightFadesSmoothly(along lines: [[SIMD2<Int>]], partlyCovered least: Int, step: Int) -> String? {
        var partial = 0
        for line in lines {
            var before: Int?
            for p in line {
                guard p.x >= 0, p.y >= 0, p.x < width, p.y < height else { break }
                let a = Int(pixels[(p.y * width + p.x) * 4 + 3])
                if let b = before, a > b + 1 { return "alpha rises from \(b) to \(a) at (\(p.x), \(p.y))" }
                if let b = before, b - a > step {
                    return "alpha falls from \(b) to \(a) at (\(p.x), \(p.y)), more than \(step)"
                }
                if a > 0 && a < 255 { partial += 1 }
                before = a
            }
        }
        return partial >= least ? nil : "only \(partial) pixels partly covered along the lines, \(least) expected"
    }

    /// Lines of pixels from `centre` outward in the eight directions of the grid, from `near` to `far` grid steps:
    /// along each, the distance from any point of the centre's pixel only grows.
    public static func rays(from centre: SIMD2<Int>, near: Int, far: Int) -> [[SIMD2<Int>]] {
        var lines: [[SIMD2<Int>]] = []
        for dy in -1...1 {
            for dx in -1...1 where dx != 0 || dy != 0 {
                lines.append((max(near, 1)...max(far, max(near, 1))).map { centre &+ SIMD2(dx, dy) &* $0 })
            }
        }
        return lines
    }
}

public enum OffscreenRender {
    /// Draws the content at a layer size in scene pixels, every layer or the given ones, and reads it back.
    ///
    /// The layers are drawn as the app draws them, each into its own texture, the base grid or, with
    /// `coarse`, the coarse one for a layer that coarsens, then stacked in order by the compositor through a fresh
    /// `LayerStack`, as the app stacks the first frame after a resize: the drawn layers, less those that drew
    /// nothing. The target starts transparent rather than on the ink, so a layer alone reads back with its own
    /// alpha. `frame` gives each layer its frame; its width and height are replaced by the layer texture's own.
    /// The content must already be prepared.
    ///
    /// The image is a pixel a scene pixel, and over it, when the man's layer is drawn, the figures from their
    /// sheets with the drawn layers above his passing in front of them, as the app's overlays draw them.
    public static func render(
        _ content: SceneContent, renderer: SceneRenderer, width: Int, height: Int,
        frame: (Int) -> SceneFrame, layers: [Int]? = nil, coarse: Bool = false
    ) -> RGBAImage {
        let width = max(width, 1), height = max(height, 1)
        let textures = LayerTextures(device: renderer.device)
        textures.resize(
            base: (width, height), coarse: ((width + 1) / 2, (height + 1) / 2), specs: content.layers,
            useCoarse: coarse)
        let chosen = (layers ?? Array(content.layers.indices)).filter { content.layers.indices.contains($0) }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = [.renderTarget, .shaderRead]
        guard let target = renderer.device.makeTexture(descriptor: descriptor) else {
            fatalError("SceneEngine: no \(width) × \(height) offscreen target")
        }
        func layerFrame(_ layer: Int) -> SceneFrame {
            let given = frame(layer)
            let texture = textures.texture(layer)
            return SceneFrame(
                width: texture.width, height: texture.height, time: given.time, date: given.date,
                still: given.still, light: given.light, view: given.view, signals: given.signals,
                coarse: textures.isCoarse(layer), directorStill: given.directorStill, everyday: given.everyday,
                textRight: given.textRight, everydayCanReturn: given.everydayCanReturn)
        }
        let buffer = renderer.encodeFrame(
            content: content, textures: textures, due: chosen, frame: { layerFrame($0) },
            target: target, stack: LayerStack(device: renderer.device),
            clear: MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0))

        if let man = content.layers.firstIndex(where: \.isMan), chosen.contains(man) {
            let draws = content.figureDraws(frame: layerFrame(man))
            let above = chosen.filter { $0 > man }.map { (texture: textures.texture($0), coarse: textures.isCoarse($0)) }
            if !draws.isEmpty {
                guard let pipeline = try? FigureOverlay.pipeline(renderer) else {
                    fatalError("SceneEngine: no pipeline for the figures")
                }
                for draw in draws {
                    FigureOverlay.encode(
                        draw, above: above, scale: 1, offset: .zero, pipeline: pipeline, into: buffer, target: target,
                        load: .load)
                }
            }
        }
        buffer.commit()
        buffer.waitUntilCompleted()
        return readBack(target)
    }

    /// A glyph scene's frame as the app draws it, in the window's own pixels: `scale` pixels a point of the frame's
    /// width and height, every pass of the scene's own, read back. The scene keeps what it keeps per view between
    /// calls, as it does between the app's frames, so a view drawn again at another size is a resized window. It is
    /// prepared here if it was not. With `timing` its passes are sampled into it, as the app's are under the developer
    /// view.
    public static func render(
        glyphs scene: GlyphScene, frame: SceneFrame, scale: Int, renderer: SceneRenderer,
        timing: LayerTimer.Frame? = nil
    ) throws -> RGBAImage {
        try scene.prepare(renderer)
        let width = max(frame.width * max(scale, 1), 1), height = max(frame.height * max(scale, 1), 1)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = [.renderTarget, .shaderRead]
        guard let target = renderer.device.makeTexture(descriptor: descriptor) else {
            fatalError("SceneEngine: no \(width) × \(height) offscreen target")
        }
        let buffer = scene.encodeFrame(queue: renderer.queue, frame: frame, target: target, timing: timing)
        buffer.commit()
        buffer.waitUntilCompleted()
        return readBack(target)
    }

    /// The target's pixels, RGBA, the top row first.
    private static func readBack(_ target: MTLTexture) -> RGBAImage {
        let outWidth = target.width, outHeight = target.height
        var bytes = [UInt8](repeating: 0, count: outWidth * outHeight * 4)
        target.getBytes(
            &bytes, bytesPerRow: outWidth * 4, from: MTLRegionMake2D(0, 0, outWidth, outHeight), mipmapLevel: 0)
        // b g r a to r g b a, through a buffer, which a debug build also runs fast enough for a frame a tick.
        // Bounded by the target: the loop walks the buffer's own count, four bytes a pixel; no theme data sizes it.
        bytes.withUnsafeMutableBufferPointer { buffer in
            for i in stride(from: 0, to: buffer.count, by: 4) { buffer.swapAt(i, i + 2) }
        }
        return RGBAImage(width: outWidth, height: outHeight, pixels: bytes)
    }
}
