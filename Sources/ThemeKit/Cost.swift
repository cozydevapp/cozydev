import CozyCore
import Foundation
import Metal
import SceneEngine

/// What one layer costs on one grid: timed alone, and drawn as often as the live run drew it.
public struct LayerCost: Equatable, Codable {
    public var name: String
    /// The doc's cadence in ticks; 0 is drawn on change only. The compositor's row has 1: it runs with every frame
    /// that draws.
    public var cadence: Int
    /// This layer's own texture: the base grid, or half of it when it coarsens in a coarse run.
    public var width: Int
    public var height: Int
    /// The median and the longest of its timed draws, each alone in its own command buffer, back to back: at the
    /// clock a busy GPU runs at, which is faster than the one it idles down to between frames at 24 Hz.
    public var msPerDraw: Double
    public var maxMs: Double
    /// Draws a second: 24 / cadence, or the number of times its revision changed in the live run a second,
    /// whichever is smaller. For a layer not sampled, 24 / cadence, the most it can draw.
    public var draws: Double
    /// Whether the live run sampled the layer: false when it was due at most once, its period reaching past the
    /// run's end, so the run cannot say how often it changes. A layer drawn on change only is always sampled.
    public var sampled: Bool
    /// msPerDraw × draws.
    public var msPerSecond: Double
    /// Its texture's memory, four bytes a texel (ruling W5). The compositor's row has 0: what it draws into is the
    /// window's drawable, which the scene's layers do not hold.
    public var textureBytes: Int
    /// The part of the window the layer draws, in its texture's pixels: what its items' boxes or its engine kind's
    /// quads cover, over the rows' timed ticks (the 240 draws a layer). Nil where the engine says none (the sky, the man's layer, the
    /// compositor) and in a report from before it was counted. `width` and `height` stay the texture's.
    public var box: PixelRect? = nil
}

extension LayerCost {
    /// A report written before `sampled` was counted reads as sampled.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            name: try c.decode(String.self, forKey: .name), cadence: try c.decode(Int.self, forKey: .cadence),
            width: try c.decode(Int.self, forKey: .width), height: try c.decode(Int.self, forKey: .height),
            msPerDraw: try c.decode(Double.self, forKey: .msPerDraw), maxMs: try c.decode(Double.self, forKey: .maxMs),
            draws: try c.decode(Double.self, forKey: .draws),
            sampled: try c.decodeIfPresent(Bool.self, forKey: .sampled) ?? true,
            msPerSecond: try c.decode(Double.self, forKey: .msPerSecond),
            textureBytes: try c.decode(Int.self, forKey: .textureBytes),
            box: try c.decodeIfPresent(PixelRect.self, forKey: .box))
    }
}

/// The live run: `seconds` on the real schedule at 24 Hz, every frame that drew, as the app's guard counts them.
public struct LiveCost: Equatable, Codable {
    public var seconds: Double
    /// Command buffers made: frames with at least one layer whose revision changed.
    public var frames: Int
    /// Their measured GPU time, gpuEndTime − gpuStartTime, added up.
    public var ms: Double
    /// `GPUGuard.tickOverheadMs` for each tick drawn on: one window draws each frame on its own tick.
    public var overheadMs: Double
    /// The frames' spans, as the guard reads them; the frame line of the budget judges `own` where there is one.
    public var maxFrameMs: Double
    public var medianFrameMs: Double
    /// Frames whose span is over `GPUGuard.frameBudgetMs`, the ones the guard calls long.
    public var longFrames: Int
    /// The costliest whole second of the run as the guard counts it: its frames' time and its ticks' overhead.
    public var worstSecondMs: Double
    /// The frames over `GPUGuard.frameBudgetMs`, longest first and at most 16, each with the layers redrawn in it; nil
    /// in a baseline recorded before they were named.
    public var long: [LongFrame]?

    public struct LongFrame: Codable, Equatable {
        public var tick: Int
        public var ms: Double
        public var layers: [String]
        public init(tick: Int, ms: Double, layers: [String]) {
            self.tick = tick
            self.ms = ms
            self.layers = layers
        }
    }

    /// The frames' own passes; nil in a baseline recorded before they were timed, on a GPU that cannot time them,
    /// and with --spans-only.
    public var own: OwnPasses?

    /// The frames' own passes as the timer measured them: each pass's vertex and fragment stages, the time they cover
    /// together in the frame, without the gaps where the GPU was on other work. The 2 ms a frame is held to applies to these.
    public struct OwnPasses: Codable, Equatable {
        /// Added up over the timed frames.
        public var ms: Double
        public var maxFrameMs: Double
        public var medianFrameMs: Double
        /// Timed frames over `GPUGuard.frameBudgetMs`.
        public var longFrames: Int
        /// Those frames and the untimed frames whose spans are over it, longest first and at most `Cost.mostLongFrames`,
        /// each with the layers redrawn in it.
        public var long: [LongFrame]?
        /// Drawn frames without a time of their own: the timer had no buffer for them, or none of their passes
        /// could be read.
        public var untimed: Int
        /// The untimed frames' longest span and how many of them are over `GPUGuard.frameBudgetMs`: with no time of
        /// their own they are judged on their spans. Nil without untimed frames.
        public var untimedMaxSpanMs: Double?
        public var untimedLongFrames: Int?

        public init(
            ms: Double, maxFrameMs: Double, medianFrameMs: Double, longFrames: Int, long: [LongFrame]?, untimed: Int,
            untimedMaxSpanMs: Double? = nil, untimedLongFrames: Int? = nil
        ) {
            self.ms = ms
            self.maxFrameMs = maxFrameMs
            self.medianFrameMs = medianFrameMs
            self.longFrames = longFrames
            self.long = long
            self.untimed = untimed
            self.untimedMaxSpanMs = untimedMaxSpanMs
            self.untimedLongFrames = untimedLongFrames
        }

        /// What the frame line judges: the timed frames' own passes, and the untimed frames' spans.
        var judgedMs: Double { max(maxFrameMs, untimedMaxSpanMs ?? 0) }
        /// The frames over the 2 ms the frame line counts.
        var judgedLongFrames: Int { longFrames + (untimedLongFrames ?? 0) }
    }

    /// The run's measured time and overhead a second.
    public var msPerSecond: Double { seconds > 0 ? (ms + overheadMs) / seconds : 0 }

    /// What the frame line of the budget judges: the own passes' longest, an untimed frame's span where that is
    /// longer, or the spans' where nothing was timed.
    public var judgedFrameMs: Double { own?.judgedMs ?? maxFrameMs }
}

extension LiveCost {
    private enum Written: String, CodingKey { case msPerSecond }

    /// Its fields, and the ms a second the table writes (`msPerSecond`), so `cost --json` holds that number as it is;
    /// a report read back computes it again.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(seconds, forKey: .seconds)
        try c.encode(frames, forKey: .frames)
        try c.encode(ms, forKey: .ms)
        try c.encode(overheadMs, forKey: .overheadMs)
        try c.encode(maxFrameMs, forKey: .maxFrameMs)
        try c.encode(medianFrameMs, forKey: .medianFrameMs)
        try c.encode(longFrames, forKey: .longFrames)
        try c.encode(worstSecondMs, forKey: .worstSecondMs)
        try c.encodeIfPresent(long, forKey: .long)
        try c.encodeIfPresent(own, forKey: .own)
        var written = encoder.container(keyedBy: Written.self)
        try written.encode(msPerSecond, forKey: .msPerSecond)
    }
}

/// One live run on one grid.
public struct GridRun: Equatable, Codable {
    /// false: every layer on the 1-pt base grid; true: the layers that coarsen on 2 pt.
    public var coarse: Bool
    public var layers: [LayerCost]
    /// The compositor's pass as the live run left it (the layers that show, over its cache), drawn every frame
    /// that draws a layer.
    public var compose: LayerCost
    /// The figures (the day's garden, the man, then whoever is with him), drawn over the target on every tick of
    /// the live run as a shot draws them, and timed alone as the layers are; nil for a scene without a man's layer,
    /// and in a report from before they were counted. The app draws them only on a tick they changed, so this is
    /// the most they cost.
    public var figures: LayerCost?
    /// How many layers the compositor stacked in the live run's most common frame, which the compose row is timed
    /// as, how many of them it took from its cache as one copy, and how many live frames were like it; nil in a
    /// report from before the compositor skipped and cached layers.
    public var composeStacked: Int?
    public var composeCached: Int?
    public var composeFrames: Int?
    /// The most the compositor's cache held during the live run, for one window.
    public var cacheBytes: Int?
    /// How many of the live run's frames started from the compositor's cache.
    public var framesFromCache: Int?
    public var live: LiveCost
    /// This process's `accumulatedGPUTime` over the live run, a second of wall clock; nil where macOS gives none.
    public var ioregMsPerSecond: Double?
    /// The plan's bar: no whole second over 50 ms with 0.45 ms a tick, and every frame ≤ 2 ms, counted on its own
    /// passes where they were timed (`LiveCost.judgedFrameMs`). Stricter than the
    /// guard, which is an emergency brake: it trips a second only past 75 ms, only counts long frames, and steps
    /// after two tripping seconds in a row. `cozydev-theme cost` holds a theme to this bar, the design's target.
    public var withinBudget: Bool
    /// Seconds into the run when a fresh GPUGuard, fed its frames as the app feeds it, first changed level; nil if never.
    public var firstStep: Double?

    /// The rows' ms a second added up: the layers', the compositor's and the figures', without the overhead.
    public var rowsMsPerSecond: Double {
        layers.map(\.msPerSecond).reduce(0, +) + compose.msPerSecond + (figures?.msPerSecond ?? 0)
    }

    /// The layer textures' memory on this grid, for one window.
    public var textureBytes: Int { layers.map(\.textureBytes).reduce(0, +) }
}

public struct CostReport: Equatable, Codable {
    /// The base grid's size in scene pixels (1 pt), whatever the run.
    public var width: Int
    public var height: Int
    /// On the base grid, or on the coarse one with --coarse.
    public var run: GridRun
    /// At --size full, a second run with the layers that coarsen on 2 pt.
    public var coarseRun: GridRun?

    /// The gate `cozydev-theme cost` exits by (ruling R28): the guard's own judgement, not the stricter
    /// `withinBudget`. At full screen the design accepts the step to 2 pt, so only the coarse run counts: the guard
    /// must not go on to a still image. Otherwise the one run counts: on the base grid the guard must not leave
    /// 1 pt, and with --coarse it must not leave 2 pt.
    public var guardHolds: Bool { (coarseRun ?? run).firstStep == nil }
}

/// A report set beside a baseline's (Lighthouse's `lighthouse.cost.json`): the live ms a second, overhead included, of the base
/// runs, and whether it is within `Cost.againstLimit` of it.
public struct CostComparison: Equatable {
    public var ratio: Double
    public var within: Bool
}

/// `cozydev-theme cost`: what each layer of a scene costs the GPU, beside what the live run drew and what macOS
/// charged for it, and what the app's guard would make of it.
///
/// A run is a fresh `ShotRun` walked to the options' moment, as a shot is, drawn offscreen through the app's own
/// `SceneRenderer.encodeFrame` into layer textures of the run's grid. One frame redraws every layer first and is
/// not counted, as the app does not count a frame that redraws them all. Then the live run: `seconds` at 24 Hz,
/// each tick waiting for its moment on the wall clock, `FrameSchedule` and `LayerRevisions` deciding what is
/// drawn, each frame that draws composed onto a target of the base grid's size, the figures drawn over it on every
/// tick, `ProcessGPUTime` read before and after. After it, the run walks 240 ticks more and draws each layer alone
/// in its own command buffer at each, the compositor alone and the figures alone: the rows. The grid is held fixed:
/// each frame's time goes to a fresh `GPUGuard` through `firstStep`, which says when the guard would first move
/// rather than moving it.
public enum Cost {
    /// How many times each layer and the compositor are timed alone.
    static let timedDraws = 240
    /// A theme other than Lighthouse costs at most this many times Lighthouse [plan 5's budget].
    public static let againstLimit = 1.25
    static let longestRun: Double = 600

    /// `progress` is told as each part starts (the live run, the layers' rows), so a caller can show the minute is
    /// not hung.
    public static func measure(
        scene: URL, options: ShotOptions, seconds: Double, progress: ((String) -> Void)? = nil
    ) throws -> CostReport {
        guard seconds.isFinite, seconds >= 1, seconds <= longestRun else {
            throw ShotOptionsError("--seconds: \(seconds) is not seconds from 1 to \(Int(longestRun))")
        }
        let file = try Shot.sceneFile(scene)
        let full = options.width == ShotOptions.fullSize.width && options.height == ShotOptions.fullSize.height
        return try Shot.withRendererAlone { renderer in
            let run = try gridRun(file: file, options: options, coarse: options.coarse, seconds: seconds, renderer: renderer, progress: progress)
            let second = full && !options.coarse
                ? try gridRun(file: file, options: options, coarse: true, seconds: seconds, renderer: renderer, progress: progress) : nil
            return CostReport(width: options.width, height: options.height, run: run, coarseRun: second)
        }
    }

    /// Seconds until the guard's first level change over these frames (measured ms and the tick each was drawn on),
    /// one `tick()` a second; nil if it never changes.
    ///
    /// A frame is recorded at its tick's time, tick / 24 s, and the guard is ticked at each whole second, the last
    /// one after the last frame's, so every second the frames reach is closed. The app records a frame when its
    /// command buffer completes instead, a few milliseconds later, so a frame drawn just before a second's end can
    /// count in the next second there: at a boundary the two can differ by a frame in each second, and so by a
    /// second in when the guard steps.
    public static func firstStep(frames: [(ms: Double, tick: Int)]) -> Double? {
        let sorted = frames.sorted { $0.tick < $1.tick }
        guard let last = sorted.last else { return nil }
        var gpuGuard = GPUGuard()
        let start = gpuGuard.level
        let perSecond = Double(FrameSchedule.ticksPerSecond)
        var next = Int((Double(sorted[0].tick) / perSecond).rounded(.down)) + 1
        func tick(until t: Double) -> Double? {
            while Double(next) <= t {
                if gpuGuard.tick(at: Double(next), wantsMotion: true) != start { return Double(next) }
                next += 1
            }
            return nil
        }
        for frame in sorted {
            let t = Double(frame.tick) / perSecond
            if let step = tick(until: t) { return step }
            gpuGuard.record(gpuMs: frame.ms, tick: frame.tick, at: t)
        }
        return tick(until: (Double(last.tick) / perSecond).rounded(.down) + 1)
    }

    public static func compare(_ report: CostReport, against baseline: CostReport) -> CostComparison {
        let now = report.run.live.msPerSecond, then = baseline.run.live.msPerSecond
        let ratio = then > 0 ? now / then : (now > 0 ? Double.infinity : 1)
        return CostComparison(ratio: ratio, within: ratio <= againstLimit)
    }

    // MARK: One run

    static func gridRun(
        file: URL, options given: ShotOptions, coarse: Bool, seconds: Double, renderer: SceneRenderer,
        progress: ((String) -> Void)? = nil
    ) throws -> GridRun {
        var options = given
        options.coarse = coarse
        let shot = try ShotRun(file: file, options: options, renderer: renderer)
        let scene = shot.scene
        let specs = scene.layers
        let width = max(options.width, 1), height = max(options.height, 1)
        let textures = LayerTextures(device: renderer.device)
        textures.resize(
            base: (width, height), coarse: ((width + 1) / 2, (height + 1) / 2), specs: specs, useCoarse: coarse)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget]
        guard let target = renderer.device.makeTexture(descriptor: descriptor) else {
            throw ShotError("no \(width) × \(height) target")
        }
        let still = options.still
        // Each layer's frame on its own texture, as `SceneView` makes it.
        func layerFrames(_ frame: SceneFrame) -> (Int) -> SceneFrame {
            { layer in
                let texture = textures.texture(layer)
                return LiveSchedule.layerFrame(
                    frame, width: texture.width, height: texture.height, coarse: textures.isCoarse(layer), still: still)
            }
        }
        // The figures, drawn over the target as a shot draws them: at a pixel a scene pixel, with the layers above
        // the man's passing in front of them.
        let man = specs.firstIndex(where: \.isMan)
        let figurePipeline: MTLRenderPipelineState?
        do {
            figurePipeline = try man.map { _ in try FigureOverlay.pipeline(renderer) }
        } catch {
            throw ShotError("no pipeline for the figures: \(error)")
        }
        let above = man.map { man in
            specs.indices.filter { $0 > man }.map { (texture: textures.texture($0), coarse: textures.isCoarse($0)) }
        } ?? []
        func encodeFigures(_ draws: [FigureDraw], into buffer: MTLCommandBuffer, timing: LayerTimer.Frame? = nil) {
            guard let figurePipeline else { return }
            for draw in draws {
                FigureOverlay.encode(
                    draw, above: above, scale: 1, offset: .zero, pipeline: figurePipeline, into: buffer, target: target,
                    load: .load, timing: timing)
            }
        }

        // The frames' own passes: each live frame's passes sampled at the ends of their stages, and read back as soon
        // as its command buffer has completed, asked at the top of each tick and once more after the last, so a
        // handful of counter buffers go round however long the run is. None with --spans-only, or on a GPU that
        // cannot sample at stage boundaries. A tick that draws more figures than the timer has room for gets a
        // timer with room for them; the frames begun on the last one are finished by it.
        var timer = options.spansOnly
            ? nil : LayerTimer(device: renderer.device, layers: specs.count, figurePasses: 0, stages: true)
        let timesOwn = timer != nil
        var figureRoom = 0
        var pending: [(timer: LayerTimer, frame: LayerTimer.Frame, buffer: MTLCommandBuffer, index: Int)] = []
        // Each drawn frame's own passes alongside `drawn`; nil until read, and for a frame without a time.
        var own: [Double?] = []
        func finishCompleted() {
            pending.removeAll { frame in
                let status = frame.buffer.status
                guard status == .completed || status == .error else { return false }
                let passes = frame.timer.finishPasses(frame.frame)
                own[frame.index] = status == .completed ? frameOwnMs(passes) : nil
                return true
            }
        }

        // The ticks: the prime frame on the first at or after the options' moment, then the live run's.
        let perSecond = Double(FrameSchedule.ticksPerSecond)
        let ticks = max(Int((seconds * perSecond).rounded()), 1)
        let liveSeconds = Double(ticks) / perSecond
        let prime = Int((options.seconds * perSecond).rounded(.up))
        shot.walk(to: (Double(prime) - 0.5) / perSecond)

        progress?("cost: the live run, \(Int(liveSeconds.rounded())) s\(coarse ? " on the 2-pt grid" : "")")
        var liveSchedule = LiveSchedule(cadences: specs.map(\.cadence))
        // The app's compositor: blank layers skipped, the layers that stand still stacked from its cache.
        let stack = LayerStack(device: renderer.device)
        var fromCache = 0, cacheBytes = 0
        // The live frames' shapes (from the cache or not, what was stacked, what the cache held), each with how many
        // frames had it and the stack as the first of them left it.
        var shapes: [String: (frames: Int, stacked: Int, cached: Int, tick: Int, stack: LayerStack.Snapshot)] = [:]
        var shapeOrder: [String] = []
        var changes = Array(repeating: 0, count: specs.count)
        var dues = Array(repeating: 0, count: specs.count)
        var drawn: [(buffer: MTLCommandBuffer, tick: Int)] = []
        // The layers each drawn frame redrew, by name, alongside `drawn`.
        var drawnLayers: [[String]] = []
        // The live frames that stacked the layers, and the ticks the figures were drawn on.
        var composed = 0, figureTicks = 0
        var noBuffer = false
        var wallStart = Date()
        var gpuBefore: UInt64?
        shot.walk(to: (Double(prime + ticks) + 0.5) / perSecond) { frame in
            let t = frame.time
            // The live run's ticks count from 0, the prime's is −1.
            let k = Int((t * perSecond).rounded()) - prime - 1
            if k >= 0 { Thread.sleep(until: wallStart.addingTimeInterval(Double(k + 1) / perSecond)) }
            finishCompleted()
            let frames = layerFrames(frame)
            let decision = liveSchedule.decide(at: t, still: still) { scene.revision(layer: $0, frame: frames($0)) }
            let due = decision.looked, changed = decision.changed
            if k >= 0 { for layer in due { dues[layer] += 1 } }
            // The figures are drawn on every tick, with the layers' frame or, when no layer changed, in a buffer of
            // their own, as the app draws a frame in which only the man moved.
            let figures = man.map { scene.figureDraws(frame: frames($0)) } ?? []
            guard !changed.isEmpty || !figures.isEmpty else {
                liveSchedule.drew(decision, at: t)
                return
            }
            // The prime frame is not counted, so it is not timed.
            if k >= 0, timesOwn, figures.count > figureRoom {
                figureRoom = figures.count
                timer = LayerTimer(device: renderer.device, layers: specs.count, figurePasses: figureRoom, stages: true)
            }
            let timing = k >= 0 ? timer?.begin() : nil
            let buffer: MTLCommandBuffer
            if changed.isEmpty {
                guard let made = renderer.queue.makeCommandBuffer() else {
                    noBuffer = true
                    return
                }
                made.label = "figures"
                buffer = made
            } else {
                buffer = renderer.encodeFrame(
                    content: scene, textures: textures, due: changed, frame: frames, target: target, stack: stack,
                    tick: k, timing: timing)
            }
            encodeFigures(figures, into: buffer, timing: timing)
            buffer.commit()
            liveSchedule.drew(decision, at: t)
            if k < 0 {
                buffer.waitUntilCompleted()
                wallStart = Date()
                gpuBefore = ProcessGPUTime.now()
                return
            }
            if let timer, let timing { pending.append((timer, timing, buffer, drawn.count)) }
            if timesOwn { own.append(nil) }
            drawn.append((buffer, k))
            drawnLayers.append(changed.map { specs[$0].name })
            if !figures.isEmpty { figureTicks += 1 }
            guard !changed.isEmpty else { return }
            composed += 1
            for layer in changed { changes[layer] += 1 }
            if stack.lastFrame?.fromCache == true { fromCache += 1 }
            cacheBytes = max(cacheBytes, stack.cacheBytes)
            let plan = stack.lastFrame
            let shape = "\(plan?.fromCache == true) \(plan?.stacked ?? []) \(stack.cachedLayers)"
            if shapes[shape] == nil {
                shapeOrder.append(shape)
                shapes[shape] = (
                    0, (plan?.stacked.count ?? 0) + stack.cachedLayers.count, stack.cachedLayers.count, k,
                    stack.snapshot())
            }
            shapes[shape]?.frames += 1
        }
        guard !noBuffer else { throw ShotError("no command buffer for the figures") }
        for frame in drawn { frame.buffer.waitUntilCompleted() }
        let wall = Date().timeIntervalSince(wallStart)
        let gpuAfter = ProcessGPUTime.now()
        finishCompleted()
        guard drawn.allSatisfy({ $0.buffer.status == .completed }) else { throw ShotError("a live frame did not complete") }
        let times = drawn.map { ($0.buffer.gpuEndTime - $0.buffer.gpuStartTime) * 1000 }
        let live = liveCost(
            times: times, own: timesOwn ? own : nil, ticks: drawn.map(\.tick), layers: drawnLayers, seconds: liveSeconds)
        var ioreg: Double?
        if let gpuBefore, let gpuAfter, gpuAfter >= gpuBefore, wall > 0 {
            ioreg = Double(gpuAfter - gpuBefore) / 1e6 / wall
        }

        // The rows: each layer alone, then the compositor alone, then the figures alone, at each of the next ticks.
        // The compositor is timed as the live run's most common frame left it, at that frame's tick: the stack keeps
        // its split and cache.
        // Its cache is not rebuilt for the layers drawn alone, so what it shows is stale, but its cost is that
        // frame's.
        let common = shapeOrder.max { (shapes[$0]?.frames ?? 0) < (shapes[$1]?.frames ?? 0) }.flatMap { shapes[$0] }
        var alone = Array(repeating: [Double](), count: specs.count)
        var stacked: [Double] = []
        var figureTimes: [Double] = []
        // What each layer draws, over the timed ticks, as the engine says it: asked for each tick before the layer is encoded.
        var boxes = [LayerBox?](repeating: nil, count: specs.count)
        var incomplete = false
        func timed(_ buffer: MTLCommandBuffer) -> Double {
            buffer.commit()
            buffer.waitUntilCompleted()
            if buffer.status != .completed { incomplete = true }
            return (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
        }
        progress?("cost: the rows, \(timedDraws) draws a layer")
        let timedFrom = prime + ticks + 1
        shot.walk(to: (Double(timedFrom + timedDraws) - 0.5) / perSecond) { frame in
            let frames = layerFrames(frame)
            for layer in specs.indices {
                if let box = scene.box(layer: layer, frame: frames(layer)) {
                    boxes[layer] = boxes[layer].map { $0.union(box) } ?? box
                }
                guard let buffer = renderer.queue.makeCommandBuffer() else {
                    incomplete = true
                    continue
                }
                let pass = MTLRenderPassDescriptor()
                pass.colorAttachments[0].texture = textures.texture(layer)
                pass.colorAttachments[0].loadAction = .clear
                pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
                pass.colorAttachments[0].storeAction = .store
                guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else {
                    incomplete = true
                    continue
                }
                scene.encode(layer: layer, frame: frames(layer), into: encoder)
                encoder.endEncoding()
                alone[layer].append(timed(buffer))
            }
            // No layer due: the frame is the compositor's pass alone.
            if let common { stack.restore(common.stack) }
            stacked.append(timed(renderer.encodeFrame(
                content: scene, textures: textures, due: [], frame: frames, target: target, stack: stack,
                tick: common?.tick ?? 0)))
            // The figures alone, over what the target holds, on a tick they are in sight.
            let figures = man.map { scene.figureDraws(frame: frames($0)) } ?? []
            if !figures.isEmpty {
                if let buffer = renderer.queue.makeCommandBuffer() {
                    encodeFigures(figures, into: buffer)
                    figureTimes.append(timed(buffer))
                } else {
                    incomplete = true
                }
            }
        }
        guard !incomplete else { throw ShotError("a timed draw did not complete") }

        let layers = specs.indices.map { i -> LayerCost in
            let cadence = scene.doc.layers[i].cadence
            let changed = Double(changes[i]) / liveSeconds
            // A layer due at most once in the run was not sampled: its period reaches past the run's end, so its
            // cadence's rate stands in, as the most it can draw.
            let sampled = cadence <= 0 || dues[i] > 1
            let most = cadence > 0 ? perSecond / Double(cadence) : 0
            let draws = cadence > 0 ? (sampled ? min(most, changed) : most) : changed
            let texture = textures.texture(i)
            var layer = row(
                name: specs[i].name, cadence: cadence, width: texture.width, height: texture.height, times: alone[i],
                draws: draws, sampled: sampled, textureBytes: texture.width * texture.height * 4)
            layer.box = boxes[i].flatMap { Self.pixelBox($0, width: texture.width, height: texture.height) }
            return layer
        }
        let compose = row(
            name: "compose", cadence: 1, width: width, height: height, times: stacked,
            draws: Double(composed) / liveSeconds, sampled: true, textureBytes: 0)
        // The figures' row has the target's size, which they are drawn onto, and no texture of their own.
        let figures = man.map { _ in
            row(
                name: "figures", cadence: 1, width: width, height: height, times: figureTimes,
                draws: Double(figureTicks) / liveSeconds, sampled: true, textureBytes: 0)
        }
        let within = Cost.meetsTarget(worstSecondMs: live.worstSecondMs, maxFrameMs: live.judgedFrameMs)
        return GridRun(
            coarse: coarse, layers: layers, compose: compose, figures: figures,
            composeStacked: common?.stacked ?? specs.count, composeCached: common?.cached ?? 0,
            composeFrames: common?.frames ?? 0, cacheBytes: cacheBytes, framesFromCache: fromCache, live: live,
            ioregMsPerSecond: ioreg,
            withinBudget: within, firstStep: firstStep(frames: Array(zip(times, drawn.map(\.tick))).map { (ms: $0.0, tick: $0.1) }))
    }

    /// The design's target, which the cost gate holds a theme to: no whole second over 50 ms and no frame over 2 ms.
    static func meetsTarget(worstSecondMs: Double, maxFrameMs: Double) -> Bool {
        worstSecondMs <= GPUGuard.targetSecondMs && maxFrameMs <= GPUGuard.frameBudgetMs
    }

    /// A layer's box held inside its texture; nil where it covers none of it.
    static func pixelBox(_ box: LayerBox, width: Int, height: Int) -> PixelRect? {
        let x0 = max(box.x0, 0), y0 = max(box.y0, 0), x1 = min(box.x1, width), y1 = min(box.y1, height)
        return x1 > x0 && y1 > y0 ? PixelRect(x: x0, y: y0, w: x1 - x0, h: y1 - y0) : nil
    }

    static func row(
        name: String, cadence: Int, width: Int, height: Int, times: [Double], draws: Double, sampled: Bool,
        textureBytes: Int
    ) -> LayerCost {
        let sorted = times.sorted()
        let median = sorted.isEmpty ? 0 : sorted[sorted.count / 2]
        return LayerCost(
            name: name, cadence: cadence, width: width, height: height, msPerDraw: median, maxMs: sorted.last ?? 0,
            draws: draws, sampled: sampled, msPerSecond: median * draws, textureBytes: textureBytes)
    }

    /// A frame's own passes: the time the stages of the passes that drew cover together, so passes the GPU runs side
    /// by side count once and the time never passes the frame's span. A pass that drew nothing has no stages.
    static func ownMs(_ passes: [LayerTimer.PassTime]) -> Double {
        var covered = 0.0, reached = -Double.infinity
        for stage in passes.flatMap(\.stages).sorted(by: { $0.lowerBound < $1.lowerBound }) {
            covered += max(stage.upperBound - max(stage.lowerBound, reached), 0)
            reached = max(reached, stage.upperBound)
        }
        return covered
    }

    /// A frame's own passes as `ownMs` counts them, or nil for a frame without a time of its own: no passes read back,
    /// or passes that drew none of which could be read. One unread pass beside read ones adds nothing: a pass whose
    /// draws gave no fragments may write no stage samples.
    static func frameOwnMs(_ passes: [LayerTimer.PassTime]) -> Double? {
        let drawing = passes.filter(\.drew)
        guard !passes.isEmpty, drawing.isEmpty || drawing.contains(where: { !$0.stages.isEmpty }) else { return nil }
        return ownMs(passes)
    }

    /// The live frames as the guard counts them: each second's frames and 0.45 ms for each of its ticks. `times` are
    /// the frames' spans, which everything but the frame line is counted on; `own` their own passes alongside, nil
    /// for a frame the timer could not time, or nil altogether when there was no timer.
    static func liveCost(times: [Double], own: [Double?]?, ticks: [Int], layers: [[String]], seconds: Double) -> LiveCost {
        var live = spans(times: times, ticks: ticks, layers: layers, seconds: seconds)
        live.own = own.map { own in
            let timed = zip(zip(ticks, own), layers).compactMap { frame in
                frame.0.1.map { (tick: frame.0.0, ms: $0, layers: frame.1) }
            }
            let sorted = timed.map(\.ms).sorted()
            // The untimed frames at their spans, which the frame line judges them on.
            let untimed = zip(zip(ticks, zip(times, own)), layers).compactMap { frame in
                frame.0.1.1 == nil ? (tick: frame.0.0, ms: frame.0.1.0, layers: frame.1) : nil
            }
            let untimedSpans = untimed.map(\.ms)
            return LiveCost.OwnPasses(
                ms: sorted.reduce(0, +), maxFrameMs: sorted.last ?? 0,
                medianFrameMs: sorted.isEmpty ? 0 : sorted[sorted.count / 2],
                longFrames: sorted.filter { $0 > GPUGuard.frameBudgetMs }.count, long: longFrames(timed + untimed),
                untimed: own.count - timed.count, untimedMaxSpanMs: untimedSpans.max(),
                untimedLongFrames: untimedSpans.isEmpty ? nil : untimedSpans.filter { $0 > GPUGuard.frameBudgetMs }.count)
        }
        return live
    }

    /// The live run counted on the frames' spans alone.
    private static func spans(times: [Double], ticks: [Int], layers: [[String]], seconds: Double) -> LiveCost {
        let sorted = times.sorted()
        var bySecond: [Int: (ms: Double, ticks: Set<Int>)] = [:]
        for (ms, tick) in zip(times, ticks) {
            bySecond[tick / FrameSchedule.ticksPerSecond, default: (0, [])].ms += ms
            bySecond[tick / FrameSchedule.ticksPerSecond, default: (0, [])].ticks.insert(tick)
        }
        let worst = bySecond.values.map { $0.ms + Double($0.ticks.count) * GPUGuard.tickOverheadMs }.max() ?? 0
        return LiveCost(
            seconds: seconds, frames: times.count, ms: times.reduce(0, +),
            overheadMs: Double(Set(ticks).count) * GPUGuard.tickOverheadMs, maxFrameMs: sorted.last ?? 0,
            medianFrameMs: sorted.isEmpty ? 0 : sorted[sorted.count / 2],
            longFrames: times.filter { $0 > GPUGuard.frameBudgetMs }.count, worstSecondMs: worst,
            long: longFrames(zip(zip(ticks, times), layers).map { (tick: $0.0.0, ms: $0.0.1, layers: $0.1) }))
    }

    /// The most long frames a report names.
    static let mostLongFrames = 16

    /// The frames over the budget's 2 ms, longest first, at most 16, each with the layers redrawn in it.
    public static func longFrames(_ frames: [(tick: Int, ms: Double, layers: [String])]) -> [LiveCost.LongFrame] {
        frames.filter { $0.ms > GPUGuard.frameBudgetMs }
            .sorted { $0.ms != $1.ms ? $0.ms > $1.ms : $0.tick < $1.tick }
            .prefix(mostLongFrames)
            .map { LiveCost.LongFrame(tick: $0.tick, ms: $0.ms, layers: $0.layers) }
    }
}

// MARK: The table

extension CostReport {
    /// Markdown, for the write-up; the header names the size and each run's grid. At full screen it ends with one
    /// line for the reader: whether full screen holds at 1 pt or the guard steps to 2 pt, and whether 2 pt then holds.
    /// `notes` go after the runs and before that line, such as the comparison with a baseline.
    public func table(notes: [String] = []) -> String {
        var lines: [String] = []
        for run in [run] + (coarseRun.map { [$0] } ?? []) {
            if !lines.isEmpty { lines.append("") }
            lines += section(run)
        }
        lines.append("")
        lines.append(
            "One slow frame: it fails the budget line above (every frame's own passes ≤ 2 ms), but the guard never moves for it. "
                + "The guard is an emergency brake: it counts long frames without acting on them, trips a second only "
                + "over 75 ms with 0.45 ms a tick, and steps down after 2 tripping seconds in a row.")
        if !notes.isEmpty {
            lines.append("")
            lines += notes
        }
        if let coarseRun {
            lines.append("")
            lines.append(verdict(base: run, coarse: coarseRun))
        }
        return lines.joined(separator: "\n")
    }

    private func grid(_ run: GridRun) -> String {
        guard run.coarse else { return "the 1-pt grid, every layer \(width) × \(height)" }
        let coarsened = run.layers.filter { $0.width != width || $0.height != height }
        let size = coarsened.first.map { "\($0.width) × \($0.height)" } ?? "\((width + 1) / 2) × \((height + 1) / 2)"
        return "the 2-pt grid, \(coarsened.count) of \(run.layers.count) layers at \(size), the rest \(width) × \(height)"
    }

    private func section(_ run: GridRun) -> [String] {
        func f(_ value: Double, _ digits: Int = 3) -> String { String(format: "%.\(digits)f", value) }
        func mb(_ bytes: Int) -> String { String(format: "%.1f", Double(bytes) / 1e6) }
        var lines = [
            "## \(width) × \(height) pt on \(grid(run))",
            "",
            "| layer | cadence | texture | ms a draw | max ms | draws a second | ms a second | texture MB |",
            "|---|---:|---|---:|---:|---:|---:|---:|",
        ]
        for layer in run.layers {
            let cadence = layer.cadence > 0 ? String(layer.cadence) : "on change"
            let draws = layer.sampled ? f(layer.draws, 2) : "≤ \(f(layer.draws, 2)), not sampled (period ≥ run)"
            let perSecond = layer.sampled ? f(layer.msPerSecond) : "≤ \(f(layer.msPerSecond))"
            lines.append(
                "| \(layer.name) | \(cadence) | \(layer.width) × \(layer.height) | \(f(layer.msPerDraw)) | \(f(layer.maxMs)) "
                    + "| \(draws) | \(perSecond) | \(mb(layer.textureBytes)) |")
        }
        let c = run.compose
        var stacked = "\(run.layers.count) layers"
        if let shown = run.composeStacked, let cached = run.composeCached {
            stacked = "\(shown) of \(run.layers.count) layers" + (cached > 0 ? ", \(cached) from the cache" : "")
            if let frames = run.composeFrames { stacked += "; as \(frames) of \(run.live.frames) live frames" }
        }
        lines.append(
            "| compose (\(stacked)) | every frame | \(c.width) × \(c.height) | \(f(c.msPerDraw)) "
                + "| \(f(c.maxMs)) | \(f(c.draws, 2)) | \(f(c.msPerSecond)) | — |")
        if let g = run.figures {
            lines.append(
                "| figures | every tick | \(g.width) × \(g.height) | \(f(g.msPerDraw)) | \(f(g.maxMs)) "
                    + "| \(f(g.draws, 2)) | \(f(g.msPerSecond)) | — |")
        }
        lines.append("| rows | | | | | | \(f(run.rowsMsPerSecond)) | \(mb(run.textureBytes)) |")
        lines.append("")
        let live = run.live
        // The own passes first, which the frame line judges, then the spans, which say how disturbed the Mac was.
        var liveLine = "live, \(f(live.seconds, 0)) s at 24 Hz: \(live.frames) frames, "
        if let own = live.own {
            liveLine += "own passes median \(f(own.medianFrameMs)) ms, max \(f(own.maxFrameMs)) ms, "
                + "\(own.longFrames) over 2 ms"
                + (own.untimed > 0
                    ? ", \(own.untimed) untimed, judged on their spans (max \(f(own.untimedMaxSpanMs ?? 0)) ms, "
                        + "\(own.untimedLongFrames ?? 0) over 2 ms)" : "")
            liveLine += "; spans max \(f(live.maxFrameMs)) ms, \(live.longFrames) over 2 ms: the Mac, not the theme"
        } else {
            liveLine += "spans median \(f(live.medianFrameMs)) ms, max \(f(live.maxFrameMs)) ms, \(live.longFrames) over 2 ms"
        }
        liveLine += "; \(f(live.ms / live.seconds)) ms/s measured + \(f(live.overheadMs / live.seconds)) overhead = "
            + "\(f(live.msPerSecond)) ms/s, worst second \(f(live.worstSecondMs)) ms"
        lines.append(liveLine)
        if let own = live.own {
            lines.append(
                "own passes: \(f(own.ms / live.seconds)) ms/s (beside the \(f(live.ms / live.seconds)) ms/s the spans add up "
                    + "to; compared with nothing)")
        } else {
            lines.append(
                "own passes: not timed (--spans-only, a GPU that cannot sample at stage boundaries, or a baseline from before); "
                    + "the frame line judges the spans")
        }
        if let cached = run.framesFromCache {
            lines.append(
                "compositor: \(cached) of \(live.frames) live frames started from its cache; the compose row is timed "
                    + "as the run's most common frame")
        }
        // The rows are timed back to back, which keeps the GPU's clock up; at 24 Hz it idles between frames and runs
        // slower, so the live run, which is what the guard sees, can cost several times the rows.
        if run.rowsMsPerSecond > 0 {
            lines.append(
                "rows: \(f(run.rowsMsPerSecond)) ms/s timed back to back; the live run measured "
                    + "\(f(live.ms / live.seconds / run.rowsMsPerSecond, 1)) × that at 24 Hz")
        }
        lines.append(run.ioregMsPerSecond.map { "ioreg: \(f($0)) ms/s (this process, over the live run)" } ?? "ioreg: none")
        lines.append(
            "layer textures: \(mb(run.textureBytes)) MB a window (\(run.layers.count) layers, 4 bytes a texel)"
                + (run.cacheBytes.map { $0 > 0 ? ", and the compositor's cache \(mb($0)) MB" : "" } ?? ""))
        if run.withinBudget {
            lines.append("budget: within (worst second \(f(live.worstSecondMs, 1)) of \(f(GPUGuard.targetSecondMs, 0)) ms, every frame's \(live.own == nil ? "span" : "own passes") ≤ 2 ms\((live.own?.untimed ?? 0) > 0 ? ", the untimed frames' spans with them" : ""))")
        } else {
            var over: [String] = []
            if live.worstSecondMs > GPUGuard.targetSecondMs { over.append("worst second \(f(live.worstSecondMs, 1)) ms, over \(f(GPUGuard.targetSecondMs, 0))") }
            if live.judgedFrameMs > GPUGuard.frameBudgetMs {
                let long = live.own?.judgedLongFrames ?? live.longFrames
                over.append("\(long) frame\(long == 1 ? "" : "s") over 2 ms, the longest \(f(live.judgedFrameMs)) ms")
            }
            lines.append("budget: over (\(over.joined(separator: "; ")))")
        }
        // The own passes' longest where they were timed, else the spans'.
        if let longest = (live.own.map(\.long) ?? live.long)?.first {
            let names = longest.layers.isEmpty ? "the figures alone" : longest.layers.map(Printable.name).joined(separator: ", ")
            lines.append("longest frame: \(f(longest.ms)) ms at tick \(longest.tick), redrawing \(names)")
        }
        lines.append(
            run.firstStep.map { "guard: a fresh guard would step down after \(f($0, 0)) s" }
                ?? "guard: a fresh guard did not move in \(f(live.seconds, 0)) s")
        return lines
    }

    private func verdict(base: GridRun, coarse: GridRun) -> String {
        func s(_ value: Double) -> String { String(format: "%.0f", value) }
        let first = base.firstStep.map { "Full screen does not hold at 1 pt: the guard steps to 2 pt after \(s($0)) s." }
            ?? "Full screen holds at 1 pt: the guard did not move in \(s(base.live.seconds)) s."
        let then = coarse.firstStep.map { " At 2 pt it would go on to a still image after \(s($0)) s." }
            ?? " At 2 pt it holds: the guard did not move in \(s(coarse.live.seconds)) s."
        return first + then
    }
}
