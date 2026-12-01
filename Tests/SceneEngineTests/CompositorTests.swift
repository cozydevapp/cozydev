import Testing
import Foundation
import Metal
import CozyCore
@testable import SceneEngine

/// Three layers that each fill one rect, in their own texture's pixels, with
/// a solid premultiplied colour, and count how often they are drawn. The
/// fill shader is `test_fill_fragment` in the SceneEngine library. SceneHUDTests
/// draw with it too.
final class TestContent: SceneContent {
    /// Matches `TestFill` in TestFill.metal.
    struct Fill {
        var color: SIMD4<Float>                              // premultiplied
        var rect: SIMD4<UInt32>                              // x0, y0, x1, y1, half-open
    }

    let layers: [SceneLayerSpec]
    var fills: [Fill?]
    private(set) var encodeCounts: [Int]
    private var pipeline: MTLRenderPipelineState?

    /// A wrong box, for the test that shows the equality test catches one.
    var shrink: Int?

    init(coarsens: [Bool] = [false, false, false], cadences: [Int]? = nil, fills: [Fill?]) {
        layers = coarsens.enumerated().map { layer in
            let ticks = cadences.map { $0[layer.offset] } ?? 1
            return SceneLayerSpec(name: "layer \(layer.offset)", cadence: .everyTicks(ticks), coarsens: layer.element)
        }
        self.fills = fills
        encodeCounts = Array(repeating: 0, count: coarsens.count)
    }

    func prepare(_ renderer: SceneRenderer) throws {
        pipeline = try renderer.pipeline(vertex: "scene_full_target_vertex", fragment: "test_fill_fragment", blended: false)
    }

    func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {
        encodeCounts[layer] += 1
        guard var fill = fills[layer], let pipeline else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&fill, length: MemoryLayout<Fill>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    func textRim(at date: Date) -> Double { 0 }

    func drawsNothing(layer: Int, frame: SceneFrame) -> Bool { fills[layer] == nil }

    /// The fill's rect, in base-grid pixels.
    func box(layer: Int, frame: SceneFrame) -> LayerBox? {
        guard let rect = fills[layer]?.rect else { return nil }
        let scale = frame.coarse ? 2 : 1
        let less = shrink ?? 0
        return LayerBox(
            x0: Int(rect.x) * scale + less, y0: Int(rect.y) * scale, x1: Int(rect.z) * scale, y1: Int(rect.w) * scale)
    }
}

func fill(x: ClosedRange<UInt32>, y: ClosedRange<UInt32>, _ color: SIMD4<Float>) -> TestContent.Fill {
    TestContent.Fill(color: color, rect: [x.lowerBound, y.lowerBound, x.upperBound + 1, y.upperBound + 1])
}

/// One pixel of a bgra8Unorm texture.
private struct Pixel: Equatable, CustomStringConvertible {
    var r: Int, g: Int, b: Int, a: Int = 255
    var description: String { "rgba(\(r), \(g), \(b), \(a))" }

    /// Within one step of `other` in every channel, for blended pixels the
    /// GPU may round either way.
    func isClose(to other: Pixel) -> Bool {
        abs(r - other.r) <= 1 && abs(g - other.g) <= 1 && abs(b - other.b) <= 1 && abs(a - other.a) <= 1
    }
}

@Suite struct CompositorTests {
    static let width = 16, height = 8
    /// The ink #0e1430.
    private static let ink = Pixel(r: 0x0e, g: 0x14, b: 0x30)
    private static let red = fill(x: 0...7, y: 0...3, [1, 0, 0, 1])
    /// Green at alpha 128/255, premultiplied.
    private static let halfGreen = fill(x: 4...11, y: 2...5, [0, 128.0 / 255, 0, 128.0 / 255])
    private static let blueDot = fill(x: 6...6, y: 2...2, [0, 0, 1, 1])
    /// Half green over red: red × 127/255, plus 128 green.
    private static let greenOverRed = Pixel(r: 127, g: 128, b: 0)
    /// Half green over the ink: each ink channel × 127/255, plus 128 green.
    private static let greenOverInk = Pixel(r: 7, g: 138, b: 24)

    let renderer: SceneRenderer
    let target: MTLTexture

    init() throws {
        renderer = try SceneRenderer.make()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: Self.width, height: Self.height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = [.renderTarget, .shaderRead]
        target = try #require(renderer.device.makeTexture(descriptor: descriptor))
    }

    private func textures(for content: TestContent, useCoarse: Bool = false) -> LayerTextures {
        let textures = LayerTextures(device: renderer.device)
        textures.resize(base: (Self.width, Self.height), coarse: (Self.width / 2, Self.height / 2),
                        specs: content.layers, useCoarse: useCoarse)
        return textures
    }

    private func draw(_ content: TestContent, _ textures: LayerTextures, due: [Int],
                      stack: LayerStack? = nil, tick: Int = 0, into target: MTLTexture? = nil) {
        let buffer = renderer.encodeFrame(content: content, textures: textures, due: due, frame: { layer in
            let texture = textures.texture(layer)
            return SceneFrame(width: texture.width, height: texture.height, time: 0, date: Date(), still: false, light: false)
        }, target: target ?? self.target, stack: stack, tick: tick)
        buffer.commit()
        buffer.waitUntilCompleted()
    }

    private func makeTarget(width: Int = CompositorTests.width, height: Int = CompositorTests.height) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = [.renderTarget, .shaderRead]
        return try #require(renderer.device.makeTexture(descriptor: descriptor))
    }

    private func bytes(_ texture: MTLTexture) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: texture.width * texture.height * 4)
        texture.getBytes(&bytes, bytesPerRow: texture.width * 4,
                         from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        return bytes
    }

    /// The target, row by row from the top.
    private func pixels() -> [[Pixel]] {
        let bytes = bytes(target)
        return (0..<Self.height).map { y in
            (0..<Self.width).map { x in
                let i = (y * Self.width + x) * 4
                return Pixel(r: Int(bytes[i + 2]), g: Int(bytes[i + 1]), b: Int(bytes[i]), a: Int(bytes[i + 3]))
            }
        }
    }

    @Test func layersStackInOrderOverInk() throws {
        let content = TestContent(fills: [Self.red, Self.halfGreen, Self.blueDot])
        try content.prepare(renderer)
        draw(content, textures(for: content), due: [0, 1, 2])
        let p = pixels()

        #expect(p[0][0] == Pixel(r: 255, g: 0, b: 0))
        #expect(p[2][6] == Pixel(r: 0, g: 0, b: 255))
        #expect(p[0][12] == Self.ink)
        #expect(p[7][15] == Self.ink)
        #expect(p[3][5].isClose(to: Self.greenOverRed), "\(p[3][5])")
        #expect(p[5][10].isClose(to: Self.greenOverInk), "\(p[5][10])")
    }

    @Test func undueLayerKeepsItsPixels() throws {
        let content = TestContent(fills: [Self.red, Self.halfGreen, nil])
        try content.prepare(renderer)
        let textures = textures(for: content)
        draw(content, textures, due: [0, 1, 2])
        draw(content, textures, due: [0])

        #expect(content.encodeCounts == [2, 1, 1])
        let p = pixels()
        #expect(p[3][5].isClose(to: Self.greenOverRed), "\(p[3][5])")
        #expect(p[5][10].isClose(to: Self.greenOverInk), "\(p[5][10])")
    }

    @Test func coarseLayerCoversTwoByTwo() throws {
        let dot = fill(x: 3...3, y: 1...1, [1, 1, 1, 1])
        let content = TestContent(coarsens: [false, true, false], fills: [nil, dot, nil])
        try content.prepare(renderer)
        let textures = textures(for: content, useCoarse: true)
        #expect(textures.isCoarse(1))
        #expect(!textures.isCoarse(0))
        #expect(textures.texture(1).width == Self.width / 2)
        draw(content, textures, due: [0, 1, 2])

        let p = pixels()
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                let inDot = (6...7).contains(x) && (2...3).contains(y)
                #expect(p[y][x] == (inDot ? Pixel(r: 255, g: 255, b: 255) : Self.ink), "pixel \(x), \(y)")
            }
        }
    }

    @Test func resizeToSameSizeKeepsTextures() {
        let content = TestContent(coarsens: [false, true, false], fills: [nil, nil, nil])
        let textures = LayerTextures(device: renderer.device)
        #expect(textures.resize(base: (16, 8), coarse: (8, 4), specs: content.layers, useCoarse: false))
        let first = (0..<3).map { textures.texture($0) }
        #expect(!textures.resize(base: (16, 8), coarse: (8, 4), specs: content.layers, useCoarse: false))
        #expect((0..<3).allSatisfy { textures.texture($0) === first[$0] })
        // Turning the coarse grid on changes only the layer that coarsens.
        #expect(textures.resize(base: (16, 8), coarse: (8, 4), specs: content.layers, useCoarse: true))
        #expect(textures.texture(0) === first[0])
        #expect(textures.texture(1) !== first[1])
        #expect(textures.isCoarse(1))
    }

    // MARK: The stack

    @Test func aBlankLayerIsNotStacked() throws {
        let content = TestContent(fills: [Self.red, nil, Self.blueDot])
        try content.prepare(renderer)
        let textures = textures(for: content)
        let stack = LayerStack(device: renderer.device)
        draw(content, textures, due: [0, 1, 2], stack: stack, tick: 0)
        #expect(stack.lastFrame?.stacked == [0, 2])

        // It draws: it shows on the frame it is drawn.
        content.fills[1] = Self.halfGreen
        draw(content, textures, due: [1], stack: stack, tick: 1)
        #expect(stack.lastFrame?.stacked.contains(1) == true)
        #expect(pixels()[3][5].isClose(to: Self.greenOverRed), "\(pixels()[3][5])")

        // It goes blank: it stops showing on that frame, and its old pixels do not linger.
        content.fills[1] = nil
        draw(content, textures, due: [1], stack: stack, tick: 2)
        #expect(stack.lastFrame?.stacked.contains(1) == false)
        #expect(stack.lastFrame?.rebuild?.contains(1) != true)
        let p = pixels()
        #expect(p[3][5] == Pixel(r: 255, g: 0, b: 0))
        #expect(p[5][10] == Self.ink)
        #expect(content.encodeCounts == [1, 3, 1])
    }

    /// Five layers, two of them partly transparent and one blank, moving in turn: the stack with its skips and its
    /// cache gives the same bytes as stacking every layer, frame after frame.
    @Test func theStackEqualsEveryLayerStacked() throws {
        let quarterBlue = fill(x: 2...13, y: 1...6, [0, 0, 64.0 / 255, 64.0 / 255])
        let content = TestContent(
            coarsens: [false, false, false, false, false], cadences: [240, 240, 12, 2, 1],
            fills: [Self.red, Self.halfGreen, nil, quarterBlue, Self.blueDot])
        try content.prepare(renderer)
        let textures = textures(for: content)
        let stack = LayerStack(device: renderer.device)
        let full = try makeTarget()
        // Which layers each frame redraws, and what changes in them first.
        let frames: [(due: [Int], change: (() -> Void)?)] = [
            ([0, 1, 2, 3, 4], nil),
            ([4], { content.fills[4] = fill(x: 7...7, y: 3...3, [0, 0, 1, 1]) }),
            ([4], { content.fills[4] = fill(x: 8...8, y: 3...3, [1, 1, 1, 1]) }),
            ([3, 4], { content.fills[3] = fill(x: 3...12, y: 1...6, [0, 0, 64.0 / 255, 64.0 / 255]) }),
            ([2], { content.fills[2] = fill(x: 0...3, y: 4...7, [0, 100.0 / 255, 0, 100.0 / 255]) }),
            ([4], nil),
            ([2], { content.fills[2] = nil }),
            ([1, 4], { content.fills[1] = fill(x: 5...12, y: 2...5, [0, 128.0 / 255, 0, 128.0 / 255]) }),
            ([4], nil),
        ]
        var fromCache = 0
        for (tick, frame) in frames.enumerated() {
            frame.change?()
            draw(content, textures, due: frame.due, stack: stack, tick: tick)
            if stack.lastFrame?.fromCache == true { fromCache += 1 }
            draw(content, textures, due: [], into: full)
            #expect(bytes(target) == bytes(full), "frame \(tick)")
        }
        #expect(fromCache >= 3, "the cache was used in \(fromCache) frames")
    }

    // MARK: A layer whose alpha is 0 adds

    @Test func aLayerWithAlphaZeroAddsToWhatIsUnderIt() throws {
        // A grey over x 0...9, y 0...5; a light (alpha 0) over x 5...13, y 3...7.
        let grey = fill(x: 0...9, y: 0...5, [0.25, 0.25, 0.25, 1])
        let light = fill(x: 5...13, y: 3...7, [0.5, 0.25, 0.125, 0])
        let content = TestContent(coarsens: [false, false], fills: [grey, light])
        try content.prepare(renderer)
        draw(content, textures(for: content), due: [0, 1])
        let p = pixels()

        // Grey and light: (64 + 128, 64 + 64, 64 + 32), still opaque.
        let both = Pixel(r: 192, g: 128, b: 96)
        #expect(p[4][7].isClose(to: both), "\(p[4][7])")
        #expect(p[3][5].isClose(to: both), "\(p[3][5])")
        // Light over the ink: the ink plus the light.
        let lightOverInk = Pixel(r: 0x0e + 128, g: 0x14 + 64, b: 0x30 + 32)
        #expect(p[6][11].isClose(to: lightOverInk), "\(p[6][11])")
        #expect(p[3][12].isClose(to: lightOverInk), "\(p[3][12])")
        // Grey alone, and the ink alone, are untouched.
        #expect(p[1][2].isClose(to: Pixel(r: 64, g: 64, b: 64)), "\(p[1][2])")
        #expect(p[0][12] == Self.ink)
    }

    @Test func lightHoldsAtWhiteAndNeverWraps() throws {
        let grey = fill(x: 0...15, y: 0...7, [0.75, 0.75, 0.75, 1])
        let light = fill(x: 0...15, y: 0...7, [0.5, 0.5, 0.5, 0])
        let content = TestContent(coarsens: [false, false], fills: [grey, light])
        try content.prepare(renderer)
        draw(content, textures(for: content), due: [0, 1])
        let p = pixels()
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                #expect(p[y][x] == Pixel(r: 255, g: 255, b: 255), "pixel \(x), \(y)")
            }
        }
    }

    /// As theStackEqualsEveryLayerStacked, with a light under the split (layer 1, redrawn only in step 7) and one
    /// over it (layer 4, moving every frame).
    @Test func theCachedStackEqualsEveryLayerStackedWithALightAmongThem() throws {
        let content = TestContent(
            coarsens: [false, false, false, false, false], cadences: [240, 240, 12, 2, 1],
            fills: [Self.red, fill(x: 2...9, y: 1...6, [0.25, 0.125, 0, 0]), Self.halfGreen,
                    fill(x: 2...13, y: 1...6, [0, 0, 64.0 / 255, 64.0 / 255]),
                    fill(x: 6...6, y: 3...3, [0.5, 0.5, 0.5, 0])])
        try content.prepare(renderer)
        let textures = textures(for: content)
        let stack = LayerStack(device: renderer.device)
        let full = try makeTarget()
        let frames: [(due: [Int], change: (() -> Void)?)] = [
            ([0, 1, 2, 3, 4], nil),
            ([4], { content.fills[4] = fill(x: 7...9, y: 3...4, [0.5, 0.5, 0.5, 0]) }),
            ([4], { content.fills[4] = fill(x: 8...12, y: 2...5, [0.25, 0.5, 0.75, 0]) }),
            ([3, 4], { content.fills[3] = fill(x: 3...12, y: 1...6, [0, 0, 64.0 / 255, 64.0 / 255]) }),
            ([2], { content.fills[2] = fill(x: 0...3, y: 4...7, [0, 100.0 / 255, 0, 100.0 / 255]) }),
            ([4], nil),
            ([2], { content.fills[2] = nil }),
            ([1, 4], { content.fills[1] = fill(x: 4...12, y: 2...6, [0.5, 0.25, 0.125, 0]) }),
            ([4], nil),
        ]
        var fromCache = 0
        for (tick, frame) in frames.enumerated() {
            frame.change?()
            draw(content, textures, due: frame.due, stack: stack, tick: tick)
            if stack.lastFrame?.fromCache == true { fromCache += 1 }
            draw(content, textures, due: [], into: full)
            #expect(bytes(target) == bytes(full), "frame \(tick)")
        }
        #expect(fromCache >= 3, "the cache was used in \(fromCache) frames")
    }

    /// A box one pixel too small loses that column of the layer, and the comparison with every layer stacked sees
    /// it: the equality tests guard the boxes.
    @Test func aBoxTooSmallIsSeen() throws {
        let content = TestContent(fills: [Self.red, Self.halfGreen, Self.blueDot])
        content.shrink = 1
        try content.prepare(renderer)
        let textures = textures(for: content)
        let full = try makeTarget()
        draw(content, textures, due: [0, 1, 2], stack: LayerStack(device: renderer.device), tick: 0)
        draw(content, textures, due: [], into: full)
        #expect(bytes(target) != bytes(full))
        #expect(pixels()[0][0] == Self.ink, "the red's first column is cut off")
    }

    @Test func resizesAndLevelsInvalidateTheCache() throws {
        let content = TestContent(
            coarsens: [false, true, false], cadences: [240, 240, 1], fills: [Self.red, Self.halfGreen, Self.blueDot])
        try content.prepare(renderer)
        let textures = textures(for: content)
        let stack = LayerStack(device: renderer.device)
        draw(content, textures, due: [0, 1, 2], stack: stack, tick: 0)
        draw(content, textures, due: [2], stack: stack, tick: 1)
        #expect(stack.lastFrame == StackPlan.Frame(rebuild: [0, 1], fromCache: true, stacked: [2]))
        draw(content, textures, due: [2], stack: stack, tick: 2)
        #expect(stack.lastFrame?.rebuild == nil)
        #expect(stack.cacheBytes == Self.width * Self.height * 4)

        // The guard's level: the coarse layer gets a new texture, so the stack starts over.
        #expect(textures.resize(base: (Self.width, Self.height), coarse: (Self.width / 2, Self.height / 2),
                                specs: content.layers, useCoarse: true))
        draw(content, textures, due: [0, 1, 2], stack: stack, tick: 3)
        #expect(stack.lastFrame == StackPlan.Frame(rebuild: nil, fromCache: false, stacked: [0, 1, 2]))
        draw(content, textures, due: [2], stack: stack, tick: 4)
        #expect(stack.lastFrame?.rebuild == [0, 1])

        // A resize: new textures and a new target.
        let bigger = try makeTarget(width: 24, height: 12)
        #expect(textures.resize(base: (24, 12), coarse: (12, 6), specs: content.layers, useCoarse: false))
        draw(content, textures, due: [0, 1, 2], stack: stack, tick: 5, into: bigger)
        #expect(stack.lastFrame?.fromCache == false)
        draw(content, textures, due: [2], stack: stack, tick: 6, into: bigger)
        #expect(stack.lastFrame?.rebuild == [0, 1])
        #expect(stack.cacheBytes == 24 * 12 * 4)

        // A slow lower layer redrawn: the cache is rebuilt with it, the split staying where it was.
        draw(content, textures, due: [1], stack: stack, tick: 7, into: bigger)
        #expect(stack.lastFrame == StackPlan.Frame(rebuild: [0, 1], fromCache: true, stacked: [2]))
        // Redrawn again at once, it moves: no longer under the split. The cache's texture is kept for a while.
        draw(content, textures, due: [1], stack: stack, tick: 8, into: bigger)
        #expect(stack.lastFrame == StackPlan.Frame(rebuild: nil, fromCache: false, stacked: [0, 1, 2]))
        #expect(stack.cacheBytes == 24 * 12 * 4)

        // The stack's owner says so, as SceneView does on any change of look.
        draw(content, textures, due: [2], stack: stack, tick: 40, into: bigger)
        draw(content, textures, due: [2], stack: stack, tick: 41, into: bigger)
        #expect(stack.lastFrame?.fromCache == true)
        stack.invalidate()
        draw(content, textures, due: [0, 1, 2], stack: stack, tick: 42, into: bigger)
        #expect(stack.lastFrame?.fromCache == false)
    }
}
