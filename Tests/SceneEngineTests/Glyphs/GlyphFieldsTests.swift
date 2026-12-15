import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// The tone and the particles: a tone runs from its ramp's first step to its last along its direction, and particles
/// are a pure function of their number and the scene's tick, keep to their area and show only while their condition
/// holds.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphFieldsTests {
    static let black = RGB(r: 0, g: 0, b: 0), red = RGB(r: 255, g: 0, b: 0), green = RGB(r: 0, g: 255, b: 0)
    static let white = RGB(r: 255, g: 255, b: 255)
    /// 2026-12-12 at noon in Stockholm (CET), where the default world stands.
    static let noon = Date(timeIntervalSince1970: 1_797_073_200)
    static let canvas = GlyphCanvas(columns: 80, rows: 200, anchor: .top)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// A theme of the given stack on an 80 × 200 canvas anchored top; ink 0 is black, then red, green and white.
    static func theme(_ stack: [GlyphEntry]) -> GlyphTheme {
        GlyphTheme(
            name: "fields", title: "Fields", author: "test", license: "MIT", version: "1", canvas: canvas,
            rim: [RimStop(elevation: 0, alpha: 0.5)],
            inks: GlyphInks(stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: [black, red, green, white])]),
            stack: stack)
    }

    /// White dots falling and drifting, in the whole scene or in `area`.
    static func particles(
        area: GlyphParticles.Area? = nil, count: Int = 300, when: [String] = []
    ) -> GlyphEntry {
        .field(
            name: "drops",
            .particles(GlyphParticles(
                count: count, area: area, velocity: [3, 20], spread: 4, life: 1.5, mark: .dot, size: 63, ink: 3,
                over: true)),
            when: when, follows: [])
    }

    static func frame(tick: Int, width: Int = 960, height: Int = 600, textRight: Double = 720) -> SceneFrame {
        SceneFrame(
            width: width, height: height, time: Double(tick) / 24, date: noon, still: false, light: false, view: 1,
            signals: SceneSignals(), textRight: textRight)
    }

    func render(_ scene: GlyphScene, _ frame: SceneFrame) throws -> RGBAImage {
        try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
    }

    static func pixel(_ image: RGBAImage, _ x: Int, _ y: Int) -> RGB {
        let i = (y * image.width + x) * 4
        return RGB(r: image.pixels[i], g: image.pixels[i + 1], b: image.pixels[i + 2])
    }

    /// The pixels that are not ink 0, inside the box (in pixels) and outside it.
    static func lit(_ image: RGBAImage, box: (x: Range<Int>, y: Range<Int>) = (0..<0, 0..<0)) -> (inside: Int, outside: Int) {
        var inside = 0, outside = 0
        image.pixels.withUnsafeBytes { raw in
            // A pixel's four bytes as one word: ink 0 is black, so a lit pixel has a colour byte set.
            let words = raw.bindMemory(to: UInt32.self)
            for i in words.indices where words[i].littleEndian & 0x00ff_ffff != 0 {
                let x = i % image.width, y = i / image.width
                if box.x.contains(x) && box.y.contains(y) { inside += 1 } else { outside += 1 }
            }
        }
        return (inside, outside)
    }

    /// The pixels that are not ink 0.
    static func lit(_ image: RGBAImage) -> Int { lit(image, box: (0..<0, 0..<0)).outside }

    static func world(code: Int) -> WorldInputs {
        var inputs = WorldInputs()
        inputs.weather = Weather(temperature: 8, code: code, cloudCover: 80, wind: 3)
        inputs.weatherAt = noon
        return inputs
    }

    // MARK: Particles

    @Test func aParticleIsWhereItWasWhenTheSameTickIsDrawnAgain() throws {
        let fresh = GlyphScene(theme: Self.theme([Self.particles()]), world: { WorldInputs() })
        let first = try render(fresh, Self.frame(tick: 100))
        try #require(Self.lit(first) > 0, "no particle was drawn")
        // A scene that has drawn other ticks first, one later and one earlier, keeps nothing of them.
        let used = GlyphScene(theme: Self.theme([Self.particles()]), world: { WorldInputs() })
        _ = try render(used, Self.frame(tick: 260))
        _ = try render(used, Self.frame(tick: 37))
        let again = try render(used, Self.frame(tick: 100))
        let same = first.pixels == again.pixels
        #expect(same)
    }

    @Test func rainFallsOnlyWhileItRains() throws {
        let theme = Self.theme([Self.particles(when: ["rain"])])
        let clear = try render(GlyphScene(theme: theme, world: { Self.world(code: 0) }), Self.frame(tick: 30))
        #expect(Self.lit(clear) == 0)
        let rain = try render(GlyphScene(theme: theme, world: { Self.world(code: 61) }), Self.frame(tick: 30))
        #expect(Self.lit(rain) > 0)
    }

    @Test func particlesKeepToTheirArea() throws {
        let area = GlyphParticles.Area(column: 60, row: 50, columns: 10, rows: 10)
        let scene = GlyphScene(theme: Self.theme([Self.particles(area: area, count: 40)]), world: { WorldInputs() })
        // A small window, the grid all scene and no fade, so 48 frames are drawn quickly.
        let grid = GlyphGrid(width: 480, height: 600, textRight: 0, canvas: Self.canvas, fit: GlyphFit(desired: 1))
        // The area's box in pixels at 2 px/pt.
        let x0 = Int((grid.left + Double(grid.canvasColumn + area.column) * grid.cellWidth) * 2)
        let y0 = Int((grid.top + Double(grid.canvasRow + area.row) * grid.cellHeight) * 2)
        let box = (x: x0..<(x0 + area.columns * 6), y: y0..<(y0 + area.rows * 6))
        var inside = 0
        for tick in 0..<48 {
            let lit = Self.lit(try render(scene, Self.frame(tick: tick, width: 480, height: 600, textRight: 0)), box: box)
            inside += lit.inside
            #expect(lit.outside == 0, "tick \(tick): \(lit.outside) pixels of the particles outside their area")
        }
        #expect(inside > 0)
    }

    /// The pond's rain as it stood before particles could fade, trail, turn and sway (velocity [-5, 66], spread 4,
    /// life 0.4, 340 of them over the 128 × 400 canvas, the 15th entry of its stack), on a 960 × 600 window with the
    /// text to 720.
    static let pondRain = GlyphParticles(
        count: 340, area: .init(column: 0, row: 0, columns: 128, rows: 400), velocity: [-5, 66], spread: 4, life: 0.4,
        mark: .bar, size: 63, ink: 965, over: true)

    /// Its places at three ticks, from `GlyphFields.particles` as it was before `walk`, as column | row << 16.
    static let pondRainPlaces: [Int: [UInt32]] = [
        0: [
            0x430051, 0x24000f, 0xb40055, 0x80006, 0xc60060, 0x7d006b, 0xaa0054, 0x71001d, 0x4b0037, 0xb70028,
            0x540060, 0x290062, 0xb20019, 0xba003b, 0x660053, 0x57006c, 0xc3005e, 0xb007f, 0x230077, 0x730021,
            0x70006e, 0x750069, 0x5c006b, 0x21001f, 0x3b0020, 0xf0029, 0xa20077, 0x620073, 0xa1006c, 0x13007f,
            0x770023, 0x220068, 0xc70039, 0x440076, 0xa60054, 0xba0054, 0xa80027, 0x41001a, 0x540081, 0x1f007d,
            0x70002c, 0x650028, 0xa6004e, 0x10020, 0x17001d, 0x9a0031, 0x3b0021, 0x800030, 0x330044, 0x450007,
            0x58001d, 0x380068, 0x630085, 0x9d0030, 0x8d0084, 0x26002e, 0x43000b, 0xb0073, 0x7d0006, 0xc60056,
            0xbd0046, 0x1f0006, 0xa9003c, 0x930080, 0xab0022, 0x930028, 0x530050, 0x1e005a, 0x68005f, 0xc3000e,
            0x150037, 0x4e0072, 0x2b0055, 0x9e0076, 0xc10045, 0x8c004f, 0x110083, 0x580019, 0x830017, 0xaa007e,
            0x6c0049, 0xb7006a, 0x400015, 0x320028, 0x140065, 0x95003e, 0x590017, 0x3d0041, 0xaf006d, 0x91007b,
            0xbd0053, 0x67004f, 0x7e0029, 0x850025, 0x870047, 0xb70041, 0xab0082, 0x75005e, 0x400021, 0xab0018,
            0x640032, 0x55000c, 0x110051, 0x4d0033, 0x120023, 0x10000a, 0x2a0067, 0x1e, 0x92007d, 0x62001e,
            0x81007a, 0x900017, 0xa1002d, 0x90052, 0x78005b, 0x6b0012, 0x99005f, 0x58007e, 0xc30023, 0x840070,
            0x9c006d, 0x6b0047, 0x3b0008, 0x42007c, 0x51004d, 0x980061, 0xc2002d, 0x54000b, 0xc005e, 0x1e002e,
            0x86002b, 0xb4007d, 0x400072, 0x68005f, 0xa1000d, 0xb90019, 0xad0065, 0x6d0076, 0x180043, 0xb004c,
            0x74004e, 0xb40033, 0x3002f, 0x670055, 0x61000d, 0x320032, 0x230037, 0xad0013, 0x240027, 0x150010,
            0x42004f, 0x120075, 0xf0029, 0x560015, 0x3b0009, 0x330040, 0x7d000e, 0xb1004c, 0x900055, 0x8e0014,
            0x20001c, 0xa00027, 0x710048, 0x2e0013, 0x630014, 0xbd005f, 0x60019, 0x6f002d,
        ],
        37: [
            0x43001f, 0xad0064, 0x700068, 0x440080, 0x24005e, 0x40016, 0xb6002b, 0x71006e, 0xa10078, 0x90007f,
            0x15001d, 0xa50038, 0xaa001f, 0x9d0037, 0x75000b, 0x70007d, 0x50047, 0x800079, 0xa20034, 0x920009,
            0x8e005c, 0x84007d, 0x90016, 0xe0049, 0x130026, 0x44000c, 0x640084, 0x890050, 0x8b0020, 0x1a0069,
            0x740006, 0x6f0023, 0x6a0007, 0xa9003d, 0xa50085, 0xc30043, 0x40014, 0x980047, 0xa50083, 0x10060,
            0x80033, 0x2005a, 0x9004d, 0x5b004c, 0x640049, 0x53004e, 0x650027, 0xb9000a, 0x190017, 0x970062,
            0x7b0044, 0x3b004c, 0x4f002b, 0x280047, 0x9a0006, 0x26003c, 0x7c0077, 0x1d003a, 0x860041, 0x60001e,
            0xb30078, 0x510007, 0x21007d, 0x4f0035, 0x760062, 0x9e0063, 0x980080, 0x590066, 0x18001e, 0x200065,
            0x18002a, 0x100023, 0x3e0025, 0x2a000e, 0xc10025, 0xb10033, 0x89004d, 0xb0066, 0x5c0034, 0x10042,
            0x6c0077, 0x68003c, 0x68005c, 0x98002c, 0x48007c, 0x34004e, 0x500056, 0x140015, 0x6f0081, 0xa0007a,
            0x3a0030, 0x24006f, 0x41003f, 0x28005e, 0x3d0021, 0x8f0059, 0x180057, 0xa80078, 0x40073, 0x1a005f,
            0x460021, 0x580044, 0x87003b, 0x1003a, 0x670062, 0x680075, 0x8a0013, 0x6d005d, 0xa40038, 0xab0072,
            0x43006d, 0x4a002d, 0x62006c, 0xad0021, 0x690063, 0x6f0021, 0xaa0021, 0x1c0022, 0xbf002e, 0x540024,
            0x9f0010, 0x44004a, 0x560082, 0x6a0053, 0xbd007d, 0x460054, 0x9f0070, 0x55004c, 0x5d0061, 0x160011,
            0x540043, 0xbf0035, 0x20003a, 0x1c0028, 0x2d006e, 0x2c0033, 0xa0078, 0xb7000e, 0xa90067, 0x16002a,
            0x95007b, 0x130080, 0x340008, 0x5c0018, 0x20081, 0xc50042, 0x180074, 0xb50081, 0x51006f, 0xc7005e,
            0x2007f, 0xe0019, 0x80067, 0x220035, 0xae007f, 0x160045, 0x77001f, 0xbf0027, 0x57005a, 0xb90072,
            0x440008, 0xb4000d, 0x9002d, 0x820053, 0x5d0052, 0xe0054, 0xc20053, 0x6a0015, 0x560071, 0xc1004d,
            0x6f007d, 0x730009, 0x86006d, 0x6a003f, 0x30060, 0x980025, 0x8e0038, 0x3e0066, 0x1f005c,
        ],
        86405: [
            0x950031, 0x68007c, 0x5c007a, 0x9b0053, 0xac0039, 0x510038, 0x8f0053, 0xb90058, 0x630037, 0x650045,
            0x3f0050, 0x51005c, 0x190023, 0x70054, 0x560058, 0x560034, 0x730076, 0x6e0025, 0x480033, 0x62001c,
            0x2e004a, 0x60071, 0x9c002c, 0x5c0033, 0xac000f, 0x9a0063, 0x14001c, 0x40075, 0x52004f, 0x2f0038,
            0x92006b, 0x830056, 0x7c0047, 0x99002d, 0xc0007f, 0xb5002d, 0x140010, 0x220062, 0x3d0054, 0xc00007,
            0x570059, 0x8c0065, 0x34001a, 0x95004c, 0x9f0076, 0x480081, 0x5a0063, 0x8c0084, 0x2a0006, 0x30004c,
            0x8e0055, 0xb00070, 0xb1004e, 0x80001d, 0x250082, 0xc20069, 0x690073, 0xa1004c, 0x750062, 0x130072,
            0xa60007, 0x9d0076, 0x9a0071, 0x56005c, 0x18006b, 0x90007b, 0x4b002b, 0xb70046, 0x520025, 0x2a0055,
            0xc5002b, 0x7b0083, 0xaf0066, 0x930067, 0xc0006d, 0x390013, 0x7f0071, 0x53006e, 0x6c006e, 0x2b002c,
            0x470049, 0x780024, 0xc40019, 0x6d0068, 0x8c0026, 0x98006d, 0x780076, 0x870075, 0x1a003f, 0x670065,
            0x5c0035, 0x580025, 0x38006d, 0x6a0036, 0xa70047, 0xc40028, 0xd007b, 0x8e0079, 0x6d0012, 0x6d0049,
            0x670084, 0xa0029, 0x8d006b, 0x440007, 0xaa003f, 0x6007f, 0x1f007c, 0x95002e, 0x630027, 0x4a0041,
            0x9c0019, 0x2e0077, 0x92002f, 0xf0066, 0x68007d, 0x990006, 0xa5000b, 0x550053, 0x7c0085, 0x49005b,
            0xb005b, 0xc0070, 0x840057, 0x10007f, 0x6a0035, 0x1d0028, 0x100049, 0x7a0071, 0x8f0037, 0x350075,
            0xc3002a, 0x350026, 0x20075, 0x98000b, 0x2f0075, 0x29004c, 0xaa0077, 0xf0009, 0x590016, 0x2c0018,
            0xb4000c, 0x310063, 0x640045, 0x17007f, 0x260055, 0x92005b, 0xbb0065, 0x19002f, 0xc70034, 0xc0000a,
            0x48003c, 0x290063, 0xa70078, 0x1f0045, 0xa3006a, 0xb40017, 0x51004d, 0x340077, 0x680066, 0x55005c,
            0x67004b, 0xb0043, 0x580043, 0x620006, 0x900076, 0x420040, 0xe000e, 0x86004a, 0x80034, 0x6c0009,
            0xa60044,
        ],
    ]

    @Test func aFieldWithoutTheNewNumbersIsPlacedAsBefore() {
        let grid = GlyphGrid(
            width: 960, height: 600, textRight: 720, canvas: GlyphCanvas(columns: 128, rows: 400, anchor: .top),
            fit: GlyphFit(desired: 1))
        var places: [UInt32] = []
        for (tick, was) in Self.pondRainPlaces.sorted(by: { $0.key < $1.key }) {
            GlyphFields.particles(Self.pondRain, count: 340, speed: 1, salt: 14, tick: tick, grid: grid, into: &places)
            #expect(places == was, "tick \(tick): \(zip(places, was).filter { $0 != $1 }.count) places moved")
        }
    }

    /// Particles drifting down over the whole scene of a 960 × 600 window with the text to 720, changed by `change`.
    static func drifting(
        count: Int, life: Double, _ change: (inout GlyphParticles) -> Void = { _ in }
    ) -> GlyphParticles {
        var field = GlyphParticles(
            count: count, area: nil, velocity: [0, 4], spread: 0, life: life, mark: .lens,
            size: GlyphMark.lensSize(angle: 0, weight: 2), ink: 3, over: false)
        change(&field)
        return field
    }

    static let grid = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: canvas, fit: GlyphFit(desired: 1))

    /// Every place `walk` hands at `tick`, in the order it hands them.
    static func walked(_ field: GlyphParticles, tick: Int) -> [GlyphFields.ParticleAt] {
        var out: [GlyphFields.ParticleAt] = []
        GlyphFields.walk(field, count: field.count, speed: 1, salt: 0, tick: tick, grid: grid) { out.append($0) }
        return out
    }

    @Test func aParticleIsFaintWhenItIsBornAndBeforeItDies() throws {
        // One particle living two seconds, 48 ticks, growing in over its first quarter and fading over its last.
        let field = Self.drifting(count: 1, life: 2) { $0.fade = [0.25, 0.25] }
        let shown = (0..<160).map { tick in
            let at = Self.walked(field, tick: tick)
            return at.count == 1 ? at[0].shown : .nan
        }
        // Born where what it shows stops falling and rises again.
        let born = try #require((1..<(shown.count - 48)).first {
            shown[$0] < shown[$0 - 1] && shown[$0] < shown[$0 + 1]
        })
        let life = Array(shown[born..<(born + 48)])
        #expect(life[0] < 0.1, "its first tick shows \(life[0])")
        #expect(life[47] < 0.1, "its last tick shows \(life[47])")
        #expect(zip(life[0...12], life[1...12]).allSatisfy { $0 <= $1 }, "it does not rise: \(life[0...12])")
        #expect(life[12...35].allSatisfy { abs($0 - 1) < 1e-9 }, "its middle half: \(life[12...35])")
    }

    @Test func aTailGivesAParticleSeveralPlacesAlongItsPath() {
        let field = Self.drifting(count: 50, life: 3) {
            $0.velocity = [6, 24]
            $0.tail = 3
        }
        let at = Self.walked(field, tick: 100)
        #expect(at.count == 3 * 50)
        var even = 0
        for i in stride(from: 0, to: at.count - 2, by: 3) {
            let (a, b, c) = (at[i], at[i + 1], at[i + 2])
            #expect(
                a.shown < b.shown && b.shown < c.shown && c.shown == 1, "particle \(i / 3): \([a, b, c].map(\.shown))")
            // A third of a tick apart along the velocity, unless it went round the scene's edge or was born between.
            let step = (x: c.ux / 72, y: c.uy / 72)
            if abs(b.x - a.x - step.x) < 1e-9, abs(b.y - a.y - step.y) < 1e-9, abs(c.x - b.x - step.x) < 1e-9,
                abs(c.y - b.y - step.y) < 1e-9
            {
                even += 1
            }
        }
        #expect(even >= 45, "only \(even) of 50 particles' places lie evenly along their path")
    }

    @Test func aSwayingParticleCrossesItsStraightPath() {
        let amount = 1.5
        let straight = Self.drifting(count: 8, life: 120)
        let swaying = Self.drifting(count: 8, life: 120) { $0.sway = .init(amount: amount, period: 2) }
        let width = Double(Self.grid.columns)
        // Each particle's distance from its straight path over one period, 48 ticks: its path runs down, so sideways
        // is x, taken the short way round the scene's edge.
        var sideways = [[Double]](repeating: [], count: 8)
        for tick in 500..<548 {
            for (i, (a, b)) in zip(Self.walked(straight, tick: tick), Self.walked(swaying, tick: tick)).enumerated() {
                var d = (b.x - a.x).truncatingRemainder(dividingBy: width)
                if d > width / 2 { d -= width } else if d < -width / 2 { d += width }
                sideways[i].append(d)
            }
        }
        for (i, d) in sideways.enumerated() {
            #expect(d.min()! < 0 && d.max()! > 0, "particle \(i) keeps to one side: \(d.min()!)...\(d.max()!)")
            #expect(
                d.allSatisfy { abs($0) <= amount + 1e-9 }, "particle \(i) sways past \(amount): \(d.map(abs).max()!)")
        }
    }

    @Test func aLensAlongItsPathLiesTheWayItMoves() {
        // Its lens's angle in sixteenths of a half turn, counter-clockwise on the screen: flat moving sideways, upright
        // falling, and a quarter of a half turn up moving up and right as fast as it rises.
        var points: [SIMD2<UInt32>] = []
        for (velocity, angle) in [([5.0, 0.0], UInt32(0)), ([0, 5], 8), ([5, -5], 4)] {
            let field = Self.drifting(count: 40, life: 3) {
                $0.velocity = velocity
                $0.along = true
            }
            GlyphFields.particlePoints(field, count: 40, speed: 1, salt: 0, tick: 30, grid: Self.grid, into: &points)
            #expect(!points.isEmpty)
            #expect(points.allSatisfy { $0.y & 15 == angle }, "moving \(velocity): \(Set(points.map { $0.y & 15 }))")
        }
    }

    @Test func aParticlesTailIsDrawnFainterTowardItsEnd() throws {
        // White dots falling a cell each quarter of a tick, so a tail of four lies in four cells, over ink 0, black;
        // a small window, the grid all scene and no fade.
        let grid = GlyphGrid(width: 480, height: 600, textRight: 0, canvas: Self.canvas, fit: GlyphFit(desired: 1))
        func middles(tail: Int?) throws -> (white: Int, between: Int) {
            var field = Self.drifting(count: 200, life: 3) {
                $0.velocity = [0, 96]
                $0.mark = .dot
                $0.size = 63
            }
            field.tail = tail
            let theme = Self.theme([.field(name: "drops", .particles(field), when: [], follows: [])])
            let image = try render(
                GlyphScene(theme: theme, world: { WorldInputs() }),
                Self.frame(tick: 50, width: 480, height: 600, textRight: 0))
            var white = 0, between = 0
            for row in 0..<grid.rows {
                for column in 0..<grid.columns {
                    let x = Int((grid.left + Double(column) * grid.cellWidth) * 2) + 3
                    let c = Self.pixel(image, x, Int((grid.top + Double(row) * grid.cellHeight) * 2) + 3)
                    if c == Self.white { white += 1 } else if c.r > 20, c.r < 235 { between += 1 }
                }
            }
            return (white, between)
        }
        let whole = try middles(tail: nil)
        #expect(whole.white > 0 && whole.between == 0, "without a tail: \(whole)")
        let tailed = try middles(tail: 4)
        #expect(tailed.white > 0 && tailed.between > tailed.white, "with a tail of four: \(tailed)")
    }

    @Test func aLifeTooShortForTheReaderStillDoesNotStopTheEngine() {
        // A bug a review found: a tiny life counted more lives than a number holds, and the conversion trapped.
        let grid = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: Self.canvas, fit: GlyphFit(desired: 1))
        var places: [UInt32] = []
        for life in [1e-300, 1e-15] {
            let field = GlyphParticles(
                count: 16, area: nil, velocity: [0, 1], spread: 0, life: life, mark: .dot, size: 63, ink: 3, over: false)
            // Three hours of the scene's seconds.
            GlyphFields.particles(field, count: 16, speed: 1, salt: 0, tick: 24 * 3 * 3600, grid: grid, into: &places)
            #expect(places.count <= 16)
        }
    }

    @Test func aFieldsNumberFollowsAnySource() {
        let activity = GlyphFollows(
            param: "count",
            follow: GlyphFollow(
                of: .number(.activity),
                line: [GlyphFollowPoint(at: 0, value: 10), GlyphFollowPoint(at: 1, value: 50)]))
        let wind = GlyphFollows(of: .wind, param: "velocity", from: 1, to: 2, low: 0, high: 10)
        let numbers = GlyphFields.followed([activity, wind]) { source in
            switch source {
            case .number(.activity): 0.25
            case .number(.wind): 5
            default: .nan
            }
        }
        #expect(numbers["count"] == 20)
        #expect(numbers["velocity"] == 1.5)
    }

    // MARK: Tone

    @Test func aToneRunsFromItsFirstInkToItsLast() throws {
        let tone = GlyphTone(
            from: .top, length: Double(Self.canvas.rows),
            ramp: [.init(at: 0, ink: 1, mark: .dot, size: 63), .init(at: 0.5, ink: 2, mark: .dot, size: 63)])
        let scene = GlyphScene(
            theme: Self.theme([.field(name: "sky", .tone(tone), when: [], follows: [])]), world: { WorldInputs() })
        let image = try render(scene, Self.frame(tick: 0))
        let grid = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: Self.canvas, fit: GlyphFit(desired: 1))
        // The middle pixel of each canvas column's cell in the top row and in the last, right of the fade.
        var tops: [RGB] = [], lasts: [RGB] = []
        for column in 0..<Self.canvas.columns {
            let x = Int((grid.left + Double(grid.canvasColumn + column) * grid.cellWidth) * 2) + 3
            tops.append(Self.pixel(image, x, Int(grid.top * 2) + 3))
            lasts.append(Self.pixel(image, x, Int((grid.top + Double(Self.canvas.rows - 1) * grid.cellHeight) * 2) + 3))
        }
        #expect(tops.allSatisfy { $0 == Self.red }, "the top row: \(Set(tops.map { "\($0)" }))")
        #expect(lasts.allSatisfy { $0 == Self.green }, "the last row: \(Set(lasts.map { "\($0)" }))")
    }
}
