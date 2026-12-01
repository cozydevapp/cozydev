import Foundation

/// One firefly of the swarm, in the scene view's points (x from the left, y
/// down from the top).
public struct Fly: Equatable, Sendable {
    public var x, y, alpha: Double
    public var color: UInt32

    public init(x: Double, y: Double, alpha: Double, color: UInt32) {
        self.x = x
        self.y = y
        self.alpha = alpha
        self.color = color
    }
}

/// Where the swarm is t seconds into its flight: up from the man's cap, along
/// a column right of the text (or behind it when there is no room), then along
/// the tab row to the tab. Pure geometry; drawing is someone else's job.
public struct SwarmPath {
    public static let count = 16
    public static let behindText = 0.5
    /// Points over which the half alpha ramps in and out at the text's edges.
    public static let behindTextRamp = 24.0

    static let easeDistance = 40.0
    static let climbWaypoints = 8
    static let climbWander = 12.0
    static let rowWaypoints = 4
    static let rowWander = 4.0
    static let samplesPerSegment = 24

    private struct Wing {
        var lag, amp, ph, sp, bl, h: Double
    }

    private let textRight: Double?
    private let corridorY: Double
    private let colors: [UInt32]
    private let wings: [Wing]
    private var lengths: [Double] = []

    /// The sampled path from the cap to the tab.
    public private(set) var points: [SIMD2<Double>] = []

    public static func column(hatX: Double, textRight: Double?, width: Double) -> Double {
        guard let right = textRight, hatX < right else { return hatX }
        let beside = right + 16
        return beside <= width - 16 ? beside : hatX
    }

    public static func end(tabMiddle: Double, tabBottom: Double, width: Double) -> SIMD2<Double> {
        SIMD2(min(max(tabMiddle, 0), width), tabBottom - 13)
    }

    public static func corridor(tabBottom: Double) -> Double { tabBottom + 16 }

    public init(
        hat: SIMD2<Double>, column: Double, end: SIMD2<Double>, corridor: Double,
        textRight: Double?, width: Double, colors: [UInt32], seed: UInt64
    ) {
        self.textRight = textRight
        self.corridorY = corridor
        self.colors = colors
        var rng = SplitMix(seed: seed)

        // Every waypoint stands at a fixed fraction of its leg and carries a
        // seeded sideways offset, so a moved end point moves them all a little
        // and never shuffles them.
        let climbOffsets = (0..<Self.climbWaypoints).map { _ in rng.next(-1, 1) * Self.climbWander }
        let rowOffsets = (0..<Self.rowWaypoints).map { _ in rng.next(-1, 1) * Self.rowWander }

        var way: [SIMD2<Double>] = [hat]
        let rise = corridor - hat.y
        let step = rise < 0 ? -min(Self.easeDistance, -rise / 2) : min(Self.easeDistance, rise / 2)
        let easeY = hat.y + step
        way.append(SIMD2(column, easeY))
        for k in 0..<Self.climbWaypoints {
            let f = Double(k + 1) / Double(Self.climbWaypoints + 1)
            way.append(SIMD2(column + climbOffsets[k], easeY + (corridor - easeY) * f))
        }
        let corner = SIMD2(column, corridor)
        way.append(corner)
        let along = end - corner
        let len = (along.x * along.x + along.y * along.y).squareRoot()
        let normal = len > 1e-9 ? SIMD2(-along.y / len, along.x / len) : SIMD2(0, 1)
        for k in 0..<Self.rowWaypoints {
            let f = Double(k + 1) / Double(Self.rowWaypoints + 1)
            way.append(corner + along * f + normal * rowOffsets[k])
        }
        way.append(end)

        var kept: [SIMD2<Double>] = []
        for p in way {
            if let last = kept.last, Self.distance(last, p) < 1 { continue }
            kept.append(p)
        }
        // The end point itself must stay: it is where everyone arrives.
        if kept.last != end {
            if kept.count > 1 { kept.removeLast() }
            kept.append(end)
        }
        if kept.count < 2 { kept.append(end + SIMD2(0, 1)) }
        points = Self.catmullRom(kept, samples: Self.samplesPerSegment)

        // The curve may overshoot between wandering waypoints; the climb stays
        // within its wander of the column.
        if rise < 0 {
            for i in points.indices where points[i].y <= easeY && points[i].y >= corridor {
                points[i].x = min(max(points[i].x, column - Self.climbWander), column + Self.climbWander)
            }
        }

        var acc = 0.0
        lengths = [0]
        for i in 1..<points.count {
            acc += Self.distance(points[i - 1], points[i])
            lengths.append(acc)
        }

        wings = (0..<Self.count).map { _ in
            Wing(
                lag: rng.next(0, 0.09), amp: rng.next(6, 22), ph: rng.next(0, 6),
                sp: rng.next(1.5, 4), bl: rng.next(0, 6), h: rng.next(0, 1))
        }
    }

    public func flies(at t: TimeInterval) -> [Fly] {
        let flight = LightTimeline.flightSeconds, tailLen = LightTimeline.tailSeconds
        let tc = min(max(t, 0), flight)
        let s = Self.easeTravel(tc / flight)
        let gather = 1 - pow(tc / flight, 3)
        let tail = t >= flight + tailLen ? 0 : min(1, max(0, 1 - (t - flight) / tailLen))
        return wings.map { w in
            let ss = min(1, max(0, s - w.lag * (1 - s)))
            let (p, n) = sample(ss)
            let off1 = sin(tc * w.sp + w.ph) * w.amp
            let off2 = cos(tc * w.sp * 1.3 + w.ph) * w.amp * 0.5
            let o = (off1 + off2) * gather
            let x = p.x + n.x * o, y = p.y + n.y * o
            let blink = 0.55 + 0.45 * sin(5 * t + w.bl)
            return Fly(
                x: x, y: y, alpha: blink * tail * behind(x: x, y: y),
                color: LightColors.hue(colors, w.h))
        }
    }

    /// 1 in the open, 0.5 behind the text, ramped over the last 24 pt before
    /// each edge of that region.
    private func behind(x: Double, y: Double) -> Double {
        guard let right = textRight else { return 1 }
        let inside = min((right - x) / Self.behindTextRamp, (y - corridorY) / Self.behindTextRamp)
        let k = min(1, max(0, inside))
        return 1 - (1 - Self.behindText) * k
    }

    /// The point and unit normal at a fraction of the path's length.
    private func sample(_ f: Double) -> (SIMD2<Double>, SIMD2<Double>) {
        let total = lengths[lengths.count - 1]
        guard total > 1e-9 else { return (points[0], SIMD2(1, 0)) }
        let target = f * total
        var lo = 1, hi = lengths.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if lengths[mid] < target { lo = mid + 1 } else { hi = mid }
        }
        let a = points[lo - 1], b = points[lo]
        let seg = lengths[lo] - lengths[lo - 1]
        let u = seg > 1e-12 ? min(1, max(0, (target - lengths[lo - 1]) / seg)) : 0
        let d = b - a
        let dl = (d.x * d.x + d.y * d.y).squareRoot()
        let n = dl > 1e-12 ? SIMD2(-d.y / dl, d.x / dl) : SIMD2(1, 0)
        return (a + d * u, n)
    }

    static func ease(_ x: Double) -> Double {
        x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }

    static func easeTravel(_ x: Double) -> Double {
        let c = min(1, max(0, x))
        return 0.15 * c + 0.85 * ease(c)
    }

    private static func distance(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        let d = b - a
        return (d.x * d.x + d.y * d.y).squareRoot()
    }

    private static func catmullRom(_ p: [SIMD2<Double>], samples: Int) -> [SIMD2<Double>] {
        var out: [SIMD2<Double>] = [p[0]]
        for i in 0..<(p.count - 1) {
            let p0 = p[max(0, i - 1)], p1 = p[i], p2 = p[i + 1], p3 = p[min(p.count - 1, i + 2)]
            for k in 1...samples {
                let u = Double(k) / Double(samples)
                let u2 = u * u, u3 = u2 * u
                let a = p1 * 2
                let b = (p2 - p0) * u
                let c = (p0 * 2 - p1 * 5 + p2 * 4 - p3) * u2
                let d = (p1 * 3 - p0 - p2 * 3 + p3) * u3
                out.append((a + b + c + d) * 0.5)
            }
        }
        out[out.count - 1] = p[p.count - 1]
        return out
    }
}

/// A small deterministic generator, so a seed always gives the same swarm.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func nextBits() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func next(_ lo: Double, _ hi: Double) -> Double {
        lo + (hi - lo) * Double(nextBits() >> 11) / Double(1 << 53)
    }
}
