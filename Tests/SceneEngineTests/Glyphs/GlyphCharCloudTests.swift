import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A cloud of points gathered into the cells (R8): each cell its nearest point's character, the one that point's light
/// has on the cloud's ramp, laid at the cloud's place in the stack, under what comes after it and over what comes
/// before, faded as cells are, turning with the cloud and standing in a still scene; a theme where none shows gathers
/// nothing, a shining point still feeds the glow, and a hand-made model is drawn at its bounds.
///
/// The canvas is 60 × 100 cells of 4 × 6 pt (240 × 600 pt) anchored top at the window's right edge, drawn at scale 1 on
/// a screen of 2 pixels a point: cell (c, r) has its top-left pixel at (1920 − 8 (60 − c), 12 r) and is 8 × 12 pixels,
/// the characters' level 2 texel for pixel. The characters are made by hand, character k full in the leftmost k
/// quarters of its width and empty right of them, so which one a cell shows is read from its columns: 2 k of its 8.
/// The points are flat and the fog starts past them, so a point's light is its own; the camera stands at (0, 0, −10)
/// looking at the origin over 90 degrees, its focal length 300 pt, so a point is put in a cell by working back from
/// the cell's centre at its depth.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphCharCloudTests {
    typealias Scene = GlyphSceneTests
    typealias Cloud = GlyphCloudSceneTests
    typealias Glow = GlyphGlowTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// `scene` in a 960 × 600 window with the text to `textRight`, its pixels and what the frame encoded.
    func render(
        _ scene: GlyphScene, tick: Int = 0, still: Bool = false, signals: SceneSignals = SceneSignals(),
        textRight: Double = 720
    ) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        let image = try OffscreenRender.render(
            glyphs: scene,
            frame: Scene.frame(960, 600, textRight: textRight, tick: tick, still: still, signals: signals),
            scale: 2, renderer: renderer)
        return (image, try #require(scene.stats(view: 1)))
    }

    func render(
        _ theme: GlyphTheme, tick: Int = 0, still: Bool = false, signals: SceneSignals = SceneSignals(),
        textRight: Double = 720
    ) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        try render(
            GlyphScene(theme: theme, world: { WorldInputs() }), tick: tick, still: still, signals: signals,
            textRight: textRight)
    }

    // MARK: Themes

    static let cell = GlyphCellSize(width: 4, height: 6)
    static let blue = RGB(r: 0, g: 0, b: 255)
    /// Ink 0 black, 1 red, 2 green, 3 blue.
    static let inks = [Scene.black, Scene.red, Scene.green, blue]

    /// Characters whose images are `fill(character, level, column, row)`, laid as the block holds them: level 0 of
    /// every character in order, then level 1, 2 and 3, each row-major from the top-left. (`GlyphCharsFileTests`'
    /// helper.)
    static func chars(_ set: String, fill: (Int, Int, Int, Int) -> UInt8) -> GlyphChars {
        let count = set.unicodeScalars.count
        var images = Data()
        for level in 0..<4 {
            let width = cell.width * (8 >> level), height = cell.height * (8 >> level)
            for i in 0..<count {
                for row in 0..<height {
                    for column in 0..<width { images.append(fill(i, level, column, row)) }
                }
            }
        }
        return GlyphChars(set: set, images: images)
    }

    /// Five characters, k full in the leftmost k quarters of its width: none, a quarter, a half, three quarters, all.
    static let quarters = chars("abcde") { i, level, column, _ in
        column * 4 < GlyphChars.side(of: cell, level: level).width * i ? 255 : 0
    }

    /// A material of the characters `among`, its light times `gain` and its ink dimmed by `dim`.
    static func material(among: [Int] = [0, 1, 2, 3, 4], gain: Double = 1, dim: Double = 1) -> GlyphMaterial {
        GlyphMaterial(among: among, gain: gain, dim: dim)
    }

    /// A theme of `stack` on a canvas `columns` cells across and 100 down, with `chars` and `materials`, its ground
    /// `ground`.
    static func theme(
        _ stack: [GlyphEntry], columns: Int = 60, chars: GlyphChars? = quarters, glow: GlyphGlow? = nil,
        materials: [GlyphMaterial] = [material()], ground: GlyphCanvas.Ground = .soft
    ) -> GlyphTheme {
        var theme = Scene.theme(
            canvas: GlyphCanvas(
                columns: columns, rows: 100, anchor: .top, cell: cell, densities: [1], ground: ground),
            stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: inks)], stack: stack)
        theme.chars = chars
        theme.glow = glow
        theme.materials = materials
        return theme
    }

    /// A flat point of material `material` that lands in the middle of canvas cell (c, r), moved by (dx, dy) pt, at
    /// `z` from the plane the camera looks at, on a canvas whose middle is `middle` pt across.
    static func point(
        _ column: Int, _ row: Int, z: Double = 0, light: Int = 255, ink: Int = 1, dx: Double = 0, dy: Double = 0,
        middle: Double = 120, material: Int = 0
    ) -> GlyphCloudPoint {
        let x = 4 * Double(column) + 2 + dx, y = 6 * Double(row) + 3 + dy, depth = 10 + z
        var point = Cloud.point(
            (x - middle) * depth / 300, -(y - 300) * depth / 300, z, light: light, size: 1, ink: ink)
        point.material = material
        return point
    }

    /// A cloud of `points` in characters, each in the material it names.
    static func cloud(
        _ points: [GlyphCloudPoint], name: String = "cloud", when: [String] = [], middle: Double = 120, emitters: Int = 0,
        emit: GlyphEmit? = nil, motion: GlyphCloudMotion? = nil
    ) -> GlyphEntry {
        var model = Cloud.model(
            camera: GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [middle, 300], motion: motion),
            fog: [1024, 1024], emitters: emitters)
        model.chars = true
        var records = Data()
        for point in points { point.append(to: &records) }
        return Cloud.layer(records, puts: points.count, name: name, when: when, emit: emit, model: model)
    }

    /// The same points as a cloud of dots.
    static func dots(_ points: [GlyphCloudPoint]) -> GlyphEntry {
        var records = Data()
        for point in points { point.append(to: &records) }
        return Cloud.layer(records, puts: points.count, model: Cloud.model(fog: [1024, 1024]))
    }

    /// A put of `mark` in ink `ink` on a ground of `ground` sevenths of it.
    static func put(_ column: Int, _ row: Int, mark: GlyphMark, ink: Int = 2, ground: Int = 0) -> GlyphCell {
        let size = mark == .lens ? GlyphMark.lensSize(angle: 0, weight: 2) : mark == .none ? 0 : 63
        return .put(column: column, row: row, mark: mark, size: size, ink: ink, through: 0, ground: ground)
    }

    // MARK: Pixels

    /// Canvas cell (c, r)'s pixels, row by row, on a canvas `columns` cells across.
    static func pixels(_ image: RGBAImage, _ column: Int, _ row: Int, columns: Int = 60) -> [[RGB]] {
        let x = 1920 - 8 * (columns - column), y = 12 * row
        return (0..<12).map { dy in (0..<8).map { dx in Scene.pixel(image, x + dx, y + dy) } }
    }

    /// What cell (c, r) shows over `bare`, the same frame without its clouds: the character whose columns are those
    /// in which every pixel differs from `bare`'s, counted from the left, 2 a quarter (nil when the pixels that
    /// differ are not whole columns from the left), and the colours of the pixels that differ.
    static func shows(_ image: RGBAImage, over bare: RGBAImage, _ column: Int, _ row: Int, columns: Int = 60)
        -> (character: Int?, inks: Set<RGB>)
    {
        let drawn = pixels(image, column, row, columns: columns), under = pixels(bare, column, row, columns: columns)
        var differs: [Int] = [], inks = Set<RGB>()
        for x in 0..<8 {
            let changed = (0..<12).filter { drawn[$0][x] != under[$0][x] }
            changed.forEach { inks.insert(drawn[$0][x]) }
            differs.append(changed.count)
        }
        let whole = differs.prefix { $0 == 12 }.count
        let clean = differs.dropFirst(whole).allSatisfy { $0 == 0 } && whole % 2 == 0
        return (clean ? whole / 2 : nil, inks)
    }

    static func brightness(_ c: RGB) -> Int { Int(c.r) + Int(c.g) + Int(c.b) }

    /// The cells of `rows` in which any pixel is not black.
    static func lit(_ image: RGBAImage, rows: [Int]) -> Set<[Int]> {
        Set(rows.flatMap { r in
            (0..<60).filter { c in pixels(image, c, r).joined().contains { $0 != Scene.black } }.map { [$0, r] }
        })
    }

    // MARK: Tests

    @Test func aCellShowsTheCharacterItsPointsLightHasOnTheRamp() throws {
        // A quarter, a half and all of a point's light: 0.251 × 5, 0.502 × 5 and 1 × 5 fall on characters 1, 2 and
        // 4 of the five.
        let points = [Self.point(10, 20, light: 64), Self.point(14, 20, light: 128), Self.point(18, 20, light: 255)]
        let image = try render(Self.theme([Self.cloud(points)], materials: [Self.material(dim: 0.3)])).image
        let bare = try render(Self.theme([])).image
        let shown = [10, 14, 18].map { Self.shows(image, over: bare, $0, 20) }
        #expect(shown.map(\.character) == [1, 2, 4])
        #expect(shown.allSatisfy { $0.inks.count == 1 }, "\(shown.map(\.inks))")
        let lights = shown.map { $0.inks.map(Self.brightness).max() ?? 0 }
        #expect(lights[0] < lights[1] && lights[1] < lights[2], "\(lights)")
    }

    @Test func aNearerPointHidesAFartherOneInItsCell() throws {
        let bare = try render(Self.theme([])).image
        // Red first in the buffer, blue after it.
        func cell(red: Double, blue: Double) throws -> (character: Int?, inks: Set<RGB>) {
            let points = [
                Self.point(20, 30, z: red, light: 255, ink: 1), Self.point(20, 30, z: blue, light: 64, ink: 3),
            ]
            return Self.shows(try render(Self.theme([Self.cloud(points)])).image, over: bare, 20, 30)
        }
        let blueNear = try cell(red: 5, blue: -5)
        #expect(blueNear.character == 1 && blueNear.inks == [Self.blue], "\(blueNear)")
        let redNear = try cell(red: -5, blue: 5)
        #expect(redNear.character == 4 && redNear.inks == [Scene.red], "\(redNear)")
    }

    @Test func aCellHoldsOneCharacterHoweverManyPointsLandInIt() throws {
        // Fifty points over cell (30, 40), red and blue by turns, at depths from −5 to +4.8 and lights all over the
        // ramp; the nearest, at −6, is a blue one of half its light.
        let points = (0..<50).map { i in
            Self.point(
                30, 40, z: -5 + Double(i) * 0.2, light: 10 + (i * 37) % 240, ink: i % 2 == 0 ? 1 : 3,
                dx: Double(i % 7) / 3 - 1, dy: Double(i % 11) / 2.5 - 2)
        } + [Self.point(30, 40, z: -6, light: 128, ink: 3)]
        let image = try render(Self.theme([Self.cloud(points)])).image
        let colours = Set(Self.pixels(image, 30, 40).joined())
        #expect(colours == [Scene.black, Self.blue], "\(colours)")
        for (dc, dr) in [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)] {
            let around = Set(Self.pixels(image, 30 + dc, 40 + dr).joined())
            #expect(around == [Scene.black], "cell (\(30 + dc), \(40 + dr)) holds \(around)")
        }
    }

    @Test func aCellNoPointLandsInIsLeftAsItLies() throws {
        // Lenses in two cells on a ground of three sevenths of green; a point of half light in the right one.
        let lenses = Scene.still("lenses", [40, 44].map { Self.put($0, 50, mark: .lens, ground: 3) })
        let grounds = Scene.still("grounds", [40, 44].map { Self.put($0, 50, mark: .none, ground: 3) })
        let image = try render(Self.theme([lenses, Self.cloud([Self.point(44, 50, light: 128)])])).image
        let still = try render(Self.theme([lenses])).image
        let ground = try render(Self.theme([grounds])).image
        #expect(Self.pixels(image, 40, 50) == Self.pixels(still, 40, 50), "the lens without a point is not as it lies")
        let shown = Self.shows(image, over: ground, 44, 50)
        #expect(shown.character == 2 && shown.inks == [Scene.red], "\(shown)")
    }

    @Test func aDarkPointTakesTheRampsFirstCharacterAndStillHides() throws {
        let lens = Scene.still("lens", [Self.put(40, 50, mark: .lens, ground: 3)])
        let ground = Scene.still("ground", [Self.put(40, 50, mark: .none, ground: 3)])
        let image = try render(Self.theme([lens, Self.cloud([Self.point(40, 50, light: 0)])])).image
        let bare = try render(Self.theme([ground])).image
        #expect(Self.pixels(image, 40, 50) == Self.pixels(bare, 40, 50), "the cell is not its ground alone")
    }

    @Test func aLayerAfterTheCloudInTheStackLiesOverItsCharacters() throws {
        let dot = Scene.still("dot", [Self.put(24, 60, mark: .dot)])
        let cloud = Self.cloud([Self.point(24, 60)])
        let after = try render(Self.theme([cloud, dot])).image
        let alone = try render(Self.theme([dot])).image
        #expect(Self.pixels(after, 24, 60) == Self.pixels(alone, 24, 60), "the dot after the cloud is not over it")
        let before = try render(Self.theme([dot, cloud])).image
        let held = Set(Self.pixels(before, 24, 60).joined())
        #expect(held == [Scene.red], "the cloud before the dot is not over it: \(held)")
    }

    static let turn = GlyphCloudMotion.turn(ticks: GlyphCaps.turnTicks.lowerBound, pivot: [0, 0], reverse: false)
    /// Three cells left of the pivot's column, between canvas columns 29 and 30.
    static let turning = [point(10, 20), point(20, 25), point(25, 30)]

    @Test func theCharactersTurnWithTheCloud() throws {
        let theme = Self.theme([Self.cloud(Self.turning, motion: Self.turn)])
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let bare = try render(Self.theme([])).image
        let first = try render(scene, tick: 0).image
        let later = try render(scene, tick: GlyphCaps.turnTicks.lowerBound / 2).image
        let start = Self.lit(first, rows: [20, 25, 30]), half = Self.lit(later, rows: [20, 25, 30])
        #expect(start == [[10, 20], [20, 25], [25, 30]])
        #expect(half == Set(start.map { [59 - $0[0], $0[1]] }), "\(half)")
        // Each a character, not a dot.
        for (image, cells) in [(first, start), (later, half)] {
            for cell in cells {
                #expect(Self.shows(image, over: bare, cell[0], cell[1]).character == 4, "cell \(cell)")
            }
        }
    }

    @Test func aStillSceneShowsItsCloudOfCharactersStandingStill() throws {
        let theme = Self.theme([Self.cloud(Self.turning, motion: Self.turn)])
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let first = try render(scene, tick: 0, still: true).image
        let later = try render(scene, tick: 100, still: true).image
        #expect(first == later)
        let bare = try render(Self.theme([])).image
        let moving = try render(theme, tick: 0).image
        #expect(Self.lit(first, rows: [20, 25, 30]) == Self.lit(moving, rows: [20, 25, 30]))
        for (c, r) in [(10, 20), (20, 25), (25, 30)] {
            #expect(Self.shows(first, over: bare, c, r).character == 4, "cell (\(c), \(r))")
        }
    }

    @Test func aCloudOfCharactersIsFadedTowardTheTextAsCellsAre() throws {
        // A canvas of 128 columns, 512 pt, from 448 pt; with the text to 718 the fade begins at 558 pt, pixel 1 116,
        // within the grid's first column (556 to 560 pt, canvas column 27). Every cell of row 10 lit in full.
        let points = (27..<128).map { Self.point($0, 10, middle: 256) }
        let theme = Self.theme([Self.cloud(points, middle: 256)], columns: 128)
        let image = try render(theme, textRight: 718).image
        let bare = try render(Self.theme([], columns: 128), textRight: 718).image
        #expect(
            !Scene.any(image, x: 0..<1116, y: 0..<1200) { $0 != Scene.black }, "something is drawn left of the fade")
        for column in [100, 120] {
            #expect(Self.shows(image, over: bare, column, 10, columns: 128).character == 4, "column \(column)")
        }
    }

    @Test func ofTwoCloudsInCharactersTheOneThatShowsIsDrawn() throws {
        // A, shown only while asking: a far red point of full light in (10, 20) and one in (12, 20). B, always: a
        // near blue one of a quarter's light in (10, 20) and one of half its light in (14, 20). Between them a still
        // of green dots in (12, 20) and (14, 20).
        let a = Self.cloud([Self.point(10, 20, z: 5), Self.point(12, 20)], name: "a", when: ["asking"])
        let b = Self.cloud(
            [Self.point(10, 20, z: -5, light: 64, ink: 3), Self.point(14, 20, light: 128, ink: 3)], name: "b")
        let dots = Scene.still("dots", [Self.put(12, 20, mark: .dot), Self.put(14, 20, mark: .dot)])
        let scene = GlyphScene(theme: Self.theme([a, dots, b]), world: { WorldInputs() })
        let still = try render(Self.theme([dots])).image
        let bare = try render(Self.theme([])).image

        let one = try render(scene).image
        let near = Self.shows(one, over: bare, 10, 20)
        #expect(near.character == 1 && near.inks == [Self.blue], "\(near)")
        #expect(Self.pixels(one, 12, 20) == Self.pixels(still, 12, 20), "the hidden cloud is drawn")
        // B lies at its own place, over the dots.
        let over = Self.shows(one, over: bare, 14, 20)
        #expect(over.character == 2 && over.inks == [Self.blue], "\(over)")

        let both = try render(scene, tick: 1, signals: Scene.asking).image
        let nearer = Self.shows(both, over: bare, 10, 20)
        #expect(nearer.character == 1 && nearer.inks == [Self.blue], "\(nearer)")
        // Both laid at A's place, under the dots.
        #expect(Self.pixels(both, 12, 20) == Self.pixels(still, 12, 20), "the dots are not over A's character")
        #expect(Self.pixels(both, 14, 20) == Self.pixels(still, 14, 20), "the dots are not over B's character")
    }

    @Test func aThemeWithoutAShowingCloudOfCharactersGathersNothing() throws {
        let dot = Scene.still("dot", [Self.put(5, 5, mark: .dot)])
        let points = [Self.point(10, 20)]
        let dots = try render(Self.theme([dot, Self.dots(points)])).stats
        #expect(dots.gathers == 0)
        let hidden = try render(Self.theme([dot, Self.cloud(points, when: ["asking"])])).stats
        let without = try render(Self.theme([dot])).stats
        #expect(hidden.gathers == 0)
        #expect(hidden.passes == without.passes, "\(hidden.passes) passes, \(without.passes) without the cloud")
        let shown = try render(Self.theme([dot, Self.cloud(points)])).stats
        #expect(shown.gathers == 1)
    }

    @Test func aShiningPointOfACloudInCharactersStillFeedsTheGlow() throws {
        // A dim grey-green dot two cells right of the shining point.
        let dot = Scene.still("dot", [.put(column: 22, row: 20, mark: .dot, size: 63, ink: 2, through: 0, ground: 1)])
        func image(emitters: Int) throws -> RGBAImage {
            let cloud = Self.cloud(
                [Self.point(20, 20)], emitters: emitters, emit: GlyphEmit(strength: 1, reach: .near))
            return try render(Self.theme([dot, cloud], glow: Glow.glow())).image
        }
        let shining = try image(emitters: 1), dim = try image(emitters: 0)
        func centre(_ image: RGBAImage) -> Int { Self.brightness(Self.pixels(image, 22, 20)[6][4]) }
        #expect(centre(shining) > centre(dim), "\(centre(shining)) against \(centre(dim))")
    }

    /// Material A of all five characters, B of characters 4 and 3, both lit in full.
    static let a = material(), b = material(among: [4, 3])

    @Test func twoPointsOfOneLightAndTwoMaterialsShowTwoCharacters() throws {
        let bare = try render(Self.theme([])).image
        // All of a point's light falls on A's step 4 and B's step 1; 0.251 of it on A's step 1 and B's step 0.
        for (light, expected) in [(255, [4, 3]), (64, [1, 4])] {
            let points = [Self.point(10, 20, light: light, material: 0), Self.point(14, 20, light: light, material: 1)]
            let image = try render(Self.theme([Self.cloud(points)], materials: [Self.a, Self.b])).image
            let shown = [10, 14].map { Self.shows(image, over: bare, $0, 20).character }
            #expect(shown == expected, "light \(light)")
        }
    }

    @Test func theNearestPointWinsItsCellAcrossCloudsAndMaterials() throws {
        let bare = try render(Self.theme([])).image
        // A red point of A in one cloud, a blue one of B in another, in the same cell.
        func cell(red: Double, blue: Double) throws -> (character: Int?, inks: Set<RGB>) {
            let reds = Self.cloud([Self.point(20, 30, z: red, ink: 1, material: 0)], name: "reds")
            let blues = Self.cloud([Self.point(20, 30, z: blue, ink: 3, material: 1)], name: "blues")
            let image = try render(Self.theme([reds, blues], materials: [Self.a, Self.b])).image
            return Self.shows(image, over: bare, 20, 30)
        }
        let blueNear = try cell(red: 5, blue: -5)
        #expect(blueNear.character == 3 && blueNear.inks == [Self.blue], "\(blueNear)")
        let redNear = try cell(red: -5, blue: 5)
        #expect(redNear.character == 4 && redNear.inks == [Scene.red], "\(redNear)")
    }

    @Test func aMaterialOfOneCharacterIsDarkerAndLighterInIt() throws {
        let bare = try render(Self.theme([])).image
        let points = [Self.point(10, 20, light: 64), Self.point(14, 20, light: 255)]
        let image = try render(
            Self.theme([Self.cloud(points)], materials: [Self.material(among: [2], dim: 0)])).image
        let shown = [10, 14].map { Self.shows(image, over: bare, $0, 20) }
        #expect(shown.map(\.character) == [2, 2])
        let lights = shown.map { $0.inks.map(Self.brightness).max() ?? 0 }
        #expect(lights[0] < lights[1], "\(lights)")
    }

    @Test func aPointAtTheEdgeOfAStepTakesTheCharacterItsLightRoundsTo() throws {
        // 63/255 × 63.6/63 is 63.6/255, which rounds to 64/255, 0.251: × 4 is step 1. Unrounded, 0.2494 × 4 is step 0.
        let bare = try render(Self.theme([])).image
        let theme = Self.theme(
            [Self.cloud([Self.point(10, 20, light: 63)])],
            materials: [Self.material(among: [0, 1, 2, 3], gain: 63.6 / 63)])
        #expect(Self.shows(try render(theme).image, over: bare, 10, 20).character == 1)
    }

    @Test func aHandMadeThemeWhoseMaterialsDoNotFitIsDrawnWithoutThem() throws {
        let bare = try render(Self.theme([])).image
        let models: [(name: String, among: [Int], gain: Double, light: Int, chars: GlyphChars?, shows: Int?)] = [
            ("among empty", [], 1, 255, Self.quarters, 0),
            ("among of one", [2], 1, 255, Self.quarters, 2),
            ("among of 200", Array(-10..<190), 1, 255, Self.quarters, nil),
            ("a gain of NaN", [0, 1, 2, 3, 4], .nan, 255, Self.quarters, 0),
            ("a gain of 10⁹", [0, 1, 2, 3, 4], 1e9, 64, Self.quarters, 4),
            ("a gain of −10⁹", [0, 1, 2, 3, 4], -1e9, 255, Self.quarters, 0),
            ("a theme without characters", [0, 1, 2, 3, 4], 1, 255, nil, 0),
        ]
        for model in models {
            let theme = Self.theme(
                [Self.cloud([Self.point(30, 30, light: model.light)])], chars: model.chars,
                materials: [Self.material(among: model.among, gain: model.gain)])
            let drawn = try render(theme)
            if let shows = model.shows {
                #expect(Self.shows(drawn.image, over: bare, 30, 30).character == shows, "\(model.name)")
            }
        }

        // A point naming material 5 of the theme's one lands in no cell (R3).
        let lacking = try render(Self.theme([Self.cloud([Self.point(30, 30, material: 5)])])).image
        #expect(Self.pixels(lacking, 30, 30) == Self.pixels(bare, 30, 30), "a point of a material the theme lacks")

        // Of 40 materials the gather holds the first of them, and a point of material 0 is drawn in it.
        let many = (0..<40).map { _ in Self.material() }
        let forty = try render(Self.theme([Self.cloud([Self.point(30, 30)])], materials: many)).image
        #expect(Self.shows(forty, over: bare, 30, 30).character == 4, "a theme of 40 materials")

        // A ground that is no ink of the theme's four, past them or before the first, is no ground: on a green ground,
        // a point of no character leaves the cell as the green alone draws it.
        let green = Scene.still("green", [Self.put(30, 30, mark: .none, ground: 7)])
        let under = try render(Self.theme([green])).image
        for ground in [4000, 4, -1] {
            let grounded = GlyphMaterial(among: [0], gain: 1, dim: 1, ground: ground)
            let image = try render(
                Self.theme([green, Self.cloud([Self.point(30, 30)])], materials: [grounded])).image
            #expect(Self.pixels(image, 30, 30) == Self.pixels(under, 30, 30), "ground ink \(ground) of 4")
        }
    }

    // MARK: Clouds longer than a cloud of dots, and late in the buffer (R9)

    /// `count` copies of `point` as records, appended as bytes by doubling, not one point at a time.
    static func records(_ point: GlyphCloudPoint, count: Int) -> Data {
        var data = Data()
        point.append(to: &data)
        while data.count < count * GlyphCloudPoint.bytes { data.append(data) }
        return data.prefix(count * GlyphCloudPoint.bytes)
    }

    /// A cloud in characters of `records`, seen as `cloud`'s camera sees it, ambient `ambient` and lit by `light`.
    static func cloud(
        records: Data, name: String, emitters: Int = 0, ambient: Double = 1, light: [Double]? = nil
    ) -> GlyphEntry {
        var model = Cloud.model(
            camera: GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [120, 300]),
            fog: [1024, 1024], light: light, ambient: ambient, emitters: emitters)
        model.chars = true
        return Cloud.layer(records, puts: records.count / GlyphCloudPoint.bytes, name: name, model: model)
    }

    @Test func aCloudInCharactersPastACloudOfDotsCapDrawsItsLastPoint() throws {
        var records = Self.records(Self.point(10, 20), count: GlyphCaps.cloudPoints)
        Self.point(40, 50).append(to: &records)
        let image = try render(Self.theme([Self.cloud(records: records, name: "long")])).image
        let bare = try render(Self.theme([])).image
        #expect(Self.shows(image, over: bare, 40, 50).character == 4)
    }

    @Test func aLargeScreensGroupHoldsEveryMemberWhole() throws {
        // Three clouds in characters of one `either` group, each the most points gathered a theme may have: past the
        // decoded bytes a strip holds, within a screen's of 480 × 270 cells, which the reader lets through, so its
        // buffer holds the last member whole.
        let records = Self.records(Self.point(10, 20), count: GlyphCaps.charCloudPoints)
        let members = ["night", "dawn", "day"].map { name -> GlyphEntry in
            guard case .layer(var layer) = Self.cloud(records: records, name: name) else { return Self.cloud([]) }
            layer.either = "sky"
            return .layer(layer)
        }
        var theme = Self.theme(members)
        theme.canvas = GlyphCanvas(columns: 480, rows: 270, anchor: .bottom, form: .screen)
        let points = Dictionary(uniqueKeysWithValues: theme.stack.indices.compactMap { i -> (Int, Data)? in
            guard case .layer(let layer) = theme.stack[i] else { return nil }
            return (i, layer.cells)
        })
        let clouds = try #require(try GlyphClouds(
            theme: theme, points: points, device: renderer.device, library: renderer.library, lit: nil))
        #expect(clouds.count[2] == GlyphCaps.charCloudPoints)
    }

    @Test func eachMemberOfAGroupGathersWholeWhenItShows() throws {
        // Two clouds in characters of one `either` group (R16), together past the cap on points gathered: the group
        // counts its largest member, so the later one, whose last point lies in a cell of its own, is not cut short.
        let half = GlyphCaps.charCloudPoints / 2
        func member(_ name: String, last: GlyphCloudPoint, when: [String]) -> GlyphEntry {
            var records = Self.records(Self.point(10, 20), count: half)
            last.append(to: &records)
            guard case .layer(var layer) = Self.cloud(records: records, name: name) else { return Self.cloud([]) }
            layer.either = "sky"
            layer.when = when
            return .layer(layer)
        }
        let theme = Self.theme([
            member("night", last: Self.point(40, 50), when: ["asking"]), member("day", last: Self.point(30, 40), when: []),
        ])
        let bare = try render(Self.theme([])).image
        let calm = try render(theme).image
        #expect(Self.shows(calm, over: bare, 30, 40).character == 4)
        #expect(Self.shows(calm, over: bare, 40, 50).character == 0)
        let asking = try render(theme, signals: Scene.asking).image
        #expect(Self.shows(asking, over: bare, 40, 50).character == 4)
        #expect(Self.shows(asking, over: bare, 30, 40).character == 0)
    }

    @Test func aCloudThatBeginsPastTheDotsCapKnowsItsShiningPoint() throws {
        let first = Self.cloud(records: Self.records(Self.point(10, 20), count: GlyphCaps.cloudPointsATheme + 1), name: "first")
        // Its normal faces the eye and the cloud's light comes from behind it: with no ambient, a point that does not
        // shine keeps no light, and a shining one keeps its own.
        var lamp = Self.point(40, 50)
        lamp.normal = GlyphCloudPoint.code(of: SIMD3(0, 0, -1))
        var records = Data()
        lamp.append(to: &records)
        let second = Self.cloud(records: records, name: "second", emitters: 1, ambient: 0, light: [0, 0, 1])
        let image = try render(Self.theme([first, second])).image
        let bare = try render(Self.theme([])).image
        #expect(Self.shows(image, over: bare, 40, 50).character == 4)
    }

    @Test func aHandMadeCloudInCharactersShinesAtMostACloudsShiningPoints() throws {
        // More shining points than a cloud may have, in a cloud in characters that holds them all: the reader refuses
        // it; made by hand, the light pass draws no more than the cap.
        let count = GlyphCaps.cloudPoints + 1
        let entry = Self.cloud(records: Self.records(Self.point(10, 20), count: count), name: "many", emitters: count)
        let theme = Self.theme([entry])
        guard case .layer(let layer) = theme.stack[0], let cloud = layer.cloud else {
            Issue.record("the cloud's layer holds no cloud")
            return
        }
        let clouds = try #require(try GlyphClouds(
            theme: theme, points: [0: layer.cells], device: renderer.device, library: renderer.library, lit: nil))
        #expect(clouds.count[0] == count)
        #expect(clouds.shining(cloud, entry: 0) == GlyphCaps.cloudPoints)
    }

    @Test func aGatheringFramesGatherIsTimedByItself() throws {
        // A GPU that cannot sample at stage boundaries has no timer, and nothing here to time.
        let scene = GlyphScene(theme: Self.theme([Self.cloud([Self.point(10, 20)])]), world: { WorldInputs() })
        guard let timer = LayerTimer(device: renderer.device, content: scene) else { return }
        let timing = try #require(timer.begin())
        _ = try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720), scale: 2, renderer: renderer, timing: timing)
        let passes = timer.finishPasses(timing)
        #expect(scene.stats(view: 1)?.gathers == 1)
        // The gather's one pass with a time of its own, beside the scene's layer and the compositor.
        let gather = passes.filter { $0.layer == LayerTimer.gather }
        #expect(gather.count == 1, "\(passes.map(\.layer))")
        #expect(gather.allSatisfy { $0.spanMs != nil })
        #expect(passes.contains { $0.layer == 0 } && passes.contains { $0.layer == -1 })
    }
}
