import CozyCore
import Foundation
import Metal
import SceneEngine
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

    /// Two clouds of a cloud's cap that sum past the theme's points are baked when they are one either group, which
    /// shows one at a time and counts its largest member (R16).
    @Test func aGroupOfCloudsCountsItsLargestMemberAgainstTheThemesPoints() throws {
        func clouds(_ either: [String]) -> [(String, String)] {
            let made = either.enumerated().map { n, tail in
                "g.cloud(\"extra\(n + 1)\", {camera, sizeAt: 12}, (c) => { for (let k = 0; k < \(GlyphCaps.cloudPoints); k++) "
                    + "c.point(0, 0, 0, {ink: leaf, size: 0.125}); })\(tail);\n  "
            }
            return [("return g.doc();", made.joined() + "return g.doc();")]
        }
        let line = try Self.refusal(clouds(["", ""]))
        #expect(line.contains("extra2") && line.contains("\(GlyphCaps.cloudPointsATheme)"), "\(line)")
        let folder = try GlyphCheckTests.edited(clouds([#".when("asking").either("pick")"#, #".either("pick")"#]), fixture: "cloud")
        let theme = try GlyphBake.theme(folder: folder.url)
        #expect(try Self.layer("extra1", in: theme).either == "pick" && Self.layer("extra2", in: theme).either == "pick")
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
    // MARK: The check and the studio

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func aCloudThemePassesItsCheck() throws {
        let findings = try GlyphCheck.run(folder: Self.cloud)
        #expect(!Check.fails(findings), "\(findings.filter { $0.severity == .fail }.map(\.detail))")
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func aCloudDrawnFromWhatAnEarlierCallLeftFailsPure() throws {
        // The loop's draw raises a counter a frame and the cloud's height is taken from it: the whole bake draws three
        // frames, a bake of one tick draws one.
        let folder = try GlyphCheckTests.edited([
            (#"g.loop("flicker", {seconds: 0.125, every: 1}, (f, k) => {"#,
             #"let n = 0; g.loop("flicker", {seconds: 0.125, every: 1}, (f, k) => { n++;"#),
            ("c.point(k - 6, 1 + (k % 3) * 0.5,", "c.point(k - 6, 1 + n * 0.5,"),
        ], fixture: "cloud")
        let found = try GlyphCheck.run(folder: folder.url, only: ["pure"]).filter { $0.severity == .fail }
        #expect(found.count == 1 && found[0].rule == "pure" && found[0].detail.contains("grove"), "\(found)")
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func theStudioShowsACloudAsTheEngineDrawsItOnThatTick() throws {
        let renderer = try SceneRenderer.make()
        var options = ShotOptions()
        options.seconds = 10
        options.textRight = 720
        let shot = try GlyphShot.render(folder: Self.cloud, options: options, renderer: renderer)

        let theme = try GlyphBake.theme(folder: Self.cloud)
        let world = WorldInputs()
        let scene = GlyphScene(theme: theme, world: { world })
        func frame(_ tick: Int) -> SceneFrame {
            SceneFrame(
                width: options.width, height: options.height, time: Double(tick) / 24,
                date: options.at.addingTimeInterval(Double(tick) / 24 - options.seconds), still: false, light: false,
                view: 1, textRight: options.textRight)
        }
        try scene.prepare(renderer)
        for tick in 0...240 { _ = scene.revision(layer: 0, frame: frame(tick)) }
        let app = try OffscreenRender.render(glyphs: scene, frame: frame(240), scale: 2, renderer: renderer)
        #expect(shot == app)

        options.seconds = 0
        let first = try GlyphShot.render(folder: Self.cloud, options: options, renderer: renderer)
        #expect(shot != first)
    }

    @Test func aCloudLayersRegionIsTheCanvas() throws {
        let theme = try GlyphBake.theme(folder: Self.cloud)
        var options = ShotOptions()
        options.textRight = 720
        let canvas = try GlyphShot.rect("canvas", theme: theme, options: options, tick: 0, scale: 2)
        #expect(try GlyphShot.rect("layer:grove", theme: theme, options: options, tick: 0, scale: 2) == canvas)
        #expect(try GlyphShot.rect("layer:drift", theme: theme, options: options, tick: 100, scale: 2) == canvas)
        // Clipped to a window the canvas overhangs.
        options.height = 40
        let clipped = try GlyphShot.rect("layer:grove", theme: theme, options: options, tick: 0, scale: 2)
        #expect(clipped.y + clipped.h <= 80 && clipped.h < canvas.h)
    }

    // MARK: A cloud in characters

    /// A theme of `chars` (JavaScript, or none) whose one cloud is given `given` as its `chars`.
    static func lettered(chars: String?, given: String) throws -> ThemeFolder {
        try GlyphCharBakeTests.folder(chars: chars, body: """
            const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40, centre: [80, 300]});
            g.cloud("tree", {camera, sizeAt: 10, chars: \(given)}, (c) => c.point(0, 0, 0, {ink: white, size: 1}));
            """)
    }

    @Test func aCloudSaysItsCharactersInTheSource() throws {
        let set = #"" .|_#A'""#
        for (among, indices) in [(" .#", [0, 1, 4]), ("#. ", [4, 1, 0]), ("A'", [5, 6])] {
            let folder = try Self.lettered(chars: set, given: #"{among: "\#(among)", gain: 2.5, dim: 0.25}"#)
            let theme = try GlyphBake.theme(folder: folder.url, draw: GlyphCharBakeTests.full)
            let layer = try Self.layer("tree", in: theme)
            let cloud = try #require(layer.cloud)
            // The cloud is in characters, its point names a material of the theme's, and that material is the ramp.
            #expect(cloud.chars, "\(among)")
            let named = GlyphCloudPoint.at(0, in: layer.cells).material
            #expect(theme.materials.indices.contains(named), "\(among): material \(named) of \(theme.materials.count)")
            if theme.materials.indices.contains(named) {
                #expect(theme.materials[named] == GlyphMaterial(among: indices, gain: 2.5, dim: 0.25), "\(among)")
            }
        }
        let over = GlyphCaps.cloudCharGain.upperBound + 1
        for (chars, given, says) in [
            (set, ##"{among: " Z#"}"##, "is not one of the theme's characters"),
            (set, ##"{among: "# #"}"##, "twice"),
            (set, ##"{among: " #", gain: \##(over)}"##, "gain"),
            (nil, ##"{among: " #"}"##, "give the theme's characters as chars in cozy.glyphs"),
        ] as [(String?, String, String)] {
            let folder = try Self.lettered(chars: chars, given: given)
            do {
                _ = try GlyphBake.theme(folder: folder.url, draw: GlyphCharBakeTests.full)
                Issue.record("\(given) was baked")
            } catch BakeError.script(.exception(let line)) {
                #expect(line.contains("tree") && line.contains(says), "\(line)")
            }
        }
    }

    /// The points of a cloud in characters, in the order given: none of them shines.
    static func bakedPoints(_ layer: String, chars: String, body: String) throws -> (GlyphTheme, [GlyphCloudPoint]) {
        let folder = try GlyphCharBakeTests.folder(chars: chars, body: """
            const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40, centre: [80, 300]});
            \(body)
            """)
        let theme = try GlyphBake.theme(folder: folder.url, draw: GlyphCharBakeTests.full)
        return (theme, Self.points(of: try Self.layer(layer, in: theme)))
    }

    @Test func aCloudsOwnCharsMakeAMaterialAndTwoThatSayTheSameAreOne() throws {
        let set = #"" .|_#A'""#
        let tree = #"g.cloud("tree", {camera, sizeAt: 10, chars: {among: " .#", gain: 2, dim: 0.5}}, (c) => c.point(0, 0, 0, {ink: white, size: 1}));"#
        let bush = #"g.cloud("bush", {camera, sizeAt: 10, chars: {among: " .#", gain: 2, dim: 0.5}}, (c) => c.point(1, 0, 0, {ink: white, size: 1}));"#
        let (two, _) = try Self.bakedPoints("bush", chars: set, body: tree + "\n" + bush)
        #expect(two.materials == [GlyphMaterial(among: [0, 1, 4], gain: 2, dim: 0.5)])
        let fern = #"g.cloud("fern", {camera, sizeAt: 10, chars: {among: " .#", gain: 2, dim: 0.25}}, (c) => c.point(2, 0, 0, {ink: white, size: 1}));"#
        let (three, fernPoints) = try Self.bakedPoints("fern", chars: set, body: [tree, bush, fern].joined(separator: "\n"))
        #expect(three.materials.count == 2)
        let bushPoints = Self.points(of: try Self.layer("bush", in: three))
        let treePoints = Self.points(of: try Self.layer("tree", in: three))
        #expect(treePoints.map(\.material) == bushPoints.map(\.material))
        #expect(fernPoints.map(\.material) != bushPoints.map(\.material))
        if let fern = fernPoints.first, three.materials.indices.contains(fern.material) {
            #expect(three.materials[fern.material] == GlyphMaterial(among: [0, 1, 4], gain: 2, dim: 0.25))
        }
    }

    @Test func aPointTakesTheMaterialItNamesAndElseItsClouds() throws {
        let (theme, points) = try Self.bakedPoints("tree", chars: #"" .|_#A'""#, body: """
            const b = g.material({among: "A'", gain: 3, dim: 0.1});
            const a = g.material({among: " .#", gain: 2, dim: 0.5});
            g.cloud("tree", {camera, sizeAt: 10, chars: a}, (c) => {
              c.point(0, 0, 0, {ink: white, size: 1});
              c.point(1, 0, 0, {ink: white, size: 1, chars: b});
            });
            """)
        let a = try #require(theme.materials.firstIndex(of: GlyphMaterial(among: [0, 1, 4], gain: 2, dim: 0.5)))
        let b = try #require(theme.materials.firstIndex(of: GlyphMaterial(among: [5, 6], gain: 3, dim: 0.1)))
        #expect(points.map(\.material) == [a, b])
    }

    @Test func aMaterialOfOneCharacterAndAGroundBakes() throws {
        let (theme, points) = try Self.bakedPoints("tree", chars: #"" =#""#, body: """
            const m = g.material({among: "=", ground: white});
            g.cloud("tree", {camera, sizeAt: 10, chars: m}, (c) => c.point(0, 0, 0, {ink: white, size: 1}));
            """)
        let point = try #require(points.first)
        let material = try #require(theme.materials.indices.contains(point.material) ? theme.materials[point.material] : nil)
        #expect(material.among == [1])
        let ground = try #require(material.ground)
        let white = RGB(r: 255, g: 255, b: 255)
        #expect(theme.inks.stops.allSatisfy { $0.colours.indices.contains(ground) && $0.colours[ground] == white })
    }

    @Test func aSourceMayDrawMorePointsInCharactersThanInDots() throws {
        func cloud(_ chars: String) -> String {
            Self.lens + " g.cloud(\"tree\", {camera, sizeAt: 10\(chars)}, (c) => { for (let k = 0; k < "
                + "\(GlyphCaps.cloudPoints + 1); k++) c.point(0, 0, 0, {ink: white, size: 1}); });"
        }
        let letters = try GlyphCharBakeTests.folder(chars: Self.set, body: cloud(#", chars: {among: " .#"}"#))
        let theme = try GlyphBake.theme(folder: letters.url, draw: GlyphCharBakeTests.full)
        #expect(Self.points(of: try Self.layer("tree", in: theme)).count == GlyphCaps.cloudPoints + 1)
        let dots = try GlyphCharBakeTests.folder(chars: Self.set, body: cloud(""))
        do {
            _ = try GlyphBake.theme(folder: dots.url, draw: GlyphCharBakeTests.full)
            Issue.record("a cloud of dots of \(GlyphCaps.cloudPoints + 1) points was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains("tree") && line.contains("dots"), "\(line)")
        }
    }

    static let lens = #"const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40, centre: [80, 300]});"#
    static let set = #"" .|_#A'""#

    @Test(arguments: [
        (nil, ##"g.material({among: " #"});"##, "chars"),
        (Self.set, ##"g.material({among: ""});"##, "among"),
        (Self.set, ###"g.material({among: "##"});"###, "twice"),
        (Self.set, "for (let k = 0; k <= \(GlyphCaps.materials); k++) g.material({among: \"#\", gain: 1 + k / 64});",
         "materials"),
        (Self.set, Self.lens + ##" const m = g.material({among: "#"}); g.cloud("tree", {camera, sizeAt: 10}, (c) => c.point(0, 0, 0, {ink: white, size: 1, chars: m}));"##,
         "dots"),
        (Self.set, Self.lens + ##" g.cloud("tree", {camera, sizeAt: 10, chars: {among: "#"}}, (c) => c.point(0, 0, 0, {ink: white, size: 1, chars: {among: " #"}}));"##,
         "g.material"),
        (Self.set, ##"g.material({among: "#", ground: 99});"##, "ink"),
    ] as [(String?, String, String)])
    func whatAMaterialCannotBeIsRefusedWithALine(_ chars: String?, _ body: String, _ says: String) throws {
        let folder = try GlyphCharBakeTests.folder(chars: chars, body: body)
        do {
            _ = try GlyphBake.theme(folder: folder.url, draw: GlyphCharBakeTests.full)
            Issue.record("\(body) was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains(says), "\(line)")
        }
    }
}
