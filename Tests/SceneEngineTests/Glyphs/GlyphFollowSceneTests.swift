import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A scene that moves with what it follows (R24, R25): a cloud draws more of its points as its number rises, a tone
/// layer's cover, a lift and what feeds the glow follow a number, a moved layer's dots go with it, an event's pulse
/// lifts a cloud's gloss for a moment, a still scene is drawn again when a followed value passes a step (a cloud that
/// grows at every whole point), and a view
/// asks only the follows of what shows.
///
/// On the suites' common canvas (`GlyphToneTests`): 120 × 300 cells of 2 × 2 pt with a tone of 2, its left edge at
/// pixel 1440, a tone cell 2 × 2 pixels. The numbers are pinned in the frame's signals, as the studio pins them.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphFollowSceneTests {
    typealias Scene = GlyphSceneTests
    typealias Tone = GlyphToneTests
    typealias Cloud = GlyphToneCloudTests
    typealias Light = GlyphToneLightTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    /// `entry`, a layer, following `of` through `line` with `what`.
    static func following(
        _ entry: GlyphEntry, _ what: GlyphFollowTarget, _ of: GlyphSource, _ line: [(Double, Double)],
        inertia: Double = 0
    ) -> GlyphEntry {
        guard case .layer(var layer) = entry else { return entry }
        let points = line.map { GlyphFollowPoint(at: $0.0, value: $0.1) }
        layer.follows.append(GlyphLayerFollow(what: what, follow: GlyphFollow(of: of, line: points, inertia: inertia)))
        return .layer(layer)
    }

    /// Signals with `numbers` pinned.
    static func pinned(_ numbers: [GlyphNumber: Double], working: Bool = false) -> SceneSignals {
        var signals = SceneSignals()
        for (number, value) in numbers { signals.numbers[number.rawValue] = value }
        signals.tabsWorking = working
        return signals
    }

    func render(
        _ scene: GlyphScene, tick: Int = 0, date: Date = Scene.noon, signals: SceneSignals = SceneSignals()
    ) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        let image = try OffscreenRender.render(
            glyphs: scene,
            frame: Scene.frame(960, 600, textRight: 720, tick: tick, date: date, signals: signals), scale: 2,
            renderer: renderer)
        return (image, try #require(scene.stats(view: 1)))
    }

    func render(_ theme: GlyphTheme, signals: SceneSignals = SceneSignals()) throws
        -> (image: RGBAImage, stats: GlyphFrameStats)
    {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }), signals: signals)
    }

    // MARK: Tests

    @Test func aCloudThatFollowsANumberDrawsMorePointsAsItRisesAndNeverALaterBeforeAnEarlier() throws {
        let columns = [100, 102, 104, 106]
        let points = columns.map { Cloud.point($0, 100) }
        let cloud = Self.following(Cloud.cloud(points), .points, .number(.worked), [(0, 0), (6, 1)])
        let scene = GlyphScene(
            theme: Cloud.theme([cloud], surfaces: [Tone.blackAndWhite()]), world: { WorldInputs() })
        for (tick, (hours, lit)) in [(0.0, 0), (1.5, 1), (3.0, 2), (6.0, 4)].enumerated() {
            let (image, _) = try render(scene, tick: tick, signals: Self.pinned([.worked: hours]))
            let shown = columns.map { Cloud.pixels(image, columns: $0..<$0 + 1, rows: 100..<101).allSatisfy(Tone.isWhite) }
            #expect(shown == columns.indices.map { $0 < lit }, "at \(hours) hours: \(shown)")
        }
    }

    @Test func aCloudWhoseShareIsNothingGathersNothing() throws {
        let cloud = Self.following(
            Cloud.cloud(Cloud.patch(columns: 100..<110, rows: 100..<110)), .points, .number(.worked), [(0, 0), (6, 1)])
        let scene = GlyphScene(
            theme: Cloud.theme([cloud], surfaces: [Tone.blackAndWhite()]), world: { WorldInputs() })
        let (_, nothing) = try render(scene, signals: Self.pinned([.worked: 0]))
        #expect(nothing.toneGathers == 0)
        let (_, some) = try render(scene, tick: 1, signals: Self.pinned([.worked: 6]))
        #expect(some.toneGathers == 1)
    }

    @Test func aToneLayersCoverFollowsANumber() throws {
        let red = Tone.toneStill("red", Tone.block(tone: 255, surface: 0))
        let blue = Self.following(
            Tone.toneStill("blue", Tone.block(tone: 255, surface: 1)), .cover, .number(.waited), [(0, 0), (40, 1)])
        let scene = GlyphScene(
            theme: Tone.theme([red, blue], surfaces: [Tone.plain(Tone.red), Tone.plain(Tone.blueInk)]),
            world: { WorldInputs() })
        let region = Tone.region(left: 1440)
        func blueShare(_ minutes: Double, tick: Int) throws -> Double {
            let (image, _) = try render(scene, tick: tick, signals: Self.pinned([.waited: minutes]))
            let list = Tone.pixels(image, x: region.x, y: region.y)
            #expect(list.allSatisfy { $0 == Scene.red || $0 == Tone.blue }, "at \(minutes) minutes")
            return Tone.share(list) { $0 == Tone.blue }
        }
        #expect(try blueShare(0, tick: 0) == 0)
        let half = try blueShare(20, tick: 1)
        #expect(abs(half - 0.5) <= 0.05, "at 20 minutes: \(half)")
        #expect(try blueShare(40, tick: 2) == 1)
    }

    @Test func aLiftFollowsTheMoon() throws {
        let still = Tone.toneStill("tone", Tone.block(tone: 64))
        let lift = Tone.toneStill("lift", Tone.block(tone: 128), lift: true)
        let surfaces = [Tone.blackAndWhite()]
        let region = Tone.region(left: 1440)
        func pixels(_ theme: GlyphTheme, moonlight: Double = 0) throws -> [RGB] {
            let (image, _) = try render(theme, signals: Self.pinned([.moonlight: moonlight]))
            return Tone.pixels(image, x: region.x, y: region.y)
        }
        let followed = Tone.theme(
            [still, Self.following(lift, .lift, .number(.moonlight), [(0, 0), (1, 1)])], surfaces: surfaces)
        let alone = try pixels(Tone.theme([still], surfaces: surfaces))
        let lifted = try pixels(Tone.theme([still, lift], surfaces: surfaces))
        #expect(Tone.share(lifted, Tone.isWhite) > Tone.share(alone, Tone.isWhite) + 0.25)
        #expect(try pixels(followed, moonlight: 0) == alone)
        #expect(try pixels(followed, moonlight: 1) == lifted)
    }

    @Test func whatFeedsTheGlowFollowsANumber() throws {
        // The taking block at tone cell 128, surface 0; the emitting one just left of it, at 64, surface 1, in a layer
        // of its own whose emit follows the activity.
        var taking = Tone.blackAndWhite()
        taking.takes = 2
        let taker = Tone.toneStill("taker", Tone.block(tone: 64))
        let emitter = Self.following(
            Tone.toneStill("emitter", Tone.block(tone: 255, surface: 1, column: 64)), .emit, .number(.activity),
            [(0, 0), (1, 1)])
        let feeds = GlyphSurface(ramp: [Tone.black, Tone.whiteInk], emits: GlyphEmit(strength: 1, reach: .near))
        let theme = Light.theme([emitter, taker], surfaces: [taking, feeds])
        func share(_ theme: GlyphTheme, _ signals: SceneSignals) throws -> Double {
            let (image, _) = try render(theme, signals: signals)
            return Tone.share(Light.pixels(image, Light.block), Tone.isWhite)
        }
        // A tab works and nothing has happened: the activity's floor.
        let floor = try share(theme, Self.pinned([:], working: true))
        let full = try share(theme, Self.pinned([.activity: 1], working: true))
        #expect(full > floor, "at 1 \(full), at the floor \(floor)")
        let alone = try share(Light.theme([taker], surfaces: [taking, feeds]), SceneSignals())
        #expect(floor > alone)
        #expect(try share(theme, Self.pinned([.activity: 0], working: true)) == alone)
    }

    @Test func whatFeedsTheGlowFollowsANumberInAThemeOfEverySurface() throws {
        // As above, in a theme of 64 surfaces: the records the number scales are then more than a draw's own bytes
        // hold, and the glow still follows it.
        var taking = Tone.blackAndWhite()
        taking.takes = 2
        let taker = Tone.toneStill("taker", Tone.block(tone: 64))
        let emitter = Self.following(
            Tone.toneStill("emitter", Tone.block(tone: 255, surface: 1, column: 64)), .emit, .number(.activity),
            [(0, 0), (1, 1)])
        let feeds = GlyphSurface(ramp: [Tone.black, Tone.whiteInk], emits: GlyphEmit(strength: 1, reach: .near))
        let rest = Array(repeating: Tone.plain(Tone.red), count: GlyphCaps.surfaces - 2)
        let theme = Light.theme([emitter, taker], surfaces: [taking, feeds] + rest)
        func share(_ theme: GlyphTheme, _ signals: SceneSignals) throws -> Double {
            let (image, _) = try render(theme, signals: signals)
            return Tone.share(Light.pixels(image, Light.block), Tone.isWhite)
        }
        let floor = try share(theme, Self.pinned([:], working: true))
        let full = try share(theme, Self.pinned([.activity: 1], working: true))
        #expect(full > floor, "at 1 \(full), at the floor \(floor)")
        let alone = try share(Light.theme([taker], surfaces: [taking, feeds] + rest), SceneSignals())
        #expect(floor > alone)
        #expect(try share(theme, Self.pinned([.activity: 0], working: true)) == alone)
    }

    @Test func aLayersPlaceFollowsANumberAndItsDotsGoWithIt() throws {
        // A dithered block in blue noise, 64 × 64 texels of a point, so a move of 8 pixels that left the threshold on
        // the canvas would show another pattern (Bayer's half-tone is a checkerboard a move of half its period keeps).
        let moved = Self.following(
            Tone.toneStill("moved", Tone.block(tone: 128)), .column, .number(.moonBearing), [(-10, -5), (10, 5)])
        let still = Tone.toneStill("still", Tone.block(tone: 128, row: 256))
        let scene = GlyphScene(
            theme: Tone.theme([moved, still], surfaces: [Tone.blackAndWhite(threshold: .blue)]), world: { WorldInputs() })
        let (at0, stats) = try render(scene, tick: 0, signals: Self.pinned([.moonBearing: 0]))
        let (at4, _) = try render(scene, tick: 1, signals: Self.pinned([.moonBearing: 4]))
        #expect(stats.follows == 1)
        // A bearing of 4 is a move of 2 cells, 4 tone cells, 8 pixels.
        let block = Tone.region(left: 1440)
        let shifted = (x: block.x.lowerBound + 8..<block.x.upperBound + 8, y: block.y)
        let before = Tone.pixels(at0, x: block.x, y: block.y)
        #expect(Set(before).count == 2, "the block is dithered")
        #expect(Tone.pixels(at4, x: shifted.x, y: shifted.y) == before)
        let other = Tone.region(left: 1440, row: 256)
        #expect(Tone.pixels(at4, x: other.x, y: other.y) == Tone.pixels(at0, x: other.x, y: other.y))
    }

    /// A lift carries no mover (R3): moved, it is laid at its move, and the dots it lifts keep their own threshold, so
    /// it is drawn as the same lift laid there by hand.
    @Test func aMovedLiftIsLaidAtItsMoveOverDotsThatStay() throws {
        let ground = Tone.toneStill("ground", Tone.block(tone: 64, column: 96, side: 128))
        let surfaces = [Tone.blackAndWhite(threshold: .blue)]
        let moved = Self.following(
            Tone.toneStill("lift", Tone.block(tone: 128), lift: true), .column, .number(.moonBearing),
            [(-10, -5), (10, 5)])
        let laid = Tone.toneStill("lift", Tone.block(tone: 128, column: 132), lift: true)
        let region = Tone.region(left: 1440, column: 96, side: 128)
        let (followed, _) = try render(
            Tone.theme([ground, moved], surfaces: surfaces), signals: Self.pinned([.moonBearing: 4]))
        let (byHand, _) = try render(Tone.theme([ground, laid], surfaces: surfaces))
        let (unlifted, _) = try render(Tone.theme([ground], surfaces: surfaces))
        let pixels = Tone.pixels(followed, x: region.x, y: region.y)
        #expect(pixels == Tone.pixels(byHand, x: region.x, y: region.y))
        #expect(pixels != Tone.pixels(unlifted, x: region.x, y: region.y))
    }

    /// A theme's window is asked again for the number stamps alone only when the theme reads a number: by a follow, or
    /// by a condition `in:`, negated or not.
    @Test func aSceneReadsNumbersWhenAConditionAsksOneNegatedOrNot() {
        func reads(_ when: [String]) -> Bool {
            GlyphScene(
                theme: Tone.theme([Tone.toneStill("tone", Tone.block(tone: 255), when: when)], surfaces: [Tone.plain(1)]),
                world: { WorldInputs() }
            ).readsNumbers
        }
        #expect(reads(["in:waited:5:45"]))
        #expect(reads(["!in:activity:0:0.5"]))
        #expect(!reads(["asking"]))
        var pond = GlyphWavesTests.theme()
        pond.stack = [.field(
            name: "water", .waves(GlyphWavesTests.waves), when: ["rain"],
            follows: [GlyphFollows(of: .wind, param: "live", from: 0.4, to: 0.55, low: 3, high: 12)])]
        #expect(!GlyphScene(theme: pond, world: { WorldInputs() }).readsNumbers)
    }

    /// A theme that asks for a stall turns by the number `quiet`, so its window is asked again when only the quiet
    /// moved, negated or not.
    @Test func aSceneThatAsksForAStallReadsNumbers() {
        func reads(_ when: [String]) -> Bool {
            GlyphScene(
                theme: Tone.theme([Tone.toneStill("tone", Tone.block(tone: 255), when: when)], surfaces: [Tone.plain(1)]),
                world: { WorldInputs() }
            ).readsNumbers
        }
        #expect(reads(["stalled"]))
        #expect(reads(["!stalled"]))
        #expect(!reads(["limited"]))
    }

    /// A sinking cell of no coverage of its own replaces the sinking cell under it (one level of under, R3), with no
    /// cover following anything: what shows is the full cell under both.
    @Test func aCellOfNoCoverageStillReplacesTheSinkingCellUnderIt() throws {
        let red = Tone.toneStill("red", Tone.block(tone: 255, surface: 0))
        let green = Tone.toneStill("green", Tone.block(tone: 255, surface: 1, coverage: 15 - 1))
        let none = Tone.toneStill("none", Tone.block(tone: 255, surface: 2, coverage: 0))
        let surfaces = [Tone.plain(Tone.red), Tone.plain(Tone.greenInk), Tone.plain(Tone.blueInk)]
        let region = Tone.region(left: 1440)
        let (under, _) = try render(Tone.theme([red, green], surfaces: surfaces))
        #expect(Tone.pixels(under, x: region.x, y: region.y).contains(Scene.green))
        let (over, _) = try render(Tone.theme([red, green, none], surfaces: surfaces))
        #expect(Tone.pixels(over, x: region.x, y: region.y).allSatisfy { $0 == Scene.red })
    }

    /// A mover's offset is the pixel where the image's tone lattice begins the moved tone cell, either way, also at a
    /// fit whose cell is not a whole number of tone cells' pixels (a cell of 5 pixels, a tone of 2): the image puts
    /// pixel j, from the lattice's corner, in tone cell ⌊(j + ½) / 2.5⌋.
    @Test func aMoversOffsetIsWhereTheGridPlacesItsToneCells() {
        let fit = GlyphFit(desired: 1.25, cell: Tone.canvas.cell, density: 1, pixelsPerPoint: 2, tone: 1)
        #expect(fit.cellPixels.width == 5)
        let grid = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: Tone.canvas, fit: fit)
        let side = Double(fit.cellPixels.width) / 2
        // The first pixel the image counts in tone cell `k`.
        func first(_ k: Int) -> Int32 { Int32((-100...100).first { (Double($0) + 0.5) / side >= Double(k) }!) }
        let ks = Array(-4...4)
        let offsets = GlyphTones.movers(ks.map { SIMD2(Int32($0), Int32(-$0)) }, grid: grid, tone: 2)
        for (k, offset) in zip(ks, offsets) {
            #expect(offset == SIMD2(first(k), first(-k)), "\(k) tone cells: \(offset)")
        }
    }

    @Test func aCommitsPulseLiftsACloudsGlossForAMoment() throws {
        // Task 6's patch whose normal mirrors the light to the eye, in a glossy surface whose gloss follows a commit.
        let h = SIMD3<Double>(1, 0, -1) / 2.0.squareRoot()
        let columns = 104..<136, rows = 268..<300
        let points = Cloud.patch(columns: columns, rows: rows, light: 128, normal: h)
        var glossy = Tone.blackAndWhite()
        glossy.gloss = GlyphSurface.Gloss(strength: 1, tightness: 32)
        let cloud = Self.following(
            Cloud.cloud(points, light: [1, 0, 0], ambient: 0), .gloss,
            .pulse(event: GlyphEvent.commit.rawValue, seconds: 2), [(0, 0), (1, 1)])
        let theme = Cloud.theme([cloud], surfaces: [glossy])
        var committed = SceneSignals()
        committed.commits = 1
        committed.commitAt = Scene.noon
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let (at, _) = try render(scene, tick: 0, date: Scene.noon, signals: committed)
        let (after, _) = try render(scene, tick: 72, date: Scene.noon.addingTimeInterval(3), signals: committed)
        let (never, _) = try render(theme)
        let lit = Cloud.white(at, columns: columns, rows: rows)
        let later = Cloud.white(after, columns: columns, rows: rows)
        #expect(lit > later + 0.25, "at the commit \(lit), three seconds after \(later)")
        #expect(
            Cloud.pixels(after, columns: columns, rows: rows) == Cloud.pixels(never, columns: columns, rows: rows))
    }

    @Test func aStillSceneIsDrawnAgainWhenAFollowedNumberHasPassedAStep() throws {
        func revisions(_ theme: GlyphTheme) throws -> (Double) -> Int? {
            let scene = GlyphScene(theme: theme, world: { WorldInputs() })
            _ = try render(scene)
            var tick = 0
            return { minutes in
                tick += 1
                return scene.revision(
                    layer: 0,
                    frame: Scene.frame(
                        960, 600, textRight: 720, tick: tick, still: true, signals: Self.pinned([.waited: minutes])))
            }
        }
        let cover = try revisions(Tone.theme(
            [Self.following(Tone.toneStill("tone", Tone.block(tone: 255)), .cover, .number(.waited), [(0, 0), (40, 1)])],
            surfaces: [Tone.blackAndWhite()]))
        let at20 = cover(20)
        #expect(cover(20.01) == at20)
        #expect(cover(21) != at20)

        // Parts of a dot each, the first so many of four as the wait goes, ten minutes a part.
        let dots = (0..<4).map { Scene.dot($0, 0, ink: 1) }
        let parts = GlyphEntry.layer(GlyphLayer(
            name: "parts", kind: .parts, every: 1,
            frames: (0..<4).map { GlyphFrame(first: $0, shades: 0, puts: 1) }, cells: Scene.cells(dots),
            follows: [GlyphLayerFollow(
                what: .count,
                follow: GlyphFollow(
                    of: .number(.waited), line: [GlyphFollowPoint(at: 0, value: 0), GlyphFollowPoint(at: 40, value: 4)]))]))
        let counted = try revisions(Scene.theme(stack: [parts]))
        let one = counted(12)
        #expect(counted(13) == one)
        #expect(counted(18) != one)
    }

    @Test func aCloudGrowsOnePointAtATimeInAStillScene() throws {
        // A thousand points, one a tone cell, 20 columns of 50 drawn a column at a time from the left.
        let cloud = Self.following(
            Cloud.cloud(Cloud.patch(columns: 100..<120, rows: 100..<150)), .points, .number(.worked), [(0, 0), (1, 1)])
        let scene = GlyphScene(theme: Cloud.theme([cloud], surfaces: [Tone.blackAndWhite()]), world: { WorldInputs() })
        func drawn(_ image: RGBAImage) -> Int {
            (100..<120).reduce(0) { sum, c in
                sum + (100..<150).filter { r in
                    Cloud.pixels(image, columns: c..<c + 1, rows: r..<r + 1).allSatisfy(Tone.isWhite)
                }.count
            }
        }
        var tick = 0
        func revision(_ worked: Double) -> Int? {
            tick += 1
            return scene.revision(
                layer: 0,
                frame: Scene.frame(
                    960, 600, textRight: 720, tick: tick, still: true, signals: Self.pinned([.worked: worked])))
        }
        #expect(drawn(try render(scene, signals: Self.pinned([.worked: 0.5])).image) == 500)
        let half = revision(0.5)
        #expect(drawn(try render(scene, tick: 1, signals: Self.pinned([.worked: 0.501])).image) == 501)
        #expect(revision(0.501) != half)
    }

    @Test func aSceneAsksOnlyForTheFollowsOfWhatShows() throws {
        let layer = Self.following(
            Tone.toneStill("tone", Tone.block(tone: 255), when: ["asking"]), .cover, .number(.waited), [(0, 0), (40, 1)])
        let scene = GlyphScene(
            theme: Tone.theme([layer], surfaces: [Tone.blackAndWhite()]), world: { WorldInputs() })
        let (_, unasked) = try render(scene, tick: 0)
        #expect(unasked.follows == 0)
        let (_, asked) = try render(scene, tick: 1, signals: Scene.asking)
        #expect(asked.follows == 1)

        // The pond's water follows only today's pair on the wind, which the moment works out: it asks none.
        var pond = GlyphWavesTests.theme()
        pond.stack = [.field(
            name: "water", .waves(GlyphWavesTests.waves), when: [],
            follows: [GlyphFollows(of: .wind, param: "live", from: 0.4, to: 0.55, low: 3, high: 12)])]
        let (_, pondStats) = try render(GlyphScene(theme: pond, world: { WorldInputs() }))
        #expect(pondStats.follows == 0)
        #expect(!GlyphTraits(of: pond).follows)
    }
}
