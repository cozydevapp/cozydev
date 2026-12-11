import Foundation
import SceneEngine

/// WCAG 2.3.1's three flashes over rendered frames, counted as `FlashGate` counts them over a doc's flipbooks: each
/// point's light is followed frame by frame, a change is a step of at least `FlashGate.lightStep` in relative luminance
/// whose darker side is under `FlashGate.darkerUnder`, against the way the light last went, and a point flashes when
/// some second holds more than `FlashGate.flashesASecond` flashes (a flash is two opposing changes). The points that
/// flash, without the patches that fit a square of `FlashGate.fineSide`, fail when some `FlashGate.block` window holds
/// `FlashGate.area` of them. A point is one square point of the window: the mean light of its `scale` × `scale` pixels.
/// The red rule of the gate is not read here.
public enum FlashFrames {
    /// Nil when the frames are safe, otherwise one line. A flash is a pair of opposing changes in relative luminance of
    /// at least `FlashGate.lightStep`, where the darker state is under `FlashGate.darkerUnder`, over at least
    /// `FlashGate.area` square points inside some `FlashGate.block` window; more than `FlashGate.flashesASecond` in any
    /// second fail.
    public static func judge(_ frames: [RGBAImage], scale: Int, perSecond: Int) -> String? {
        guard let first = frames.first else { return nil }
        let scale = max(scale, 1)
        var watch = Watch(width: first.width / scale, height: first.height / scale, scale: scale, perSecond: perSecond)
        for frame in frames { watch.add(frame) }
        return watch.verdict
    }

    /// The judge fed one frame at a time, so a check keeps one frame in memory and not a run of them. Frames of
    /// another size than the first are passed over.
    struct Watch {
        let width: Int, height: Int, scale: Int
        /// The boundaries between frames a second holds, at most 64.
        let span: Int
        /// Each point's way the light last went (0 not yet), its last extreme, and the darkest and lightest since then.
        private var way: [Int8]
        private var extreme: [Float], low: [Float], high: [Float]
        /// Each point's changes on the last `span` boundaries, a bit each, the newest lowest.
        private var recent: [UInt64]
        private var flashing: [Bool]
        /// The most changes any point had in a second.
        private(set) var most = 0
        private(set) var frames = 0
        /// The level each frame's point has, reused.
        private var level: [Float]

        /// lin() of each byte, as `FlashGate` makes a colour linear.
        static let linear: [Float] = (0..<256).map { byte in
            let c = Double(byte) / 255
            return Float(c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4))
        }

        init(width: Int, height: Int, scale: Int, perSecond: Int) {
            self.width = max(width, 0)
            self.height = max(height, 0)
            self.scale = max(scale, 1)
            span = min(max(perSecond, 1), 64)
            let n = self.width * self.height
            way = [Int8](repeating: 0, count: n)
            extreme = [Float](repeating: 0, count: n)
            low = extreme
            high = extreme
            level = extreme
            recent = [UInt64](repeating: 0, count: n)
            flashing = [Bool](repeating: false, count: n)
        }

        /// Each point's relative luminance: the mean of its pixels', each shown over the ink as the window shows it.
        private mutating func measure(_ image: RGBAImage) {
            let (w, h, k) = (width, height, scale)
            let ink = (Float(Contrast.ink.0), Float(Contrast.ink.1), Float(Contrast.ink.2))
            let share = 1 / Float(k * k)
            Self.linear.withUnsafeBufferPointer { lin in
                image.pixels.withUnsafeBufferPointer { p in
                    level.withUnsafeMutableBufferPointer { level in
                        for y in 0..<h {
                            for x in 0..<w {
                                var sum: Float = 0
                                for dy in 0..<k {
                                    var i = ((y * k + dy) * image.width + x * k) * 4
                                    for _ in 0..<k {
                                        let a = p[i + 3]
                                        if a == 255 {
                                            sum += 0.2126 * lin[Int(p[i])] + 0.7152 * lin[Int(p[i + 1])]
                                                + 0.0722 * lin[Int(p[i + 2])]
                                        } else {
                                            let under = 1 - Float(a) / 255
                                            func shown(_ c: UInt8, _ ink: Float) -> Float {
                                                lin[min(Int(Float(c) + ink * under + 0.5), 255)]
                                            }
                                            sum += 0.2126 * shown(p[i], ink.0) + 0.7152 * shown(p[i + 1], ink.1)
                                                + 0.0722 * shown(p[i + 2], ink.2)
                                        }
                                        i += 4
                                    }
                                }
                                level[y * w + x] = sum * share
                            }
                        }
                    }
                }
            }
        }

        /// The next frame: each point's change on the boundary from the last, as `FlashGate.changes` finds one.
        mutating func add(_ image: RGBAImage) {
            guard image.width >= width * scale, image.height >= height * scale,
                image.pixels.count >= image.width * image.height * 4
            else { return }
            measure(image)
            let step = Float(FlashGate.lightStep), darker = Float(FlashGate.darkerUnder)
            let mask: UInt64 = span == 64 ? ~0 : (1 << UInt64(span)) - 1
            let flashes = 2 * FlashGate.flashesASecond + 1
            let first = frames == 0
            frames += 1
            for p in 0..<(width * height) {
                let l = level[p]
                if first {
                    (way[p], extreme[p], low[p], high[p]) = (0, l, l, l)
                    continue
                }
                var changed = false
                switch way[p] {
                case 0:
                    if l - low[p] >= step, low[p] < darker {
                        changed = true; way[p] = 1; extreme[p] = l
                    } else if high[p] - l >= step, l < darker {
                        changed = true; way[p] = -1; extreme[p] = l
                    } else {
                        low[p] = min(low[p], l); high[p] = max(high[p], l)
                    }
                case 1:
                    if l > extreme[p] {
                        extreme[p] = l
                    } else if extreme[p] - l >= step, l < darker {
                        changed = true; way[p] = -1; extreme[p] = l
                    }
                default:
                    if l < extreme[p] {
                        extreme[p] = l
                    } else if l - extreme[p] >= step, extreme[p] < darker {
                        changed = true; way[p] = 1; extreme[p] = l
                    }
                }
                recent[p] = (recent[p] << 1 | (changed ? 1 : 0)) & mask
                guard changed else { continue }
                let count = recent[p].nonzeroBitCount
                if count >= flashes {
                    flashing[p] = true
                    most = max(most, count)
                }
            }
        }

        /// The square points of the fullest block that flash, fine patterns left out.
        var area: Int {
            guard flashing.contains(true) else { return 0 }
            return FlashGate.fullestBlock(
                FlashGate.withoutFinePatterns(FlashGate.Mask(width: width, height: height, bits: flashing)))
        }

        /// Nil when safe, otherwise the line.
        var verdict: String? {
            let area = area
            guard area >= FlashGate.area else { return nil }
            return "a part of it changes \(most) times a second over \(area) square points of a "
                + "\(FlashGate.block.width) × \(FlashGate.block.height) pt block, at least \(FlashGate.area): it flashes, "
                + "which can harm people with photosensitive epilepsy"
        }
    }
}
