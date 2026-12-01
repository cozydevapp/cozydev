import Foundation

/// What of the sky shows in his cap: a shooting star's way across (0..<1), the aurora's strength, a comet's way across.
public struct CapSky: Equatable, Sendable {
    public var star: Double?
    public var aurora: Double
    public var comet: Double?
    public static let none = CapSky(star: nil, aurora: 0, comet: nil)

    public init(star: Double?, aurora: Double, comet: Double?) {
        self.star = star
        self.aurora = aurora
        self.comet = comet
    }
}

/// His cap is a piece of the sky, so the sky's events show in it and the rain splashes off it: a few pixels drawn
/// on the frame he is shown with, after his face. Everything here is worked out from the sprite, the numbers and
/// the seed alone, so the same tick gives the same pixels in every window, and a tick on which nothing shows gives
/// the sprite back as it came.
public enum CapEffects {
    /// Palette entries added after his 16: 16 a drop, 17 a drop fading, 18 the star, 19 the aurora, 20 the comet.
    public static func inks(elevation: Double) -> [UInt32] { ManPalette.capInks(elevation: elevation) }

    /// The inks' palette indices.
    public enum Ink {
        public static let drop: UInt8 = 16, dropFading: UInt8 = 17, star: UInt8 = 18, aurora: UInt8 = 19
        public static let comet: UInt8 = 20
    }

    /// The cap's pixels are palette indices 2...8.
    public static let cap: ClosedRange<UInt8> = 2...8

    // The looks, each one of two strengths tried on the board; the other is a line away.

    /// How much of the star's light its ink has over the cap's colour: the picked one, and the bright one.
    static let starStrength = 0.6, starStrengthBright = 0.9
    /// How much of the comet's pale light its ink has over the cap's colour: the picked one, and the bright one.
    static let cometStrength = 0.45, cometStrengthBright = 0.75
    /// The share of the cap the aurora lights at strength 1: the picked one, and the wide one.
    static let auroraShare = 0.2, auroraShareWide = 0.4
    /// The aurora's bands are this many pixels apart, lean half a pixel a row, and cross that distance in this
    /// many steps.
    static let auroraPeriod = 9.0, auroraSteps = 18
    /// How far a band sways to either side, in bands, and over how many rows the sway turns once.
    static let auroraSway = 0.1, auroraSwayRows = 6.0
    /// The aurora steps every twelfth tick, twice a second.
    static let auroraStepTicks = 12

    /// His sprite with the effects on it, and where it now starts in his box. `rain` is splashes a point a tick, 0 for
    /// none. Unchanged, the same sprite and origin are returned.
    ///
    /// The sky's three are drawn on cap pixels only. The aurora turns the cap's own colours (not its stars) to its
    /// ink where a band of a slow wave lies, the wave moving on twice a second. The comet is one pixel on the row
    /// under the cap's top with the cap's light behind it, and the star three pixels in a row, on the cap's top
    /// row over its first half and the row under it over the second.
    ///
    /// A drop is the weather's hard splash laid flat, since only one clear row over the cap is near it: each tick
    /// each column of the cap throws one up with the chance `rain`; it is one pixel over the cap's edge there, then
    /// a pixel out to either side, then one further out and fading, a tick each. It is drawn on clear pixels only,
    /// so where an arm or his body lies over the cap nothing splashes, and the sprite grows by the columns and the
    /// row a drop needs, two columns a side and two rows at most.
    public static func apply(
        to sprite: IndexedSprite, origin: (x: Int, y: Int), rain: Double, sky: CapSky, tick: Int, seed: UInt64
    ) -> (sprite: IndexedSprite, origin: (x: Int, y: Int)) {
        let wet = rain.isFinite && rain > 0
        let star = sky.star.flatMap { $0.isFinite && $0 >= 0 && $0 < 1 ? $0 : nil }
        let comet = sky.comet.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        let aurora = sky.aurora.isFinite ? min(max(sky.aurora, 0), 1) : 0
        let width = sprite.width, height = sprite.height
        guard wet || star != nil || comet != nil || aurora > 0, width > 0, height > 0,
            sprite.pixels.count >= width * height
        else { return (sprite, origin) }
        let was = sprite.pixels

        /// The row of the cap's top pixel in a column, or nil for a column without cap.
        func top(_ x: Int) -> Int? {
            (0..<height).first { cap.contains(was[$0 * width + x]) }
        }

        // The sky's three write into a copy, which is made on the first pixel that changes.
        var pixels = was
        var lit = false
        func light(_ x: Int, _ y: Int, _ ink: UInt8) {
            guard x >= 0, x < width, y >= 0, y < height, cap.contains(was[y * width + x]) else { return }
            pixels[y * width + x] = ink
            lit = true
        }

        if aurora > 0 {
            let step = Int((Double(tick) / Double(auroraStepTicks)).rounded(.down))
            let moved = Double(((step % auroraSteps) + auroraSteps) % auroraSteps) / Double(auroraSteps)
            let threshold = cos(Double.pi * auroraShare * (0.5 + 0.5 * aurora))
            for y in 0..<height {
                for x in 0..<width where ManSprites.Index.capShadow...ManSprites.Index.capHi ~= was[y * width + x] {
                    let bx = Double(x + origin.x), by = Double(y + origin.y)
                    // The bands sway a little down the cap, as a curtain does, and the sway moves on with them.
                    let sway = auroraSway * sin(2 * Double.pi * (by / auroraSwayRows + 2 * moved))
                    let across = (bx + 0.5 * by) / auroraPeriod + sway
                    if sin(2 * Double.pi * (across - moved)) > threshold { light(x, y, Ink.aurora) }
                }
            }
        }
        if star != nil || comet != nil,
            let first = (0..<width).first(where: { top($0) != nil }),
            let last = (0..<width).last(where: { top($0) != nil })
        {
            let span = last - first + 1
            /// The cap's pixel in a column on its top row or the one under it; where the cap is one pixel deep, its top.
            func place(_ x: Int, row: Int) -> Int? {
                guard x >= first, x <= last, let y = top(x) else { return nil }
                return y + row < height && cap.contains(was[(y + row) * width + x]) ? y + row : y
            }
            if let comet {
                let x = min(first + Int(comet * Double(span)), last)
                if let y = place(x - 1, row: 1) { light(x - 1, y, ManSprites.Index.capHi) }
                if let y = place(x, row: 1) { light(x, y, Ink.comet) }
            }
            if let star {
                // Its head comes in at the cap's first column and its tail leaves by the last.
                let head = first + Int(star * Double(span + 2))
                for x in (head - 2)...head {
                    if let y = place(x, row: (x - first) * 2 / span) { light(x, y, Ink.star) }
                }
            }
        }

        // The drops: what each of the last three ticks threw up, the oldest furthest out. Nothing is kept for a tick
        // without one.
        var drops: [(x: Int, y: Int, ink: UInt8)] = []
        if wet {
            for x in 0..<width {
                for age in 0..<3 where chance(seed, column: x + origin.x, tick: tick &- age) < rain {
                    guard let y = top(x) else { break }
                    // The first clear row over the cap there, past its outline.
                    func clear(_ row: Int) -> Bool { row < 0 || was[row * width + x] == 0 }
                    let row: Int
                    if clear(y - 1) {
                        row = y - 1
                    } else if was[(y - 1) * width + x] == ManSprites.Index.outline, clear(y - 2) {
                        row = y - 2
                    } else {
                        break
                    }
                    let ink = age == 2 ? Ink.dropFading : Ink.drop
                    for at in age == 0 ? [x] : [x - age, x + age] {
                        let inside = at >= 0 && at < width && row >= 0
                        if !inside || was[row * width + at] == 0 { drops.append((at, row, ink)) }
                    }
                }
            }
        }
        guard !drops.isEmpty else {
            guard lit else { return (sprite, origin) }
            return (IndexedSprite(width: width, height: height, pixels: pixels), origin)
        }

        // Room for the drops that fall outside the sprite: columns on either side and rows on top.
        let left = max(0, -(drops.map(\.x).min() ?? 0)), up = max(0, -(drops.map(\.y).min() ?? 0))
        let right = max(0, (drops.map(\.x).max() ?? 0) - (width - 1))
        let grownWidth = width + left + right, grownHeight = height + up
        var grown = pixels
        if left + right + up > 0 {
            grown = [UInt8](repeating: 0, count: grownWidth * grownHeight)
            for y in 0..<height {
                for x in 0..<width { grown[(y + up) * grownWidth + x + left] = pixels[y * width + x] }
            }
        }
        for drop in drops {
            let i = (drop.y + up) * grownWidth + drop.x + left
            // Where two drops meet the younger shows.
            if grown[i] == 0 || drop.ink < grown[i] { grown[i] = drop.ink }
        }
        return (IndexedSprite(width: grownWidth, height: grownHeight, pixels: grown), (origin.x - left, origin.y - up))
    }

    /// A number in 0..<1 of the seed, a column of his box and a tick (SplitMix64).
    static func chance(_ seed: UInt64, column: Int, tick: Int) -> Double {
        var z = seed &+ UInt64(bitPattern: Int64(column)) &* 0x9E37_79B9_7F4A_7C15
            &+ UInt64(bitPattern: Int64(tick)) &* 0xC2B2_AE3D_27D4_EB4F
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / 9_007_199_254_740_992
    }
}
