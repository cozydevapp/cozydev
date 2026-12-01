import Foundation
import Testing
@testable import CozyCore

@Suite struct ManPaletteTests {
    /// 0xRRGGBB to the palette's 0xRRGGBBAA, opaque.
    static func opaque(_ rgb: UInt32) -> UInt32 { rgb << 8 | 0xFF }

    static func channels(_ c: UInt32) -> [Int] { [Int(c >> 24 & 0xFF), Int(c >> 16 & 0xFF), Int(c >> 8 & 0xFF)] }

    static let cap = Int(ManSprites.Index.cap)
    static let eye = Int(ManSprites.Index.eye)

    @Test func day() {
        let p = ManPalette.man(elevation: 30, azimuth: 120)
        // His 16, the cap's five inks after them, and the skis' three.
        #expect(p.count == 24)
        #expect(Array(p[16..<21]) == CapEffects.inks(elevation: 30))
        #expect(p[0] == 0)
        #expect(p[Self.cap] == Self.opaque(0x86B8F2))
        for i in 5...7 { #expect(p[i] == Self.opaque(0xFFFFFF)) }
        #expect(p[Self.eye] == Self.opaque(0xFFFFFF))
        #expect(p[1] == Self.opaque(0x1D2550))
    }

    @Test func night() {
        let p = ManPalette.man(elevation: -18, azimuth: 300)
        #expect(p[Self.cap] == Self.opaque(0x23306E))
        // Star group 1, with the largest spot, is the brightest star; the other two are yellow.
        #expect(p[5] == Self.opaque(0xFFE866))
        #expect(p[6] == Self.opaque(0xFFF6B0))
        #expect(p[7] == Self.opaque(0xFFE866))
        #expect(p[Self.eye] == Self.opaque(0xFFE866))
        #expect(p[1] == Self.opaque(0x0F1430))
        #expect(p[8] == Self.opaque(0xC9B84A))
    }

    @Test func dawn() {
        let p = ManPalette.man(elevation: 0, azimuth: 90)
        #expect(p[Self.cap] == Self.opaque(0xE9A8C8))
        #expect(p[5] == Self.opaque(0xFFF0F6))
        #expect(p[Self.eye] == Self.opaque(0xFFFFFF))
    }

    @Test func dusk() {
        let p = ManPalette.man(elevation: 0, azimuth: 270)
        #expect(p[Self.cap] == Self.opaque(0xB79AE0))
        #expect(p[5] == Self.opaque(0xFFD6EC))
    }

    @Test func twilightShadowAndHiAreThirtyPercentTowardDay() {
        let p = ManPalette.man(elevation: 0, azimuth: 90)
        // 233 + (93 - 233) * 0.3 = 191, 233 + (184 - 233) * 0.3 = 218.3
        #expect(Self.channels(p[2])[0] == 191)
        #expect(Self.channels(p[4])[0] == 218)
    }

    @Test func between() {
        let dawn = Self.channels(ManPalette.man(elevation: 0, azimuth: 90)[Self.cap])
        let day = Self.channels(ManPalette.man(elevation: 30, azimuth: 90)[Self.cap])
        let mid = Self.channels(ManPalette.man(elevation: 5, azimuth: 90)[Self.cap])
        for k in 0..<3 {
            #expect(mid[k] >= min(dawn[k], day[k]) && mid[k] <= max(dawn[k], day[k]))
        }
        #expect(mid != dawn && mid != day)
    }

    @Test func polarDay() {
        let day = ManPalette.man(elevation: 20, azimuth: 0)
        #expect(day == ManPalette.man(elevation: 20, azimuth: 90))
        #expect(day == ManPalette.man(elevation: 20, azimuth: 270))
        #expect(day[Self.cap] == Self.opaque(0x86B8F2))
    }

    @Test func nightHoldsBelowTheLastStop() {
        #expect(ManPalette.man(elevation: -12, azimuth: 90) == ManPalette.man(elevation: -40, azimuth: 270))
        #expect(ManPalette.man(elevation: 10, azimuth: 90) == ManPalette.man(elevation: 60, azimuth: 270))
    }

    @Test func twinkleOnlyAtNightAndMoving() {
        let night = ManPalette.man(elevation: -18, azimuth: 300)
        let dusk = ManPalette.man(elevation: -2, azimuth: 300)
        #expect(ManPalette.twinkled(dusk, second: 3, elevation: -2, moving: true) == dusk)
        #expect(ManPalette.twinkled(night, second: 3, elevation: -18, moving: false) == night)
        var seen = Set<Int>()
        for second in 0..<60 {
            let t = ManPalette.twinkled(night, second: second, elevation: -18, moving: true)
            let changed = (0..<16).filter { t[$0] != night[$0] }
            #expect(changed.count == 1 && (5...7).contains(changed[0]))
            seen.insert(changed[0])
            #expect(t == ManPalette.twinkled(night, second: second, elevation: -18, moving: true))
        }
        #expect(seen == [5, 6, 7])
    }

    @Test func twinkleDimsToThirtyFivePercentTowardTheCap() {
        let night = ManPalette.man(elevation: -18, azimuth: 300)
        let t = ManPalette.twinkled(night, second: 0, elevation: -18, moving: true)
        let i = (5...7).first { t[$0] != night[$0] }!
        // 0xFF + (0x23 - 0xFF) * 0.35 = 178.2
        #expect(Self.channels(t[i])[0] == 178)
    }

    @Test func twilightRestIsSeventyTwoPercentTowardDay() {
        let p = ManPalette.man(elevation: 0, azimuth: 90)
        // The outline: 0x0F + (0x1D - 0x0F) * 0.72 = 25.08, 0x14 + (0x25 - 0x14) * 0.72 = 32.24, 0x30 + (0x50 - 0x30) * 0.72 = 71.04
        #expect(Self.channels(p[1]) == [25, 32, 71])
    }

    @Test func klumpSameDayAndNightExceptItsOutline() {
        let day = ManPalette.klump(elevation: 30), night = ManPalette.klump(elevation: -18)
        #expect(day.count == 10)
        #expect(day[0] == 0)
        #expect(day[1] == Self.opaque(0x2A6A3A))
        #expect(night[1] == Self.opaque(0x245A32))
        for i in [2, 3, 4, 5, 8] { #expect(day[i] == night[i]) }
        #expect(day[3] == Self.opaque(0x7FE07A))
        #expect(day[9] == 0x7FE07A4C)
    }

    /// Hue in degrees and saturation of an 0xRRGGBBAA colour.
    static func hueSaturation(_ c: UInt32) -> (Double, Double) {
        let ch = channels(c).map { Double($0) / 255 }
        let mx = ch.max()!, mn = ch.min()!, d = mx - mn
        guard d > 0 else { return (0, 0) }
        var h: Double
        if mx == ch[0] { h = (ch[1] - ch[2]) / d } else if mx == ch[1] { h = 2 + (ch[2] - ch[0]) / d } else { h = 4 + (ch[0] - ch[1]) / d }
        h = (h * 60).truncatingRemainder(dividingBy: 360)
        if h < 0 { h += 360 }
        return (h, mx == 0 ? 0 : d / mx)
    }

    @Test func noOrange() {
        for e in -30...60 {
            for azimuth in [90.0, 270.0] {
                let man = ManPalette.man(elevation: Double(e), azimuth: azimuth)
                var all = man
                for second in 0..<3 { all += ManPalette.twinkled(man, second: second, elevation: Double(e), moving: true) }
                for (i, c) in all.enumerated() where c & 0xFF != 0 && !(c == 0) {
                    let (h, s) = Self.hueSaturation(c)
                    #expect(!(h >= 15 && h <= 45 && s > 0.5), "elevation \(e) azimuth \(azimuth) entry \(i % 16)")
                }
            }
            for c in ManPalette.klump(elevation: Double(e)).dropFirst() {
                let (h, s) = Self.hueSaturation(c)
                #expect(!(h >= 15 && h <= 45 && s > 0.5), "klump elevation \(e)")
            }
            for c in ManPalette.garden(elevation: Double(e)).dropFirst() {
                let (h, s) = Self.hueSaturation(c)
                #expect(!(h >= 15 && h <= 45 && s > 0.5), "garden elevation \(e)")
            }
        }
    }

    @Test func theGardensPaletteGoesDarkAtNight() {
        let day = ManPalette.garden(elevation: 30), night = ManPalette.garden(elevation: -20)
        #expect(day.count == 8 && night.count == 8)
        #expect(day[0] == 0 && night[0] == 0)
        // The four caps by day, from `ThingSprites.Index.cap` on.
        let cap = Int(ThingSprites.Index.cap)
        #expect(Array(day[cap...]) == [0xE9A8C8, 0xB79AE0, 0x86B8F2, 0xF2E6C8].map(Self.opaque))
        // Every colour is opaque, and darker at night in every channel.
        for i in 1..<8 {
            #expect(day[i] & 0xFF == 0xFF && night[i] & 0xFF == 0xFF)
            let d = Self.channels(day[i]), n = Self.channels(night[i])
            #expect(zip(n, d).allSatisfy { $0 < $1 }, "entry \(i): \(n) against \(d)")
        }
        // In the dark the stem and the cap's underside glow green from under the cap, and the caps do not: each of
        // the two is greener than it is red or blue there, and by day neither is.
        for i in [Int(ThingSprites.Index.stem), Int(ThingSprites.Index.under)] {
            let d = Self.channels(day[i]), n = Self.channels(night[i])
            #expect(n[1] > n[0] && n[1] > n[2], "entry \(i) by night: \(n)")
            #expect(!(d[1] > d[0] && d[1] > d[2]), "entry \(i) by day: \(d)")
        }
        for i in cap..<8 {
            let n = Self.channels(night[i])
            #expect(!(n[1] > n[0] && n[1] > n[2]), "cap \(i) by night: \(n)")
        }
        // It follows the sun as the man's does: the night holds below -12 and the day above 10.
        #expect(ManPalette.garden(elevation: -12) == night && ManPalette.garden(elevation: 10) == day)
        let dusk = Self.channels(ManPalette.garden(elevation: 0)[cap])
        #expect(dusk[0] < Self.channels(day[cap])[0] && dusk[0] > Self.channels(night[cap])[0])
    }

    @Test func theSparkIsWhiteByDayAndYellowAtNight() {
        // With sparks the garden's palette has a ninth entry, at `ThingSprites.Index.spark`, after the eight it
        // always has, which stay as they are.
        let spark = Int(ThingSprites.Index.spark)
        let day = ManPalette.garden(elevation: 30, sparks: true), night = ManPalette.garden(elevation: -20, sparks: true)
        #expect(day.count == 9 && night.count == 9)
        #expect(Array(day.prefix(8)) == ManPalette.garden(elevation: 30))
        #expect(Array(night.prefix(8)) == ManPalette.garden(elevation: -20))
        #expect(day[spark] == Self.opaque(0xFFFFFF))
        #expect(night[spark] == Self.opaque(0xFFE866))
        // It follows the sun by the weight his night does: the night holds below -12 and the day above 10, and
        // between them it is between the two.
        #expect(ManPalette.garden(elevation: -12, sparks: true) == night)
        #expect(ManPalette.garden(elevation: 10, sparks: true) == day)
        let dusk = Self.channels(ManPalette.garden(elevation: -1, sparks: true)[spark])
        #expect(dusk[0] == 0xFF && (0xE9..<0xFF).contains(dusk[1]) && (0x67..<0xFF).contains(dusk[2]), "\(dusk)")
    }
}
