import CozyCore
import simd

/// A thing of the theme's he carries (`SceneDoc.carried`), as his overlay draws it: its plate turned into palette
/// indices once, as the theme loads, a pixel a scene pixel, and laid into his sprite at his hand as he is drawn.
public enum CarriedSprites {
    /// The plate's pixels: each takes the ink of the last of its shapes that covers the pixel's middle, measured as
    /// Plate.metal measures it from the same shapes (`PlateShape`), and is transparent where none does. A screen is
    /// not followed: a screened shape is drawn in its ink wherever it covers, since at his size a halftone has no
    /// room for its dots.
    public static func raster(_ plate: Plate) -> IndexedSprite {
        let width = max(plate.width, 0), height = max(plate.height, 0)
        var points: [SIMD2<Float>] = []
        let shapes = plate.shapes.map { PlateShape($0, points: &points) }
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard width > 0, height > 0 else { return IndexedSprite(width: width, height: height, pixels: pixels) }
        // Each shape's rows and columns, found once, so a pixel is measured only against the shapes that can cover
        // it; last first, as the last shape that covers a pixel is the one drawn.
        let bounded = shapes.reversed().compactMap { shape in
            bounds(shape, width: width, height: height).map { (shape: shape, box: $0) }
        }
        for y in 0..<height {
            let row = bounded.filter { $0.box.rows.contains(y) }
            guard !row.isEmpty else { continue }
            for x in 0..<width {
                let p = SIMD2(Float(x) + 0.5, Float(y) + 0.5)
                for entry in row where entry.box.columns.contains(x) && distance(p, entry.shape, points: points) < 0 {
                    pixels[y * width + x] = UInt8(entry.shape.ink)
                    break
                }
            }
        }
        return IndexedSprite(width: width, height: height, pixels: pixels)
    }

    /// The plate's rows and columns whose middles a shape can cover, a pixel wider on every side than its extent so
    /// that rounding never leaves out a pixel it covers; nil when it covers none of the plate, or its extent is not a
    /// number, in which case its distance is not one either and it covers nothing.
    static func bounds(
        _ s: PlateShape, width: Int, height: Int
    ) -> (rows: ClosedRange<Int>, columns: ClosedRange<Int>)? {
        let a = SIMD4<Double>(s.a)
        let low: SIMD2<Double>, high: SIMD2<Double>
        switch s.kind {
        case PlateShape.ellipse:
            low = SIMD2(a.x - a.z, a.y - a.w)
            high = SIMD2(a.x + a.z, a.y + a.w)
        case PlateShape.box:
            low = SIMD2(a.x, a.y)
            high = SIMD2(a.x + a.z, a.y + a.w)
        case PlateShape.line:
            let reach = Double(s.b.x)
            low = SIMD2(min(a.x, a.z) - reach, min(a.y, a.w) - reach)
            high = SIMD2(max(a.x, a.z) + reach, max(a.y, a.w) + reach)
        default:
            // A polygon's corners, low and high, as `PlateShape` keeps them.
            low = SIMD2(a.x, a.y)
            high = SIMD2(a.z, a.w)
        }
        guard !low.x.isNaN, !low.y.isNaN, !high.x.isNaN, !high.y.isNaN else { return nil }
        // A pixel's middle lies half a pixel past its index.
        func span(_ lo: Double, _ hi: Double, _ count: Int) -> ClosedRange<Int>? {
            let first = min(max(lo - 1.5, -1), Double(count)).rounded(.down)
            let last = max(min(hi + 0.5, Double(count)), -1).rounded(.up)
            let from = max(Int(first), 0), to = min(Int(last), count - 1)
            return from <= to ? from...to : nil
        }
        guard let rows = span(low.y, high.y, height), let columns = span(low.x, high.x, width) else { return nil }
        return (rows, columns)
    }

    /// The thing laid into his sprite: its `grip` pixel on `hand`, a pixel of his box as `origin` is, both facing
    /// right as drawn, so that mirrored with him it is turned with him. It is drawn over him but for his hands on it,
    /// whose pixels are drawn after it: led (`held` `.led`), the hand point and the pixel under it, which lie on its
    /// bar; in his arms, his near forearm across it, his pixels on those two rows from his hand back, and his far hand
    /// on its near edge (`farHand`) [judges 1 and 2]. `behind` draws it only where he has none, as in his turn square
    /// to you, where it stands behind him. Its inks are moved past his palette's `past` entries. The sprite grows to
    /// hold both, and `origin` is where it then starts in his box.
    static func compose(
        _ thing: IndexedSprite, grip: (x: Int, y: Int), at hand: (x: Int, y: Int), held: Held, behind: Bool = false,
        farHand: (x: Int, y: Int)? = nil, onto sprite: IndexedSprite, origin: (x: Int, y: Int), inksFrom past: Int) -> (sprite: IndexedSprite, origin: (x: Int, y: Int)) {
        let tx = hand.x - grip.x, ty = hand.y - grip.y
        let x0 = min(origin.x, tx), y0 = min(origin.y, ty)
        let width = max(origin.x + sprite.width, tx + thing.width) - x0
        let height = max(origin.y + sprite.height, ty + thing.height) - y0
        var pixels = [UInt8](repeating: 0, count: width * height)
        let hx = origin.x - x0, hy = origin.y - y0
        for y in 0..<sprite.height {
            let row = (hy + y) * width + hx
            for x in 0..<sprite.width { pixels[row + x] = sprite.pixels[y * sprite.width + x] }
        }
        let kx = tx - x0, ky = ty - y0
        for y in 0..<thing.height {
            for x in 0..<thing.width {
                let ink = thing.pixels[y * thing.width + x]
                guard ink != 0 else { continue }
                let i = (ky + y) * width + kx + x
                let px = tx + x, py = ty + y
                let onRows = (hand.y...hand.y + 1).contains(py)
                let onHand = held == .arms
                    ? (onRows && px <= hand.x) || (farHand.map { $0.x == px && $0.y == py } ?? false)
                    : onRows && px == hand.x
                let over = !behind && !onHand
                if over || pixels[i] == 0 { pixels[i] = UInt8(clamping: past + Int(ink)) }
            }
        }
        return (IndexedSprite(width: width, height: height, pixels: pixels), (x0, y0))
    }

    // MARK: Plate.metal's distances, on the CPU

    /// The shape's signed distance at `p` in the plate's pixels, negative inside, as the shader has it.
    static func distance(_ p: SIMD2<Float>, _ s: PlateShape, points: [SIMD2<Float>]) -> Float {
        switch s.kind {
        case PlateShape.ellipse: return ellipseDistance(p, s.a)
        case PlateShape.box: return boxDistance(p, s.a)
        case PlateShape.line:
            return segmentDistance(p, SIMD2(s.a.x, s.a.y), SIMD2(s.a.z, s.a.w)) - s.b.x
        default:
            return polygonDistance(p, points: points, first: Int(s.firstPoint), count: Int(s.pointCount))
        }
    }

    private static func ellipseDistance(_ p: SIMD2<Float>, _ a: SIMD4<Float>) -> Float {
        let r = SIMD2(a.z, a.w)
        let q = (p - SIMD2(a.x, a.y)) / r
        let k = simd_length(q)
        if k < 1e-4 { return -min(r.x, r.y) }
        return (k - 1) * k / simd_length(q / r)
    }

    private static func boxDistance(_ p: SIMD2<Float>, _ a: SIMD4<Float>) -> Float {
        let half = SIMD2(a.z, a.w) * 0.5
        let q = simd_abs(p - (SIMD2(a.x, a.y) + half)) - half
        return simd_length(simd_max(q, .zero)) + min(max(q.x, q.y), 0)
    }

    private static func segmentDistance(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
        let e = b - a, w = p - a
        let ee = simd_dot(e, e)
        let along = ee > 0 ? simd_clamp(simd_dot(w, e) / ee, 0, 1) : 0
        return simd_length(w - e * along)
    }

    /// Filled by the nonzero rule.
    private static func polygonDistance(_ p: SIMD2<Float>, points: [SIMD2<Float>], first: Int, count: Int) -> Float {
        var nearest: Float = 1e9
        var winding = 0
        for i in 0..<count {
            let a = points[first + i], b = points[first + (i + 1 == count ? 0 : i + 1)]
            nearest = min(nearest, segmentDistance(p, a, b))
            let e = b - a, w = p - a
            let side = e.x * w.y - e.y * w.x
            if a.y <= p.y {
                if b.y > p.y, side > 0 { winding += 1 }
            } else if b.y <= p.y, side < 0 {
                winding -= 1
            }
        }
        return winding != 0 ? -nearest : nearest
    }
}
