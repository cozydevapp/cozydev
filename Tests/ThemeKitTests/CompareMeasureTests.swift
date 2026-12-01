import Foundation
import Testing
@testable import ThemeKit

/// The compare's measurements on images whose answer is known: a disc of known radius in a glow of dots, a screen
/// of known pitch and angle, a horizon on a known row, a fade between known columns, and a blob moving at a known
/// speed, smoothly and in steps.
struct CompareMeasureTests {
    static let sky = SIMD3<Double>(64, 120, 230)
    static let sun = SIMD3<Double>(255, 200, 40)

    /// A sky gradient, darker at the top, like the real one.
    static func gradient(_ w: Int, _ h: Int) -> Raster {
        var r = Raster(width: w, height: h, fill: sky)
        for y in 0..<h {
            let c = sky + SIMD3(1, 1, 0.3) * (Double(y) / Double(h) * 40)
            for x in 0..<w { r[x, y] = c }
        }
        return r
    }

    /// A round dot screen's coverage at (x, y), solar-clawd's screen() (common.ts:121-129).
    static func screen(_ x: Double, _ y: Double, tone: Double, pitch: Double, angle: Double) -> Double {
        if tone <= 0.01 { return 0 }
        if tone >= 0.99 { return 1 }
        let a = angle * .pi / 180
        let u = (x * cos(a) + y * sin(a)) / pitch, v = (-x * sin(a) + y * cos(a)) / pitch
        let d = ((u - (u + 0.5).rounded(.down)) * (u - (u + 0.5).rounded(.down))
            + (v - (v + 0.5).rounded(.down)) * (v - (v + 0.5).rounded(.down))).squareRoot() * pitch
        let r = pitch * (tone / .pi).squareRoot() * 1.1
        return min(max(r - d + 0.5, 0), 1)
    }

    @Test func deltaEOfKnownColours() {
        #expect(abs(Colour.deltaE(SIMD3(255, 255, 255), SIMD3(0, 0, 0)) - 100) < 0.01)
        #expect(Colour.deltaE(SIMD3(10, 20, 30), SIMD3(10, 20, 30)) == 0)
        // sRGB red in CIELAB (D65): 53.24, 80.09, 67.20.
        let red = Colour.lab(SIMD3(255, 0, 0))
        #expect(abs(red.x - 53.24) < 0.05 && abs(red.y - 80.09) < 0.1 && abs(red.z - 67.20) < 0.1)
    }

    @Test func aDiscOfKnownRadiusInItsGlow() throws {
        var image = Self.gradient(400, 400)
        let centre = SIMD2(201.3, 188.6), radius = 40.0, reach = 120.0
        for y in 0..<400 {
            for x in 0..<400 {
                let p = SIMD2(Double(x) + 0.5, Double(y) + 0.5)
                let d = ((p - centre) * (p - centre)).sum().squareRoot()
                var c = image[x, y]
                if d > radius, d < reach {
                    let tone = 0.55 * exp(-(d - radius) / (radius * 0.75)) * min(max((reach - d) / (reach * 0.4), 0), 1)
                    c += (Self.sun - c) * Self.screen(p.x, p.y, tone: tone, pitch: 8, angle: 0) * 0.8
                }
                c += (Self.sun - c) * min(max(radius + 0.5 - d, 0), 1)
                image[x, y] = c
            }
        }
        // Something else in one corner, a lighthouse past the glow, is not glow.
        for y in 300..<392 { for x in 330..<370 { image[x, y] = SIMD3(200, 60, 70) } }
        let disc = try #require(Measure.disc(LabImage(image), area: PixelRect(x: 0, y: 0, w: 400, h: 400)))
        #expect(abs(disc.centre.x - centre.x) < 1 && abs(disc.centre.y - centre.y) < 1, "\(disc)")
        #expect(abs(disc.radius - radius) < 1.5, "\(disc)")
        // The dots thin out to specks before the glow's end: the last ones seen are within a pitch of it.
        #expect(disc.reach > reach - 14 && disc.reach < reach + 2, "\(disc)")
    }

    @Test func noDiscWhereThereIsNone() {
        #expect(Measure.disc(LabImage(Self.gradient(200, 200)), area: PixelRect(x: 0, y: 0, w: 200, h: 200)) == nil)
    }

    static func screened(pitch: Double, angle: Double, tone: Double, size: Int = 160) -> Raster {
        var image = Self.gradient(size, size)
        let ink = SIMD3<Double>(230, 90, 200)
        for y in 0..<size {
            for x in 0..<size {
                let cover = Self.screen(Double(x) + 0.5, Double(y) + 0.5, tone: tone, pitch: pitch, angle: angle)
                image[x, y] += (ink - image[x, y]) * cover
            }
        }
        return image
    }

    @Test func aScreenOfKnownPitchAndAngle() throws {
        // Small, sharp dots at 7.92 px and 75° are the real clouds' case: twice the lattice's step lands almost on
        // whole pixels, (4, 15), and repeats more exactly than the step itself, which falls between them.
        for (pitch, angle, tone) in [(8.0, 0.0, 0.3), (7.92, 15.0, 0.3), (6.0, 75.0, 0.3), (12.0, 45.0, 0.3), (7.92, 75.0, 0.12), (7.92, 15.0, 0.12)] {
            let image = Self.screened(pitch: pitch, angle: angle, tone: tone)
            let found = try #require(Measure.pitch(LabImage(image), area: PixelRect(x: 0, y: 0, w: 160, h: 160)))
            #expect(abs(found.pixels - pitch) < 0.25, "pitch \(pitch) at \(angle)°: \(found)")
            let turn = abs(found.angle - angle).truncatingRemainder(dividingBy: 90)
            #expect(min(turn, 90 - turn) < 3, "pitch \(pitch) at \(angle)°: \(found)")
        }
    }

    /// A cloud's two plates: pink dots at 75° and blue ones at 15° shifted (0.45, 0.3) pitch, laid over each other
    /// (clouds.ts:134-137). Their lattices coincide again only at twice the pitch, which must not win.
    @Test func twoPlatesOverEachOtherKeepTheirPitch() throws {
        let pitch = 7.92, size = 200
        var image = Self.gradient(size, size)
        for y in 0..<size {
            for x in 0..<size {
                let px = Double(x) + 0.5, py = Double(y) + 0.5
                let top = Self.screen(px, py, tone: 0.35, pitch: pitch, angle: 75)
                let under = Self.screen(px - 0.45 * pitch, py - 0.3 * pitch, tone: 0.3, pitch: pitch, angle: 15)
                image[x, y] += (SIMD3(230, 90, 200) - image[x, y]) * top * 0.6
                image[x, y] += (SIMD3(40, 60, 150) - image[x, y]) * under * 0.6
            }
        }
        let found = try #require(Measure.pitch(LabImage(image), area: PixelRect(x: 0, y: 0, w: size, h: size)))
        #expect(abs(found.pixels - pitch) < 0.3, "\(found)")
    }

    @Test func aFlatAreaHasNoPitch() {
        #expect(Measure.pitch(LabImage(Self.gradient(100, 100)), area: PixelRect(x: 0, y: 0, w: 100, h: 100)) == nil)
    }

    @Test func theHorizonOnItsRow() throws {
        var image = Self.gradient(300, 400)
        let sea = SIMD3<Double>(40, 90, 180)
        for y in 247..<400 { for x in 0..<300 { image[x, y] = sea } }
        let row = try #require(Measure.horizon(LabImage(image), columns: 0..<300, rows: 100..<350))
        #expect(row == 247)
    }

    /// A fade from the sky into the water by alpha: smoothstep(0.62, 0.78, x / w) across, and
    /// smoothstep(0.08, 0.025, depth / h) down, sea.ts:61.
    static func sea(_ w: Int, _ h: Int, level: Int) -> Raster {
        var image = Self.gradient(w, h)
        let water = SIMD3<Double>(30, 70, 160)
        func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
            let t = min(max((x - a) / (b - a), 0), 1)
            return t * t * (3 - 2 * t)
        }
        for y in level..<h {
            for x in 0..<w {
                let cover = smoothstep(0.62, 0.78, (Double(x) + 0.5) / Double(w))
                    * smoothstep(0.08, 0.025, Double(y - level) / Double(h))
                image[x, y] += (water - image[x, y]) * cover
            }
        }
        return image
    }

    @Test func aFadeAcrossAndDown() throws {
        let raster = Self.sea(1000, 600, level: 372)
        // smoothstep(t) = 0.1 at t = 0.1958 and 0.9 at t = 0.8042.
        let across = try #require(
            Measure.fadeAcross(raster, rows: 374..<382, columns: 400..<1000, reference: 100..<200))
        #expect(abs(across.low - (620 + 160 * 0.1958)) < 2, "\(across)")
        #expect(abs(across.high - (620 + 160 * 0.8042)) < 2, "\(across)")
        let down = try #require(Measure.fadeDown(raster, columns: 900..<960, rows: 372..<600, reference: 100..<200))
        // The cover is 0.9 at depth 0.08 - 0.055 * 0.8042 of the height, and 0.1 at 0.08 - 0.055 * 0.1958.
        #expect(abs(down.high - (372 + 600 * (0.08 - 0.055 * 0.8042))) < 2, "\(down)")
        #expect(abs(down.low - (372 + 600 * (0.08 - 0.055 * 0.1958))) < 2, "\(down)")
    }

    @Test func blobsAndTheirBoxes() {
        var image = Self.gradient(300, 200)
        for y in 20..<60 { for x in 30..<120 { image[x, y] = SIMD3(250, 250, 250) } }
        for y in 100..<110 { for x in 200..<215 { image[x, y] = SIMD3(250, 250, 250) } }
        let blobs = Measure.blobs(LabImage(image), area: PixelRect(x: 0, y: 0, w: 300, h: 200), join: 2)
        #expect(blobs.count == 2)
        #expect(blobs.first?.box == PixelRect(x: 30, y: 20, w: 90, h: 40))
        #expect(blobs.last?.box == PixelRect(x: 200, y: 100, w: 15, h: 10))
    }

    /// An antialiased disc of radius 12 at x on a plain sky.
    static func blob(at x: Double) -> Raster {
        var image = Raster(width: 120, height: 40, fill: sky)
        for py in 0..<40 {
            for px in 0..<120 {
                let dx = Double(px) + 0.5 - x, dy = Double(py) + 0.5 - 20
                let cover = min(max(12.5 - (dx * dx + dy * dy).squareRoot(), 0), 1)
                image[px, py] += (SIMD3(250, 250, 250) - image[px, py]) * cover
            }
        }
        return image
    }

    @Test func aBlobMovingSmoothly() throws {
        let frames = (0..<24).map { Self.blob(at: 40 + 0.7 * Double($0)) }
        let positions = frames.compactMap { Measure.centroidX($0, area: PixelRect(x: 0, y: 0, w: 120, h: 40)) }
        #expect(positions.count == 24)
        let motion = try #require(Measure.motion(positions))
        #expect(abs(motion.median - 0.7) < 0.02, "\(motion)")
        #expect(motion.unevenness < 0.1, "\(motion)")
        #expect(motion.stalls == 0)
    }

    @Test func aBlobMovingInSteps() throws {
        // The same speed, snapped to whole pixels: it stands, then jumps.
        let frames = (0..<24).map { Self.blob(at: (40 + 0.3 * Double($0)).rounded(.down)) }
        let positions = frames.compactMap { Measure.centroidX($0, area: PixelRect(x: 0, y: 0, w: 120, h: 40)) }
        let motion = try #require(Measure.motion(positions))
        #expect(abs(motion.mean - 0.3) < 0.05, "\(motion)")
        #expect(motion.unevenness > 1, "\(motion)")
        #expect(motion.stalls > 0.5, "\(motion)")
    }

    @Test func meanColourSkipsMaskedPixels() {
        var image = Raster(width: 10, height: 10, fill: SIMD3(100, 100, 100))
        for x in 0..<5 { for y in 0..<10 { image[x, y] = SIMD3(0, 0, 0) } }
        var mask = PixelMask(width: 10, height: 10)
        for x in 0..<5 { for y in 0..<10 { mask[x, y] = true } }
        let mean = Measure.meanColour(image, area: PixelRect(x: 0, y: 0, w: 10, h: 10), mask: mask)
        #expect(mean == SIMD3(100, 100, 100))
    }
}
