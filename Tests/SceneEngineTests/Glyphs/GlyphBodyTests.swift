import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A material's ground laid under its letters (R4, R6): a cell a point of a material with a ground won takes that
/// ground ink as its own, whatever the point's light, under the letter, faded toward the text as any cell's ground is,
/// and under what comes after the cloud in the stack; a cell won by a material without one keeps the ground it had.
///
/// The frame is `GlyphCharCloudTests`': 60 × 100 cells of 4 × 6 pt, 8 × 12 pixels a cell, the ground hard so a cell's
/// ground is its own from edge to edge. Under the clouds lies a still of puts of no mark whose ground is all of green.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphBodyTests {
    typealias Chars = GlyphCharCloudTests
    typealias Scene = GlyphSceneTests

    let chars: Chars

    init() throws {
        chars = try Chars()
    }

    func render(_ theme: GlyphTheme, textRight: Double = 720) throws -> RGBAImage {
        try chars.render(theme, textRight: textRight).image
    }

    /// A still whose cells `at` are of no mark on a ground of all of green.
    static func green(_ at: [(Int, Int)]) -> GlyphEntry {
        Scene.still("green", at.map { Chars.put($0.0, $0.1, mark: .none, ground: 7) })
    }

    /// Material S of character 0 (which has no ink) on a ground of blue, ink 3; N the same without a ground.
    static let s = GlyphMaterial(among: [0], gain: 1, dim: 1, ground: 3)
    static let n = GlyphMaterial(among: [0], gain: 1, dim: 1)

    static func theme(
        _ stack: [GlyphEntry], columns: Int = 60, materials: [GlyphMaterial] = [s, n]
    ) -> GlyphTheme {
        Chars.theme(stack, columns: columns, materials: materials, ground: .hard)
    }

    /// Whether every pixel of canvas cell (c, r) is `colour`.
    static func all(_ image: RGBAImage, _ column: Int, _ row: Int, _ colour: RGB, columns: Int = 60) -> Bool {
        Chars.pixels(image, column, row, columns: columns).joined().allSatisfy { $0 == colour }
    }

    @Test func aCellAPointWithABodyWonHasItsMaterialsInkAsGround() throws {
        let points = [Chars.point(40, 50, material: 0), Chars.point(48, 50, material: 1)]
        let image = try render(Self.theme([Self.green([(40, 50), (44, 50), (48, 50)]), Chars.cloud(points)]))
        #expect(Self.all(image, 40, 50, Chars.blue), "\(Set(Chars.pixels(image, 40, 50).joined()))")
        #expect(Self.all(image, 44, 50, Scene.green), "\(Set(Chars.pixels(image, 44, 50).joined()))")
        #expect(Self.all(image, 48, 50, Scene.green), "\(Set(Chars.pixels(image, 48, 50).joined()))")
    }

    @Test func aBodyIsNotLitByItsPointsLight() throws {
        let dim = GlyphMaterial(among: [0], gain: 1, dim: 0.2, ground: 3)
        let points = [Chars.point(40, 50, light: 255), Chars.point(44, 50, light: 10)]
        let image = try render(Self.theme([Chars.cloud(points)], materials: [dim]))
        #expect(Self.all(image, 40, 50, Chars.blue), "\(Set(Chars.pixels(image, 40, 50).joined()))")
        #expect(Chars.pixels(image, 40, 50) == Chars.pixels(image, 44, 50), "the bodies of two lights differ")
    }

    @Test func aBodyLiesUnderItsLetter() throws {
        // Character 2 is full in the left half of the cell, in the point's red.
        let half = GlyphMaterial(among: [2], gain: 1, dim: 1, ground: 3)
        let image = try render(Self.theme([Chars.cloud([Chars.point(40, 50, ink: 1)])], materials: [half]))
        let pixels = Chars.pixels(image, 40, 50)
        let left = Set(pixels.flatMap { $0.prefix(4) }), right = Set(pixels.flatMap { $0.suffix(4) })
        #expect(left == [Scene.red] && right == [Chars.blue], "left \(left), right \(right)")
    }

    @Test func aBodyIsFadedTowardTheTextAsCellsAre() throws {
        // As `aCloudOfCharactersIsFadedTowardTheTextAsCellsAre`: a canvas of 128 columns from 448 pt, the text to 718,
        // the fade beginning at pixel 1 116; every cell of row 10 from canvas column 27 won by S.
        let points = (27..<128).map { Chars.point($0, 10, middle: 256) }
        let image = try render(
            Self.theme([Chars.cloud(points, middle: 256)], columns: 128), textRight: 718)
        let bare = try render(Self.theme([], columns: 128), textRight: 718)
        let left = (0..<1200).contains { y in
            (0..<1116).contains { x in Scene.pixel(image, x, y) != Scene.pixel(bare, x, y) }
        }
        #expect(!left, "the body is drawn left of where the fade begins")
        #expect(Self.all(image, 120, 10, Chars.blue, columns: 128), "the body is not laid right of the fade")
    }

    @Test func aLayerAfterTheCloudLiesOverItsBody() throws {
        let image = try render(Self.theme([Chars.cloud([Chars.point(40, 50)]), Self.green([(40, 50)])]))
        #expect(Self.all(image, 40, 50, Scene.green), "\(Set(Chars.pixels(image, 40, 50).joined()))")
    }
}
