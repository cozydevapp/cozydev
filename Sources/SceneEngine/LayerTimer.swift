import Foundation
import Metal

/// Each pass's own GPU time in a frame, for the developer view and for a cost run: timestamps sampled into a
/// counter sample buffer at the ends of a pass's stages and read back when the frame has completed. Only a frame
/// drawn with a timer's frame carries them, so they never touch the app's frames otherwise.
///
/// A timer made without `stages` samples a pass twice, at the start of its vertex stage and at the end of its
/// fragment stage, which gives the pass's span. One made with `stages` samples all four ends of the two stages, which
/// gives the span and also the time the stages themselves worked, without the gaps where the GPU was on other work.
///
/// A layer's pass that draws nothing is given no time: the GPU may skip its stages and leave its samples unwritten,
/// so what they hold says nothing. On Apple's GPUs the timestamps are already
/// nanoseconds of the CPU's clock; the timer still scales them by the two clocks read together, as Metal asks.
/// A Mac whose GPU cannot sample at stage boundaries gets no timer at all.
public final class LayerTimer {
    /// The figures' passes in a frame's rows.
    public static let figures = -2
    /// The gather's pass, which gathers a glyph theme's clouds in characters into their cells (R10): timed by itself,
    /// apart from the scene's layer and from the compositor.
    public static let gather = -3
    /// The tone grid's pass, which lays a toned theme's showing tone entries into the tone grid (R7, R13): timed by
    /// itself, apart from the compositor. The toned image is drawn in the target's pass and counted with the
    /// compositor.
    public static let tone = -4
    /// The gather to tone, which gathers a toned theme's clouds in tone to the tone grid (R10, R13): timed by itself.
    public static let toneGather = -5

    /// One pass's times in a frame.
    public struct PassTime: Equatable, Sendable {
        /// The layer the pass drew; -1 is the compositor's own passes, `figures` the figures', `gather` the gather's,
        /// `tone` the tone grid's and `toneGather` the gather to tone's.
        public var layer: Int
        /// The pass's two stages' own times added; nil without `stages` or for a pass that drew nothing.
        public var stagesMs: Double?
        /// The two stages' intervals (vertex, then fragment), in ms on the GPU's clock scaled to the CPU's: one clock
        /// for all the passes of a frame, so that intervals of different passes can be set against each other. Empty
        /// without `stages` and for a pass that drew nothing.
        public var stages: [ClosedRange<Double>]
        /// From the vertex stage's start to the fragment stage's end.
        public var spanMs: Double?
        /// Whether the pass drew: one that drew nothing has no time and needs none; one that drew and has none
        /// could not be read.
        public var drew: Bool

        public init(layer: Int, stagesMs: Double?, spanMs: Double?, stages: [ClosedRange<Double>] = [], drew: Bool = true) {
            self.stages = stages
            self.layer = layer
            self.stagesMs = stagesMs
            self.spanMs = spanMs
            self.drew = drew
        }
    }

    /// One frame's samples: which pass each run of samples is.
    public final class Frame {
        let buffer: MTLCounterSampleBuffer
        /// How many of the layers' and the compositor's passes, and how many of the figures', there is room for.
        let limit: Int
        let figureLimit: Int
        let stages: Bool
        /// The layer of each pass sampled, in order; -1 is the compositor's own passes, `figures` the figures'.
        private(set) var passes: [Int] = []
        /// The passes, by their place in `passes`, of layers that drew nothing.
        private(set) var blank: Set<Int> = []
        private var figurePasses = 0
        /// Whether the last pass offered was sampled: one left out for room has no samples to mark.
        private var lastSampled = false
        let calibration: (cpu: MTLTimestamp, gpu: MTLTimestamp)

        init(
            buffer: MTLCounterSampleBuffer, limit: Int, figureLimit: Int, stages: Bool,
            calibration: (MTLTimestamp, MTLTimestamp)
        ) {
            self.buffer = buffer
            self.limit = limit
            self.figureLimit = figureLimit
            self.stages = stages
            self.calibration = calibration
        }

        /// The samples one pass takes in the buffer.
        var samplesPerPass: Int { stages ? 4 : 2 }

        /// Samples the pass into this frame, if there is room; `layer` is -1 for the compositor and `figures` for
        /// a figure.
        func sample(_ pass: MTLRenderPassDescriptor, layer: Int) {
            lastSampled = false
            let figure = layer == LayerTimer.figures
            let room = figure ? figurePasses < figureLimit : passes.count - figurePasses < limit
            guard room, let attachment = pass.sampleBufferAttachments[0] else { return }
            let index = passes.count * samplesPerPass
            attachment.sampleBuffer = buffer
            attachment.startOfVertexSampleIndex = index
            if stages {
                attachment.endOfVertexSampleIndex = index + 1
                attachment.startOfFragmentSampleIndex = index + 2
                attachment.endOfFragmentSampleIndex = index + 3
            } else {
                attachment.endOfVertexSampleIndex = MTLCounterDontSample
                attachment.startOfFragmentSampleIndex = MTLCounterDontSample
                attachment.endOfFragmentSampleIndex = index + 1
            }
            passes.append(layer)
            if figure { figurePasses += 1 }
            lastSampled = true
        }

        /// The pass just offered for `layer` drew nothing.
        func drewNothing(_ layer: Int) {
            if lastSampled, passes.last == layer { blank.insert(passes.count - 1) }
        }
    }

    private let device: MTLDevice
    private let counters: MTLCounterSet
    /// The most passes of the layers' one frame samples: every layer, the cache and the compositor.
    private let limit: Int
    private let figureLimit: Int
    private let stages: Bool
    private let sampleCount: Int
    /// `free` and `calibration` are shared by the thread that begins frames and the one that finishes them.
    private let lock = NSLock()
    private var free: [MTLCounterSampleBuffer] = []
    private var calibration: (cpu: MTLTimestamp, gpu: MTLTimestamp)

    /// A timer for frames of up to `layers` layers and `figurePasses` passes of the figures', or nil where the GPU
    /// cannot sample at stage boundaries. With `stages` each pass is sampled at the four ends of its vertex and
    /// fragment stages, four samples a pass in the counter buffer, not two.
    public init?(device: MTLDevice, layers: Int, figurePasses: Int = 0, stages: Bool = false) {
        guard device.supportsCounterSampling(.atStageBoundary),
            let counters = device.counterSets?.first(where: { $0.name == MTLCommonCounterSet.timestamp.rawValue })
        else { return nil }
        self.device = device
        self.counters = counters
        limit = layers + 2
        figureLimit = max(figurePasses, 0)
        self.stages = stages
        sampleCount = (limit + figureLimit) * (stages ? 4 : 2)
        calibration = device.sampleTimestamps()
    }

    /// A timer for frames of `content`: a pass a layer, the compositor's, and the passes a scene that draws itself
    /// samples beyond them (`SceneSelfDrawing.timedPasses`).
    public convenience init?(device: MTLDevice, content: SceneContent, figurePasses: Int = 0, stages: Bool = false) {
        let more = (content as? SceneSelfDrawing)?.timedPasses ?? 0
        self.init(device: device, layers: content.layers.count + more, figurePasses: figurePasses, stages: stages)
    }

    /// A frame's samples, or nil when every buffer is still in flight and none can be made.
    public func begin() -> Frame? {
        let (reused, calibration) = lock.withLock { (free.popLast(), self.calibration) }
        let buffer = reused ?? {
            let descriptor = MTLCounterSampleBufferDescriptor()
            descriptor.counterSet = counters
            descriptor.storageMode = .shared
            descriptor.sampleCount = sampleCount
            return try? device.makeCounterSampleBuffer(descriptor: descriptor)
        }()
        guard let buffer else { return nil }
        return Frame(buffer: buffer, limit: limit, figureLimit: figureLimit, stages: stages, calibration: calibration)
    }

    /// The frame's passes and each one's GPU ms from the start of its vertex stage to the end of its fragment
    /// stage, once its command buffer has completed; nil for a pass that drew nothing. Its buffer goes back to the
    /// timer.
    public func finish(_ frame: Frame) -> [(layer: Int, ms: Double?)] {
        finishPasses(frame).map { ($0.layer, $0.spanMs) }
    }

    /// As `finish`, with both times of each pass; the frame's buffer goes back to the timer. Called once a frame,
    /// only after its command buffer has completed, from any thread.
    public func finishPasses(_ frame: Frame) -> [PassTime] {
        let per = frame.samplesPerPass
        let count = frame.passes.count * per
        let data = count > 0 ? try? frame.buffer.resolveCounterRange(0..<count) : nil
        let now = device.sampleTimestamps()
        lock.withLock {
            // A frame begun by another timer, with room for another count of passes, keeps its buffer.
            if frame.buffer.sampleCount == sampleCount { free.append(frame.buffer) }
            if data != nil { calibration = now }
        }
        guard let data else { return [] }
        // Bounded by Metal's resolved range, read whole and indexed below only where `samples.indices` holds; the
        // layers' count, not the theme's data, sizes it.
        let samples = data.withUnsafeBytes { Array($0.bindMemory(to: MTLCounterResultTimestamp.self)) }.map(\.timestamp)
        let cpuSpan = Double(now.cpu &- frame.calibration.cpu)
        let gpuSpan = Double(now.gpu &- frame.calibration.gpu)
        let scale = gpuSpan > 0 && cpuSpan > 0 ? cpuSpan / gpuSpan : 1
        func ms(_ ticks: MTLTimestamp) -> Double { Double(ticks) * scale / 1e6 }
        func written(_ sample: MTLTimestamp) -> Bool { sample != 0 && sample != MTLCounterErrorValue }

        return frame.passes.enumerated().map { i, layer in
            var time = PassTime(layer: layer, stagesMs: nil, spanMs: nil)
            let first = i * per, last = first + per - 1
            if frame.blank.contains(i) { time.drew = false }
            guard samples.indices.contains(last), time.drew else { return time }
            let start = samples[first], end = samples[last]
            guard written(start), written(end), end >= start else { return time }
            time.spanMs = ms(end - start)
            if per == 4 {
                let vertexEnd = samples[first + 1], fragmentStart = samples[first + 2]
                if written(vertexEnd), written(fragmentStart), vertexEnd >= start, end >= fragmentStart {
                    // Added up in the GPU's ticks first, so the sum and the span are scaled alike.
                    time.stagesMs = ms((vertexEnd - start) + (end - fragmentStart))
                    time.stages = [ms(start)...ms(vertexEnd), ms(fragmentStart)...ms(end)]
                }
            }
            return time
        }
    }
}
