import CozyCore
import Foundation
import SceneEngine

/// A part of the frame where two scenes' pixels differ.
public struct DiffRegion: Codable, Equatable {
    public var rect: PixelRect
    /// How many pixels differ in it.
    public var pixels: Int
    /// Over those pixels.
    public var meanDeltaE: Double
    /// Outside the region the change was meant for.
    public var outside: Bool

    public init(rect: PixelRect, pixels: Int, meanDeltaE: Double, outside: Bool = false) {
        self.rect = rect
        self.pixels = pixels
        self.meanDeltaE = meanDeltaE
        self.outside = outside
    }
}

/// One moment run in two scene files to the same tick: where their frames differ, where their measures differ, and
/// the pictures of it.
public struct DiffReport: Codable, Equatable {
    public var moment: String
    public var tick: Int
    /// No pixel and no measure differs.
    public var same: Bool
    /// The largest first.
    public var regions: [DiffRegion]
    /// Where the two runs' measures differ: his route, a layer's cadence, a thing's steps.
    public var differences: [String]
    public var pictures: [Picture]

    /// The verdict first, then one line a region, the measures' differences and the pictures' lines.
    public func text() -> String {
        let seconds = Check.seconds(Double(tick) / StudioRun.perSecond)
        let verdict = same ? "the same" : regions.count == 1 ? "1 region differs" : "\(regions.count) regions differ"
        var lines = ["\(Printable.name(moment)) · tick \(tick) (\(seconds) s) · \(verdict)"]
        lines.append("regions  (x,y w×h  pixels  mean ΔE)" + (regions.isEmpty ? "  none" : ""))
        for region in regions {
            let mark = region.outside ? "  outside" : ""
            lines.append("  \(region.rect)  \(region.pixels)  \(String(format: "%.2f", region.meanDeltaE))\(mark)")
        }
        lines.append("measures" + (differences.isEmpty ? "  the same" : ""))
        for difference in differences { lines.append("  \(difference)") }
        for picture in pictures { lines.append("\(picture.path)  \(picture.line)") }
        return lines.joined(separator: "\n")
    }
}

/// What changed between two scene files in a moment. `compare` takes a renderer that its caller holds and never
/// takes the hold itself.
public enum SceneDiff {
    /// A region's pair is its box grown by this, so what is round the change shows too.
    static let pairMargin = 12
    /// At most this many regions get a pair, the largest.
    static let mostPairs = 3
    /// The box round a region in the outline: yellow, or red for a region outside what was meant.
    static let boxColour = SIMD3<Double>(255, 214, 64), outsideColour = SIMD3<Double>(255, 64, 64)

    /// The boxes of the pixels whose bytes differ; boxes within `join` pixels of each other are one region. The
    /// pixels are grouped by touching (diagonals too) first, then their boxes are joined while two lie at most `join`
    /// pixels apart on both axes. Over the area both rasters share, the largest first (by pixels, then from the top
    /// left).
    public static func regions(_ a: Raster, _ b: Raster, join: Int = 8) -> [DiffRegion] {
        let width = min(a.width, b.width), height = min(a.height, b.height)
        guard width > 0, height > 0 else { return [] }
        var differs = [Bool](repeating: false, count: width * height)
        var any = false
        for y in 0..<height {
            for x in 0..<width {
                let i = 3 * (y * a.width + x), j = 3 * (y * b.width + x)
                if a.rgb[i] != b.rgb[j] || a.rgb[i + 1] != b.rgb[j + 1] || a.rgb[i + 2] != b.rgb[j + 2] {
                    differs[y * width + x] = true
                    any = true
                }
            }
        }
        guard any else { return [] }

        struct Group { var x0, y0, x1, y1: Int, pixels: Int, deltaE: Double }
        func deltaE(_ x: Int, _ y: Int) -> Double {
            let table = Colour.linear
            func lab(_ r: Raster, _ i: Int) -> SIMD3<Double> {
                Colour.lab(linear: SIMD3(table[Int(r.rgb[i])], table[Int(r.rgb[i + 1])], table[Int(r.rgb[i + 2])]))
            }
            let d = lab(a, 3 * (y * a.width + x)) - lab(b, 3 * (y * b.width + x))
            return (d * d).sum().squareRoot()
        }

        // The touching groups, by a flood from each differing pixel not yet in one.
        var groups: [Group] = []
        var seen = [Bool](repeating: false, count: width * height)
        var stack: [Int] = []
        for start in 0..<(width * height) where differs[start] && !seen[start] {
            var group = Group(x0: Int.max, y0: Int.max, x1: -1, y1: -1, pixels: 0, deltaE: 0)
            seen[start] = true
            stack.append(start)
            while let i = stack.popLast() {
                let x = i % width, y = i / width
                group.x0 = min(group.x0, x)
                group.y0 = min(group.y0, y)
                group.x1 = max(group.x1, x)
                group.y1 = max(group.y1, y)
                group.pixels += 1
                group.deltaE += deltaE(x, y)
                for ny in max(y - 1, 0)...min(y + 1, height - 1) {
                    for nx in max(x - 1, 0)...min(x + 1, width - 1) {
                        let n = ny * width + nx
                        if differs[n] && !seen[n] {
                            seen[n] = true
                            stack.append(n)
                        }
                    }
                }
            }
            groups.append(group)
        }

        // Boxes at most `join` pixels apart on both axes are one region, until no two are.
        func near(_ p: Group, _ q: Group) -> Bool {
            let gapX = max(0, q.x0 - p.x1 - 1, p.x0 - q.x1 - 1)
            let gapY = max(0, q.y0 - p.y1 - 1, p.y0 - q.y1 - 1)
            return gapX <= join && gapY <= join
        }
        var joined = true
        while joined {
            joined = false
            var i = 0
            while i < groups.count {
                var j = i + 1
                while j < groups.count {
                    if near(groups[i], groups[j]) {
                        let q = groups.remove(at: j)
                        groups[i].x0 = min(groups[i].x0, q.x0)
                        groups[i].y0 = min(groups[i].y0, q.y0)
                        groups[i].x1 = max(groups[i].x1, q.x1)
                        groups[i].y1 = max(groups[i].y1, q.y1)
                        groups[i].pixels += q.pixels
                        groups[i].deltaE += q.deltaE
                        joined = true
                    } else {
                        j += 1
                    }
                }
                i += 1
            }
        }

        return groups.map { group in
            DiffRegion(
                rect: PixelRect(x: group.x0, y: group.y0, w: group.x1 - group.x0 + 1, h: group.y1 - group.y0 + 1),
                pixels: group.pixels, meanDeltaE: group.deltaE / Double(group.pixels))
        }.sorted { p, q in
            if p.pixels != q.pixels { return p.pixels > q.pixels }
            if p.rect.y != q.rect.y { return p.rect.y < q.rect.y }
            return p.rect.x < q.rect.x
        }
    }

    /// The moment run in `a` and in `b` (with `changeB` applied to its doc) to the tick `look` would run it to, or to
    /// exactly `tick` when it is given, an odd one too, both from `moment.source`, so a reference's and the sheet's moments compare too. It writes `before.png`,
    /// `after.png`, `outline.png` (the after frame with a box round each region) and a `pair-<n>.png` for each of the
    /// largest regions, and measures both runs to say where they differ. A region is `outside` when its box does not
    /// lie wholly within `inside` as the first scene has it at the tick.
    public static func compare(
        a: URL, b: URL, moment: ResolvedMoment, size: (width: Int, height: Int)? = nil, time: Double? = nil,
        tick asked: Int? = nil, inside: Moment.Region?, renderer: SceneRenderer, out: URL,
        changeB: ((inout SceneDoc) -> Void)? = nil
    ) throws -> DiffReport {
        // A start whose place the second scene lacks is said as that, before either is run.
        if let place = moment.moment.start?.place {
            var docB = try Shot.doc(try Shot.sceneFile(b))
            changeB?(&docB)
            guard docB.places[place] != nil else {
                throw StudioError("the start's place \(Printable.name(place)) is not in \(b.path)")
            }
        }
        let seconds = Pictures.seconds(of: moment, time: time)
        let before = try StudioRun(file: a, source: moment.source, size: size, renderer: renderer)
        try Studio.advance(before, tick: asked, seconds: seconds)
        let after = try StudioRun(file: b, source: moment.source, size: size, renderer: renderer, change: changeB)
        try Studio.advance(after, tick: asked, seconds: seconds)
        guard (before.width, before.height) == (after.width, after.height) else {
            throw StudioError(
                "the two runs are \(before.width) × \(before.height) and \(after.width) × \(after.height): a diff needs one size")
        }
        guard max(before.width, before.height) <= Pictures.longestSide else {
            throw StudioError(
                "the whole frame is \(before.width) × \(before.height) px, over the \(Pictures.longestSide) px a picture "
                    + "has at most a side: give a smaller --size")
        }
        guard let tick = before.ticks.last?.tick else { throw StudioRunError("the run has no tick yet") }
        let frameA = try before.frame(), frameB = try after.frame()

        var regions = Self.regions(frameA, frameB)
        if let inside {
            let meant = try Pictures.rect(of: inside, run: before, last: Pictures.lastSeen(before))
            for k in regions.indices {
                let r = regions[k].rect
                regions[k].outside = !(r.x >= meant.x && r.y >= meant.y && r.maxX <= meant.maxX && r.maxY <= meant.maxY)
            }
        }

        // The pictures.
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let whole = PixelRect(x: 0, y: 0, w: before.width, h: before.height)
        let hiddenBefore = before.manBox() == nil ? [tick] : []
        let hiddenAfter = after.manBox() == nil ? [tick] : []
        let staged = moment.moment.start != nil
        func picture(_ name: String, _ kind: String, _ rect: PixelRect?, _ scale: Int, hidden: [Int], _ note: String) -> Picture {
            Picture(
                path: out.appendingPathComponent(name).path, kind: kind, moment: moment.moment.name, ticks: [tick],
                hiddenTicks: hidden, rect: rect, scale: scale, staged: staged,
                line: Pictures.line(moment.moment, ticks: [tick], rect: rect ?? whole, scale: scale) + " · " + note)
        }
        var pictures: [Picture] = []
        try frameA.write(out.appendingPathComponent("before.png"))
        pictures.append(picture("before.png", "whole", nil, 1, hidden: hiddenBefore, "before"))
        try frameB.write(out.appendingPathComponent("after.png"))
        pictures.append(picture("after.png", "whole", nil, 1, hidden: hiddenAfter, "after"))

        try Self.outlined(frameB, regions).write(out.appendingPathComponent("outline.png"))
        let boxes = regions.isEmpty ? "no region" : "\(regions.count) region\(regions.count == 1 ? "" : "s") boxed"
        pictures.append(picture("outline.png", "outline", nil, 1, hidden: hiddenAfter, "after, \(boxes)"))

        let hiddenEither = (hiddenBefore.isEmpty && hiddenAfter.isEmpty) ? [] : [tick]
        for (n, region) in regions.prefix(mostPairs).enumerated() {
            let rect = Self.pairRect(region, width: before.width, height: before.height)
            let (pair, scale, across) = try Self.pair(frameA, frameB, rect: rect)
            let name = "pair-\(n + 1).png"
            try pair.write(out.appendingPathComponent(name))
            let note = (across ? "before left, after right" : "before above, after below")
                + " · \(region.pixels) px differ, mean ΔE "
                + String(format: "%.2f", region.meanDeltaE) + (region.outside ? " · outside" : "")
            pictures.append(picture(name, "pair", rect, scale, hidden: hiddenEither, note))
        }

        // The measures of both runs, and where they differ.
        let measuredA = try MotionMeasures.report(moment: moment, file: a, size: size, options: MeasureOptions(), renderer: renderer)
        let measuredB = try MotionMeasures.report(
            moment: moment, file: b, size: size, options: MeasureOptions(), renderer: renderer, change: changeB)
        let differences = Self.differences(measuredA, measuredB)

        return DiffReport(
            moment: moment.moment.name, tick: tick, same: regions.isEmpty && differences.isEmpty, regions: regions,
            differences: differences, pictures: pictures)
    }

    /// The frame with a box round each region: yellow, or red for one outside what was meant.
    static func outlined(_ frame: Raster, _ regions: [DiffRegion]) -> Raster {
        var outlined = frame
        for region in regions {
            Pictures.outline(&outlined, region.rect.grown(1), region.outside ? outsideColour : boxColour)
        }
        return outlined
    }

    /// The part of a width × height frame a region's pair shows: its box grown by `pairMargin`.
    static func pairRect(_ region: DiffRegion, width: Int, height: Int) -> PixelRect {
        region.rect.grown(pairMargin).clipped(width, height)
    }

    /// The rectangle of two frames side by side, before on the left and after on the right with two pixels of the
    /// ground between them, magnified by the largest scale at which the two fit. A rectangle too wide for that,
    /// as a whole frame at full size is, is shown one above the other instead (`across` false), before on top.
    static func pair(_ a: Raster, _ b: Raster, rect: PixelRect) throws -> (picture: Raster, scale: Int, across: Bool) {
        let gap = 2
        if let scale = try? Pictures.scale(for: rect, columns: 2) {
            let left = a.cropped(rect).magnified(scale), right = b.cropped(rect).magnified(scale)
            var pair = Raster(width: left.width + gap + right.width, height: left.height, fill: Pictures.ground)
            pair.paste(left, x: 0, y: 0)
            pair.paste(right, x: left.width + gap, y: 0)
            return (pair, scale, true)
        }
        guard let scale = stride(from: Pictures.largestScale, through: 1, by: -1).first(where: {
            max(rect.w * $0, 2 * rect.h * $0 + gap) <= Pictures.longestSide
        }) else {
            throw StudioError(
                "two \(rect.w) × \(rect.h) regions fit \(Pictures.longestSide) px neither side by side nor one above the other")
        }
        let top = a.cropped(rect).magnified(scale), bottom = b.cropped(rect).magnified(scale)
        var pair = Raster(width: top.width, height: top.height + gap + bottom.height, fill: Pictures.ground)
        pair.paste(top, x: 0, y: 0)
        pair.paste(bottom, x: 0, y: top.height + gap)
        return (pair, scale, false)
    }

    /// Where two reports differ: the routes (`MotionMeasures.routeDifferences`), a line for each layer whose cadence
    /// (the declared one or the modal ticks between its redraws) is not the same in both or that only one has, and
    /// one for each item in both whose steps are even in one and not in the other.
    static func differences(_ a: MotionReport, _ b: MotionReport) -> [String] {
        var lines = MotionMeasures.routeDifferences(a.route, b.route)
        func every(_ row: LayerRow) -> String {
            "cadence \(row.cadence), redrawn every \(row.modalTicks.map(String.init) ?? "-") ticks"
        }
        for row in a.layers {
            guard let other = b.layers.first(where: { $0.name == row.name }) else {
                lines.append("layer \(Printable.name(row.name)): only in the first scene")
                continue
            }
            if row.cadence != other.cadence || row.modalTicks != other.modalTicks {
                lines.append("layer \(Printable.name(row.name)): \(every(row)) against \(every(other))")
            }
        }
        for row in b.layers where !a.layers.contains(where: { $0.name == row.name }) {
            lines.append("layer \(Printable.name(row.name)): only in the second scene")
        }
        func even(_ e: Bool) -> String { e ? "even" : "uneven" }
        for row in a.items {
            guard let other = b.items.first(where: { $0.item == row.item }), row.even != other.even else { continue }
            lines.append(
                "item \(MotionMeasures.printable(item: row.item)): steps \(even(row.even)) against \(even(other.even))")
        }
        return lines
    }
}
