import Foundation
import Metal
import simd
import CozyCore

// The theme's own layers: plates and flipbook frames drawn as shapes by Plate.metal. The man's layer draws
// nothing: he and his klump are drawn by the figure overlays (`figureDraws`, Figure.metal), a pixel a point from
// the 1× sheets, and under them the day's garden, one more figure.

/// Matches `PlateShape` in Plate.metal; `plateShapeLayoutMatches` compares the two layouts.
struct PlateShape {
    var kind: UInt32
    var ink: UInt32
    var flags: UInt32
    var firstPoint: UInt32
    var pointCount: UInt32
    var a: SIMD4<Float>
    var b: SIMD4<Float>
    var screen: SIMD4<Float>
    var ramp: SIMD4<Float>

    static let ellipse: UInt32 = 0, box: UInt32 = 1, polygon: UInt32 = 2, line: UInt32 = 3
    static let screened: UInt32 = 1, ramped: UInt32 = 2

    /// A shape as the shader reads it; a polygon's or a taper's corners go onto the end of `points`.
    init(_ shape: Shape, points: inout [SIMD2<Float>]) {
        kind = Self.box
        ink = UInt32(min(max(shape.ink, 0), 31))
        flags = 0
        firstPoint = UInt32(points.count)
        pointCount = 0
        a = .zero
        b = .zero
        screen = .zero
        ramp = .zero

        func corners(_ list: [SIMD2<Float>]) {
            kind = Self.polygon
            points += list
            pointCount = UInt32(list.count)
            let low = list.reduce(SIMD2<Float>(repeating: .greatestFiniteMagnitude)) { simd_min($0, $1) }
            let high = list.reduce(SIMD2<Float>(repeating: -.greatestFiniteMagnitude)) { simd_max($0, $1) }
            a = list.isEmpty ? .zero : SIMD4(low.x, low.y, high.x, high.y)
        }
        switch shape.geometry {
        case .ellipse(let cx, let cy, let rx, let ry):
            kind = Self.ellipse
            a = SIMD4(Float(cx), Float(cy), Float(max(rx, 1e-3)), Float(max(ry, 1e-3)))
        case .box(let x, let y, let w, let h):
            a = SIMD4(Float(x), Float(y), Float(max(w, 0)), Float(max(h, 0)))
        case .taper(let cx, let top, let bottom, let topWidth, let bottomWidth):
            corners([
                SIMD2(Float(cx - topWidth / 2), Float(top)), SIMD2(Float(cx + topWidth / 2), Float(top)),
                SIMD2(Float(cx + bottomWidth / 2), Float(bottom)), SIMD2(Float(cx - bottomWidth / 2), Float(bottom)),
            ])
        case .poly(let list):
            corners(list.filter { $0.count == 2 }.map { SIMD2(Float($0[0]), Float($0[1])) })
        case .line(let x0, let y0, let x1, let y1, let width):
            kind = Self.line
            a = SIMD4(Float(x0), Float(y0), Float(x1), Float(y1))
            b = SIMD4(Float(max(width, 0) / 2), 0, 0, 0)
        }

        guard let tone = shape.screen, kind != Self.line, tone.pitch >= 1, tone.pitch.isFinite else { return }
        flags |= Self.screened
        let angle = tone.angle * .pi / 180
        screen = SIMD4(Float(tone.pitch), Float(cos(angle)), Float(sin(angle)), Float(tone.level))
        // The level along the ramp, as one dot product a pixel: 0 at (x0, y0), 1 at (x1, y1).
        if let r = tone.ramp {
            let dx = r.x1 - r.x0, dy = r.y1 - r.y0
            let length2 = dx * dx + dy * dy
            if length2 > 0, length2.isFinite {
                flags |= Self.ramped
                let gx = dx / length2, gy = dy / length2
                ramp = SIMD4(Float(gx), Float(gy), Float(-(gx * r.x0 + gy * r.y0)), Float(r.to))
            }
        }
    }
}

/// Matches `PlateDraw` in Plate.metal.
struct PlateDraw {
    var origin: SIMD2<Float>
    var layerSize: SIMD2<Float>
    /// The box's width when its shapes are drawn turned left for right about its middle; 0 as drawn.
    var mirrorWidth: Float = 0
    /// The window x, in the layer's pixels, where a fading item's ink is nought and where it is whole; equal when
    /// nothing fades (`ItemFade.ramp`).
    var fadeGone: Float = 0
    var fadeSolid: Float = 0
    var unused: Float = 0
}

/// Every palette blended at one sun elevation, in whole 8-bit steps, in the order of `DocScene.paletteNames`.
struct BlendedPalettes {
    var elevation: Double
    /// Three bytes a colour, index 1 first, for the revision.
    var bytes: [[UInt8]]
    /// 32 colours for the shader, index 0 unused, opaque.
    var colors: [[SIMD4<Float>]]
}

/// Where an item is drawn (`DocScene.itemBoxes`): its box in scene pixels, the seconds since its showing began, and
/// for a thing aloft its entry.
typealias ItemBox = (x: Int, y: Int, width: Int, height: Int, age: Double, aloft: Aloft?)

/// One plate or one flipbook frame to draw, with its box's top left in the layer's pixels.
struct ItemDraw: Hashable {
    var item: String
    /// Which of a counted item's copies; 0 otherwise.
    var copy: Int
    /// The plate's name, or the flipbook's.
    var source: String
    var isPlate: Bool
    /// The source's palette in `DocScene.paletteNames`, or −1 when it names none there.
    var palette: Int
    /// The flipbook's frame; 0 for a plate.
    var frame: Int
    var x: Int
    var y: Int
    /// Drawn turned left for right about its box's middle: variants at one of their `mirror` places.
    var mirrored = false
    /// The item's fade toward the text's edge, which the draw's frame turns into a ramp; nil for an opaque item.
    var fade: ItemFade? = nil
    /// The alarm's light it is drawn in (`LayerItem.alarmLight`); nil for its own palette.
    var light: ItemLight? = nil
}

/// A palette an item is drawn in for the alarm's light: each colour `from`'s mixed toward `to`'s by `mix`, its red,
/// green and blue times `gain`, both palettes by their index in `DocScene.paletteNames`. `mix` is in sixteenths and
/// `gain` in sixty-fourths, so the layer's revision, which holds them, moves no oftener than its pixels.
struct ItemLight: Hashable {
    var from: Int
    var to: Int
    var mix: Float
    var gain: Float
}

/// The man as he is drawn: his left edge and top row in scene pixels, his pose and its frame, and the face on his
/// screen and its frame.
struct ManDraw: Hashable {
    var x: Int
    var top: Int
    var pose: ManPose
    var frame: Int
    var facingRight: Bool
    var face = ManFace.rest
    var faceFrame = 0
    /// The moment that plays over his pose, whose frame he is drawn with.
    var moment: MomentFrame?
    /// Where his eyes look, as the director asks.
    var gaze = ManGaze.straight
    /// The way he is on, from his placement; nil off a way.
    var way: WayState?
    /// The theme's thing in his hands, as the director lays it there (`DirectorOutput.carried`); nil with none.
    var carried: CarriedDraw?
}

/// The klump as it is drawn: its box's left edge and top row in scene pixels, its pose and its frame. Sunk in his
/// cap its top row is that much lower, so every tick of a glide is another draw.
struct KlumpDraw: Hashable {
    var x: Int
    var top: Int
    var pose: KlumpPose
    var frame: Int
    var facingRight: Bool
    /// The way the man is on, as the klump has it (`KlumpPlacement.way`); nil off a way.
    var way: WayState?
    /// The scene row under which nothing of it is drawn (`KlumpPlacement.cut`); nil away from his cap.
    var cut: Int?
}

/// A small klump as it is drawn: its box's left edge and top row in scene pixels, and its frame.
struct SmallDraw: Hashable {
    var x: Int
    var top: Int
    var frame: Int
    var facingRight: Bool
}

/// What the garden's sprite shows, and so when it is composed again: the commits that show, the day that lays
/// them out, the ground's length and rise, the commits in their sprout with the frame each is in, none when all
/// stand grown, and the frame of the sparks, nil without them.
struct GardenKey: Equatable {
    var commits: Int
    var day: String
    var length: Int
    var rise: Int
    var sprouting: [GardenShow.Sprout]
    var spark: Int?
}

/// What `DocScene.prepare` makes, once: the pipeline and every plate's and flipbook frame's shapes in two buffers.
struct ThemeGPU {
    let plate: MTLRenderPipelineState
    let shapes: MTLBuffer
    let points: MTLBuffer
    /// Each plate's shapes in `shapes`.
    let plateShapes: [String: Range<Int>]
    /// Each flipbook frame's shapes in `shapes`.
    let frameShapes: [String: [Range<Int>]]

    init(doc: SceneDoc, renderer: SceneRenderer) throws {
        plate = try renderer.pipeline(vertex: "scene_plate_vertex", fragment: "scene_plate_fragment", blended: true)

        var list: [PlateShape] = []
        var points: [SIMD2<Float>] = []
        func add(_ shapes: [Shape]) -> Range<Int> {
            let start = list.count
            for shape in shapes { list.append(PlateShape(shape, points: &points)) }
            return start..<list.count
        }
        var plates: [String: Range<Int>] = [:]
        for name in doc.plates.keys.sorted() { plates[name] = add(doc.plates[name]!.shapes) }
        var frames: [String: [Range<Int>]] = [:]
        for name in doc.sprites.keys.sorted() { frames[name] = doc.sprites[name]!.frames.map(add) }
        plateShapes = plates
        frameShapes = frames
        shapes = try Self.buffer(list, device: renderer.device, label: "theme shapes")
        self.points = try Self.buffer(points, device: renderer.device, label: "theme polygon points")
    }

    /// A shared buffer of the values, at least one element long, since Metal makes no empty buffer.
    private static func buffer<T>(_ values: [T], device: MTLDevice, label: String) throws -> MTLBuffer {
        let length = max(values.count, 1) * MemoryLayout<T>.stride
        let made = values.isEmpty
            ? device.makeBuffer(length: length, options: .storageModeShared)
            // Bounded by `Caps.shapes` over all plates and frames, and `Caps.polygonPoints` a polygon; the length is
            // the same array's count times its stride.
            : values.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: length, options: .storageModeShared) }
        guard let made else { throw SceneRendererError.noBuffer(label) }
        made.label = label
        return made
    }
}

extension DocScene {
    // MARK: Palettes

    /// A palette's stops as numbers, by elevation; a colour that is not "#rrggbb" reads as black.
    static func parse(_ palette: Palette) -> [(elevation: Double, colors: [SIMD3<Double>])] {
        palette.stops.sorted { $0.elevation < $1.elevation }.map { stop in
            (stop.elevation, stop.colors.prefix(31).map(Self.rgb))
        }
    }

    private static func rgb(_ text: String) -> SIMD3<Double> {
        let bytes = Array(text.utf8)
        guard bytes.count == 7, bytes[0] == UInt8(ascii: "#"), let value = UInt32(String(text.dropFirst()), radix: 16) else {
            return .zero
        }
        return SIMD3(Double((value >> 16) & 0xFF), Double((value >> 8) & 0xFF), Double(value & 0xFF))
    }

    /// Every palette at the elevation: linear between its stops, held beyond the first and the last,
    /// rounded to whole 8-bit steps, so a palette changes only when a colour moves a step. A palette whose
    /// bytes did not change keeps the shader's colours of `previous`.
    static func blendPalettes(
        _ paletteStops: [[(elevation: Double, colors: [SIMD3<Double>])]], at elevation: Double,
        previous: BlendedPalettes?
    ) -> BlendedPalettes {
        if let previous, previous.elevation == elevation { return previous }
        var bytes: [[UInt8]] = []
        var colors: [[SIMD4<Float>]] = []
        bytes.reserveCapacity(paletteStops.count)
        colors.reserveCapacity(paletteStops.count)
        for (index, stops) in paletteStops.enumerated() {
            guard let first = stops.first, let last = stops.last else {
                bytes.append([])
                colors.append(blankPalette)
                continue
            }
            let count = stops.map(\.colors.count).min() ?? 0
            var blended: [SIMD3<Double>]
            if !(elevation > first.elevation) || stops.count == 1 {
                blended = Array(first.colors.prefix(count))
            } else if elevation >= last.elevation {
                blended = Array(last.colors.prefix(count))
            } else {
                let j = stops.firstIndex { $0.elevation > elevation }!
                let a = stops[j - 1], b = stops[j]
                let f = (elevation - a.elevation) / (b.elevation - a.elevation)
                blended = (0..<count).map { a.colors[$0] + (b.colors[$0] - a.colors[$0]) * f }
            }
            let rounded = blended.map { simd_clamp($0.rounded(.toNearestOrAwayFromZero), .zero, SIMD3(repeating: 255)) }
            let made = rounded.flatMap { [UInt8($0.x), UInt8($0.y), UInt8($0.z)] }
            bytes.append(made)
            if let previous, index < previous.bytes.count, previous.bytes[index] == made {
                colors.append(previous.colors[index])
                continue
            }
            var gpu = blankPalette
            for (i, c) in rounded.enumerated() { gpu[i + 1] = SIMD4(Float(c.x / 255), Float(c.y / 255), Float(c.z / 255), 1) }
            colors.append(gpu)
        }
        return BlendedPalettes(elevation: elevation, bytes: bytes, colors: colors)
    }

    /// 32 transparent colours, for a palette that is missing.
    static let blankPalette = [SIMD4<Float>](repeating: .zero, count: 32)

    /// The palette's index in `paletteNames`, or −1.
    func paletteIndex(of name: String?) -> Int {
        name.flatMap { paletteIndex[$0] } ?? -1
    }

    // MARK: Where things stand

    /// An anchor's top left in the layer's pixels, its numbers held to the reader's coordinate cap.
    public static func spot(_ anchor: Anchor, width: Int, horizonRow: Int) -> (x: Int, y: Int) {
        anchor.spot(width: width, horizonRow: horizonRow)
    }

    /// The ground the theme's garden grows on, in the layer's pixels: its left end, how far it is to the right
    /// end, and how many rows the right end stands above the left. Nil for a theme that names no garden, and for
    /// one a doc built in code gave no length or more than `Spots.gardenLength`, which the reader refuses.
    public func gardenLine(width: Int, horizonRow: Int) -> (x: Int, row: Int, length: Int, rise: Int)? {
        guard let garden = doc.spots?.garden, garden.count == 2, let a = doc.places[garden[0]], let b = doc.places[garden[1]]
        else { return nil }
        let left = Self.spot(a, width: width, horizonRow: horizonRow), right = Self.spot(b, width: width, horizonRow: horizonRow)
        let length = right.x - left.x
        guard length > 0, length <= Spots.gardenLength else { return nil }
        return (left.x, left.y, length, left.y - right.y)
    }

    /// Where a track puts its item at `clock` (`Track.spot`; the keys are sorted by t once, `DocScene.tracks`).
    public static func trackSpot(
        _ track: Track, at clock: Double, _ place: (String) -> (x: Int, y: Int)?
    ) -> (x: Int, y: Int)? {
        track.spot(at: clock, place)
    }

    /// A count's copies along the line between its places, at the places a full count would have, so copies
    /// come and go without the others moving: "contextTenths" shows the window's tenths (up to 10),
    /// "stormAmount" round(amount × max).
    static func countSpots(
        _ count: CountBinding, world: WorldSnapshot, signals: SceneSignals, _ place: (String) -> (x: Int, y: Int)?
    ) -> [(x: Int, y: Int)] {
        let full: Int, shown: Int
        switch count.signal {
        case "stormAmount":
            full = min(max(count.max ?? 1, 1), CountBinding.stormMax.upperBound)
            let amount = world.stormAmount.isFinite ? min(max(world.stormAmount, 0), 1) : 0
            shown = Int((amount * Double(full)).rounded())
        case "contextTenths":
            full = 10
            shown = min(max(signals.contextTenths ?? 0, 0), 10)
        default:
            return []
        }
        guard shown > 0, let a = place(count.from), let b = place(count.to) else { return [] }
        return (0..<shown).map { k in
            let f = full > 1 ? Double(k) / Double(full - 1) : 0
            return (Int((Double(a.x) + Double(b.x - a.x) * f).rounded()), Int((Double(a.y) + Double(b.y - a.y) * f).rounded()))
        }
    }

    /// A door's drawing: how far the man's door stands open, frame 0 shut and the last wide open; shut while no door
    /// or another door swings.
    static func doorFrame(_ book: Flipbook, door: String, swing: DoorSwing?) -> Int {
        let count = book.frameCount
        guard count > 1, let swing, swing.place == door, swing.open.isFinite else { return book.drawing(at: 0) }
        return book.drawing(at: min(max(Int((swing.open * Double(count - 1)).rounded()), 0), count - 1))
    }

    /// The drawing a flipbook shows at an age: its frame looping on the scene's clock, or held on its last frame for
    /// an event or a slot, and that frame's drawing (`Flipbook.play`), so a drawing held over several frames keeps
    /// the layer's revision.
    static func frameIndex(_ book: Flipbook, age: Double, held: Bool) -> Int {
        let count = book.frameCount
        let raw = age * book.fps + 1e-6
        guard count > 0, raw.isFinite, raw > 0 else { return book.drawing(at: 0) }
        let n = Int(min(raw, 1e15).rounded(.down))
        // Held on the last frame when the caller says so (a scheduled item, a variant) or the book does (`hold`).
        return book.drawing(at: held || book.hold ? min(n, count - 1) : n % count)
    }

    /// A variant mix's weights and `none` at the wind: linear between its stops, held beyond the ends. The stops
    /// are sorted by wind (`DocScene.items` sorts them once).
    static func weights(_ mix: VariantMix, wind: Double) -> (weights: [Double], none: Double) {
        let stops = mix.stops
        let n = mix.sprites.count
        func at(_ stop: MixStop) -> [Double] {
            (0..<n).map { i in i < stop.weights.count && stop.weights[i].isFinite ? max(stop.weights[i], 0) : 0 }
        }
        func none(_ stop: MixStop) -> Double { stop.none.isFinite ? max(stop.none, 0) : 0 }
        guard let first = stops.first, let last = stops.last else { return (Array(repeating: 0, count: n), 0) }
        if !(wind > first.wind) || stops.count == 1 { return (at(first), none(first)) }
        if wind >= last.wind { return (at(last), none(last)) }
        let j = stops.firstIndex { $0.wind > wind }!
        let a = stops[j - 1], b = stops[j]
        let f = (wind - a.wind) / (b.wind - a.wind)
        let wa = at(a), wb = at(b)
        return ((0..<n).map { wa[$0] + (wb[$0] - wa[$0]) * f }, none(a) + (none(b) - none(a)) * f)
    }

    /// A slot's pick, as Task 7 defines it: n = (salt × 100 003 + slot) × 128 + 2 × copy; the flipbook (or
    /// none) by `SlotHash.rand(n)` against the weights, the place by `SlotHash.rand(n + 1)`.
    static func pick(_ mix: VariantMix, slot: Int64, copy: Int, wind: Double) -> (sprite: String?, place: String?) {
        let n = (Int64(mix.salt) &* 100_003 &+ slot) &* 128 &+ 2 &* Int64(copy)
        let (weights, none) = Self.weights(mix, wind: wind)
        let total = weights.reduce(0, +) + none
        var sprite: String?
        if total > 0, total.isFinite {
            var r = SlotHash.rand(n) * total
            for (i, weight) in weights.enumerated() {
                if r < weight {
                    sprite = mix.sprites[i]
                    break
                }
                r -= weight
            }
        }
        var place: String?
        if let places = mix.places, !places.isEmpty {
            place = places[min(Int(SlotHash.rand(n &+ 1) * Double(places.count)), places.count - 1)]
        }
        return (sprite, place)
    }

    /// What a plates or sprites layer shows this frame, item by item in the layer's order. An item is shown
    /// unless it is hidden (and no script shows it), a script hides it, its condition fails or its schedule
    /// has no event up. A scheduled item's frames and track run from its event's age; a hidden item a script
    /// shows runs them from the start of the step that shows it, looping; others from the scene's clock.
    func itemDraws(layer: Int, frame: SceneFrame, world: WorldSnapshot, output: DirectorOutput) -> [ItemDraw] {
        let horizonRow = Self.horizonRow(height: frame.height, horizon: doc.horizon)
        let t = frame.time.isFinite ? frame.time : 0
        let place = { (name: String) in self.doc.places[name].map { Self.spot($0, width: frame.width, horizonRow: horizonRow) } }
        var draws: [ItemDraw] = []
        // How far urgent has come in and its pulse, asked once and only of a layer that draws an urgent light.
        var glow: (urgent: Double, pulse: Double)?
        func light(of item: LayerItem, palette: Int, in shown: AlarmLight?) -> ItemLight? {
            guard let palettes = item.alarmLight, let shown else { return nil }
            switch shown {
            case .off, .asking:
                return nil
            case .done:
                return ItemLight(from: palette, to: paletteIndex(of: palettes.done), mix: 1, gain: 1)
            case .urgent:
                // While the alarm is urgent it comes in and pulses as the lantern does; a thing aloft that kept an
                // urgent light after the answer holds it whole, and so does a still frame, which says urgent at once.
                guard output.light == .urgent, !frame.still else {
                    return ItemLight(from: palette, to: paletteIndex(of: palettes.urgent), mix: 1, gain: 1)
                }
                if glow == nil { glow = alarmGlow(output, frame: frame, date: world.date, depth: Self.thingPulseDepth) }
                let (urgent, pulse) = glow!
                return ItemLight(
                    from: palette, to: paletteIndex(of: palettes.urgent), mix: Float((urgent * 16).rounded() / 16),
                    gain: Float((pulse * 64).rounded() / 64))
            }
        }
        for item in items[layer] {
            if item.hidden && !output.shown.contains(item.id) { continue }
            if output.hiddenItems.contains(item.id) { continue }
            // Only a thing on a course or in the alarm's light is looked up in what is aloft and lit: no other item
            // pays for them.
            let alarmed = item.runsItsCourse || item.alarmLight != nil
            if alarmed, let up = output.aloft[item.id], !up.isEmpty {
                // Each let-go on its own clock and its own track, oldest first, keeping its copy while it lives; its
                // condition was read as it was let go.
                for entry in up {
                    let age = t - entry.since
                    let name = item.tracks.flatMap { $0.isEmpty ? nil : $0[((entry.number % $0.count) + $0.count) % $0.count] }
                        ?? item.track
                    let spot: (x: Int, y: Int)?
                    if let name {
                        spot = tracks[name].flatMap { Self.trackSpot($0, at: age, place) }
                    } else if let at = item.at {
                        spot = place(at)
                    } else if let anchor = item.anchor {
                        spot = Self.spot(anchor, width: frame.width, horizonRow: horizonRow)
                    } else {
                        spot = nil
                    }
                    guard let spot, let sprite = item.sprite, let book = doc.sprites[sprite] else { continue }
                    let palette = paletteIndex(of: book.palette)
                    let cap = SceneDocReader.Caps.aloft
                    draws.append(
                        ItemDraw(
                            item: item.id, copy: ((entry.number % cap) + cap) % cap, source: sprite, isPlate: false,
                            palette: palette, frame: Self.frameIndex(book, age: age, held: false), x: spot.x, y: spot.y,
                            fade: item.fade, light: light(of: item, palette: palette, in: entry.light)))
                }
                continue
            }
            // A thing on its course had its condition read as its step showed it, and goes its way to its end.
            if let when = item.when, !output.onCourse.contains(item.id),
                !output.holds(when, world: world, signals: frame.signals)
            {
                continue
            }
            var clock = t
            var scheduled = false
            // A hidden item a script shows plays from its first frame at the start of the step that shows it.
            if item.hidden, let since = output.shownSince[item.id], since.isFinite { clock = t - since }
            if let schedule = item.schedule {
                guard let event = world.events.first(where: { $0.kind == schedule }) else { continue }
                clock = event.age
                scheduled = true
            }

            // Where it stands: one spot, a count's copies, or nil for the spot its variants pick.
            var spots: [(x: Int, y: Int)?]
            if let count = item.count {
                spots = Self.countSpots(count, world: world, signals: frame.signals, place)
                // A script shows it at a step not yet begun: its newest copy waits for that step.
                if output.withheld.contains(item.id), !spots.isEmpty { spots.removeLast() }
            } else if let name = item.track ?? item.tracks?.first {
                spots = [tracks[name].flatMap { Self.trackSpot($0, at: clock, place) }]
            } else if let at = item.at {
                spots = [place(at)]
            } else if let anchor = item.anchor, item.followsMan {
                // Following the man: offset from his live spot, this frame; not while he is out of sight.
                guard !output.man.hidden else { continue }
                spots = [(output.man.x + anchor.x, output.man.feetRow - anchor.y)]
            } else if let anchor = item.anchor, item.byMan {
                // By the man: offset from where he was as the step that shows it began.
                guard let man = output.shownAt[item.id] else { continue }
                spots = [(man.x + anchor.x, man.feetRow - anchor.y)]
            } else if let anchor = item.anchor {
                spots = [Self.spot(anchor, width: frame.width, horizonRow: horizonRow)]
            } else {
                spots = [nil]
            }

            for (copy, spot) in spots.enumerated() {
                if let plate = item.plate {
                    guard let spot, let found = doc.plates[plate] else { continue }
                    draws.append(
                        ItemDraw(
                            item: item.id, copy: copy, source: plate, isPlate: true, palette: paletteIndex(of: found.palette),
                            frame: 0, x: spot.x, y: spot.y))
                } else if let name = item.sprite {
                    guard let spot, let book = doc.sprites[name] else { continue }
                    let index =
                        item.door.map { Self.doorFrame(book, door: $0, swing: output.man.door) }
                        ?? Self.frameIndex(book, age: clock, held: scheduled)
                    let palette = paletteIndex(of: book.palette)
                    draws.append(
                        ItemDraw(
                            item: item.id, copy: copy, source: name, isPlate: false, palette: palette,
                            frame: index, x: spot.x, y: spot.y, fade: item.fade,
                            light: item.alarmLight == nil ? nil : light(of: item, palette: palette, in: output.itemLights[item.id])))
                } else if let mix = item.variants, mix.slotSeconds > 0, mix.slotSeconds.isFinite {
                    // Each slot plays its pick from frame 0 at the slot's start, held on its last frame.
                    let slot = (clock / mix.slotSeconds + 1e-9).rounded(.down)
                    guard abs(slot) < 1e15 else { continue }
                    let choice = Self.pick(mix, slot: Int64(slot), copy: copy, wind: world.wind)
                    guard let name = choice.sprite, let book = doc.sprites[name],
                        let at = spot ?? choice.place.flatMap(place)
                    else { continue }
                    let index = Self.frameIndex(book, age: clock - slot * mix.slotSeconds, held: true)
                    let mirrored = spot == nil && choice.place.map { mix.mirror?.contains($0) ?? false } ?? false
                    draws.append(
                        ItemDraw(
                            item: item.id, copy: copy, source: name, isPlate: false, palette: paletteIndex(of: book.palette),
                            frame: index, x: at.x, y: at.y, mirrored: mirrored, fade: item.fade))
                }
            }
        }
        return draws
    }

    /// Where a theme layer's item is drawn this frame, a box for each of its draws in the layer's order, from its layer's
    /// plan on the base grid (a lights layer that asks may be coarse; the items never are): its top left and size in
    /// scene pixels, the seconds since the showing it belongs to began, and for a thing aloft its entry in
    /// `DirectorOutput.aloft`. An item the director has not shown, or no layer holds, has none. A showing with no
    /// start of its own (an item no script shows) is as old as the scene's clock.
    func itemBoxes(_ id: String, frame: SceneFrame) -> [ItemBox] {
        guard let layer = items.firstIndex(where: { $0.contains { $0.id == id } }),
            let item = items[layer].first(where: { $0.id == id })
        else { return [] }
        let base = baseFrame(frame)
        let draws = self.draws(layer: layer, frame: base).filter { $0.item == id }
        guard !draws.isEmpty else { return [] }
        let output = engineDirectorOutput(for: frame)
        let t = frame.time.isFinite ? frame.time : 0
        let up = item.runsItsCourse || item.alarmLight != nil ? output.aloft[id] ?? [] : []
        let cap = SceneDocReader.Caps.aloft
        return draws.compactMap { draw in
            let size = draw.isPlate
                ? doc.plates[draw.source].map { ($0.width, $0.height) } : doc.sprites[draw.source].map { ($0.width, $0.height) }
            guard let size else { return nil }
            // A thing aloft is drawn as the copy its number gives (`itemDraws`), so the copy finds its entry.
            let entry = up.first { (($0.number % cap) + cap) % cap == draw.copy }
            let since = entry?.since ?? output.shownSince[id]
            let age = since.map { t - $0 } ?? t
            return (draw.x, draw.y, size.0, size.1, age, entry)
        }
    }

    /// Where the things in the alarm's light (`LayerItem.alarmLight`) are drawn this frame, a box for each draw in
    /// scene pixels: for `cozydev-theme check`, whose A2 sums an alarm's script's urgent light over them alone.
    public func alarmLightBoxes(frame: SceneFrame) -> [(x: Int, y: Int, width: Int, height: Int)] {
        items.joined().filter { $0.alarmLight != nil }.flatMap { item in
            itemBoxes(item.id, frame: frame).map { (x: $0.x, y: $0.y, width: $0.width, height: $0.height) }
        }
    }

    /// The plates a plates layer shows this frame, each with its box's top left and its size in the layer's pixels,
    /// in the layer's order: for `cozydev-theme check`, which compares each with the sky behind it.
    public func shownPlates(layer: Int, frame: SceneFrame) -> [(plate: String, x: Int, y: Int, width: Int, height: Int)] {
        draws(layer: layer, frame: frame).compactMap { draw in
            guard draw.isPlate, let plate = doc.plates[draw.source] else { return nil }
            return (draw.source, draw.x, draw.y, plate.width, plate.height)
        }
    }

    /// The man where the director put him, his box `ManSprites.pointSize` with his feet on the director's row, lifted
    /// over it by the points a script's lift has him up, and the face his screen shows `t` seconds into the face's
    /// clock, with the theme's thing in his hands; nil while he is inside.
    func manDraw(_ man: ManPlacement, face: ManFace, at t: TimeInterval, carried: CarriedDraw? = nil) -> ManDraw? {
        let count = ManSprites.frames(man.pose).count
        guard !man.hidden, count > 0 else { return nil }
        // A face that changes, the command's blinking cursor, steps through its frames at its rate.
        return ManDraw(
            x: man.x, top: man.feetRow - Self.manBox.height - max(man.lift, 0), pose: man.pose, frame: ((man.frame % count) + count) % count,
            facingRight: man.facingRight, face: face, faceFrame: ManSprites.faceFrame(face, at: t), moment: man.moment,
            gaze: man.gaze, way: man.way, carried: carried)
    }

    /// His box in scene pixels: his points, a point a scene pixel. The overlays draw his sheets a point at a time
    /// into it, so his places and steps (`SceneGrid.manScale`) must be a scene pixel too.
    static let manBox: (width: Int, height: Int) = {
        assert(SceneGrid.manScale == 1 && SceneGrid.pointsPerPixel == 1, "the man's box is drawn a point a scene pixel")
        return (ManSprites.pointSize.width, ManSprites.pointSize.height)
    }()

    /// The klump where the director put it, its box `ManSprites.klumpPointSize` with `klumpFeet` on the director's
    /// row and lowered by its depth in his cap; nil while it is wholly under his cap.
    func klumpDraw(_ klump: KlumpPlacement) -> KlumpDraw? {
        let count = ManSprites.klumpFrames(klump.pose).count
        guard !klump.hidden, count > 0 else { return nil }
        return KlumpDraw(
            x: klump.x, top: klump.feetRow - Self.klumpBox.feet + klump.depth, pose: klump.pose,
            frame: ((klump.frame % count) + count) % count, facingRight: klump.facingRight, way: klump.way,
            cut: klump.cut)
    }

    /// The klump's box in scene pixels, a point each, and the row of its feet in it.
    static let klumpBox: (width: Int, height: Int, feet: Int) = {
        assert(ManSprites.klumpFeet.y == ManSprites.klumpFeet.y.rounded(), "the klump's feet are on a whole row")
        return (ManSprites.klumpPointSize.width, ManSprites.klumpPointSize.height, Int(ManSprites.klumpFeet.y))
    }()

    /// A small klump where the director put it, its box `ThingSprites.smallKlumpSize` standing on the director's row.
    func smallDraw(_ small: SmallKlump) -> SmallDraw {
        SmallDraw(
            x: small.x, top: small.feetRow - ThingSprites.smallKlumpSize.height, frame: small.frame,
            facingRight: small.facingRight)
    }

    /// The room a small klump's overlay leaves around its box: the klump's, laid out ahead of it when it leaves
    /// the box, since it travels one way. A trip of 200 pt places its overlay three times.
    static let smallPadding = FigurePadding(x: FigurePadding.klump.x, y: FigurePadding.klump.y, leads: true)

    /// What the figure overlays draw for the frame of the man's layer: the day's garden as the director's
    /// direction shows it, none without a garden or anything in it (`gardenDraw`), then the thing he set down,
    /// while it stands on the ground (`downDraw`), then the man where the director put him, none while he is
    /// inside (a thing he led and let go comes after him, in front of him as it was in his hand), then his klump, none while it is under his cap, then each small klump on
    /// its way, none while they are all away or all home, each over the ones before it. While the direction says
    /// `gardenInFront`, the garden comes after him and before his klump, so its mushrooms stand before his feet.
    /// A small klump is a frame of its sheet as it is, squashed or stretched,
    /// in the klump's colours: nothing is composed for it. He is his pose's frame from his sheet, or
    /// the frame of a moment that plays over it, with his face drawn over it at the frame's own anchor moved by his
    /// gaze as far as it has room (`ManGaze.shown`), in the colours the world's sun gives, and the night's stars
    /// on his cap twinkle once a second while the scene moves. In everyday motion the sky's events show in his cap
    /// and the rain splashes off it (`capEffects`), in the five inks after his colours, and the sprite is then
    /// drawn from where the drops over it start. A thing of the theme's in his hands (`DirectorOutput.carried`) is
    /// laid into that sprite at his frame's hand point, over him but for his hand on it (behind him in his arms' turn),
    /// in its plate's colours of the hour after his own (`CarriedSprites`). The klump is its pose's frame from its
    /// sheet in its own colours, its glow the sheet's partly transparent index, and its overlay leaves it room to
    /// hop (`FigurePadding.klump`).
    public func figureDraws(frame: SceneFrame) -> [FigureDraw] {
        figureDraws(frame: frame, show: nil, inFront: nil)
    }

    /// `figureDraws(frame:)` with each draw's name: "garden", "down", "man", "klump" or "small", in the order they are
    /// drawn.
    public func labelledFigureDraws(frame: SceneFrame) -> [(label: String, draw: FigureDraw)] {
        labelledFigureDraws(frame: frame, show: nil, inFront: nil)
    }

    /// `figureDraws(frame:)` with the garden's show or its place in the order given in place of the direction's,
    /// for the tests; nil is the direction's.
    func figureDraws(frame: SceneFrame, show: GardenShow?, inFront: Bool?) -> [FigureDraw] {
        labelledFigureDraws(frame: frame, show: show, inFront: inFront).map(\.draw)
    }

    private func labelledFigureDraws(
        frame: SceneFrame, show: GardenShow?, inFront: Bool?
    ) -> [(label: String, draw: FigureDraw)] {
        guard let layer = doc.layers.firstIndex(where: { $0.kind == .man }),
            case .man(let man, let klump, let smalls, let down) = plan(layer: layer, frame: frame)
        else { return [] }
        let moment = moment(for: frame)
        let sun = moment.world.sun
        // The direction the plan was made from: the director was asked for this frame when it was planned.
        let output = direction(for: frame, moment: moment)
        let garden = gardenDraw(frame: frame, moment: moment, show: show ?? output?.garden ?? GardenShow(up: 0))
        let gardenInFront = inFront ?? output?.gardenInFront ?? false
        var draws: [(label: String, draw: FigureDraw)] = []
        if let garden, !gardenInFront { draws.append(("garden", garden)) }
        // A thing he led stands in front of him, as it was over him in his hand; one in his arms behind him.
        let downFigure = down.flatMap { downDraw($0, moment: moment) }
        let ledDown = down.flatMap { doc.carried[$0.id]?.held } == .led
        if let downFigure, !ledDown { draws.append(("down", downFigure)) }
        if let draw = man, let figure = manFigureDraw(draw, frame: frame, moment: moment) {
            draws.append(("man", figure))
        }
        if let downFigure, ledDown { draws.append(("down", downFigure)) }
        if let garden, gardenInFront { draws.append(("garden", garden)) }
        if let draw = klump, let figure = klumpFigureDraw(draw, moment: moment) { draws.append(("klump", figure)) }
        let frames = ThingSprites.smallKlump
        if !smalls.isEmpty, !frames.isEmpty {
            let palette = ManPalette.klump(elevation: sun.elevation)
            for draw in smalls {
                let sprite = frames[((draw.frame % frames.count) + frames.count) % frames.count].sprite
                draws.append(
                    (
                        "small",
                        FigureDraw(
                            box: SceneBox(x: draw.x, y: draw.top, width: sprite.width, height: sprite.height),
                            sprite: sprite, paletteRGBA: palette, mirrored: !draw.facingRight, padding: Self.smallPadding)
                    ))
            }
        }
        return draws
    }

    /// The man's figure for his draw (`figureDraws`); nil when his pose has no frame to show. His sprite and what
    /// shows on his cap are laid out from his own box; on a way the draw's box is the way's extent, the same at
    /// every key, so his overlay is placed once for the whole way, and he is seen through the way's clip.
    func manFigureDraw(_ draw: ManDraw, frame: SceneFrame, moment: Moment) -> FigureDraw? {
        guard let shown = Self.shownFrame(pose: draw.pose, frame: draw.frame, moment: draw.moment) else { return nil }
        let sun = moment.world.sun
        let size = Self.manBox
        let box = SceneBox(x: draw.x, y: draw.top, width: size.width, height: size.height)
        let faced = Self.faced(shown, face: draw.face, faceFrame: draw.faceFrame, gaze: draw.gaze)
        var (sprite, origin) = capEffects(
            on: faced, of: shown, box: box, mirrored: !draw.facingRight, frame: frame, moment: moment)
        let second = frame.time.isFinite ? Int(min(max(frame.time, -1e12), 1e12).rounded(.down)) : 0
        var palette = ManPalette.twinkled(
            ManPalette.man(elevation: sun.elevation, azimuth: sun.azimuth), second: second,
            elevation: sun.elevation, moving: !frame.still)
        // The thing in his hands, in his own sprite: its grip on his frame's hand point, in its plate's colours of
        // the hour after his. On a way it is drawn only once any of his own box is in the way's clip: while he is
        // wholly behind a shut door, what reaches past his box into the doorway is not seen either [judge 2].
        let seen = draw.way.map { way in
            box.x < way.clip.x + way.clip.width && way.clip.x < box.x + box.width
                && box.y < way.clip.y + way.clip.height && way.clip.y < box.y + box.height
        } ?? true
        if seen, let carried = draw.carried, draw.pose == carried.held.pose, let thing = doc.carried[carried.id],
            thing.grip.count == 2, let raster = carriedSprites[carried.id]
        {
            let hands = carried.held == .arms ? ManHold.hand : ManLead.hand
            if hands.indices.contains(draw.frame) {
                let laid = CarriedSprites.compose(
                    raster, grip: (thing.grip[0], thing.grip[1]), at: hands[draw.frame], held: carried.held,
                    behind: carried.held == .arms && draw.frame == ManHold.turn,
                    farHand: carried.held == .arms ? shown.hands[.back] : nil,
                    onto: sprite, origin: origin, inksFrom: palette.count - 1)
                (sprite, origin) = laid
                palette += carriedColours(palette: paletteIndex(of: doc.plates[thing.plate]?.palette), moment.palettes)
            }
        }
        return FigureDraw(
            box: draw.way?.extent ?? box, sprite: sprite, paletteRGBA: palette, mirrored: !draw.facingRight,
            spriteRect: FigureDraw.spriteRect(
                box: box, origin: origin, width: sprite.width, height: sprite.height, mirrored: !draw.facingRight),
            clip: draw.way?.clip)
    }

    /// The thing he set down as it stands (`DirectorOutput.down`), a figure of its own behind him, or in front of him
    /// when he led it (`labelledFigureDraws`): its `down` plate,
    /// or its plate without one, in pixels as a thing in his hands is (`CarriedSprites.raster`), in that plate's
    /// colours of the hour, turned the way he faced as he held it, at `downBox`. It never moves, so its overlay has
    /// the garden's room, and its draw is the same from tick to tick while it stands: its overlay is drawn once,
    /// and again only when its colours step with the sun or a layer over it changes. Nil for a thing the theme
    /// does not carry.
    func downDraw(_ down: SetDown, moment: Moment) -> FigureDraw? {
        guard let thing = doc.carried[down.id], let sprite = downSprites[down.id], let box = downBox(down) else {
            return nil
        }
        let palette = doc.plates[thing.down ?? thing.plate]?.palette
        return FigureDraw(
            box: box, sprite: sprite, paletteRGBA: [0] + carriedColours(palette: paletteIndex(of: palette), moment.palettes),
            mirrored: !down.facingRight, padding: Self.gardenPadding)
    }

    /// Where the thing he set down stands, in scene pixels. Facing right its left edge is where its plate lay in his
    /// hands at his held pose's standing frame (`ManHold.stand`, `ManLead.stand`: his hand point less its grip), and
    /// its lowest row is the row over his feet's, his own lowest: it went straight down from his hands. Its `down`
    /// plate, of another size, keeps that left edge. Facing left the box is turned about his own, as the thing in
    /// his hands is. Nil for a thing the theme does not carry or without its grip.
    func downBox(_ down: SetDown) -> SceneBox? {
        guard let thing = doc.carried[down.id], thing.grip.count == 2, let sprite = downSprites[down.id] else {
            return nil
        }
        let hand = thing.held == .arms ? ManHold.hand[ManHold.stand] : ManLead.hand[ManLead.stand]
        let left = hand.x - thing.grip[0]
        let x = down.facingRight ? down.x + left : down.x + Self.manBox.width - left - sprite.width
        return SceneBox(x: x, y: down.feetRow - sprite.height, width: sprite.width, height: sprite.height)
    }

    /// A carried thing's palette at the moment's blend, as 0xRRGGBBAA from index 1: made again only when its bytes
    /// change (`carriedPalettes`); empty for a palette the theme does not have.
    func carriedColours(palette index: Int, _ palettes: BlendedPalettes) -> [UInt32] {
        guard palettes.bytes.indices.contains(index) else { return [] }
        let bytes = palettes.bytes[index]
        if let made = carriedPalettes[index], made.bytes == bytes { return made.rgba }
        let rgba = stride(from: 0, to: bytes.count - bytes.count % 3, by: 3).map { i in
            UInt32(bytes[i]) << 24 | UInt32(bytes[i + 1]) << 16 | UInt32(bytes[i + 2]) << 8 | 0xFF
        }
        carriedPalettes[index] = (bytes, rgba)
        return rgba
    }

    /// The klump's figure for its draw (`figureDraws`); nil when its pose has no frame. Its sprite is drawn over its
    /// own box; on a way the draw's box is the man's extent grown for it, the same at every key, and it is seen
    /// through his clip, as he is. On or in his cap it is seen only down to its cut, the lowest row it draws seated:
    /// what has sunk under that row is not drawn, and on a way it is seen through both.
    func klumpFigureDraw(_ draw: KlumpDraw, moment: Moment) -> FigureDraw? {
        let frames = ManSprites.klumpFrames(draw.pose)
        guard !frames.isEmpty else { return nil }
        let size = Self.klumpBox
        let box = SceneBox(x: draw.x, y: draw.top, width: size.width, height: size.height)
        return FigureDraw(
            box: draw.way?.extent ?? box, sprite: frames[draw.frame % frames.count].sprite,
            paletteRGBA: ManPalette.klump(elevation: moment.world.sun.elevation), mirrored: !draw.facingRight,
            padding: .klump, spriteRect: box, clip: Self.klumpClip(draw, box: box))
    }

    /// What the klump is seen through: the rows of its box down to its cut, the way's clip, or where the two meet
    /// (an empty box where they do not); nil with neither.
    static func klumpClip(_ draw: KlumpDraw, box: SceneBox) -> SceneBox? {
        guard let cut = draw.cut else { return draw.way?.clip }
        // Its box's top row seated, which is as high as it is ever drawn here.
        let top = cut - Klump.cutUnderFeet - klumpBox.feet
        let over = SceneBox(x: box.x, y: top, width: box.width, height: cut + 1 - top)
        guard let clip = draw.way?.clip else { return over }
        let x0 = max(over.x, clip.x), y0 = max(over.y, clip.y)
        let x1 = min(over.x + over.width, clip.x + clip.width), y1 = min(over.y + over.height, clip.y + clip.height)
        return SceneBox(x: x0, y: y0, width: max(x1 - x0, 0), height: max(y1 - y0, 0))
    }

    // MARK: His cap

    /// The seed of the drops on his cap: one for every window, so the same tick splashes the same in each.
    static let capSeed: UInt64 = 0x636F_7A79_6361_70
    /// How much of the weather's splash rate his cap has: all of it, picked on the board, and the half that was
    /// tried against it.
    static let capSplashShare = 1.0, capSplashShareHalf = 0.5
    /// A shooting star crosses his cap in its first 0.4 s.
    static let capStarSeconds = 0.4

    /// His frame with his face on it (`faced`), and on that what shows in and on his cap this tick
    /// (`CapEffects`), with where the sprite then starts in his box. Everyday motion only: in a still frame, the
    /// saver modes and with Reduce Motion it is `faced` at the frame's own origin.
    ///
    /// The rain splashes off his cap as it does off the theme's hard lands, as many times a point a tick, where at
    /// least half of it is left beside the text at his cap's middle; snow does not. A shooting star shows over
    /// its first `capStarSeconds`, the aurora when it is over 0.3, as a theme's `aurora` condition has it, and the
    /// comet for as long as it is up, moving across over the event's days.
    func capEffects(
        on faced: IndexedSprite, of shown: ManFrame, box: SceneBox, mirrored: Bool, frame: SceneFrame, moment: Moment
    ) -> (sprite: IndexedSprite, origin: (x: Int, y: Int)) {
        guard frame.everyday, !frame.still else { return (faced, shown.origin) }
        let world = moment.world
        var rain = 0.0
        if let look = rainLook(world, frame: frame), !look.snow,
            let middle = Self.capMiddle(shown, mirrored: mirrored),
            RainEdge.kept(atX: Double(box.x) + middle.x, textRight: frame.textRight) >= 0.5
        {
            rain = Self.splashRate * look.amount * Self.capSplashShare
        }
        var sky = CapSky.none
        if world.aurora > 0.3 { sky.aurora = world.aurora }
        for event in world.events {
            if event.kind == "shootingStar", event.age >= 0, event.age < Self.capStarSeconds {
                sky.star = event.age / Self.capStarSeconds
            } else if event.kind == "comet", world.comet != nil, event.length > 0 {
                sky.comet = min(max(event.age / event.length, 0), 1)
            }
        }
        return CapEffects.apply(
            to: faced, origin: shown.origin, rain: rain, sky: sky, tick: moment.tick, seed: Self.capSeed)
    }

    // MARK: The garden

    /// The room the garden's overlay leaves around its box: it never moves, so only enough that a placement is
    /// not flush with its pixels.
    static let gardenPadding = FigurePadding(x: 2, y: 2)
    /// How long each of a mushroom's sprouting frames shows.
    static let sproutFrameSeconds: TimeInterval = 0.25
    /// The most sprouting frames a mushroom has before it stands grown: two, half a second.
    static let sproutFrames = MushroomSize.allCases.map { ThingSprites.mushroom($0).count - 1 }.max() ?? 0
    /// The widest and the tallest of the mushrooms' frames.
    static let mushroomReach: (width: Int, height: Int) = {
        let sprites = MushroomSize.allCases.flatMap { ThingSprites.mushroom($0) }.map(\.sprite)
        return (sprites.map(\.width).max() ?? 0, sprites.map(\.height).max() ?? 0)
    }()

    /// The garden's box in the layer's pixels, the same whatever stands in it, so its overlay is placed once: the
    /// ground from end to end with the widest mushroom's reach past each end, from the lower end's row up to the
    /// tallest mushroom's top on the back row at the higher end, and over that the sparks' rows
    /// (`GardenSparks.reach`), as many of them as one overlay's side has room for. Nil when one overlay's sprite
    /// cannot hold the ground and its mushrooms (`ThingSprites.maxSide` a side, `FigureOverlay.maxSpriteBytes` in
    /// all): the reader holds a garden to `Spots.gardenLength` and `Spots.gardenRise`, which fit, so only a doc
    /// built in code can name one that does not, and it is not drawn.
    static func gardenBox(_ line: (x: Int, row: Int, length: Int, rise: Int)) -> SceneBox? {
        let reach = mushroomReach
        guard reach.width > 0, reach.height > 0, line.length > 0 else { return nil }
        let width = line.length + reach.width - 1, ground = abs(line.rise) + 1 + reach.height
        guard width <= ThingSprites.maxSide, ground <= ThingSprites.maxSide else { return nil }
        let height = ground + min(GardenSparks.reach, ThingSprites.maxSide - ground)
        guard width * height <= FigureOverlay.maxSpriteBytes else { return nil }
        let bottom = max(line.row, line.row - line.rise)
        return SceneBox(x: line.x - reach.width / 2, y: bottom - height, width: width, height: height)
    }

    /// The day's garden as one figure: the mushrooms of the commits the window shows (`show`, `GardenLayout`), on
    /// the ground between the garden's two places, in the garden's colours at the world's sun, and over them the
    /// sparks of his conjuring. Nil for a theme that names no garden, for a garden one overlay cannot hold
    /// (`gardenBox`), and with no commit showing and no spark, whatever the app has counted.
    ///
    /// Each commit that comes up plays its sprouting frames for `sproutFrameSeconds` each from its own moment on
    /// the scene's clock (`GardenShow.state`), several at once when the show has them so, and the sparks show
    /// frame by frame from `show.sparksSince` for `GardenSparks.frames` frames, in everyday motion only: a still
    /// frame, the saver modes and Reduce Motion show the garden as it will stand, everything the show brings up
    /// grown and no spark. The sprite is composed again only when what it shows changes (`GardenKey`), and the
    /// draw is the same from tick to tick until then, so a garden that stands there costs a tick a comparison
    /// and its overlay is not drawn again; its colours follow the sun in whole 8-bit steps.
    func gardenDraw(frame: SceneFrame, moment: Moment, show: GardenShow) -> FigureDraw? {
        let horizonRow = Self.horizonRow(height: frame.height, horizon: doc.horizon)
        guard let line = gardenLine(width: frame.width, horizonRow: horizonRow), let box = Self.gardenBox(line)
        else { return nil }
        // The show is held to the garden's size before anything is asked of it: what it says is up to none and a
        // full garden, and what rises to a full garden, so what sprouts is never more than a garden's mushrooms
        // however many a show says rise.
        var show = show
        show.up = min(max(show.up, 0), GardenState.full)
        if let to = show.rising?.to { show.rising?.to = min(to, GardenState.full) }
        var commits = max(show.up, show.rising?.to ?? show.up)
        var sprouting: [GardenShow.Sprout] = []
        var spark: Int?
        if frame.everyday, !frame.still {
            let state = show.state(at: frame.time, frameSeconds: Self.sproutFrameSeconds, frames: Self.sproutFrames)
            commits = state.commits
            sprouting = state.sprouting
            if let since = show.sparksSince {
                let passed = (frame.time - since) / GardenSparks.frameSeconds
                if passed >= 0, passed < Double(GardenSparks.frames) { spark = Int(passed) }
            }
        }
        commits = min(max(commits, 0), GardenState.full)
        sprouting.removeAll { $0.commit < 1 || $0.commit > commits }
        guard commits > 0 || spark != nil else { return nil }
        let key = GardenKey(
            commits: commits, day: gardenDay(at: moment.date), length: line.length, rise: line.rise,
            sprouting: sprouting, spark: spark)
        let sprite: IndexedSprite
        if let cached = gardenCache, cached.key == key {
            sprite = cached.sprite
        } else {
            sprite = Self.gardenSprite(key, width: box.width, height: box.height)
            gardenCache = (key, sprite)
            gardenComposes += 1
        }
        return FigureDraw(
            box: box, sprite: sprite,
            paletteRGBA: ManPalette.garden(elevation: moment.world.sun.elevation, sparks: spark != nil),
            mirrored: false, padding: Self.gardenPadding)
    }

    /// The commit that last planted or grew the mushroom planted `planted`:th, among the first `commits`: the
    /// one that planted it, or the one that grew it to medium or to large (`GardenLayout.newest`). Nil for a
    /// mushroom those commits did not plant.
    static func lastTouch(planted: Int, commits: Int) -> Int? {
        let shown = min(commits, GardenState.full)
        guard shown >= 1 else { return nil }
        return (1...shown).last { GardenLayout.newest(commits: $0) == planted }
    }

    /// The garden's sprite, the size of its box: each mushroom's frame with its foot's middle at its place along
    /// the ground, on the row the ground has there (straight from one end to the other), the back row a point
    /// higher and drawn first, its cap's pixels in its own colour of the four. A mushroom whose newest commit is
    /// in `key.sprouting` shows that sprout's frame, and one that grew shows its smaller self under the sprout of
    /// its new size, so it never looks smaller than it was; a frame the sprout does not have is the mushroom
    /// grown. Last, over the mushrooms, the sparks of `key.spark`'s frame (`GardenSparks.pixels`), a pixel each.
    static func gardenSprite(_ key: GardenKey, width: Int, height: Int) -> IndexedSprite {
        var pixels = [UInt8](repeating: 0, count: width * height)
        let reach = mushroomReach
        // The lower end's row is the box's bottom edge; the ground climbs from it or falls to it.
        let leftGround = height - max(-key.rise, 0)
        let mushrooms = GardenLayout.mushrooms(commits: key.commits, day: key.day, length: key.length)
        for mushroom in mushrooms.sorted(by: { $0.row != $1.row ? $0.row > $1.row : $0.x < $1.x }) {
            let climb = GardenLayout.climb(rise: key.rise, at: Double(mushroom.x), length: key.length)
            let ground = leftGround - climb - mushroom.row
            var shown: [ManFrame] = []
            let frames = ThingSprites.mushroom(mushroom.size)
            let touched = Self.lastTouch(planted: mushroom.planted, commits: key.commits)
            if let step = key.sprouting.first(where: { $0.commit == touched })?.frame,
                frames.indices.dropLast().contains(step)
            {
                if let smaller = MushroomSize(rawValue: mushroom.size.rawValue - 1) {
                    shown += ThingSprites.mushroom(smaller).suffix(1)
                }
                shown.append(frames[step])
            } else {
                shown += frames.suffix(1)
            }
            for frame in shown {
                let sprite = frame.sprite
                let left = reach.width / 2 + mushroom.x - sprite.width / 2, top = ground - sprite.height
                for y in 0..<sprite.height where (0..<height).contains(top + y) {
                    for x in 0..<sprite.width where (0..<width).contains(left + x) {
                        let index = sprite.pixels[y * sprite.width + x]
                        guard index != 0 else { continue }
                        pixels[(top + y) * width + left + x] =
                            index == ThingSprites.Index.cap ? index + UInt8(mushroom.colour) : index
                    }
                }
            }
        }
        if let spark = key.spark {
            for pixel in GardenSparks.pixels(frame: spark, width: width, height: height)
            where (0..<width).contains(pixel.x) && (0..<height).contains(pixel.y) {
                pixels[pixel.y * width + pixel.x] = ThingSprites.Index.spark
            }
        }
        return IndexedSprite(width: width, height: height, pixels: pixels)
    }

    /// A frame with his face drawn on it at its anchor, moved by as much of the gaze as has room on this frame for
    /// every frame of the face; a frame without an anchor has its eyes drawn in, as it is. The anchor is in his box's
    /// pixels, and the sprite starts at the frame's origin. The gaze is in his box facing right, as the sprite is, so
    /// it mirrors with him.
    static func faced(_ shown: ManFrame, face: ManFace, faceFrame: Int, gaze: ManGaze) -> IndexedSprite {
        guard let anchor = shown.face else { return shown.sprite }
        let moved = gaze.shown(on: shown, face: face)
        return overlay(
            ManSprites.face(face, frame: faceFrame), on: shown.sprite,
            at: (anchor.x - shown.origin.x + moved.dx, anchor.y - shown.origin.y + moved.dy))
    }

    /// Draws `face` over `sprite` with its top left at `anchor`: each of its pixels that is not transparent replaces
    /// the sprite's where the sprite shows his dark face screen, and the rest of the sprite shows through. Where a
    /// hand raised in front of his face covers the screen (looking out, a wave, the cap lifted), the
    /// hand covers the eyes too, so a wide face's outer eye is not drawn on it. What falls outside the sprite is left
    /// out.
    static func overlay(_ face: IndexedSprite, on sprite: IndexedSprite, at anchor: (x: Int, y: Int)) -> IndexedSprite {
        let screen = ManGaze.screen
        var pixels = sprite.pixels
        for y in 0..<face.height {
            let sy = anchor.y + y
            guard sy >= 0, sy < sprite.height else { continue }
            for x in 0..<face.width {
                let sx = anchor.x + x
                let index = face.pixels[y * face.width + x]
                guard index != 0, sx >= 0, sx < sprite.width, screen.contains(sprite.pixels[sy * sprite.width + sx])
                else { continue }
                pixels[sy * sprite.width + sx] = index
            }
        }
        return IndexedSprite(width: sprite.width, height: sprite.height, pixels: pixels)
    }

    // MARK: Drawing

    /// The rectangle of a box at (x, y) inside the layer, or nil when none of it is.
    private static func clip(x: Int, y: Int, width: Int, height: Int, in frame: SceneFrame) -> MTLScissorRect? {
        let x0 = max(x, 0), y0 = max(y, 0)
        let x1 = min(x + width, frame.width), y1 = min(y + height, frame.height)
        guard x1 > x0, y1 > y0 else { return nil }
        return MTLScissorRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// The shader's colours for a draw in the alarm's light: `from`'s mixed toward `to`'s, opaque, and the inks the
    /// two palettes give apart (the light's own: the flame and the glow) times the gain, so urgent's pulse dims the
    /// light and leaves the unlit paper and ring as they are; nil when either palette is not the theme's.
    static func lit(_ light: ItemLight, _ palettes: BlendedPalettes) -> [SIMD4<Float>]? {
        guard palettes.colors.indices.contains(light.from), palettes.colors.indices.contains(light.to) else { return nil }
        let a = palettes.colors[light.from], b = palettes.colors[light.to]
        guard a.count == b.count else { return nil }
        return zip(a, b).map { a, b in
            let c = (a + (b - a) * light.mix) * (a == b ? 1 : light.gain)
            return SIMD4(c.x, c.y, c.z, a.w)
        }
    }

    /// Each draw is one instanced draw of its shapes, clipped by the scissor to its box and the layer.
    func encodeItems(
        _ draws: [ItemDraw], frame: SceneFrame, palettes: BlendedPalettes, gpu: ThemeGPU,
        into encoder: MTLRenderCommandEncoder
    ) {
        guard !draws.isEmpty else { return }
        encoder.setRenderPipelineState(gpu.plate)
        encoder.setVertexBuffer(gpu.shapes, offset: 0, index: 0)
        encoder.setFragmentBuffer(gpu.shapes, offset: 0, index: 0)
        encoder.setFragmentBuffer(gpu.points, offset: 0, index: 1)
        for draw in draws {
            let range: Range<Int>?
            let box: (width: Int, height: Int)?
            if draw.isPlate {
                range = gpu.plateShapes[draw.source]
                box = doc.plates[draw.source].map { ($0.width, $0.height) }
            } else {
                let frames = gpu.frameShapes[draw.source] ?? []
                range = frames.indices.contains(draw.frame) ? frames[draw.frame] : nil
                box = doc.sprites[draw.source].map { ($0.width, $0.height) }
            }
            guard let range, !range.isEmpty, let box,
                let scissor = Self.clip(x: draw.x, y: draw.y, width: box.width, height: box.height, in: frame)
            else { continue }
            encoder.setScissorRect(scissor)
            // Item layers never coarsen, so the layer's pixels are the window's points the text's edge is given in.
            let ramp = draw.fade?.ramp(textRight: frame.textRight, width: Double(frame.width))
            var place = PlateDraw(
                origin: SIMD2(Float(draw.x), Float(draw.y)), layerSize: SIMD2(Float(frame.width), Float(frame.height)),
                mirrorWidth: draw.mirrored ? Float(box.width) : 0, fadeGone: Float(ramp?.gone ?? 0),
                fadeSolid: Float(ramp?.solid ?? 0))
            encoder.setVertexBytes(&place, length: MemoryLayout<PlateDraw>.stride, index: 1)
            encoder.setFragmentBytes(&place, length: MemoryLayout<PlateDraw>.stride, index: 3)
            var colors = palettes.colors.indices.contains(draw.palette) ? palettes.colors[draw.palette] : Self.blankPalette
            if let light = draw.light { colors = Self.lit(light, palettes) ?? colors }
            // Bounded by the engine: every palette is 32 colours (`blankPalette`, `Caps.colors` of them the theme's), and
            // the shader holds an ink under 32.
            colors.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 2) }
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: range.count,
                baseInstance: range.lowerBound)
        }
    }
}
