import Foundation
import Testing
@testable import CozyCore

/// A theme's tone in its file (R1, R2, R15): its surfaces, its tone layers and its clouds in tone come back in every
/// density as they were written, and a toned theme that does not fit, or that stands past a cap of tone, is refused
/// with a line.
@Suite struct GlyphToneFileTests {
    // MARK: Helpers

    /// Four inks: black, red, green and white.
    static let inks = GlyphInks(stops: [
        .init(elevation: -6, side: .both, colours: [
            RGB(r: 0, g: 0, b: 0), RGB(r: 255, g: 0, b: 0), RGB(r: 0, g: 255, b: 0), RGB(r: 255, g: 255, b: 255),
        ]),
    ])

    /// Three surfaces: the first with every key, the second with a gloss no cloud uses, the third of defaults.
    static let surfaces = [
        GlyphSurface(
            ramp: [0, 1, 2], dither: 0.5, grain: 0.5, threshold: .blue, takes: 1.5, lit: [1, 2, 3],
            gloss: .init(strength: 1, tightness: 8), emits: GlyphEmit(strength: 2, reach: .near)),
        GlyphSurface(ramp: [0, 3], gloss: .init(strength: 2, tightness: 16)),
        GlyphSurface(ramp: [1, 2]),
    ]

    static let glow = GlyphGlow(near: .init(reach: 6, gain: 1))

    /// A tone layer whose frames hold `frames`' cells.
    static func toneLayer(
        _ name: String, kind: GlyphLayer.Kind, step: Int = 1, lift: Bool = false, frames: [[GlyphToneCell]],
        every: Int = 1, when: [String] = []
    ) -> GlyphEntry {
        var data = Data(), list: [GlyphFrame] = [], first = 0
        for frame in frames {
            for cell in frame { cell.append(to: &data) }
            list.append(GlyphFrame(first: first, shades: 0, puts: frame.count))
            first += frame.count
        }
        return .layer(GlyphLayer(
            name: name, kind: kind, every: every, frames: list, cells: data, when: when,
            tone: GlyphToneLayer(step: step, lift: lift)))
    }

    /// A cell layer of one put.
    static func still(_ name: String, when: String) -> GlyphEntry {
        var data = Data()
        GlyphCell.put(column: 4, row: 4, mark: .dot, size: 3, ink: 1, through: 0, ground: 0).append(to: &data)
        return .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 1)], cells: data,
            when: [when]))
    }

    /// A cloud in tone of `points`, its front its last two points lifted and feeding the near reach.
    static func cloud(_ points: [GlyphCloudPoint], front: GlyphFront? = GlyphFront(
        points: 2, lift: 0.25, emit: GlyphEmit(strength: 1, reach: .near)), name: String = "crystal") -> GlyphEntry
    {
        var model = GlyphCloudTests.plain
        model.tone = true
        model.front = front
        var data = Data()
        for point in points { point.append(to: &data) }
        return .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: points.count)],
            cells: data, cloud: model))
    }

    /// A point of a cloud in tone in surface `surface`.
    static func point(_ k: Int, surface: Int) -> GlyphCloudPoint {
        GlyphCloudPoint(x: k * 10, y: -k, z: k, light: 200, size: 12, ink: 0, material: surface)
    }

    /// A canvas of 60 × 200 cells of 4 × 4 pt in a tone of 2, its densities `densities`, with nothing in tone but its
    /// surfaces and the two entries every theme has; at density `density`.
    static func base(density: Double = 1, densities: [Double] = [1]) -> GlyphTheme {
        GlyphTheme(
            name: "tarn", title: "Tarn", author: "Someone", license: "MIT", version: "1.0.0",
            canvas: GlyphCanvas(
                columns: 60, rows: 200, anchor: .top, cell: GlyphCellSize(width: 4, height: 4), densities: densities,
                tone: 2),
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 6, alpha: 1)], inks: inks,
            stack: [still("question", when: "asking"), still("alarm", when: "urgent")], glow: glow, density: density,
            surfaces: surfaces)
    }

    /// The toned theme at `density`: a tone still of step 2 with a cell that sinks, a lift loop, a tone clip, tone
    /// parts and a cloud in tone whose points name surfaces 0 and 2. Its tone cells lie further out in a denser
    /// density, so the densities' blocks differ.
    static func toned(density: Double = 1, densities: [Double] = [1]) -> GlyphTheme {
        var theme = base(density: density, densities: densities)
        let d = Int(density)
        theme.stack += [
            toneLayer("sand", kind: .still, step: 2, frames: [[
                GlyphToneCell(column: 3 * d, row: 4 * d, tone: 90, surface: 0),
                GlyphToneCell(column: 5 * d, row: 4 * d, tone: 200, surface: 2, coverage: 7),
            ]]),
            toneLayer("shimmer", kind: .loop, lift: true, frames: [
                [GlyphToneCell(column: 10 * d, row: 2, tone: 30, surface: 0)],
                [GlyphToneCell(column: 11 * d, row: 2, tone: 40, surface: 0)],
            ], every: 2),
            toneLayer("flash", kind: .clip, frames: [
                [GlyphToneCell(column: 2, row: 9 * d, tone: 255, surface: 1)], [],
                [GlyphToneCell(column: 3, row: 9 * d, tone: 128, surface: 1, coverage: 0)],
            ]),
            toneLayer("drift", kind: .parts, frames: [
                [GlyphToneCell(column: 20 * d, row: 30, tone: 60, surface: 2)],
                [GlyphToneCell(column: 21 * d, row: 31, tone: 70, surface: 2, coverage: 12)],
            ]),
            cloud([point(0, surface: 0), point(1, surface: 2), point(2, surface: 0), point(3, surface: 2)]),
        ]
        return theme
    }

    /// A tone field that writes tone in `surface` from the top, by `steps` of (at, tone).
    static func toneField(
        surface: Int = 2, steps: [(Double, Double)] = [(0, 0.1), (0.4, 0.9), (1, 0.5)], ramp: [GlyphTone.Step] = []
    ) -> GlyphEntry {
        .field(
            name: "dusk",
            .tone(GlyphTone(
                from: .point(column: 10, row: 20), length: 40, ramp: ramp,
                toned: GlyphTone.Toned(surface: surface, steps: steps.map { .init(at: $0.0, tone: $0.1) }))),
            when: [], follows: [])
    }

    /// A theme that fits: the toned theme in density 1.
    static var fitting: GlyphTheme { toned() }

    private func refusal(_ theme: GlyphTheme) throws -> String? {
        let file = try GlyphFile.write(theme)
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(file) }
        return error?.description
    }

    private func read(_ theme: GlyphTheme) throws -> GlyphTheme { try GlyphFile.read(GlyphFile.write(theme)) }

    /// `theme` with the layer named `name` changed by `change`.
    static func changing(_ theme: GlyphTheme, _ name: String, _ change: (inout GlyphLayer) -> Void) -> GlyphTheme {
        var theme = theme
        for (i, entry) in theme.stack.enumerated() {
            guard case .layer(var layer) = entry, layer.name == name else { continue }
            change(&layer)
            theme.stack[i] = .layer(layer)
        }
        return theme
    }

    /// `theme` with the tone layer named `name` holding `cells` as its one frame.
    static func holding(_ theme: GlyphTheme, _ name: String, _ cells: [GlyphToneCell]) -> GlyphTheme {
        changing(theme, name) { layer in
            var data = Data()
            for cell in cells { cell.append(to: &data) }
            layer.cells = data
            layer.frames = [GlyphFrame(first: 0, shades: 0, puts: cells.count)]
        }
    }

    // MARK: What is written comes back

    @Test func aTonedThemeIsKeptThroughTheFile() throws {
        let themes = [1.0, 2].map { Self.toned(density: $0, densities: [1, 2]) }
        let file = try GlyphDensityFileTests.write(themes)
        for theme in themes {
            let back = try GlyphFile.read(file, density: theme.density)
            #expect(back == theme, "at \(theme.density)")
            #expect(back.surfaces == Self.surfaces, "at \(theme.density)")
            #expect(back.canvas.tone == 2)
            #expect(GlyphTraits(of: back).tone, "at \(theme.density)")
            // The sinking cell keeps its coverage.
            guard case .layer(let sand) = try #require(back.stack.first { $0.name == "sand" }) else { continue }
            #expect(GlyphToneCell.at(1, in: sand.cells).coverage == 7)
        }
    }

    @Test func aTonedToneFieldIsKeptThroughTheFile() throws {
        var theme = Self.fitting
        theme.stack.append(Self.toneField())
        let file = try GlyphFile.write(theme)
        let back = try GlyphFile.read(file)
        #expect(back == theme)
        // Its params hold its surface and its tones in place of a ramp (R2).
        let parts = GlyphDensityFileTests.Parts(file).head
        let stack = try #require(parts["stack"] as? [[String: Any]])
        let params = try #require(stack.first { $0["name"] as? String == "dusk" }?["params"] as? [String: Any])
        #expect(Set(params.keys) == ["from", "length", "surface", "tones"], "\(params.keys)")
        #expect(GlyphTraits(of: back).tone)
    }

    @Test func aThemeWithoutToneIsWrittenWithoutItsKeys() throws {
        let plain = GlyphCloudTests.theme(points: [GlyphCloudTests.point()])
        let head = GlyphDensityFileTests.Parts(try GlyphFile.write(plain)).head
        #expect(head["surfaces"] == nil)
        #expect((head["canvas"] as? [String: Any])?["tone"] == nil)
        let toned = GlyphDensityFileTests.Parts(try GlyphFile.write(Self.fitting)).head
        let defaults = try #require((toned["surfaces"] as? [[String: Any]])?.last)
        #expect(Set(defaults.keys) == ["ramp"], "\(defaults)")
    }

    // MARK: Refusals

    enum Misfit: CaseIterable, Sendable, CustomTestStringConvertible {
        case layerWithoutToneCell, toneOfThree, notWhole, tooManySurfaces, rampOfOne, rampOfNine, rampInk, litCount,
             dither, takes, grain, gloss, emitsReach, emitsNothing, stepOfThree, namesSurface, outside, spare,
             liftSurface, liftCoverage, freeToneLayer, toneLayerEmit, both, cloudWithoutToneCell, pointSurface,
             frontPoints, frontLift, frontReach, frontStrength, plates, fieldBoth, fieldSurface, fieldRise, fieldOneStep,
             fieldWithoutToneCell

        var testDescription: String { "\(self)" }

        /// The word the refusal's line holds.
        var says: String {
            switch self {
            case .layerWithoutToneCell, .cloudWithoutToneCell: "tone cell"
            case .toneOfThree: "1, 2 or 4"
            case .notWhole: "whole"
            case .tooManySurfaces: "surfaces"
            case .rampOfOne, .rampOfNine: "ramp"
            case .rampInk: "ink"
            case .litCount: "lit"
            case .dither: "dither"
            case .takes: "takes"
            case .grain: "grain"
            case .gloss: "gloss"
            case .emitsReach: "reach"
            case .emitsNothing: "emits"
            case .stepOfThree: "step"
            case .namesSurface, .pointSurface: "names surface"
            case .outside: "outside"
            case .spare: "spare"
            case .liftSurface, .liftCoverage: "lift"
            case .freeToneLayer, .toneLayerEmit: "tone layer"
            case .both: "both"
            case .frontPoints, .frontLift, .frontReach, .frontStrength: "front"
            case .plates: "plate"
            case .fieldBoth: "both"
            case .fieldSurface: "names surface"
            case .fieldRise: "rise"
            case .fieldOneStep: "tones"
            case .fieldWithoutToneCell: "tone cell"
            }
        }

        /// The fitting theme with this one change.
        var theme: GlyphTheme {
            let fitting = GlyphToneFileTests.fitting
            var theme = fitting
            typealias T = GlyphToneFileTests
            switch self {
            case .layerWithoutToneCell:
                // Nothing in tone but the layer, so that only it wants a tone cell.
                theme.canvas.tone = nil
                theme.surfaces = []
                theme.stack = T.base().stack + [T.toneLayer("sand", kind: .still, frames: [[
                    GlyphToneCell(column: 1, row: 1, tone: 9, surface: 0),
                ]])]
            case .toneOfThree: theme.canvas.tone = 3
            case .notWhole:
                theme.canvas.cell = GlyphCellSize(width: 4, height: 6)
                theme.canvas.tone = 4
            case .tooManySurfaces:
                theme.surfaces = Array(repeating: T.surfaces[2], count: GlyphCaps.surfaces + 1)
            case .rampOfOne: theme.surfaces[2].ramp = [1]
            case .rampOfNine: theme.surfaces[2].ramp = Array(repeating: 1, count: GlyphCaps.toneRamp.upperBound + 1)
            case .rampInk: theme.surfaces[2].ramp = [1, fitting.inks.count]
            case .litCount: theme.surfaces[0].lit = [1, 2]
            case .dither: theme.surfaces[0].dither = 1.01
            case .takes: theme.surfaces[0].takes = GlyphCaps.toneTakes.upperBound.nextUp
            case .grain: theme.surfaces[0].grain = 0.75
            case .gloss: theme.surfaces[1].gloss?.tightness = GlyphCaps.glossTightness.upperBound + 1
            case .emitsReach: theme.surfaces[0].emits?.reach = .wide
            case .emitsNothing: theme.surfaces[0].emits?.strength = 0
            case .stepOfThree: theme = T.changing(theme, "sand") { $0.tone?.step = 3 }
            case .namesSurface:
                theme = T.holding(theme, "sand", [
                    GlyphToneCell(column: 1, row: 1, tone: 9, surface: fitting.surfaces.count),
                ])
            case .outside:
                // The canvas in step 2 is 60 tone blocks across.
                theme = T.holding(theme, "sand", [GlyphToneCell(column: 60, row: 1, tone: 9, surface: 0)])
            case .spare:
                theme = T.changing(theme, "sand") { $0.cells[$0.cells.startIndex + 5] |= 0x80 }
            case .liftSurface:
                theme = T.holding(theme, "shimmer", [GlyphToneCell(column: 1, row: 1, tone: 9, surface: 1)])
            case .liftCoverage:
                theme = T.holding(theme, "shimmer", [GlyphToneCell(column: 1, row: 1, tone: 9, surface: 0, coverage: 7)])
            case .freeToneLayer: theme = T.changing(theme, "sand") { $0.free = true }
            case .toneLayerEmit:
                theme = T.changing(theme, "sand") { $0.emit = GlyphEmit(strength: 1, reach: .near) }
            case .both:
                theme.chars = GlyphMaterialTests.letters(theme)
                theme.materials = GlyphMaterialTests.materials
                theme = T.changing(theme, "crystal") { $0.cloud?.chars = true }
            case .cloudWithoutToneCell:
                theme.canvas.tone = nil
                theme.surfaces = []
                theme.stack = T.base().stack + [T.cloud([T.point(0, surface: 0)], front: nil)]
            case .pointSurface:
                theme.stack[theme.stack.count - 1] = T.cloud([T.point(0, surface: fitting.surfaces.count)], front: nil)
            case .frontPoints: theme = T.changing(theme, "crystal") { $0.cloud?.front?.points = 5 }
            case .frontLift: theme = T.changing(theme, "crystal") { $0.cloud?.front?.lift = 1.01 }
            case .frontReach: theme = T.changing(theme, "crystal") { $0.cloud?.front?.emit?.reach = .wide }
            case .frontStrength:
                theme = T.changing(theme, "crystal") {
                    $0.cloud?.front?.emit?.strength = GlyphCaps.emitStrength.upperBound.nextUp
                }
            case .plates:
                // Empty parts, each a plate of the canvas's tone cells: one more than the cap holds.
                // Beside them the still's one plate.
                let plate = 8 * fitting.columns * 2 * fitting.rows * 2
                let parts = (GlyphCaps.tonePlateBytes - plate) / plate + 1
                theme = T.changing(theme, "drift") { layer in
                    layer.cells = Data()
                    layer.frames = Array(repeating: GlyphFrame(first: 0, shades: 0, puts: 0), count: parts)
                }
            case .fieldBoth:
                theme.stack.append(T.toneField(ramp: [.init(at: 0, ink: 1, mark: .dot, size: 3)]))
            case .fieldSurface: theme.stack.append(T.toneField(surface: fitting.surfaces.count))
            case .fieldRise: theme.stack.append(T.toneField(steps: [(0, 0.1), (0.5, 0.2), (0.5, 0.3)]))
            case .fieldOneStep: theme.stack.append(T.toneField(steps: [(0, 0.5)]))
            case .fieldWithoutToneCell:
                // Nothing in tone but the field.
                theme.canvas.tone = nil
                theme.surfaces = []
                theme.stack = T.base().stack + [T.toneField(surface: 0)]
            }
            return theme
        }
    }

    @Test(arguments: Misfit.allCases)
    func aTonedThemeThatDoesNotFitIsRefused(misfit: Misfit) throws {
        let fitting = Self.fitting
        #expect(try read(fitting) == fitting)
        let line = try refusal(misfit.theme)
        #expect(line?.contains(misfit.says) == true, "\(line ?? "read")")
    }

    @Test func densitiesWhoseSurfacesDifferAreRefused() throws {
        let themes = [1.0, 2].map { Self.toned(density: $0, densities: [1, 2]) }
        var other = themes[1]
        other.surfaces[0].dither = 0.25
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.write(themes[0], denser: [other]) }
        #expect(error?.description.contains("the surfaces") == true, "\(error?.description ?? "written")")
    }

    // MARK: The caps of tone

    /// `count` tone cells, each in a tone cell of its own, a row of the canvas's 120 tone cells at a time.
    static func cells(_ count: Int, across: Int = 120) -> [GlyphToneCell] {
        (0..<count).map { GlyphToneCell(column: $0 % across, row: $0 / across, tone: 100, surface: 2) }
    }

    @Test func aToneFramesCapGrowsWithTheDensitysSquare() throws {
        let over = GlyphCaps.toneCellsAFrame + 1
        func theme(_ kind: GlyphLayer.Kind, count: Int, density: Double, densities: [Double]) -> GlyphTheme {
            var theme = Self.base(density: density, densities: densities)
            theme.stack.append(Self.toneLayer("sea", kind: kind, frames: [
                Self.cells(count, across: 120 * Int(density)),
            ]))
            return theme
        }
        // In density 1 alone a loop of one cell over the cap is refused.
        let line = try refusal(theme(.loop, count: over, density: 1, densities: [1]))
        #expect(line?.contains("tone cells a frame") == true, "\(line ?? "read")")
        // In density 2 its cap is four times as large: a loop that holds as many there is read.
        let pair = [
            theme(.loop, count: GlyphCaps.toneCellsAFrame, density: 1, densities: [1, 2]),
            theme(.loop, count: over, density: 2, densities: [1, 2]),
        ]
        let file = try GlyphDensityFileTests.write(pair)
        #expect(try GlyphFile.read(file, density: 2) == pair[1])
        #expect(try GlyphFile.read(file, density: 1) == pair[0])
        // A still is laid from its plate, and as many of its cells are read in both.
        let stills = [1.0, 2].map { theme(.still, count: over, density: $0, densities: [1, 2]) }
        let stillFile = try GlyphDensityFileTests.write(stills)
        for still in stills { #expect(try GlyphFile.read(stillFile, density: still.density) == still) }
    }

    @Test func aToneClipIsHeldToItsOwnCap() throws {
        func clip(ticks: Int) -> GlyphTheme {
            var theme = Self.base()
            theme.stack.append(Self.toneLayer(
                "wave", kind: .clip, frames: Array(repeating: Self.cells(1), count: ticks)))
            return theme
        }
        let held = clip(ticks: GlyphCaps.toneClipTicks)
        #expect(try read(held) == held)
        let line = try refusal(clip(ticks: GlyphCaps.toneClipTicks + 1))
        #expect(line?.contains("clip") == true, "\(line ?? "read")")
        // A clip of cells is held to its own, shorter cap as before.
        var cells = Self.base()
        cells.stack.append(.layer(GlyphLayer(
            name: "blink", kind: .clip, every: 1,
            frames: Array(repeating: GlyphFrame(first: 0, shades: 0, puts: 0), count: GlyphCaps.clipTicks + 1),
            cells: Data())))
        let cellLine = try refusal(cells)
        #expect(cellLine?.contains("clip") == true, "\(cellLine ?? "read")")
    }

    @Test func aThemesCloudsInToneAndInCharactersShareTheirPoints() throws {
        func theme(toned: Int, lettered: Int) -> GlyphTheme {
            var theme = Self.base()
            theme.chars = GlyphMaterialTests.letters(theme)
            theme.materials = GlyphMaterialTests.materials
            var model = GlyphCloudTests.plain
            model.tone = true
            theme.stack += [
                GlyphCloudTests.lettered(lettered, name: "letters"),
                .layer(GlyphLayer(
                    name: "crystal", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: toned)],
                    cells: GlyphCloudTests.records(GlyphCloudTests.point(size: 1), count: toned), cloud: model)),
            ]
            return theme
        }
        let half = GlyphCaps.charCloudPoints / 2
        let line = try refusal(theme(toned: half + 1, lettered: GlyphCaps.charCloudPoints - half))
        #expect(line?.contains("points gathered") == true, "\(line ?? "read")")
        let fits = theme(toned: half, lettered: GlyphCaps.charCloudPoints - half)
        let back = try read(fits)
        #expect(back == fits)
        let use = GlyphCaps.use(of: back, fileBytes: 0).first { $0.name == "points gathered" }
        #expect(use?.used == GlyphCaps.charCloudPoints)
    }

    // MARK: Sixty-four surfaces and a wider column (R9, R10)

    @Test func aToneCellOfTheFirstThirtyTwoSurfacesIsWrittenAsBefore() {
        // The six bytes main writes for this cell: a file of today's surfaces is written byte for byte as before.
        var data = Data()
        GlyphToneCell(column: 5, row: 7, tone: 200, surface: 31, coverage: 15).append(to: &data)
        #expect(Array(data) == [0x05, 0x38, 0x00, 0xc8, 0xff, 0x01])
    }

    @Test func aToneCellNamesItsSixtyFourthSurface() {
        let cell = GlyphToneCell(column: 2047, row: 7, tone: 200, surface: 63, coverage: 15)
        var data = Data()
        cell.append(to: &data)
        // The sixth bit of its surface is bit 41, the second of the sixth byte.
        #expect(data[data.startIndex + 5] & 0x02 != 0)
        let back = GlyphToneCell.at(0, in: data)
        #expect(back == cell && !back.hasSpareBits, "\(back)")
    }

    @Test func aToneCellStandsInColumnTwelveThousand() {
        // A screen canvas at its cap in tone 4 and density 4 is 12 288 tone cells across.
        let cell = GlyphToneCell(column: 12_287, row: 511, tone: 9, surface: 2, coverage: 7)
        var data = Data()
        cell.append(to: &data)
        let back = GlyphToneCell.at(0, in: data)
        #expect(back == cell && !back.hasSpareBits, "\(back)")
    }

    @Test func aToneCellWithABitPastItsColumnIsRefused() throws {
        var data = Data()
        GlyphToneCell(column: 1, row: 1, tone: 9, surface: 0).append(to: &data)
        // Bit 44 is the column's highest; bit 45 is past it.
        var highest = data
        highest[highest.startIndex + 5] |= 0x10
        let wide = GlyphToneCell.at(0, in: highest)
        #expect(!wide.hasSpareBits && wide.column == 1 + 8192, "\(wide)")
        var past = data
        past[past.startIndex + 5] |= 0x20
        #expect(GlyphToneCell.at(0, in: past).hasSpareBits)
        let theme = Self.changing(Self.fitting, "sand") { $0.cells[$0.cells.startIndex + 5] |= 0x20 }
        let line = try refusal(theme)
        #expect(line?.contains("spare") == true, "\(line ?? "read")")
    }
}
