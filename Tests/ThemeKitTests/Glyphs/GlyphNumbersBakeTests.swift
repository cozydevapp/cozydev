import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A glyph theme's follows and events written against cozy.glyphs (R23, R24, R26): small sources written here to a
/// temporary folder, on a canvas of 20 × 20 cells of 4 pt in tone 2.
@Suite struct GlyphNumbersBakeTests {
    static let canvas = GlyphToneBakeTests.canvas

    /// A camera, a cloud of dots, a surface that emits and the glow it needs, which the sources here use.
    static let things = """
        g.glow({near: {reach: 6, gain: 2}});
          const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40});
          const stone = g.surface({ramp: [0, white]});
          const hot = g.surface({ramp: [0, white], emits: {strength: 1, reach: "near"}});
        """

    static func refusal(_ body: String) throws -> String {
        try GlyphToneBakeTests.refusal("\(things) \(body)", canvas: canvas)
    }

    static func line(_ points: [(Double, Double)]) -> [GlyphFollowPoint] {
        points.map { GlyphFollowPoint(at: $0.0, value: $0.1) }
    }

    @Test func aThemesFollowsAndEventsBakeToWhatItSaid() throws {
        let body = """
            \(Self.things)
              g.cloud("motes", {camera, sizeAt: 10}, (c) => {
                c.point(0, 0, 0, {ink: white, size: 1});
                c.point(1, 0, 0, {ink: white, size: 1});
              }).follows({what: "points", of: "worked", line: [[0, 0.1], [8, 1]], inertia: 60});
              g.parts("moon", 8, (f, i) => f.put(i, 0, {mark: "dot", ink: white}))
                .follows({what: "pick", of: "moonPhase", line: [[0, 0], [1, 7]]});
              g.particles({name: "sparks", count: 20, area: "scene", velocity: [0, 1], spread: 0, life: 2, mark: "dot", ink: white})
                .follows({param: "count", of: "activity", line: [[0, 0], [0.5, 10], [1, 40]], inertia: 2});
              g.particles({name: "rain", count: 20, area: "scene", velocity: [0, 9], spread: 0, life: 2, mark: "dot", ink: white})
                .follows({of: "wind", param: "velocity", from: 1, to: 2, between: [2, 12]});
              const owl = g.event("owl", {every: 240});
              g.clip("hoot", {seconds: 0.5, every: 4}, (f) => f.put(2, 2, {mark: "dot", ink: white})).on(owl, {finishes: true});
              g.clip("streak", {seconds: 0.5, every: 4}, (f) => f.put(4, 2, {mark: "dot", ink: white})).on("meteor");
              g.sky(0.2);
              g.still("waiting", (f) => f.put(3, 3, {mark: "dot", ink: white})).when("in:waited:5:240");
              g.toneStill("ember", {}, (f) => f.tone(0, 0, {surface: hot, tone: 1}))
                .follows({what: "emit", of: {pulse: "owl", seconds: 4}, line: [[0, 0], [1, 2]]});
              g.toneStill("frost", {}, (f) => f.tone(1, 1, {surface: stone, tone: 1}))
                .follows({what: "cover", of: {when: ["dark", "!rain"]}, line: [[0, 0.2], [1, 1]], inertia: 30})
                .follows({what: "column", of: "moonBearing", line: [[-90, -10], [90, 10]]});
            """
        let folder = try GlyphToneBakeTests.folder(body, canvas: Self.canvas)
        let theme = try GlyphBake.theme(folder: folder.url)

        #expect(theme.events == [GlyphTimedEvent(name: "owl", every: 240)])
        #expect(theme.sky == 0.2)
        let hoot = try GlyphToneBakeTests.layer("hoot", in: theme)
        #expect(hoot.on == "owl" && hoot.finishes)
        let streak = try GlyphToneBakeTests.layer("streak", in: theme)
        #expect(streak.on == "meteor" && !streak.finishes)
        #expect(try GlyphToneBakeTests.layer("waiting", in: theme).when == ["in:waited:5:240"])

        #expect(try GlyphToneBakeTests.layer("motes", in: theme).follows == [
            GlyphLayerFollow(
                what: .points, follow: GlyphFollow(of: .number(.worked), line: Self.line([(0, 0.1), (8, 1)]), inertia: 60)),
        ])
        #expect(try GlyphToneBakeTests.layer("moon", in: theme).follows == [
            GlyphLayerFollow(what: .pick, follow: GlyphFollow(of: .number(.moonPhase), line: Self.line([(0, 0), (1, 7)]))),
        ])
        #expect(try GlyphToneBakeTests.layer("ember", in: theme).follows == [
            GlyphLayerFollow(
                what: .emit, follow: GlyphFollow(of: .pulse(event: "owl", seconds: 4), line: Self.line([(0, 0), (1, 2)]))),
        ])
        #expect(try GlyphToneBakeTests.layer("frost", in: theme).follows == [
            GlyphLayerFollow(
                what: .cover,
                follow: GlyphFollow(of: .holds(["dark", "!rain"]), line: Self.line([(0, 0.2), (1, 1)]), inertia: 30)),
            GlyphLayerFollow(
                what: .column, follow: GlyphFollow(of: .number(.moonBearing), line: Self.line([(-90, -10), (90, 10)]))),
        ])

        let fields = Dictionary(uniqueKeysWithValues: theme.stack.compactMap { entry -> (String, [GlyphFollows])? in
            if case .field(let name, _, _, let follows) = entry { return (name, follows) }
            return nil
        })
        let sparks = try #require(fields["sparks"])
        #expect(sparks.count == 1 && sparks[0].param == "count")
        #expect(sparks[0].effective
            == GlyphFollow(of: .number(.activity), line: Self.line([(0, 0), (0.5, 10), (1, 40)]), inertia: 2))
        // Today's pair is kept as it was.
        let rain = try #require(fields["rain"])
        #expect(rain == [GlyphFollows(of: .wind, param: "velocity", from: 1, to: 2, low: 2, high: 12)])
    }

    /// The world's shape as numbers (R13, R15): each follows into the baked theme by its name, and `kpKnown` is a
    /// condition a layer may ask.
    @Test func aSourceFollowsEachNewNumberAndAsksKpKnown() throws {
        let names = [
            "sunLatitude", "sunLongitude", "sunBearing", "sunElevation", "moonLatitude", "moonLongitude",
            "starsLongitude", "season", "placeLatitude", "placeLongitude", "kp", "mercuryLatitude", "mercuryLongitude",
            "venusLatitude", "venusLongitude", "marsLatitude", "marsLongitude", "jupiterLatitude", "jupiterLongitude",
            "saturnLatitude", "saturnLongitude",
        ]
        let layers = names.map { name in
            #"g.parts("\#(name.lowercased())-p", 4, (f, i) => f.put(i, 0, {mark: "dot", ink: white})).follows({what: "pick", of: "\#(name)", line: [[0, 0], [1, 3]]});"#
        }
        let body = """
            \(Self.things)
              \(layers.joined(separator: "\n  "))
              g.still("aurora-watch", (f) => f.put(3, 3, {mark: "dot", ink: white})).when("kpKnown", "in:kp:4:9");
            """
        let folder = try GlyphToneBakeTests.folder(body, canvas: Self.canvas)
        let theme: GlyphTheme
        do {
            theme = try GlyphBake.theme(folder: folder.url)
        } catch {
            Issue.record("refused: \(Bake.messages(for: error, budget: .glyphs).joined(separator: "\n"))")
            return
        }
        for name in names {
            let number = try #require(GlyphNumber(rawValue: name), "\(name)")
            #expect(try GlyphToneBakeTests.layer(name.lowercased() + "-p", in: theme).follows == [
                GlyphLayerFollow(what: .pick, follow: GlyphFollow(of: .number(number), line: Self.line([(0, 0), (1, 3)]))),
            ], "\(name)")
        }
        #expect(try GlyphToneBakeTests.layer("aurora-watch", in: theme).when == ["kpKnown", "in:kp:4:9"])
    }

    /// A number the engine does not have is refused by its own name, and the refusal lists those it has, the world's
    /// shape among them.
    @Test func aNumberTheEngineLacksIsRefusedByItsName() throws {
        let line = try Self.refusal(
            #"g.parts("s", 4, (f, i) => f.put(i, 0, {mark: "dot", ink: white})).follows({what: "pick", of: "nowhereLatitude", line: [[0, 0], [1, 3]]});"#)
        #expect(line.contains("nowhereLatitude"), "\(line)")
        for known in ["sunLatitude", "starsLongitude", "season", "kp", "issLatitude", "tiangongLongitude"] {
            #expect(line.contains(known), "\(known): \(line)")
        }
    }

    static let still = #"g.still("s", (f) => f.put(0, 0, {mark: "dot", ink: white}))"#
    static let parts = #"g.parts("s", 4, (f, i) => f.put(i, 0, {mark: "dot", ink: white}))"#
    static let dots = #"g.cloud("s", {camera, sizeAt: 10}, (c) => c.point(0, 0, 0, {ink: white, size: 1}))"#
    static let rise = "line: [[0, 0], [1, 1]]"

    /// A source's body and a word the refusal's line holds.
    static let refusals: [(String, String, String)] = [
        ("unknownWhat", #"\#(still).follows({what: "colour", of: "worked", \#(rise)});"#, "colour"),
        ("lineOfOne", #"\#(parts).follows({what: "pick", of: "worked", line: [[0, 1]]});"#, "a line of 1"),
        ("atDoesNotRise", #"\#(parts).follows({what: "pick", of: "worked", line: [[1, 0], [1, 1]]});"#, "does not rise"),
        ("inertiaUnder", #"\#(parts).follows({what: "pick", of: "worked", \#(rise), inertia: -1});"#, "inertia"),
        ("unknownNumber", #"\#(parts).follows({what: "pick", of: "hunger", \#(rise)});"#, "no number the engine knows"),
        ("twice",
         #"\#(parts).follows({what: "pick", of: "worked", \#(rise)}).follows({what: "pick", of: "waited", \#(rise)});"#,
         "twice"),
        ("finishesOnAStill", #"\#(still).on("meteor", {finishes: true});"#, "finishes"),
        ("eventOfTheEngine", #"g.event("commit", {every: 60});"#, "already a word of the engine's"),
        ("clipOnNoEvent", #"g.clip("s", {seconds: 0.5, every: 4}, (f) => {}).on("owl");"#, "no event"),
        ("inOfNoNumber", #"\#(still).when("in:hunger:0:1");"#, "in:hunger:0:1"),
        // What the reader refuses of a follow beyond the brief's list (R24, F4, F7, F11, F14).
        ("coverOnALift", #"g.toneStill("s", {lift: true}, (f) => {}).follows({what: "cover", of: "worked", \#(rise)});"#,
         "a lift has none of it"),
        ("glossOnDots", #"\#(dots).follows({what: "gloss", of: "worked", \#(rise)});"#, "a cloud of dots has none of it"),
        ("pickOverParts", #"\#(parts).follows({what: "pick", of: "worked", line: [[0, 0], [1, 4]]});"#, "0...3"),
        ("pickAndCount",
         #"\#(parts).follows({what: "pick", of: "worked", \#(rise)}).follows({what: "count", of: "worked", \#(rise)});"#,
         "both pick and count"),
        ("pulseOfNoEvent", #"\#(parts).follows({what: "pick", of: {pulse: "owl", seconds: 4}, \#(rise)});"#, "no event"),
        ("sameEmittingSurface",
         #"g.toneStill("s", {}, (f) => f.tone(0, 0, {surface: hot, tone: 1})).follows({what: "emit", of: "worked", \#(rise)}); g.toneStill("t", {}, (f) => f.tone(1, 0, {surface: hot, tone: 1})).follows({what: "emit", of: "waited", \#(rise)});"#,
         "same emitting surface"),
        ("liveByActivity",
         #"g.waves({name: "s", waves: [{kx: 1, ky: 0, speed: 1, slope: 0.5, phase: 0}], caustic: [1, 1, 1, 1], live: 0.5, inks: {shallow: white, middle: white, deep: white, glint: white}, spark: 0, dashBelow: 0}).follows({param: "live", of: "activity", \#(rise)});"#,
         "not the world's"),
        ("movedTooMany",
         #"for (let k = 0; k <= \#(GlyphCaps.movedToneLayers); k++) g.toneStill("s" + k, {}, (f) => {}).follows({what: "row", of: "worked", \#(rise)});"#,
         "\(GlyphCaps.movedToneLayers)"),
    ]

    @Test(arguments: refusals.map { ($0.0, $0.1, $0.2) })
    func cozyRefusesAFollowThatDoesNotFit(_ name: String, _ body: String, _ word: String) throws {
        let line = try Self.refusal(body)
        // The builder's own line, not the reader's: it names the call, or the layer in quotes as the reader does not.
        #expect(line.contains("g.") || line.contains(#""s"#), "\(name) was not refused by the builder: \(line)")
        #expect(line.contains(word), "\(name): \(line)")
    }
}
