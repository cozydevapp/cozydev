import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// The glow through the dots (R5, R9): a surface takes the glow's light as tone, so a light beside a block lights more
/// of its dots near it; where its tone is mostly the glow's it turns toward its `lit` ramp; a surface that emits feeds
/// the glow by its tone, which another surface then takes; and the haze is the only glow laid over a toned pixel.
///
/// On the suites' common canvas (`GlyphToneTests`): a block of 64 × 64 tone cells at tone cell (128, 128), its pixels
/// x 1696..<1824 and y 256..<384. The light is a column of white lamps that feed the near reach, in the cells just left
/// of the block (cell column 63, rows 64..<96, the block's rows), so the block's left quarter lies in its reach and its
/// right quarter well out of it.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphToneLightTests {
    typealias Tone = GlyphToneTests
    typealias Scene = GlyphSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    /// White lamps at full strength feeding the near reach, laying nothing, in cell column 63 down the block's rows.
    static let lamps: GlyphEntry = {
        let list = (64..<96).map {
            GlyphCell.light(column: 63, row: $0, ink: Tone.whiteInk, strength: 255, lays: false, feeds: .near)
        }
        return .layer(GlyphLayer(
            name: "lamps", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: list.count, puts: 0)],
            cells: Scene.cells(list)))
    }()

    static func glow(gain: Double = 4, haze: Double = 0) -> GlyphGlow {
        GlyphGlow(near: .init(reach: 16, gain: gain), haze: haze)
    }

    static func theme(_ stack: [GlyphEntry], surfaces: [GlyphSurface], glow: GlyphGlow? = glow()) -> GlyphTheme {
        var theme = Tone.theme(stack, surfaces: surfaces)
        theme.glow = glow
        return theme
    }

    func render(_ theme: GlyphTheme) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let image = try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720), scale: 2, renderer: renderer)
        return (image, try #require(scene.stats(view: 1)))
    }

    // MARK: Pixels

    /// The block's pixels, and its left (nearest the lamps) and right quarters'.
    static let block = Tone.region(left: 1440)
    static let nearest = (x: 1696..<1728, y: 256..<384), farthest = (x: 1792..<1824, y: 256..<384)

    static func pixels(_ image: RGBAImage, _ region: (x: Range<Int>, y: Range<Int>)) -> [RGB] {
        Tone.pixels(image, x: region.x, y: region.y)
    }

    static func brightness(_ c: RGB) -> Int { Int(c.r) + Int(c.g) + Int(c.b) }

    // MARK: Tests

    @Test func aGlowOverASurfaceThatTakesItLightsMoreDots() throws {
        let still = Tone.toneStill("tone", Tone.block(tone: 64))
        var taking = Tone.blackAndWhite()
        taking.takes = 2
        let (lit, _) = try render(Self.theme([still, Self.lamps], surfaces: [taking]))
        let (dark, _) = try render(Self.theme([still], surfaces: [taking]))
        let near = Tone.share(Self.pixels(lit, Self.nearest), Tone.isWhite)
        let far = Tone.share(Self.pixels(lit, Self.farthest), Tone.isWhite)
        #expect(near > far, "near \(near), far \(far)")
        #expect(far >= Tone.share(Self.pixels(dark, Self.farthest), Tone.isWhite))

        // A surface that takes none of it is the same with the light as without it.
        let (unlit, _) = try render(Self.theme([still, Self.lamps], surfaces: [Tone.blackAndWhite()]))
        let (alone, _) = try render(Self.theme([still], surfaces: [Tone.blackAndWhite()]))
        #expect(Self.pixels(unlit, Self.block) == Self.pixels(alone, Self.block))
    }

    @Test func lightThatIsGlowTurnsASurfaceTowardItsLitRamp() throws {
        let still = Tone.toneStill("tone", Tone.block(tone: 128))
        let surface = GlyphSurface(ramp: [Tone.black, Tone.blueInk], takes: 2, lit: [Tone.black, Tone.red])
        let (lit, _) = try render(Self.theme([still, Self.lamps], surfaces: [surface]))
        let near = Self.pixels(lit, Self.nearest)
        #expect(near.contains(Scene.red))
        #expect(near.contains(Tone.blue))

        let (dark, _) = try render(Self.theme([still], surfaces: [surface]))
        #expect(!Self.pixels(dark, Self.block).contains(Scene.red))

        var plain = surface
        plain.lit = nil
        let (noLit, _) = try render(Self.theme([still, Self.lamps], surfaces: [plain]))
        #expect(!Self.pixels(noLit, Self.block).contains(Scene.red))
    }

    @Test func aSurfaceThatEmitsFeedsTheGlowByItsTone() throws {
        // The taking block at tone cell 128, surface 0; the emitting one just left of it, at 64, surface 1.
        var taking = Tone.blackAndWhite()
        taking.takes = 2
        let taker = Tone.block(tone: 64)
        func emitting(_ emits: GlyphEmit?) -> GlyphSurface {
            GlyphSurface(ramp: [Tone.black, Tone.whiteInk], emits: emits)
        }
        let feeds = emitting(GlyphEmit(strength: 1, reach: .near))
        func share(tone: Int, emitter: GlyphSurface) throws -> (share: Double, stats: GlyphFrameStats) {
            let cells = Tone.block(tone: tone, surface: 1, column: 64) + taker
            let (image, stats) = try render(Self.theme([Tone.toneStill("tone", cells)], surfaces: [taking, emitter]))
            return (Tone.share(Self.pixels(image, Self.block), Tone.isWhite), stats)
        }
        let (aloneImage, _) = try render(Self.theme([Tone.toneStill("tone", taker)], surfaces: [taking, feeds]))
        let alone = Tone.share(Self.pixels(aloneImage, Self.block), Tone.isWhite)

        let bright = try share(tone: 255, emitter: feeds), dim = try share(tone: 64, emitter: feeds)
        #expect(bright.share > dim.share, "tone 255 \(bright.share), tone 64 \(dim.share)")
        #expect(dim.share > alone)
        #expect(bright.stats.toneEmits == 1)
        #expect(try share(tone: 0, emitter: feeds).share == alone)

        // A surface that does not emit feeds nothing, and the tone grid makes no draw into the glow.
        let quiet = try share(tone: 255, emitter: emitting(nil))
        #expect(quiet.share == alone)
        #expect(quiet.stats.toneEmits == 0)
        #expect(quiet.stats.glowPasses == 0)
    }

    @Test func theHazeIsTheOnlyGlowLaidOverATonedPixel() throws {
        let still = Tone.toneStill("tone", Tone.block(tone: 128))
        let (clear, _) = try render(Self.theme([still, Self.lamps], surfaces: [Tone.plain(Tone.black)]))
        #expect(Self.pixels(clear, Self.block).allSatisfy { $0 == Scene.black })

        let (hazy, _) = try render(Self.theme(
            [still, Self.lamps], surfaces: [Tone.plain(Tone.black)], glow: Self.glow(haze: 0.5)))
        let near = Self.pixels(hazy, (x: 1696..<1700, y: 256..<384)).map(Self.brightness).min() ?? 0
        let far = Self.pixels(hazy, Self.farthest).map(Self.brightness).max() ?? 0
        #expect(near > far, "nearest \(near), farthest \(far)")
    }
}
