import Foundation
import Testing
@testable import CozyCore

/// A theme's materials and the points of its clouds in characters that name them (R1, R2): what is written comes
/// back in every density, and a theme whose materials, or whose points' materials, do not fit is refused with a line.
@Suite struct GlyphMaterialTests {
    // MARK: Helpers

    /// Three characters, their images blank, of `theme`'s cell.
    static func letters(_ theme: GlyphTheme) -> GlyphChars {
        GlyphChars(set: " .#", images: Data(count: GlyphChars.bytes(count: 3, cell: theme.canvas.cell)))
    }

    /// Three materials within every bound: a ramp of the three characters, one of a single character, and one with a
    /// ground of ink 1.
    static let materials = [
        GlyphMaterial(among: [0, 1, 2], gain: 1, dim: 0.4),
        GlyphMaterial(among: [2], gain: 2.5, dim: 0.25),
        GlyphMaterial(among: [1, 0], gain: GlyphCaps.cloudCharGain.upperBound, dim: 1, ground: 1),
    ]

    /// Points of a cloud, the k-th naming `materials[k]`.
    static func points(_ materials: [Int]) -> [GlyphCloudPoint] {
        materials.enumerated().map { k, material in
            GlyphCloudPoint(x: k * 10, y: -k, z: k, light: 200, size: 12, ink: 1, material: material)
        }
    }

    /// `theme` with the three characters, the three materials and its last entry, a cloud, in characters, its points
    /// naming `named`.
    static func lettered(_ theme: GlyphTheme, named: [Int] = [0, 2, 1]) -> GlyphTheme {
        var theme = theme
        theme.chars = letters(theme)
        theme.materials = materials
        let i = theme.stack.count - 1
        if case .layer(var layer) = theme.stack[i] {
            var data = Data()
            for point in points(named) { point.append(to: &data) }
            layer.cells = data
            layer.frames = [GlyphFrame(first: 0, shades: 0, puts: named.count)]
            layer.cloud?.chars = true
            theme.stack[i] = .layer(layer)
        }
        return theme
    }

    /// A theme that fits: `GlyphCloudTests`' cloud, lettered.
    static var fitting: GlyphTheme { lettered(GlyphCloudTests.theme(points: points([0]))) }

    private func refusal(_ theme: GlyphTheme) throws -> String? {
        let file = try GlyphFile.write(theme)
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(file) }
        return error?.description
    }

    // MARK: What is written comes back

    @Test func aThemesMaterialsAndItsPointsMaterialsAreKeptThroughTheFile() throws {
        let themes = GlyphDensityFileTests.pair().map { Self.lettered($0) }
        let file = try GlyphDensityFileTests.write(themes)
        for theme in themes {
            let back = try GlyphFile.read(file, density: theme.density)
            #expect(back == theme, "at \(theme.density)")
            #expect(back.materials == Self.materials, "at \(theme.density)")
            let i = back.stack.count - 1
            guard case .layer(let layer) = back.stack[i], let cloud = layer.cloud else {
                Issue.record("the cloud is gone at \(theme.density)")
                continue
            }
            #expect(cloud.chars)
            let named = (0..<3).map { GlyphCloudPoint.at($0, in: layer.cells).material }
            #expect(named == [0, 2, 1], "at \(theme.density)")
            #expect(GlyphTraits(of: back).charClouds == [i])
        }
    }

    // MARK: Refusals

    enum Misfit: CaseIterable, Sendable, CustomTestStringConvertible {
        case tooMany, noCharacter, twice, lacking, gainUnder, gainOver, dimUnder, dimOver, foreignGround, pointPast,
             withoutChars, withoutMaterials

        var testDescription: String { "\(self)" }

        /// The word the refusal's line holds.
        var says: String {
            switch self {
            case .tooMany: "materials"
            case .noCharacter: "among"
            case .twice: "twice"
            case .lacking: "names character"
            case .gainUnder, .gainOver: "gain"
            case .dimUnder, .dimOver: "dim"
            case .foreignGround: "ink"
            case .pointPast: "names material"
            case .withoutChars: "no chars"
            case .withoutMaterials: "no material"
            }
        }

        /// The fitting theme with this one change.
        var theme: GlyphTheme {
            let fitting = GlyphMaterialTests.fitting
            var theme = fitting
            let gain = GlyphCaps.cloudCharGain
            switch self {
            case .tooMany: theme.materials = Array(repeating: fitting.materials[0], count: GlyphCaps.materials + 1)
            case .noCharacter: theme.materials[0].among = []
            case .twice: theme.materials[0].among = [0, 2, 0]
            case .lacking: theme.materials[0].among = [0, fitting.chars?.count ?? 0]
            case .gainUnder: theme.materials[0].gain = gain.lowerBound * 0.99
            case .gainOver: theme.materials[0].gain = gain.upperBound * 1.01
            case .dimUnder: theme.materials[0].dim = -0.01
            case .dimOver: theme.materials[0].dim = 1.01
            case .foreignGround: theme.materials[2].ground = fitting.inks.count
            case .pointPast:
                theme = GlyphMaterialTests.lettered(
                    GlyphCloudTests.theme(points: points([0])), named: [0, fitting.materials.count])
            case .withoutChars:
                // Its cloud drawn as dots, so that only the materials want characters.
                theme = GlyphCloudTests.theme(points: points([0]))
                theme.materials = fitting.materials
            case .withoutMaterials: theme.materials = []
            }
            return theme
        }
    }

    @Test(arguments: Misfit.allCases)
    func aThemeThatDoesNotFitItsMaterialsIsRefused(misfit: Misfit) throws {
        let fitting = Self.fitting
        #expect(try GlyphFile.read(GlyphFile.write(fitting)) == fitting)
        let line = try refusal(misfit.theme)
        #expect(line?.contains(misfit.says) == true, "\(line ?? "read")")
    }

    @Test func densitiesWhoseMaterialsDifferAreRefused() throws {
        let themes = GlyphDensityFileTests.pair().map { Self.lettered($0) }
        var other = themes[1]
        other.materials[0].gain = 2
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.write(themes[0], denser: [other]) }
        #expect(error?.description.contains("the materials") == true, "\(error?.description ?? "written")")
    }

    @Test func aCloudWrittenWithItsOwnCharsIsRefusedWithAWordToBakeAgain() throws {
        var parts = GlyphDensityFileTests.Parts(try GlyphFile.write(Self.fitting))
        parts.entry("stars") { entry in
            var cloud = entry["cloud"] as! [String: Any]
            cloud["chars"] = ["among": [0, 1], "gain": 1, "dim": 0.4] as [String: Any]
            entry["cloud"] = cloud
        }
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(parts.file) }
        #expect(error?.description.contains("bake") == true, "\(error?.description ?? "read")")
    }
}
