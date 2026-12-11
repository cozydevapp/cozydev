import CozyCore
import Foundation
import simd

/// The flash gate (F1, which `cozydev-theme check` reports and the app asks when a file is added), WCAG 2.3.1's three flashes counted from the baked doc alone: a thing that flashes more than
/// three times in any one second over the standard's area fails. Each flipbook played faster than six frames a second
/// is rasterised as `CarriedSprites` rasterises a plate, a scene pixel one of the standard's pixels, and each pixel's
/// inks are followed through the frames as the engine plays them, at every stop of the palettes it can be drawn in.
/// The gate does not lay the things out in the scene, so what stands together is told as a note, not judged.
public enum FlashGate {
    /// More than this many flashes in any one second fails.
    public static let flashesASecond = 3
    /// The standard's block: a quarter of a 10° field at a typical distance, on a 1024 × 768 screen.
    public static let block = (width: 341, height: 256)
    /// A quarter of the block.
    public static let area = 21_824
    /// A flashing patch that fits a square of this side is a fine pattern and is not counted.
    public static let fineSide = 3

    /// The relative luminance a change of light must cover, and the level the darker of its two must be under. Public
    /// so a judge of rendered frames (the studio's `FlashFrames`) counts a flash as the gate does.
    public static let lightStep = 0.10
    public static let darkerUnder = 0.80
    /// A saturated red's share of its linear channels, and the chromaticity distance a red change must cover.
    static let redShare = 0.8
    static let redDistance = 0.2
    /// The white point's chromaticity, for a colour of no light at all.
    static let whitePoint = SIMD2(0.1978, 0.4683)

    /// Width × height truths, row by row.
    public struct Mask: Equatable {
        public var width: Int
        public var height: Int
        public var bits: [Bool]

        public init(width: Int, height: Int, bits: [Bool]) {
            self.width = width
            self.height = height
            self.bits = bits
        }
    }

    /// What one item's worst book comes to, at its worst palette stop.
    public struct Flash: Equatable {
        public var item, book, palette: String
        public var elevation: Double
        /// The most changes any flashing pixel has in a second.
        public var changesASecond: Int
        public var copies: Int
        /// One copy's fullest block, times the copies.
        public var area: Int
        public var fails: Bool { area >= FlashGate.area }
    }

    // MARK: A book's pixels as they play

    /// An ink as the gate weighs it: its light and, for the red rule, whether it is a saturated red and where it lies
    /// in u′v′.
    struct Ink {
        var level: Double
        var red: Bool
        var chroma: SIMD2<Double>

        init(_ hex: String) {
            let value = hex.count == 7 && hex.hasPrefix("#") ? UInt32(hex.dropFirst(), radix: 16) ?? 0 : 0
            func linear(_ byte: UInt32) -> Double {
                let c = Double(byte & 255) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            let r = linear(value >> 16), g = linear(value >> 8), b = linear(value)
            level = 0.2126 * r + 0.7152 * g + 0.0722 * b
            let sum = r + g + b
            red = sum > 0 && r / sum >= FlashGate.redShare
            let x = 0.4124 * r + 0.3576 * g + 0.1805 * b
            let z = 0.0193 * r + 0.1192 * g + 0.9505 * b
            let d = x + 15 * level + 3 * z
            chroma = d > 0 ? SIMD2(4 * x / d, 9 * level / d) : FlashGate.whitePoint
        }
    }

    /// A book's pixels grouped by the inks they take through its stored drawings, the groups that never change left
    /// out, and the drawings in the order they play.
    struct Played {
        var width: Int
        var height: Int
        var order: [Int]
        var groups: [(drawings: [UInt8], pixels: [Int])]

        init(_ book: Flipbook) {
            let (width, height) = (max(book.width, 0), max(book.height, 0))
            self.width = width
            self.height = height
            let rasters = book.frames.map { frame in
                CarriedSprites.raster(Plate(palette: book.palette, width: width, height: height, shapes: frame)).pixels
            }
            // A drawing the play names that is not stored is drawn as nothing; the reader refuses such a book.
            order = (book.play ?? Array(book.frames.indices)).map { rasters.indices.contains($0) ? $0 : -1 }
            var index: [[UInt8]: Int] = [:]
            var groups: [(drawings: [UInt8], pixels: [Int])] = []
            for pixel in 0..<(width * height) {
                let inks = rasters.map { $0[pixel] }
                guard let first = inks.first, inks.contains(where: { $0 != first }) else { continue }
                if let at = index[inks] {
                    groups[at].pixels.append(pixel)
                } else {
                    index[inks] = groups.count
                    groups.append((inks, [pixel]))
                }
            }
            self.groups = groups
        }

        /// The inks one group's pixels take frame by frame as the book plays, 0 for nothing.
        func states(_ group: Int) -> [UInt8] {
            order.map { $0 < 0 ? 0 : groups[group].drawings[$0] }
        }
    }

    /// The changes at each frame boundary of a run of states: of light (`general`) and of red (`red`), 1 or 0.
    static func changes(_ states: [UInt8], inks: [Ink?]) -> (general: [Int], red: [Int]) {
        let count = max(states.count - 1, 0)
        var general = [Int](repeating: 0, count: count), red = [Int](repeating: 0, count: count)
        func ink(_ i: UInt8) -> Ink? { Int(i) < inks.count ? inks[Int(i)] : nil }
        // The way the light last went (0 not yet), its last extreme, and the darkest and lightest since it came.
        var way = 0
        var extreme = 0.0, low = 0.0, high = 0.0
        func afresh(_ level: Double) { way = 0; extreme = level; low = level; high = level }
        if let first = states.first, first != 0 { afresh(ink(first)?.level ?? 0) }
        for b in 0..<count {
            let from = states[b], to = states[b + 1]
            guard from != to else { continue }
            guard from != 0, to != 0 else {
                // To or from nothing: always a change, and red when the ink is a saturated red.
                general[b] = 1
                red[b] = (ink(from == 0 ? to : from)?.red ?? false) ? 1 : 0
                if to != 0 { afresh(ink(to)?.level ?? 0) }
                continue
            }
            let a = ink(from) ?? Ink("#000000"), c = ink(to) ?? Ink("#000000")
            if (a.red || c.red) && simd_distance(a.chroma, c.chroma) > redDistance { red[b] = 1 }
            let level = c.level
            switch way {
            case 0:
                if level - low >= lightStep, low < darkerUnder {
                    general[b] = 1; way = 1; extreme = level
                } else if high - level >= lightStep, level < darkerUnder {
                    general[b] = 1; way = -1; extreme = level
                } else {
                    low = min(low, level); high = max(high, level)
                }
            case 1:
                if level > extreme {
                    extreme = level
                } else if extreme - level >= lightStep, level < darkerUnder {
                    general[b] = 1; way = -1; extreme = level
                }
            default:
                if level < extreme {
                    extreme = level
                } else if level - extreme >= lightStep, extreme < darkerUnder {
                    general[b] = 1; way = 1; extreme = level
                }
            }
        }
        return (general, red)
    }

    /// How a run of `n` states is read at `fps`: a second's boundaries, how many rounds of the run are laid end to end,
    /// and the boundaries a second may start at; nil when there is nothing to read.
    static func reading(_ n: Int, fps: Double, once: Bool) -> (span: Int, rounds: Int, starts: Range<Int>)? {
        guard n > 1, fps.isFinite, fps > 0 else { return nil }
        let span = Int(min(fps.rounded(.up), 1e6))
        if once { return (span, 1, 0..<max(n - 1 - span, 0) + 1) }
        // Two rounds to settle the light's last extreme, then every second that starts in the third.
        return (span, 3 + (span + n - 1) / n + 1, 2 * n..<3 * n)
    }

    /// The most changes of each kind that fall on boundaries `k…j` with `j − k < fps`, read once through or, around
    /// the seam, in the loop as it settles after two rounds.
    static func mostInASecond(_ states: [UInt8], inks: [Ink?], fps: Double, once: Bool) -> (general: Int, red: Int) {
        guard let (span, rounds, starts) = reading(states.count, fps: fps, once: once) else { return (0, 0) }
        let run = rounds == 1 ? states : Array((0..<rounds).map { _ in states }.joined())
        let (general, red) = changes(run, inks: inks)
        func most(_ flags: [Int]) -> Int {
            var sums = [0]
            sums.reserveCapacity(flags.count + 1)
            for f in flags { sums.append(sums.last! + f) }
            return starts.map { k in sums[min(k + span, flags.count)] - sums[min(k, flags.count)] }.max() ?? 0
        }
        return (most(general), most(red))
    }

    /// The flashing pixels of a played book in one palette stop's colours, and the most changes any of them has in a
    /// second.
    static func flashing(_ played: Played, book: Flipbook, colors: [String], once: Bool) -> (mask: Mask, most: Int) {
        let inks: [Ink?] = [nil] + colors.map { Ink($0) }
        var bits = [Bool](repeating: false, count: played.width * played.height)
        var most = 0
        let flashes = 2 * flashesASecond + 1
        for g in played.groups.indices {
            let (general, red) = mostInASecond(played.states(g), inks: inks, fps: book.fps, once: once)
            guard general >= flashes || red >= flashes else { continue }
            most = max(most, general, red)
            for pixel in played.groups[g].pixels { bits[pixel] = true }
        }
        return (Mask(width: played.width, height: played.height, bits: bits), most)
    }

    /// The pixels of the book that flash more than three times in some second, in these colours; `once` reads the
    /// played frames once through and holds the last, otherwise around the seam.
    static func flashing(_ book: Flipbook, colors: [String], once: Bool) -> Mask {
        flashing(Played(book), book: book, colors: colors, once: once).mask
    }

    // MARK: Area

    /// The mask without its patches (8-connected) that fit a square of `fineSide`.
    public static func withoutFinePatterns(_ mask: Mask) -> Mask {
        let (w, h) = (mask.width, mask.height)
        var bits = mask.bits
        var seen = [Bool](repeating: false, count: bits.count)
        for start in bits.indices where bits[start] && !seen[start] {
            var patch = [start], next = 0
            seen[start] = true
            var x0 = start % w, x1 = x0, y0 = start / w, y1 = y0
            while next < patch.count {
                let p = patch[next]
                next += 1
                let px = p % w, py = p / w
                x0 = min(x0, px); x1 = max(x1, px); y0 = min(y0, py); y1 = max(y1, py)
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = px + dx, ny = py + dy
                        guard nx >= 0, nx < w, ny >= 0, ny < h else { continue }
                        let q = ny * w + nx
                        if mask.bits[q] && !seen[q] {
                            seen[q] = true
                            patch.append(q)
                        }
                    }
                }
            }
            if x1 - x0 < fineSide && y1 - y0 < fineSide {
                for p in patch { bits[p] = false }
            }
        }
        return Mask(width: w, height: h, bits: bits)
    }

    /// The most flashing pixels any one block holds, by a summed-area table.
    public static func fullestBlock(_ mask: Mask) -> Int {
        let (w, h) = (mask.width, mask.height)
        guard w > 0, h > 0, mask.bits.count == w * h else { return 0 }
        var table = [Int](repeating: 0, count: (w + 1) * (h + 1))
        for y in 0..<h {
            var row = 0
            for x in 0..<w {
                row += mask.bits[y * w + x] ? 1 : 0
                table[(y + 1) * (w + 1) + x + 1] = table[y * (w + 1) + x + 1] + row
            }
        }
        let bw = min(block.width, w), bh = min(block.height, h)
        var fullest = 0
        for y in 0...(h - bh) {
            for x in 0...(w - bw) {
                let sum = table[(y + bh) * (w + 1) + x + bw] - table[y * (w + 1) + x + bw]
                    - table[(y + bh) * (w + 1) + x] + table[y * (w + 1) + x]
                fullest = max(fullest, sum)
            }
        }
        return fullest
    }

    // MARK: The things

    /// How many of a thing can be up at once: a count's fullest, the things aloft, or one.
    static func copies(_ item: LayerItem) -> Int {
        if let count = item.count {
            switch count.signal {
            case "contextTenths": return 10
            case "stormAmount": return min(max(count.max ?? 1, 1), CountBinding.stormMax.upperBound)
            default: break
            }
        }
        if item.tracks != nil || item.runsItsCourse { return SceneDocReader.Caps.aloft }
        return 1
    }

    /// What `judged` looks at, item by item: the items it reads (no door, no plate), and for each the books it shows
    /// faster than `2 × flashesASecond` drawings a second, whether the item plays the book once, and the palettes the
    /// doc has that it is drawn in. A book with none of its palettes in the doc is left out.
    struct Look {
        var item: LayerItem
        var books: [(name: String, book: Flipbook, once: Bool, palettes: [(name: String, palette: Palette)])]
    }

    static func looks(_ doc: SceneDoc) -> [Look] {
        doc.layers.flatMap(\.items).compactMap { item in
            // A door's frame follows the man's hand, not its fps; a plate is shown before a sprite.
            guard item.door == nil, item.plate == nil else { return nil }
            let names = item.sprite.map { [$0] } ?? item.variants?.sprites ?? []
            // The engine holds a scheduled thing's frames and a variant's whatever the book says.
            let held = item.schedule != nil || item.sprite == nil
            let alarm = item.alarmLight.map { [$0.done, $0.urgent] } ?? []
            let books = names.compactMap { name -> (String, Flipbook, Bool, [(name: String, palette: Palette)])? in
                guard let book = doc.sprites[name], book.fps > Double(2 * flashesASecond), book.fps.isFinite else {
                    return nil
                }
                let palettes = ([book.palette] + alarm).compactMap { p in doc.palettes[p].map { (name: p, palette: $0) } }
                return palettes.isEmpty ? nil : (name, book, held || book.hold, palettes)
            }
            return Look(item: item, books: books.map { (name: $0.0, book: $0.1, once: $0.2, palettes: $0.3) })
        }
    }

    /// Each book the looks name, played once.
    static func played(_ looks: [Look]) -> [String: Played] {
        var played: [String: Played] = [:]
        for look in looks {
            for entry in look.books where played[entry.name] == nil { played[entry.name] = Played(entry.book) }
        }
        return played
    }

    /// What one palette stop of one book is read as: once through, or around the seam.
    struct Key: Hashable { var book, palette: String; var stop: Int; var once: Bool }

    /// Every item whose book has a flashing pixel, with what it comes to.
    public static func judged(doc: SceneDoc) -> [Flash] {
        let looks = looks(doc)
        return judged(looks, played: played(looks))
    }

    static func judged(_ looks: [Look], played: [String: Played]) -> [Flash] {
        var measured: [Key: (area: Int, most: Int)] = [:]
        var flashes: [Flash] = []
        for look in looks {
            let copies = copies(look.item)
            var worst: Flash?
            for (name, book, once, palettes) in look.books {
                guard let played = played[name] else { continue }
                for (paletteName, palette) in palettes {
                    for (s, stop) in palette.stops.enumerated() {
                        let key = Key(book: name, palette: paletteName, stop: s, once: once)
                        if measured[key] == nil {
                            let (mask, most) = flashing(played, book: book, colors: stop.colors, once: once)
                            measured[key] = (mask.bits.contains(true) ? fullestBlock(withoutFinePatterns(mask)) : -1, most)
                        }
                        let (area, most) = measured[key]!
                        guard area >= 0 else { continue }
                        let flash = Flash(
                            item: look.item.id, book: name, palette: paletteName, elevation: stop.elevation,
                            changesASecond: most, copies: copies, area: area * copies)
                        if let w = worst, (w.area, w.changesASecond) >= (flash.area, flash.changesASecond) { continue }
                        worst = flash
                    }
                }
            }
            if let worst { flashes.append(worst) }
        }
        return flashes
    }

    // MARK: The bounds and the answer

    /// A sum that saturates at `Int.max` instead of overflowing.
    struct Tally {
        var sum = 0
        mutating func add(_ a: Int, times b: Int = 1) {
            let (product, past) = a.multipliedReportingOverflow(by: b)
            let (next, beyond) = sum.addingReportingOverflow(product)
            sum = past || beyond ? .max : next
        }
    }

    /// The work of drawing, before anything is drawn, as `CarriedSprites.raster` walks it: over every drawing of every
    /// book `judged` looks at, each once, the drawing's pixels, plus its height times its shapes, plus for each shape
    /// the rows of its box clipped to the drawing (as `CarriedSprites.bounds` finds them) times the drawing's width,
    /// for the column test, and the rows times the columns times its points for a polygon, 1 for any other shape.
    public static func work(_ doc: SceneDoc) -> Int { work(looks(doc)) }

    static func work(_ looks: [Look]) -> Int {
        var tally = Tally(), seen: Set<String> = []
        for look in looks {
            for entry in look.books where seen.insert(entry.name).inserted {
                let (width, height) = (max(entry.book.width, 0), max(entry.book.height, 0))
                for drawing in entry.book.frames {
                    tally.add(width, times: height)
                    tally.add(height, times: drawing.count)
                    var points: [SIMD2<Float>] = []
                    for shape in drawing {
                        let plate = PlateShape(shape, points: &points)
                        guard let box = CarriedSprites.bounds(plate, width: width, height: height) else { continue }
                        let cost = plate.kind == PlateShape.polygon ? Int(plate.pointCount) : 1
                        tally.add(box.rows.count, times: width)
                        tally.add(box.rows.count * box.columns.count, times: cost)
                    }
                }
                if tally.sum == .max { return .max }
            }
        }
        return tally.sum
    }

    /// The work of measuring, once the books are drawn and before a pixel is followed: over every palette stop of
    /// every book `judged` reads, each once, the book's flashing groups times the states `mostInASecond` reads for one
    /// of them (the rounds laid end to end, and the seconds' starts), plus the mask's pixels and the blocks
    /// `fullestBlock` sums.
    static func measure(_ doc: SceneDoc) -> Int {
        let looks = looks(doc)
        return measure(looks, played: played(looks))
    }

    static func measure(_ looks: [Look], played: [String: Played]) -> Int {
        var tally = Tally(), seen: Set<Key> = []
        for look in looks {
            for (name, book, once, palettes) in look.books {
                guard let played = played[name] else { continue }
                let n = played.order.count
                let read = reading(n, fps: book.fps, once: once).map { $0.rounds * n + $0.starts.count } ?? 0
                let blocks = (played.width - min(block.width, played.width) + 1)
                    * (played.height - min(block.height, played.height) + 1)
                for (paletteName, palette) in palettes {
                    for s in palette.stops.indices
                    where seen.insert(Key(book: name, palette: paletteName, stop: s, once: once)).inserted {
                        tally.add(played.groups.count, times: read)
                        tally.add(played.width, times: played.height)
                        tally.add(blocks)
                    }
                }
            }
        }
        return tally.sum
    }

    /// The most work of drawing the gate does before it refuses a file undrawn: four times the heaviest of the five
    /// shipped themes (Lighthouse, 162 823 334), rounded up to a power of two. Not eight: a lighthouse-shaped file just under this
    /// bound already takes some seconds on an M1 Pro.
    public static let mostWork = 1 << 30

    /// The most work of measuring the gate does before it refuses a drawn file unmeasured: four times the heaviest of
    /// the five shipped themes (Lighthouse, 94 093 104), rounded up to a power of two.
    public static let mostMeasure = 1 << 29

    static let tooLarge = "it is too large to check for flashing"

    /// The app's answer for a file, in cozydev's words alone: too large to check (past either bound, counted before
    /// that work is done), it flashes, or nil.
    public static func refusal(for doc: SceneDoc) -> String? {
        let looks = looks(doc)
        guard work(looks) <= mostWork else { return tooLarge }
        let played = played(looks)
        guard measure(looks, played: played) <= mostMeasure else { return tooLarge }
        let failing = judged(looks, played: played).filter(\.fails)
        guard let most = failing.map(\.changesASecond).max() else { return nil }
        return "it flashes: a part of it changes \(most) times a second over a large part of the window, which can harm "
            + "people with photosensitive epilepsy"
    }
}
