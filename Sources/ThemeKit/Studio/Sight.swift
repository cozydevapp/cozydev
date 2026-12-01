import CozyCore
import Foundation
import SceneEngine

/// A thing a run drew at its last tick: an item of a theme layer as the layer last drew it, one of the figures
/// (the man, his klump, the garden, a small klump, the thing he set down), or an engine layer as a whole.
public struct Thing: Codable, Equatable {
    /// "item", "man", "klump", "garden", "small", "down" or "layer".
    public var kind: String
    /// The item's id; the layer's name; the figure's label.
    public var name: String
    /// The name of the layer it is drawn in; the figures', the man's layer.
    public var layer: String
    /// Which of a counted item's copies, or of the figures with the same label; 0 otherwise.
    public var copy: Int
    /// The plate or flipbook an item shows.
    public var source: String?
    /// The flipbook's frame an item shows; 0 for a plate.
    public var frame: Int?
    /// Its box in the window's pixels, clipped to the frame.
    public var rect: PixelRect
    /// Its whole box in the window's pixels, before the frame clips it: where its plate's own pixels start.
    public var box: PixelRect
    /// Its place in the draw order among the theme's things, the figures and the engine's layers; larger is in front.
    public var order: Int
    /// An item drawn turned about its box's middle, as at a `mirror` place.
    public var mirrored: Bool = false
}

/// A thing's own pixels: its alpha over its `rect`, row by row, with nothing in front of it or behind it.
public struct ThingMask: Equatable {
    public var thing: Thing
    /// rect.w × rect.h.
    public var alpha: [UInt8]

    /// Whether the thing drew the scene pixel (x, y): its alpha there is over a tenth.
    public func covers(x: Int, y: Int) -> Bool {
        let rect = thing.rect
        guard x >= rect.x, y >= rect.y, x < rect.maxX, y < rect.maxY else { return false }
        return Sight.covers(alpha[(y - rect.y) * rect.w + (x - rect.x)])
    }
}

/// Which thing drew a pixel, read from what each layer last drew: each item drawn again alone by the engine's own
/// rasteriser (`StudioRun.itemPixels`), each figure from its own sprite, never from a copy of either on the CPU.
public enum Sight {
    /// Alpha over a tenth of full.
    static func covers(_ alpha: UInt8) -> Bool { Int(alpha) * 10 > 255 }

    /// A thing and where to find it again in the run: an item's layer and its index in the layer's last draw, a
    /// figure's index among the figures, an engine layer's index.
    private struct Entry {
        enum Where { case item(layer: Int, index: Int), figure(Int), layer(Int) }
        var thing: Thing
        var at: Where
    }

    /// Every item, figure and engine layer at the run's last tick in draw order, back to front. Things wholly
    /// outside the frame are left out.
    private static func entries(run: StudioRun) throws -> [Entry] {
        let frame = PixelRect(x: 0, y: 0, w: run.width, h: run.height)
        let names = run.layerNames
        var entries: [Entry] = []
        var order = 0
        for layer in run.doc.layers.indices {
            let spec = run.doc.layers[layer]
            if spec.kind == .man {
                var copies: [String: Int] = [:]
                for (i, figure) in try run.figures().enumerated() {
                    let copy = copies[figure.label, default: 0]
                    copies[figure.label] = copy + 1
                    let sprite = figure.draw.spriteRect
                    let box = PixelRect(x: sprite.x, y: sprite.y, w: sprite.width, h: sprite.height)
                    var rect = box.clipped(run.width, run.height)
                    if let clip = figure.draw.clip {
                        rect = intersection(rect, PixelRect(x: clip.x, y: clip.y, w: clip.width, h: clip.height))
                    }
                    order += 1
                    guard !rect.isEmpty else { continue }
                    let thing = Thing(
                        kind: figure.label, name: figure.label, layer: names[layer], copy: copy, source: nil, frame: nil,
                        rect: rect, box: box, order: order)
                    entries.append(Entry(thing: thing, at: .figure(i)))
                }
            } else if spec.kind.isEngine {
                order += 1
                let thing = Thing(
                    kind: "layer", name: names[layer], layer: names[layer], copy: 0, source: nil, frame: nil, rect: frame,
                    box: frame, order: order)
                entries.append(Entry(thing: thing, at: .layer(layer)))
            } else {
                guard let drawn = run.lastDraw(layer: layer) else { continue }
                // A coarse layer's items stand on its half-size grid, each of its pixels 2 × 2 of the window's.
                let scale = drawn.frame.coarse ? 2 : 1
                for (i, state) in drawn.items.enumerated() {
                    order += 1
                    let size =
                        run.doc.plates[state.source].map { ($0.width, $0.height) }
                        ?? run.doc.sprites[state.source].map { ($0.width, $0.height) }
                    guard let size else { continue }
                    let box = PixelRect(x: state.x * scale, y: state.y * scale, w: size.0 * scale, h: size.1 * scale)
                    let rect = box.clipped(run.width, run.height)
                    guard !rect.isEmpty else { continue }
                    let thing = Thing(
                        kind: "item", name: state.item, layer: names[layer], copy: state.copy, source: state.source,
                        frame: state.frame, rect: rect, box: box, order: order, mirrored: state.mirrored)
                    entries.append(Entry(thing: thing, at: .item(layer: layer, index: i)))
                }
            }
        }
        return entries
    }

    private static func intersection(_ a: PixelRect, _ b: PixelRect) -> PixelRect {
        let x0 = max(a.x, b.x), y0 = max(a.y, b.y)
        let x1 = min(a.maxX, b.maxX), y1 = min(a.maxY, b.maxY)
        return PixelRect(x: x0, y: y0, w: max(x1 - x0, 0), h: max(y1 - y0, 0))
    }

    /// The items and figures at the run's last tick, back to front: the items as each layer last drew them.
    public static func things(run: StudioRun) -> [Thing] {
        ((try? entries(run: run)) ?? []).map(\.thing).filter { $0.kind != "layer" }
    }

    /// The thing's own pixels over its rect, as `things(run:)` or `at(x:y:run:)` gave it at the run's last tick.
    public static func mask(of thing: Thing, run: StudioRun) throws -> ThingMask {
        guard let entry = try entries(run: run).first(where: { same($0.thing, thing) }) else {
            throw StudioRunError("the run drew no \(thing.kind) \(Printable.quoted(thing.name)) at its last tick")
        }
        let rect = entry.thing.rect
        var alpha = [UInt8](repeating: 0, count: rect.w * rect.h)
        switch entry.at {
        case .item(let layer, let index):
            let image = try run.itemPixels(layer: layer, item: index, region: rect)
            // The image is the rect's own pixels.
            for y in 0..<rect.h {
                for x in 0..<rect.w { alpha[y * rect.w + x] = alphaAt(image, x: x, y: y) }
            }
        case .layer(let layer):
            fill(&alpha, rect: rect, from: try run.layerPixels(layer))
        case .figure(let index):
            let draw = try run.figures()[index].draw
            for y in rect.y..<rect.maxY {
                for x in rect.x..<rect.maxX { alpha[(y - rect.y) * rect.w + (x - rect.x)] = figureAlpha(draw, x: x, y: y) }
            }
        }
        return ThingMask(thing: entry.thing, alpha: alpha)
    }

    /// Front to back: the items and figures with a pixel there, then the engine's layers (sky, weather, events,
    /// lights, beam) that drew one, as "layer" things, whatever their place in the order. A point outside the frame
    /// is refused.
    public static func at(x: Int, y: Int, run: StudioRun) throws -> [Thing] {
        guard x >= 0, y >= 0, x < run.width, y < run.height else {
            throw StudioRunError("(\(x), \(y)) is outside the frame, which is \(run.width) × \(run.height)")
        }
        var hits: [Thing] = []
        var layers: [Thing] = []
        // Only the things whose boxes hold the point are drawn again.
        for entry in try entries(run: run) {
            let rect = entry.thing.rect
            guard x >= rect.x, y >= rect.y, x < rect.maxX, y < rect.maxY else { continue }
            switch entry.at {
            case .item(let layer, let index):
                let one = PixelRect(x: x, y: y, w: 1, h: 1)
                if covers(alphaAt(try run.itemPixels(layer: layer, item: index, region: one), x: 0, y: 0)) { hits.append(entry.thing) }
            case .figure(let index):
                if covers(figureAlpha(try run.figures()[index].draw, x: x, y: y)) { hits.append(entry.thing) }
            case .layer(let layer):
                if covers(alphaAt(try run.layerPixels(layer), x: x, y: y)) { layers.append(entry.thing) }
            }
        }
        return hits.sorted { $0.order > $1.order } + layers.sorted { $0.order > $1.order }
    }

    /// The last of a plate's shapes that holds the scene pixel (x, y), by its geometry at the pixel's middle: a hint,
    /// counted on the CPU after the thing is found, not what the GPU drew. Nil for a thing that shows no plate, and
    /// for a point no shape holds.
    public static func shape(of thing: Thing, x: Int, y: Int, doc: SceneDoc) -> Int? {
        guard thing.kind == "item", let source = thing.source, let plate = doc.plates[source], plate.width > 0,
            plate.height > 0
        else { return nil }
        let scale = Double(thing.box.w) / Double(plate.width)
        guard scale > 0 else { return nil }
        // A mirrored item's plate is drawn turned about its box's middle, so its left edge is the plate's right.
        let column = thing.mirrored ? thing.box.maxX - 1 - x : x - thing.box.x
        let px = (Double(column) + 0.5) / scale, py = (Double(y - thing.box.y) + 0.5) / scale
        return plate.shapes.lastIndex { holds($0.geometry, px, py) }
    }

    // MARK: Reading

    private static func same(_ a: Thing, _ b: Thing) -> Bool {
        a.kind == b.kind && a.name == b.name && a.layer == b.layer && a.copy == b.copy
    }

    private static func alphaAt(_ image: RGBAImage, x: Int, y: Int) -> UInt8 {
        guard x >= 0, y >= 0, x < image.width, y < image.height else { return 0 }
        return image.pixels[(y * image.width + x) * 4 + 3]
    }

    private static func fill(_ alpha: inout [UInt8], rect: PixelRect, from image: RGBAImage) {
        for y in rect.y..<rect.maxY {
            for x in rect.x..<rect.maxX { alpha[(y - rect.y) * rect.w + (x - rect.x)] = alphaAt(image, x: x, y: y) }
        }
    }

    /// A figure's alpha at a scene pixel: full where its sprite's index is not 0, inside its clip, turned as its draw
    /// says, as the overlay draws it.
    static func figureAlpha(_ draw: FigureDraw, x: Int, y: Int) -> UInt8 {
        figureIndex(draw, x: x, y: y) != 0 ? 255 : 0
    }

    /// The index into its palette a figure's sprite has at a scene pixel, inside its clip, turned as its draw says;
    /// 0, the transparent one, outside it.
    static func figureIndex(_ draw: FigureDraw, x: Int, y: Int) -> Int {
        if let clip = draw.clip {
            guard x >= clip.x, y >= clip.y, x < clip.x + clip.width, y < clip.y + clip.height else { return 0 }
        }
        let sprite = draw.sprite, rect = draw.spriteRect
        var sx = x - rect.x
        let sy = y - rect.y
        if draw.mirrored { sx = sprite.width - 1 - sx }
        guard sx >= 0, sy >= 0, sx < sprite.width, sy < sprite.height, sprite.pixels.count >= sprite.width * sprite.height
        else { return 0 }
        return Int(sprite.pixels[sy * sprite.width + sx])
    }

    // MARK: Shapes

    private static func holds(_ geometry: ShapeGeometry, _ x: Double, _ y: Double) -> Bool {
        switch geometry {
        case .ellipse(let cx, let cy, let rx, let ry):
            guard rx > 0, ry > 0 else { return false }
            let dx = (x - cx) / rx, dy = (y - cy) / ry
            return dx * dx + dy * dy <= 1
        case .box(let bx, let by, let w, let h):
            return x >= bx && x < bx + w && y >= by && y < by + h
        case .taper(let cx, let top, let bottom, let topWidth, let bottomWidth):
            guard bottom > top, y >= top, y <= bottom else { return false }
            let half = (topWidth + (bottomWidth - topWidth) * (y - top) / (bottom - top)) / 2
            return abs(x - cx) <= half
        case .poly(let points):
            // The nonzero rule, as the poly is filled.
            var winding = 0
            for i in points.indices where points[i].count >= 2 && points[(i + 1) % points.count].count >= 2 {
                let a = points[i], b = points[(i + 1) % points.count]
                let side = (b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])
                if a[1] <= y {
                    if b[1] > y && side > 0 { winding += 1 }
                } else if b[1] <= y && side < 0 {
                    winding -= 1
                }
            }
            return winding != 0
        case .line(let x0, let y0, let x1, let y1, let width):
            let dx = x1 - x0, dy = y1 - y0
            let length = dx * dx + dy * dy
            let t = length > 0 ? min(max(((x - x0) * dx + (y - y0) * dy) / length, 0), 1) : 0
            let ex = x - (x0 + t * dx), ey = y - (y0 + t * dy)
            return (ex * ex + ey * ey).squareRoot() <= width / 2
        }
    }
}
