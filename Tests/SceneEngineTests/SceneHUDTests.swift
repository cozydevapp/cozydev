import Testing
import Foundation
import Metal
import CozyCore
@testable import SceneEngine

/// The developer view's numbers against the compositor's plan, drawn through `encodeFrame` with a stack as the app
/// draws, and timed as the app times them while the view is on.
@Suite struct SceneHUDTests {
    static let width = 16, height = 8

    let renderer: SceneRenderer
    let target: MTLTexture

    init() throws {
        renderer = try SceneRenderer.make()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: Self.width, height: Self.height, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        target = try #require(renderer.device.makeTexture(descriptor: descriptor))
    }

    /// Two slow layers under a blank one and a fast one: once the fast one moves, the slow ones are the cache.
    private func content() -> TestContent {
        TestContent(
            coarsens: [false, false, false, false], cadences: [48, 24, 1, 1],
            fills: [
                fill(x: 0...7, y: 0...3, [1, 0, 0, 1]), fill(x: 4...11, y: 2...5, [0, 0.5, 0, 0.5]), nil,
                fill(x: 6...6, y: 2...2, [0, 0, 1, 1]),
            ])
    }

    private func draw(
        _ content: TestContent, _ textures: LayerTextures, due: [Int], stack: LayerStack, tick: Int,
        timer: LayerTimer?, meter: inout HUDMeter
    ) {
        let timing = timer?.begin()
        let buffer = renderer.encodeFrame(content: content, textures: textures, due: due, frame: { layer in
            let texture = textures.texture(layer)
            return SceneFrame(width: texture.width, height: texture.height, time: 0, date: Date(), still: false, light: false)
        }, target: target, stack: stack, tick: tick, timing: timing)
        meter.drew(due)
        buffer.commit()
        buffer.waitUntilCompleted()
        if let timing, let timer { meter.timed(timer.finish(timing)) }
    }

    @Test func theRowsAreTheCompositorsPlan() throws {
        let content = content()
        try content.prepare(renderer)
        let textures = LayerTextures(device: renderer.device)
        textures.resize(base: (Self.width, Self.height), coarse: (Self.width / 2, Self.height / 2),
                        specs: content.layers, useCoarse: false)
        let stack = LayerStack(device: renderer.device)
        var meter = HUDMeter(count: content.layers.count)
        let timer = LayerTimer(device: renderer.device, layers: content.layers.count)

        // Before any frame nothing is stacked.
        var rows = SceneHUD.rows(
            specs: content.layers, stack: stack, textures: textures, meter: meter, target: (Self.width, Self.height))
        #expect(rows.map(\.state) == [.unseen, .unseen, .unseen, .unseen])
        #expect(rows.allSatisfy { $0.box == nil })

        draw(content, textures, due: [0, 1, 2, 3], stack: stack, tick: 0, timer: timer, meter: &meter)
        for tick in 1...4 { draw(content, textures, due: [3], stack: stack, tick: tick, timer: timer, meter: &meter) }
        meter.close()
        let frame = try #require(stack.lastFrame)
        #expect(frame.fromCache)

        rows = SceneHUD.rows(
            specs: content.layers, stack: stack, textures: textures, meter: meter, target: (Self.width, Self.height))
        #expect(rows.map(\.state) == [.cached, .cached, .blank, .stacked])
        for row in rows {
            // Each box is the one the compositor stacks the layer in.
            if row.state == .cached || row.state == .stacked {
                let rect = try #require(stack.box(row.index))
                #expect(row.box == HUDRow.Box(x: rect.x, y: rect.y, width: rect.width, height: rect.height))
                #expect(frame.stacked.contains(row.index) || stack.cachedLayers.contains(row.index))
            } else {
                #expect(row.box == nil)
                #expect(!frame.stacked.contains(row.index) && !stack.cachedLayers.contains(row.index))
            }
            #expect(row.cadence == content.layers[row.index].cadence)
            #expect(row.name == "layer \(row.index)")
        }
        #expect(rows[0].box == HUDRow.Box(x: 0, y: 0, width: 8, height: 4))
        #expect(rows[3].box == HUDRow.Box(x: 6, y: 2, width: 1, height: 1))
        // Redraws as the frames redrew them, and the compositor ran with each frame.
        #expect(rows.map(\.redraws) == [1, 1, 1, 5])
        #expect(meter.compose.redraws == 5)

        let lines = SceneHUD.lines(
            rows: rows, compose: meter.compose, gather: meter.gather,
            guardLine: SceneHUD.GuardLine(
                level: .full, guardsOwn: .coarse, judged: GPUGuard.Judged(ms: 12.5, longFrames: 0, maxMs: 0.8),
                motion: .moving(light: false)))
        #expect(lines[0] == "guard 1pt (held; the guard says 2pt) · 12.5 of 75 ms/s (17%), 0 long, longest 0.80 ms · motion full")
        #expect(lines.count == 2 + rows.count)
        #expect(lines[2].hasPrefix("0 layer 0 c48 · 1/s "))
        #expect(lines[2].hasSuffix("· cached 0,0 8x4"))
        #expect(lines[4].hasPrefix("2 layer 2 c1 · 1/s - · blank -"))
        #expect(lines[5].hasSuffix("· stacked 6,2 1x1"))

        // The timer gives each pass that drew its GPU time, and none to the blank one.
        guard timer != nil else { return }
        #expect(rows[3].msPerDraw.map { $0 > 0 } == true)
        #expect(rows[0].msPerDraw.map { $0 > 0 } == true)
        #expect(rows[2].msPerDraw == nil)
        #expect(meter.compose.msPerDraw.map { $0 > 0 } == true)
    }

    @Test func theMeterCountsOneSecondAtATime() {
        var meter = HUDMeter(count: 2)
        meter.drew([0, 1])
        meter.drew([1])
        meter.timed([(layer: 1, ms: 0.25), (layer: 1, ms: 0.75), (layer: 0, ms: nil), (layer: -1, ms: 0.1)])
        #expect(meter.layers.map(\.redraws) == [0, 0])
        meter.close()
        #expect(meter.layers.map(\.redraws) == [1, 2])
        #expect(meter.layers[1].msPerDraw == 0.5)
        #expect(meter.layers[0].msPerDraw == nil)
        #expect(meter.compose.redraws == 2)
        #expect(meter.compose.msPerDraw == 0.1)
        meter.close()
        #expect(meter.layers.map(\.redraws) == [0, 0])
    }

    @Test func aGathersTimeIsItsOwn() {
        var meter = HUDMeter(count: 1)
        meter.drew([0])
        meter.timed([(layer: LayerTimer.gather, ms: 0.4), (layer: -1, ms: 1.0), (layer: 0, ms: 2.0)])
        meter.close()
        #expect(meter.gather.ms == 0.4)
        #expect(meter.gather.msPerDraw == 0.4)
        #expect(meter.compose.ms == 1.0)
        #expect(meter.layers[0].ms == 2.0)

        let guardLine = SceneHUD.GuardLine(level: .full, guardsOwn: nil, judged: nil, motion: .moving(light: false))
        let row = HUDRow(
            index: 0, name: "glyphs", cadence: .everyTicks(1), coarse: false, box: nil, state: .stacked, redraws: 1,
            msPerDraw: 2)
        let gathered = SceneHUD.lines(rows: [row], compose: meter.compose, gather: meter.gather, guardLine: guardLine)
        #expect(gathered.filter { $0.hasPrefix("gather ") }.count == 1, "\(gathered)")
        #expect(gathered.contains("gather 1/s 0.400 ms"), "\(gathered)")

        // A second without a gather shows no line of it.
        meter.close()
        let none = SceneHUD.lines(rows: [row], compose: meter.compose, gather: meter.gather, guardLine: guardLine)
        #expect(!none.contains { $0.hasPrefix("gather") }, "\(none)")
    }

    @Test func theTonePassAndTheGatherToToneHaveLinesOfTheirOwn() {
        var meter = HUDMeter(count: 1)
        meter.drew([0])
        meter.timed([
            (layer: LayerTimer.tone, ms: 0.3), (layer: LayerTimer.toneGather, ms: 0.2), (layer: LayerTimer.gather, ms: 0.4),
            (layer: -1, ms: 1.0), (layer: 0, ms: 2.0),
        ])
        meter.close()

        let guardLine = SceneHUD.GuardLine(level: .full, guardsOwn: nil, judged: nil, motion: .moving(light: false))
        let row = HUDRow(
            index: 0, name: "glyphs", cadence: .everyTicks(1), coarse: false, box: nil, state: .stacked, redraws: 1,
            msPerDraw: 2)
        let toned = SceneHUD.lines(
            rows: [row], compose: meter.compose, gather: meter.gather, tone: meter.tone, toneGather: meter.toneGather,
            guardLine: guardLine)
        #expect(toned.contains("tone 1/s 0.300 ms"), "\(toned)")
        #expect(toned.contains("gather-tone 1/s 0.200 ms"), "\(toned)")
        // Neither is the compositor's nor the gather's.
        #expect(toned.contains("compose 1/s 1.000 ms"), "\(toned)")
        #expect(toned.contains("gather 1/s 0.400 ms"), "\(toned)")

        // A second without them shows neither line.
        meter.drew([0])
        meter.timed([(layer: -1, ms: 1.0), (layer: 0, ms: 2.0)])
        meter.close()
        let plain = SceneHUD.lines(
            rows: [row], compose: meter.compose, gather: meter.gather, tone: meter.tone, toneGather: meter.toneGather,
            guardLine: guardLine)
        #expect(!plain.contains { $0.hasPrefix("tone") || $0.hasPrefix("gather-tone") }, "\(plain)")
        #expect(plain.contains("compose 1/s 1.000 ms"), "\(plain)")
    }

    @Test func theStatsAloneTimeNoPassAndCarryNone() {
        // A cost run writes the stats alone: its frames carry no per-pass timer and its line no pass.
        #expect(!SceneView.timesPasses(hud: false, stats: true, passStats: false))
        #expect(!SceneView.statsCarryPasses(hud: false, passStats: false))
        // The passes are timed and carried with COZYDEV_PASS_STATS=1 or with the developer view.
        #expect(SceneView.timesPasses(hud: false, stats: true, passStats: true))
        #expect(SceneView.statsCarryPasses(hud: false, passStats: true))
        #expect(SceneView.timesPasses(hud: true, stats: false, passStats: false))
        #expect(SceneView.statsCarryPasses(hud: true, passStats: false))
        // Nothing asks for them: no timer.
        #expect(!SceneView.timesPasses(hud: false, stats: false, passStats: true))
    }
}
