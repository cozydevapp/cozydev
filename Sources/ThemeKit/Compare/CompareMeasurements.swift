import Foundation

/// How far a row can be trusted beyond its numbers.
public enum Reliability: String, Codable {
    /// Both values are layout figures (a doc's anchor, solar-clawd's formula), set beside each other, not measured.
    case layout
    /// The two samples are not the same thing on both sides (another structure, another place).
    case unlike
    /// A value no working detection gives: under half a point, or a ratio between the sides far from the layouts'.
    case implausible
}

/// One measurement of one part on both sides, in points unless its unit says otherwise.
public struct MeasureRow: Codable, Equatable {
    public var part: String
    public var name: String
    public var unit: String
    public var cozydev: Double?
    public var solar: Double?
    /// The largest difference called the same.
    public var tolerance: Double
    /// For a ΔE row, `cozydev` holds the ΔE between the two sides' mean colours and `solar` is nil.
    public var isDeltaE = false
    /// The same row's cozydev value in a baseline run.
    public var before: Double?
    /// What the numbers stand for, when the name alone does not say: a colour row's two colours. Kept out of the
    /// name, which a baseline run's rows are matched by.
    public var detail: String?
    /// Why the row cannot be read as a plain finding, and the note that says so.
    public var reliability: Reliability?
    public var note: String?
    /// The row's verdict and status as written out, for readers of measurements.json (`settle`).
    public var status: String?
    public var verdictText: String?

    /// The name with its detail, for a table.
    public var label: String { detail.map { "\(name) (\($0))" } ?? name }

    public init(_ part: String, _ name: String, _ unit: String, cozydev: Double?, solar: Double?, tolerance: Double, isDeltaE: Bool = false) {
        self.part = part
        self.name = name
        self.unit = unit
        self.cozydev = cozydev.flatMap { $0.isFinite ? $0 : nil }
        self.solar = solar.flatMap { $0.isFinite ? $0 : nil }
        self.tolerance = tolerance
        self.isDeltaE = isDeltaE
    }

    /// A row with a side missing: nothing to compare, whatever the other side holds.
    public var notMeasured: Bool { isDeltaE ? cozydev == nil : (cozydev == nil || solar == nil) }

    public var difference: Double? {
        if isDeltaE { return cozydev }
        guard let cozydev, let solar else { return nil }
        return cozydev - solar
    }

    /// Measured on both sides and apart by more than the tolerance.
    public var differs: Bool { !notMeasured && (difference.map { abs($0) > tolerance } ?? false) }

    static func f(_ v: Double) -> String {
        abs(v) >= 100 ? String(format: "%.0f", v) : abs(v) >= 10 ? String(format: "%.1f", v)
            : abs(v) >= 1 || v == 0 ? String(format: "%.2f", v) : String(format: "%.3f", v)
    }

    /// A plain line: not measured and why, or what differs and by how much, or that it is within the tolerance;
    /// led by the row's reliability when it has one.
    public var verdict: String {
        if notMeasured {
            if let note { return "NOT MEASURED: \(note)" }
            if isDeltaE { return "NOT MEASURED" }
            switch (cozydev, solar) {
            case (nil, nil): return "NOT MEASURED: found on neither side"
            case (nil, _): return "NOT MEASURED: not found in cozydev's frame"
            default: return "NOT MEASURED: not found in solar-clawd's frame"
            }
        }
        var plain: String
        if isDeltaE {
            let e = cozydev!
            plain = e > tolerance ? "DIFFERS: the mean colours are ΔE \(Self.f(e)) apart (over \(Self.f(tolerance)))" : "within ΔE \(Self.f(tolerance))"
        } else {
            let (c, s) = (cozydev!, solar!)
            let d = c - s
            if abs(d) <= tolerance {
                plain = "within ±\(Self.f(tolerance)) \(unit)"
            } else {
                let share = abs(s) > 1e-9 ? String(format: " (%+.0f %%)", d / abs(s) * 100) : ""
                plain = "DIFFERS: cozydev's is \(Self.f(abs(d))) \(unit) \(d > 0 ? "more" : "less")\(share) than solar-clawd's"
            }
        }
        switch reliability {
        case .layout?: return "FROM THE LAYOUTS, NOT THE FRAMES: \(plain)"
        case .unlike?: return "UNLIKE SAMPLES: \(plain)"
        case .implausible?: return "IMPLAUSIBLE: \(plain)"
        case nil: return plain
        }
    }

    /// Against a baseline: whether the change moved cozydev toward solar-clawd or away from it.
    public var trend: String? {
        guard let before, let now = cozydev else { return nil }
        let target = isDeltaE ? 0 : solar
        guard let target else { return nil }
        let was = abs(before - target), isNow = abs(now - target)
        let margin = max(tolerance / 4, 1e-6)
        if isNow < was - margin { return "closer" }
        if isNow > was + margin { return "further" }
        return "same"
    }

    /// `status` and `verdictText` filled in from the row, for measurements.json.
    public mutating func settle() {
        status = notMeasured ? "not measured" : differs ? "differs" : "within"
        verdictText = verdict
    }

    /// The row marked with a reliability and its note.
    func marked(_ reliability: Reliability, _ note: String) -> MeasureRow {
        var row = self
        row.reliability = reliability
        row.note = note
        return row
    }
}

/// The per-part measurements of one moment, on both sides' frames at device pixels.
struct PartMeasurer {
    let cozydev: Raster
    let solar: Raster
    let cozydevLab: LabImage
    let solarLab: LabImage
    let mask: PixelMask
    let layout: CompareLayout
    /// Both frames again with the lantern unlit, when the moment lights it: the beam is what differs.
    var unlit: (Raster, Raster)?
    /// The scene's time, for where Lighthouse's man is on his day track.
    var time: Double = 20

    var k: Double { Double(layout.scale) }
    func px(_ pt: Double) -> Int { Int((pt * k).rounded()) }
    func pt(_ px: Double) -> Double { px / k }

    /// Size and place tolerance: 1 pt or 3 %, whichever is more.
    static func size(_ v: Double?) -> Double { max(1, 0.03 * abs(v ?? 0)) }

    /// How far the ratio of the two sides' sizes may stray from the ratio their layouts give before the row is
    /// called implausible: half or twice it.
    static let plausibleSpread = 2.0

    /// Why two sizes cannot both be real, or nil: a size under half a point (a detection that caught a speck), or a
    /// ratio cozydev / solar-clawd more than `plausibleSpread` times off the `expected` ratio of the layouts (for
    /// the lighthouse, Lighthouse's s over solar-clawd's; for the sky, the units).
    static func plausibility(_ c: Double?, _ s: Double?, expected: Double) -> String? {
        guard let c, let s else { return nil }
        if abs(c) < 0.5 || abs(s) < 0.5 {
            return String(format: "a size under half a point (%@ against %@): the detection caught a speck", MeasureRow.f(c), MeasureRow.f(s))
        }
        let ratio = c / s
        guard expected > 0, ratio > 0 else { return nil }
        let off = ratio / expected
        if off > plausibleSpread || off < 1 / plausibleSpread {
            return String(format: "the sides' ratio is %.2f where the layouts give %.2f (allowed half to twice that): most likely a failed detection", ratio, expected)
        }
        return nil
    }

    /// A size row checked against the layouts' ratio.
    static func checked(_ row: MeasureRow, expected: Double) -> MeasureRow {
        guard let why = plausibility(row.cozydev, row.solar, expected: expected) else { return row }
        return row.marked(.implausible, why)
    }

    /// Whether the two men's samples hold the same thing, or the note that says why not: each side's sample is a
    /// box round its man's fishing spot, so they are alike only while both men fish (by day, Lighthouse's day track has
    /// him fishing from 1 to 39 s of its 90) and the spots stand within 8 pt of each other.
    static func manSamplesUnlike(cozydevSpot: SIMD2<Double>, solarSpot: SIMD2<Double>, fishing: Bool) -> String? {
        if !fishing { return "lighthouse's man is not at his fishing spot at this moment (only by day, 1 to 39 s of his 90-s track), so the two boxes need not hold the two men" }
        let apart = abs(cozydevSpot.x - solarSpot.x)
        if apart > 8 { return String(format: "the two men fish %.0f pt apart, so their boxes hold different pixels", apart) }
        return nil
    }

    var unitRatio: Double { layout.unit / layout.solarUnit }
    var sRatio: Double { layout.s / layout.solarS }

    func rows(clouds pick: CloudPick?) -> [MeasureRow] {
        var rows: [MeasureRow] = []
        rows += sun()
        rows += moon()
        rows += clouds(pick)
        rows += sea()
        rows += lighthouse()
        rows += man()
        rows += beam()
        return rows
    }

    // MARK: Sun and moon

    func discs(centres: (SIMD2<Double>?, SIMD2<Double>?), half: Double) -> (Measure.Disc?, Measure.Disc?) {
        func one(_ lab: LabImage, _ c: SIMD2<Double>?) -> Measure.Disc? {
            guard let c else { return nil }
            let area = PointRect(x: c.x - half, y: c.y - half, w: 2 * half, h: 2 * half).pixels(layout.scale)
            return Measure.disc(lab, area: area, mask: mask)
        }
        return (one(cozydevLab, centres.0), one(solarLab, centres.1))
    }

    func sun() -> [MeasureRow] {
        guard layout.sun != nil || layout.solarSun != nil else { return [] }
        let half = 1.9 * 3.4 * max(layout.unit, layout.solarUnit) + 14
        let (c, s) = discs(centres: (layout.sun ?? layout.solarSun, layout.solarSun ?? layout.sun), half: half)
        var rows = discRows("sun", c, s)
        // The glow's screen, in a box beside the disc where its dots are well formed.
        func glowPitch(_ lab: LabImage, _ d: Measure.Disc?) -> Measure.Pitch? {
            guard let d else { return nil }
            let r = d.radius
            let box = PixelRect(x: Int(d.centre.x + 1.1 * r), y: Int(d.centre.y - 0.8 * r), w: Int(1.6 * r), h: Int(1.6 * r))
            return Measure.pitch(lab, area: box, mask: mask, maxLag: Int(8 * k) + 8)
        }
        let pc = glowPitch(cozydevLab, c), ps = glowPitch(solarLab, s)
        rows.append(Self.checked(MeasureRow("sun", "glow screen pitch", "pt", cozydev: pc.map { pt($0.pixels) }, solar: ps.map { pt($0.pixels) },
                               tolerance: max(0.25, 0.05 * pt(ps?.pixels ?? 0))), expected: layout.wholePitch / layout.solarPitch))
        rows.append(MeasureRow("sun", "glow screen angle", "°", cozydev: pc?.angle, solar: ps?.angle, tolerance: 3))
        rows.append(colourRow("sun", "disc colour", c.map(inner), s.map(inner), what: "sun's disc"))
        return rows
    }

    func inner(_ d: Measure.Disc) -> PixelRect {
        let h = 0.5 * d.radius
        return PixelRect(x: Int(d.centre.x - h), y: Int(d.centre.y - h), w: Int(2 * h), h: Int(2 * h))
    }

    func discRows(_ part: String, _ c: Measure.Disc?, _ s: Measure.Disc?) -> [MeasureRow] {
        [
            MeasureRow(part, "centre x", "pt", cozydev: c.map { pt($0.centre.x) }, solar: s.map { pt($0.centre.x) }, tolerance: 1),
            MeasureRow(part, "centre y", "pt", cozydev: c.map { pt($0.centre.y) }, solar: s.map { pt($0.centre.y) }, tolerance: 1),
            Self.checked(MeasureRow(part, "disc radius", "pt", cozydev: c.map { pt($0.radius) }, solar: s.map { pt($0.radius) },
                       tolerance: Self.size(s.map { pt($0.radius) })), expected: unitRatio),
            Self.checked(MeasureRow(part, "glow reach", "pt", cozydev: c.map { pt($0.reach) }, solar: s.map { pt($0.reach) },
                       tolerance: Self.size(s.map { pt($0.reach) })), expected: unitRatio),
        ]
    }

    func moon() -> [MeasureRow] {
        guard let at = layout.moon else { return [] }
        let half = 2 * 3.2 * max(layout.unit, layout.solarUnit) + 14
        let (c, s) = discs(centres: (at, at), half: half)
        var rows = Array(discRows("moon", c, s).prefix(3))
        rows.append(colourRow("moon", "disc colour", c.map(inner), s.map(inner), what: "moon's disc"))
        return rows
    }

    // MARK: Colour

    /// The ΔE between the mean colours of each side's own sample. A side whose sample was not found leaves the row
    /// not measured: the other side's region is never sampled in its place.
    func colourRow(_ part: String, _ name: String, _ a: PixelRect?, _ b: PixelRect?, what: String? = nil) -> MeasureRow {
        guard let a, let b else {
            var row = MeasureRow(part, name, "ΔE", cozydev: nil, solar: nil, tolerance: 3, isDeltaE: true)
            let thing = what ?? part
            row.note = a == nil && b == nil ? "the \(thing) was found on neither side"
                : a == nil ? "the \(thing) was not found in cozydev's frame" : "the \(thing) was not found in solar-clawd's frame"
            return row
        }
        let ca = Measure.meanColour(cozydev, area: a, mask: mask)
        let cb = Measure.meanColour(solar, area: b, mask: mask)
        var row = MeasureRow(part, name, "ΔE", cozydev: Colour.deltaE(ca, cb), solar: nil, tolerance: 3, isDeltaE: true)
        row.detail = "\(Colour.hex(ca)) vs \(Colour.hex(cb))"
        return row
    }

    // MARK: Clouds

    func clouds(_ pick: CloudPick?) -> [MeasureRow] {
        guard let pick else { return [] }
        let c = pick.cozydev, s = pick.solar
        let unlike = pick.same ? nil : "the two frames hold different clouds here, each side's own largest single cloud"
        func middle(_ b: PixelRect?) -> PixelRect? {
            guard let b else { return nil }
            return PixelRect(x: b.x + b.w * 3 / 10, y: b.y + b.h / 4, w: b.w * 2 / 5, h: b.h / 2)
        }
        // The screen's pitch in the cloud's upper band, where the pink plate at 75° is nearly alone: lower down the
        // blue plate at 15° lies over it, and the two together repeat only every second dot (measured on solar-clawd's
        // full-screen cloud: 16.65 px in the middle, 8.16 in the upper band).
        func upper(_ b: PixelRect?) -> PixelRect? {
            guard let b else { return nil }
            return PixelRect(x: b.x + b.w * 3 / 10, y: b.y + b.h * 15 / 100, w: b.w * 2 / 5, h: b.h * 3 / 10)
        }
        let pc = upper(c).flatMap { Measure.pitch(cozydevLab, area: $0, mask: mask, maxLag: Int(8 * k) + 8) }
        let ps = upper(s).flatMap { Measure.pitch(solarLab, area: $0, mask: mask, maxLag: Int(8 * k) + 8) }
        let rows = [
            MeasureRow("cloud", "left edge x", "pt", cozydev: c.map { pt(Double($0.x)) }, solar: s.map { pt(Double($0.x)) }, tolerance: 1),
            MeasureRow("cloud", "top y", "pt", cozydev: c.map { pt(Double($0.y)) }, solar: s.map { pt(Double($0.y)) }, tolerance: 1),
            Self.checked(MeasureRow("cloud", "width", "pt", cozydev: c.map { pt(Double($0.w)) }, solar: s.map { pt(Double($0.w)) },
                       tolerance: Self.size(s.map { pt(Double($0.w)) })), expected: unitRatio),
            Self.checked(MeasureRow("cloud", "height", "pt", cozydev: c.map { pt(Double($0.h)) }, solar: s.map { pt(Double($0.h)) },
                       tolerance: Self.size(s.map { pt(Double($0.h)) })), expected: unitRatio),
            Self.checked(MeasureRow("cloud", "screen pitch (upper band)", "pt", cozydev: pc.map { pt($0.pixels) }, solar: ps.map { pt($0.pixels) },
                       tolerance: max(0.25, 0.05 * pt(ps?.pixels ?? 0))), expected: layout.turnedPitch / layout.solarPitch),
            colourRow("cloud", "body colour", middle(c), middle(s), what: "cloud"),
        ]
        guard let unlike else { return rows }
        return rows.map { $0.notMeasured || $0.reliability != nil ? $0 : $0.marked(.unlike, unlike) }
    }

    // MARK: The sea

    func sea() -> [MeasureRow] {
        let W = layout.width, H = layout.height
        func horizon(_ lab: LabImage, guess: Double) -> Double? {
            Measure.horizon(lab, columns: px(0.66 * W)..<px(0.74 * W), rows: px(guess - 0.1 * H)..<px(guess + 0.1 * H), mask: mask)
                .map { pt(Double($0)) }
        }
        let hc = horizon(cozydevLab, guess: layout.horizonY), hs = horizon(solarLab, guess: layout.solarFoot)
        var rows = [MeasureRow("sea", "horizon y", "pt", cozydev: hc, solar: hs, tolerance: 1)]
        func across(_ image: Raster, _ level: Double?) -> Measure.Fade? {
            guard let level else { return nil }
            let top = px(level + max(1, 0.004 * H)), bottom = max(top + 2, px(level + 0.012 * H))
            return Measure.fadeAcross(image, rows: top..<bottom, columns: px(0.5 * W)..<px(0.79 * W), reference: px(0.2 * W)..<px(0.45 * W), mask: mask)
        }
        func down(_ image: Raster, _ level: Double?) -> Measure.Fade? {
            guard let level else { return nil }
            return Measure.fadeDown(image, columns: px(0.785 * W)..<px(0.8 * W), rows: px(level)..<px(level + 0.12 * H), reference: px(0.2 * W)..<px(0.45 * W), mask: mask)
        }
        let ac = across(cozydev, hc), as_ = across(solar, hs), dc = down(cozydev, hc), ds = down(solar, hs)
        let tolW = max(2, 0.01 * W)
        rows += [
            MeasureRow("sea", "water starts (10 %) x", "pt", cozydev: ac.map { pt($0.low) }, solar: as_.map { pt($0.low) }, tolerance: tolW),
            MeasureRow("sea", "water full (90 %) x", "pt", cozydev: ac.map { pt($0.high) }, solar: as_.map { pt($0.high) }, tolerance: tolW),
            Self.checked(MeasureRow("sea", "full depth (90 %)", "pt", cozydev: dc.flatMap { d in hc.map { pt(d.high) - $0 } },
                       solar: ds.flatMap { d in hs.map { pt(d.high) - $0 } }, tolerance: max(1, 0.003 * H)), expected: 1),
            Self.checked(MeasureRow("sea", "gone at depth (10 %)", "pt", cozydev: dc.flatMap { d in hc.map { pt(d.low) - $0 } },
                       solar: ds.flatMap { d in hs.map { pt(d.low) - $0 } }, tolerance: max(1, 0.003 * H)), expected: 1),
        ]
        func water(_ level: Double?) -> PixelRect? {
            guard let level else { return nil }
            return PointRect(x0: 0.75 * W, y0: level + 1, x1: 0.785 * W, y1: level + 0.015 * H).pixels(layout.scale)
        }
        rows.append(colourRow("sea", "full water colour", water(hc), water(hs), what: "water (its horizon)"))
        return rows
    }

    // MARK: The lighthouse

    /// One side's lighthouse: its middle, its horizon, its deck and its s, in points.
    struct Tower {
        var x, foot, deck, s: Double
    }

    var towers: (Tower, Tower) {
        let lens = layout.places["lens"]?.x ?? (layout.width - 115)
        return (
            Tower(x: lens, foot: layout.horizonY, deck: layout.horizonY - 5 * layout.s, s: layout.s),
            Tower(x: layout.solarX, foot: layout.solarFoot, deck: layout.solarDeck, s: layout.solarS)
        )
    }

    func lighthouse() -> [MeasureRow] {
        let (tc, ts) = towers
        func reference(_ t: Tower) -> Range<Int> { px(t.x - 4.5 * t.s)..<px(t.x - 3 * t.s) }
        // The lighthouse as one shape: the pixels joined to its lantern room, from the room up to the tip and down
        // the tower, within 1.5 s of its middle.
        func shape(_ lab: LabImage, _ t: Tower) -> [(x: Int, y: Int)]? {
            let area = PointRect(x0: t.x - 1.5 * t.s, y0: t.deck - 2 * t.s, x1: t.x + 1.5 * t.s, y1: t.foot - 1).pixels(layout.scale)
            return Measure.component(lab, seed: (px(t.x), px(t.deck - 0.3 * t.s)), slack: px(0.15 * t.s), area: area,
                                     reference: reference(t), mask: mask)?.pixels
        }
        func tip(_ lab: LabImage, _ t: Tower) -> Double? {
            shape(lab, t).flatMap { $0.map(\.y).min() }.map { t.foot - pt(Double($0)) }
        }
        func widest(_ lab: LabImage, _ t: Tower, from: Double, to: Double) -> Double? {
            guard let pixels = shape(lab, t) else { return nil }
            let rows = Dictionary(grouping: pixels.filter { $0.y >= px(from) && $0.y <= px(to) }, by: \.y)
            return rows.values.map { row in row.map(\.x).max()! - row.map(\.x).min()! + 1 }.max().map { pt(Double($0)) }
        }
        func width(_ lab: LabImage, _ t: Tower, up: Double) -> Double? {
            Measure.run(lab, y: px(t.foot - up * t.s), around: px(t.x), slack: 2, reference: reference(t), mask: mask).map { pt(Double($0.width)) }
        }
        let tipC = tip(cozydevLab, tc), tipS = tip(solarLab, ts)
        let layoutNote = "layout, not measured: each side's own figure (Lighthouse's doc, solar-clawd's formula) set beside the other's"
        var rows = [
            Self.checked(MeasureRow("lighthouse-top", "tip above the horizon", "pt", cozydev: tipC, solar: tipS, tolerance: Self.size(tipS)), expected: sRatio),
            Self.checked(MeasureRow("lighthouse-top", "gallery's widest", "pt",
                       cozydev: widest(cozydevLab, tc, from: tc.deck - 0.15 * tc.s, to: tc.deck + 0.1 * tc.s),
                       solar: widest(solarLab, ts, from: ts.deck - 0.15 * ts.s, to: ts.deck + 0.1 * ts.s), tolerance: 1), expected: sRatio),
            MeasureRow("lighthouse-top", "middle from the right edge", "pt", cozydev: layout.width - tc.x, solar: layout.width - ts.x, tolerance: 1)
                .marked(.layout, layoutNote),
        ]
        // The same share of each side's top, but not the same structure: cozydev's is top C (Checkpoint A), a gallery
        // with a railing and a faceted room, solar-clawd's its simpler room, lit or dark. Always unlike.
        rows.append(colourRow("lighthouse-top", "top's colour",
                              PointRect(x0: tc.x - 0.3 * tc.s, y0: tc.deck - 0.6 * tc.s, x1: tc.x + 0.3 * tc.s, y1: tc.deck).pixels(layout.scale),
                              PointRect(x0: ts.x - 0.3 * ts.s, y0: ts.deck - 0.6 * ts.s, x1: ts.x + 0.3 * ts.s, y1: ts.deck).pixels(layout.scale))
            .marked(.unlike, "the same share of each top, but cozydev's is top C (railing and faceted room) and solar-clawd's its plain room, so the pixels are different structures"))
        for up in [1.2, 2.5, 4.0] {
            let wc = width(cozydevLab, tc, up: up), ws = width(solarLab, ts, up: up)
            rows.append(Self.checked(MeasureRow("tower", "width \(up) s up", "pt", cozydev: wc, solar: ws, tolerance: 1), expected: sRatio))
        }
        rows.append(MeasureRow("tower", "body height (5 s)", "pt", cozydev: 5 * tc.s, solar: 5 * ts.s, tolerance: 1).marked(.layout, layoutNote))
        rows.append(colourRow("tower", "body colour",
                              PointRect(x0: tc.x - 0.3 * tc.s, y0: tc.foot - 4.5 * tc.s, x1: tc.x + 0.3 * tc.s, y1: tc.foot - 0.5 * tc.s).pixels(layout.scale),
                              PointRect(x0: ts.x - 0.3 * ts.s, y0: ts.foot - 4.5 * ts.s, x1: ts.x + 0.3 * ts.s, y1: ts.foot - 0.5 * ts.s).pixels(layout.scale)))
        // The rocks: their run along the water's edge, and how high the left one stands.
        func rocks(_ lab: LabImage, _ t: Tower) -> (start: Int, width: Int)? {
            Measure.run(lab, y: px(t.foot) - 2, around: px(t.x - 1.0 * t.s), slack: px(0.3 * t.s), reference: reference(t), mask: mask)
        }
        let rc = rocks(cozydevLab, tc), rs = rocks(solarLab, ts)
        func rockTop(_ lab: LabImage, _ t: Tower) -> Double? {
            Measure.top(lab, columns: px(t.x - 1.0 * t.s)..<px(t.x - 0.75 * t.s), from: px(t.foot) - 1, limit: 3, reference: reference(t), mask: mask)
                .map { t.foot - pt(Double($0)) }
        }
        rows += [
            Self.checked(MeasureRow("island", "rocks' width at the waterline", "pt", cozydev: rc.map { pt(Double($0.width)) }, solar: rs.map { pt(Double($0.width)) },
                       tolerance: Self.size(rs.map { pt(Double($0.width)) })), expected: sRatio),
            Self.checked(MeasureRow("island", "rocks' left end, from the tower's middle", "pt", cozydev: rc.map { tc.x - pt(Double($0.start)) },
                       solar: rs.map { ts.x - pt(Double($0.start)) }, tolerance: Self.size(rs.map { ts.x - pt(Double($0.start)) })), expected: sRatio),
            Self.checked(MeasureRow("island", "left rock's height", "pt", cozydev: rockTop(cozydevLab, tc), solar: rockTop(solarLab, ts), tolerance: 1),
                         expected: sRatio),
        ]
        return rows
    }

    /// Each side's man as a box round his own fishing spot: Lighthouse's `fish` place, and fishingSpot (keeper.ts:81).
    var manSpots: (SIMD2<Double>, SIMD2<Double>) {
        let solarSpot = SIMD2(layout.solarX - 1.6 * layout.solarS, layout.solarFoot)
        return (layout.places["fish"] ?? solarSpot, solarSpot)
    }

    func man() -> [MeasureRow] {
        let (cs, ss) = manSpots
        func box(_ spot: SIMD2<Double>) -> PixelRect {
            PointRect(x0: spot.x - 20, y0: spot.y - 22, x1: spot.x + 20, y1: spot.y + 2).pixels(layout.scale)
        }
        let row = colourRow("man", "colour round his fishing spot", box(cs), box(ss))
        let into = time.truncatingRemainder(dividingBy: 90)
        let fishing = layout.sun != nil && into >= 1 && into < 39
        if let why = Self.manSamplesUnlike(cozydevSpot: cs, solarSpot: ss, fishing: fishing) { return [row.marked(.unlike, why)] }
        return [row]
    }

    // MARK: The beam

    func beam() -> [MeasureRow] {
        guard let unlit, let region = ComparePart.beam.region(layout, cloud: nil) else { return [] }
        let a = region.pixels(layout.scale).clipped(cozydev.width, cozydev.height)
        let (tc, ts) = towers
        // Lit: the pixels the lantern's light changed, by over ΔE 3 against the same frame unlit.
        func lit(_ lab: LabImage, _ dark: LabImage, lantern: Double) -> (area: Double, reach: Double?, edge: Bool) {
            var count = 0, far: Double?, edge = false
            for y in a.y..<a.maxY {
                for x in a.x..<a.maxX where !mask[x, y] && LabImage.distance(lab[x, y], dark[x, y]) > 3 {
                    count += 1
                    let d = abs(pt(Double(x) + 0.5) - lantern)
                    if d > far ?? -1 {
                        far = d
                        edge = x == 0 || x == lab.width - 1
                    }
                }
            }
            return (Double(count) / (k * k), far, edge)
        }
        let c = lit(cozydevLab, LabImage(unlit.0), lantern: tc.x), s = lit(solarLab, LabImage(unlit.1), lantern: ts.x)
        var reach = MeasureRow("beam", "reach from the lantern, either way", "pt", cozydev: c.reach, solar: s.reach, tolerance: Self.size(s.reach))
        if c.edge || s.edge {
            reach.detail = "the light runs out of the window on " + (c.edge && s.edge ? "both sides" : c.edge ? "cozydev's side" : "solar-clawd's side")
        }
        return [
            MeasureRow("beam", "lit area (ΔE over 3 against unlit)", "pt²", cozydev: c.area, solar: s.area, tolerance: max(20, 0.1 * s.area)),
            Self.checked(reach, expected: 1),
        ]
    }
}

/// The cloud the compare looks at: one cloud on each side (a blob no wider than a single cloud gets, six base
/// sizes), the same one where both sides draw it in the same place, and the region round both.
public struct CloudPick: Codable, Equatable {
    public var region: PointRect
    public var cozydev: PixelRect?
    public var solar: PixelRect?
    /// Whether solar-clawd's cloud overlaps cozydev's, so they are the same slot's cloud.
    public var same: Bool
}
