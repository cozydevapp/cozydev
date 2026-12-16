import CozyCore
import Foundation

/// A picture the rules do not allow, or a region that is not in the frame.
public struct PicturesError: Error, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// The pictures of a moment, by fixed rules so that an agent sees what a person would: the whole frame a pixel a
/// scene pixel, zooms magnified by a whole number with rulers outside them, numbered sheets of a clip's cells, a
/// slice of a row of the region a tick, a map of the scene's places and paths, and a moving picture. Every picture but
/// a long clip's mp4 is a PNG of at most `longestSide` pixels a side with one line of text beside it.
///
/// `look` and `clip` take a run, which is already under the renderer's hold, and never take it themselves.
public enum Pictures {
    public static let longestSide = 2000, mostCells = 12, mostSheets = 4, largestSheets = 16, largestScale = 8
    public static let labelBand = 14, rulerBand = 18
    /// The moving PNG's pixels a point and the moving picture's frames a second.
    public static let clipScale = 2
    static let clipFPS = 24.0
    /// An mp4 is magnified by the largest whole scale up to `largestMovieScale` that keeps both its sides within
    /// `longestMovieSide`.
    static let largestMovieScale = 4, longestMovieSide = 4096
    /// His region is his sprite's box grown by this; an item's by `itemMargin`.
    static let manMargin = 24, itemMargin = 12

    /// A slice's tick is at most this many pixels tall, and its tick numbers stand in a band this wide at its left.
    public static let sliceRow = 8, sliceBand = 30

    static let ground = CompareImages.background
    static let mark = SIMD3<Double>(200, 202, 210)

    // MARK: The rules

    /// The rectangle magnified by a whole number, nearest; refuses a result over `longestSide`.
    public static func zoom(_ frame: Raster, rect: PixelRect, scale: Int) throws -> Raster {
        guard scale >= 1 else { throw PicturesError("a zoom's scale is a whole number from 1, not \(scale)") }
        let (w, overW) = rect.w.multipliedReportingOverflow(by: scale)
        let (h, overH) = rect.h.multipliedReportingOverflow(by: scale)
        guard !overW, !overH, max(w, h) <= longestSide else {
            throw PicturesError(
                "\(rect.w) × \(rect.h) scene pixels at scale \(scale) would be \(w) × \(h) px, over the "
                    + "\(longestSide) px a picture has at most a side")
        }
        return frame.cropped(rect).magnified(scale)
    }

    /// The largest whole scale, at most `largestScale`, at which `columns` × `rows` cells of the rectangle with
    /// their bands fit `longestSide`; throws when not even 1 does. The bands counted are a ruler's at the left and
    /// the top and a label's under each row, so that a zoom and a sheet both fit.
    public static func scale(for rect: PixelRect, columns: Int = 1, rows: Int = 1) throws -> Int {
        for scale in stride(from: largestScale, through: 1, by: -1) {
            let width = columns * rect.w * scale + rulerBand
            let height = rows * (rect.h * scale + labelBand) + rulerBand
            if max(width, height) <= longestSide { return scale }
        }
        throw PicturesError(
            "\(columns) × \(rows) cells of \(rect.w) × \(rect.h) scene pixels do not fit \(longestSide) px a side "
                + "even at scale 1")
    }

    /// The picture with a band at its left and its top: a tick every 10 of the window's pixels, numbered as `--zoom`
    /// takes them, from the frame's left edge and its top.
    /// With `halved`, the picture is the region at half a pixel a scene pixel (scale 1, halved), and the ticks lie
    /// accordingly.
    public static func ruled(_ picture: Raster, rect: PixelRect, scale: Int, halved: Bool = false) -> Raster {
        let band = rulerBand
        let share = halved ? 2 : 1
        var out = Raster(width: picture.width + band, height: picture.height + band, fill: ground)
        let scale = max(scale, 1)
        // A number at every tick when they lie far enough apart, else at every 2nd, 5th, … of them.
        let every = [1, 2, 5, 10, 20, 50].first { 10 * $0 * scale >= 36 * share } ?? 100
        var labels: [(String, Int, Int)] = []
        var small: [(String, Int, Int)] = []
        for x in rect.x..<rect.maxX where x % 10 == 0 {
            let at = band + (x - rect.x) * scale / share
            let numbered = (x / 10) % every == 0
            fill(&out, PixelRect(x: at, y: band - (numbered ? 7 : 4), w: 1, h: numbered ? 7 : 4), mark)
            if numbered { labels.append(("\(x)", at - 2, 0)) }
        }
        for y in rect.y..<rect.maxY where y % 10 == 0 {
            let at = band + (y - rect.y) * scale / share
            let numbered = (y / 10) % every == 0
            fill(&out, PixelRect(x: band - (numbered ? 5 : 3), y: at, w: numbered ? 5 : 3, h: 1), mark)
            if numbered { small.append(("\(y)", -2, at + 1)) }
        }
        out = CompareImages.drawLabels(out, labels, size: 8)
        out = CompareImages.drawLabels(out, small, size: 6.5)
        // The numbers stay in the bands: the picture is laid over anything that ran into it.
        out.paste(picture, x: band, y: band)
        return out
    }

    /// Sheets of at most `mostCells` cells in rows of `columns`, each cell's tick in a band under it; throws over
    /// `mostSheets` sheets. A tick with a note reads `<tick> <note>` (`hidden`, `not drawn`).
    public static func sheets(
        _ cells: [(tick: Int, picture: Raster)], columns: Int = 4, notes: [Int: String] = [:], most: Int = mostSheets
    ) throws -> [Raster] {
        let count = (cells.count + mostCells - 1) / mostCells
        guard count <= most else {
            throw PicturesError(
                "\(cells.count) cells would take \(count) sheets; at most \(most) sheets of \(mostCells), "
                    + "\(most * mostCells) cells")
        }
        let slotW = cells.map(\.picture.width).max() ?? 0
        let slotH = cells.map(\.picture.height).max() ?? 0
        let columns = max(columns, 1)
        return stride(from: 0, to: cells.count, by: mostCells).map { start in
            let on = Array(cells[start..<min(start + mostCells, cells.count)])
            let across = min(columns, on.count)
            let down = (on.count + across - 1) / across
            var sheet = Raster(width: max(across * slotW, 1), height: max(down * (slotH + labelBand), 1), fill: ground)
            var labels: [(String, Int, Int)] = []
            var places: [(Raster, Int, Int)] = []
            for (k, cell) in on.enumerated() {
                let x = (k % across) * slotW, y = (k / across) * (slotH + labelBand)
                places.append((cell.picture, x, y))
                labels.append((notes[cell.tick].map { "\(cell.tick) \($0)" } ?? "\(cell.tick)", x, y + slotH + 1))
            }
            sheet = CompareImages.drawLabels(sheet, labels, size: 9)
            for (picture, x, y) in places { sheet.paste(picture, x: x, y: y) }
            return sheet
        }
    }

    /// A slice numbers every this many rows, so that two numbers stand at least `sliceRow` px apart.
    static func labelStep(rowHeight: Int) -> Int { (sliceRow + max(rowHeight, 1) - 1) / max(rowHeight, 1) }

    /// One row of the region a tick, stacked from the top, `rowHeight` pixels tall a tick and as many wide a scene
    /// pixel as fits (at most `sliceRow`), with the tick numbers in a band at the left, every `labelStep` rows when the rows are thinner than a number. Throws when it does not fit
    /// `longestSide`, even at a pixel a scene pixel.
    public static func slice(_ rows: [(tick: Int, row: Raster)], width: Int, rowHeight: Int = sliceRow) throws -> Raster {
        let across = min(sliceRow, (longestSide - sliceBand) / max(width, 1))
        let height = rows.count * rowHeight
        guard across >= 1, rowHeight >= 1, height <= longestSide else {
            throw PicturesError(
                "a slice of \(rows.count) ticks across \(width) scene pixels does not fit \(longestSide) px a side")
        }
        var out = Raster(width: sliceBand + width * across, height: height, fill: ground)
        let step = labelStep(rowHeight: rowHeight)
        let labels = rows.enumerated().filter { $0.offset % step == 0 }.map { k, row in ("\(row.tick)", 0, k * rowHeight) }
        out = CompareImages.drawLabels(out, labels, size: 7)
        for (k, row) in rows.enumerated() {
            // The row a pixel tall at `across` a scene pixel, laid `rowHeight` times.
            let wide = row.row.magnified(across)
            let line = wide.cropped(PixelRect(x: 0, y: 0, w: wide.width, h: 1))
            for down in 0..<rowHeight { out.paste(line, x: sliceBand, y: k * rowHeight + down) }
        }
        return out
    }

    /// The ticks of a clip's cells from `from` to `to`, both counted: every `every`th, or with nil as far apart
    /// as leaves at most `mostCells`.
    public static func cellTicks(from: Int, to: Int, every: Int?) -> [Int] {
        guard to >= from else { return [] }
        let count = to - from + 1
        let step = max(every ?? (count + mostCells - 1) / mostCells, 1)
        return Array(stride(from: from, through: to, by: step))
    }

    /// The frame with a dot at each point and the tick's number at every `every`th. It is magnified by 2 when that
    /// fits `longestSide`, so the numbers can be read.
    public static func path(on frame: Raster, points: [(tick: Int, x: Int, y: Int)], every: Int = 6) -> Raster {
        let scale = overlayScale(frame)
        var out = frame.magnified(scale)
        let dot = SIMD3<Double>(255, 214, 64)
        var labels: [(String, Int, Int)] = []
        var labelled: [(x: Int, y: Int)] = []
        for (k, point) in points.enumerated() {
            let (x, y) = (point.x * scale, point.y * scale)
            if k > 0, points[k - 1].tick == point.tick - 1 {
                line(&out, from: (points[k - 1].x * scale, points[k - 1].y * scale), to: (x, y), dot * 0.6)
            }
            fill(&out, PixelRect(x: x - 1, y: y - 1, w: 3, h: 3), dot)
            // A number only where none stands near, so a pause does not pile them up.
            if every > 0, point.tick % every == 0, !labelled.contains(where: { abs($0.x - x) < 28 && abs($0.y - y) < 12 }) {
                labels.append(("\(point.tick)", x + 2, y + 2))
                labelled.append((x, y))
            }
        }
        return labelledOnGround(out, labels, size: 9)
    }

    /// The frame with the doc's places where he stands at them, its paths with their kind and seconds, the items'
    /// boxes at the tick and the horizon drawn over it. It is magnified by 2 when that fits `longestSide`.
    public static func map(
        on frame: Raster, doc: SceneDoc, horizonRow: Int, spots: [String: ManSpot],
        items: [(id: String, rect: PixelRect)]
    ) -> Raster {
        let scale = overlayScale(frame)
        var out = frame.magnified(scale)
        var labels: [(String, Int, Int)] = []
        let size = ManSprites.pointSize
        fill(&out, PixelRect(x: 0, y: horizonRow * scale, w: out.width, h: 1), SIMD3(255, 80, 80))
        labels.append(("horizon", 2, horizonRow * scale + 2))
        for item in items {
            outline(&out, scaled(item.rect, scale), SIMD3(90, 230, 120))
            labels.append((Printable.name(item.id), item.rect.x * scale, item.rect.maxY * scale + 1))
        }
        let colours: [EdgeKind: SIMD3<Double>] = [
            .walk: SIMD3(255, 214, 64), .hidden: SIMD3(150, 150, 160), .door: SIMD3(230, 110, 230),
        ]
        for edge in doc.paths {
            guard let a = spots[edge.from], let b = spots[edge.to] else { continue }
            let from = ((a.x + size.width / 2) * scale, a.feetRow * scale)
            let to = ((b.x + size.width / 2) * scale, b.feetRow * scale)
            line(&out, from: from, to: to, colours[edge.kind] ?? mark)
            let seconds = edge.seconds.map { " \(Check.seconds($0)) s" } ?? ""
            labels.append(("\(edge.kind.rawValue)\(seconds)", (from.0 + to.0) / 2, (from.1 + to.1) / 2))
        }
        for name in spots.keys.sorted() {
            let spot = spots[name]!
            let box = PixelRect(x: spot.x, y: spot.feetRow - size.height, w: size.width, h: size.height)
            outline(&out, scaled(box, scale), SIMD3(90, 200, 255))
            labels.append((Printable.name(name), box.x * scale, box.y * scale - 13))
        }
        return labelledOnGround(out, labels, size: 9)
    }

    /// Where a region is at the run's last tick, clipped to the frame; for `man` while he is out of sight, `last`
    /// (and with no `last`, the box at his unseen placement).
    public static func rect(of region: Moment.Region, run: StudioRun, last: PixelRect?) throws -> PixelRect {
        let found: PixelRect
        switch region {
        case .man:
            if let box = run.manBox() {
                found = box.grown(manMargin)
            } else if let last {
                return last
            } else if let man = run.placements.last {
                found = run.manBox(at: ManSpot(x: man.x, feetRow: man.feetRow)).grown(manMargin)
            } else {
                throw PicturesError("the run has no tick yet, so he is nowhere")
            }
        case .item(let id):
            var boxes: [PixelRect] = []
            for layer in run.doc.layers.indices {
                for state in run.items(layer: layer) where state.item == id {
                    guard let size = sourceSize(state.source, doc: run.doc) else { continue }
                    boxes.append(PixelRect(x: state.x, y: state.y, w: size.width, h: size.height))
                }
            }
            guard let first = boxes.first else {
                throw PicturesError("the item \(Printable.name(id)) is not drawn at tick \(run.ticks.last?.tick ?? 0)")
            }
            found = boxes.dropFirst().reduce(first) { $0.union($1) }.grown(itemMargin)
        case .place(let place, let margin):
            guard let spot = run.placeSpots[place] else {
                throw PicturesError("the scene has no place called \(Printable.name(place))")
            }
            found = run.manBox(at: spot).grown(margin)
        case .rect, .box:
            return try windowRect(region, width: run.width, height: run.height, horizonRow: run.horizonRow)!
        }
        let clipped = found.clipped(run.width, run.height)
        guard !clipped.isEmpty else {
            throw PicturesError("the region \(describe(region)) at \(found) lies wholly outside the \(run.width) × \(run.height) frame")
        }
        return clipped
    }

    /// Where a region that stays put lies in a width × height frame whose horizon is at `horizonRow`: a rectangle
    /// clipped to the frame, a box as given; nil for one that follows a thing (`man`, an item, a place). A rectangle
    /// wholly outside the frame is refused, and so is a box that does not lie wholly inside it.
    static func windowRect(_ region: Moment.Region, width: Int, height: Int, horizonRow: Int) throws -> PixelRect? {
        switch region {
        case .man, .item, .place:
            return nil
        case .rect(let fromRight, let up, let w, let h):
            let found = PixelRect(x: width - fromRight, y: horizonRow - up, w: w, h: h)
            let clipped = found.clipped(width, height)
            guard !clipped.isEmpty else {
                throw PicturesError("the region \(describe(region)) at \(found) lies wholly outside the \(width) × \(height) frame")
            }
            return clipped
        case .box(let x, let y, let w, let h):
            // A box is the window's pixels as given: one that does not lie wholly in the frame is refused, not cut.
            let box = PixelRect(x: x, y: y, w: w, h: h)
            guard w > 0, h > 0, x >= 0, y >= 0, x <= width - w, y <= height - h else {
                throw PicturesError(
                    "the box \(box) does not lie inside the \(width) × \(height) frame; a box is in the window's "
                        + "pixels from its top left")
            }
            return box
        }
    }

    // MARK: Look and clip

    /// The second `look` runs a moment to: `time`, else a shot's own seconds, else a recipe's watch's `to`, else the
    /// run its expectations need.
    static func seconds(of moment: ResolvedMoment, time: Double?) -> Double {
        time ?? moment.shot?.seconds ?? moment.moment.lastWatch?.to ?? Expectations.seconds(moment.moment)
    }

    /// Why `look` wrote no whole frame and no map for a frame of this size; nil when they fit.
    static func wholeTooLarge(width: Int, height: Int) -> String? {
        max(width, height) <= longestSide ? nil
            : "no whole.png and no map.png: the frame is \(width) × \(height) px, over the \(longestSide) px a picture "
                + "has at most a side; the zooms are made"
    }

    public static func look(
        run: StudioRun, moment: Moment, zoom: (rect: PixelRect, scale: Int)?, map: Bool, out: URL
    ) throws -> [Picture] {
        guard let state = run.ticks.last else { throw PicturesError("the run has no tick yet") }
        // A frame over `longestSide` a side gives no whole frame and no map, which would break the picture rule; its
        // zooms are still made (`wholeTooLarge` says why the whole frame is missing).
        let wholeFits = wholeTooLarge(width: run.width, height: run.height) == nil
        let tick = state.tick
        let hidden = run.manBox() == nil ? [tick] : []
        let frame = try run.frame()
        let whole = PixelRect(x: 0, y: 0, w: run.width, h: run.height)
        func picture(_ name: String, _ kind: String, _ rect: PixelRect?, _ scale: Int) -> Picture {
            Picture(
                path: out.appendingPathComponent(name).path, kind: kind, moment: moment.name, ticks: [tick],
                hiddenTicks: hidden, rect: rect, scale: scale, staged: moment.start != nil,
                line: line(moment, ticks: [tick], rect: rect ?? whole, scale: scale))
        }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        var pictures: [Picture] = []
        if wholeFits {
            try frame.write(out.appendingPathComponent("whole.png"))
            pictures.append(picture("whole.png", "whole", nil, 1))
        }

        func ruledZoom(_ rect: PixelRect, _ scale: Int, _ n: Int, outOfSight: Bool = false, note: String? = nil) throws {
            let ruled = Self.ruled(try Self.zoom(frame, rect: rect, scale: scale), rect: rect, scale: scale)
            guard max(ruled.width, ruled.height) <= longestSide else {
                throw PicturesError(
                    "\(rect.w) × \(rect.h) scene pixels at scale \(scale) with their rulers would be "
                        + "\(ruled.width) × \(ruled.height) px, over the \(longestSide) px a picture has at most a side")
            }
            let name = "zoom-\(n).png"
            try ruled.write(out.appendingPathComponent(name))
            var zoomed = picture(name, "zoom", rect, scale)
            if outOfSight { zoomed.line += " · hidden" }
            if let note { zoomed.line += note }
            pictures.append(zoomed)
        }
        var n = 0
        let last = lastSeen(run)
        for region in moment.lastWatch?.regions ?? [] {
            var outOfSight = false
            var rect: PixelRect
            var note: String?
            // His box lies wholly outside the frame: the zoom follows him to where he was last in it, and says so.
            if case .man = region, let box = run.manBox(), box.clipped(run.width, run.height).isEmpty,
                let seen = lastInFrame(run)
            {
                rect = seen.rect
                note = " · he is outside the frame at tick \(tick); the zoom shows his last place in it, at tick \(seen.tick)"
            } else {
                rect = try Self.rect(of: region, run: run, last: last)
                if case .man = region { outOfSight = !hidden.isEmpty }
            }
            n += 1
            try ruledZoom(rect, try scale(for: rect), n, outOfSight: outOfSight, note: note)
        }
        if let zoom {
            let rect = zoom.rect.clipped(run.width, run.height)
            guard !rect.isEmpty else {
                throw PicturesError("--zoom \(zoom.rect) lies wholly outside the \(run.width) × \(run.height) frame")
            }
            n += 1
            try ruledZoom(rect, zoom.scale, n)
        }
        if map, wholeFits {
            let drawn = Self.map(
                on: frame, doc: run.doc, horizonRow: run.horizonRow, spots: run.placeSpots, items: itemBoxes(run))
            try drawn.write(out.appendingPathComponent("map.png"))
            pictures.append(picture("map.png", "map", nil, drawn.width / max(frame.width, 1)))
        }
        return pictures
    }

    public static func clip(
        run: StudioRun, moment: Moment, from: Double, to: Double, every: Int?, region: Moment.Region, around: Int?,
        sheets sheetCount: Int? = nil, scale clipScale: Int = Pictures.clipScale, limits: ClipLimits = .standard,
        out: URL
    ) throws -> [Picture] {
        // Everything that can be refused is refused before a tick is run.
        guard from.isFinite, to.isFinite, from >= 0, to >= from else {
            throw PicturesError("a clip runs from a second to a later one, not from \(from) to \(to)")
        }
        let perSecond = StudioRun.perSecond
        let lastStrip = around.map { Double($0 + 2) / perSecond } ?? 0
        guard to <= StudioRun.longest, lastStrip <= StudioRun.longest else {
            throw StudioRunError(
                "a run lasts at most \(Moments.plain(StudioRun.longest)) s, not \(Moments.plain(max(to, lastStrip)))")
        }
        if let around, around < 0 { throw PicturesError("--around is a tick from 0, not \(around)") }
        if let every, every < 1 { throw PicturesError("--every is a whole number of ticks from 1, not \(every)") }
        if let sheetCount, !(1...largestSheets).contains(sheetCount) {
            throw PicturesError("--sheets is a whole number from 1 to \(largestSheets), not \(sheetCount)")
        }
        let sheetLimit = sheetCount ?? mostSheets
        let first = Int((from * perSecond).rounded()), last = Int((to * perSecond).rounded())
        var ticks = cellTicks(from: first, to: last, every: every)
        guard ticks.count <= mostCells * sheetLimit else {
            // The sheets these cells need, when they are allowed; else the --every that fits the most sheets.
            let needed = (ticks.count + mostCells - 1) / mostCells
            let fits = (1...).first { cellTicks(from: first, to: last, every: $0).count <= mostCells * largestSheets }!
            let ask = needed <= largestSheets
                ? "ask for --sheets \(needed), a larger --every or a shorter span"
                : "ask for --every \(fits) or larger with --sheets \(largestSheets), or a shorter span"
            throw PicturesError(
                "\(ticks.count) cells from tick \(first) to \(last); a clip has at most \(mostCells * sheetLimit) "
                    + "(\(sheetLimit) sheets of \(mostCells)): \(ask)")
        }
        var strip = around.map { Array(max($0 - 2, 0)...($0 + 2)) } ?? []
        let start = min(first, strip.first ?? first)
        guard run.ticks.count <= start else {
            throw PicturesError("the run is already at tick \(run.ticks.count - 1), past the clip's first tick \(start)")
        }
        let span = to - from
        // The moving picture: a moving PNG up to `limits.movingPNGUpTo`, an mp4 over it, none over `limits.longest`.
        // It is written as its frames come; `movieNote` says why there is none, and what fits.
        let png = span <= limits.movingPNGUpTo
        let movieName = png ? "clip.png" : "clip.mp4"
        let movieURL = out.appendingPathComponent(movieName)
        // Limits whose longest is 0 (`ClipLimits.sheetsOnly`) ask for no moving picture at all: none is made, and no
        // note says one is missing.
        let asksMovie = limits.longest > 0
        var moving = asksMovie && span <= limits.longest
        var movieNote: String? = moving || !asksMovie ? nil
            : "no moving picture: the clip is \(Check.seconds(span)) s and a moving picture lasts at most "
                + "\(Check.seconds(limits.longest)) s; ask for a span of at most \(Check.seconds(limits.longest)) s"
        var writer: MovieWriter?
        var movieScale = clipScale
        // The span's ticks before the region was first found (an item not drawn yet): blank frames once it is.
        var blanks = 0
        // The last tick at which the file was measured and found under the cap.
        var lastUnder: Int?
        // A moving picture left half written by a refusal is removed.
        defer { writer?.cancel() }
        func seconds(_ tick: Int) -> String { Check.seconds(Double(tick) / perSecond) }
        func size(_ bytes: Int) -> String { bytes >= 1 << 20 ? "\(bytes >> 20) MB" : "\(bytes) bytes" }
        let cap = size(limits.mostBytes)
        // The writer for a region first found at `rect`, or why there is none.
        func openMovie(_ rect: PixelRect) throws -> (writer: MovieWriter?, scale: Int, note: String?) {
            if png {
                let side = max(rect.w, rect.h) * clipScale
                guard side <= longestSide else {
                    return (nil, clipScale,
                        "no clip.png: the region at \(clipScale) px a point is \(side) px, over \(longestSide); a region "
                            + "of at most \(longestSide / clipScale) scene pixels a side fits")
                }
                let writer = try MovingPNGWriter(
                    url: movieURL, width: rect.w * clipScale, height: rect.h * clipScale, fps: clipFPS)
                return (writer, clipScale, nil)
            }
            func even(_ v: Int) -> Int { (v + 1) / 2 * 2 }
            guard let scale = stride(from: largestMovieScale, through: 1, by: -1).first(where: {
                max(even(rect.w * $0), even(rect.h * $0)) <= longestMovieSide
            }) else {
                return (nil, 1,
                    "no clip.mp4: the region is \(rect.w) × \(rect.h) scene pixels, over the \(longestMovieSide) px an "
                        + "mp4 has at most a side; a region of at most \(longestMovieSide) a side fits")
            }
            return (try MP4Writer(url: movieURL, width: rect.w, height: rect.h, fps: clipFPS, scale: scale), scale, nil)
        }
        // Why a moving picture whose file was first seen past the cap at `tick` was not made. The file is measured
        // only at some ticks, so the cap may have been crossed after the one before; what is known to fit is the span
        // up to that earlier check, if the file was still under the cap there.
        func tooLarge(at tick: Int, lastUnder: Int?) -> String {
            "no \(movieName): its file passed \(cap) at \(seconds(tick)) s (tick \(tick)); "
                + (lastUnder.map { "a clip from \(seconds(first)) to \(seconds($0)) s fits" }
                    ?? (tick == first ? "not even its first frame fits" : "a shorter span is needed"))
        }
        let end = max(last, strip.last ?? last)
        let wanted = Set(ticks).union(strip)

        // A cell's rect and crop; both nil for a tick before an item was first drawn, filled in once it is.
        var crops: [Int: (rect: PixelRect?, picture: Raster?)] = [:]
        var firstRect: PixelRect?
        var hidden = Set<Int>()
        // Ticks at which his box lies wholly outside the frame: no cell, row or frame is made of them.
        var outside = Set<Int>()
        var notDrawn = Set<Int>()
        var sliceRows: [(tick: Int, row: Raster?)] = []
        let slicing = last - first + 1 <= longestSide
        var lastSubject: PixelRect?
        while run.ticks.count <= end {
            let tick = try run.advance().tick
            let box = run.manBox()
            if box == nil { hidden.insert(tick) }
            // The region's last place, for a tick its subject is out of sight or not drawn on.
            switch region {
            case .man:
                if let box {
                    if box.clipped(run.width, run.height).isEmpty { outside.insert(tick) } else {
                        lastSubject = try Self.rect(of: .man, run: run, last: nil)
                    }
                }
            case .item:
                if let drawn = try? Self.rect(of: region, run: run, last: nil) {
                    lastSubject = drawn
                } else {
                    notDrawn.insert(tick)
                }
            default: break
            }
            let inMovie = moving && (first...last).contains(tick)
            let inSlice = slicing && (first...last).contains(tick)
            guard wanted.contains(tick) || inMovie || inSlice, !outside.contains(tick) else { continue }
            let rect: PixelRect?
            switch region {
            case .item: rect = lastSubject
            default: rect = try Self.rect(of: region, run: run, last: lastSubject)
            }
            // Only the region is read back, not the whole frame (`EyeChartTests` holds the two the same).
            let crop = try rect.map { try run.frame(in: $0) }
            if firstRect == nil, let rect, (first...last).contains(tick) || wanted.contains(tick) { firstRect = rect }
            if wanted.contains(tick) { crops[tick] = (rect, crop) }
            if inSlice { sliceRows.append((tick, crop.map { $0.cropped(PixelRect(x: 0, y: $0.height / 2, w: $0.width, h: 1)) })) }
            if inMovie {
                if writer == nil {
                    guard let rect else {
                        blanks += 1
                        continue
                    }
                    let opened = try openMovie(rect)
                    movieScale = opened.scale
                    movieNote = opened.note
                    guard let open = opened.writer else {
                        moving = false
                        continue
                    }
                    writer = open
                    let blank = Raster(width: rect.w, height: rect.h, fill: ground)
                    for _ in 0..<blanks { try open.add(png ? blank.magnified(movieScale) : blank) }
                }
                guard let open = writer else { continue }
                let frame = crop ?? Raster(width: rect?.w ?? 1, height: rect?.h ?? 1, fill: ground)
                try open.add(png ? frame.magnified(movieScale) : frame)
                // Settling makes the encoder finish every frame given, which costs it its pipelining; once a second of
                // frames and on the last is often enough for a cap, and it is the same ticks on every Mac.
                let settleHere = (tick - first + 1) % 24 == 0 || tick == last
                if settleHere, try open.settled() <= limits.mostBytes {
                    lastUnder = tick
                } else if settleHere {
                    movieNote = tooLarge(at: tick, lastUnder: lastUnder)
                    open.cancel()
                    writer = nil
                    moving = false
                }
            }
        }
        if case .item(let id) = region, Set(first...last).isSubset(of: notDrawn) {
            throw PicturesError(
                "the item \(Printable.name(id)) is not drawn on any tick from \(first) to \(last) "
                    + "(\(Check.seconds(from))–\(Check.seconds(to)) s)")
        }
        if !outside.isEmpty {
            ticks.removeAll(where: outside.contains)
            strip.removeAll(where: outside.contains)
            guard !ticks.isEmpty else {
                throw PicturesError(
                    "he is outside the \(run.width) × \(run.height) frame at every tick from \(first) to \(last) "
                        + "(\(Check.seconds(from))–\(Check.seconds(to)) s)")
            }
        }
        // A tick before the item was first drawn: a blank cell of its first rect's size, read as not drawn.
        guard let firstRect else { throw PicturesError("the clip's region was never found") }
        func filled(_ crop: Raster?) -> Raster { crop ?? Raster(width: firstRect.w, height: firstRect.h, fill: ground) }
        func cellRect(at tick: Int) -> PixelRect { crops[tick]?.rect ?? firstRect }
        // The moving picture is closed before the sheets are written, so that the first sheet can say why it is missing.
        var movieMade = false
        if moving, let open = writer {
            let bytes = try open.finish()
            writer = nil
            if bytes > limits.mostBytes {
                movieNote = "no \(movieName): its file came to \(size(bytes)), over \(cap); a shorter span fits"
            } else {
                movieMade = true
            }
        }
        // A folder used before may hold a moving picture of another span or an older bake, under either name. What
        // is not this clip's own goes here, once its own is settled (one over its cap among them). A clip refused
        // before this keeps an older picture of the other name; one of the same name its writer had already replaced.
        for name in ["clip.png", "clip.mp4"] where !(movieMade && name == movieName) {
            try? FileManager.default.removeItem(at: out.appendingPathComponent(name))
        }
        var note = movieNote
        // A cell's band says what became of the region's subject: him out of sight, or the item not drawn.
        var notes: [Int: String] = [:]
        switch region {
        case .man: for tick in hidden { notes[tick] = "hidden" }
        case .item: for tick in notDrawn { notes[tick] = "not drawn" }
        default: break
        }

        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let staged = moment.start != nil
        var pictures: [Picture] = []
        // The slice: one row of the region every tick from `first` to `last`, as tall as fits up to `sliceRow`; a
        // tick the subject was not drawn on is a blank row. It is skipped, and the line says so, when it does not fit.
        var slicePicture: Raster?
        var sliceRowHeight = sliceRow
        let sliceScale: Int
        if slicing {
            let rowHeight = min(sliceRow, longestSide / max(sliceRows.count, 1))
            sliceRowHeight = rowHeight
            let rows = sliceRows.map { entry -> (tick: Int, row: Raster) in
                var row = Raster(width: firstRect.w, height: 1, fill: ground)
                if let found = entry.row { row.paste(found, x: 0, y: 0) }
                return (entry.tick, row)
            }
            do {
                let made = try slice(rows, width: firstRect.w, rowHeight: rowHeight)
                slicePicture = made
                sliceScale = (made.width - sliceBand) / max(firstRect.w, 1)
            } catch let refusal as PicturesError {
                sliceScale = 1
                note = (note.map { $0 + " · " } ?? "") + "no slice.png: \(refusal.message)"
            }
        } else {
            sliceScale = 1
            note = (note.map { $0 + " · " } ?? "")
                + "no slice.png: \(last - first + 1) ticks at 1 px a tick are over \(longestSide) px"
        }
        // The cells in rows of `columns`, or of fewer when a region too wide for them is laid with fewer across.
        func cells(_ list: [Int], columns: Int) throws -> (scale: Int, sheets: [Raster]) {
            let pictures = list.map { filled(crops[$0]?.picture) }
            let slot = PixelRect(
                x: 0, y: 0, w: pictures.map(\.width).max() ?? 1, h: pictures.map(\.height).max() ?? 1)
            let most = min(columns, max(list.count, 1))
            for across in stride(from: most, through: 1, by: -1) {
                let down = (min(list.count, mostCells) + across - 1) / across
                guard let scale = try? Self.scale(for: slot, columns: across, rows: max(down, 1)) else { continue }
                let made = try Self.sheets(
                    zip(list, pictures).map { (tick: $0, picture: $1.magnified(scale)) }, columns: across, notes: notes,
                    most: sheetLimit)
                return (scale, made)
            }
            throw PicturesError(
                "\(min(list.count, mostCells)) cells of \(slot.w) × \(slot.h) scene pixels do not fit \(longestSide) px a side "
                    + "\(most == 1 ? "in a column" : "in rows of 1 to \(most) across") even at scale 1; a smaller region fits")
        }

        let made = try cells(ticks, columns: 4)
        for (k, sheet) in made.sheets.enumerated() {
            let on = Array(ticks[(k * mostCells)..<min((k + 1) * mostCells, ticks.count)])
            let name = "sheet-\(k + 1).png"
            try sheet.write(out.appendingPathComponent(name))
            var text = line(moment, ticks: on, rect: cellRect(at: on[0]), scale: made.scale)
            if let note { text += " · \(note)" }
            pictures.append(Picture(
                path: out.appendingPathComponent(name).path, kind: "sheet", moment: moment.name, ticks: on,
                hiddenTicks: hiddenIn(on, span: first...last), rect: cellRect(at: on[0]), scale: made.scale, staged: staged,
                line: text, note: k == 0 ? movieNote : nil))
        }

        let spanTicks = Array(first...last).filter { !outside.contains($0) }
        // His ticks out of sight and the ticks left out because he was outside the frame; a sheet lists all of the clip's.
        func hiddenIn(_ ticks: [Int], span: ClosedRange<Int>? = nil) -> [Int] {
            guard let low = ticks.first, let high = ticks.last else { return [] }
            let range = span ?? low...high
            return (ticks.filter(hidden.contains) + outside.filter { range.contains($0) }).sorted()
        }
        if let slicePicture {
            let url = out.appendingPathComponent("slice.png")
            try slicePicture.write(url)
            pictures.append(Picture(
                path: url.path, kind: "slice", moment: moment.name, ticks: spanTicks,
                hiddenTicks: hiddenIn(spanTicks), rect: firstRect, scale: sliceScale, staged: staged,
                line: line(moment, ticks: spanTicks, rect: firstRect, scale: sliceScale)
                    + " · rows \(sliceRowHeight) px a tick"))
        }

        if movieMade {
            pictures.append(Picture(
                path: movieURL.path, kind: "clip", moment: moment.name, ticks: spanTicks,
                hiddenTicks: hiddenIn(spanTicks), rect: firstRect, scale: movieScale, staged: staged,
                line: line(moment, ticks: spanTicks, rect: firstRect, scale: movieScale)))
        }

        if !strip.isEmpty {
            let made = try cells(strip, columns: strip.count)
            let url = out.appendingPathComponent("strip.png")
            try made.sheets[0].write(url)
            pictures.append(Picture(
                path: url.path, kind: "strip", moment: moment.name, ticks: strip,
                hiddenTicks: hiddenIn(strip), rect: cellRect(at: strip[0]), scale: made.scale,
                staged: staged, line: line(moment, ticks: strip, rect: cellRect(at: strip[0]), scale: made.scale)))
        }
        return pictures
    }

    // MARK: Lines

    /// `<moment> · tick <t> (<s> s) · region x <x> y <y>, <w> × <h> · scale <n>`, with `· staged` when the moment
    /// stands him; for several ticks, the first and the last.
    static func line(_ moment: Moment, ticks: [Int], rect: PixelRect, scale: Int) -> String {
        func seconds(_ tick: Int) -> String { Check.seconds(Double(tick) / StudioRun.perSecond) }
        let first = ticks.first ?? 0, last = ticks.last ?? 0
        let when = ticks.count <= 1
            ? "tick \(first) (\(seconds(first)) s)"
            : "ticks \(first)–\(last) (\(seconds(first))–\(seconds(last)) s)"
        var text = "\(Printable.name(moment.name)) · \(when) · region x \(rect.x) y \(rect.y), \(rect.w) × \(rect.h) · scale \(scale)"
        if moment.start != nil { text += " · staged" }
        return text
    }

    static func describe(_ region: Moment.Region) -> String {
        switch region {
        case .man: return "man"
        case .item(let id): return "item:\(Printable.name(id))"
        case .place(let place, let margin): return "place:\(Printable.name(place)):\(margin)"
        case .rect(let fromRight, let up, let width, let height):
            return "rect \(fromRight) from the right, \(up) up, \(width) × \(height)"
        case .box(let x, let y, let width, let height): return "box x \(x) y \(y), \(width) × \(height)"
        }
    }

    // MARK: Helpers

    /// His region when he was last seen in the run: his box at the last placement that was not out of sight.
    static func lastSeen(_ run: StudioRun) -> PixelRect? {
        guard let man = run.placements.last(where: { !$0.hidden }) else { return nil }
        let box = run.manBox(at: ManSpot(x: man.x, feetRow: man.feetRow))
        return PixelRect(x: box.x, y: box.y - max(man.lift, 0), w: box.w, h: box.h).grown(manMargin)
            .clipped(run.width, run.height)
    }

    /// His region where he was last in the frame: his box at the last placement that meets it.
    static func lastInFrame(_ run: StudioRun) -> (rect: PixelRect, tick: Int)? {
        for (tick, man) in run.placements.enumerated().reversed() where !man.hidden {
            let box = run.manBox(at: ManSpot(x: man.x, feetRow: man.feetRow))
            let lifted = PixelRect(x: box.x, y: box.y - max(man.lift, 0), w: box.w, h: box.h)
            if !lifted.clipped(run.width, run.height).isEmpty {
                return (lifted.grown(manMargin).clipped(run.width, run.height), tick)
            }
        }
        return nil
    }

    /// Every theme item's box at the run's last tick.
    static func itemBoxes(_ run: StudioRun) -> [(id: String, rect: PixelRect)] {
        var boxes: [(id: String, rect: PixelRect)] = []
        for (i, layer) in run.doc.layers.enumerated() where !layer.kind.isEngine && layer.kind != .man {
            for state in run.items(layer: i) {
                guard let size = sourceSize(state.source, doc: run.doc) else { continue }
                boxes.append((state.item, PixelRect(x: state.x, y: state.y, w: size.width, h: size.height)))
            }
        }
        return boxes
    }

    static func sourceSize(_ source: String, doc: SceneDoc) -> (width: Int, height: Int)? {
        if let plate = doc.plates[source] { return (plate.width, plate.height) }
        if let book = doc.sprites[source] { return (book.width, book.height) }
        return nil
    }

    /// 2 when the frame at 2 fits `longestSide`, else 1.
    static func overlayScale(_ frame: Raster) -> Int {
        max(frame.width, frame.height) * 2 <= longestSide ? 2 : 1
    }

    static func scaled(_ rect: PixelRect, _ scale: Int) -> PixelRect {
        PixelRect(x: rect.x * scale, y: rect.y * scale, w: rect.w * scale, h: rect.h * scale)
    }

    static func fill(_ raster: inout Raster, _ rect: PixelRect, _ colour: SIMD3<Double>) {
        let r = rect.clipped(raster.width, raster.height)
        for y in r.y..<r.maxY { for x in r.x..<r.maxX { raster[x, y] = colour } }
    }

    static func outline(_ raster: inout Raster, _ rect: PixelRect, _ colour: SIMD3<Double>) {
        fill(&raster, PixelRect(x: rect.x, y: rect.y, w: rect.w, h: 1), colour)
        fill(&raster, PixelRect(x: rect.x, y: rect.maxY - 1, w: rect.w, h: 1), colour)
        fill(&raster, PixelRect(x: rect.x, y: rect.y, w: 1, h: rect.h), colour)
        fill(&raster, PixelRect(x: rect.maxX - 1, y: rect.y, w: 1, h: rect.h), colour)
    }

    /// A line a pixel wide, by Bresenham's steps.
    static func line(_ raster: inout Raster, from a: (Int, Int), to b: (Int, Int), _ colour: SIMD3<Double>) {
        var (x, y) = a
        let dx = abs(b.0 - x), dy = -abs(b.1 - y)
        let sx = x < b.0 ? 1 : -1, sy = y < b.1 ? 1 : -1
        var error = dx + dy
        while true {
            if x >= 0, y >= 0, x < raster.width, y < raster.height { raster[x, y] = colour }
            if x == b.0 && y == b.1 { break }
            let twice = 2 * error
            if twice >= dy { error += dy; x += sx }
            if twice <= dx { error += dx; y += sy }
        }
    }

    /// Labels drawn on dark boxes, so they read over a bright scene.
    static func labelledOnGround(_ raster: Raster, _ labels: [(String, Int, Int)], size: Double) -> Raster {
        var out = raster
        for (text, x, y) in labels {
            let w = Int(Double(text.count) * size * 0.62) + 5
            fill(&out, PixelRect(x: x, y: y, w: w, h: Int(size * 1.45)), ground)
        }
        return CompareImages.drawLabels(out, labels, size: size)
    }
}

extension Pictures {
    /// What a clip's moving picture may be: a moving PNG up to a length, an mp4 up to a longer one, a file up to a size.
    public struct ClipLimits {
        public var movingPNGUpTo: Double
        public var longest: Double
        public var mostBytes: Int
        public static let standard = ClipLimits(movingPNGUpTo: 30, longest: 300, mostBytes: 256 << 20)
        /// No moving picture at all, and no note about it: for a caller that keeps the sheets alone.
        public static let sheetsOnly = ClipLimits(movingPNGUpTo: 0, longest: 0, mostBytes: 0)
    }
}
