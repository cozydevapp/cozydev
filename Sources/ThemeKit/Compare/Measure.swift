import Foundation

/// The compare's measurements, each a pure function of an image (and the pixels a mask leaves out), in pixels;
/// the caller turns them into points. Both renderers' images go through the same functions with the same
/// thresholds, so a difference between the two is a difference in what they drew.
public enum Measure {
    /// A sun or a moon: its centre, its disc's radius, and how far out its glow's dots reach.
    public struct Disc: Equatable, Codable {
        public var centre: SIMD2<Double>
        public var radius: Double
        public var reach: Double
    }

    /// A halftone screen's lattice: the distance between neighbouring dots, the lattice's angle folded into
    /// 0..<90°, and how strongly the image repeats at that distance (the autocorrelation, 0...1).
    public struct Pitch: Equatable, Codable {
        public var pixels: Double
        public var angle: Double
        public var strength: Double
    }

    /// Where a fade crosses a tenth and nine tenths of its full strength.
    public struct Fade: Equatable, Codable {
        public var low: Double
        public var high: Double
    }

    public struct Blob: Equatable {
        public var box: PixelRect
        public var count: Int
    }

    /// A shape's per-frame displacement: its mean and median step, how uneven the steps are (their standard
    /// deviation over the mean, 0 for a glide, over 1 for a shape that stands and jumps), and the share of steps
    /// under a quarter of the mean, where it stood.
    public struct Motion: Equatable, Codable {
        public var steps: [Double]
        public var mean: Double
        public var median: Double
        public var unevenness: Double
        public var stalls: Double
    }

    // MARK: Helpers

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return .nan }
        let sorted = values.sorted()
        let n = sorted.count
        return n % 2 == 1 ? sorted[n / 2] : (sorted[n / 2 - 1] + sorted[n / 2]) / 2
    }

    static func medianColour(_ colours: [SIMD3<Float>]) -> SIMD3<Float> {
        guard !colours.isEmpty else { return .zero }
        func m(_ k: KeyPath<SIMD3<Float>, Float>) -> Float {
            let sorted = colours.map { $0[keyPath: k] }.sorted()
            return sorted[sorted.count / 2]
        }
        return SIMD3(m(\.x), m(\.y), m(\.z))
    }

    static func medianRGB(_ colours: [SIMD3<Double>]) -> SIMD3<Double> {
        guard !colours.isEmpty else { return .zero }
        return SIMD3(median(colours.map(\.x)), median(colours.map(\.y)), median(colours.map(\.z)))
    }

    static func masked(_ mask: PixelMask?, _ x: Int, _ y: Int) -> Bool { mask?[x, y] ?? false }

    /// Each row's sky: the median colour of the given columns of it, masked pixels left out.
    static func rowReference(_ image: LabImage, rows: Range<Int>, columns: [Int], mask: PixelMask?) -> [SIMD3<Float>] {
        rows.map { y in medianColour(columns.filter { !masked(mask, $0, y) }.map { image[$0, y] }) }
    }

    static func rowReferenceRGB(_ image: Raster, rows: Range<Int>, columns: Range<Int>, mask: PixelMask?) -> [SIMD3<Double>] {
        rows.map { y in medianRGB(columns.filter { !masked(mask, $0, y) }.map { image[$0, y] }) }
    }

    /// Pixels that differ from their row's sky by more than `threshold` ΔE, within `area`.
    static func ink(
        _ image: LabImage, area: PixelRect, reference: [SIMD3<Float>], threshold: Float, mask: PixelMask?
    ) -> [Bool] {
        var out = [Bool](repeating: false, count: area.w * area.h)
        for y in 0..<area.h {
            let ref = reference[y]
            for x in 0..<area.w where !masked(mask, area.x + x, area.y + y) {
                out[y * area.w + x] = LabImage.distance(image[area.x + x, area.y + y], ref) > threshold
            }
        }
        return out
    }

    /// Connected parts (8 neighbours) of a map; each a list of indices.
    static func components(_ map: [Bool], width: Int, height: Int) -> [[Int]] {
        var label = [Int](repeating: -1, count: map.count)
        var parts: [[Int]] = []
        var stack: [Int] = []
        for start in 0..<map.count where map[start] && label[start] < 0 {
            var part: [Int] = []
            label[start] = parts.count
            stack.append(start)
            while let i = stack.popLast() {
                part.append(i)
                let x = i % width, y = i / width
                for dy in -1...1 {
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                        let j = ny * width + nx
                        if map[j] && label[j] < 0 {
                            label[j] = parts.count
                            stack.append(j)
                        }
                    }
                }
            }
            parts.append(part)
        }
        return parts
    }

    /// The map with a pixel set only where every pixel within `r` of it (a square) is set.
    static func eroded(_ map: [Bool], width: Int, height: Int, r: Int) -> [Bool] {
        var sums = [Int](repeating: 0, count: (width + 1) * (height + 1))
        for y in 0..<height {
            var row = 0
            for x in 0..<width {
                row += map[y * width + x] ? 1 : 0
                sums[(y + 1) * (width + 1) + x + 1] = sums[y * (width + 1) + x + 1] + row
            }
        }
        var out = [Bool](repeating: false, count: map.count)
        let full = (2 * r + 1) * (2 * r + 1)
        for y in r..<max(r, height - r) {
            for x in r..<max(r, width - r) {
                let x0 = x - r, y0 = y - r, x1 = x + r + 1, y1 = y + r + 1
                let n = sums[y1 * (width + 1) + x1] - sums[y0 * (width + 1) + x1] - sums[y1 * (width + 1) + x0]
                    + sums[y0 * (width + 1) + x0]
                out[y * width + x] = n == full
            }
        }
        return out
    }

    static func dilated(_ map: [Bool], width: Int, height: Int, r: Int) -> [Bool] {
        guard r > 0 else { return map }
        var mask = PixelMask(width: width, height: height)
        mask.bits = map
        return mask.dilated(r).bits
    }

    // MARK: A disc

    /// The largest solid disc in `area` that stands out from each row's sky (the median of the area's outer
    /// columns) by more than 12 ΔE, and its glow.
    /// - The centre is that solid core's centroid (nothing solid 7 px across: nil).
    /// - The radius comes from each pixel's strength, its ΔE from the sky over the core's typical ΔE (its 75th
    ///   percentile), at most 1: the mean strength on rings 0.5 px wide stays near 1 over the disc and falls where
    ///   the glow begins, whose dots are mixed at 0.8 at most (sky.ts:296) and leave sky between them. The radius
    ///   is where it crosses halfway at its first steep fall.
    /// - The reach is, in each of eight sectors round the centre, the last ring where any standing-out pixel is
    ///   left before 10 px of none, and then the median of the eight, so a cloud or the lighthouse in a sector or
    ///   two does not count as glow.
    public static func disc(_ image: LabImage, area: PixelRect, mask: PixelMask? = nil) -> Disc? {
        let a = area.clipped(image.width, image.height)
        guard a.w > 20, a.h > 20 else { return nil }
        let edge = max(2, a.w / 12)
        let columns = Array(a.x..<(a.x + edge)) + Array((a.maxX - edge)..<a.maxX)
        let reference = rowReference(image, rows: a.y..<a.maxY, columns: columns, mask: mask)
        let map = ink(image, area: a, reference: reference, threshold: 12, mask: mask)
        let solid = eroded(map, width: a.w, height: a.h, r: 3)
        guard let core = components(solid, width: a.w, height: a.h).max(by: { $0.count < $1.count }), core.count >= 30
        else { return nil }
        var cx = 0.0, cy = 0.0
        for i in core {
            cx += Double(i % a.w) + 0.5
            cy += Double(i / a.w) + 0.5
        }
        let centre = SIMD2(cx / Double(core.count), cy / Double(core.count))
        func distance(_ i: Int) -> Double {
            Double(LabImage.distance(image[a.x + i % a.w, a.y + i / a.w], reference[i / a.w]))
        }
        let typical = core.map(distance).sorted()[core.count * 3 / 4]
        guard typical > 12 else { return nil }

        // Rings 0.5 px wide: the mean strength, and in each sector the pixels that stand out.
        let maxR = Double(max(a.w, a.h))
        let bins = Int(maxR * 2) + 2
        var strength = [Double](repeating: 0, count: bins), totals = [Double](repeating: 0, count: bins)
        var hits = [[Double]](repeating: [Double](repeating: 0, count: bins), count: 8)
        var counts = [[Double]](repeating: [Double](repeating: 0, count: bins), count: 8)
        for y in 0..<a.h {
            for x in 0..<a.w where !masked(mask, a.x + x, a.y + y) {
                let dx = Double(x) + 0.5 - centre.x, dy = Double(y) + 0.5 - centre.y
                let b = Int((dx * dx + dy * dy).squareRoot() * 2)
                guard b < bins else { continue }
                let i = y * a.w + x
                totals[b] += 1
                strength[b] += min(1, distance(i) / typical)
                let sector = min(7, Int((atan2(dy, dx) + .pi) / (2 * .pi) * 8))
                counts[sector][b] += 1
                if map[i] { hits[sector][b] += 1 }
            }
        }
        let profile = (0..<bins).map { totals[$0] > 0 ? strength[$0] / totals[$0] : 0 }
        func mean(_ range: ClosedRange<Int>) -> Double {
            let r = max(range.lowerBound, 0)...min(range.upperBound, bins - 1)
            return r.isEmpty ? 0 : r.map { profile[$0] }.reduce(0, +) / Double(r.count)
        }
        // The first steep fall from a solid inside: 2 px either side of each ring, the first local largest fall
        // that is at least half the largest.
        let falls = (0..<bins).map { b -> Double in
            guard b >= 8, b < bins - 5, totals[b] > 0, mean((b - 4)...(b - 1)) >= 0.8 else { return 0 }
            return mean((b - 4)...(b - 1)) - mean((b + 1)...(b + 4))
        }
        guard let largest = falls.max(), largest > 0.08,
            let edgeBin = (1..<(bins - 1)).first(where: { falls[$0] >= 0.5 * largest && falls[$0] >= falls[$0 - 1] && falls[$0] >= falls[$0 + 1] })
        else { return nil }
        let inside = mean((edgeBin - 4)...(edgeBin - 1)), outside = mean((edgeBin + 1)...(edgeBin + 4))
        let half = (inside + outside) / 2
        var radius = (Double(edgeBin) + 0.5) / 2
        for b in (edgeBin - 3)...(edgeBin + 3) where b > 0 && b < bins {
            if profile[b - 1] >= half && profile[b] < half {
                let t = (profile[b - 1] - half) / max(profile[b - 1] - profile[b], 1e-9)
                radius = (Double(b - 1) + 0.5 + t) / 2
                break
            }
        }
        // The glow, sector by sector.
        var reaches: [Double] = []
        for sector in 0..<8 {
            var reach = radius
            var gap = 0
            for b in (edgeBin + 1)..<bins where counts[sector][b] > 0 {
                if hits[sector][b] / counts[sector][b] >= 0.004 {
                    reach = (Double(b) + 1) / 2
                    gap = 0
                } else {
                    gap += 1
                    if gap >= 20 { break }
                }
            }
            reaches.append(reach)
        }
        return Disc(centre: SIMD2(Double(a.x), Double(a.y)) + centre, radius: radius, reach: median(reaches))
    }

    // MARK: A screen's pitch

    /// The dominant pitch of a halftone in `area`: the lightness with its local mean (a box 10 px round) taken
    /// out and softened by a 3 × 3 box, autocorrelated over shifts up to `maxLag` px, and the nearest of its peaks
    /// that are at least 0.6 of the strongest. Where two screens lie over each other the dominant repeat can be
    /// their common one, so a caller measures where one screen is nearly alone. Nil when the area is
    /// flat or nothing repeats.
    public static func pitch(
        _ image: LabImage, area: PixelRect, mask: PixelMask? = nil, maxLag requested: Int = 24
    ) -> Pitch? {
        let a = area.clipped(image.width, image.height)
        let maxLag = min(requested, a.w / 3, a.h / 3)
        guard maxLag >= 4 else { return nil }
        let w = a.w, h = a.h
        var l = [Double](repeating: 0, count: w * h)
        var keep = [Bool](repeating: true, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                l[y * w + x] = Double(image[a.x + x, a.y + y].x)
                keep[y * w + x] = !masked(mask, a.x + x, a.y + y)
            }
        }
        // Local mean by a summed-area table.
        var sums = [Double](repeating: 0, count: (w + 1) * (h + 1))
        for y in 0..<h {
            var row = 0.0
            for x in 0..<w {
                row += l[y * w + x]
                sums[(y + 1) * (w + 1) + x + 1] = sums[y * (w + 1) + x + 1] + row
            }
        }
        let r = 10
        var hp = [Double](repeating: 0, count: w * h)
        var variance = 0.0, kept = 0.0
        for y in 0..<h {
            for x in 0..<w where keep[y * w + x] {
                let x0 = max(0, x - r), y0 = max(0, y - r), x1 = min(w, x + r + 1), y1 = min(h, y + r + 1)
                let n = Double((x1 - x0) * (y1 - y0))
                let s = sums[y1 * (w + 1) + x1] - sums[y0 * (w + 1) + x1] - sums[y1 * (w + 1) + x0] + sums[y0 * (w + 1) + x0]
                let v = l[y * w + x] - s / n
                hp[y * w + x] = v
                variance += v * v
                kept += 1
            }
        }
        guard kept > 0 else { return nil }
        guard variance / kept > 0.25 else { return nil }
        // Softened by a 3 × 3 box, so a peak that falls between whole shifts is not lost between them.
        var soft = [Double](repeating: 0, count: w * h)
        variance = 0
        for y in 0..<h {
            for x in 0..<w where keep[y * w + x] {
                var s = 0.0, n = 0.0
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < w, ny < h, keep[ny * w + nx] else { continue }
                        s += hp[ny * w + nx]
                        n += 1
                    }
                }
                soft[y * w + x] = s / n
                variance += (s / n) * (s / n)
            }
        }
        hp = soft
        variance /= kept

        // The autocorrelation over the half plane dy >= 0, normalised by the pixels each shift overlaps.
        let side = 2 * maxLag + 1
        var corr = [Double](repeating: 0, count: side * (maxLag + 1))
        hp.withUnsafeBufferPointer { p in
            keep.withUnsafeBufferPointer { k in
                for dy in 0...maxLag {
                    for dx in -maxLag...maxLag {
                        var sum = 0.0, n = 0
                        let xs = max(0, -dx), xe = min(w, w - dx)
                        for y in 0..<(h - dy) {
                            let row = y * w, other = (y + dy) * w + dx
                            for x in xs..<xe where k[row + x] && k[other + x] {
                                sum += p[row + x] * p[other + x]
                                n += 1
                            }
                        }
                        corr[dy * side + dx + maxLag] = n > 0 ? sum / Double(n) / variance : 0
                    }
                }
            }
        }
        // A shift's value, the lower half plane mirrored.
        func at(_ dx: Int, _ dy: Int) -> Double {
            if dy < 0 { return at(-dx, -dy) }
            guard abs(dx) <= maxLag, dy <= maxLag else { return -.infinity }
            return corr[dy * side + dx + maxLag]
        }
        var peaks: [(dx: Int, dy: Int, v: Double)] = []
        for dy in 0..<maxLag {
            for dx in (-maxLag + 1)..<maxLag {
                let v = at(dx, dy)
                guard dx * dx + dy * dy >= 4, v > 0.15 else { continue }
                var isPeak = true
                for ny in -1...1 {
                    for nx in -1...1 where (nx != 0 || ny != 0) && at(dx + nx, dy + ny) > v { isPeak = false }
                }
                if isPeak { peaks.append((dx, dy, v)) }
            }
        }
        guard let best = peaks.map(\.v).max() else { return nil }
        let near = peaks.filter { $0.v >= 0.6 * best }.min { ($0.dx * $0.dx + $0.dy * $0.dy) < ($1.dx * $1.dx + $1.dy * $1.dy) }!
        // A parabola through the peak and its neighbours, along x and along y.
        func refine(_ m: Double, _ c: Double, _ p: Double) -> Double {
            let d = m - 2 * c + p
            return abs(d) < 1e-12 ? 0 : min(max(0.5 * (m - p) / d, -0.5), 0.5)
        }
        let fx = Double(near.dx) + refine(at(near.dx - 1, near.dy), near.v, at(near.dx + 1, near.dy))
        let fy = Double(near.dy) + refine(at(near.dx, near.dy - 1), near.v, at(near.dx, near.dy + 1))
        var angle = atan2(fy, fx) * 180 / .pi
        angle = angle.truncatingRemainder(dividingBy: 90)
        if angle < 0 { angle += 90 }
        if angle > 89.5 { angle -= 90 }
        return Pitch(pixels: (fx * fx + fy * fy).squareRoot(), angle: max(angle, 0), strength: near.v)
    }

    // MARK: The horizon and the sea

    /// The row where the colour jumps most from the row above it, over the given columns (each row's median):
    /// the first row of the water.
    public static func horizon(_ image: LabImage, columns: Range<Int>, rows: Range<Int>, mask: PixelMask? = nil) -> Int? {
        let cols = Array(columns.clamped(to: 0..<image.width))
        let rs = rows.clamped(to: 0..<image.height)
        guard rs.count > 2, !cols.isEmpty else { return nil }
        let means = rowReference(image, rows: rs, columns: cols, mask: mask)
        var best: Float = 0, row: Int?
        for i in 1..<means.count {
            let jump = LabImage.distance(means[i], means[i - 1])
            if jump > best {
                best = jump
                row = rs.lowerBound + i
            }
        }
        return best > 2 ? row : nil
    }

    /// A profile smoothed by a running mean `window` wide.
    static func smoothed(_ values: [Double], window: Int) -> [Double] {
        let half = window / 2
        return values.indices.map { i in
            let lo = max(0, i - half), hi = min(values.count - 1, i + half)
            return values[lo...hi].reduce(0, +) / Double(hi - lo + 1)
        }
    }

    /// Where the water fades in across the given rows, left to right: each pixel's distance from its row's sky
    /// (the median of the `reference` columns) in RGB, which a mix by alpha makes proportional to the cover,
    /// the median over the rows, smoothed over 9 px, as a share of its largest; the columns where it first
    /// reaches a tenth and nine tenths.
    public static func fadeAcross(
        _ image: Raster, rows: Range<Int>, columns: Range<Int>, reference: Range<Int>, mask: PixelMask? = nil
    ) -> Fade? {
        let rs = rows.clamped(to: 0..<image.height), cs = columns.clamped(to: 0..<image.width)
        guard !rs.isEmpty, cs.count > 10 else { return nil }
        let refs = rowReferenceRGB(image, rows: rs, columns: reference.clamped(to: 0..<image.width), mask: mask)
        var profile: [Double] = []
        for x in cs {
            var ds: [Double] = []
            for (i, y) in rs.enumerated() where !masked(mask, x, y) {
                let d = image[x, y] - refs[i]
                ds.append((d * d).sum().squareRoot())
            }
            profile.append(ds.isEmpty ? 0 : median(ds))
        }
        return crossings(smoothed(profile, window: 9), start: Double(cs.lowerBound), rising: true)
    }

    /// Where the water fades out down the given columns, top to bottom, as `fadeAcross` measures across: the
    /// rows where it first falls under nine tenths (`high`, the depth of full water) and a tenth (`low`).
    public static func fadeDown(
        _ image: Raster, columns: Range<Int>, rows: Range<Int>, reference: Range<Int>, mask: PixelMask? = nil
    ) -> Fade? {
        let rs = rows.clamped(to: 0..<image.height), cs = columns.clamped(to: 0..<image.width)
        guard rs.count > 10, !cs.isEmpty else { return nil }
        let refs = rowReferenceRGB(image, rows: rs, columns: reference.clamped(to: 0..<image.width), mask: mask)
        var profile: [Double] = []
        for (i, y) in rs.enumerated() {
            var ds: [Double] = []
            for x in cs where !masked(mask, x, y) {
                let d = image[x, y] - refs[i]
                ds.append((d * d).sum().squareRoot())
            }
            profile.append(ds.isEmpty ? 0 : median(ds))
        }
        return crossings(smoothed(profile, window: 3), start: Double(rs.lowerBound), rising: false)
    }

    /// Where a profile crosses 0.1 and 0.9 of the way from its floor to its largest value, interpolated between
    /// samples; rising, the first time it climbs past each, falling, the first time it drops under each after its
    /// largest. The floor is the profile's own far end (the median of its first tenth rising, of its last fifth
    /// falling), since the reference sky a few hundred points away is seldom exactly the sky behind the water.
    static func crossings(_ profile: [Double], start: Double, rising: Bool) -> Fade? {
        guard let top = profile.max(), let peak = profile.firstIndex(of: top) else { return nil }
        let n = profile.count
        let floor = median(rising ? Array(profile.prefix(max(1, n / 10))) : Array(profile.suffix(max(1, n / 5))))
        guard top - floor > 1 else { return nil }
        let f = profile.map { ($0 - floor) / (top - floor) }
        func cross(_ level: Double) -> Double? {
            if rising {
                for i in 1..<f.count where f[i - 1] < level && f[i] >= level {
                    return start + Double(i - 1) + (level - f[i - 1]) / (f[i] - f[i - 1]) + 0.5
                }
            } else {
                for i in max(peak + 1, 1)..<f.count where f[i - 1] >= level && f[i] < level {
                    return start + Double(i - 1) + (f[i - 1] - level) / (f[i - 1] - f[i]) + 0.5
                }
            }
            return nil
        }
        guard let low = cross(0.1), let high = cross(0.9) else { return nil }
        return Fade(low: low, high: high)
    }

    // MARK: Shapes

    /// The parts of `area` that stand out from each row's sky (its median over the area) by more than
    /// `threshold` ΔE, pixels `join` apart joined into one, largest first, each with the box of its own pixels.
    public static func blobs(
        _ image: LabImage, area: PixelRect, join: Int, threshold: Float = 6, mask: PixelMask? = nil
    ) -> [Blob] {
        let a = area.clipped(image.width, image.height)
        guard !a.isEmpty else { return [] }
        let reference = rowReference(image, rows: a.y..<a.maxY, columns: Array(a.x..<a.maxX), mask: mask)
        let map = ink(image, area: a, reference: reference, threshold: threshold, mask: mask)
        let joined = dilated(map, width: a.w, height: a.h, r: join)
        var out: [Blob] = []
        for part in components(joined, width: a.w, height: a.h) {
            var x0 = Int.max, y0 = Int.max, x1 = Int.min, y1 = Int.min, n = 0
            for i in part where map[i] {
                let x = i % a.w, y = i / a.w
                x0 = min(x0, x)
                y0 = min(y0, y)
                x1 = max(x1, x)
                y1 = max(y1, y)
                n += 1
            }
            guard n > 0 else { continue }
            out.append(Blob(box: PixelRect(x: a.x + x0, y: a.y + y0, w: x1 - x0 + 1, h: y1 - y0 + 1), count: n))
        }
        return out.sorted { $0.count > $1.count }
    }

    /// The run of standing-out pixels on row `y` that holds column `x` (or the nearest one within `slack`), as
    /// its first column and its width; the sky is the median of the `reference` columns of that row.
    public static func run(
        _ image: LabImage, y: Int, around x: Int, slack: Int, reference: Range<Int>, threshold: Float = 6,
        mask: PixelMask? = nil
    ) -> (start: Int, width: Int)? {
        guard y >= 0, y < image.height else { return nil }
        let ref = rowReference(image, rows: y..<(y + 1), columns: Array(reference.clamped(to: 0..<image.width)), mask: mask)[0]
        func stands(_ x: Int) -> Bool {
            x >= 0 && x < image.width && !masked(mask, x, y) && LabImage.distance(image[x, y], ref) > threshold
        }
        guard let seed = (0...slack).flatMap({ [x - $0, x + $0] }).first(where: stands) else { return nil }
        var lo = seed, hi = seed
        while stands(lo - 1) { lo -= 1 }
        while stands(hi + 1) { hi += 1 }
        return (lo, hi - lo + 1)
    }

    /// The top row of the standing-out pixels in the columns given, searched upward from `from` until `limit`
    /// rows pass with none.
    public static func top(
        _ image: LabImage, columns: Range<Int>, from: Int, limit: Int, reference: Range<Int>, threshold: Float = 6,
        mask: PixelMask? = nil
    ) -> Int? {
        let cs = columns.clamped(to: 0..<image.width)
        var top: Int?
        var empty = 0
        var y = from
        while y >= 0 {
            let ref = rowReference(image, rows: y..<(y + 1), columns: Array(reference.clamped(to: 0..<image.width)), mask: mask)[0]
            if cs.contains(where: { !masked(mask, $0, y) && LabImage.distance(image[$0, y], ref) > threshold }) {
                top = y
                empty = 0
            } else {
                empty += 1
                if empty > limit { break }
            }
            y -= 1
        }
        return top
    }

    /// The standing-out pixels joined to `seed` (or to the nearest standing-out pixel within `slack` of it),
    /// within `area`: each row's sky is the median of the `reference` columns. Its box and its pixels.
    public static func component(
        _ image: LabImage, seed: (x: Int, y: Int), slack: Int, area: PixelRect, reference: Range<Int>, threshold: Float = 10,
        mask: PixelMask? = nil
    ) -> (box: PixelRect, pixels: [(x: Int, y: Int)])? {
        let a = area.clipped(image.width, image.height)
        guard !a.isEmpty else { return nil }
        let refs = rowReference(image, rows: a.y..<a.maxY, columns: Array(reference.clamped(to: 0..<image.width)), mask: mask)
        let map = ink(image, area: a, reference: refs, threshold: threshold, mask: mask)
        func at(_ x: Int, _ y: Int) -> Bool {
            x >= a.x && y >= a.y && x < a.maxX && y < a.maxY && map[(y - a.y) * a.w + (x - a.x)]
        }
        var start: (Int, Int)?
        search: for r in 0...slack {
            for dy in -r...r {
                for dx in -r...r where max(abs(dx), abs(dy)) == r && at(seed.x + dx, seed.y + dy) {
                    start = (seed.x + dx, seed.y + dy)
                    break search
                }
            }
        }
        guard let start else { return nil }
        var seen = [Bool](repeating: false, count: map.count)
        var stack = [start], pixels: [(x: Int, y: Int)] = []
        seen[(start.1 - a.y) * a.w + (start.0 - a.x)] = true
        while let (x, y) = stack.popLast() {
            pixels.append((x, y))
            for (nx, ny) in [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)] where at(nx, ny) {
                let i = (ny - a.y) * a.w + (nx - a.x)
                if !seen[i] {
                    seen[i] = true
                    stack.append((nx, ny))
                }
            }
        }
        let xs = pixels.map(\.x), ys = pixels.map(\.y)
        let box = PixelRect(x: xs.min()!, y: ys.min()!, w: xs.max()! - xs.min()! + 1, h: ys.max()! - ys.min()! + 1)
        return (box, pixels)
    }

    // MARK: Motion

    /// The centre of a shape's weight across `area`: each pixel weighs its distance in RGB from its row's sky
    /// (the median of that row over the `reference` columns, the area's own by default; a cloud that fills most
    /// of its area needs the whole row), which an alpha edge makes proportional to its cover, so a shape
    /// gliding under a pixel moves its centre smoothly and one that steps moves it in steps.
    public static func centroidX(_ image: Raster, area: PixelRect, reference: Range<Int>? = nil, mask: PixelMask? = nil) -> Double? {
        let a = area.clipped(image.width, image.height)
        guard !a.isEmpty else { return nil }
        let refs = rowReferenceRGB(image, rows: a.y..<a.maxY, columns: reference ?? (a.x..<a.maxX), mask: mask)
        var sum = 0.0, weight = 0.0
        for y in a.y..<a.maxY {
            let ref = refs[y - a.y]
            for x in a.x..<a.maxX where !masked(mask, x, y) {
                let d = image[x, y] - ref
                let w = (d * d).sum().squareRoot()
                guard w > 3 else { continue }
                sum += w * (Double(x) + 0.5)
                weight += w
            }
        }
        return weight > 0 ? sum / weight : nil
    }

    /// The steps between consecutive positions, summed up.
    public static func motion(_ positions: [Double]) -> Motion? { motion(positions.map { Optional($0) }) }

    /// The steps between consecutive frames where both were found: a frame the shape was not found in leaves a
    /// gap, never one step over two frames. Nil with fewer than two steps.
    public static func motion(_ positions: [Double?]) -> Motion? {
        let steps = zip(positions.dropFirst(), positions).compactMap { pair -> Double? in
            guard let now = pair.0, let before = pair.1 else { return nil }
            return now - before
        }
        guard steps.count >= 2 else { return nil }
        let mean = steps.reduce(0, +) / Double(steps.count)
        let variance = steps.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(steps.count)
        let unevenness = abs(mean) > 1e-9 ? variance.squareRoot() / abs(mean) : .infinity
        let stalls = Double(steps.filter { abs($0) < 0.25 * abs(mean) }.count) / Double(steps.count)
        return Motion(steps: steps, mean: mean, median: median(steps), unevenness: unevenness, stalls: stalls)
    }

    // MARK: Colour

    /// The mean colour of `area`, masked pixels left out.
    public static func meanColour(_ image: Raster, area: PixelRect, mask: PixelMask? = nil) -> SIMD3<Double> {
        let a = area.clipped(image.width, image.height)
        var sum = SIMD3<Double>.zero, n = 0.0
        for y in a.y..<a.maxY {
            for x in a.x..<a.maxX where !masked(mask, x, y) {
                sum += image[x, y]
                n += 1
            }
        }
        return n > 0 ? sum / n : .zero
    }
}
