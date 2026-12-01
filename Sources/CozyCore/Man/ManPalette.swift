import Foundation

/// The colours of the man, his klump and the garden's mushrooms as the sky gives them. His cap is a piece of the sky:
/// pink at dawn, light blue by day, lavender at dusk and a starry night. Colours are 0xRRGGBBAA with straight (not
/// premultiplied) alpha, the order the figure shader reads (see `DocScene.manPalette`). Index 0 is transparent; the
/// rest follow `ManSprites.Index`, and the garden's `ThingSprites.Index`.
public enum ManPalette {
    private typealias RGB = SIMD3<Double>

    private static func hex(_ c: UInt32) -> RGB {
        RGB(Double(c >> 16 & 0xFF), Double(c >> 8 & 0xFF), Double(c & 0xFF))
    }

    private static func pack(_ c: RGB, alpha: UInt32 = 0xFF) -> UInt32 {
        func byte(_ x: Double) -> UInt32 { UInt32(min(max(x.rounded(), 0), 255)) }
        return byte(c.x) << 24 | byte(c.y) << 16 | byte(c.z) << 8 | alpha
    }

    private static func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { a + (b - a) * t }

    // MARK: The man

    /// The appendix's day and night, and what dawn and dusk give (only the cap's base and the spots).
    private static let day = ManColors(
        outline: hex(0x1D2550), cap: [hex(0x5D93D8), hex(0x86B8F2), hex(0xB8D8FB)], spot: hex(0xFFFFFF),
        brightSpot: hex(0xFFFFFF), spotShadow: hex(0xDBE9FB), face: [hex(0x0E1128), hex(0x161A38), hex(0x262D5A)],
        eye: hex(0xFFFFFF), body: [hex(0x3A56A0), hex(0x4F6FC0), hex(0x7593DE)])
    private static let night = ManColors(
        outline: hex(0x0F1430), cap: [hex(0x18214E), hex(0x23306E), hex(0x34438C)], spot: hex(0xFFE866),
        brightSpot: hex(0xFFF6B0), spotShadow: hex(0xC9B84A), face: [hex(0x090B1C), hex(0x0F1230), hex(0x1D2350)],
        eye: hex(0xFFE866), body: [hex(0x28366C), hex(0x34478C), hex(0x4D62AA)])
    private static let dawnCap = hex(0xE9A8C8), dawnSpot = hex(0xFFF0F6)
    private static let duskCap = hex(0xB79AE0), duskSpot = hex(0xFFD6EC)

    private struct ManColors {
        var outline: RGB
        var cap: [RGB]
        var spot: RGB
        /// The spot colour of star group 1, the group with the cap's largest spot: at night the appendix's lightest
        /// spot colour `#fff6b0`, the brightest star; otherwise `spot`.
        var brightSpot: RGB
        var spotShadow: RGB
        var face: [RGB]
        var eye: RGB
        var body: [RGB]

        /// The 16 entries in the order of `ManSprites.Index`; entry 0 is a placeholder for the transparent one.
        var entries: [RGB] {
            [.zero, outline, cap[0], cap[1], cap[2], spot, brightSpot, spot, spotShadow, face[0], face[1], face[2],
                eye, body[0], body[1], body[2]]
        }
    }

    /// The twilight: the cap and spots of dawn or dusk, the cap's shadow and hi its base mixed 30 % toward the day's
    /// shadow and hi, white eyes, and the rest (spot shadow, face, body, outline) 72 % of the way from the night to the
    /// day, so he reads lighter and bluer than half and half.
    private static func twilight(rising: Bool) -> [RGB] {
        let base = rising ? dawnCap : duskCap, toDay = 0.72
        let c = ManColors(
            outline: mix(night.outline, day.outline, toDay),
            cap: [mix(base, day.cap[0], 0.3), base, mix(base, day.cap[2], 0.3)],
            spot: rising ? dawnSpot : duskSpot, brightSpot: rising ? dawnSpot : duskSpot,
            spotShadow: mix(night.spotShadow, day.spotShadow, toDay),
            face: zip(night.face, day.face).map { mix($0, $1, toDay) }, eye: day.eye,
            body: zip(night.body, day.body).map { mix($0, $1, toDay) })
        return c.entries
    }

    /// The sun's elevations, in degrees: night holds at and below the first, the twilight between the second and the
    /// third, day at and above the fourth, linear between.
    private static let nightBelow = -12.0, twilightFrom = -4.0, twilightTo = 4.0, dayAbove = 10.0

    /// The man's colours at the sun's elevation and azimuth: his 16, and after them the five inks of what shows in
    /// and on his cap (`capInks`). A rising sun (azimuth below 180) uses the dawn colours, a setting one the dusk
    /// colours.
    public static func man(elevation: Double, azimuth: Double) -> [UInt32] {
        let twilight = twilight(rising: azimuth < 180)
        let blended: [RGB]
        if elevation <= nightBelow {
            blended = night.entries
        } else if elevation < twilightFrom {
            let t = (elevation - nightBelow) / (twilightFrom - nightBelow)
            blended = zip(night.entries, twilight).map { mix($0, $1, t) }
        } else if elevation <= twilightTo {
            blended = twilight
        } else if elevation < dayAbove {
            let t = (elevation - twilightTo) / (dayAbove - twilightTo)
            blended = zip(twilight, day.entries).map { mix($0, $1, t) }
        } else {
            blended = day.entries
        }
        return [0] + blended.dropFirst().map { pack($0) } + capInks(elevation: elevation) + skiInks(elevation: elevation)
    }

    // MARK: The cap's inks

    /// The five inks of `CapEffects.Ink`, which follow his 16: a drop of the rain and a drop fading, the shooting
    /// star, the aurora and the comet. They go dark with the sun by the same weight as his night (0 at -12 and
    /// below, 1 at +10 and above). The drops are the weather's splash, `#e2ecff`, partly clear as it is there (its
    /// first two ticks' 0.75 and 0.6 as one ink, its last tick's 0.32), and 62 % as strong at night, as the rain
    /// is. The sky's three cover the cap, each a light mixed over the cap's own colour of the hour, so they are
    /// dimmer on the night's dark cap: the star's white, the aurora's green and the comet's pale blue.
    static func capInks(elevation: Double) -> [UInt32] {
        let t = min(max((elevation - nightBelow) / (dayAbove - nightBelow), 0), 1)
        let cap = mix(night.cap[1], day.cap[1], t)
        let strength = 0.62 + 0.38 * t
        func alpha(_ a: Double) -> UInt32 { UInt32((a * strength * 255).rounded()) }
        let splash = hex(0xE2ECFF)
        return [
            pack(splash, alpha: alpha(0.68)), pack(splash, alpha: alpha(0.32)),
            pack(mix(cap, hex(0xFFFFFF), CapEffects.starStrength)),
            pack(mix(cap, hex(0x6FE8B0), 0.5)),
            pack(mix(cap, hex(0xE4ECFF), CapEffects.cometStrength)),
        ]
    }

    // MARK: The skis

    /// The skis' base colour by day: their own, so they stand apart from his blue legs.
    private static let skiDay = hex(0xD8443A)

    /// The three inks of the skis under his feet (`ManSprites.Index.ski`), after the cap's five: shadow, base and
    /// light. They go dark with the sun by the same weight as his night, 55 % of the way to his night's outline at
    /// night, as a coloured thing in the dark does.
    static func skiInks(elevation: Double) -> [UInt32] {
        let t = min(max((elevation - nightBelow) / (dayAbove - nightBelow), 0), 1)
        let base = mix(mix(skiDay, night.outline, 0.55), skiDay, t)
        return [pack(mix(base, night.outline, 0.35)), pack(base), pack(mix(base, hex(0xFFFFFF), 0.3))]
    }

    // MARK: The klump

    /// The klump's 10 colours. He is the same by day and night except for his outline, stem and ball, which darken
    /// or brighten with the night as the appendix says; those follow the same weight as the man's night (0 at -12 and
    /// below, 1 at +10 and above). The glow is `#7fe07a` at alpha 0x4C, straight alpha.
    public static func klump(elevation: Double) -> [UInt32] {
        let t = min(max((elevation - nightBelow) / (dayAbove - nightBelow), 0), 1)
        func pair(_ night: UInt32, _ day: UInt32) -> UInt32 { pack(mix(hex(night), hex(day), t)) }
        return [
            0, pair(0x245A32, 0x2A6A3A),
            pack(hex(0x4FB04F)), pack(hex(0x7FE07A)), pack(hex(0xC4F7B0)),
            pack(hex(0x1C3A2A)), pair(0x245A32, 0x2A6A3A), pair(0xE6FF9A, 0xD6FF8A), pack(hex(0xEFFFF0)),
            pack(hex(0x7FE07A), alpha: 0x4C),
        ]
    }

    // MARK: The garden

    /// The mushrooms' 8 colours, in the order of `ThingSprites.Index`: clear, the stem, the cap's underside, the
    /// spots, and the four caps, by day `#e9a8c8`, `#b79ae0`, `#86b8f2` and `#f2e6c8`. They go dark with the sun as
    /// the man's do, by the same weight as his night (0 at -12 and below, 1 at +10 and above): at night every colour
    /// is 60 % of the way to his night's outline.
    ///
    /// With `sparks` a ninth follows them, at `ThingSprites.Index.spark`: the spark of his conjuring, white by day
    /// and the yellow of his cap's stars at night, `#ffe866`, by the same weight. It does not go dark: it is a
    /// light. A garden has it only while sparks show, so a garden that stands has the eight colours it had.
    public static func garden(elevation: Double, sparks: Bool = false) -> [UInt32] {
        let t = min(max((elevation - nightBelow) / (dayAbove - nightBelow), 0), 1)
        let day = [0xF4EEDF, 0xCFC4B0, 0xFFFFFF, 0xE9A8C8, 0xB79AE0, 0x86B8F2, 0xF2E6C8].map { hex($0) }
        let mushrooms: [UInt32] = [0] + day.enumerated().map { k, colour -> UInt32 in
            var dark = mix(colour, night.outline, 0.6)
            // What glows goes toward the glow's green as far as its strength says, in the dark only.
            if let strength = gardenGlow.strength(entry: k + 1) { dark = mix(dark, hex(glowGreen), strength) }
            return pack(mix(dark, colour, t))
        }
        return sparks ? mushrooms + [pack(mix(hex(sparkNight), hex(sparkDay), t))] : mushrooms
    }

    /// The spark's colour by day and at night.
    static let sparkDay: UInt32 = 0xFFFFFF, sparkNight: UInt32 = 0xFFE866

    /// What of a mushroom glows in the dark, as paint that took up the day's light does: it comes on as the sun
    /// goes, with the palette's own slide into night. Dim on purpose: the lantern is what may draw the eye.
    enum GardenGlow {
        /// Nothing: the garden only goes dark.
        case none
        /// The whole cap, dimly.
        case caps
        /// The cap's underside and the stem, as a mushroom that glows does from its gills; the cap stays dark over
        /// the light.
        case gills

        /// How far a palette entry goes toward the glow's green at night, or nil for one that does not glow.
        func strength(entry: Int) -> Double? {
            let stem = Int(ThingSprites.Index.stem), under = Int(ThingSprites.Index.under)
            switch self {
            case .none: return nil
            case .caps: return entry >= Int(ThingSprites.Index.cap) ? 0.45 : nil
            case .gills: return entry == stem || entry == under ? 0.6 : nil
            }
        }
    }
    static let gardenGlow = GardenGlow.gills
    static let glowGreen: UInt32 = 0x58C890

    // MARK: Twinkle

    /// The night's stars twinkle: once a second one of the three spot groups, chosen by a seeded hash of the second,
    /// is dimmed to 35 % of the way from the star colour to the cap's. Only at night (elevation at or below -6) and
    /// only while the scene moves; otherwise the colours come back unchanged.
    public static func twinkled(_ colors: [UInt32], second: Int, elevation: Double, moving: Bool) -> [UInt32] {
        let cap = Int(ManSprites.Index.cap)
        guard moving, elevation <= -6, colors.count > cap else { return colors }
        let group = Int(hash(UInt64(bitPattern: Int64(second))) % 3)
        let index = Int(ManSprites.Index.spots.lowerBound) + group
        var out = colors
        let star = colors[index], base = colors[cap]
        func channel(_ shift: UInt32) -> UInt32 {
            let a = Double(star >> shift & 0xFF), b = Double(base >> shift & 0xFF)
            return UInt32((a + (b - a) * 0.35).rounded())
        }
        out[index] = channel(24) << 24 | channel(16) << 16 | channel(8) << 8 | (star & 0xFF)
        return out
    }

    /// SplitMix64 of the second and a fixed seed, so a second always twinkles the same group.
    private static func hash(_ x: UInt64) -> UInt64 {
        var z = (x &+ 3) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
