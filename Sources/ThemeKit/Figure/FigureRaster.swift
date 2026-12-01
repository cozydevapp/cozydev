import CoreGraphics
import CozyCore
import Foundation

/// Turns a rig of shapes into an indexed sprite: a hard outline round the figure, inner lines where a
/// part passes in front of another group, and light from above.
public enum FigureRaster {
    /// A rig that cannot be drawn as written. A path that does not parse throws `FigurePath.ParseError`.
    public enum Failure: Error, Equatable {
        /// The pose moves a part the rig does not have, which is a typo rather than a part at rest.
        case unknownPart(String)
        /// Core Graphics would not make a bitmap or move a path.
        case graphics(String)
    }

    /// Draws the parts, each moved by the pose, into a sprite of `box` (in points) at a pixel a point.
    /// `view` places the moved figure in the box's coordinates, as the bake does when it fits a figure into its box.
    /// It throws rather than leave a part out.
    public static func render(
        _ parts: [FigurePart], pose: FigurePose, box: CGRect, view: CGAffineTransform = .identity,
        indices: (Ramp, Shade) -> UInt8
    ) throws -> IndexedSprite {
        let w = max(1, Int(box.width.rounded(.up)))
        let h = max(1, Int(box.height.rounded(.up)))
        let n = parts.count

        let names = Set(parts.map(\.name))
        if let stray = pose.parts.keys.sorted().first(where: { !names.contains($0) }) {
            throw Failure.unknownPart(stray)
        }
        let coverage = try parts.map { part -> [UInt8]? in
            let c = try cover(part, pose.parts[part.name] ?? PartMove(), box: box, view: view, w: w, h: h)
            return part.hairline ? c.map { thinned($0, w: w, h: h) } : c
        }

        // The owner of a pixel is the frontmost part covering at least half of it.
        var owner = [Int](repeating: -1, count: w * h)
        for i in 0..<(w * h) {
            var k = n - 1
            while k >= 0 {
                if let c = coverage[k], c[i] >= 128 { owner[i] = k; break }
                k -= 1
            }
        }
        // A detail smaller than a pixel (an eye) covers none by half, but it never vanishes: it takes
        // the pixel it covers most, where the figure behind it is.
        for k in 0..<n where parts[k].detail && !owner.contains(k) {
            guard let c = coverage[k] else { continue }
            var best = -1
            for i in 0..<(w * h) where owner[i] >= 0 && owner[i] < k && c[i] > 0 {
                if best < 0 || c[i] > c[best] { best = i }
            }
            if best >= 0 { owner[best] = k }
        }
        func own(_ x: Int, _ y: Int) -> Int {
            (x < 0 || y < 0 || x >= w || y >= h) ? -1 : owner[y * w + x]
        }
        // The light falls through a hairline: a part's shading sees what lies under it, so a pole drawn across a ski
        // leaves the ski's light and shadow as they are without it.
        var under = owner
        if parts.contains(where: \.hairline) {
            for i in 0..<(w * h) where owner[i] >= 0 && parts[owner[i]].hairline {
                var k = owner[i] - 1
                under[i] = -1
                while k >= 0 {
                    if !parts[k].hairline, let c = coverage[k], c[i] >= 128 { under[i] = k; break }
                    k -= 1
                }
            }
        }
        func group(_ x: Int, _ y: Int) -> String? {
            let o = (x < 0 || y < 0 || x >= w || y >= h) ? -1 : under[y * w + x]
            return o < 0 ? nil : parts[o].group
        }

        let four = [(1, 0), (-1, 0), (0, 1), (0, -1)]
        var pixels = [UInt8](repeating: 0, count: w * h)

        for y in 0..<h {
            for x in 0..<w {
                let o = own(x, y)
                if o >= 0 {
                    let p = parts[o]
                    var shade = Shade.base
                    if p.hairline {
                        shade = .outline
                    } else if !p.detail {
                        var line = false
                        for (dx, dy) in four where !p.bare {
                            let o2 = own(x + dx, y + dy)
                            if o2 > o && parts[o2].group != p.group && !parts[o2].detail && !parts[o2].bare { line = true }
                        }
                        // Light from above: a pixel at the bottom of its group is in shadow, except on the legs,
                        // and one at its top is lit, except on the face. A bare part's light is its group's own,
                        // whatever lies in front of it, so a ski or a pair is lit alike with him or alone.
                        func covered(_ y: Int) -> Bool {
                            guard y >= 0, y < h else { return false }
                            return parts.indices.contains { k in
                                parts[k].group == p.group && (coverage[k].map { $0[y * w + x] >= 128 } ?? false)
                            }
                        }
                        if p.bare {
                            shade = !covered(y + 1) ? .shadow : !covered(y - 1) ? .hi : .base
                        } else if line {
                            shade = .line
                        } else if group(x, y + 1) != p.group && p.group != "leg" {
                            shade = .shadow
                        } else if group(x, y - 1) != p.group && p.group != "face" {
                            shade = .hi
                        }
                    }
                    pixels[y * w + x] = indices(p.ramp, shade)
                } else {
                    // Outline: every transparent pixel 4-adjacent to the figure, in the frontmost neighbour's ramp;
                    // a hairline has none, and a bare part only its key, the pixel under it.
                    var nb = -1
                    for (dx, dy) in four {
                        let o2 = own(x + dx, y + dy)
                        if o2 >= 0, !parts[o2].hairline, !parts[o2].bare { nb = max(nb, o2) }
                    }
                    if nb < 0, case let o2 = own(x, y - 1), o2 >= 0, parts[o2].bare { nb = o2 }
                    if nb >= 0 { pixels[y * w + x] = indices(parts[nb].ramp, .outline) }
                }
            }
        }
        return IndexedSprite(width: w, height: h, pixels: pixels)
    }

    /// A hairline's coverage made a line a pixel thick: along its longer axis, in each row (or column) it crosses,
    /// the pixel it covers most, if it covers a fifth of it (two it covers alike); and every pixel it covers nearly whole, so a basket
    /// across a shaft keeps its width. Those are covered whole and the rest not at all.
    static func thinned(_ c: [UInt8], w: Int, h: Int) -> [UInt8] {
        var minX = w, maxX = -1, minY = h, maxY = -1
        for i in c.indices where c[i] >= 32 {
            minX = min(minX, i % w); maxX = max(maxX, i % w); minY = min(minY, i / w); maxY = max(maxY, i / w)
        }
        var out = [UInt8](repeating: 0, count: w * h)
        guard maxX >= 0 else { return out }
        for i in c.indices where c[i] >= 200 { out[i] = 255 }
        // Two pixels a line covers alike, its middle on the edge between them, are both kept, so a drawing and its
        // mirror thin alike.
        func keep(_ line: [Int]) {
            guard let most = line.map({ c[$0] }).max(), most >= 48 else { return }
            for i in line where Int(c[i]) >= Int(most) - 8 { out[i] = 255 }
        }
        if maxY - minY >= maxX - minX {
            for y in minY...maxY { keep((minX...maxX).map { y * w + $0 }) }
        } else {
            for x in minX...maxX { keep((minY...maxY).map { $0 * w + x }) }
        }
        return out
    }

    /// The part alone, after its move and the view, as 8-bit coverage with row 0 at the top; nil when hidden.
    private static func cover(
        _ part: FigurePart, _ move: PartMove, box: CGRect, view: CGAffineTransform, w: Int, h: Int
    ) throws -> [UInt8]? {
        if move.hidden { return nil }
        let moved = try movedPaths(part, move, view: view)
        var data = [UInt8](repeating: 0, count: w * h)
        try data.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)
            else { throw Failure.graphics("no bitmap for \(part.name)") }
            ctx.setShouldAntialias(true)
            ctx.setAllowsAntialiasing(true)
            // Memory row 0 is the top, so flip y: points grow downward.
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            ctx.translateBy(x: -box.minX, y: -box.minY)
            for path in moved { ctx.addPath(path) }
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fillPath()
        }
        return data
    }

    /// The box of the figure in a pose, in points after `view`: what a bake fits into a sprite's box. It is the box
    /// of the paths' points, curves' control points included, so it may be a little larger than the figure.
    public static func bounds(_ parts: [FigurePart], pose: FigurePose, view: CGAffineTransform = .identity) throws
        -> CGRect
    {
        var box = CGRect.null
        for part in parts {
            let move = pose.parts[part.name] ?? PartMove()
            if move.hidden { continue }
            for path in try movedPaths(part, move, view: view) { box = box.union(path.boundingBoxOfPath) }
        }
        return box
    }

    /// The part's shapes after its move and the view. Every shape is parsed, so a typo throws.
    private static func movedPaths(_ part: FigurePart, _ move: PartMove, view: CGAffineTransform) throws -> [CGPath] {
        var t = CGAffineTransform(translationX: part.pivot.x + move.dx, y: part.pivot.y + move.dy)
            .rotated(by: move.rotation)
            .scaledBy(x: 1, y: move.scaleY)
            .translatedBy(x: -part.pivot.x, y: -part.pivot.y)
            .concatenating(view)
        return try part.shapes.map { shape in
            guard let p = try cgPath(shape).copy(using: &t) else { throw Failure.graphics("could not move \(part.name)") }
            return p
        }
    }

    private static func cgPath(_ shape: FigureShape) throws -> CGPath {
        switch shape {
        case .roundRect(let r, let radius):
            let rad = min(radius, r.width / 2, r.height / 2)
            return CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil)
        case .ellipse(let c, let rx, let ry, let rotation):
            var t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: rotation)
            return CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry), transform: &t)
        case .circles(let list):
            let p = CGMutablePath()
            for (c, r) in list { p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
            return p
        case .path(let d):
            return try FigurePath.parse(d)
        }
    }
}
