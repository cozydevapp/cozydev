import Testing
import Foundation
import Metal
import CozyCore
@testable import SceneEngine

/// A frame's passes timed by their stages, as a cost run times them: the layers' passes and the figures' alike,
/// each with the time its two stages worked and the span from the first to the last. Where the GPU cannot sample at
/// stage boundaries there is no timer, and these tests have nothing to time.
@Suite struct LayerTimerTests {
    static let size = 64

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    private func target() throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: Self.size, height: Self.size, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        return try #require(renderer.device.makeTexture(descriptor: descriptor))
    }

    /// A solid figure over most of the target, seen through `clip`.
    private func figure(clip: SceneBox? = nil) -> FigureDraw {
        let side = Self.size - 8
        return FigureDraw(
            box: SceneBox(x: 4, y: 4, width: side, height: side),
            sprite: IndexedSprite(width: side, height: side, pixels: [UInt8](repeating: 1, count: side * side)),
            paletteRGBA: [0, 0x5FA8_A0FF], mirrored: false, clip: clip)
    }

    private func drawFigures(_ draws: [FigureDraw], timing: LayerTimer.Frame) throws {
        let target = try target()
        let pipeline = try FigureOverlay.pipeline(renderer)
        let buffer = try #require(renderer.queue.makeCommandBuffer())
        for draw in draws {
            FigureOverlay.encode(
                draw, above: [], scale: 1, offset: .zero, pipeline: pipeline, into: buffer, target: target,
                load: .clear, timing: timing)
        }
        buffer.commit()
        buffer.waitUntilCompleted()
    }

    /// Two layers that fill most of the target, and a third that draws nothing.
    @discardableResult
    private func drawLayers(timing: LayerTimer.Frame) throws -> MTLCommandBuffer {
        let content = TestContent(
            coarsens: [false, false, false],
            fills: [fill(x: 0...63, y: 0...47, [1, 0, 0, 1]), fill(x: 8...55, y: 8...63, [0, 0.5, 0, 0.5]), nil])
        try content.prepare(renderer)
        let textures = LayerTextures(device: renderer.device)
        textures.resize(
            base: (Self.size, Self.size), coarse: (Self.size / 2, Self.size / 2), specs: content.layers,
            useCoarse: false)
        let buffer = renderer.encodeFrame(content: content, textures: textures, due: [0, 1, 2], frame: { layer in
            let texture = textures.texture(layer)
            return SceneFrame(width: texture.width, height: texture.height, time: 0, date: Date(), still: false, light: false)
        }, target: try target(), timing: timing)
        buffer.commit()
        buffer.waitUntilCompleted()
        return buffer
    }

    /// Review Focus 2: a frame where only he moves draws his pass and no layer's, and still has a time, so a cost
    /// target holding him does not read it as free.
    @Test func aFrameOfFiguresAloneHasATimeOfItsOwn() throws {
        guard let timer = LayerTimer(device: renderer.device, layers: 0, figurePasses: 1, stages: true) else { return }
        let frame = try #require(timer.begin())
        try drawFigures([figure()], timing: frame)
        let rows = timer.finishPasses(frame)
        #expect(rows.map(\.layer) == [LayerTimer.figures])
        #expect(try #require(rows.first?.stagesMs) > 0)
    }

    /// The time a pass's two stages worked is part of the span from the vertex stage's start to the fragment
    /// stage's end, never more, since both come from the same four samples.
    @Test func aPassesStagesLieInsideItsSpan() throws {
        guard let timer = LayerTimer(device: renderer.device, layers: 3, stages: true) else { return }
        let frame = try #require(timer.begin())
        try drawLayers(timing: frame)
        let rows = timer.finishPasses(frame)
        #expect(rows.map(\.layer) == [0, 1, 2, -1])
        for row in rows where row.layer == 0 || row.layer == 1 {
            let stages = try #require(row.stagesMs, "layer \(row.layer)")
            let span = try #require(row.spanMs, "layer \(row.layer)")
            #expect(stages > 0 && stages <= span, "layer \(row.layer): stages \(stages) span \(span)")
        }
        // The layer that drew nothing has neither time.
        #expect(rows[2].stagesMs == nil && rows[2].spanMs == nil)
    }

    /// What the frame's passes' stages cover together is time the GPU spent in this frame, so it is never more than
    /// the command buffer's span; intervals of passes on different clocks or scales would not keep to it.
    @Test func aFramesOwnPassesLieWithinItsSpan() throws {
        guard let timer = LayerTimer(device: renderer.device, layers: 3, stages: true) else { return }
        let frame = try #require(timer.begin())
        let buffer = try drawLayers(timing: frame)
        let intervals = timer.finishPasses(frame).flatMap(\.stages).sorted { $0.lowerBound < $1.lowerBound }
        #expect(intervals.count >= 4)
        var covered = 0.0, reached = -Double.infinity
        for range in intervals {
            covered += max(range.upperBound - max(range.lowerBound, reached), 0)
            reached = max(reached, range.upperBound)
        }
        let span = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
        #expect(covered > 0 && covered <= span + 1e-3, "covered \(covered) ms of a span of \(span)")
    }

    /// A timer made without stages samples a pass at its two ends, as the developer view's does: each pass that
    /// drew has its span and no stages, and the pass that drew nothing has neither.
    @Test func aTimerWithoutStagesGivesTheSpanAlone() throws {
        guard let timer = LayerTimer(device: renderer.device, layers: 3) else { return }
        let frame = try #require(timer.begin())
        try drawLayers(timing: frame)
        let rows = timer.finishPasses(frame)
        #expect(rows.map(\.layer) == [0, 1, 2, -1])
        #expect(rows.allSatisfy { $0.stagesMs == nil })
        #expect(rows.map { $0.spanMs.map { $0 > 0 } } == [true, true, nil, true])
    }

    /// When a frame has room for fewer of the figures' passes than were drawn, the one left out is not sampled,
    /// and its drawing nothing does not take the time from the one that was.
    @Test func aFigurePassLeftOutForRoomLeavesTheSampledOnesTime() throws {
        guard let timer = LayerTimer(device: renderer.device, layers: 0, figurePasses: 1, stages: true) else { return }
        let frame = try #require(timer.begin())
        // The second figure is wholly outside its clip, so its pass draws nothing.
        try drawFigures([figure(), figure(clip: SceneBox(x: 0, y: 0, width: 0, height: 0))], timing: frame)
        let rows = timer.finishPasses(frame)
        #expect(rows.map(\.layer) == [LayerTimer.figures])
        #expect(rows.first?.stagesMs.map { $0 > 0 } == true)
    }
}
