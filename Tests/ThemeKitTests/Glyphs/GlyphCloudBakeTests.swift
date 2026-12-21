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
    // MARK: A pivot, a rider and an angle's follow

    static let grove = #"g.cloud("grove", {camera, sizeAt: 12,"#
    static let drift = #"g.cloud("drift", {camera, sizeAt: 12}"#
    static let driftEnds = #"}).when("asking");"#

    /// The fixture's grove given a pivot over its turn's and a light whose elevation follows, and its drift riding it
    /// about the same pivot, turned and tilted by follows of its own.
    static let riding: [(String, String)] = [
        (grove, #"const grove = g.cloud("grove", {camera, sizeAt: 12, pivot: [0, 5, 0],"#),
        (emits, #"}).emits({strength: 1, reach: "near"}).follows({what: "lightElevation", of: "waited", line: [[0, -10], [40, 60]], inertia: 2});"#),
        (drift, #"g.cloud("drift", {camera, sizeAt: 12, pivot: [0, 5, 0], rides: grove}"#),
        (driftEnds, #"}).when("asking").follows({what: "turn", of: "waited", line: [[0, 0], [40, 360]]}).follows({what: "tilt", of: "waited", line: [[0, 0], [40, 20]]});"#),
    ]

    /// The theme the file of the fixture with `edits` reads to, or nil, with an issue, when the bake refuses it.
    static func baked(_ edits: [(String, String)]) throws -> (theme: GlyphTheme, file: Data)? {
        let folder = try GlyphCheckTests.edited(edits, fixture: "cloud")
        do {
            let report = try GlyphBake.bake(folder: folder.url)
            let file = try Data(contentsOf: URL(fileURLWithPath: report.outputPath))
            return (try GlyphFile.read(file), file)
        } catch {
            Issue.record("the bake refused: \(Bake.messages(for: error, budget: .glyphs).joined(separator: "\n"))")
            return nil
        }
    }

    @Test func aSourceWritesAPivotARiderAndAnAngleFollow() throws {
        let baked = try Self.baked(Self.riding)
        let theme = try #require(baked?.theme)
        let grove = try Self.layer("grove", in: theme), drift = try Self.layer("drift", in: theme)
        #expect(grove.cloud?.pivot == [0, 5, 0] && grove.cloud?.rides == nil)
        #expect(drift.cloud?.pivot == [0, 5, 0] && drift.cloud?.rides == "grove")
        #expect(grove.follows == [GlyphLayerFollow(what: .lightElevation, follow: GlyphFollow(
            of: .number(.waited), line: [.init(at: 0, value: -10), .init(at: 40, value: 60)], inertia: 2))])
        #expect(drift.follows == [
            GlyphLayerFollow(what: .turn, follow: GlyphFollow(
                of: .number(.waited), line: [.init(at: 0, value: 0), .init(at: 40, value: 360)])),
            GlyphLayerFollow(what: .tilt, follow: GlyphFollow(
                of: .number(.waited), line: [.init(at: 0, value: 0), .init(at: 40, value: 20)])),
        ])
        // The fixture as it was writes neither key.
        let plain = try #require(try Self.baked([])?.theme)
        #expect(try Self.layer("drift", in: plain).cloud?.rides == nil)
        #expect(try Self.layer("grove", in: plain).cloud?.pivot == nil)
    }

    /// Each of the reader's refusals of a pivot, a rider or an angle's follow, made in the source: the line the bake
    /// says, which begins with the call that made it.
    static let refused: [(edits: [(String, String)], call: String, says: String)] = {
        let named = (grove, #"const grove = g.cloud("grove", {camera, sizeAt: 12,"#)
        func driftFollows(_ follow: String) -> (String, String) { (driftEnds, #"}).when("asking").follows("# + follow + ");") }
        let turn = #"{what: "turn", of: "waited", line: [[0, 0], [40, 90]]}"#
        return [
            // An angle's follow on a layer of cells.
            ([(#"}).when("urgent");"#, #"}).when("urgent").follows("# + turn + ");")], #"still "hot".follows"#, "turn"),
            // An inertia on a turn and on a tilt.
            (riding.dropLast() + [driftFollows(#"{what: "turn", of: "waited", line: [[0, 0], [40, 90]], inertia: 2}"#)],
             #"cloud "drift".follows"#, "inertia"),
            (riding.dropLast() + [driftFollows(#"{what: "tilt", of: "waited", line: [[0, 0], [40, 90]], inertia: 2}"#)],
             #"cloud "drift".follows"#, "inertia"),
            // A turn follow beside the camera's turn, on a cloud that rides nothing.
            ([driftFollows(turn)], #"cloud "drift".follows"#, "turn"),
            // Riding what is no cloud's handle.
            ([(drift, #"g.cloud("drift", {camera, sizeAt: 12, rides: "grove"}"#)], #"g.cloud("drift")"#, "rides"),
            // Riding a rider.
            ([named, (drift, #"const drift = g.cloud("drift", {camera, sizeAt: 12, rides: grove}"#),
              ("return g.doc();", #"g.cloud("star", {camera, sizeAt: 12, rides: drift}, (c) => { c.point(0, 0, 0, {ink: leaf, size: 0.5}); });"#
                + "\n  return g.doc();")],
             #"g.cloud("star")"#, "rides"),
            // Riding a tilted cloud.
            ([named, (emits, #"}).emits({strength: 1, reach: "near"}).follows({what: "tilt", of: "waited", line: [[0, 0], [40, 20]]});"#),
              (drift, #"g.cloud("drift", {camera, sizeAt: 12, rides: grove}"#)],
             #"g.cloud("drift")"#, "tilt"),
            // Riding a cloud that does not turn: the camera sways.
            ([(camera, "motion: {sway: {degrees: 4, period: 12}}"), named, (drift, #"g.cloud("drift", {camera, sizeAt: 12, rides: grove}"#)],
             #"g.cloud("drift")"#, "turn"),
            // A rider of another camera, and of another pivot.
            ([named, (drift, #"g.cloud("drift", {camera: g.camera({eye: [0, 2, -11], look: [0, 2, 0], fov: 40, centre: [60, 60], "#
                + #"motion: {turn: {period: 30}}}), sizeAt: 12, rides: grove}"#)],
             #"g.cloud("drift")"#, "camera"),
            ([named, (drift, #"g.cloud("drift", {camera, sizeAt: 12, pivot: [0, 1, 0], rides: grove}"#)], #"g.cloud("drift")"#, "pivot"),
            // The light's elevation on a cloud without a light, and on one whose light stands straight up.
            ([driftFollows(#"{what: "lightElevation", of: "waited", line: [[0, 0], [40, 90]]}"#)], #"cloud "drift".follows"#, "light"),
            ([("light: [1, 2, -1]", "light: [0, 2, 0]"),
              (emits, #"}).emits({strength: 1, reach: "near"}).follows({what: "lightElevation", of: "waited", line: [[0, 0], [40, 90]]});"#)],
             #"cloud "grove".follows"#, "light"),
            // A pivot beside the turn's other pivot, and one past the reach.
            ([(grove, #"g.cloud("grove", {camera, sizeAt: 12, pivot: [1, 0, 0],"#)], #"g.cloud("grove")"#, "pivot"),
            ([(grove, #"g.cloud("grove", {camera, sizeAt: 12, pivot: [0, 600, 0],"#)], #"g.cloud("grove")"#, "pivot"),
        ]
    }()

    @Test func theBuilderRefusesWhatTheReaderRefuses() throws {
        for (k, refusal) in Self.refused.enumerated() {
            let line = try Self.refusal(refusal.edits)
            var said = Substring(line)
            for word in ["bake: ", "Error: "] where said.hasPrefix(word) { said = said.dropFirst(word.count) }
            #expect(said.hasPrefix(refusal.call), "refusal \(k): \(line)")
            #expect(said.contains(refusal.says), "refusal \(k): \(line)")
        }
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

    // MARK: Where a cloud's point lands

    /// The canvas of `GlyphToneCloudTests` in the source's words: 240 × 600 pt of 2 pt cells in tone 2, so a tone cell
    /// is a point, and its camera at (0, 0, −10) looking at the origin, whose focal length is 300 pt and which lands
    /// at (120, 300) pt.
    static let poseCanvas = #"{columns: 120, rows: 300, anchor: "top", cell: [2, 2], tone: 2}"#
    static let poseCamera = "g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [120, 300]})"

    /// What `g.project` gives for `call`'s arguments after the camera, run on that canvas in the sandbox.
    static func projected(_ call: String) throws -> [String: Double] {
        let source = """
            function make() {
              const g = cozy.glyphs({name: "t", title: "T", author: "cozydev", version: "1.0.0", license: "MIT",
                canvas: \(poseCanvas)});
              const camera = \(poseCamera);
              return g.project(camera, \(call));
            }
            """
        let scripts = try #require(Bake.library) + [(name: "t.js", source: source)]
        let out = try JSSandbox(budget: JSBudget()).run(scripts: scripts, call: "make", argument: "{}").json
        return try #require(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Double], "\(out)")
    }

    /// Task 3's point a quarter tilt lifts over the origin, a third of a tone cell right of the middle: tilted 30 and
    /// turned 90 it stands at (1.7465, 1.0083, 0.0167), 10.0167 along the view.
    static let lifted = "[1 / 60, 0, -(2 + 1 / 60)]"

    @Test func aProjectedPointIsWhereTheEngineDrawsItInNumbers() throws {
        let p = try Self.projected("\(Self.lifted), {tilt: 30, turn: 90}")
        #expect(abs((p["x"] ?? .nan) - 172.307) < 0.01, "\(p)")
        #expect(abs((p["y"] ?? .nan) - 269.800) < 0.01, "\(p)")
        #expect(abs((p["depth"] ?? .nan) - 10.0167) < 0.001, "\(p)")
    }

    @Test func aPointBehindTheEyeHasNoPlace() throws {
        let p = try Self.projected("[0, 0, -12]")
        #expect((p["depth"] ?? .nan) <= 0, "\(p)")
        #expect(p["x"] == nil && p["y"] == nil, "\(p)")
    }

    @Test func aPivotOfItsOwnMovesTheProjection() throws {
        // Task 3's swung point: (1.1875, −1.1875, −300), 290 behind the eye, tilted a half turn about (0, 0, 200)
        // stands at (1.1875, 1.1875, 700), 710 from the eye.
        let p = try Self.projected("[1.1875, -1.1875, -300], {tilt: 180, pivot: [0, 0, 200]}")
        #expect(abs((p["x"] ?? .nan) - 120.5) < 0.01, "\(p)")
        #expect(abs((p["y"] ?? .nan) - 299.5) < 0.01, "\(p)")
        #expect((p["depth"] ?? .nan) > 0, "\(p)")
    }

    /// A tone theme on that canvas whose tone still lays a cell where `g.project` puts the lifted point, turned 90 and
    /// tilted 30, when `mark`; and whose cloud in tone holds that point, turned by `moonBearing` and tilted by
    /// `moonElevation` through the numbers themselves, when `cloud`.
    static func posedFolder(mark: Bool, cloud: Bool) throws -> ThemeFolder {
        let line = "line: [[-180, -180], [180, 180]]"
        let source = """
            function generate() {
              const g = cozy.glyphs({name: "t", title: "T", author: "cozydev", version: "1.0.0", license: "MIT",
                canvas: \(poseCanvas)});
              g.rim([[-6, 0], [15, 0.9]]);
              g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
              g.ink("#000000");
              const white = g.ink("#ffffff");
              const red = g.ink("#ff0000");
              const lit = g.surface({ramp: [0, red, white]});
              const camera = \(poseCamera);
              const p = g.project(camera, \(lifted), {tilt: 30, turn: 90});
              \(mark ? "" : "//") g.toneStill("mark", {}, (f) => f.tone(Math.floor(p.x / g.toneGrid.cell.width), Math.floor(p.y / g.toneGrid.cell.height), {surface: lit, tone: 1}));
              \(cloud ? "" : "//") g.cloud("lifted", {camera, sizeAt: 10, fog: [1024, 1024], tone: lit}, (c) => c.point(\(lifted.dropFirst().dropLast()), {})).follows({what: "turn", of: "moonBearing", \(line)}).follows({what: "tilt", of: "moonElevation", \(line)});
              g.still("ask", (f) => f.put(0, 0, {mark: "dot", ink: white})).when("asking");
              g.still("hot", (f) => f.put(1, 0, {mark: "dot", ink: white})).when("urgent");
              return g.doc();
            }
            """
        return try ThemeFolder(
            manifest: #"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#, files: ["t.js": source])
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func aProjectedPointIsWhereTheEngineDrawsIt() throws {
        let renderer = try SceneRenderer.make()
        var signals = SceneSignals()
        signals.numbers["moonBearing"] = 90
        signals.numbers["moonElevation"] = 30
        func render(mark: Bool, cloud: Bool) throws -> RGBAImage {
            let folder = try Self.posedFolder(mark: mark, cloud: cloud)
            let theme = try GlyphBake.theme(folder: folder.url)
            let frame = SceneFrame(
                width: 960, height: 600, time: 0, date: Date(timeIntervalSince1970: 1_798_000_000), still: false,
                light: false, view: 1, signals: signals, textRight: 720)
            return try OffscreenRender.render(
                glyphs: GlyphScene(theme: theme, world: { WorldInputs() }), frame: frame, scale: 2, renderer: renderer)
        }
        /// The tone cells, as [column, row], whose 2 × 2 pixels on the canvas at the window's right differ from bare's.
        func cells(_ image: RGBAImage, over bare: RGBAImage) -> Set<[Int]> {
            var found = Set<[Int]>()
            for y in 0..<image.height {
                for x in 1440..<image.width {
                    let i = (y * image.width + x) * 4
                    if image.pixels[i..<i + 4] != bare.pixels[i..<i + 4] { found.insert([(x - 1440) / 2, y / 2]) }
                }
            }
            return found
        }
        let bare = try render(mark: false, cloud: false)
        #expect(cells(try render(mark: false, cloud: true), over: bare) == [[172, 269]])
        #expect(cells(try render(mark: true, cloud: false), over: bare) == [[172, 269]])
    }
}
