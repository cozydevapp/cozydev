import CoreGraphics
import CozyCore
import Foundation
import SceneEngine

/// A PNG read as text: the colour at a point, a small box of colours, or how many pixels hold one colour, so that an
/// agent can ask a picture a question that looking cannot answer. The PNG is read with the caps a reference's is
/// (`Reference.image`): a regular file of at most 4 MB and 4096 a side.
public enum PixelText {
    /// The most pixels a box's side may be: a box is printed pixel by pixel.
    public static let largestBox = 64

    /// A pixel as the image holds it, its alpha not premultiplied.
    struct Pixel: Equatable {
        var r, g, b, a: UInt8
        var hex: String { String(format: "%02x%02x%02x", r, g, b) }
    }

    /// The image's pixels as sRGB, four bytes each, the top row first.
    static func pixels(_ png: URL) throws -> (width: Int, height: Int, data: [Pixel]) {
        let image = try Reference.image(png)
        let (width, height) = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { throw StudioError("\(Printable.quoted(png.lastPathComponent)) cannot be read as \(width) × \(height) pixels") }
        let data = (0..<(width * height)).map { i -> Pixel in
            let a = bytes[4 * i + 3]
            func straight(_ v: UInt8) -> UInt8 { a == 0 || a == 255 ? v : UInt8(min(255, Int(v) * 255 / Int(a))) }
            return Pixel(r: straight(bytes[4 * i]), g: straight(bytes[4 * i + 1]), b: straight(bytes[4 * i + 2]), a: a)
        }
        return (width, height, data)
    }

    /// `#rrggbb` (the `#` optional) as three bytes.
    static func colour(_ text: String) throws -> (UInt8, UInt8, UInt8) {
        let digits = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard digits.count == 6, let value = UInt32(digits, radix: 16), digits.allSatisfy(\.isHexDigit) else {
            throw StudioError("--count is a colour as #rrggbb, not \(Printable.quoted(text))")
        }
        return (UInt8(value >> 16), UInt8((value >> 8) & 255), UInt8(value & 255))
    }

    /// The answer to one of the three questions, as text and JSON. `at` holds the points asked for, none when the
    /// question is another: one point is answered as `#rrggbb alpha <a>`, several a line each led by its `<x>,<y>`.
    /// With `grid` the box is read as `grid` reads it, and with `stats` the box, or without one the whole picture, as
    /// `stats` reads it; neither goes with a point or a count, nor the two together.
    public static func answer(
        png: URL, at: [(x: Int, y: Int)], box: PixelRect?, count: String?, grid: Bool = false, stats: Bool = false
    ) throws -> StudioOutput {
        if grid || stats {
            guard !(grid && stats) else { throw StudioError("pixels takes one of --grid and --stats, not both") }
            let flag = grid ? "--grid" : "--stats"
            guard at.isEmpty, count == nil else {
                throw StudioError("pixels \(flag) reads a --box\(stats ? " or the whole picture" : ""), not --at or --count")
            }
            guard grid ? box != nil : true else { throw StudioError("pixels --grid reads a --box <x>,<y>,<w>,<h>") }
        } else {
            guard [!at.isEmpty, box != nil, count != nil].filter({ $0 }).count == 1 else {
                throw StudioError("pixels takes exactly one of --at, --box and --count")
            }
        }
        let wanted = try count.map(colour)
        let image = try pixels(png)
        let size = "\(image.width) × \(image.height)"
        struct Point: Encodable { var x: Int, y: Int, colour: String, alpha: Int }
        struct Legend: Encodable { var sign: String, colour: String, alpha: Int, count: Int }
        struct Output: Encodable {
            var colour: String? = nil, alpha: Int? = nil, points: [Point]? = nil, rows: [String]? = nil, count: Int? = nil
            var legend: [Legend]? = nil, stats: Stats? = nil, box: PixelRect? = nil
            var width: Int, height: Int
        }
        if grid || stats {
            let straight = RGBAImage(
                width: image.width, height: image.height, pixels: image.data.flatMap { [$0.r, $0.g, $0.b, $0.a] })
            let part = box ?? PixelRect(x: 0, y: 0, w: image.width, h: image.height)
            let head = "x \(part.x) y \(part.y), \(part.w) × \(part.h) of the \(size) picture"
            if grid {
                let (rows, legend) = try self.grid(straight, box: part)
                return StudioOutput(
                    text: ([head] + gridLines(rows: rows, legend: legend)).joined(separator: "\n"),
                    json: try Studio.json(Output(
                        rows: rows,
                        legend: legend.map { Legend(sign: String($0.sign), colour: $0.colour, alpha: $0.alpha, count: $0.count) },
                        box: part, width: image.width, height: image.height)))
            }
            // Asked without adding, so a side near Int's end is refused rather than overflowing.
            guard part.w >= 1, part.h >= 1, part.x >= 0, part.y >= 0, part.x <= image.width - part.w,
                part.y <= image.height - part.h
            else { throw StudioError("the box \(part) is not inside the \(size) picture") }
            let read = self.stats(straight, box: part)
            return StudioOutput(
                text: ([head] + statsLines(read)).joined(separator: "\n"),
                json: try Studio.json(Output(stats: read, box: part, width: image.width, height: image.height)))
        }
        if !at.isEmpty {
            let points = try at.map { at -> Point in
                guard at.x >= 0, at.y >= 0, at.x < image.width, at.y < image.height else {
                    throw StudioError("the point \(at.x),\(at.y) is outside the \(size) picture")
                }
                let pixel = image.data[at.y * image.width + at.x]
                return Point(x: at.x, y: at.y, colour: "#" + pixel.hex, alpha: Int(pixel.a))
            }
            if points.count == 1 {
                let point = points[0]
                return StudioOutput(
                    text: "\(point.colour) alpha \(point.alpha)",
                    json: try Studio.json(Output(colour: point.colour, alpha: point.alpha, width: image.width, height: image.height)))
            }
            return StudioOutput(
                text: points.map { "\($0.x),\($0.y) \($0.colour) alpha \($0.alpha)" }.joined(separator: "\n"),
                json: try Studio.json(Output(points: points, width: image.width, height: image.height)))
        }
        if let box {
            try checkBox(box, width: image.width, height: image.height)
            let rows = (box.y..<box.maxY).map { y in
                (box.x..<box.maxX).map { image.data[y * image.width + $0].hex }.joined(separator: " ")
            }
            return StudioOutput(
                text: rows.joined(separator: "\n"),
                json: try Studio.json(Output(rows: rows, width: image.width, height: image.height)))
        }
        let (r, g, b) = wanted!
        // A transparent pixel has no colour: it reads as black, so it is not counted as one.
        let found = image.data.reduce(0) { $0 + ($1.a > 0 && $1.r == r && $1.g == g && $1.b == b ? 1 : 0) }
        return StudioOutput(
            text: "\(found) visible pixels of #\(String(format: "%02x%02x%02x", r, g, b))",
            json: try Studio.json(Output(count: found, width: image.width, height: image.height)))
    }

    /// The signs a grid gives its colours, the commonest colour the first: four plain ones, then the letters and the
    /// digits. A transparent pixel is ".".
    static let signs = Array("#+*=abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")

    /// A colour of a grid's legend: its sign, `#rrggbb`, its alpha and how many of the box's pixels have it.
    public typealias Sign = (sign: Character, colour: String, alpha: Int, count: Int)

    /// What `stats` reads of a part of a picture: how many of its pixels are visible (alpha over 0) and of how many
    /// colours (alpha counted), the lightest and the darkest of them by luma with their places, and their mean luma;
    /// nil for each when none is visible. Luma is 0.2126 r + 0.7152 g + 0.0722 b of the colour's bytes, from 0 to 1,
    /// alpha left out.
    public struct Stats: Encodable, Equatable {
        public struct Point: Encodable, Equatable {
            public var x: Int, y: Int
            public var colour: String
            public var alpha: Int
            public var luma: Double
        }
        public var colours: Int
        public var visible: Int
        public var lightest: Point?
        public var darkest: Point?
        public var meanLuma: Double?
    }

    /// The pixel at (x, y) of a picture whose pixels are straight, not premultiplied.
    private static func pixel(_ image: RGBAImage, _ x: Int, _ y: Int) -> Pixel {
        let i = 4 * (y * image.width + x)
        return Pixel(r: image.pixels[i], g: image.pixels[i + 1], b: image.pixels[i + 2], a: image.pixels[i + 3])
    }

    private static func luma(_ p: Pixel) -> Double {
        (0.2126 * Double(p.r) + 0.7152 * Double(p.g) + 0.0722 * Double(p.b)) / 255
    }

    /// A picture's part as text: a sign a colour, the commonest colour the plainest sign, a transparent pixel ".",
    /// and under it the legend: each sign, its colour as #rrggbb (and its alpha when not 255) and its count. The
    /// picture's pixels are straight, not premultiplied; two pixels of one colour and another alpha are two colours.
    /// Of colours equally common, the first met row by row gets the earlier sign. The box is at most `largestBox` a
    /// side and inside the picture; a box of more colours than there are signs is refused with their count.
    static func grid(_ image: RGBAImage, box: PixelRect) throws -> (rows: [String], legend: [Sign]) {
        try checkBox(box, width: image.width, height: image.height)
        var counts: [UInt32: (count: Int, first: Int)] = [:]
        func key(_ p: Pixel) -> UInt32 { UInt32(p.r) << 24 | UInt32(p.g) << 16 | UInt32(p.b) << 8 | UInt32(p.a) }
        for y in box.y..<box.maxY {
            for x in box.x..<box.maxX {
                let p = pixel(image, x, y)
                guard p.a > 0 else { continue }
                let k = key(p)
                if let known = counts[k] {
                    counts[k] = (known.count + 1, known.first)
                } else {
                    counts[k] = (1, counts.count)
                }
            }
        }
        guard counts.count <= signs.count else {
            throw StudioError(
                "the box \(box) holds \(counts.count) colours and a grid has \(signs.count) signs: a smaller box, or --stats")
        }
        let ordered = counts.sorted { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.value.first < $1.value.first }
        var sign: [UInt32: Character] = [:]
        var legend: [Sign] = []
        for (n, (k, value)) in ordered.enumerated() {
            sign[k] = signs[n]
            legend.append((signs[n], String(format: "#%06x", k >> 8), Int(k & 255), value.count))
        }
        let rows = (box.y..<box.maxY).map { y in
            String((box.x..<box.maxX).map { x -> Character in
                let p = pixel(image, x, y)
                return p.a > 0 ? sign[key(p)]! : "."
            })
        }
        return (rows, legend)
    }

    /// How many colours, the lightest and the darkest visible pixel with their places, and the mean luma, of the part
    /// of the picture inside `box` (cut to the picture), its pixels straight, not premultiplied. Of pixels equally
    /// light, or dark, the first met row by row is given.
    static func stats(_ image: RGBAImage, box: PixelRect) -> Stats {
        let part = box.clipped(image.width, image.height)
        var colours = Set<UInt32>()
        var visible = 0, sum = 0.0
        var lightest: Stats.Point?, darkest: Stats.Point?
        for y in part.y..<part.maxY {
            for x in part.x..<part.maxX {
                let p = pixel(image, x, y)
                guard p.a > 0 else { continue }
                visible += 1
                colours.insert(UInt32(p.r) << 24 | UInt32(p.g) << 16 | UInt32(p.b) << 8 | UInt32(p.a))
                let l = luma(p)
                sum += l
                let point = Stats.Point(x: x, y: y, colour: "#" + p.hex, alpha: Int(p.a), luma: l)
                if lightest.map({ l > $0.luma }) ?? true { lightest = point }
                if darkest.map({ l < $0.luma }) ?? true { darkest = point }
            }
        }
        return Stats(
            colours: colours.count, visible: visible, lightest: lightest, darkest: darkest,
            meanLuma: visible > 0 ? sum / Double(visible) : nil)
    }

    /// A grid's rows and its legend as lines: the rows, then a line a sign, and the transparent pixels' count.
    static func gridLines(rows: [String], legend: [Sign]) -> [String] {
        let transparent = rows.reduce(0) { $0 + $1.filter { $0 == "." }.count }
        return rows
            + legend.map { "\($0.sign) \($0.colour)\($0.alpha == 255 ? "" : " alpha \($0.alpha)") \($0.count)" }
            + (transparent > 0 ? [". transparent \(transparent)"] : [])
    }

    /// How a layer's own pixels are shown: as a grid, or as a picture with the line that says what it is and its
    /// magnification (1 when it is reduced).
    public enum LayerShown {
        case grid(rows: [String], legend: [Sign])
        case picture(URL, line: String, scale: Int)
    }

    /// A layer's own pixels (straight, a blank pixel transparent) as a grid when it fits one: at most `largestBox` a
    /// side and of no more colours than a grid has signs. Otherwise as `pixels.png` in `out` (made only then): each
    /// pixel magnified by the largest whole number that keeps each side within `Pictures.longestSide`, at least 1, and
    /// when 1 is still over, one pixel of every n a side, n the smallest whole divisor that brings it within. A blank
    /// pixel is drawn as a grey checkerboard of 8 px squares, so that it is not read as a dark one.
    static func layer(_ image: RGBAImage, out: URL) throws -> LayerShown {
        let whole = PixelRect(x: 0, y: 0, w: image.width, h: image.height)
        let why: String
        let colours = stats(image, box: whole).colours
        if max(image.width, image.height) > largestBox {
            why = "the box is over \(largestBox) a side"
        } else if colours > signs.count {
            why = "the layer holds \(colours) colours and a grid has \(signs.count) signs"
        } else {
            let (rows, legend) = try grid(image, box: whole)
            return .grid(rows: rows, legend: legend)
        }
        let longest = Pictures.longestSide, side = max(image.width, image.height)
        let scale = max(1, longest / side)
        let reduced = side > longest ? (side + longest - 1) / longest : 1
        let (w, h) = reduced > 1
            ? ((image.width + reduced - 1) / reduced, (image.height + reduced - 1) / reduced)
            : (image.width * scale, image.height * scale)
        var picture = Raster(width: w, height: h)
        for y in 0..<h {
            for x in 0..<w {
                let (sx, sy) = reduced > 1 ? (x * reduced, y * reduced) : (x / scale, y / scale)
                let p = pixel(image, sx, sy)
                picture[x, y] = p.a > 0
                    ? SIMD3(Double(p.r), Double(p.g), Double(p.b))
                    : (x / 8 + y / 8) % 2 == 0 ? SIMD3(40, 40, 44) : SIMD3(64, 64, 70)
            }
        }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let path = out.appendingPathComponent("pixels.png")
        try picture.write(path)
        let how = reduced > 1 ? "reduced \(reduced)×: one pixel of every \(reduced) a side" : "magnified \(scale)×"
        return .picture(
            path,
            line: "\(why), so no grid: the layer's own pixels as a \(w) × \(h) picture, \(how); "
                + "a blank pixel is a grey checkerboard",
            scale: reduced > 1 ? 1 : scale)
    }

    /// The stats as lines: the visible pixels and colours, the lightest, the darkest and the mean luma.
    static func statsLines(_ stats: Stats) -> [String] {
        guard let lightest = stats.lightest, let darkest = stats.darkest, let mean = stats.meanLuma else {
            return ["no visible pixel"]
        }
        func shown(_ p: Stats.Point) -> String {
            "\(p.colour)\(p.alpha == 255 ? "" : " alpha \(p.alpha)") at \(p.x),\(p.y), luma \(String(format: "%.3f", p.luma))"
        }
        return [
            "\(stats.visible) visible pixel\(stats.visible == 1 ? "" : "s") of \(stats.colours) colour\(stats.colours == 1 ? "" : "s")",
            "lightest " + shown(lightest), "darkest " + shown(darkest), "mean luma \(String(format: "%.3f", mean))",
        ]
    }

    /// A box of at most `largestBox` a side, inside a picture of `width` × `height`.
    static func checkBox(_ box: PixelRect, width: Int, height: Int) throws {
        guard box.w >= 1, box.h >= 1, max(box.w, box.h) <= largestBox else {
            throw StudioError(
                "a box is from 1 × 1 to \(largestBox) × \(largestBox) pixels, not \(box.w) × \(box.h): "
                    + "the largest side is \(largestBox)")
        }
        // Asked without adding, so a side near Int's end is refused rather than overflowing.
        guard box.x >= 0, box.y >= 0, box.x <= width - box.w, box.y <= height - box.h else {
            throw StudioError("the box \(box) is not inside the \(width) × \(height) picture")
        }
    }

    /// A premultiplied picture, as the GPU gives it, with its colours straight.
    static func straight(_ image: RGBAImage) -> RGBAImage {
        var out = image
        for i in stride(from: 0, to: out.pixels.count - out.pixels.count % 4, by: 4) {
            let a = Int(out.pixels[i + 3])
            guard a > 0, a < 255 else { continue }
            for c in 0..<3 { out.pixels[i + c] = UInt8(min(255, (Int(out.pixels[i + c]) * 255 + a / 2) / a)) }
        }
        return out
    }

    /// Two pictures of one size compared pixel by pixel (colour and alpha), within `box` when one is given: how many
    /// differ and the box around them, exit 1 when any does. With `out`, one picture of the part compared: a, b and
    /// b with each differing pixel marked and their box outlined, side by side, or one above the other when they are
    /// too wide for that, a pixel a pixel.
    public static func diff(a: URL, b: URL, box: PixelRect?, out: URL?) throws -> StudioOutput {
        let first = try pixels(a), second = try pixels(b)
        guard first.width == second.width, first.height == second.height else {
            throw StudioError(
                "\(Printable.quoted(a.lastPathComponent)) is \(first.width) × \(first.height) and "
                    + "\(Printable.quoted(b.lastPathComponent)) \(second.width) × \(second.height): pictures of two sizes "
                    + "are not compared")
        }
        let (width, height) = (first.width, first.height)
        let whole = PixelRect(x: 0, y: 0, w: width, h: height)
        let part = box ?? whole
        // Asked without adding, so a side near Int's end is refused rather than overflowing.
        guard part.w >= 1, part.h >= 1, part.x >= 0, part.y >= 0, part.x <= width - part.w, part.y <= height - part.h else {
            throw StudioError("the box \(part) is not inside the \(width) × \(height) pictures")
        }
        var differs: [(x: Int, y: Int)] = []
        var found: PixelRect?
        for y in part.y..<part.maxY {
            for x in part.x..<part.maxX where first.data[y * width + x] != second.data[y * width + x] {
                differs.append((x, y))
                let one = PixelRect(x: x, y: y, w: 1, h: 1)
                found = found.map { $0.union(one) } ?? one
            }
        }
        func shown(_ r: PixelRect) -> String { "x \(r.x) y \(r.y), \(r.w) × \(r.h)" }
        var lines = [
            found.map { "\(differs.count) pixel\(differs.count == 1 ? "" : "s") differ, in \(shown($0))" }
                ?? "no pixel differs"
        ]
        if let box { lines[0] += " (within the box \(shown(box)))" }
        if let out {
            func raster(_ image: (width: Int, height: Int, data: [Pixel])) -> Raster {
                var raster = Raster(width: part.w, height: part.h)
                for y in 0..<part.h {
                    for x in 0..<part.w {
                        let pixel = image.data[(part.y + y) * width + part.x + x]
                        raster[x, y] = SIMD3(Double(pixel.r), Double(pixel.g), Double(pixel.b))
                    }
                }
                return raster
            }
            let left = raster(first), middle = raster(second)
            var marked = middle
            for (x, y) in differs { marked[x - part.x, y - part.y] = SceneDiff.boxColour }
            if let found {
                Pictures.outline(&marked, PixelRect(x: found.x - part.x, y: found.y - part.y, w: found.w, h: found.h).grown(1), SceneDiff.boxColour)
            }
            let gap = 2
            let panels = [left, middle, marked]
            let across = 3 * part.w + 2 * gap <= Pictures.longestSide && part.h <= Pictures.longestSide
            let down = part.w <= Pictures.longestSide && 3 * part.h + 2 * gap <= Pictures.longestSide
            guard across || down else {
                throw StudioError(
                    "three \(part.w) × \(part.h) pictures fit \(Pictures.longestSide) px neither side by side nor one "
                        + "above the other; give a --box of at most \((Pictures.longestSide - 2 * gap) / 3) a side")
            }
            var laid = across
                ? Raster(width: 3 * part.w + 2 * gap, height: part.h, fill: Pictures.ground)
                : Raster(width: part.w, height: 3 * part.h + 2 * gap, fill: Pictures.ground)
            for (k, panel) in panels.enumerated() {
                laid.paste(panel, x: across ? k * (part.w + gap) : 0, y: across ? 0 : k * (part.h + gap))
            }
            try laid.write(out)
            lines.append(
                "\(out.path)  a, b and the pixels that differ marked, \(across ? "side by side" : "one above the other")"
                    + (box == nil ? "" : ", of the box \(shown(part))"))
        }
        struct Output: Encodable { var count: Int, box: PixelRect?, width: Int, height: Int, picture: String? }
        return StudioOutput(
            text: lines.joined(separator: "\n"),
            json: try Studio.json(Output(count: differs.count, box: found, width: width, height: height, picture: out?.path)),
            exit: differs.isEmpty ? 0 : 1)
    }
}
