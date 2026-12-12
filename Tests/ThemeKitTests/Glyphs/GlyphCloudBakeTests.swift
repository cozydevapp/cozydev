import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A glyph theme's clouds written against cozy.glyphs and baked to format 2: the fixture `cloud`
/// (Fixtures/glyphs/cloud), edited to break each rule the builder holds before the reader does.
@Suite struct GlyphCloudBakeTests {
    static let cloud = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/cloud")
    static let camera = "motion: {turn: {period: 30}}"
    static let normal = "const normal = [0, 1, 0];"
    static let draw = "for (let k = 0; k < 12; k++) {"
    static let emits = #"}).emits({strength: 1, reach: "near"});"#
    static let size = "size: shines ? 1 : 0.5 + k * 0.25"

    static func layer(_ name: String, in theme: GlyphTheme) throws -> GlyphLayer {
        try #require(theme.layers.first { $0.name == name })
    }

    static func points(of layer: GlyphLayer) -> [GlyphCloudPoint] {
        (0..<layer.cells.count / GlyphCloudPoint.bytes).map { GlyphCloudPoint.at($0, in: layer.cells) }
    }

    /// What the bake of the fixture with these edits says in refusing it; fails the test when it bakes.
    static func refusal(_ edits: [(String, String)]) throws -> String {
        let folder = try GlyphCheckTests.edited(edits, fixture: "cloud")
        do {
            _ = try GlyphBake.theme(folder: folder.url)
        } catch {
            return Bake.messages(for: error, budget: .glyphs).joined(separator: "\n")
        }
        Issue.record("the edited fixture baked: \(edits.map(\.1))")
        return ""
    }

    @Test func aCloudBakesToWhatItsCallsSay() throws {
        let theme = try GlyphBake.theme(folder: Self.cloud)
        let grove = try Self.layer("grove", in: theme)
        let cloud = try #require(grove.cloud)
        let points = Self.points(of: grove)
        #expect(points.count == 12)
        #expect(cloud.emitters == 2)
        // The two that shine come first, in the order they were given, then the rest in theirs.
        let shining = [4, 9], plain = (0..<12).filter { !shining.contains($0) }
        #expect(points.map(\.x) == (shining + plain).map { ($0 - 6) * 1024 })
        #expect(cloud.camera.eye == [0, 2, -12] && cloud.camera.look == [0, 2, 0])
        #expect(cloud.camera.fov == 40 && cloud.camera.centre == [60, 60])
        #expect(cloud.camera.motion == .turn(ticks: 30 * GlyphCaps.ticksASecond, pivot: [0, 0], reverse: false))
        #expect(cloud.unit == 1.0 / 1024 && cloud.fog == [0, 1024] && cloud.sizeAt == 12)
        #expect(cloud.light == [1, 2, -1] && cloud.ambient == 0.3 && cloud.back == 0.5 && cloud.lit == 0.5)
        #expect(grove.emit?.strength == 1)
        let second = try #require(try Self.layer("drift", in: theme).cloud)
        #expect(second.camera == cloud.camera)
        #expect(second.emitters == 0)
    }

    @Test(arguments: [[1, 0, 0], [0, -1, 0], [0.3, -0.4, -0.8], [-1, -1, -1], [0.2, 0.9, 0.1]] as [[Double]])
    func aPointsNormalBakesToTheDirectionGiven(_ given: [Double]) throws {
        let folder = try GlyphCheckTests.edited([(Self.normal, "const normal = \(given);")], fixture: "cloud")
        let theme = try GlyphBake.theme(folder: folder.url)
        // The first point that does not shine is the one with the edited normal.
        let point = Self.points(of: try Self.layer("grove", in: theme))[2]
        let code = try #require(point.normal)
        let want = SIMD3(given[0], given[1], given[2])
        let unit = want / (want * want).sum().squareRoot()
        let have = GlyphCloudPoint.direction(of: code)
        let degrees = acos(min(1, (unit * have).sum())) * 180 / .pi
        #expect(degrees < 2, "\(given) came back \(degrees) degrees off")
        #expect(code == GlyphCloudPoint.code(of: want))
    }

    @Test(arguments: [30.01, 29.99])
    func aPeriodIsKeptToTheNearestTick(_ seconds: Double) throws {
        let folder = try GlyphCheckTests.edited([(Self.camera, "motion: {turn: {period: \(seconds)}}")], fixture: "cloud")
        let theme = try GlyphBake.theme(folder: folder.url)
        let cloud = try #require(try Self.layer("grove", in: theme).cloud)
        #expect(cloud.camera.motion == .turn(ticks: 30 * GlyphCaps.ticksASecond, pivot: [0, 0], reverse: false))
    }

    @Test(arguments: [
        ("turn: {period: \(Double(GlyphCaps.turnTicks.lowerBound) / 24 - 0.5)}",
         "\(GlyphCaps.turnTicks.lowerBound / 24)...\(GlyphCaps.turnTicks.upperBound / 24) s"),
        ("sway: {degrees: \(GlyphCaps.swayDegrees + 0.1), period: 12}", "over 0 to \(Int(GlyphCaps.swayDegrees)) degrees"),
        ("sway: {degrees: 4, period: \(Double(GlyphCaps.swingTicks.lowerBound) / 24 - 0.5)}",
         "\(GlyphCaps.swingTicks.lowerBound / 24)...\(GlyphCaps.swingTicks.upperBound / 24) s"),
        ("drift: {along: [0, 0, 1], period: \(Double(GlyphCaps.swingTicks.lowerBound) / 24 - 0.5)}",
         "\(GlyphCaps.swingTicks.lowerBound / 24)...\(GlyphCaps.swingTicks.upperBound / 24) s"),
        ("drift: {along: [\(GlyphCaps.driftShare * 12 + 0.01), 0, 0], period: 12}", "at most \(GlyphCaps.driftShare) of"),
    ])
    func theBuilderRefusesACameraOutsideTheCalm(_ motion: String, _ said: String) throws {
        let line = try Self.refusal([(Self.camera, "motion: {\(motion)}")])
        #expect(line.contains("g.camera"), "\(line)")
        #expect(line.contains(said), "\(line)")
    }

    @Test func theBuilderRefusesACloudOverItsCap() throws {
        let more = "if (k >= 12) { c.point(0, 0, 0, {ink: leaf, size: 0.5}); continue; }"
        let over = try Self.refusal([(Self.draw, "for (let k = 0; k < \(GlyphCaps.cloudPoints + 1); k++) { \(more)")])
        #expect(over.contains("grove") && over.contains("\(GlyphCaps.cloudPoints)"), "\(over)")
        let clouds = (1...2).map { n in
            "g.cloud(\"extra\(n)\", {camera, sizeAt: 12}, (c) => { for (let k = 0; k < \(GlyphCaps.cloudPoints); k++) "
                + "c.point(0, 0, 0, {ink: leaf, size: 0.125}); });\n  "
        }
        let theme = try Self.refusal([("return g.doc();", clouds.joined() + "return g.doc();")])
        #expect(theme.contains("extra2") && theme.contains("\(GlyphCaps.cloudPointsATheme)"), "\(theme)")
    }

    @Test func theBuilderRefusesTheCloudsThatCoverMoreThanTheCap() throws {
        let base = GlyphCaps.cloudCover(of: try GlyphBake.theme(folder: Self.cloud))
        let area = 16.0 * 16
        let fits = Int((GlyphCaps.cloudArea - base) / area)
        func extra(_ points: Int) -> [(String, String)] {
            let cloud = "g.cloud(\"extra\", {camera, sizeAt: 12}, (c) => { for (let k = 0; k < \(points); k++) "
                + "c.point(0, 0, 0, {ink: leaf, size: 16}); });\n  return g.doc();"
            return [("return g.doc();", cloud)]
        }
        let folder = try GlyphCheckTests.edited(extra(fits), fixture: "cloud")
        let theme = try GlyphBake.theme(folder: folder.url)
        #expect(GlyphCaps.cloudCover(of: theme) <= GlyphCaps.cloudArea)
        let line = try Self.refusal(extra(fits + 1))
        #expect(line.contains("extra") && line.contains("\(Int(GlyphCaps.cloudArea)) pt"), "\(line)")
    }

    @Test func aCamerasNumbersAreNotReachedByTheThemeAfterwards() throws {
        let reach = "try { camera.eye[0] = 99; camera.centre[0] = 5; camera.motion.pivot[0] = 99; camera.motion.ticks = 1; } catch (e) {} "
        let folder = try GlyphCheckTests.edited([(Self.draw, reach + Self.draw)], fixture: "cloud")
        let cloud = try #require(try Self.layer("grove", in: try GlyphBake.theme(folder: folder.url)).cloud)
        #expect(cloud.camera.eye == [0, 2, -12] && cloud.camera.centre == [60, 60])
        #expect(cloud.camera.motion == .turn(ticks: 30 * GlyphCaps.ticksASecond, pivot: [0, 0], reverse: false))
    }

    @Test func aThemeAtTheCloudsCapBakes() throws {
        let fill = "if (k >= 12) { c.point(0, 0, 0, {ink: leaf, size: 0.125}); continue; }"
        let folder = try GlyphCheckTests.edited([
            (Self.draw, "for (let k = 0; k < \(GlyphCaps.cloudPoints); k++) { \(fill)"),
            ("for (let k = 0; k < 3; k++) c.point(k, ", "for (let k = 0; k < \(GlyphCaps.cloudPoints); k++) c.point(k % 3, "),
        ], fixture: "cloud")
        let clock = ContinuousClock()
        var theme: GlyphTheme?
        let took = try clock.measure { theme = try GlyphBake.theme(folder: folder.url) }
        Swift.print("the bake of two clouds at the cap took \(took)")
        let layers = try ["grove", "drift"].map { try Self.layer($0, in: try #require(theme)) }
        #expect(layers.map { $0.cells.count / GlyphCloudPoint.bytes } == [GlyphCaps.cloudPoints, GlyphCaps.cloudPoints])
        #expect(GlyphCloudPoint.at(GlyphCaps.cloudPoints - 1, in: layers[0].cells).size == 1)
    }

    @Test(arguments: [
        ("c.point(k - 6,", "c.point(k + 100,", "x is within"),
        (Self.size, "size: 0", "a size"),
        (Self.size, "size: 32", "a size"),
        ("emit: shines,", "emit: shines, colour: 1,", "unknown key"),
        ("emit: shines,", #"emit: shines, char: "x","#, "unknown key"),
        (Self.emits, #"}).emits({strength: 1, reach: "near"}).enter("flicker");"#, "has no enter"),
        (Self.emits, "});", "no .emits"),
        ("emit: shines,", "emit: false,", "no shining point (emit: true)"),
        ("g.cloud(\"grove\", {camera, ", "g.cloud(\"grove\", {", "camera"),
        (Self.draw, "for (let k = 0; k < 0; k++) {", "at least one point"),
    ])
    func theBuilderRefusesWhatIsNotACloudsToHave(_ old: String, _ new: String, _ said: String) throws {
        let line = try Self.refusal([(old, new)])
        #expect(line.contains("grove"), "\(line)")
        #expect(line.contains(said), "\(line)")
    }
}
