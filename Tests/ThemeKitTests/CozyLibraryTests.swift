import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The theme and the palette most snippets start from: two colours, so ink 3 is past it. finish() gives
/// what every doc needs (a rim, the alarm and its beam, the man) and returns t.doc().
private let preamble = """
    const t = cozy.theme({name: "test", title: "Test", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
    t.palette("land", [[0, ["#101820", "#203040"]]]);
    const finish = () => {
      t.rim([[0, 1]]);
      t.place("home", {x: 0, y: 0});
      t.layer({name: "beam", kind: "beam", cadence: 1});
      t.layer({name: "man", kind: "man", cadence: 1});
      t.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
      return t.doc();
    };
    """

/// Runs cozy.js, then `generate` built from the preamble and `body`, and returns the JSON it gave.
private func run(_ body: String, argument: String = "{}") throws -> String {
    let source = "function generate(input) {\n\(preamble)\n\(body)\n}"
    let scripts = try #require(Bake.library) + [(name: "test.js", source: source)]
    return try JSSandbox(budget: JSBudget()).run(scripts: scripts, call: "generate", argument: argument).json
}

/// The message the run threw, or nil when it did not end in a script's exception.
private func thrown(_ body: String) -> String? {
    do {
        _ = try run(body)
        return nil
    } catch JSSandboxError.exception(let message) {
        return message
    } catch {
        return nil
    }
}

/// JSON text as Foundation objects, which compare key for key and number by number.
private func parsed(_ text: String) throws -> NSObject {
    try #require(try JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed]) as? NSObject)
}

/// A ride `t.carve` baked: the rigid track it wrote and what it returned. `places` are the theme's places as
/// [L, y] (L from the window's right edge, y up from the horizon); the track is played as the app plays a rigid
/// one, every place where it lies.
private struct Carved {
    let track: Track
    let feet: [[Int]]
    /// The frame the carve says it shows on each tick from t0 (empty when it returns none).
    let frames: [Int]
    let marks: [String: Int]
    let seconds: Double
    let places: [String: [Int]]
    /// The ticks before the ride's first moving key, from the call's t0.
    let t0Ticks: Int

    /// Where the track has him on tick `k` of the ride (from t0), as [L, y].
    func spot(_ k: Int) -> [Int]? {
        let place: (String) -> (x: Int, y: Int)? = { name in places[name].map { (x: $0[0], y: -$0[1]) } }
        return track.spot(at: Double(t0Ticks + k) / 24, clamped: place, unclamped: place).map { [$0.x, -$0.y] }
    }

    /// The frame the track's keys give on tick `k` of the ride.
    func frame(_ k: Int) -> Int? { track.drawing(at: Double(t0Ticks + k) / 24).frame }

    /// Where the track has the ground under him on tick `k` and his height over it, as the app places him:
    /// [L, y, lift], the form of `feet`.
    func placed(_ k: Int) -> [Int]? {
        let place: (String) -> (x: Int, y: Int)? = { name in places[name].map { (x: $0[0], y: -$0[1]) } }
        return track.placed(at: Double(t0Ticks + k) / 24, clamped: place, unclamped: place).map { [$0.x, -$0.y, $0.lift] }
    }

    /// The tick of the ride a key is on.
    func tick(_ key: TrackKey) -> Int { Int((key.t * 24).rounded()) - t0Ticks }

    /// His feet on tick `k` with the lift, where the curve has him: [L, y + lift].
    func lifted(_ k: Int) -> [Int] { [feet[k][0], feet[k][1] + feet[k][2]] }

    /// The track's line on tick `k`, before Track.spot rounds it, [L, y], and the larger axis of its span (0 for L,
    /// 1 for y), or both on a key, which ends one span and begins another, and where the span goes as far on each.
    func line(_ k: Int) -> (at: [Double], majors: [Int])? {
        let at = { (key: TrackKey) -> [Double]? in
            places[key.place].map { [Double($0[0] + (key.by?.dx ?? 0)), Double($0[1] + (key.by?.dy ?? 0))] }
        }
        let tick = { (key: TrackKey) in Int((key.t * 24).rounded()) - t0Ticks }
        guard let j = track.keys.lastIndex(where: { tick($0) <= k }), let a = at(track.keys[j]) else { return nil }
        guard tick(track.keys[j]) < k, j + 1 < track.keys.count, let b = at(track.keys[j + 1]) else { return (a, [0, 1]) }
        let f = Double(k - tick(track.keys[j])) / Double(tick(track.keys[j + 1]) - tick(track.keys[j]))
        let (dx, dy) = (abs(b[0] - a[0]), abs(b[1] - a[1]))
        return ([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f], dx == dy ? [0, 1] : dx > dy ? [0] : [1])
    }
}

/// The slalom most carve tests ride: off a start, round four gates in turn on his right and his left, and on down.
private let slalomPoints = "[{at: [-200, 0]}, {at: [-176, -40]}, {at: [-204, -90]}, {at: [-176, -140]}, {at: [-204, -190]}, {at: [-190, -230]}]"
private let slalomPlaces = "{a: [-200, 0], b: [-190, -60], c: [-190, -120], d: [-190, -180], e: [-190, -240], f: [-240, -300]}"

/// Runs `t.carve("run", {places, points, …options})` with the ski table and returns what it baked.
private func carve(
    points: String = slalomPoints, places: String = slalomPlaces, options: String = "facingRight: true, hold: 4, ahead: 6",
    t0Ticks: Int = 0
) throws -> Carved {
    let json = try run(
        "const places = \(places); for (const p in places) t.place(p, {x: -places[p][0], y: places[p][1], fromRight: true}); "
            + "const r = t.carve(\"run\", {places, points: \(points), table: cozy.headings(\"ski\"), "
            + "pose: \"ski\", t0: \(t0Ticks) / 24, \(options)}); return {track: finish().tracks.run, carve: r, places};")
    let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    let track = try JSONDecoder().decode(Track.self, from: try JSONSerialization.data(withJSONObject: try #require(object["track"])))
    let carved = try #require(object["carve"] as? [String: Any])
    let feet = try #require(carved["feet"] as? [[Int]])
    let places = try #require(object["places"] as? [String: [Int]])
    return Carved(
        track: track, feet: feet, frames: (carved["frames"] as? [Int]) ?? [], marks: (carved["marks"] as? [String: Int]) ?? [:],
        seconds: try #require(carved["seconds"] as? Double), places: places, t0Ticks: t0Ticks)
}

/// The centripetal Catmull–Rom through `points` built as Barry and Goldman do (Yuksel, Schaefer & Keyser 2011), its
/// ends extended by reflection, a stretch whose index is in `straight` a line: `samples` points a stretch, each point
/// once, [L, y].
private func centripetalCurve(_ points: [[Double]], straight: Set<Int> = [], samples: Int = 2000) -> [[Double]] {
    func lerp(_ a: [Double], _ b: [Double], _ ta: Double, _ tb: Double, _ t: Double) -> [Double] {
        let f = (t - ta) / (tb - ta)
        return [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]
    }
    var out: [[Double]] = []
    let n = points.count
    for k in 0..<(n - 1) {
        let p1 = points[k], p2 = points[k + 1]
        if straight.contains(k) {
            for j in (k == 0 ? 0 : 1)...samples { out.append(lerp(p1, p2, 0, 1, Double(j) / Double(samples))) }
            continue
        }
        let p0 = k > 0 ? points[k - 1] : [2 * p1[0] - p2[0], 2 * p1[1] - p2[1]]
        let p3 = k + 2 < n ? points[k + 2] : [2 * p2[0] - p1[0], 2 * p2[1] - p1[1]]
        let knot = { (a: [Double], b: [Double]) in sqrt(hypot(b[0] - a[0], b[1] - a[1])) }
        let t0 = 0.0, t1 = knot(p0, p1), t2 = t1 + knot(p1, p2), t3 = t2 + knot(p2, p3)
        for j in (k == 0 ? 0 : 1)...samples {
            let t = t1 + (t2 - t1) * Double(j) / Double(samples)
            let a1 = lerp(p0, p1, t0, t1, t), a2 = lerp(p1, p2, t1, t2, t), a3 = lerp(p2, p3, t2, t3, t)
            let b1 = lerp(a1, a2, t0, t2, t), b2 = lerp(a2, a3, t1, t3, t)
            out.append(lerp(b1, b2, t1, t2, t))
        }
    }
    return out
}

/// The signed curvature of a sampled curve at each sample, positive where its screen heading (0 straight down,
/// positive toward the screen's right) grows.
private func curvatures(_ curve: [[Double]]) -> [Double] {
    let heading = { (a: [Double], b: [Double]) in atan2(b[0] - a[0], -(b[1] - a[1])) }
    return curve.indices.map { i in
        guard i > 0, i + 1 < curve.count else { return 0 }
        var turn = heading(curve[i], curve[i + 1]) - heading(curve[i - 1], curve[i])
        if turn > .pi { turn -= 2 * .pi }
        if turn < -.pi { turn += 2 * .pi }
        let length = (hypot(curve[i + 1][0] - curve[i][0], curve[i + 1][1] - curve[i][1])
            + hypot(curve[i][0] - curve[i - 1][0], curve[i][1] - curve[i - 1][1])) / 2
        return length > 0 ? turn / length : 0
    }
}

@Suite struct CozyLibraryTests {
    @Test func tinyBakes() throws {
        let (_, doc) = try TempTheme().bake()
        #expect(doc.name == "tiny")
        #expect(doc.rim == [RimStop(elevation: -6, alpha: 0.9), RimStop(elevation: 15, alpha: 0.9)])
        let screen = Screen(pitch: 4, angle: 45, level: 0.5)
        #expect(
            doc.plates["hill"]?.shapes == [
                Shape(geometry: .ellipse(cx: 20, cy: 20, rx: 16, ry: 10), ink: 1),
                Shape(geometry: .box(x: 0, y: 20, w: 40, h: 10), ink: 2, screen: screen),
                Shape(geometry: .line(x0: 4, y0: 26, x1: 36, y1: 26, width: 1), ink: 1),
            ])
        #expect(
            doc.sprites["wave"]?.frames == [
                [Shape(geometry: .ellipse(cx: 5, cy: 5, rx: 3, ry: 3), ink: 2)],
                [Shape(geometry: .ellipse(cx: 5, cy: 5, rx: 4, ry: 3), ink: 2)],
            ])
        #expect(
            doc.places == ["rocks": Anchor(x: 100, y: 0, fromRight: true), "lamp": Anchor(x: 100, y: 120, fromRight: true)])
        #expect(doc.layers[1].params == .beam(BeamParams(origin: "lamp", lamp: BeamLamp(x: -5, y: -5, w: 10, h: 10))))
        #expect(doc.alarm == AlarmSpec(place: "rocks", pose: .lantern, beamLayer: "beam"))
        #expect(doc.layers.map(\.kind) == [.sky, .beam, .plates, .sprites, .man])
        #expect(doc.layers.map(\.coarsens) == [true, true, false, false, false])

        // The tower: a taper and a ramped poly, mirrored about x = 10 (the angle and the ramp too), then stripes.
        let ramp = Ramp(x0: 2, y0: 20, x1: 8, y1: 28, to: 0.8)
        let mirroredRamp = Ramp(x0: 18, y0: 20, x1: 12, y1: 28, to: 0.8)
        let tower: [Shape] = [
            Shape(geometry: .taper(cx: 6, top: 2, bottom: 28, topWidth: 4, bottomWidth: 12), ink: 1),
            Shape(
                geometry: .poly(points: [[2, 28], [6, 20], [8, 28]]), ink: 2,
                screen: Screen(pitch: 4, angle: 30, level: 0.2, ramp: ramp)),
            Shape(geometry: .taper(cx: 14, top: 2, bottom: 28, topWidth: 4, bottomWidth: 12), ink: 1),
            Shape(
                geometry: .poly(points: [[18, 28], [14, 20], [12, 28]]), ink: 2,
                screen: Screen(pitch: 4, angle: -30, level: 0.2, ramp: mirroredRamp)),
            Shape(geometry: .box(x: 0, y: 28, w: 20, h: 1), ink: 1),
            Shape(geometry: .box(x: 0, y: 29, w: 20, h: 1), ink: 2),
        ]
        #expect(doc.plates["tower"]?.shapes == tower)
    }

    @Test func plateEmitsShapes() throws {
        let json = try run(
            """
            const p = t.plate("hill", "land", 40, 30);
            p.ellipse(10, 10, 6, 4, 1);
            p.box(0, 20, 40, 10, 2, cozy.screen(4, 45, 0.5));
            return finish().plates.hill;
            """)
        let expected = """
            {"palette": "land", "width": 40, "height": 30, "shapes": [
              {"kind": "ellipse", "ink": 1, "cx": 10, "cy": 10, "rx": 6, "ry": 4},
              {"kind": "box", "ink": 2, "x": 0, "y": 20, "w": 40, "h": 10, "screen": {"pitch": 4, "angle": 45, "level": 0.5}}
            ]}
            """
        #expect(try parsed(json) == parsed(expected))
    }

    @Test func coordinatesRoundToSixteenths() throws {
        let json = try run(
            """
            const p = t.plate("hill", "land", 40, 30);
            p.ellipse(10.03, 10, 6, 4, 1);
            p.ellipse(10.04, 10, 6, 4, 1);
            p.line(5, 5, 20, 5, 1.47, 2);
            return finish().plates.hill.shapes;
            """)
        let expected = """
            [{"kind": "ellipse", "ink": 1, "cx": 10, "cy": 10, "rx": 6, "ry": 4},
             {"kind": "ellipse", "ink": 1, "cx": 10.0625, "cy": 10, "rx": 6, "ry": 4},
             {"kind": "line", "ink": 2, "x0": 5, "y0": 5, "x1": 20, "y1": 5, "width": 1.5}]
            """
        #expect(try parsed(json) == parsed(expected))
    }

    @Test func shapeCapsAtTheCall() throws {
        let plate = #"const p = t.plate("hill", "land", 40, 30);"#
        // The 256th shape is still taken; the 257th is not.
        #expect(try run(plate + "for (let k = 0; k < 256; k++) p.box(0, 0, 1, 1, 1); return {n: p.count()};").contains("256"))
        let tooMany = thrown(plate + "for (let k = 0; k < 257; k++) p.box(0, 0, 1, 1, 1); return {};")
        #expect(tooMany?.contains(#"plate "hill""#) == true && tooMany?.contains("256 shapes") == true, "\(tooMany ?? "no error")")

        let points = "const points = []; for (let k = 0; k < 65; k++) points.push([k % 40, k % 30]);"
        let poly = thrown(plate + points + "p.poly(points, 1); return {};")
        #expect(poly?.contains(#"plate "hill""#) == true && poly?.contains("3...64 points") == true, "\(poly ?? "no error")")

        let thin = thrown(plate + "p.line(5, 5, 20, 5, 0.5, 1); return {};")
        #expect(thin?.contains(#"plate "hill""#) == true && thin?.contains("1...64") == true, "\(thin ?? "no error")")

        let reaching = thrown(plate + "p.line(0.5, 5, 20, 5, 2, 1); return {};")
        #expect(
            reaching?.contains(#"plate "hill""#) == true && reaching?.contains("half its width") == true,
            "\(reaching ?? "no error")")

        // cozy.screen checks its pitch itself, and a plate checks any screen it is given, so a hand-made one too.
        let screen = thrown("cozy.screen(2, 45, 0.5); return {};")
        #expect(screen?.contains("cozy.screen") == true && screen?.contains("3...64") == true, "\(screen ?? "no error")")
        let handMade = thrown(plate + "p.box(0, 0, 4, 4, 1, {pitch: 2, angle: 45, level: 0.5}); return {};")
        #expect(
            handMade?.contains(#"plate "hill""#) == true && handMade?.contains("3...64") == true,
            "\(handMade ?? "no error")")
    }

    @Test func mirrorAppendsShapes() throws {
        let json = try run(
            """
            const p = t.plate("m", "land", 20, 10);
            p.box(2, 0, 6, 4, 1);
            p.mirror();
            return {count: p.count(), shapes: finish().plates.m.shapes};
            """)
        let expected = """
            {"count": 2, "shapes": [
              {"kind": "box", "ink": 1, "x": 2, "y": 0, "w": 6, "h": 4},
              {"kind": "box", "ink": 1, "x": 12, "y": 0, "w": 6, "h": 4}]}
            """
        #expect(try parsed(json) == parsed(expected))
    }

    @Test func flipbookEmitsShapeFrames() throws {
        let json = try run(
            """
            t.flipbook("b", "land", 20, 20, 3, (k, f) => f.ellipse(5 + k, 10, 4, 4, 1), {fps: 6, boil: true});
            return finish().sprites.b;
            """)
        let expected = """
            {"palette": "land", "width": 20, "height": 20, "fps": 6, "boil": true, "frames": [
              [{"kind": "ellipse", "ink": 1, "cx": 5, "cy": 10, "rx": 4, "ry": 4}],
              [{"kind": "ellipse", "ink": 1, "cx": 6, "cy": 10, "rx": 4, "ry": 4}],
              [{"kind": "ellipse", "ink": 1, "cx": 7, "cy": 10, "rx": 4, "ry": 4}]]}
            """
        #expect(try parsed(json) == parsed(expected))
    }

    /// A flipbook's `hold` passes through only when true, and is a flag.
    @Test func flipbookHoldPassesThrough() throws {
        let json = try run(
            """
            t.flipbook("b", "land", 4, 4, 2, (k, f) => f.box(k, 0, 1, 1, 1), {fps: 6, hold: true});
            t.flipbook("c", "land", 4, 4, 2, (k, f) => f.box(k, 0, 1, 1, 1), {fps: 6});
            const d = finish();
            return {b: d.sprites.b.hold, c: "hold" in d.sprites.c};
            """)
        #expect(try parsed(json) == parsed(#"{"b": true, "c": false}"#))
        let odd = thrown(#"t.flipbook("b", "land", 4, 4, 2, (k, f) => f.box(k, 0, 1, 1, 1), {fps: 6, hold: 1}); return {};"#)
        #expect(odd?.contains("hold") == true, "\(odd ?? "no error")")
    }

    /// A flipbook stores each drawing once: frames that draw the same shapes play the first of them, through `play`,
    /// and only the drawings count toward the doc's frames; a flipbook whose frames all differ has no `play` [R50].
    @Test func identicalFramesAreStoredOnce() throws {
        let json = try run(#"""
            const order = [0, 0, 1, 1, 1, 0];
            t.flipbook("held", "land", 20, 20, 6, (k, f) => f.ellipse(5 + order[k], 10, 4, 4, 1), {fps: 6});
            t.flipbook("plain", "land", 20, 20, 3, (k, f) => f.ellipse(5 + k, 10, 4, 4, 1), {fps: 6});
            const d = finish();
            return {held: d.sprites.held, plain: "play" in d.sprites.plain};
            """#)
        let expected = """
            {"held": {"palette": "land", "width": 20, "height": 20, "fps": 6, "boil": false, "frames": [
              [{"kind": "ellipse", "ink": 1, "cx": 5, "cy": 10, "rx": 4, "ry": 4}],
              [{"kind": "ellipse", "ink": 1, "cx": 6, "cy": 10, "rx": 4, "ry": 4}]], "play": [0, 0, 1, 1, 1, 0]},
             "plain": false}
            """
        #expect(try parsed(json) == parsed(expected))
        // 16 books of 64 frames that draw one drawing each count 16 of the doc's frames.
        let few = "for (let b = 0; b < 16; b++) t.flipbook(\"b\" + b, \"land\", 4, 4, 64, (k, f) => f.fill(1), {fps: 6});"
        let room = try parsed(run(few + #" t.flipbook("z", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 6}); return {n: Object.keys(finish().sprites).length};"#))
        #expect(room == (try parsed(#"{"n": 17}"#)))
    }

    @Test func flipbookCapsAtTheCall() throws {
        // One drawing more than a flipbook holds is past it; 1441 frames past the minute it may play, however few its drawings.
        let cap = SceneDocReader.Caps.framesPerFlipbook
        let drawings = thrown("t.flipbook(\"b\", \"land\", 20, 20, \(cap + 1), " + #"(k, f) => f.box(0, 0, 1 + k % 20, 1 + Math.floor(k / 20), 1), {fps: 6}); return {};"#)
        #expect(
            drawings?.contains(#"flipbook "b""#) == true && drawings?.contains("\(cap) drawings") == true,
            "\(drawings ?? "no error")")
        let frames = thrown(#"t.flipbook("b", "land", 20, 20, 1441, (k, f) => f.fill(1), {fps: 6}); return {};"#)
        #expect(frames?.contains(#"flipbook "b""#) == true && frames?.contains("1440 frames") == true, "\(frames ?? "no error")")
        let minute = try parsed(run(#"t.flipbook("b", "land", 20, 20, 1440, (k, f) => f.fill(1), {fps: 24}); const b = finish().sprites.b; return {drawings: b.frames.length, frames: b.play.length};"#))
        #expect(minute == (try parsed(#"{"drawings": 1, "frames": 1440}"#)))

        let shapes = thrown(
            #"t.flipbook("b", "land", 20, 20, 3, (k, f) => { for (let s = 0; s < (k == 1 ? 65 : 1); s++) f.fill(1); }, {fps: 6}); return {};"#)
        #expect(
            shapes?.contains(#"flipbook "b" frame 1"#) == true && shapes?.contains("64 shapes") == true,
            "\(shapes ?? "no error")")

        let outside = thrown(#"t.flipbook("b", "land", 20, 20, 2, (k, f) => f.ellipse(18, 10, 4, 4, 1), {fps: 6}); return {};"#)
        #expect(
            outside?.contains(#"flipbook "b" frame 0"#) == true && outside?.contains("20 × 20") == true,
            "\(outside ?? "no error")")
    }

    /// The doc's frames, places and a flipbook's side are the reader's caps at the call: the library refuses at the
    /// number the reader holds, not at a number of its own.
    @Test func docCapsAreTheReaders() throws {
        let caps = SceneDocReader.Caps.self
        let count = caps.frames / caps.framesPerFlipbook
        // Every drawing of a book differs, so each frame counts (identical drawings are stored once).
        let books = "for (let b = 0; b < \(count); b++) t.flipbook(\"b\" + b, \"land\", 16, 16, \(caps.framesPerFlipbook), (k, f) => f.box(0, 0, 1 + k % 16, 1 + Math.floor(k / 16), 1), {fps: 6});"
        let frames = try parsed(run(books + " return {n: Object.keys(finish().sprites).length};"))
        #expect(frames == (try parsed("{\"n\": \(count)}")))
        let past = thrown(books + #" t.flipbook("z", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 6}); return {};"#)
        #expect(past?.contains("\(caps.frames)") == true, "\(past ?? "no error")")

        let places = "for (let p = 0; p < 95; p++) t.place(\"p\" + p, {x: p, y: 0});"
        #expect(try parsed(run(places + " return {n: Object.keys(finish().places).length};")) == parsed(#"{"n": 96}"#))
        let morePlaces = thrown(places + #" t.place("q", {x: 0, y: 0}); t.place("r", {x: 0, y: 0}); return {};"#)
        #expect(morePlaces?.contains("96 places") == true, "\(morePlaces ?? "no error")")

        let tall = try parsed(run(#"t.flipbook("b", "land", 1024, 1024, 1, (k, f) => f.fill(1), {fps: 6}); return {n: finish().sprites.b.height};"#))
        #expect(tall == (try parsed(#"{"n": 1024}"#)))
        let taller = thrown(#"t.flipbook("b", "land", 4, 1025, 1, (k, f) => f.fill(1), {fps: 6}); return {};"#)
        #expect(taller?.contains("1024") == true, "\(taller ?? "no error")")
    }

    @Test func hashMatchesSwift() throws {
        // Whole numbers a JavaScript number holds exactly, from small ones to past 2^31 and 2^32, both signs.
        var ns: [Int64] = [0, 1, -1, 2, 127, 128, 100_003, Int64(Int32.max), 1 << 31, (1 << 31) + 1, 1 << 32, (1 << 32) + 5,
                           -(1 << 31), -(1 << 31) - 1, (1 << 40) + 3, (1 << 53) - 1, -((1 << 53) - 1)]
        var x: UInt64 = 0x9e37_79b9_7f4a_7c15
        while ns.count < 1000 {
            x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let magnitude = Int64(x >> 11) >> Int64(x & 31)  // spread over 2^0 ... 2^53
            ns.append(x & 32 == 0 ? magnitude : -magnitude)
        }
        let argument = #"{"ns": ["# + ns.map(String.init).joined(separator: ",") + "]}"
        let json = try run("return {hash: input.ns.map(cozy.hash), rand: input.ns.map(cozy.rand)};", argument: argument)
        struct Out: Decodable {
            var hash: [UInt32]
            var rand: [Double]
        }
        let out = try JSONDecoder().decode(Out.self, from: Data(json.utf8))
        #expect(out.hash == ns.map(SlotHash.hash))
        #expect(out.rand == ns.map(SlotHash.rand))
    }

    /// The theme's sky unit is optional, left out of the doc when not given, and 4...64 scene pixels, as the reader
    /// has it.
    @Test func skyUnitPassesThrough() throws {
        func theme(_ extra: String) -> String {
            """
            function generate() {
              const t = cozy.theme({name: "unit", title: "Unit", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4\(extra)});
              t.rim([[0, 1]]);
              t.place("home", {x: 0, y: 40});
              t.layer({name: "beam", kind: "beam", cadence: 1});
              t.layer({name: "man", kind: "man", cadence: 1});
              t.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
              return t.doc();
            }
            """
        }
        #expect(try TempTheme(theme: theme(", unit: 16.5")).bake().1.unit == 16.5)
        let (data, doc) = try TempTheme(theme: theme("")).bake()
        #expect(doc.unit == nil)
        #expect(!String(decoding: data, as: UTF8.self).contains("\"unit\":"))
        for unit in ["3", "65", "\"big\""] {
            let said = thrown(
                #"cozy.theme({name: "u", title: "U", author: "a", version: "1", license: "MIT", horizon: 0.4, unit: \#(unit)}); return {};"#)
            #expect(said?.contains("the sky's unit") == true, "\(unit): \(said ?? "no error")")
        }
        // The reader's words (SceneDocReaderTests.skyUnitIsOptional).
        let said = thrown(
            #"cozy.theme({name: "u", title: "U", author: "a", version: "1", license: "MIT", horizon: 0.4, unit: 65}); return {};"#)
        #expect(said?.contains("the sky's unit is 4...64 scene pixels, not 65") == true, "\(said ?? "no error")")
    }

    /// A beam layer's params take the lantern's size and its three lights, as the reader does.
    @Test func beamParamsPassThrough() throws {
        let theme = """
            function generate() {
              const t = cozy.theme({name: "beam", title: "Beam", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
              t.rim([[0, 1]]);
              t.place("home", {x: 0, y: 40});
              t.layer({name: "beam", kind: "beam", cadence: 1,
                       params: {origin: "home", size: 12, asking: "#ff6c2f", done: "#fff7e6", urgent: "#f2402a"}});
              t.layer({name: "man", kind: "man", cadence: 1});
              t.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
              return t.doc();
            }
            """
        let (_, doc) = try TempTheme(theme: theme).bake()
        #expect(
            doc.layers[0].params
                == .beam(BeamParams(origin: "home", size: 12, asking: "#ff6c2f", done: "#fff7e6", urgent: "#f2402a")))

        func refused(_ params: String) -> String? {
            thrown(#"t.layer({name: "b", kind: "beam", cadence: 1, params: \#(params)}); return {};"#)
        }
        for size in ["1", "600"] {
            let said = refused("{size: \(size)}")
            #expect(said?.contains("the beam's size is 2...512") == true, "\(said ?? "no error")")
        }
        for light in ["asking", "done", "urgent"] {
            let said = refused("{\(light): \"orange\"}")
            #expect(said?.contains("\(light): \"orange\" is not a colour") == true, "\(said ?? "no error")")
        }
    }

    /// A weather layer's params take whether the thunder shows lightning, as the reader does.
    @Test func weatherParamsPassThrough() throws {
        let theme = """
            function generate() {
              const t = cozy.theme({name: "rain", title: "Rain", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
              t.rim([[0, 1]]);
              t.place("home", {x: 0, y: 40});
              t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});
              t.layer({name: "man", kind: "man", cadence: 1});
              t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "home"}});
              t.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
              return t.doc();
            }
            """
        let (_, doc) = try TempTheme(theme: theme).bake()
        #expect(doc.layers[0].params == .weather(WeatherParams(lightning: false)))

        let said = thrown(#"t.layer({name: "w", kind: "weather", cadence: 1, params: {lightning: "no"}}); return {};"#)
        #expect(said?.contains("lightning is true or false") == true, "\(said ?? "no error")")
        let extra = thrown(#"t.layer({name: "w", kind: "weather", cadence: 1, params: {thunder: true}}); return {};"#)
        #expect(extra != nil, "an unknown key is refused")
    }

    /// A weather layer lets snow fall as rain, as the reader names it, and refuses what it does not know.
    @Test func aWeatherLayerLetsSnowFallAsRain() throws {
        let theme = """
            function generate() {
              const t = cozy.theme({name: "rain", title: "Rain", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
              t.rim([[0, 1]]);
              t.place("home", {x: 0, y: 40});
              t.layer({name: "weather", kind: "weather", cadence: 1, params: {falls: "rain"}});
              t.layer({name: "man", kind: "man", cadence: 1});
              t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "home"}});
              t.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
              return t.doc();
            }
            """
        let (_, doc) = try TempTheme(theme: theme).bake()
        #expect(doc.layers[0].params == .weather(WeatherParams(falls: .rain)))
        let said = thrown(#"t.layer({name: "w", kind: "weather", cadence: 1, params: {falls: "hail"}}); return {};"#)
        #expect(said != nil, "what is not snow or rain is refused")
    }

    /// The ground's events a theme may leave out are named in cozy.js as the reader names them.
    @Test func theGroundsEventsAreTheReaders() throws {
        let source = try #require(Bake.library?.first { $0.name == "cozy.js" }?.source)
        let names = EventsParams.groundEvents.map { "\"\($0)\"" }.joined(separator: ", ")
        #expect(source.contains("const GROUND_EVENTS = [\(names)];"))
    }

    /// t.spots takes the place he conjures the garden's mushrooms at, on its own or beside the other two; the doc holds
    /// it under `spots.conjure`, the reader takes what it bakes, and it is held to what the tea place is.
    @Test func spotsTakeAConjurePlace() throws {
        let places = """
            t.place("tea", {x: 40, y: 0}); t.place("gardenLeft", {x: 60, y: 0}); t.place("gardenRight", {x: 116, y: 3});
            t.place("far", {x: 300, y: 0}); t.path("home", "tea", "walk");
            """
        let all = #" t.spots({tea: "tea", garden: ["gardenLeft", "gardenRight"], conjure: "tea"}); return finish();"#
        let doc = try SceneDocReader.read(Data(try run(places + all).utf8)).get()
        #expect(doc.spots == Spots(tea: "tea", garden: ["gardenLeft", "gardenRight"], conjure: "tea"))
        let alone = try run(places + #" t.spots({conjure: "tea"}); return finish().spots;"#)
        #expect(try parsed(alone) == parsed(#"{"conjure": "tea"}"#))

        func said(_ body: String) -> String { thrown(places + " " + body + " return finish();") ?? "no error" }
        #expect(said(#"t.spots({conjure: 7});"#).contains("Error: t.spots: conjure is a string, not 7\n"))
        #expect(
            said(#"t.spots({conjure: "circle"});"#)
                .contains("Error: t.doc(): t.spots (the conjuring place) names no place \"circle\"\n"))
        // A place no path leads to bakes in cozy.js and is the reader's to refuse, as with the tea.
        let apart = try run(places + #" t.spots({conjure: "far"}); return finish();"#)
        let refused = SceneDocReader.read(Data(apart.utf8))
        #expect(throws: (any Error).self) { try refused.get() }
    }

    /// t.spots names where he drinks his tea and the garden's two ends; the doc holds them under `spots`, the
    /// reader takes what it bakes, and a theme that never calls it has no such key.
    @Test func spotsBake() throws {
        let places = """
            t.place("tea", {x: 40, y: 0}); t.place("gardenLeft", {x: 60, y: 0}); t.place("gardenRight", {x: 116, y: 3});
            t.path("home", "tea", "walk");
            """
        let made = try run(places + #" t.spots({tea: "tea", garden: ["gardenLeft", "gardenRight"]}); return finish();"#)
        let doc = try SceneDocReader.read(Data(made.utf8)).get()
        #expect(doc.spots == Spots(tea: "tea", garden: ["gardenLeft", "gardenRight"]))
        let spots = try run(places + #" t.spots({tea: "tea", garden: ["gardenLeft", "gardenRight"]}); return finish().spots;"#)
        #expect(try parsed(spots) == parsed(#"{"tea": "tea", "garden": ["gardenLeft", "gardenRight"]}"#))
        #expect(try parsed(run(places + #" t.spots({tea: "tea"}); return finish().spots;"#)) == parsed(#"{"tea": "tea"}"#))
        #expect(try parsed(run(#"return {has: "spots" in finish()};"#)) == parsed(#"{"has": false}"#))

        /// The call is refused with exactly this message, which the stack follows.
        func expectRefused(_ body: String, _ message: String, sourceLocation: SourceLocation = #_sourceLocation) {
            let said = thrown(places + " " + body + " return finish();")
            #expect(said?.contains("Error: " + message + "\n") == true, "\(said ?? "no error")", sourceLocation: sourceLocation)
        }
        expectRefused(#"t.spots({tea: "tea"}); t.spots({garden: ["gardenLeft", "gardenRight"]});"#, "t.spots: the spots are given once")
        expectRefused(#"t.spots({tea: "tea", coffee: "tea"});"#, #"t.spots: unknown key "coffee"; t.spots has tea, teaFacingRight, rail, garden, conjure, railTall, tableTall, gazeTall"#)
        expectRefused(#"t.spots({tea: "table"});"#, #"t.doc(): t.spots (the tea place) names no place "table""#)
        expectRefused(#"t.spots({garden: ["gardenLeft", "hedge"]});"#, #"t.doc(): t.spots (the garden) names no place "hedge""#)
        expectRefused(#"t.spots({garden: ["gardenLeft"]});"#, "t.spots: the garden is its two ends, left then right, not 1 of them")
        expectRefused(#"t.spots({garden: "gardenLeft"});"#, #"t.spots: the garden is a list, not "gardenLeft""#)
        expectRefused(
            #"t.spots({garden: ["gardenLeft", "gardenLeft"]});"#,
            #"t.spots: the garden runs between two places, not "gardenLeft" twice"#)
        expectRefused(#"t.spots({tea: 7});"#, "t.spots: tea is a string, not 7")
        expectRefused(#"t.spots({railTall: 6.5});"#, "t.spots: railTall is a whole number, not 6.5")
    }

    /// The heights a theme draws its rail and table to are the engine's own, from `ManReach`.
    @Test func theLibrarysReachIsTheEngines() throws {
        let reach = try JSONDecoder().decode([String: Int].self, from: Data(try run("return cozy.reach;").utf8))
        #expect(reach == ["teaRail": ManReach.teaRail, "starRail": ManReach.starRail, "teaTable": ManReach.teaTable])
    }

    /// A theme's bake picks his frame on skis from the engine's own table: `cozy.headings("ski")` is
    /// `ManHeadings.table(.ski)` entry for entry, a pose without a table gives none, and `cozy.skiFrame` names the
    /// frames outside it and the lift rod's top as `ManSki` does, and `cozy.skiCarryFrame` `skiCarry`'s as
    /// `ManSkiCarry` does.
    @Test func theBakeGivesTheThemeTheHeadingsTable() throws {
        let given = try parsed(try run(
            #"return {ski: cozy.headings("ski"), walk: cozy.headings("walk"), "#
                + #"frames: cozy.skiFrame, carry: cozy.skiCarryFrame};"#))
        let table = ManHeadings.table(.ski).map { ["frame": $0.frame, "heading": $0.heading, "lean": $0.lean] as [String: Any] }
        #expect(!table.isEmpty, "ski has no run table")
        var frames: [String: Any] = Dictionary(uniqueKeysWithValues: ManSki.named.map { ($0.name, $0.frame) })
        frames["rodTop"] = ["x": ManSki.rodTop.x, "y": ManSki.rodTop.y]
        let expected = try parsed(String(
            decoding: try JSONSerialization.data(withJSONObject: [
                "ski": table, "walk": [], "frames": frames,
                "carry": Dictionary(uniqueKeysWithValues: ManSkiCarry.named.map { ($0.name, $0.frame) }),
            ]),
            as: UTF8.self))
        #expect(given == expected, "\(given)")
        #expect(thrown(#"cozy.headings("dance");"#)?.contains("cozy.headings(\"dance\")") == true)
    }

    /// t.spots takes a rail of up to three spots at his tea and which way he faces the table.
    @Test func spotsTakeARail() throws {
        let places = """
            t.place("tea", {x: 40, y: 0}); t.place("left", {x: 60, y: 0}); t.place("right", {x: 20, y: 0});
            t.path("home", "tea", "hidden", 4); t.path("tea", "left", "walk"); t.path("right", "tea", "walk");
            """
        let call = #"t.spots({tea: "tea", teaFacingRight: true, railTall: 6, tableTall: 10, rail: [{place: "left", facingRight: true}, {place: "tea", facingRight: false}, {place: "right", facingRight: true}]});"#
        let made = try run(places + " " + call + " return finish();")
        let doc = try SceneDocReader.read(Data(made.utf8)).get()
        #expect(doc.spots?.teaFacingRight == true)
        #expect(
            doc.spots?.rail == [
                RailSpot(place: "left", facingRight: true), RailSpot(place: "tea", facingRight: false),
                RailSpot(place: "right", facingRight: true),
            ])
        let baked = try run(places + " " + call + " return finish().spots;")
        #expect(
            try parsed(baked)
                == parsed(
                    #"{"tea": "tea", "teaFacingRight": true, "railTall": 6, "tableTall": 10, "rail": [{"place": "left", "facingRight": true}, {"place": "tea", "facingRight": false}, {"place": "right", "facingRight": true}]}"#
                ))

        func expectRefused(_ body: String, _ message: String, sourceLocation: SourceLocation = #_sourceLocation) {
            let said = thrown(places + " " + body + " return finish();")
            #expect(said?.contains("Error: " + message + "\n") == true, "\(said ?? "no error")", sourceLocation: sourceLocation)
        }
        expectRefused(#"t.spots({rail: [{place: "left", facingRight: true}]});"#, "t.spots: a rail needs the tea place")
        expectRefused(#"t.spots({tea: "tea", rail: []});"#, "t.spots: the rail has 1...3, not 0")
        expectRefused(
            #"t.spots({tea: "tea", rail: [{place: "tea", facingRight: true}, {place: "left", facingRight: true}, {place: "right", facingRight: true}, {place: "tea", facingRight: false}]});"#,
            "t.spots: the rail has 1...3, not 4")
        expectRefused(
            #"t.spots({tea: "tea", rail: [{place: "left", facingRight: true}, {place: "left", facingRight: false}]});"#,
            #"t.spots: the rail's spots are distinct places, and "left" is twice"#)
        expectRefused(#"t.spots({tea: "tea", rail: "left"});"#, #"t.spots: the rail is a list, not "left""#)
        expectRefused(#"t.spots({tea: "tea", rail: [{place: "left"}]});"#, "t.spots: rail spot 0 facingRight is true or false, not nothing")
        expectRefused(#"t.spots({tea: "tea", teaFacingRight: 1});"#, "t.spots: teaFacingRight is true or false, not 1")
    }

    @Test func aRailNeedsATeaPlaceInTheLibrary() {
        let said = thrown(
            #"t.place("a", {x: 0, y: 0}); t.spots({rail: [{place: "a", facingRight: true}]}); return finish();"#)
        #expect(said?.contains("t.spots") == true, "\(said ?? "no error")")
    }

    @Test func pouringIsAnAtomInTheLibrary() throws {
        let made = try run(
            """
            const p = t.plate("p", "land", 4, 4);
            p.box(0, 0, 4, 4, 1);
            t.layer({name: "land", kind: "plates", cadence: 0, items: [{id: "pot", plate: "p", anchor: {x: 0, y: 0}, when: ["not-pouring"]}]});
            return finish();
            """)
        let doc = try SceneDocReader.read(Data(made.utf8)).get()
        #expect(doc.layers.first { $0.name == "land" }?.items.first?.when == StateCondition(all: ["not-pouring"]))
    }

    /// A weather layer's params take the lines the rain lands hard on, each end an anchor, at most eight of them.
    @Test func weatherLandsPassThrough() throws {
        let made = try run(
            """
            t.layer({name: "w", kind: "weather", cadence: 1, params: {lightning: false, lands: [
              {from: {x: 126, y: 194, fromRight: true}, to: {x: 103, y: 194, fromRight: true}}, {from: {x: 4, y: 0}, to: {x: 9, y: -2}}]}});
            return finish().layers[0].params;
            """)
        let expected = """
            {"lightning": false, "lands": [
              {"from": {"x": 126, "y": 194, "fromRight": true}, "to": {"x": 103, "y": 194, "fromRight": true}},
              {"from": {"x": 4, "y": 0, "fromRight": false}, "to": {"x": 9, "y": -2, "fromRight": false}}]}
            """
        #expect(try parsed(made) == parsed(expected))

        func refused(_ lands: String) -> String? {
            thrown(#"t.layer({name: "w", kind: "weather", cadence: 1, params: {lands: \#(lands)}}); return {};"#)
        }
        let half = refused("[{from: {x: 1, y: 2}}]")
        #expect(half?.contains("lands") == true && half?.contains("to") == true, "\(half ?? "no error")")
        let nine = refused("[" + (0..<9).map { "{from: {x: \($0), y: 0}, to: {x: \($0), y: 9}}" }.joined(separator: ", ") + "]")
        #expect(nine?.contains("lands") == true && nine?.contains("0...8, not 9") == true, "\(nine ?? "no error")")
        let point = refused("[{from: {x: 1, y: 2}, to: {x: 1, y: 2}}]")
        #expect(point?.contains("lands") == true, "\(point ?? "no error")")
        let far = refused("[{from: {x: 5000, y: 2}, to: {x: 1, y: 2}}]")
        #expect(far?.contains("lands") == true, "\(far ?? "no error")")
    }

    /// A weather layer's params may say that all that falls is snow, and nothing else falls but what the weather
    /// says.
    @Test func weatherFallsPassesThrough() throws {
        let made = try run(#"t.layer({name: "w", kind: "weather", cadence: 1, params: {falls: "snow"}}); return finish().layers[0].params;"#)
        #expect(try parsed(made) == parsed(#"{"falls": "snow"}"#))
        let said = thrown(#"t.layer({name: "w", kind: "weather", cadence: 1, params: {falls: "hail"}}); return {};"#)
        #expect(said?.contains("falls") == true && said?.contains(#""hail" is not"#) == true, "\(said ?? "no error")")
    }

    /// The beam's lamp, a rect from its origin or from a place of its own, checked as the reader does.
    @Test func beamLampPassesThrough() throws {
        let theme = """
            function generate() {
              const t = cozy.theme({name: "beam", title: "Beam", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
              t.rim([[0, 1]]);
              t.place("home", {x: 0, y: 40});
              t.place("glass", {x: 4, y: 44});
              t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "home", lamp: {x: -6, y: -8.5, w: 12, h: 10}}});
              t.layer({name: "beam2", kind: "beam", cadence: 1, params: {lamp: {at: "glass", x: 0, y: 0, w: 2, h: 3}}});
              t.layer({name: "man", kind: "man", cadence: 1});
              t.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
              return t.doc();
            }
            """
        let (_, doc) = try TempTheme(theme: theme).bake()
        #expect(doc.layers[0].params == .beam(BeamParams(origin: "home", lamp: BeamLamp(x: -6, y: -8.5, w: 12, h: 10))))
        #expect(doc.layers[1].params == .beam(BeamParams(lamp: BeamLamp(at: "glass", x: 0, y: 0, w: 2, h: 3))))

        func refused(_ lamp: String) -> String? {
            thrown(#"t.layer({name: "b", kind: "beam", cadence: 1, params: {lamp: \#(lamp)}}); return {};"#)
        }
        let cases: [(String, String)] = [
            ("{x: 0, y: 0, w: 0.5, h: 4}", "the lamp's w is 1...512"),
            ("{x: 0, y: 0, w: 4, h: 600}", "the lamp's h is 1...512"),
            ("{x: -513, y: 0, w: 4, h: 4}", "the lamp's x is -512...512"),
            ("{x: 0, y: 0, w: 4}", "the lamp's h is a finite number"),
            ("{x: 0, y: 0, w: 4, h: 4, r: 2}", "unknown key \"r\""),
            ("{at: \"\", x: 0, y: 0, w: 4, h: 4}", "the lamp's place is not empty"),
        ]
        for (lamp, message) in cases {
            let said = refused(lamp)
            #expect(said?.contains(message) == true, "\(lamp): \(said ?? "no error")")
        }
        let missing = thrown(#"""
            t.layer({name: "beam", kind: "beam", cadence: 1, params: {lamp: {at: "pier", x: 0, y: 0, w: 4, h: 4}}});
            t.rim([[0, 1]]);
            t.layer({name: "man", kind: "man", cadence: 1});
            t.place("home", {x: 0, y: 0});
            t.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
            return t.doc();
            """#)
        #expect(missing?.contains("names no place \"pier\"") == true, "\(missing ?? "no error")")
    }

    /// A beam with no ray (ruling R51): `ray: false` passes through with a lamp, and is refused without one, since only
    /// the lamp would light; `ray` is true or false.
    @Test func aBeamWithNoRayNeedsALamp() throws {
        let theme = """
            function generate() {
              const t = cozy.theme({name: "hut", title: "Hut", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
              t.rim([[0, 1]]);
              t.place("home", {x: 0, y: 40});
              t.layer({name: "window", kind: "beam", cadence: 1, params: {origin: "home", ray: false, lamp: {x: -8, y: -8, w: 16, h: 16}}});
              t.layer({name: "man", kind: "man", cadence: 1});
              t.alarm({place: "home", pose: "lantern", beamLayer: "window"});
              return t.doc();
            }
            """
        let (_, doc) = try TempTheme(theme: theme).bake()
        #expect(doc.layers[0].params == .beam(BeamParams(origin: "home", lamp: BeamLamp(x: -8, y: -8, w: 16, h: 16), ray: false)))

        let bare = thrown(#"t.layer({name: "b", kind: "beam", cadence: 1, params: {ray: false}}); return finish();"#)
        #expect(bare?.contains("no ray") == true && bare?.contains("lamp") == true, "\(bare ?? "no error")")
        let word = thrown(#"t.layer({name: "b", kind: "beam", cadence: 1, params: {ray: "no"}}); return {};"#)
        #expect(word?.contains("ray is true or false") == true, "\(word ?? "no error")")
    }

    /// The sky's bodies take the params the reader takes (the gap since Task 20b): the sun's radius and pitch, the
    /// moon's radius, the stars' cell and line width and the sky's saturation, each checked against the reader's range.
    @Test func theSkysBodiesTakeTheirParams() throws {
        let theme = """
            function generate() {
              const t = cozy.theme({name: "sky", title: "Sky", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
              t.rim([[0, 1]]);
              t.place("home", {x: 0, y: 40});
              t.layer({name: "sky", kind: "sky", cadence: 240, params: {saturation: 1}});
              t.layer({name: "stars", kind: "stars", cadence: 1, params: {cell: 48, lineWidth: 1.5}});
              t.layer({name: "sun", kind: "sun", cadence: 240, params: {radius: 2.5, pitch: 4}});
              t.layer({name: "moon", kind: "moon", cadence: 240, params: {radius: 1.5}});
              t.layer({name: "beam", kind: "beam", cadence: 1});
              t.layer({name: "man", kind: "man", cadence: 1});
              t.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
              return t.doc();
            }
            """
        let (_, doc) = try TempTheme(theme: theme).bake()
        #expect(doc.layers[0].params == .sky(SkyParams(saturation: 1)))
        #expect(doc.layers[1].params == .stars(StarsParams(cell: 48, lineWidth: 1.5)))
        #expect(doc.layers[2].params == .sun(SunParams(radius: 2.5, pitch: 4)))
        #expect(doc.layers[3].params == .moon(MoonParams(radius: 1.5)))

        func refused(_ kind: String, _ params: String) -> String? {
            thrown(#"t.layer({name: "x", kind: "\#(kind)", cadence: 1, params: \#(params)}); return {};"#)
        }
        let cases: [(String, String, String)] = [
            ("sky", "{saturation: 2.5}", "the sky's saturation is 0...2"),
            ("sun", "{radius: 0.2}", "the sun's radius is 0.5...8"),
            ("sun", "{pitch: 2}", "the sun's pitch is 3...64"),
            ("moon", "{radius: 9}", "the moon's radius is 0.5...8"),
            ("stars", "{cell: 4}", "the stars' cell is 8...256"),
            ("stars", "{lineWidth: 0.5}", "the stars' line width is 1...64"),
            ("moon", "{pitch: 3}", "unknown key \"pitch\""),
            ("aurora", "{radius: 2}", "unknown key \"radius\""),
        ]
        for (kind, params, message) in cases {
            let said = refused(kind, params)
            #expect(said?.contains(message) == true, "\(kind) \(params): \(said ?? "no error")")
        }
    }

    /// An item's at:<place> names a place: a place that does not exist is refused when the doc is made.
    @Test func anItemsAtNamesAPlace() throws {
        func item(_ place: String) -> String {
            """
            t.flipbook("f", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 6});
            t.place("rocks", {x: 300, y: 40, fromRight: true});
            t.layer({name: "props", kind: "sprites", cadence: 1, items: [{id: "x", sprite: "f", at: "rocks", when: ["at:\(place)"]}]});
            return finish();
            """
        }
        let doc = try SceneDocReader.read(Data(try run(item("rocks")).utf8)).get()
        #expect(doc.layers.first { $0.name == "props" }?.items.first?.when == StateCondition(all: ["at:rocks"]))
        let missing = thrown(item("pier"))
        #expect(missing?.contains(#"names no place "pier""#) == true, "\(missing ?? "no error")")
    }

    /// The ground's events stand at a place an events layer names (ruling R31), which must be a place.
    @Test func groundPassesThrough() throws {
        func layer(_ ground: String) -> String {
            """
            t.place("rocks", {x: 300, y: 40, fromRight: true});
            t.layer({name: "front", kind: "eventsFront", cadence: 1, params: {ground: \(ground)}});
            return finish();
            """
        }
        let doc = try SceneDocReader.read(Data(try run(layer(#""rocks""#)).utf8)).get()
        #expect(doc.layers.first { $0.name == "front" }?.params == .events(EventsParams(ground: "rocks")))
        let missing = thrown(layer(#""pier""#))
        #expect(missing?.contains(#"names no place "pier""#) == true, "\(missing ?? "no error")")
        let empty = thrown(layer(#""""#))
        #expect(empty?.contains("the ground's place is not empty") == true, "\(empty ?? "no error")")
    }

    /// An events layer may leave the ground's events out by name; any other name is refused.
    @Test func withoutPassesThrough() throws {
        func layer(_ without: String) -> String {
            """
            t.layer({name: "front", kind: "eventsFront", cadence: 1, params: {without: \(without)}});
            return finish();
            """
        }
        let doc = try SceneDocReader.read(Data(try run(layer(#"["flag", "maypole"]"#)).utf8)).get()
        #expect(doc.layers.first { $0.name == "front" }?.params == .events(EventsParams(without: ["flag", "maypole"])))
        let unknown = thrown(layer(#"["kite"]"#))
        #expect(unknown?.contains(#""kite" is not one of the ground's events: flag, maypole"#) == true, "\(unknown ?? "no error")")
        let twice = thrown(layer(#"["flag", "flag"]"#))
        #expect(twice?.contains(#"leaves "flag" out once, not twice"#) == true, "\(twice ?? "no error")")
    }

    /// "lit", the lantern on (ruling R31), is an atom as the reader has it.
    /// "by:<place>" is an atom naming a place, as "at:<place>" is; a place that does not exist is refused by t.doc().
    @Test func byIsAnAtom() throws {
        let item = #"const p = t.plate("p", "land", 4, 4); p.box(0, 0, 4, 4, 1); t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "lamp", plate: "p", anchor: {x: 0, y: 0}, when: ["by:home", "dark"]}]});"#
        let json = try run(item + " return {w: finish().layers[0].items[0].when};")
        #expect(try parsed(json) == parsed(#"{"w": {"all": ["by:home", "dark"]}}"#))
        let nowhere = thrown(item.replacingOccurrences(of: "by:home", with: "by:nowhere") + " return finish();")
        #expect(nowhere?.contains("nowhere") == true, "\(nowhere ?? "no error")")
    }

    @Test func litIsAnAtom() throws {
        func layer(_ when: String) -> String {
            """
            const p = t.plate("p", "land", 4, 4);
            p.box(0, 0, 4, 4, 1);
            t.layer({name: "glazing", kind: "plates", cadence: 0, items: [{id: "bars", plate: "p", anchor: {x: 0, y: 0}, when: \(when)}]});
            return finish();
            """
        }
        let doc = try SceneDocReader.read(Data(try run(layer(#"["lit", "not-day"]"#)).utf8)).get()
        let bars = doc.layers.first { $0.name == "glazing" }?.items.first
        #expect(bars?.when == StateCondition(all: ["lit", "not-day"]))
        let said = thrown(layer(#"["lights"]"#))
        #expect(said?.contains(#""lights" is not an atom"#) == true && said?.contains("lit") == true, "\(said ?? "no error")")
    }

    /// "tenths:<n>", the context showing n tenths, is an atom as the reader has it: n a whole number 0...10.
    @Test func tenthsIsAnAtom() throws {
        func layer(_ when: String) -> String {
            """
            const p = t.plate("p", "land", 4, 4);
            p.box(0, 0, 4, 4, 1);
            t.layer({name: "swing", kind: "plates", cadence: 0, items: [{id: "s3", plate: "p", anchor: {x: 0, y: 0}, when: \(when)}]});
            return finish();
            """
        }
        let doc = try SceneDocReader.read(Data(try run(layer(#"["tenths:3", "not-tenths:10"]"#)).utf8)).get()
        #expect(doc.layers.first { $0.name == "swing" }?.items.first?.when == StateCondition(all: ["tenths:3", "not-tenths:10"]))
        for wrong in ["tenths:11", "tenths:2.5", "tenths:", "tenths:1e1"] {
            let said = thrown(layer("[\"\(wrong)\"]"))
            #expect(said?.contains("is not an atom") == true && said?.contains("tenths:<0...10>") == true, "\(wrong): \(said ?? "no error")")
        }
    }

    /// A script can say it starts on a tenth: it needs no schedule and no key, and the library refuses what the
    /// reader refuses, in the reader's words.
    @Test func aScriptStartsOnATenthInTheLibrary() throws {
        let chop = #"t.script("chop", [{seconds: 2}], {starts: "tenth"});"#
        let json = try run(chop + " return finish();")
        let doc = try SceneDocReader.read(Data(json.utf8)).get()
        #expect(doc.scripts["chop"]?.starts == "tenth")
        #expect(doc.tenthScript == "chop")
        let plain = try run(#"t.script("catch", [{seconds: 2}]); return finish().scripts.catch;"#)
        #expect(!plain.contains("starts"))
        let mistakes: [(String, String)] = [
            (#"t.script("chop", [{seconds: 2}], {starts: "commit"}); return finish();"#, #"a script starts on "tenth", not "commit""#),
            (#"t.script("catch", [{seconds: 2}], {starts: "tenth"}); return finish();"#, "catch runs from the signals and takes no starts"),
            (#"t.script("grill", [{seconds: 2}], {starts: "tenth"}); return finish();"#, "grill runs from the signals and takes no starts"),
            (
                #"t.schedule("gust", {salt: 1, slotSeconds: 600, chance: 1, seconds: 30, when: {}}); t.script("chop", [{seconds: 2}], {starts: "tenth", schedules: ["gust"]}); return finish();"#,
                "a script that starts on a tenth names no schedule"
            ),
            (
                chop + #" t.track("day", 10, [{t: 0, place: "home", script: "chop"}]); t.routine([{name: "day", when: ["always"], track: "day"}]); return finish();"#,
                "chop starts on a tenth; a key starts a script that names none"
            ),
            (chop + #" t.script("catch", [{seconds: 1}]); return finish();"#, "one script starts on a tenth; catch and chop both do"),
            (chop + #" t.script("hew", [{seconds: 1}], {starts: "tenth"}); return finish();"#, "one script starts on a tenth; chop and hew both do"),
        ]
        for (body, words) in mistakes {
            let said = thrown(body)
            #expect(said?.contains(words) == true, "\(words): \(said ?? "no error")")
        }
    }

    /// `t.send` names the theme's script for the sending once, and the script marks the step the gesture is made over
    /// with `send: true`: both pass through as the reader reads them, the script needs no schedule and no key, a theme
    /// that never calls it bakes without the key, and a mark on a script it does not name is refused.
    @Test func sendNamesAScriptOnceAndMarksOneStep() throws {
        let putBy = #"t.script("putBy", [{seconds: 0.4, place: "home", pose: "fish"}, "#
            + #"{seconds: \#(MomentPlayer.length(.send)), place: "home", pose: "stand", send: true}]);"#
        let json = try run(putBy + #" t.send("putBy"); return finish();"#)
        let doc = try SceneDocReader.read(Data(json.utf8)).get()
        #expect(doc.send == "putBy")
        #expect(doc.scripts["putBy"]?.steps.map(\.send) == [false, true])
        let twice = thrown(putBy + #" t.send("putBy"); t.send("putBy"); return finish();"#)
        #expect(twice?.contains("t.send") == true && twice?.contains("once") == true, "\(twice ?? "no error")")
        let without = try run(#"t.script("catch", [{seconds: 2, pose: "fish"}]); return finish();"#)
        #expect(!without.contains("\"send\""), "\(without)")
        let unnamed = thrown(#"t.script("catch", [{seconds: 2, pose: "stand", send: true}]); return finish();"#)
        #expect(unnamed?.contains("send") == true, "\(unnamed ?? "no error")")
        let missing = thrown(#"t.send("putBy"); return finish();"#)
        #expect(missing?.contains("putBy") == true, "\(missing ?? "no error")")
    }

    /// The catch and the grill run from the signals, so neither can wait: cozy.js refuses `waits` on them, and so
    /// does the reader, in the same words.
    @Test func catchAndGrillCannotWait() throws {
        for name in ["catch", "grill"] {
            let said = thrown(#"t.script("\#(name)", [{seconds: 2}], {waits: true}); return finish();"#)
            #expect(said?.contains("\(name) runs from the signals") == true, "\(name): \(said ?? "no error")")
            let json = try run(#"t.script("\#(name)", [{seconds: 2}]); return finish();"#)
            var doc = try SceneDocReader.read(Data(json.utf8)).get()
            doc.scripts[name]?.waits = true
            let read = SceneDocReader.read(try JSONEncoder().encode(doc))
            let errors: [SceneDocError]
            switch read {
            case .success: errors = []
            case .failure(let failure): errors = failure.errors
            }
            #expect(
                errors.contains { $0.path == "scripts.\(name).waits" && $0.message.contains("\(name) runs from the signals") },
                "\(name): \(errors)")
        }
    }

    /// A path may be declared before the scripts it names, so the bake holds a script edge to its scripts at t.doc(),
    /// and names the path whose script is missing; one whose scripts are there bakes as the reader reads it.
    @Test func theBakeNamesThePathWhoseScriptIsMissing() throws {
        let passage = #"t.place("foot", {x: 40, y: 0}); t.place("nest", {x: 40, y: 0}); t.path("home", "foot", "walk"); "#
            + #"t.script("out", [{seconds: 1, pose: "sit"}]); "#
        let said = thrown(passage + #"t.path("foot", "nest", "script", {into: "nope", out: "out"}); return finish();"#)
        #expect(said?.contains(#"t.path("foot", "nest")"#) == true && said?.contains("nope") == true, "\(said ?? "no error")")
        let json = try run(
            passage + #"t.path("foot", "nest", "script", {into: "in", out: "out"}); t.script("in", [{seconds: 1, pose: "lie"}]); return finish();"#)
        let doc = try SceneDocReader.read(Data(json.utf8)).get()
        #expect(doc.paths.last?.scripts == PathScripts(into: "in", out: "out"))
    }

    /// An item plays out a script that shows or hides it: on one a script shows it passes through, and on one no script
    /// shows or hides cozy.js refuses it, and so does the reader, in the same words.
    @Test func playsOutIsForWhatAScriptShows() throws {
        let item = #"t.flipbook("b", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 1}); t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", hidden: true, at: "home", playsOut: true}]});"#
        let json = try run(item + #" t.script("catch", [{seconds: 2, show: ["s"]}]); return finish();"#)
        var doc = try SceneDocReader.read(Data(json.utf8)).get()
        #expect(doc.layers[0].items[0].playsOut, "a scripted item that plays out passes through")
        let said = thrown(item + #" t.script("catch", [{seconds: 2}]); return finish();"#)
        #expect(said?.contains(#"no script shows or hides "s""#) == true, "\(said ?? "no error")")
        doc.scripts["catch"]?.steps[0].show = []
        let errors: [SceneDocError]
        switch SceneDocReader.read(try JSONEncoder().encode(doc)) {
        case .success: errors = []
        case .failure(let failure): errors = failure.errors
        }
        #expect(
            errors.contains { $0.path == "layers[0].items[0].playsOut" && $0.message.contains(#"no script shows or hides "s""#) },
            "\(errors)")
    }

    /// A theme whose item `s`, a held flipbook at `home`, is marked to run its course and shown by `catch`'s step.
    static let coursed = #"t.plate("p", "land", 4, 4).box(0, 0, 4, 4, 1); t.flipbook("b", "land", 4, 4, 2, (k, f) => f.fill(1), {fps: 1, hold: true}); t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", hidden: true, at: "home", runsItsCourse: true}]});"#

    /// The errors the reader gives a doc, none when it reads.
    static func readErrors(_ doc: SceneDoc) -> [SceneDocError] {
        guard let data = try? JSONEncoder().encode(doc) else { return [] }
        switch SceneDocReader.read(data) {
        case .success: return []
        case .failure(let failure): return failure.errors
        }
    }

    /// The doc of `coursed` with `catch` showing `s`, as cozy.js bakes it.
    static func coursedDoc() throws -> SceneDoc {
        let json = try run(coursed + #" t.script("catch", [{seconds: 2, show: ["s"]}]); return finish();"#)
        return try SceneDocReader.read(Data(json.utf8)).get()
    }

    /// Whether the reader refuses `doc`'s first item's mark with words that contain `words`.
    static func refusesTheMark(_ doc: SceneDoc, saying words: String) -> Bool {
        readErrors(doc).contains { $0.path == "layers[0].items[0].runsItsCourse" && $0.message.contains(words) }
    }

    /// A thing that runs its course starts at the step that shows it: shown by a script it passes through, and is
    /// written to the scene only when marked; with no script that shows it (one that only hides it is not enough)
    /// cozy.js refuses it, and so does the reader.
    @Test func aThingThatRunsItsCourseIsOneAScriptShows() throws {
        var doc = try Self.coursedDoc()
        #expect(doc.layers[0].items[0].runsItsCourse, "a thing a script shows that runs its course passes through")
        #expect(String(decoding: try JSONEncoder().encode(doc.layers[0].items[0]), as: UTF8.self).contains("runsItsCourse"))
        var plain = doc.layers[0].items[0]
        plain.runsItsCourse = false
        #expect(!String(decoding: try JSONEncoder().encode(plain), as: UTF8.self).contains("runsItsCourse"),
            "an unmarked item is written as before")
        let said = thrown(Self.coursed + #" t.script("catch", [{seconds: 2, hide: ["s"]}]); return finish();"#)
        #expect(said?.contains(#"no script shows "s""#) == true, "\(said ?? "no error")")
        doc.scripts["catch"]?.steps[0].show = []
        doc.scripts["catch"]?.steps[0].hide = ["s"]
        #expect(Self.refusesTheMark(doc, saying: #"no script shows "s""#), "\(Self.readErrors(doc))")
    }

    /// A thing that runs its course is hidden until the step that starts it.
    @Test func aThingThatRunsItsCourseIsHiddenUntilShown() throws {
        var doc = try Self.coursedDoc()
        doc.layers[0].items[0].hidden = false
        #expect(Self.refusesTheMark(doc, saying: "hidden"), "\(Self.readErrors(doc))")
    }

    /// A thing that runs its course takes its clock and its place from the step that shows it: one whose count,
    /// schedule, following, standing by him, door or variants would give them otherwise is refused.
    @Test func aThingThatRunsItsCourseTakesItsClockAndPlaceFromTheStep() throws {
        let base = try Self.coursedDoc()
        let cases: [(String, (inout LayerItem) -> Void)] = [
            ("count", { $0.count = CountBinding(signal: "contextTenths", from: "home", to: "home") }),
            ("schedule", { $0.schedule = "visit" }),
            ("followsMan", { $0.followsMan = true }),
            ("byMan", { $0.byMan = true }),
            ("door", { $0.door = "home" }),
            ("variants", { $0.sprite = nil; $0.variants = VariantMix(sprites: ["b"], stops: [MixStop(wind: 0, weights: [1])], slotSeconds: 4, salt: 1) }),
        ]
        for (field, change) in cases {
            var doc = base
            change(&doc.layers[0].items[0])
            #expect(Self.refusesTheMark(doc, saying: field), "\(field): \(Self.readErrors(doc))")
        }
    }

    /// A thing that runs its course does not also play out a script's clock: the two would show it differently.
    @Test func aThingThatRunsItsCourseDoesNotAlsoPlayOut() throws {
        var doc = try Self.coursedDoc()
        doc.layers[0].items[0].playsOut = true
        #expect(Self.refusesTheMark(doc, saying: "playsOut"), "\(Self.readErrors(doc))")
    }

    /// A thing that runs its course has an end, or it would never go: a plate without a track, a flipbook that loops
    /// without one, and a track over at its start are refused.
    @Test func aThingThatRunsItsCourseHasAnEnd() throws {
        let base = try Self.coursedDoc()
        var plate = base
        plate.layers[0].kind = .plates
        plate.layers[0].items[0].sprite = nil
        plate.layers[0].items[0].plate = "p"
        var looping = base
        looping.sprites["b"]?.hold = false
        var instant = base
        instant.tracks["r"] = Track(loop: 10, keys: [TrackKey(t: 0, place: "home")])
        instant.layers[0].items[0].track = "r"
        for (name, doc) in [("plate", plate), ("looping", looping), ("instant", instant)] {
            #expect(Self.refusesTheMark(doc, saying: "end"), "\(name): \(Self.readErrors(doc))")
        }
    }

    /// A thing he carries (`t.carried`) is a plate no layer draws, held in his arms or led, gripped at a pixel of it,
    /// and a step carries it by name: one that can be passes through to the reader, and each that cannot is refused
    /// by cozy.js and by the reader alike: an unknown name in `carry`, an unknown plate, a plate a layer's item also
    /// draws, no `held`, a thing in his arms 13 pt wide, a led thing 17 pt wide, a 17th carried thing, and a carry on
    /// a ride.
    @Test func aCarriedThingIsRefusedWhereItCannotBe() throws {
        let plates = #"for (const [n, w] of [["box", 10], ["lying", 10], ["wide", 13], ["bike", 16], ["long", 17]]) t.plate(n, "land", w, 9).box(0, 0, w, 9, 1);"#
        func theme(_ carried: String, carry: String = #"["box"]"#, layer: String = "", step: String = #"place: "home""#) -> String {
            plates + " " + carried + " " + layer + #" t.script("catch", [{seconds: 2, "# + step + ", carry: " + carry + "}]); return finish();"
        }
        let box = #"t.carried("box", {plate: "box", held: "arms", grip: {x: 9, y: 8}, when: ["laid:3"]});"#
        let doc = try SceneDocReader.read(Data(try run(theme(box)).utf8)).get()
        #expect(doc.carried["box"] == CarriedThing(plate: "box", held: .arms, grip: [9, 8], when: StateCondition(all: ["laid:3"])))
        #expect(doc.scripts["catch"]?.steps[0].carry == .things(["box"]))
        let reread = try SceneDocReader.read(try JSONEncoder().encode(doc)).get()
        #expect(reread == doc, "a carried thing does not read back as it was written")
        let lying = try SceneDocReader.read(Data(try run(theme(#"t.carried("box", {plate: "box", held: "arms", grip: {x: 0, y: 0}, down: "lying"});"#)).utf8)).get()
        #expect(lying.carried["box"]?.down == "lying", "the plate it stands down as is not baked")

        /// The reader's errors on the doc above changed by `change`.
        func read(_ change: (inout SceneDoc) -> Void) throws -> [SceneDocError] {
            var changed = doc
            change(&changed)
            switch SceneDocReader.read(try JSONEncoder().encode(changed)) {
            case .success: return []
            case .failure(let failure): return failure.errors
            }
        }
        let cases: [(what: String, js: String, said: String, reader: (inout SceneDoc) -> Void, path: String)] = [
            ("an unknown name", theme(box, carry: #"["crate"]"#), #"names no carried thing "crate""#,
             { $0.scripts["catch"]?.steps[0].carry = .things(["crate"]) }, "scripts.catch.steps[0].carry[0]"),
            ("an unknown plate", theme(#"t.carried("box", {plate: "crate", held: "arms", grip: {x: 0, y: 0}});"#),
             #"names no plate "crate""#, { $0.carried["box"]?.plate = "crate" }, "carried.box.plate"),
            ("a plate a layer draws",
             theme(box, layer: #"t.layer({name: "deck", kind: "plates", cadence: 0, items: [{id: "b", plate: "box", anchor: {x: 0, y: 0}}]});"#),
             "drawn only in his hands",
             { $0.layers.append(LayerDoc(name: "deck", kind: .plates, cadence: 0, items: [LayerItem(id: "b", plate: "box", anchor: Anchor(x: 0, y: 0))])) },
             "carried.box.plate"),
            ("no held", theme(#"t.carried("box", {plate: "box", grip: {x: 0, y: 0}});"#), "held is",
             { _ in }, ""),
            ("13 pt in his arms", theme(#"t.carried("box", {plate: "wide", held: "arms", grip: {x: 0, y: 0}});"#),
             "at most 12 × 12 pt", { $0.carried["box"]?.plate = "wide" }, "carried.box.plate"),
            ("17 pt led", theme(#"t.carried("box", {plate: "long", held: "led", grip: {x: 0, y: 0}});"#),
             "at most 16 × 14 pt", { $0.carried["box"] = CarriedThing(plate: "long", held: .led, grip: [0, 0]) }, "carried.box.plate"),
            ("a down that is no plate", theme(#"t.carried("box", {plate: "box", held: "arms", grip: {x: 0, y: 0}, down: "crate"});"#),
             #"carried thing "box" names no plate "crate""#, { $0.carried["box"]?.down = "crate" }, "carried.box.down"),
            ("a down 13 pt in his arms", theme(#"t.carried("box", {plate: "box", held: "arms", grip: {x: 0, y: 0}, down: "wide"});"#),
             "at most 12 × 12 pt", { $0.carried["box"]?.down = "wide" }, "carried.box.down"),
            ("a 17th", theme(#"for (let k = 0; k < 17; k++) t.carried(k === 0 ? "box" : "box" + k, {plate: "box", held: "arms", grip: {x: 0, y: 0}});"#),
             "at most 16 carried things",
             { d in for k in 1...16 { d.carried["box\(k)"] = d.carried["box"] } }, "carried"),
            ("a ride", theme(box, step: #"ride: "ride""#).replacingOccurrences(
                of: "t.script", with: #"t.place("a", {x: 0, y: 0}); t.track("ride", 60, [{t: 0, place: "a"}, {t: 5, place: "home"}]); t.script"#),
             "a ride has him on its track",
             { d in
                 d.places["a"] = Anchor(x: 0, y: 0)
                 d.tracks["ride"] = Track(loop: 60, keys: [TrackKey(t: 0, place: "a"), TrackKey(t: 5, place: "home")])
                 d.scripts["catch"]?.steps[0].place = nil
                 d.scripts["catch"]?.steps[0].rides = ["ride"]
             }, "scripts.catch.steps[0].carry"),
        ]
        for c in cases {
            let said = thrown(c.js)
            #expect(said?.contains(c.said) == true, "\(c.what): cozy.js said \(said ?? "nothing")")
            guard !c.path.isEmpty else { continue }
            let errors = try read(c.reader)
            #expect(errors.contains { $0.path == c.path }, "\(c.what): the reader said \(errors)")
        }
        // A thing with no `held` in the file is refused by the reader too.
        let sorted = JSONEncoder()
        sorted.outputFormatting = [.sortedKeys]
        let text = String(decoding: try sorted.encode(doc), as: UTF8.self)
            .replacingOccurrences(of: #""held":"arms","#, with: "")
        #expect(!text.contains(#""held""#), "the thing still has its held")
        #expect(throws: (any Error).self) { try SceneDocReader.read(Data(text.utf8)).get() }
    }

    /// A step goes to "carried", the set-down place of the thing its script carries, only after a step that carries
    /// one, and only when each thing that step may carry has a set-down place that exists; and no place of the
    /// theme's is called "carried". cozy.js and the reader refuse each in the same words.
    @Test func aStepGoesWhereItsCarriedThingIsSetDownOnlyWhenThereIsOne() throws {
        let plate = #"t.plate("box", "land", 8, 8).box(0, 0, 8, 8, 1); t.place("pile", {x: 20, y: 0}); t.path("home", "pile", "walk");"#
        func theme(_ setDown: String = #", setDown: "pile""#, steps: String) -> String {
            plate + #" t.carried("box", {plate: "box", held: "arms", grip: {x: 7, y: 4}"# + setDown + "}); "
                + #"t.script("catch", ["# + steps + "]); return finish();"
        }
        let carrying = #"{seconds: 2, place: "home", carry: ["box"]}, {seconds: 1, place: "carried", pose: "light"}"#
        let doc = try SceneDocReader.read(Data(try run(theme(steps: carrying)).utf8)).get()
        #expect(doc.carried["box"]?.setDown == "pile")
        #expect(doc.scripts["catch"]?.steps[1].place == ScriptStep.carriedPlace)
        #expect(try SceneDocReader.read(try JSONEncoder().encode(doc)).get() == doc, "it does not read back as it was written")
        // Only the first carrying step's things need a set-down place: it chooses the run's thing, and a later step
        // may carry on with another that has none.
        let later = plate + #" t.carried("box", {plate: "box", held: "arms", grip: {x: 7, y: 4}, setDown: "pile"}); "#
            + #"t.carried("bag", {plate: "box", held: "arms", grip: {x: 7, y: 4}}); t.script("catch", [{seconds: 2, place: "home", carry: ["box"]}, "#
            + #"{seconds: 1, carry: ["bag"]}, {seconds: 1, place: "carried", pose: "light"}]); return finish();"#
        #expect(thrown(later) == nil, "\(thrown(later) ?? "")")

        func read(_ change: (inout SceneDoc) -> Void) throws -> [SceneDocError] {
            var changed = doc
            change(&changed)
            switch SceneDocReader.read(try JSONEncoder().encode(changed)) {
            case .success: return []
            case .failure(let failure): return failure.errors
            }
        }
        let cases: [(what: String, js: String, said: String, reader: (inout SceneDoc) -> Void, path: String)] = [
            ("no step before carries",
             theme(steps: #"{seconds: 1, place: "carried"}, {seconds: 2, place: "home", carry: ["box"]}"#),
             "only after a step that carries",
             { $0.scripts["catch"]?.steps.swapAt(0, 1) }, "scripts.catch.steps[0].place"),
            ("a thing with no set-down place", theme("", steps: carrying), #""box" has no setDown"#,
             { $0.carried["box"]?.setDown = nil }, "scripts.catch.steps[1].place"),
            ("a set-down place that does not exist", theme(#", setDown: "shelf""#, steps: carrying), #"no place "shelf""#,
             { $0.carried["box"]?.setDown = "shelf" }, "carried.box.setDown"),
            ("a place called carried",
             #"t.place("carried", {x: 20, y: 0}); return finish();"#, "not a place's name",
             { $0.places["carried"] = Anchor(x: 20, y: 0) }, "places.carried"),
        ]
        for c in cases {
            let said = thrown(c.js)
            #expect(said?.contains(c.said) == true, "\(c.what): cozy.js said \(said ?? "nothing")")
            let errors = try read(c.reader)
            #expect(errors.contains { $0.path == c.path && $0.message.contains(c.said) }, "\(c.what): the reader said \(errors)")
        }
    }

    /// A fire layer's params (its place, atoms and size, and its own smoke) and a smoke layer's pass through as
    /// the reader reads them; a smoke too thick, an unknown key or a place that does not exist is refused.
    @Test func fireAndSmokeParamsPassThrough() throws {
        func layers(_ smoke: String, at: String = "grill") -> String {
            """
            t.place("\(at)", {x: 200, y: 4});
            t.place("griller", {x: 180, y: 0});
            t.layer({name: "fire", kind: "fire", cadence: 1, params: {at: "grill", when: ["compacting", "at:griller"], size: 32, smoke: \(smoke)}});
            t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "grill", size: 20, strength: 0.45}});
            return finish();
            """
        }
        let doc = try SceneDocReader.read(Data(try run(layers(#"{at: "grill", when: ["compacting"], strength: 0.9}"#)).utf8)).get()
        #expect(
            doc.layers.first { $0.name == "fire" }?.params
                == .fire(FireParams(
                    at: "grill", when: StateCondition(all: ["compacting", "at:griller"]), size: 32,
                    smoke: SmokeParams(at: "grill", when: StateCondition(all: ["compacting"]), strength: 0.9))))
        #expect(doc.layers.first { $0.name == "smoke" }?.params == .smoke(SmokeParams(at: "grill", size: 20, strength: 0.45)))
        let thick = thrown(layers(#"{at: "grill", strength: 1.5}"#))
        #expect(thick?.contains("strength is 0...1") == true, "\(thick ?? "no error")")
        let colour = thrown(layers(##"{at: "grill", colour: "#ffffff"}"##))
        #expect(colour?.contains("unknown key \"colour\"") == true, "\(colour ?? "no error")")
        let nowhere = thrown(layers(#"{at: "pier"}"#))
        #expect(nowhere?.contains("names no place \"pier\"") == true, "\(nowhere ?? "no error")")
    }

    /// A lights layer, as the spec writes it, bakes to what the reader takes: each key, the breath and the atoms.
    @Test func aLightsLayerBakesAsTheReaderTakesIt() throws {
        let doc = try SceneDocReader.read(Data(try run(##"""
            t.place("capsByTheDoor", {x: 200, y: 4});
            t.place("doorPane", {x: 180, y: 8});
            t.layer({name: "lights", kind: "lights", cadence: 2, params: {fade: 4, lights: [
              {at: "capsByTheDoor", color: "#6bf2d1", radius: 22, strength: 0.36, breath: {seconds: 18, depth: 0.5, late: 0.35}, when: ["dark"]},
              {at: "doorPane", color: "#ff9938", radius: 20, strength: 0.34, breath: {seconds: 13.5, depth: 0.4}, when: ["dark", "not-asleep"]},
              {at: "doorPane", color: "#ffffff", radius: 4, strength: 0},
            ]}});
            return finish();
            """##).utf8)).get()
        #expect(
            doc.layers.first { $0.name == "lights" }?.params
                == .lights(LightsParams(
                    lights: [
                        LightSpot(
                            at: "capsByTheDoor", color: "#6bf2d1", radius: 22, strength: 0.36,
                            breath: Breath(seconds: 18, depth: 0.5, late: 0.35), when: StateCondition(all: ["dark"])),
                        LightSpot(
                            at: "doorPane", color: "#ff9938", radius: 20, strength: 0.34,
                            breath: Breath(seconds: 13.5, depth: 0.4), when: StateCondition(all: ["dark", "not-asleep"])),
                        LightSpot(at: "doorPane", color: "#ffffff", radius: 4, strength: 0),
                    ], fade: 4)))
    }

    /// What the reader refuses a lights layer, cozy.js refuses at t.layer, naming the layer and the key.
    @Test func aLightsLayerRefusesWhatTheReaderRefuses() throws {
        let light = ##"{at: "home", color: "#ffffff", radius: 20, strength: 0.3}"##
        func refused(_ params: String) -> String {
            thrown(#"t.layer({name: "lights", kind: "lights", cadence: 2, params: \#(params)}); return finish();"#) ?? "no error"
        }
        let none = refused("{lights: []}")
        #expect(none.contains("t.layer") && none.contains("lights") && none.contains("1...16"), "\(none)")
        let many = refused("{lights: [" + Array(repeating: light, count: 17).joined(separator: ",") + "]}")
        #expect(many.contains("t.layer") && many.contains("lights") && many.contains("16"), "\(many)")
        let sixteen = thrown(
            #"t.layer({name: "lights", kind: "lights", cadence: 2, params: {lights: ["#
                + Array(repeating: light, count: 16).joined(separator: ",") + "]}}); return finish();")
        #expect(sixteen == nil, "\(sixteen ?? "")")
        let strength = refused(##"{lights: [{at: "home", color: "#ffffff", radius: 20, strength: 0.7}]}"##)
        #expect(strength.contains("t.layer") && strength.contains("strength"), "\(strength)")
        let radius3 = refused(##"{lights: [{at: "home", color: "#ffffff", radius: 3, strength: 0.3}]}"##)
        #expect(radius3.contains("t.layer") && radius3.contains("radius"), "\(radius3)")
        let fade = refused("{fade: 31, lights: [\(light)]}")
        #expect(fade.contains("t.layer") && fade.contains("fade"), "\(fade)")
        let seconds = refused(##"{lights: [{at: "home", color: "#ffffff", radius: 20, strength: 0.3, breath: {seconds: 3, depth: 0.5}}]}"##)
        #expect(seconds.contains("t.layer") && seconds.contains("seconds"), "\(seconds)")
        let depth = refused(##"{lights: [{at: "home", color: "#ffffff", radius: 20, strength: 0.3, breath: {seconds: 8, depth: 1.5}}]}"##)
        #expect(depth.contains("t.layer") && depth.contains("depth"), "\(depth)")
        let late = refused(##"{lights: [{at: "home", color: "#ffffff", radius: 20, strength: 0.3, breath: {seconds: 8, depth: 0.5, late: 2}}]}"##)
        #expect(late.contains("t.layer") && late.contains("late"), "\(late)")
        let colour = refused(##"{lights: [{at: "home", color: "#12", radius: 20, strength: 0.3}]}"##)
        #expect(colour.contains("t.layer") && colour.contains("#rrggbb"), "\(colour)")
        let unknown = refused(##"{lights: [{at: "home", color: "#ffffff", radius: 20, strength: 0.3, glow: 1}]}"##)
        #expect(unknown.contains("t.layer") && unknown.contains("unknown key \"glow\""), "\(unknown)")
        let still = thrown(#"t.layer({name: "lights", kind: "lights", cadence: 0, params: {lights: [\#(light)]}}); return finish();"#) ?? "no error"
        #expect(still.contains("t.layer") && still.contains("a lights layer is asked on a cadence of 1...1440 ticks, not 0"), "\(still)")
        let bare = thrown(#"t.layer({name: "lights", kind: "lights", cadence: 2}); return finish();"#) ?? "no error"
        #expect(bare.contains("t.layer") && bare.contains("a lights layer needs its lights, 1...16"), "\(bare)")
        let unknownBreath = refused(##"{lights: [{at: "home", color: "#ffffff", radius: 20, strength: 0.3, breath: {seconds: 8, depth: 0.5, lag: 1}}]}"##)
        #expect(unknownBreath.contains("unknown key \"lag\""), "\(unknownBreath)")
        let unknownLayer = refused("{lights: [\(light)], glow: 1}")
        #expect(unknownLayer.contains("unknown key \"glow\""), "\(unknownLayer)")
        let missing = refused(##"{lights: [{at: "home", color: "#ffffff", radius: 20}]}"##)
        #expect(missing.contains("t.layer") && missing.contains("strength"), "\(missing)")
    }

    /// A light's `at` must be a place of the theme; the error names the layer.
    @Test func aLightsPlaceMustBeAPlace() {
        let said = thrown(
            ##"t.layer({name: "lights", kind: "lights", cadence: 2, params: {lights: [{at: "nowhere", color: "#ffffff", radius: 20, strength: 0.3}]}}); return finish();"##)
        #expect(said?.contains("names no place \"nowhere\"") == true && said?.contains("layer \"lights\"") == true, "\(said ?? "no error")")
    }

    /// A light's `when` that names a place by `at:` or `by:` is held to the places too.
    @Test func aLightsAtomThatNamesAPlaceIsChecked() {
        for atom in ["at:nowhere", "not-by:nowhere"] {
            let said = thrown(
                ##"t.layer({name: "lights", kind: "lights", cadence: 2, params: {lights: [{at: "home", color: "#ffffff", radius: 20, strength: 0.3, when: ["\##(atom)"]}]}}); return finish();"##)
            #expect(said?.contains("names no place \"nowhere\"") == true && said?.contains("layer \"lights\"") == true, "\(atom): \(said ?? "no error")")
        }
    }

    /// The sea's lights are still a list of place names, beside the lights layer's own.
    @Test func aSeaLayersLightsAreStillPlaceNames() throws {
        let doc = try SceneDocReader.read(Data(try run(#"t.place("lamp", {x: 100, y: 0}); t.layer({name: "sea", kind: "sea", cadence: 1, params: {lights: ["lamp"]}}); return finish();"#).utf8)).get()
        #expect(doc.layers.first { $0.name == "sea" }?.params == .sea(SeaParams(lights: ["lamp"])))
        let nowhere = thrown(#"t.layer({name: "sea", kind: "sea", cadence: 1, params: {lights: ["lamp"]}}); return finish();"#)
        #expect(nowhere?.contains("names no place \"lamp\"") == true, "\(nowhere ?? "no error")")
    }

    /// A schedule of the man's own activity carries `activity: true`; left out, the doc says nothing of it.
    @Test func activityPassesThrough() throws {
        let json = try run(
            #"t.schedule("surf", {salt: 3, slotSeconds: 900, chance: 1, seconds: 40, activity: true}); t.schedule("ufo", {salt: 4, slotSeconds: 900, chance: 1, seconds: 4}); return {s: finish().schedules};"#)
        let expected = """
            {"s": [{"kind": "surf", "salt": 3, "slotSeconds": 900, "chance": 1, "seconds": 40, "when": {}, "activity": true},
                   {"kind": "ufo", "salt": 4, "slotSeconds": 900, "chance": 1, "seconds": 4, "when": {}}]}
            """
        #expect(try parsed(json) == parsed(expected))
        let bad = thrown(#"t.schedule("surf", {salt: 3, slotSeconds: 900, chance: 1, seconds: 40, activity: 1}); return {};"#)
        #expect(bad?.contains("activity") == true, "\(bad ?? "no error")")
    }

    /// A quiet schedule carries `quiet: true`; the flag is a flag, as `activity` is.
    @Test func aScheduleTakesQuiet() throws {
        let json = try run(
            #"t.schedule("flies", {salt: 3, slotSeconds: 600, chance: 1, seconds: 60, quiet: true}); return {s: finish().schedules};"#)
        let expected = """
            {"s": [{"kind": "flies", "salt": 3, "slotSeconds": 600, "chance": 1, "seconds": 60, "when": {}, "quiet": true}]}
            """
        #expect(try parsed(json) == parsed(expected))
        let bad = thrown(#"t.schedule("flies", {salt: 3, slotSeconds: 600, chance: 1, seconds: 60, quiet: 1}); return {};"#)
        #expect(bad?.contains("quiet") == true, "\(bad ?? "no error")")
    }

    /// cozy.js knows no `hang` (the klump hangs from a tab instead of him): a theme that names it is refused as for
    /// any unknown pose, wherever it names one, and it is not offered among his poses.
    @Test func hangIsNoPose() throws {
        let said = #""hang" is not one of the man's poses"#
        let bodies = [
            #"t.place("x", {x: 0, y: 0}); t.routine([{name: "day", when: ["day"], place: "x", pose: "hang"}]); return finish();"#,
            #"t.place("x", {x: 0, y: 0}); t.track("day", 10, [{t: 0, place: "x", pose: "hang"}]); return finish();"#,
            #"t.script("catch", [{seconds: 1, pose: "hang"}]); return finish();"#,
            #"t.rim([[0, 1]]); t.place("home", {x: 0, y: 0}); t.alarm({place: "home", pose: "hang", beamLayer: "beam"}); return t.doc();"#,
        ]
        for body in bodies {
            let message = thrown(body)
            #expect(message?.contains(said) == true, "\(body): \(message ?? "no error")")
        }
        let unknown = thrown(#"t.script("catch", [{seconds: 1, pose: "dance"}]); return finish();"#)
        #expect(unknown?.contains("is not one of the man's poses") == true && unknown?.contains("sleep") == true)
        #expect(unknown?.contains("hang") == false, "\(unknown ?? "no error")")
    }

    /// The bake gives a theme the man's walking pace, the engine's own, for timing things by his walks.
    @Test func walkSpeedIsTheEngines() throws {
        #expect(try parsed(run("return {w: COZY_WALK_SPEED};")) == parsed("{\"w\": \(Walker.walkSpeed)}"))
    }

    /// An item's `followsMan` passes through; it is refused without an anchor, and its layer is drawn every tick.
    @Test func followsManPassesThrough() throws {
        let book = #"t.flipbook("b", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 1}); "#
        let json = try run(
            book + #"t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", hidden: true, followsMan: true, anchor: {x: 0, y: -2}}]}); return {i: finish().layers[0].items[0]};"#)
        #expect(try parsed(json) == parsed(#"{"i": {"id": "s", "sprite": "b", "hidden": true, "followsMan": true, "anchor": {"x": 0, "y": -2, "fromRight": false}}}"#))
        let loose = thrown(book + #"t.place("p", {x: 0, y: 0}); t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", followsMan: true, at: "p"}]}); return {};"#)
        #expect(loose?.contains("followsMan") == true, "\(loose ?? "no error")")
        let slow = thrown(book + #"t.layer({name: "p", kind: "sprites", cadence: 2, items: [{id: "s", sprite: "b", followsMan: true, anchor: {x: 0, y: 0}}]}); return {};"#)
        #expect(slow?.contains("every tick") == true, "\(slow ?? "no error")")
        let door = thrown(book + #"t.place("p", {x: 0, y: 0}); t.place("q", {x: 9, y: 0}); t.path("p", "q", "door", 4); t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", followsMan: true, door: "p", anchor: {x: 0, y: 0}}]}); return {};"#)
        #expect(door?.contains("followsMan") == true && door?.contains("door") == true, "\(door ?? "no error")")
    }

    /// A sprites item's `fade` passes through the bake and is held in the doc.
    @Test func anItemsFadePassesThroughTheBake() throws {
        let json = try run(
            #"t.flipbook("b", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 1}); t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", anchor: {x: 0, y: 0}, fade: {solid: 110, gone: 0.1}}]}); return {i: finish().layers[0].items[0]};"#)
        #expect(try parsed(json) == parsed(#"{"i": {"id": "s", "sprite": "b", "anchor": {"x": 0, "y": 0, "fromRight": false}, "fade": {"solid": 110, "gone": 0.1}}}"#))
    }

    /// A plate does not fade, and a fade out of range or missing a number is refused at the call.
    @Test func cozyRefusesAFadeOnAPlate() throws {
        let plate = thrown(
            #"t.plate("h", "land", 4, 4).box(0, 0, 4, 4, 1); t.layer({name: "p", kind: "plates", cadence: 0, items: [{id: "s", plate: "h", anchor: {x: 0, y: 0}, fade: {solid: 110, gone: 0.1}}]}); return {};"#)
        #expect(plate?.contains("a sprites layer") == true, "\(plate ?? "no error")")
        let book = #"t.flipbook("b", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 1}); "#
        for (fade, says) in [("{solid: 110, gone: 0.6}", "gone is 0...0.5"), ("{solid: -1, gone: 0.1}", "solid is 0...512"),
                             ("{solid: 110}", "solid and gone, both")] {
            let refused = thrown(
                book + #"t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", anchor: {x: 0, y: 0}, fade: \#(fade)}]}); return {};"#)
            #expect(refused?.contains(says) == true, "\(fade): \(refused ?? "no error")")
        }
    }

    /// An item's `byMan` passes through, and is refused on an item that is not hidden or has no anchor of its own.
    @Test func byManPassesThrough() throws {
        let json = try run(
            #"t.flipbook("b", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 1}); t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", hidden: true, byMan: true, anchor: {x: -2, y: 30}}]}); return {i: finish().layers[0].items[0]};"#)
        #expect(try parsed(json) == parsed(#"{"i": {"id": "s", "sprite": "b", "hidden": true, "byMan": true, "anchor": {"x": -2, "y": 30, "fromRight": false}}}"#))
        let shown = thrown(
            #"t.flipbook("b", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 1}); t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", byMan: true, anchor: {x: 0, y: 0}}]}); return {};"#)
        #expect(shown?.contains("byMan") == true, "\(shown ?? "no error")")
    }

    /// A step's `lift` passes through in whole points up to 64, and a lift that names a place, that hides him or that
    /// goes past 64 is refused at the call.
    @Test func liftStepIsCheckedAndCapped() throws {
        let json = try run(#"t.script("catch", [{seconds: 5, pose: "blown", lift: {from: 0, to: 64}}]); return {s: finish().scripts.catch};"#)
        #expect(try parsed(json) == parsed(#"{"s": {"steps": [{"seconds": 5, "pose": "blown", "lift": {"from": 0, "to": 64}}]}}"#))
        let high = thrown(#"t.script("catch", [{seconds: 5, lift: {from: 0, to: 65}}]); return {};"#)
        #expect(high?.contains("64") == true, "\(high ?? "no error")")
        let walking = thrown(#"t.place("p", {x: 0, y: 0}); t.script("catch", [{seconds: 5, place: "p", lift: {from: 0, to: 10}}]); return {};"#)
        #expect(walking?.contains("lift") == true && walking?.contains("place") == true, "\(walking ?? "no error")")
        let hidden = thrown(#"t.script("catch", [{seconds: 5, hidden: true, lift: {from: 10, to: 0}}]); return {};"#)
        #expect(hidden?.contains("lift") == true && hidden?.contains("hidden") == true, "\(hidden ?? "no error")")
        let below = thrown(#"t.script("catch", [{seconds: 5, lift: {from: -1, to: 0}}]); return {};"#)
        #expect(below?.contains("0...64") == true, "\(below ?? "no error")")
        let odd = thrown(#"t.script("catch", [{seconds: 5, lift: {from: 0, to: 10, by: 2}}]); return {};"#)
        #expect(odd?.contains("unknown key") == true, "\(odd ?? "no error")")
    }

    /// A step's `ride` passes through as the track's name, and a ride that names a place, that hides him or that lifts
    /// him is refused at the call; a ride naming no track is refused at finish.
    @Test func rideStepIsCheckedAndNamesATrack() throws {
        let setup = #"t.place("a", {x: 0, y: 0}); t.place("b", {x: 10, y: 0}); t.track("ride", 60, [{t: 0, place: "a"}, {t: 5, place: "b"}]);"#
        let json = try run(setup + #" t.script("catch", [{seconds: 5, pose: "surf", ride: "ride"}]); return {s: finish().scripts.catch};"#)
        #expect(try parsed(json) == parsed(#"{"s": {"steps": [{"seconds": 5, "pose": "surf", "ride": "ride"}]}}"#))
        let walking = thrown(setup + #" t.script("catch", [{seconds: 5, place: "a", ride: "ride"}]); return {};"#)
        #expect(walking?.contains("ride") == true && walking?.contains("place") == true, "\(walking ?? "no error")")
        let hidden = thrown(setup + #" t.script("catch", [{seconds: 5, hidden: true, ride: "ride"}]); return {};"#)
        #expect(hidden?.contains("ride") == true && hidden?.contains("hidden") == true, "\(hidden ?? "no error")")
        let lifted = thrown(setup + #" t.script("catch", [{seconds: 5, lift: {from: 0, to: 10}, ride: "ride"}]); return {};"#)
        #expect(lifted?.contains("ride") == true && lifted?.contains("lift") == true, "\(lifted ?? "no error")")
        let unknown = thrown(#"t.script("catch", [{seconds: 5, ride: "nowhere"}]); return finish();"#)
        #expect(unknown?.contains("nowhere") == true && unknown?.contains("track") == true, "\(unknown ?? "no error")")
    }

    /// A step may name several tracks, which bake as the list; a step with one ride bakes as it always did, its name
    /// alone, so a theme baked before the list reads and bakes the same.
    @Test func aStepMayNameSeveralRides() throws {
        let setup = #"t.place("a", {x: 0, y: 0}); t.place("b", {x: 10, y: 0}); t.track("r0", 60, [{t: 0, place: "a"}, {t: 5, place: "b"}]); t.track("r1", 60, [{t: 0, place: "a"}, {t: 5, place: "b"}]);"#
        let json = try run(setup + #" t.script("catch", [{seconds: 5, pose: "surf", ride: ["r0", "r1", "r0"]}, {seconds: 5, pose: "surf", ride: "r1"}]); return {s: finish().scripts.catch};"#)
        #expect(try parsed(json) == parsed(#"{"s": {"steps": [{"seconds": 5, "pose": "surf", "ride": ["r0", "r1", "r0"]}, {"seconds": 5, "pose": "surf", "ride": "r1"}]}}"#))
        let lone = thrown(setup + #" t.script("catch", [{seconds: 5, ride: ["r0"]}]); return {};"#)
        #expect(lone?.contains("ride") == true && lone?.contains("2") == true, "\(lone ?? "no error")")
        let unknown = thrown(setup + #" t.script("catch", [{seconds: 5, ride: ["r0", "nowhere"]}]); return finish();"#)
        #expect(unknown?.contains("nowhere") == true && unknown?.contains("track") == true, "\(unknown ?? "no error")")
    }

    /// The tracks of one step's list share their ticks, so what the ride shows is one set for all of them: a list
    /// whose tracks last differently long is refused, naming the one that differs.
    @Test func aListsTracksAreOfOneLength() throws {
        let setup = #"t.place("a", {x: 0, y: 0}); t.place("b", {x: 10, y: 0}); t.track("r0", 60, [{t: 0, place: "a"}, {t: 5, place: "b"}]); t.track("r1", 60, [{t: 0, place: "a"}, {t: 6, place: "b"}]);"#
        let longer = thrown(setup + #" t.script("catch", [{seconds: 6, pose: "surf", ride: ["r0", "r1"]}]); return finish();"#)
        #expect(longer?.contains("r1") == true && longer?.contains("5") == true && longer?.contains("6") == true, "\(longer ?? "no error")")
    }

    /// A step's `carry` passes through on a step at a place or with none, and is refused on a ride, on a hidden step
    /// and for anything he cannot carry.
    @Test func aCarryIsAStepsAtAPlace() throws {
        let setup = #"t.place("a", {x: 0, y: 0}); t.place("b", {x: 10, y: 0}); t.track("ride", 60, [{t: 0, place: "a"}, {t: 5, place: "b"}]);"#
        let json = try run(setup + #" t.script("catch", [{seconds: 5, place: "a", carry: "skis"}, {seconds: 2, carry: "skis"}]); return {s: finish().scripts.catch};"#)
        #expect(try parsed(json) == parsed(#"{"s": {"steps": [{"seconds": 5, "place": "a", "carry": "skis"}, {"seconds": 2, "carry": "skis"}]}}"#))
        let ridden = thrown(setup + #" t.script("catch", [{seconds: 5, ride: "ride", carry: "skis"}]); return {};"#)
        #expect(ridden?.contains("carry") == true && ridden?.contains("ride") == true, "\(ridden ?? "no error")")
        let hidden = thrown(#"t.script("catch", [{seconds: 5, hidden: true, carry: "skis"}]); return {};"#)
        #expect(hidden?.contains("carry") == true && hidden?.contains("hidden") == true, "\(hidden ?? "no error")")
        let mug = thrown(#"t.script("catch", [{seconds: 5, carry: "mug"}]); return {};"#)
        #expect(mug?.contains("\"mug\"") == true && mug?.contains("skis") == true, "\(mug ?? "no error")")
    }

    /// A step may carry his skis on his back, written `"skisOnBack"`: it bakes as written, the reader reads it, and it is
    /// held to the rules of any carry.
    @Test func aStepMayCarryOnHisBack() throws {
        let setup = #"t.place("a", {x: 0, y: 0}); t.place("b", {x: 10, y: 0}); t.path("home", "a", "walk"); t.track("ride", 60, [{t: 0, place: "a"}, {t: 5, place: "b"}]);"#
        let json = try run(setup + #" t.script("catch", [{seconds: 5, place: "a", carry: "skisOnBack"}]); return finish();"#)
        let doc = try SceneDocReader.read(Data(json.utf8)).get()
        #expect(doc.scripts["catch"]?.steps.map(\.carry) == [.skisOnBack])
        let ridden = thrown(setup + #" t.script("catch", [{seconds: 5, ride: "ride", carry: "skisOnBack"}]); return {};"#)
        #expect(ridden?.contains("carry") == true && ridden?.contains("ride") == true, "\(ridden ?? "no error")")
        let mug = thrown(#"t.script("catch", [{seconds: 5, carry: "mug"}]); return {};"#)
        #expect(mug?.contains("skisOnBack") == true, "\(mug ?? "no error")")
    }

    /// A rigid track is a ride's, as the reader holds it: it passes through on a ride's track, and is refused on an
    /// item's or the routine's track, and with a cut among its keys.
    @Test func rigidIsARidesAlone() throws {
        let schedule = #"t.schedule("g", {salt: 1, slotSeconds: 600, chance: 1, seconds: 30, when: {}});"#
        let ride = #"t.place("a", {x: 0, y: 0}); t.place("b", {x: 30, y: 0}); t.track("run", 60, [{t: 0, place: "a"}, {t: 2, place: "b"}], {rigid: true}); t.script("ski", [{seconds: 2, pose: "walk", ride: "run"}], {schedules: ["g"]});"#
        let json = try run(schedule + ride + #" return finish().tracks.run;"#)
        #expect(try parsed(json) == parsed(#"{"loop": 60, "keys": [{"t": 0, "place": "a"}, {"t": 2, "place": "b"}], "rigid": true}"#))
        let cut = thrown(#"t.track("run", 60, [{t: 0, place: "home"}, {t: 1, place: "home", pose: "brace", jump: true}], {rigid: true}); return {};"#)
        #expect(cut?.contains("key 1") == true && cut?.contains("rigid") == true, "\(cut ?? "no error")")
        let routine = thrown(#"t.track("day", 10, [{t: 0, place: "home"}], {rigid: true}); t.routine([{name: "day", when: ["always"], track: "day"}]); return finish();"#)
        #expect(routine?.contains("rigid") == true && routine?.contains("routine") == true, "\(routine ?? "no error")")
        let item = thrown(schedule + #"t.place("a", {x: 0, y: 0}); t.flipbook("fish", "land", 4, 4, 1, (k, f) => f.box(0, 0, 4, 4, 1), {fps: 4}); t.track("swim", 10, [{t: 0, place: "a"}, {t: 5, place: "a"}], {rigid: true}); t.layer({name: "sea", kind: "sprites", cadence: 1, items: [{id: "f", sprite: "fish", track: "swim"}]}); return finish();"#)
        #expect(item?.contains("rigid") == true && item?.contains("item") == true, "\(item ?? "no error")")
    }

    /// A key's frame, offset, cut and script and a step's frame pass through as the reader reads them.
    @Test func framesOffsetsCutsAndKeyedScriptsPassThrough() throws {
        let ride = #"t.place("a", {x: 0, y: 0}); t.place("b", {x: 30, y: 0}); t.track("blow", 60, [{t: 0, place: "a"}, {t: 1, place: "a", by: {dx: 10, dy: 4}}, {t: 2, place: "b", pose: "brace", frame: 0, jump: true}]); t.script("gust", [{seconds: 2, pose: "walk", frame: 1, ride: "blow"}], {schedules: ["g"]}); t.schedule("g", {salt: 1, slotSeconds: 600, chance: 1, seconds: 30, when: {}});"#
        let json = try run(ride + #" const d = finish(); return {track: d.tracks.blow, script: d.scripts.gust};"#)
        #expect(try parsed(json) == parsed(##"""
            {"track": {"loop": 60, "keys": [{"t": 0, "place": "a"}, {"t": 1, "place": "a", "by": {"dx": 10, "dy": 4}},
              {"t": 2, "place": "b", "pose": "brace", "frame": 0, "jump": true}]},
             "script": {"steps": [{"seconds": 2, "pose": "walk", "frame": 1, "ride": "blow"}], "schedules": ["g"]}}
            """##))
        let keyed = #"t.track("day", 10, [{t: 0, place: "home", script: "cast"}]); t.script("cast", [{seconds: 2}]); t.routine([{name: "day", when: ["always"], track: "day"}]);"#
        let day = try run(keyed + #" const d = finish(); return {key: d.tracks.day.keys[0], cast: d.scripts.cast};"#)
        #expect(try parsed(day) == parsed(#"{"key": {"t": 0, "place": "home", "script": "cast"}, "cast": {"steps": [{"seconds": 2}]}}"#))
    }

    /// A frame past the pose's last is refused at the call, as is one with no pose on a step; a script that names no
    /// schedule is refused at t.doc() unless a key names it.
    @Test func framesAndKeyedScriptsAreChecked() throws {
        let step = thrown(#"t.script("catch", [{seconds: 1, pose: "walk", frame: 2}]); return {};"#)
        #expect(step?.contains("walk") == true && step?.contains("0...1") == true, "\(step ?? "no error")")
        let key = thrown(#"t.track("day", 10, [{t: 0, place: "home", pose: "walk", frame: 2}]); return {};"#)
        #expect(key?.contains("key 0") == true && key?.contains("0...1") == true, "\(key ?? "no error")")
        let ridden = thrown(#"t.track("blow", 60, [{t: 0, place: "home"}, {t: 1, place: "home", frame: 7, jump: true}]); t.script("catch", [{seconds: 2, pose: "walk", ride: "blow"}]); return finish();"#)
        #expect(ridden?.contains("key 1") == true && ridden?.contains("walk") == true && ridden?.contains("0...1") == true, "\(ridden ?? "no error")")
        // A bare frame after a key that named a pose is a frame of that pose, as the reader holds it, not of the step's.
        let carried = thrown(#"t.track("blow", 60, [{t: 0, place: "home", pose: "walk"}, {t: 1, place: "home", frame: 3, jump: true}]); t.script("catch", [{seconds: 2, pose: "climb", ride: "blow"}]); return finish();"#)
        #expect(carried?.contains("key 1") == true && carried?.contains("walk") == true && carried?.contains("0...1") == true, "\(carried ?? "no error")")
        let negative = thrown(#"t.track("blow", 60, [{t: 0, place: "home"}, {t: 1, place: "home", frame: -1, jump: true}]); return {};"#)
        #expect(negative?.contains("0 or more") == true && negative?.contains("Infinity") == false, "\(negative ?? "no error")")
        let poseless = thrown(#"t.script("catch", [{seconds: 1, frame: 0}]); return {};"#)
        #expect(poseless?.contains("names no pose") == true, "\(poseless ?? "no error")")
        let unstarted = thrown(#"t.script("cast", [{seconds: 2}]); return finish();"#)
        #expect(unstarted?.contains("t.doc()") == true && unstarted?.contains("cast") == true, "\(unstarted ?? "no error")")
        #expect(unstarted?.contains("names no schedule") == true, "\(unstarted ?? "no error")")
        let cutOnTheRoutine = thrown(#"t.track("day", 10, [{t: 0, place: "home"}, {t: 1, place: "home", pose: "walk", jump: true}]); t.routine([{name: "day", when: ["always"], track: "day"}]); return finish();"#)
        #expect(cutOnTheRoutine?.contains("ride") == true, "\(cutOnTheRoutine ?? "no error")")
        let scheduledKey = thrown(#"t.schedule("g", {salt: 1, slotSeconds: 600, chance: 1, seconds: 30, when: {}}); t.script("cast", [{seconds: 2}], {schedules: ["g"]}); t.track("day", 10, [{t: 0, place: "home", script: "cast"}]); t.routine([{name: "day", when: ["always"], track: "day"}]); return finish();"#)
        #expect(scheduledKey?.contains("schedules") == true, "\(scheduledKey ?? "no error")")
    }

    @Test func sixteenScriptsAreMade() throws {
        let scripts = #"t.schedule("g", {salt: 1, slotSeconds: 600, chance: 1, seconds: 30, when: {}}); for (let k = 0; k < 16; k++) t.script("s" + k, [{seconds: 1}], {schedules: ["g"]});"#
        #expect(try parsed(run(scripts + " return {n: Object.keys(finish().scripts).length};")) == parsed(#"{"n": 16}"#))
        let more = thrown(scripts + #" t.script("s16", [{seconds: 1}], {schedules: ["g"]}); return {};"#)
        #expect(more?.contains("16") == true, "\(more ?? "no error")")
    }

    /// A step's `hidden` passes through, and a hidden step that names a place is refused at the call.
    @Test func hiddenStepPassesThrough() throws {
        let json = try run(#"t.script("catch", [{seconds: 1}, {seconds: 20, hidden: true}]); return {s: finish().scripts.catch};"#)
        #expect(try parsed(json) == parsed(#"{"s": {"steps": [{"seconds": 1}, {"seconds": 20, "hidden": true}]}}"#))
        let walking = thrown(#"t.place("p", {x: 0, y: 0}); t.script("catch", [{seconds: 20, hidden: true, place: "p"}]); return {};"#)
        #expect(walking?.contains("hidden") == true, "\(walking ?? "no error")")
        let long = thrown(#"t.script("catch", [{seconds: 61, hidden: true}]); return {};"#)
        #expect(long?.contains("60") == true, "\(long ?? "no error")")
        // A scheduled script outlasting its schedule's event is refused by t.doc().
        let outlasts = thrown(
            #"t.schedule("ufo", {salt: 1, slotSeconds: 3600, chance: 1, seconds: 10}); t.script("ufo", [{seconds: 11}], {schedules: ["ufo"]}); return finish();"#)
        #expect(outlasts?.contains("t.doc()") == true && outlasts?.contains("10") == true, "\(outlasts ?? "no error")")
    }

    @Test func newItemFieldsPassThrough() throws {
        let theme = """
            function generate() {
              const t = cozy.theme({name: "tiny", title: "Tiny", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
              t.rim([[0, 1]]);
              t.palette("land", [[0, ["#101820", "#203040"]]]);
              t.flipbook("curl", "land", 10, 10, 1, (k, f) => f.fill(1), {fps: 12});
              t.flipbook("smash", "land", 10, 10, 1, (k, f) => f.fill(2), {fps: 12});
              t.place("tower", {x: 100, y: 0});
              t.place("left", {x: 40, y: 0});
              t.place("right", {x: 160, y: 0});
              t.path("tower", "left", "walk");
              t.schedule("gust-9", {salt: 7, slotSeconds: 600, chance: 0.5, seconds: 30, when: {windAtLeast: 9}});
              const mix = {sprites: ["curl", "smash"], slotSeconds: 2.5, salt: 11,
                           stops: [{wind: 9, weights: [300, 600], none: 1000}, {wind: 20, weights: [350, 250], none: 0}]};
              t.layer({name: "beam", kind: "beam", cadence: 1});
              t.layer({name: "storm", kind: "sprites", cadence: 2, items: [
                {id: "foam", variants: mix, count: {signal: "stormAmount", from: "left", to: "right", max: 12},
                 when: ["storm", "windAtLeast:9"]},
                {id: "breaker", variants: {...mix, places: ["left", "right"], mirror: ["right"]}, schedule: "gust-9", hidden: true},
              ]});
              t.layer({name: "man", kind: "man", cadence: 1});
              t.alarm({place: "tower", pose: "lantern", beamLayer: "beam"});
              t.script("gust", [{seconds: 2, show: ["breaker"]}, {seconds: 1, place: "left", pose: "look", facingRight: true, hide: ["breaker"]}],
                       {schedules: ["gust-9"]});
              return t.doc();
            }
            """
        let (_, doc) = try TempTheme(theme: theme).bake()
        let mix = VariantMix(
            sprites: ["curl", "smash"],
            stops: [MixStop(wind: 9, weights: [300, 600], none: 1000), MixStop(wind: 20, weights: [350, 250], none: 0)],
            slotSeconds: 2.5, salt: 11)
        var placed = mix
        placed.places = ["left", "right"]
        placed.mirror = ["right"]
        let foam = LayerItem(
            id: "foam", variants: mix, when: StateCondition(all: ["storm", "windAtLeast:9"]),
            count: CountBinding(signal: "stormAmount", from: "left", to: "right", max: 12))
        let breaker = LayerItem(id: "breaker", variants: placed, schedule: "gust-9", hidden: true)
        #expect(doc.layers[1].items == [foam, breaker])
        #expect(
            doc.schedules == [
                SlotSchedule(kind: "gust-9", salt: 7, slotSeconds: 600, chance: 0.5, seconds: 30, when: EventCondition(windAtLeast: 9))
            ])
        #expect(
            doc.scripts["gust"]
                == SceneScript(
                    steps: [
                        ScriptStep(seconds: 2, show: ["breaker"]),
                        ScriptStep(seconds: 1, place: "left", pose: .look, facingRight: true, hide: ["breaker"]),
                    ],
                    schedules: ["gust-9"]))
        #expect(doc.paths == [PathEdge(from: "tower", to: "left", kind: .walk)])
    }

    @Test func errorsPointAtTheTheme() throws {
        let theme = """
            function generate() {
              const t = cozy.theme({name: "tiny", title: "Tiny", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
              t.palette("land", [[0, ["#101820", "#203040"]]]);
              const p = t.plate("hill", "land", 10, 10);
              p.box(0, 0, 4, 4, 3);
              return t.doc();
            }
            """
        let folder = try TempTheme(theme: theme)
        #expect {
            try Bake.bake(folder: folder.url)
        } throws: { error in
            guard case BakeError.script(.exception(let message)) = error else { return false }
            return message.contains("theme.js:5") && message.contains("ink 3") && message.contains(#"plate "hill""#)
        }
    }

    /// The bake writes the doc compact, each shape, item and place on a line of its own, as cozy.text lays it out,
    /// and the text reads back to the same doc.
    @Test func bakeWritesAShapeALine() throws {
        let baked = try TempTheme().bake()
        let text = try #require(String(data: baked.data, encoding: .utf8))
        #expect(!text.contains(": ") && !text.contains("\n "), "no pretty-print spaces")
        let lines = text.split(separator: "\n")
        #expect(lines.contains { $0.hasPrefix(#"{"kind":"#) }, "a shape a line")
        #expect(lines.contains { $0.hasPrefix(#""rocks":{"#) }, "a place a line")
        #expect(lines.allSatisfy { $0.utf8.count < 4096 }, "no line holds a whole map")
        let laid = try parsed(run("return JSON.parse(cozy.text(finish()));"))
        #expect(laid == (try parsed(run("return finish();"))))
    }

    @Test func bakeIsDeterministic() throws {
        let folder = try TempTheme()
        let first = try folder.bake().data
        let second = try folder.bake().data
        #expect(first == second)
    }

    /// The reader's rules that one call can break, each refused at that call with a message that says which rule.
    @Test func readerRulesAtTheCall() throws {
        let places = #"t.place("a", {x: 0, y: 0}); t.place("b", {x: 2, y: 0});"#
        let plate = #"t.plate("p", "land", 4, 4).fill(1);"#
        let books = #"t.flipbook("f", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 6}); t.flipbook("g", "land", 4, 4, 1, (k, f) => f.fill(2), {fps: 6});"#
        func mix(_ extra: String = "", sprites: String = #"["f", "g"]"#, stops: String = "[{wind: 0, weights: [1, 1]}]") -> String {
            "{sprites: \(sprites), stops: \(stops), slotSeconds: 5, salt: 1\(extra)}"
        }
        let cases: [(body: String, says: String)] = [
            (#"t.place("a", {x: 2.5, y: 0});"#, "whole"),
            (#"\#(places)t.track("k", 10, [{t: 0, place: "a"}]); t.routine([{name: "r", when: ["day"], place: "a", track: "k"}]);"#,
             "a place or a track"),
            (#"\#(places)t.path("a", "b", "walk", 3);"#, "takes no seconds"),
            (#"\#(places)t.path("a", "b", "hidden");"#, "takes the seconds"),
            (#"\#(places)t.path("a", "b", "door", 0);"#, "more than 0"),
            (#"\#(places)t.path("a", "b", "door", 1.5);"#, "at least 2 s"),
            (#"\#(places)t.routine([{name: "r", when: ["at:a"], place: "a"}]);"#, "cannot ask where he stands"),
            (#"\#(places)\#(books)t.path("a", "b", "door", 4); t.layer({name: "l", kind: "sprites", cadence: 2, items: [{id: "x", sprite: "f", at: "a", door: "a"}]});"#,
             "a door, an item that follows the man or one in the alarm's light is drawn every tick"),
            (#"\#(places)\#(plate)t.path("a", "b", "door", 4); t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "x", plate: "p", at: "a", door: "a"}]});"#,
             "a door swings a flipbook"),
            (#"\#(places)t.routine([{name: "r", when: ["windAtLeast:0x9"], place: "a"}]);"#, "not an atom"),
            (#"\#(places)t.routine([{name: "r", when: ["windAtLeast:nine"], place: "a"}]);"#, "not an atom"),
            (#"\#(places)t.routine([{name: "r", when: ["day","day","day","day","day","day","day","day","day"], place: "a"}]);"#,
             "8 atoms"),
            (#"\#(places)\#(plate)t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "x", plate: "p", at: "a", anchor: {x: 0, y: 0}}]});"#,
             "this one has 2"),
            (#"\#(places)\#(books)t.layer({name: "l", kind: "sprites", cadence: 0, items: [{id: "x", sprite: "f", variants: \#(mix()), at: "a"}]});"#,
             "a sprite or variants"),
            (#"\#(places)\#(plate)t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "x", plate: "p", at: "a"}]}); t.layer({name: "m", kind: "plates", cadence: 0, items: [{id: "x", plate: "p", at: "b"}]});"#,
             "already an item's id"),
            (#"\#(places)\#(plate)t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "x", plate: "p", at: "a"}, {id: "x", plate: "p", at: "b"}]});"#,
             "already an item's id"),
            (#"\#(places)\#(plate)t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "x", plate: "p", at: "a", colour: 1}]});"#,
             "colour"),
            (#"\#(places)\#(books)t.layer({name: "l", kind: "sprites", cadence: 0, items: [{id: "x", variants: \#(mix(stops: "[{wind: 0, weights: [1001, 1]}]")), at: "a"}]});"#,
             "0...1000"),
            (#"\#(places)\#(books)t.layer({name: "l", kind: "sprites", cadence: 0, items: [{id: "x", variants: \#(mix(sprites: #"["f","g","f","g","f","g","f","g","f"]"#)), at: "a"}]});"#,
             "2...8 flipbooks"),
            (#"\#(places)\#(books)t.layer({name: "l", kind: "sprites", cadence: 0, items: [{id: "x", variants: \#(mix(stops: "Array.from({length: 9}, (_, k) => ({wind: k, weights: [1, 1]}))")), at: "a"}]});"#,
             "1...8 stops"),
            (#"\#(places)\#(books)t.layer({name: "l", kind: "sprites", cadence: 0, items: [{id: "x", sprite: "f", count: {signal: "stormAmount", from: "a", to: "b"}}]});"#,
             "needs a max"),
            (#"\#(places)\#(books)t.layer({name: "l", kind: "sprites", cadence: 0, items: [{id: "x", variants: \#(mix(", places: [\"a\"], mirror: [\"b\"]"))}]});"#,
             "not one of the variants' places"),
            (#"\#(places)\#(books)t.layer({name: "l", kind: "sprites", cadence: 0, items: [{id: "x", variants: \#(mix(", mirror: [\"a\"]")), at: "a"}]});"#,
             "have no places"),
            (#"\#(places)\#(plate)t.layer({name: "l", kind: "plates", cadence: 0, items: Array.from({length: 257}, (_, k) => ({id: "x" + k, plate: "p", at: "a"}))});"#,
             "256 items"),
            (#"\#(places)t.script("go", [{seconds: 1, place: "a"}], {schedules: ["a", "b", "c", "d", "e"]});"#, "1...4 schedules"),
            (#"\#(places)t.schedule("s", {salt: 1, slotSeconds: 60, chance: 1, seconds: 1}); t.script("catch", [{seconds: 1}], {schedules: ["s"]});"#,
             "names no schedule"),
            (#"\#(places)t.script("catch", [{seconds: 1, show: Array.from({length: 33}, (_, k) => "x" + k)}]);"#, "32 items"),
            (#"t.layer({name: "m", kind: "man", cadence: 2});"#, "cadence 1"),
            (#"t.layer({name: "m", kind: "man", cadence: 1}); t.layer({name: "n", kind: "man", cadence: 1});"#, "exactly one"),
            (#"t.layer({name: "p", kind: "plates", cadence: 0, coarsens: true});"#, "never coarsen"),
            (##"t.palette("sea", [[0, ["#101820", "blue"]]]);"##, "#rrggbb"),
            // What only the whole doc can tell is told by t.doc().
            (#"t.rim([[0, 1]]); t.layer({name: "m", kind: "man", cadence: 1}); return t.doc();"#, "t.alarm"),
            (#"\#(places)t.rim([[0, 1]]); t.layer({name: "beam", kind: "beam", cadence: 1}); t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "x", plate: "nowhere", at: "a"}]}); t.layer({name: "m", kind: "man", cadence: 1}); t.alarm({place: "a", pose: "lantern", beamLayer: "beam"}); return t.doc();"#,
             #"no plate "nowhere""#),
        ]
        for (body, says) in cases {
            let message = thrown(body + " return {};")
            #expect(message?.contains(says) == true, "\(body) said \(message ?? "nothing")")
        }
        // A place off the man's grid, which exists only while his pixels are more than a scene pixel.
        let off = thrown(#"t.place("a", {x: 1, y: 0}); return {};"#)
        if SceneGrid.manScale > 1 {
            #expect(off?.contains("off the man's grid") == true, "said \(off ?? "nothing")")
        } else {
            #expect(off?.contains("off the man's grid") != true, "at 1 pt a pixel any place is on his grid: \(off ?? "")")
        }
    }

    /// A call that throws leaves nothing behind, so a theme that catches it and calls again starts clean.
    @Test func aRefusedCallLeavesNoTrace() throws {
        let json = try run(
            """
            // A refused place takes no count: 64 places still fit after it.
            try { t.place("odd", {x: 2.5, y: 0}); } catch (e) {}
            for (let k = 0; k < 64; k++) t.place("p" + k, {x: 2 * k, y: 0});
            // A refused palette leaves its name free.
            try { t.palette("sea", [[0, ["blue"]]]); } catch (e) {}
            t.palette("sea", [[0, ["#000000"]]]);
            // A layer refused at its second item leaves the first item's id, and its own name, free.
            t.plate("p", "land", 4, 4).fill(1);
            try { t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "x", plate: "p", at: "p0"}, {id: "y", plate: "p"}]}); } catch (e) {}
            t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "x", plate: "p", at: "p0"}]});
            // stripes refused at its second box adds none of them.
            const s = t.plate("s", "land", 4, 4);
            try { s.stripes(0, 0, 4, 4, [1, 3], 1); } catch (e) {}
            // A flipbook whose draw throws leaves no name behind.
            try { t.flipbook("b", "land", 4, 4, 2, (k, f) => { f.fill(1); if (k == 1) throw new Error("again"); }, {fps: 6}); } catch (e) {}
            t.flipbook("b", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 6});
            return {stripes: s.count()};
            """)
        #expect(json.contains("\"stripes\":0"), "\(json)")

        // A draw that threw after 128 shapes counts none of them: the doc's 16 384 shapes still fit after it.
        let full = try run(
            """
            try {
              t.flipbook("bad", "land", 4, 4, 2, (k, f) => {
                for (let n = 0; n < 64; n++) f.box(0, 0, 1, 1, 1);
                if (k == 1) throw new Error("again");
              }, {fps: 6});
            } catch (e) {}
            for (let k = 0; k < 64; k++) {
              const q = t.plate("q" + k, "land", 4, 4);
              for (let n = 0; n < 256; n++) q.box(0, 0, 1, 1, 1);
            }
            return {shapes: Object.values(finish().plates).reduce((sum, plate) => sum + plate.shapes.length, 0)};
            """)
        #expect(full.contains("16384"), "\(full)")
    }

    @Test func aFlipbookIsDrawnOnItsOwn() throws {
        let nested = thrown(
            #"t.flipbook("a", "land", 4, 4, 1, (k, f) => { t.flipbook("b", "land", 4, 4, 1, (j, g) => g.fill(1), {fps: 6}); }, {fps: 6}); return {};"#)
        #expect(nested?.contains("inside flipbook \"a\"'s draw") == true, "\(nested ?? "no error")")
        let late = thrown(#"let kept; t.flipbook("a", "land", 4, 4, 1, (k, f) => { kept = f; f.fill(1); }, {fps: 6}); kept.fill(1); return {};"#)
        #expect(late?.contains("draw has returned") == true, "\(late ?? "no error")")
    }

    @Test func messagesNameTheStopAndTheItem() throws {
        let rim = thrown("t.rim([[0, 0], [-5, 1]]); return {};")
        #expect(rim?.contains("t.rim stop 1") == true, "\(rim ?? "no error")")
        let rimNumber = thrown(#"t.rim([[0, 0], ["high", 1]]); return {};"#)
        #expect(rimNumber?.contains("t.rim stop 1") == true, "\(rimNumber ?? "no error")")
        let item = thrown(
            #"t.place("a", {x: 0, y: 0}); t.plate("p", "land", 4, 4).fill(1); t.layer({name: "l", kind: "plates", cadence: 0, items: [{id: "x", plate: "p", at: "a"}, {id: "rock", plate: "p", at: "a", colour: 1}]}); return {};"#)
        #expect(item?.contains(#"item 1 "rock""#) == true, "\(item ?? "no error")")
    }

    /// The scene file's size is checked against the reader's cap before the bake writes it, to the byte,
    /// counting UTF-8 as the bake writes it.
    @Test func theFileCapAtTheDoc() throws {
        let cap = SceneDocReader.Caps.fileBytes
        // A theme whose doc is exactly `size` bytes once baked, its title made of "å" (two bytes) and "x".
        let sized = """
            const theme = (title) => {
              const s = cozy.theme({name: "tiny", title, author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
              s.rim([[0, 1]]);
              s.place("home", {x: 0, y: 0});
              s.layer({name: "beam", kind: "beam", cadence: 1});
              s.layer({name: "man", kind: "man", cadence: 1});
              s.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
              return s;
            };
            // The bake writes the doc as cozy.text lays it out, and a newline.
            const base = cozy.text(theme("").doc()).length + 1;
            const sized = (size) => {
              const room = size - base;
              return theme("å".repeat(Math.floor(room / 2)) + "x".repeat(room % 2));
            };
            """
        // At the cap the doc is made and the reader takes it.
        let atCap = try TempTheme(theme: "\(sized)\nfunction generate() { return sized(\(cap)).doc(); }").bake()
        #expect(atCap.data.count == cap)
        // One byte more and t.doc() refuses it.
        let past = try #require(thrown("\(sized)\nsized(\(cap + 1)).doc(); return {};"))
        #expect(past.contains("t.doc()") && past.contains("\(cap + 1) bytes") && past.contains("\(cap)"), "\(past)")

        // Within every shape cap the file can still pass its own; the message names the largest plates.
        let big = thrown(
            """
            const points = [];
            for (let k = 0; k < 64; k++) points.push([1000 + k * 0.25 + 0.0625, 1000 + (k % 20) + 0.9375]);
            for (let n = 0; n < 13; n++) {
              const q = t.plate("big" + n, "land", 1024, 1024);
              for (let s = 0; s < 256; s++) q.poly(points, 1);
            }
            t.plate("small", "land", 4, 4).fill(1);
            return finish();
            """)
        #expect(big?.contains(#"plate "big0""#) == true && big?.contains(#"plate "small""#) == false, "\(big ?? "no error")")
    }

    // Ways: the short clipped movements at the ends of a hidden or a door edge, and t.arc, which makes their keys.

    private static let wayPlaces = #"t.place("hatch", {x: 40, y: 0}); t.place("balcony", {x: 90, y: -30}); t.path("home", "hatch", "walk"); "#
    private static let wayClip = "{x: -10, y: -30, width: 30, height: 40}"
    private static func way(out: String = "[k(0, 40, 0), k(4, 0, 0)]", into: String? = nil) -> String {
        "{out: \(out)" + (into.map { ", into: \($0)" } ?? "") + ", clip: \(wayClip)}"
    }
    private static let wayHelper = "const k = (ticks, dx, dy, open) => ({t: ticks / 24, dx, dy, facingRight: false, open: open || 0}); "

    /// A theme with a way at each end bakes to the JSON the reader decodes.
    @Test func aWayBakesToWhatTheReaderTakes() throws {
        let body = Self.wayPlaces + Self.wayHelper
            + #"t.path("hatch", "balcony", "hidden", 6, {from: \#(Self.way()), to: \#(Self.way(into: "[k(0, 0, 0), k(5, 40, 0)]"))}); return finish();"#
        let json = try run(body)
        let doc = try SceneDocReader.read(Data(json.utf8)).get()
        let edge = try #require(doc.paths.last)
        let from = try #require(edge.ways?.from)
        #expect(from.out == [WayKey(t: 0, dx: 40, dy: 0, facingRight: false), WayKey(t: 4.0 / 24, dx: 0, dy: 0, facingRight: false)])
        #expect(from.into == nil)
        #expect(from.clip == WayClip(x: -10, y: -30, width: 30, height: 40))
        #expect(edge.ways?.to?.secondsIn == 5.0 / 24)
        // An edge without ways bakes without the key.
        let plain = try run(Self.wayPlaces + #"t.path("hatch", "balcony", "hidden", 6); return finish().paths.slice(-1);"#)
        #expect(!plain.contains("ways"))
    }

    /// A tucked way bakes with the key and needs room only for him: a first key whose klump on his cap would be inside
    /// the clip passes tucked and fails untucked. Without it the key is left out, and anything but true or false fails.
    @Test func aTuckedWayBakesAndNeedsNoRoomForTheKlump() throws {
        let band = "{x: -50, y: -38, width: 100, height: 16}"
        let body = { (tucked: String) in
            Self.wayPlaces + Self.wayHelper
                + #"t.path("hatch", "balcony", "hidden", 6, {from: {out: [k(0, 0, 0), k(4, 0, 0)]\#(tucked), clip: \#(band)}}); return finish();"#
        }
        let json = try run(body(", tucked: true"))
        let doc = try SceneDocReader.read(Data(json.utf8)).get()
        #expect(doc.paths.last?.ways?.from?.tucked == true)
        let untucked = thrown(body(""))
        #expect(untucked?.contains("inside the clip") == true, "\(untucked ?? "no error")")
        #expect(thrown(body(", tucked: false"))?.contains("inside the clip") == true)
        #expect(!(try run(Self.wayPlaces + Self.wayHelper + #"t.path("hatch", "balcony", "hidden", 6, {from: \#(Self.way())}); return finish().paths.slice(-1);"#)).contains("tucked"))
        #expect(thrown(body(", tucked: 1")) != nil)
    }

    /// A way may say it stays in sight: it bakes with the key, needs no part of the edge out of sight and no far key
    /// outside its clip, and the reader takes it. It lasts all the edge's seconds, is the edge's one way on a hidden edge,
    /// and its far key lies on the other place's point, or the bake fails naming the edge.
    @Test func aWayMaySayItStaysInSight() throws {
        let clip = "{x: -10, y: -40, width: 80, height: 80}"
        let body = { (out: String, extra: String, kind: String, seconds: Double) in
            Self.wayPlaces + Self.wayHelper
                + #"t.path("hatch", "balcony", "\#(kind)", \#(seconds), {from: {out: \#(out), clip: \#(clip)\#(extra)}}); return finish();"#
        }
        // The balcony is 50 right of the hatch and 30 under it.
        let up = "[k(0, 50, 30), k(24, 0, 0)]"
        let json = try run(body(up, ", sight: true", "hidden", 1))
        let doc = try SceneDocReader.read(Data(json.utf8)).get()
        #expect(doc.paths.last?.ways?.from?.sight == true)
        let hidden = thrown(body(up, "", "hidden", 1))
        #expect(hidden?.contains("inside the clip") == true || hidden?.contains("out of sight") == true, "\(hidden ?? "no error")")
        #expect(!(try run(Self.wayPlaces + Self.wayHelper + #"t.path("hatch", "balcony", "hidden", 6, {from: \#(Self.way())}); return finish().paths.slice(-1);"#)).contains("sight"))
        let cases: [(body: String, says: String)] = [
            (body(up, ", sight: true", "hidden", 1.5), "lasts all"),
            (body(up, ", sight: true", "door", 2), "hidden edge"),
            (body("[k(0, 48, 30), k(24, 0, 0)]", ", sight: true", "hidden", 1), "other place"),
            (body(up, ", sight: 1", "hidden", 1), "sight"),
        ]
        for (text, says) in cases {
            let message = thrown(text)
            #expect(message?.contains(says) == true && message?.contains("hatch") == true, "\(says): \(message ?? "no error")")
        }
    }

    /// Every rule of the reader fails the bake too, with a sentence that names the edge.
    @Test func eachWayRuleFailsTheBake() {
        let wrap = { (ways: String, kind: String, seconds: String) in
            Self.wayPlaces + Self.wayHelper + #"t.path("hatch", "balcony", "\#(kind)"\#(seconds), \#(ways)); return finish();"#
        }
        let cases: [(body: String, says: String)] = [
            (wrap("{from: \(Self.way())}", "walk", ", undefined"), "a walk edge has no ways"),
            (wrap("{from: \(Self.way(out: "[]"))}", "hidden", ", 6"), "out keys has 1...48, not 0"),
            (wrap("{from: \(Self.way(out: "[k(0, 40, 0), k(4, 2, 0)]"))}", "hidden", ", 6"), "dx 0 and dy 0"),
            (wrap("{from: \(Self.way(into: "[k(0, 3, 0), k(4, 40, 0)]"))}", "hidden", ", 6"), "dx 0 and dy 0"),
            (wrap("{from: \(Self.way(out: "[k(0, 40, 0), k(4, 20, 0), k(4, 0, 0)]"))}", "hidden", ", 6"), "keys go up in t"),
            (wrap("{from: \(Self.way(out: "[k(1, 40, 0), k(5, 0, 0)]"))}", "hidden", ", 6"), "at t 0"),
            (wrap("{from: \(Self.way(out: "[{t: 0, dx: 40.5, dy: 0, facingRight: false}, k(4, 0, 0)]"))}", "hidden", ", 6"), "whole number"),
            (wrap("{from: \(Self.way(out: "[k(0, 40, 0), {t: 0.05, dx: 20, dy: 0, facingRight: false}, k(4, 0, 0)]"))}", "hidden", ", 6"), "whole number of ticks"),
            (wrap("{from: \(Self.way(out: "[k(0, 40, 0), k(1, 0, 0)]"))}", "hidden", ", 6"), "more than 12 pt a tick"),
            (wrap("{from: \(Self.way(out: "[k(0, 10, 0), k(4, 0, 0)]"))}", "hidden", ", 6"), "inside the clip"),
            (wrap("{from: \(Self.way(into: "[k(0, 0, 0), k(4, 10, 0)]"))}", "hidden", ", 6"), "inside the clip"),
            (wrap("{to: \(Self.way(out: "[k(0, 40, 0), k(24, 0, 0)]"))}", "hidden", ", 1.2"), "out of sight at least 0.5 s"),
            // A door's doorway at the first place, which has no way, is a second in sight going in.
            (wrap("{to: \(Self.way(out: "[k(0, 40, 0), k(24, 0, 0)]"))}", "door", ", 2.4"), "out of sight at least 0.5 s"),
            (wrap("{from: \(Self.way(out: "[k(0, 3100000000, 0), k(4, 0, 0)]"))}", "hidden", ", 6"), "dx is -4096...4096"),
            (wrap("{from: \(Self.way(out: "[k(0, 40, 0), k(97, 0, 0)]"))}", "hidden", ", 10"), "at most 4 s"),
            (wrap("{from: \(Self.way(out: "[" + (0..<49).map { "k(\($0), \(96 - 2 * $0), 0)" }.joined(separator: ", ") + ", k(49, 0, 0)]"))}", "hidden", ", 10"), "1...48"),
            (wrap("{from: {out: [k(0, 40, 0), k(4, 0, 0)], speed: 1, clip: \(Self.wayClip)}}", "hidden", ", 6"), "unknown key"),
        ]
        for (body, says) in cases {
            let message = thrown(body)
            #expect(message?.contains(says) == true, "\(says): \(message ?? "no error")")
            if says != "a walk edge has no ways" {
                #expect(message?.contains("hatch") == true && message?.contains("balcony") == true, "\(message ?? "no error")")
            }
        }
    }

    /// A door at a place is allowed where a way opens, and refused where nothing does.
    @Test func aDoorIsAllowedWhereAWayOpens() throws {
        let book = #"t.flipbook("b", "land", 4, 4, 2, (k, f) => f.fill(1), {fps: 1}); "#
        func door(_ out: String) -> String {
            book + Self.wayPlaces + Self.wayHelper
                + #"t.path("hatch", "balcony", "hidden", 6, {from: \#(Self.way(out: out))}); "#
                + #"t.layer({name: "d", kind: "sprites", cadence: 1, items: [{id: "s", sprite: "b", at: "hatch", door: "hatch"}]}); return finish();"#
        }
        _ = try run(door("[k(0, 40, 0), k(2, 20, 0, 0.5), k(4, 0, 0)]"))
        let refused = thrown(door("[k(0, 40, 0), k(4, 0, 0)]"))
        #expect(refused?.contains("no way there opens") == true, "\(refused ?? "no error")")
    }

    // MARK: t.carve

    /// A carved ride moves exactly one point a tick on the larger axis, played tick by tick through its rigid track
    /// as the app plays it: he never stands still on it and never jumps (spec, "farten": C).
    @Test func aCarveMovesOnePointATickAndNeverStandsStill() throws {
        // The slalom, a hairpin whose heading goes round through every axis, across and back up the screen, and a bend.
        let hairpin = "[{at: [-200, 0]}, {at: [-150, -10]}, {at: [-130, -50]}, {at: [-170, -80]}, {at: [-220, -60]}, {at: [-240, -120]}]"
        let hairpinPlaces = "{a: [-200, 0], b: [-150, -40], c: [-220, -60], d: [-220, -120]}"
        // A gentle bend from 32° to 60° off the fall line, whose larger axis switches from y to L inside a span.
        let bend = "[{at: [-300, 0]}, {at: [-236, -102]}, {at: [-132, -162]}]"
        let bendPlaces = "{" + (0..<7).map { "b\($0): [\(-300 + 30 * $0), \(-30 * $0)]" }.joined(separator: ", ") + "}"
        for ride in [try carve(), try carve(points: hairpin, places: hairpinPlaces), try carve(points: bend, places: bendPlaces)] {
            #expect(ride.feet.count > 100)
            for k in 1..<ride.feet.count {
                let a = try #require(ride.spot(k - 1)), b = try #require(ride.spot(k))
                #expect(max(abs(b[0] - a[0]), abs(b[1] - a[1])) == 1, "tick \(k): \(a) to \(b)")
            }
        }
    }

    /// Each drawing the carve picks is held at least its least ticks before another takes over.
    @Test func aCarveHoldsEachFrameItsLeastTicks() throws {
        for hold in [3, 6] {
            let ride = try carve(options: "facingRight: true, hold: \(hold), ahead: 6")
            let frames = try (0..<ride.feet.count).map { try #require(ride.frame($0)) }
            var runs: [Int] = [1]
            for k in 1..<frames.count { if frames[k] == frames[k - 1] { runs[runs.count - 1] += 1 } else { runs.append(1) } }
            #expect(runs.count > 3, "the slalom shows \(runs.count) drawings")
            #expect(runs.allSatisfy { $0 >= hold }, "hold \(hold): runs \(runs)")
        }
    }

    /// A theme times what answers his lean (the snow a turn throws, Mountain Hut's spray) by the frames the carve
    /// returns, so they are the frames its track shows: one a tick from t0, on every tick the one the keys give, a
    /// point's own frame and the table's leaning drawings alike.
    @Test func aCarveReturnsTheFrameItsTrackShowsOnEachTick() throws {
        let points = "[{at: [-200, 0]}, {at: [-176, -40]}, {at: [-204, -90], frame: cozy.skiFrame.tuck}, {at: [-176, -140]}, "
            + "{at: [-204, -190]}, {at: [-190, -230]}]"
        for ride in [try carve(), try carve(points: points, t0Ticks: 5), try carve(options: "facingRight: false, hold: 4, ahead: 6")] {
            #expect(ride.frames.count == ride.feet.count, "\(ride.frames.count) frames for \(ride.feet.count) ticks")
            for k in ride.frames.indices {
                #expect(ride.frames[k] == ride.frame(k), "tick \(k): \(ride.frames[k]), the track shows \(ride.frame(k) ?? -1)")
            }
        }
    }

    /// The keys the carve writes give its line on every tick: the rigid track played by Track.spot is the feet it
    /// returned, lift and all, from its t0 on, and a point's own frame and mark land where the ride reaches it.
    @Test func aCarvesKeysGiveItsLineOnEveryTick() throws {
        let points = "[{at: [-200, 0]}, {at: [-176, -40]}, {at: [-190, -110], lift: 4, frame: cozy.skiFrame.air, mark: \"air\"}, "
            + "{at: [-176, -140], mark: \"down\"}, {at: [-204, -190]}, {at: [-190, -230]}]"
        let ride = try carve(points: points, t0Ticks: 3)
        for k in 0..<ride.feet.count {
            #expect(ride.spot(k) == ride.lifted(k), "tick \(k)")
        }
        // He waits at the start from the track's first key until t0.
        #expect(ride.track.keys.first?.t == 0)
        #expect((-3..<0).allSatisfy { ride.spot($0) == ride.lifted(0) })
        let air = try #require(ride.marks["air"]), down = try #require(ride.marks["down"])
        #expect(ride.lifted(air) == [-190, -106] && ride.feet[air][2] == 4)
        #expect(ride.lifted(down) == [-176, -140] && ride.feet[down][2] == 0)
        let airFrame = ManSki.air
        #expect((air..<down).allSatisfy { ride.frame($0) == airFrame })
        #expect(ride.frame(down) != airFrame)
        #expect(abs(ride.seconds - Double(3 + ride.feet.count - 1) / 24) < 1e-9)
    }

    /// A point's flight: his ground spot goes straight to its landing a pixel a tick, his height over it is a
    /// parabola to its top, carried on keys at most 4 ticks apart that are all in the air between his take-off and
    /// his landing, and its frames are keys on their ticks. What the carve returns is what the app draws.
    @Test func aFlightsKeysCarryItsHeightAndHisGroundSpotGoesStraight() throws {
        let points = "[{at: [-200, 0]}, {at: [-190, 0], fly: {to: [-160, 0], ticks: 30, top: 20, drop: 0, "
            + "frames: [[10, cozy.skiFrame.air], [20, cozy.skiFrame.airBack]]}}, {at: [-140, -20]}]"
        let ride = try carve(points: points, places: "{a: [-200, 0], b: [-160, 0], c: [-140, -20]}")
        let keys = ride.track.keys
        let up = try #require(keys.firstIndex { $0.lift > 0 })
        let down = try #require(keys[up...].firstIndex { $0.lift == 0 })
        let off = ride.tick(keys[up - 1]), on = ride.tick(keys[down])
        #expect(on - off == 30, "the flight from tick \(off) to \(on)")
        #expect(keys[up..<down].allSatisfy { $0.lift > 0 } && keys[up - 1].lift == 0 && keys[down].lift == 0)
        #expect(!keys[down...].contains { $0.lift > 0 } && !keys[..<up].contains { $0.lift > 0 })
        let top = try #require(keys.map(\.lift).max())
        #expect(abs(top - 20) <= 1, "its top \(top)")
        for k in (off + 1)...on {
            let a = try #require(ride.placed(k - 1)), b = try #require(ride.placed(k))
            #expect(b[0] - a[0] == 1 && b[1] == a[1], "tick \(k): the ground from \(a) to \(b)")
        }
        #expect(keys.contains { ride.tick($0) == off + 10 && $0.frame == ManSki.air })
        #expect(keys.contains { ride.tick($0) == off + 20 && $0.frame == ManSki.airBack })
        let flight = keys[(up - 1)...down].map { ride.tick($0) }
        #expect(zip(flight, flight.dropFirst()).allSatisfy { $1 - $0 <= 4 }, "\(flight)")
        for k in ride.feet.indices {
            #expect(ride.placed(k) == ride.feet[k], "tick \(k)")
        }
    }

    /// Off an edge his height starts at the drop, as the ground under him falls by it on the tick he leaves.
    @Test func aDropFromAnEdgeStartsAtItsHeight() throws {
        let points = "[{at: [-200, 0]}, {at: [-190, 0], fly: {to: [-185, -75], ticks: 36, top: 4, drop: 75}}, {at: [-175, -80]}]"
        let ride = try carve(points: points, places: "{a: [-200, 0], b: [-185, -75], c: [-175, -80]}")
        let keys = ride.track.keys
        let up = try #require(keys.firstIndex { $0.lift > 0 })
        let off = ride.tick(keys[up - 1])
        #expect(ride.tick(keys[up]) == off + 1)
        #expect(abs(keys[up].lift - 75) <= 1, "his height on leaving \(keys[up].lift)")
        let edge = try #require(ride.placed(off)), first = try #require(ride.placed(off + 1))
        #expect(first[1] == edge[1] - 75 && first[0] == edge[0], "from \(edge) to \(first)")
        for k in ride.feet.indices {
            #expect(ride.placed(k) == ride.feet[k], "tick \(k)")
        }
        // A drop with no tick in the air over the fallen ground would be the ground jumping where he lands: the carve
        // says so and what to change.
        let refused = thrown(
            "const places = {a: [-200, 0], b: [-190, -75]}; for (const p in places) t.place(p, {x: -places[p][0], y: places[p][1], fromRight: true}); "
                + "t.carve(\"run\", {places, points: [{at: [-200, 0]}, {at: [-190, 0], fly: {to: [-190, -75], ticks: 1, top: 0, drop: 75}}], "
                + "table: cozy.headings(\"ski\"), pose: \"ski\", facingRight: true}); return finish();")
        #expect(refused?.contains("needs 2 ticks at least") == true, "\(refused ?? "no error")")
    }

    /// The carve passes through its points, and lies on its curve: on every tick the track's line is within ½ pt
    /// of the centripetal Catmull–Rom on the smaller axis of its span (spec, the tests: "banan ligger inom ½ pt från
    /// kurvan"), and his feet, that line rounded, within 1 pt; a `straight` stretch is on the line between its two
    /// points.
    @Test func aCarvePassesItsPoints() throws {
        let corners: [[Double]] = [[-200, 0], [-176, -40], [-204, -90], [-176, -140], [-204, -190], [-190, -230], [-250, -330]]
        let points = "[" + corners.enumerated().map { k, p in
            "{at: [\(Int(p[0])), \(Int(p[1]))]" + (k == 5 ? ", straight: true, mark: \"line\"" : k == 6 ? ", mark: \"end\"" : "") + "}"
        }.joined(separator: ", ") + "]"
        let ride = try carve(points: points)
        for corner in corners {
            #expect(ride.feet.indices.contains { k in
                let f = ride.lifted(k)
                return max(abs(Double(f[0]) - corner[0]), abs(Double(f[1]) - corner[1])) <= 1
            }, "no tick at \(corner)")
        }
        // Where the curve is on the other axis where it crosses `value` on `major`, nearest `other`.
        let curve = centripetalCurve(corners, straight: [5])
        func across(_ major: Int, _ value: Double, near other: Double) -> Double? {
            let minor = 1 - major
            return zip(curve, curve.dropFirst()).compactMap { p, q -> Double? in
                guard (p[major] - value) * (q[major] - value) <= 0, p[major] != q[major] else { return nil }
                return p[minor] + (q[minor] - p[minor]) * (value - p[major]) / (q[major] - p[major])
            }.min { abs($0 - other) < abs($1 - other) }
        }
        for k in ride.feet.indices {
            let (at, majors) = try #require(ride.line(k)), f = ride.lifted(k)
            let fits = majors.contains { major in
                let minor = 1 - major
                guard let curved = across(major, at[major], near: at[minor]) else { return false }
                return abs(at[minor] - curved) <= 0.5 + 1e-3 && abs(Double(f[minor]) - curved) <= 1 + 1e-3 && Double(f[major]) == at[major]
            }
            #expect(fits, "tick \(k): the track's line at \(at), his feet at \(f)")
        }
        let from = try #require(ride.marks["line"]), to = try #require(ride.marks["end"])
        let (p, q) = (corners[5], corners[6])
        for k in from...to {
            let f = ride.lifted(k)
            let off = abs((q[0] - p[0]) * (Double(f[1]) - p[1]) - (q[1] - p[1]) * (Double(f[0]) - p[0])) / hypot(q[0] - p[0], q[1] - p[1])
            #expect(off <= 1, "tick \(k) at \(f) is \(off) pt off the straight line")
        }
    }

    /// The S's points: three turns, the second round the middle point.
    private static let sPoints: [[Double]] = [[-200, 0], [-185, -60], [-215, -120], [-185, -180], [-200, -240]]
    private static var sPointsJS: String { "[" + sPoints.map { "{at: [\(Int($0[0])), \(Int($0[1]))]}" }.joined(separator: ", ") + "]" }
    private static let sPlaces = "{a: [-200, 0], b: [-200, -60], c: [-200, -120], d: [-200, -180], e: [-200, -240]}"

    /// On an S he leans into the second turn before he reaches it: the first drawing that leans the second turn's
    /// way comes at least `ahead` − 2 ticks before the tick where that turn is tightest.
    @Test func theLeanComesBeforeTheTurn() throws {
        let ahead = 24
        let ride = try carve(points: Self.sPointsJS, places: Self.sPlaces, options: "facingRight: true, hold: 3, ahead: \(ahead)")
        let curve = centripetalCurve(Self.sPoints)
        let bends = curvatures(curve)
        // The second turn: from the middle of the first stretch after the first turn to the middle of the next.
        let per = curve.count / (Self.sPoints.count - 1)
        let turn = (per * 3 / 2)..<(per * 5 / 2)
        let tightest = try #require(turn.max { abs(bends[$0]) < abs(bends[$1]) })
        let side = bends[tightest] > 0 ? 1 : -1
        let apex = curve[tightest]
        let apexTick = try #require(ride.feet.indices.min {
            hypot(Double(ride.lifted($0)[0]) - apex[0], Double(ride.lifted($0)[1]) - apex[1])
                < hypot(Double(ride.lifted($1)[0]) - apex[0], Double(ride.lifted($1)[1]) - apex[1])
        })
        let table = ManHeadings.table(.ski)
        let lean = { (k: Int) -> Int in ride.frame(k).flatMap { f in table.first { $0.frame == f }?.lean } ?? 0 }
        let lastOther = try #require((0..<apexTick).last { lean($0) * side < 0 }, "no lean into the first turn")
        let first = try #require((lastOther..<apexTick).first { lean($0) * side > 0 }, "no lean into the second turn before it")
        #expect(apexTick - first >= ahead - 2, "leans at tick \(first), the turn is tightest at \(apexTick)")
    }

    /// Facing left he leans into the same turns on screen: each tick's drawing is the mirrored entry (heading and lean
    /// negated) of the one he shows facing right.
    @Test func aCarveFacingLeftLeansIntoTheSameTurns() throws {
        let right = try carve(points: Self.sPointsJS, places: Self.sPlaces, options: "facingRight: true, hold: 3, ahead: 6")
        let left = try carve(points: Self.sPointsJS, places: Self.sPlaces, options: "facingRight: false, hold: 3, ahead: 6")
        let table = ManHeadings.table(.ski)
        #expect(left.feet == right.feet)
        var leaning = 0
        for k in right.feet.indices {
            let r = try #require(table.first { $0.frame == right.frame(k) }), l = try #require(table.first { $0.frame == left.frame(k) })
            #expect(l.heading == -r.heading && l.lean == -r.lean, "tick \(k): \(r) facing right, \(l) facing left")
            if r.lean != 0 { leaning += 1 }
        }
        #expect(leaning > 0)
    }

    /// The runs of one drawing in a carved ride, in order: the frame, its first tick and how many ticks it shows.
    private static func runs(_ ride: Carved) throws -> [(frame: Int, from: Int, ticks: Int)] {
        var out: [(frame: Int, from: Int, ticks: Int)] = []
        for k in ride.feet.indices {
            let frame = try #require(ride.frame(k))
            if let last = out.last, last.frame == frame { out[out.count - 1].ticks += 1 } else { out.append((frame, k, 1)) }
        }
        return out
    }

    /// A point that names a frame does not cut the drawing before it short (judge 1's tick 703, one tick of a drawing
    /// between two others before the tuck): every drawing of the table that gives way to a point's frame was shown at
    /// least its hold.
    @Test func aCarveKeepsTheDrawingBeforeAPointsFrameItsHold() throws {
        let points = "[{at: [-200, 0]}, {at: [-176, -40]}, {at: [-190, -110], lift: 4, frame: cozy.skiFrame.air}, "
            + "{at: [-176, -140]}, {at: [-204, -190]}, {at: [-190, -230]}]"
        let table = Set(ManHeadings.table(.ski).map(\.frame))
        for hold in [4, 6] {
            let ride = try carve(points: points, options: "facingRight: true, hold: \(hold), ahead: 6")
            let runs = try Self.runs(ride)
            let cut = zip(runs, runs.dropFirst()).filter { $0.0.from > 0 && table.contains($0.0.frame) && $0.1.frame == ManSki.air }
            #expect(cut.count == 1, "hold \(hold): \(cut.count) drawings of the table give way to the air")
            for (before, _) in cut {
                #expect(before.ticks >= hold, "hold \(hold): frame \(before.frame) shows \(before.ticks) ticks from \(before.from) before the air")
            }
        }
    }

    /// He never flickers back (spec 9b, "fladdrar aldrig tillbaka"; judge 1's 0 → lean → 0 at four ticks a beat): a
    /// drawing he has left comes again only `again` ticks later, 12 unless the theme says otherwise.
    @Test func aCarveDoesNotComeBackToADrawingItJustLeft() throws {
        for (options, again) in [("facingRight: true, hold: 4, ahead: 6", 12), ("facingRight: true, hold: 4, ahead: 6, again: 24", 24)] {
            let ride = try carve(options: options)
            let runs = try Self.runs(ride)
            #expect(runs.count > 8, "\(options): the slalom shows \(runs.count) drawings")
            var leftAt: [Int: Int] = [:]
            for run in runs {
                if let left = leftAt[run.frame] {
                    #expect(run.from - left >= again, "\(options): frame \(run.frame) again at tick \(run.from), left at \(left)")
                }
                leftAt[run.frame] = run.from + run.ticks
            }
        }
    }

    /// He leans into a turn and never out of it, and leans his deepest only in the ride's tightest turns (judge 1's
    /// tick 615, leaning out of the turn round the first cross, and his flashes of the deepest lean on a straight).
    /// Measured on the curve itself, v²κ a sample: where it bends one way over the ticks round a tick (the lean
    /// looks `ahead` on and is damped, so `ahead` and 8 ticks either side), the drawing he shows there, as the screen
    /// has it, does not lean the other way; and he shows two steps of lean only where the curve within those ticks
    /// bends at least half as hard as anywhere on the ride (judge 3's correction 1 let two steps begin at a little
    /// over half the peak, so that they last through a turn's middle; it was three quarters). Ridden on the theme's
    /// old zigzag facing left, as Mountain Hut rides it, and on a slalom whose second pair of turns is a little wider
    /// than its first.
    @Test func aCarveNeverLeansOutOfATurnNorDeeperThanItAsks() throws {
        let zigzag: [[Double]] = [
            [-235, 9], [-237, -8], [-236, -16], [-236, -26], [-230, -34], [-192, -54], [-183, -72], [-181, -92], [-183, -98],
            [-203, -118], [-204, -130], [-205, -146], [-190, -180],
        ]
        let wider: [[Double]] = [[-200, 0], [-182, -40], [-218, -90], [-192, -140], [-208, -190], [-200, -240]]
        let table = ManHeadings.table(.ski)
        for (corners, facingRight) in [(zigzag, false), (wider, true)] {
            let points = "[" + corners.map { "{at: [\(Int($0[0])), \(Int($0[1]))]}" }.joined(separator: ", ") + "]"
            let places = "{" + corners.enumerated().map { "p\($0.offset): [\(Int($0.element[0])), \(Int($0.element[1]))]" }
                .joined(separator: ", ") + "}"
            let ride = try carve(points: points, places: places, options: "facingRight: \(facingRight), hold: 4, ahead: 6")
            let curve = centripetalCurve(corners, samples: 400)
            let bends = zip(curve.indices, curvatures(curve)).map { i, bend -> Double in
                guard i > 0, i + 1 < curve.count else { return 0 }
                let dx = abs(curve[i + 1][0] - curve[i - 1][0]), dy = abs(curve[i + 1][1] - curve[i - 1][1])
                let v = hypot(dx, dy) / max(dx, dy)
                return v * v * bend
            }
            let tightest = bends.map(abs).max() ?? 0
            let sample = ride.feet.indices.map { k in
                let f = ride.lifted(k)
                return curve.indices.min { hypot(curve[$0][0] - Double(f[0]), curve[$0][1] - Double(f[1]))
                    < hypot(curve[$1][0] - Double(f[0]), curve[$1][1] - Double(f[1])) }!
            }
            var against: [Int] = [], deeper: [Int] = []
            for k in ride.feet.indices {
                guard let entry = table.first(where: { $0.frame == ride.frame(k) }), entry.lean != 0 else { continue }
                let lean = facingRight ? entry.lean : -entry.lean
                let around = bends[sample[max(0, k - 8)]...sample[min(ride.feet.count - 1, k + 6 + 8)]]
                let right = around.contains { $0 > 1e-9 }, left = around.contains { $0 < -1e-9 }
                if lean > 0 ? left && !right : right && !left { against.append(k) }
                if abs(lean) == 2, (around.map(abs).max() ?? 0) < 0.5 * tightest { deeper.append(k) }
            }
            #expect(against.isEmpty, "facing \(facingRight ? "right" : "left"): leans out of the turn at ticks \(against)")
            #expect(deeper.isEmpty, "facing \(facingRight ? "right" : "left"): two steps of lean in a wider turn at ticks \(deeper)")
        }
    }

    /// His lean comes and goes a step at a time (judge 2's correction 1: upright to two steps on one tick, and back,
    /// read as a twitch at the gate): on the slalom, from one tick to the next the drawing's lean changes by one step
    /// at most, and he still leans two steps in its turns.
    @Test func aCarvesLeanChangesAStepAtATime() throws {
        let ride = try carve()
        let table = ManHeadings.table(.ski)
        let leans = try ride.feet.indices.map { k -> Int in
            let frame = try #require(ride.frame(k))
            return table.first { $0.frame == frame }?.lean ?? 0
        }
        let jumps = leans.indices.dropFirst().filter { abs(leans[$0] - leans[$0 - 1]) > 1 }
        #expect(jumps.isEmpty, "the lean changes two steps at ticks \(jumps.map { "\($0): \(leans[$0 - 1]) to \(leans[$0])" })")
        #expect(leans.contains { abs($0) == 2 }, "he never leans two steps on the slalom")
    }

    /// He sets off from rest (judge 2's correction 4, the crest's lip: rounded, it is the ride's tightest turn): a turn
    /// in his first second, while he gathers speed, does not take the ride's deepest lean from the turns after it. A
    /// ride facing left that turns from level to down the slope within its first 20 ticks, then a slalom of wider
    /// turns, leans two steps in those turns.
    @Test func aTurnAsHeSetsOffLeavesTheDeepestLeanToTheTurnsAfter() throws {
        let corners = [[-170, 0], [-176, 0], [-184, -6], [-186, -20], [-160, -60], [-188, -110], [-160, -160], [-188, -210], [-174, -250]]
        let points = "[" + corners.map { "{at: [\($0[0]), \($0[1])]}" }.joined(separator: ", ") + "]"
        let places = "{" + corners.enumerated().map { "p\($0.offset): [\($0.element[0]), \($0.element[1])]" }.joined(separator: ", ") + "}"
        let ride = try carve(points: points, places: places, options: "facingRight: false, hold: 4, ahead: 6")
        let table = ManHeadings.table(.ski)
        // The slalom's turns: from the first tick below the point at [-186, -20].
        let from = try #require(ride.feet.indices.first { ride.lifted($0)[1] <= -20 })
        let deep = try (from..<ride.feet.count).filter { k in
            let frame = try #require(ride.frame(k))
            return table.first { $0.frame == frame }.map { abs($0.lean) == 2 } ?? false
        }
        #expect(!deep.isEmpty, "no two steps of lean in the slalom after the turn he sets off with")
    }

    /// A ride that needs more keys than a track holds fails the bake, naming t.carve and the keys it needed.
    @Test func aCarveOverTheCapFailsClearly() throws {
        let message = try #require(thrown("""
            const points = [], places = {};
            for (let k = 0; k < 60; k++) points.push({at: [k % 2 ? -170 : -210, -40 * k]});
            for (let k = 0; k < 25; k++) places["p" + k] = [-190, -100 * k];
            places.p0 = [-210, 0];
            t.carve("run", {places, points, table: cozy.headings("ski"), pose: "ski", t0: 0, facingRight: true, hold: 3, ahead: 6});
            return {};
            """))
        #expect(message.contains("t.carve(\"run\")"), "\(message)")
        let needed = try #require(message.components(separatedBy: " keys").first?.split(separator: " ").last.flatMap { Int($0) }, "\(message)")
        #expect(needed > 128, "\(message)")
    }

    /// Fewer than two points, two in a row on one spot, and a key with no place within reach each fail the bake with
    /// a sentence that names t.carve.
    @Test func aCarveOfTooFewOrRepeatedPointsFailsClearly() throws {
        func refused(_ points: String, places: String = slalomPlaces) -> String {
            thrown("t.carve(\"run\", {places: \(places), points: \(points), table: cozy.headings(\"ski\"), pose: \"ski\", t0: 0, "
                + "facingRight: true, hold: 3, ahead: 6}); return {};") ?? "no error"
        }
        let one = refused("[{at: [-200, 0]}]")
        #expect(one.contains("t.carve(\"run\")") && one.contains("points"), "\(one)")
        let twice = refused("[{at: [-200, 0]}, {at: [-190, -40]}, {at: [-190, -40]}, {at: [-200, -80]}]")
        #expect(twice.contains("t.carve(\"run\")") && twice.contains("points 1 and 2"), "\(twice)")
        let lifted = refused("[{at: [-200, 0]}, {at: [-190, -40]}, {at: [-190, -44], lift: 4}, {at: [-200, -80]}]")
        #expect(lifted.contains("points 1 and 2"), "\(lifted)")
        let far = refused("[{at: [-200, 0]}, {at: [-200, -200]}]", places: "{a: [-200, 0]}")
        #expect(far.contains("t.carve(\"run\")") && far.contains("no place"), "\(far)")
        // A ride begins at its first key's place, so a first point beside a place is refused here, naming the carve,
        // not later by the reader.
        let beside = refused("[{at: [-198, 0]}, {at: [-200, -60]}]", places: "{a: [-200, 0], b: [-200, -60]}")
        #expect(beside.contains("t.carve(\"run\")") && beside.contains("first point"), "\(beside)")
        // The reader takes a first key within a pixel of its place, so the carve does too; a first point lifted off
        // the snow is refused for its lift, not for its place.
        let near = refused("[{at: [-199, 0]}, {at: [-200, -60]}]", places: "{a: [-200, 0], b: [-200, -60]}")
        #expect(!near.contains("first point"), "\(near)")
        let lifted0 = refused("[{at: [-200, 0], lift: 4}, {at: [-200, -60]}]", places: "{a: [-200, 0], b: [-200, -60]}")
        #expect(lifted0.contains("t.carve(\"run\")") && lifted0.contains("lift"), "\(lifted0)")
    }

    /// t.arc gives a key a tick, no step over 12 pt, and fails when the seconds are too short for the distance.
    @Test func anArcKeepsToTwelvePointsATick() throws {
        func steps(_ call: String) throws -> [[Double]] {
            let json = try run("return {keys: t.arc(\(call))};")
            let keys = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])["keys"] as? [[String: Any]]
            let list = try #require(keys)
            #expect(list.count > 1)
            var result: [[Double]] = []
            for (before, after) in zip(list, list.dropFirst()) {
                let dx = (after["dx"] as! Double) - (before["dx"] as! Double), dy = (after["dy"] as! Double) - (before["dy"] as! Double)
                result.append([dx, dy])
            }
            return result
        }
        // 53 pt leaving needs 7 ticks; the keys end where it was told to.
        let rise = try steps("{from: [53, 0], to: [0, 0], seconds: 7 / 24, facingRight: false}")
        #expect(rise.count == 7)
        #expect(rise.allSatisfy { hypot($0[0], $0[1]) <= 12 + 1e-9 })
        #expect(rise.map { $0[0] }.reduce(0, +) == -53)
        #expect(rise.first![0] < rise.last![0] * -1 + 12 && abs(rise.first![0]) > abs(rise.last![0]))
        let tooShort = thrown(#"t.arc({from: [53, 0], to: [0, 0], seconds: 6 / 24, facingRight: false}); return {};"#)
        #expect(tooShort?.contains("needs at least 7 ticks") == true, "\(tooShort ?? "no error")")
        // 38 pt falling from rest needs 6.
        let fall = try steps(#"{from: [0, -38], to: [0, 0], seconds: 6 / 24, ease: "in", facingRight: true}"#)
        #expect(fall.count == 6)
        #expect(fall.allSatisfy { hypot($0[0], $0[1]) <= 12 + 1e-9 })
        #expect(abs(fall.first![1]) < abs(fall.last![1]))
        let late = thrown(#"t.arc({from: [0, -38], to: [0, 0], seconds: 5 / 24, ease: "in", facingRight: true}); return {};"#)
        #expect(late?.contains("needs at least 6 ticks") == true, "\(late ?? "no error")")
        // A slanted arc keeps to 12 as the rounded keys have it, and the keys hold the pose.
        let slanted = try steps("{from: [30, -30], to: [0, 0], seconds: 6 / 24, pose: \"walk\", facingRight: false, t0: 2 / 24}")
        #expect(slanted.allSatisfy { hypot($0[0], $0[1]) <= 12 + 1e-9 })
        let off = thrown(#"t.arc({from: [1.5, 0], to: [0, 0], seconds: 0.25, facingRight: false}); return {};"#)
        #expect(off?.contains("whole number") == true, "\(off ?? "no error")")
    }

    // MARK: The alarm's script

    /// The steps of `launch`, the alarm's script in `alarmTheme`: he readies `prep` at `home`, lights it on step 2,
    /// holds it on step 3, lets `risen` go on step 4 and goes back on step 5. The round, the steps before `back`, is
    /// 10 s.
    static let launchSteps = [
        #"{seconds: 1, place: "home", show: ["prep"]}"#,
        #"{seconds: 2}"#,
        #"{seconds: 1, alarm: "lit"}"#,
        #"{seconds: 4, alarm: "held"}"#,
        #"{seconds: 2, hide: ["prep"], show: ["risen"]}"#,
        #"{seconds: 1, pose: "light", alarm: "back"}"#,
    ]

    /// A theme whose alarm names `launch` (or `name`) for a question and for done: `prep` stands at home, `risen`
    /// runs its course on a track `course` seconds long (or where `risen` says). `extra` is more of the theme,
    /// `options` the script's, `prep` more of prep's keys.
    static func alarmTheme(
        steps: [String] = launchSteps, name: String = "launch", options: String = "", extra: String = "",
        alarm: String? = nil, course: Double = 25, beam: String = "", prep: String = "",
        risen: String = #"track: "rise""#
    ) -> String {
        let alarm = alarm ?? #"asking: "\#(name)", done: "\#(name)""#
        let options = options.isEmpty ? "" : ", " + options
        return #"""
            t.flipbook("b", "land", 4, 4, 1, (k, f) => f.fill(1), {fps: 1});
            t.track("rise", \#(course + 1), [{t: 0, place: "home"}, {t: \#(course), place: "home"}]);
            t.layer({name: "p", kind: "sprites", cadence: 1, items: [{id: "prep", sprite: "b", hidden: true, at: "home"\#(prep)}, {id: "risen", sprite: "b", hidden: true, \#(risen), runsItsCourse: true}]});
            t.script("\#(name)", [\#(steps.joined(separator: ", "))]\#(options));
            \#(extra)
            t.rim([[0, 1]]);
            t.place("home", {x: 0, y: 0});
            t.layer({name: "beam", kind: "beam", cadence: 1\#(beam.isEmpty ? "" : ", params: " + beam)});
            t.layer({name: "man", kind: "man", cadence: 1});
            t.alarm({place: "home", pose: "lantern", beamLayer: "beam", \#(alarm)});
            return t.doc();
            """#
    }

    /// `launchSteps` with step `k` replaced.
    static func launch(_ k: Int, _ step: String) -> [String] {
        var steps = launchSteps
        steps[k] = step
        return steps
    }

    /// The reader's errors for what cozy.js bakes of `theme`, or cozy.js's own when it refuses the theme.
    static func alarmErrors(_ theme: String) -> [SceneDocError] {
        do {
            return SceneDocReader.readAll(Data(try run(theme).utf8)).errors
        } catch {
            return [SceneDocError(path: "cozy.js", message: "\(error)")]
        }
    }

    /// Whether the reader refuses `theme` at `path` with words that contain `words`.
    static func refuses(_ theme: String, at path: String, saying words: String) -> Bool {
        alarmErrors(theme).contains { $0.path == path && $0.message.contains(words) }
    }

    /// A schedule's kind `g`, for a script that is started by its events.
    static let gust = #"t.schedule("g", {salt: 1, slotSeconds: 600, chance: 1, seconds: 30, when: {}});"#

    /// An alarm names a script for a question and one for done, and its steps carry their marks through the bake.
    @Test func anAlarmNamesItsScripts() throws {
        let doc = try SceneDocReader.read(Data(try run(Self.alarmTheme()).utf8)).get()
        #expect(doc.alarm.asking == "launch" && doc.alarm.done == "launch")
        #expect(doc.alarmScript(.asking) == "launch" && doc.alarmScript(.done) == "launch" && doc.alarmScript(.none) == nil)
        let marks = try #require(doc.scripts["launch"]?.alarmMarks)
        #expect(marks.lit == 2 && marks.held == 3 && marks.back == 5, "\(marks)")
        // A name that is no script of the theme's: cozy.js refuses it, and so does the reader.
        let said = thrown(Self.alarmTheme(alarm: #"asking: "nowhere""#))
        #expect(said?.contains(#"names no script "nowhere""#) == true, "\(said ?? "no error")")
        var missing = doc
        missing.alarm.asking = "nowhere"
        #expect(Self.readErrors(missing).contains { $0.path == "alarm.asking" && $0.message.contains("no script") }, "\(Self.readErrors(missing))")
    }

    /// The alarm alone starts its script: one a schedule, a tenth or a key would start too, one that waits, and
    /// the grill, which the signals start, are refused at the alarm.
    @Test func anAlarmsScriptIsStartedByTheAlarmAlone() throws {
        let key = #"t.track("day", 10, [{t: 0, place: "home", script: "launch"}]); t.routine([{name: "day", when: ["always"], track: "day"}]);"#
        let cases: [(String, String, String)] = [
            ("a schedule", Self.alarmTheme(options: #"{schedules: ["g"]}"#, extra: Self.gust), "schedule"),
            ("a tenth", Self.alarmTheme(options: #"{starts: "tenth"}"#), "tenth"),
            ("waits", Self.alarmTheme(options: "{waits: true}"), "wait"),
            ("a key", Self.alarmTheme(extra: key), "key"),
            ("grill", Self.alarmTheme(name: "grill"), "signals"),
        ]
        for (what, theme, words) in cases {
            #expect(Self.refuses(theme, at: "alarm.asking", saying: words), "\(what): \(Self.alarmErrors(theme))")
        }
    }

    /// The alarm's script marks one step lit, one held and one back, in that order, after its first step, with back
    /// its last.
    @Test func anAlarmsScriptHasItsThreeMarksInOrder() throws {
        var heldTwice = Self.launchSteps
        heldTwice[1] = #"{seconds: 2, alarm: "held"}"#
        var backFirst = Self.launchSteps
        backFirst[3] = #"{seconds: 4, alarm: "back"}"#
        backFirst[5] = #"{seconds: 1, pose: "light", alarm: "held"}"#
        var litFirst = Self.launch(0, #"{seconds: 1, place: "home", show: ["prep"], alarm: "lit"}"#)
        litFirst[2] = #"{seconds: 1}"#
        let cases: [(String, [String], String)] = [
            ("no lit", Self.launch(2, "{seconds: 1}"), "0 lit"),
            ("two held", heldTwice, "2 held"),
            ("back before held", backFirst, "later"),
            ("lit on the first step", litFirst, "after its first"),
            ("a step after back", Self.launchSteps + ["{seconds: 1}"], "last"),
        ]
        for (what, steps, words) in cases {
            let theme = Self.alarmTheme(steps: steps)
            #expect(Self.refuses(theme, at: "alarm.asking", saying: words), "\(what): \(Self.alarmErrors(theme))")
        }
    }

    /// The alarm's script begins at the alarm's place and stays there in sight, on its feet.
    @Test func anAlarmsScriptStaysAtTheAlarmsPlace() throws {
        let pier = #"t.place("pier", {x: 20, y: 0}); t.path("home", "pier", "walk"); t.track("wave", 4, [{t: 0, place: "home"}, {t: 2, place: "home"}]);"#
        let cases: [(String, [String], String, String)] = [
            ("another place", Self.launch(1, #"{seconds: 2, place: "pier"}"#), "steps[1].place", "alarm's place"),
            ("no first place", Self.launch(0, #"{seconds: 1, show: ["prep"]}"#), "steps[0].place", "first step"),
            ("hidden", Self.launch(1, "{seconds: 2, hidden: true}"), "steps[1].hidden", "sight"),
            ("a lift", Self.launch(1, "{seconds: 2, lift: {from: 0, to: 4}}"), "steps[1].lift", "lifts"),
            ("a ride", Self.launch(1, #"{seconds: 2, ride: "wave"}"#), "steps[1].ride", "rides"),
        ]
        for (what, steps, path, words) in cases {
            let theme = Self.alarmTheme(steps: steps, extra: pier)
            #expect(Self.refuses(theme, at: "scripts.launch.\(path)", saying: words), "\(what): \(Self.alarmErrors(theme))")
        }
    }

    /// Once the wait is over the alarm's script ends shortly: its way back, in a pose, showing nothing, and the end
    /// after the lighting, held passed over, each within its cap.
    @Test func anAlarmsEndsAreShort() throws {
        let back = SceneDocReader.Caps.alarmBack + 0.5
        let longBack = Self.alarmTheme(steps: Self.launch(5, #"{seconds: \#(back), pose: "light", alarm: "back"}"#))
        #expect(Self.refuses(longBack, at: "scripts.launch.steps[5].seconds", saying: "way back"), "\(Self.alarmErrors(longBack))")
        // Lit 1 s and the let-go step: a second over the lit end's cap. The way back is not counted in it, so a lit
        // end at the cap with its back step on top is sound.
        let letGo = { (seconds: Double) in
            Self.alarmTheme(steps: Self.launch(4, #"{seconds: \#(seconds), hide: ["prep"], show: ["risen"]}"#))
        }
        let longEnd = letGo(SceneDocReader.Caps.alarmLitEnd)
        #expect(Self.refuses(longEnd, at: "scripts.launch.steps", saying: "after the lighting"), "\(Self.alarmErrors(longEnd))")
        let fullEnd = letGo(SceneDocReader.Caps.alarmLitEnd - 1)
        #expect(Self.alarmErrors(fullEnd).isEmpty, "\(Self.alarmErrors(fullEnd))")
        let noPose = Self.alarmTheme(steps: Self.launch(5, #"{seconds: 1, alarm: "back"}"#))
        #expect(Self.refuses(noPose, at: "scripts.launch.steps[5].pose", saying: "pose"), "\(Self.alarmErrors(noPose))")
        let showing = Self.alarmTheme(steps: Self.launch(5, #"{seconds: 1, pose: "light", alarm: "back", show: ["prep"]}"#))
        #expect(Self.refuses(showing, at: "scripts.launch.steps[5].show", saying: "way back"), "\(Self.alarmErrors(showing))")
    }

    /// What the alarm's script shows and hides is its own: a script the alarm does not name may not show it too.
    @Test func whatAnAlarmsScriptShowsIsItsOwn() throws {
        let theme = Self.alarmTheme(extra: Self.gust + #" t.script("gust", [{seconds: 2, show: ["prep"]}], {schedules: ["g"]});"#)
        #expect(Self.refuses(theme, at: "scripts.launch.steps[0].show[0]", saying: "its own"), "\(Self.alarmErrors(theme))")
    }

    /// A thing that runs its course is let go after the lighting: shown before it, it would start a course at every
    /// update while the light stands before him.
    @Test func aThingAloftIsLetGoAfterTheLighting() throws {
        let theme = Self.alarmTheme(steps: Self.launch(1, #"{seconds: 2, show: ["risen"]}"#))
        #expect(Self.refuses(theme, at: "scripts.launch.steps[1].show[0]", saying: "after the lighting"), "\(Self.alarmErrors(theme))")
    }

    /// A thing the question's script lets go is up no longer than `Caps.aloft` rounds, so no more than that many are
    /// aloft at once.
    @Test func noMoreThingsAloftThanTheCap() throws {
        let round = 10.0
        let theme = Self.alarmTheme(course: (Double(SceneDocReader.Caps.aloft) + 0.5) * round)
        #expect(Self.refuses(theme, at: "scripts.launch.steps[4].show[0]", saying: "rounds"), "\(Self.alarmErrors(theme))")
    }

    /// The alarm's script needs his hands: cozy.js refuses a step of it that carries, naming the step, as the reader
    /// does.
    @Test func anAlarmsScriptCarriesNothing() throws {
        for carry in [#""skis""#, #"["box"]"#] {
            let theme = Self.alarmTheme(
                steps: Self.launch(1, #"{seconds: 2, carry: \#(carry)}"#),
                extra: #"t.plate("box", "land", 8, 8).box(0, 0, 8, 8, 1); t.carried("box", {plate: "box", held: "arms", grip: {x: 0, y: 0}});"#)
            let said = thrown(theme)
            #expect(
                said?.contains(#"script "launch": the alarm's script needs his hands, and step 1 carries"#) == true, "\(carry): \(said ?? "no error")")
        }
    }

    /// A step's alarm mark is for a script the alarm names: on any other it would mean nothing.
    @Test func anAlarmMarkIsForAnAlarmsScript() throws {
        let theme = Self.alarmTheme(extra: Self.gust + #" t.script("gust", [{seconds: 2, alarm: "lit"}], {schedules: ["g"]});"#)
        #expect(Self.refuses(theme, at: "scripts.gust.steps[0].alarm", saying: "alarm mark"), "\(Self.alarmErrors(theme))")
    }

    /// The palettes for done and urgent, as many colours as `land`'s, and `few`, with fewer.
    static let alarmPalettes = #"""
        t.palette("landDone", [[0, ["#20c040", "#30d050"]]]); t.palette("landUrgent", [[0, ["#ff2010", "#ff4020"]]]);
        t.palette("few", [[0, ["#ffffff"]]]);
        """#

    /// A thing in the alarm's light names a palette for done and one for urgent, which bake with it; the reader holds
    /// them to palettes of the theme's with the sprite's colours, and the thing to one an alarm's script shows,
    /// hidden, one drawing in a sprites layer.
    @Test func anAlarmsLightNamesAPaletteForEachState() throws {
        let theme = Self.alarmTheme(extra: Self.alarmPalettes, prep: #", alarmLight: {done: "landDone", urgent: "landUrgent"}"#)
        let doc = try SceneDocReader.read(Data(try run(theme).utf8)).get()
        let lit = AlarmPalettes(done: "landDone", urgent: "landUrgent")
        #expect(doc.layers[0].items[0].alarmLight == lit)
        let path = "layers[0].items[0].alarmLight"
        var nowhere = doc
        nowhere.layers[0].items[0].alarmLight?.done = "nowhere"
        #expect(Self.readErrors(nowhere).contains { $0.path == "\(path).done" && $0.message.contains("no palette") }, "\(Self.readErrors(nowhere))")
        var few = doc
        few.layers[0].items[0].alarmLight?.urgent = "few"
        #expect(Self.readErrors(few).contains { $0.path == "\(path).urgent" && $0.message.contains("colours") }, "\(Self.readErrors(few))")
        var unshown = doc
        unshown.scripts["launch"]?.steps[0].show = []
        #expect(Self.readErrors(unshown).contains { $0.path == path && $0.message.contains("script the alarm names") }, "\(Self.readErrors(unshown))")
        var scheduled = doc
        scheduled.layers[0].items[0].schedule = "g"
        #expect(Self.readErrors(scheduled).contains { $0.path == path && $0.message.contains("schedule") }, "\(Self.readErrors(scheduled))")
        // Urgent comes in and pulses a tick at a time: its layer, here one of its own, is drawn every tick.
        var slow = doc
        let lamp = slow.layers[0].items.removeFirst()
        slow.layers.append(LayerDoc(name: "lamp", kind: .sprites, cadence: 24, items: [lamp]))
        let lampPath = "layers[\(slow.layers.count - 1)].cadence"
        #expect(
            Self.readErrors(slow).contains { $0.path == lampPath && $0.message.contains("alarm's light") },
            "\(Self.readErrors(slow))")
        // A plate has no flipbook's palette to change.
        let plated = Self.alarmTheme(
            steps: Self.launch(0, #"{seconds: 1, place: "home", show: ["prep", "card"]}"#),
            extra: Self.alarmPalettes + #"""
                const p = t.plate("card", "land", 4, 4); p.box(0, 0, 4, 4, 1);
                t.layer({name: "cards", kind: "plates", cadence: 0, items: [{id: "card", plate: "card", hidden: true, at: "home"}]});
                """#)
        var plate = try SceneDocReader.read(Data(try run(plated).utf8)).get()
        plate.layers[1].items[0].alarmLight = lit
        #expect(
            Self.readErrors(plate).contains { $0.path == "layers[1].items[0].alarmLight" && $0.message.contains("sprites item") },
            "\(Self.readErrors(plate))")
    }

    /// A thing the alarm's script lets go may take its tracks in turn, so the things up at once drift their own ways:
    /// two or more instead of one track, ending together, on a thing that runs its course which an alarm's script
    /// shows.
    @Test func aThingLetGoCanTakeItsTracksInTurn() throws {
        let ups = #"t.track("up", 26, [{t: 0, place: "home"}, {t: 25, place: "home"}]); t.track("up2", 26, [{t: 0, place: "home"}, {t: 25, place: "home"}]); t.track("up3", 26, [{t: 0, place: "home"}, {t: 20, place: "home"}]);"#
        let doc = try SceneDocReader.read(Data(try run(Self.alarmTheme(extra: ups, risen: #"tracks: ["up", "up2"]"#)).utf8)).get()
        #expect(doc.layers[0].items[1].tracks == ["up", "up2"] && doc.layers[0].items[1].track == nil)
        #expect(doc.courseLength(of: doc.layers[0].items[1]) == 25)
        let path = "layers[0].items[1].tracks"
        var both = doc
        both.layers[0].items[1].track = "up"
        #expect(Self.readErrors(both).contains { $0.path == path && $0.message.contains("instead of a track") }, "\(Self.readErrors(both))")
        var one = doc
        one.layers[0].items[1].tracks = ["up"]
        #expect(Self.readErrors(one).contains { $0.path == path && $0.message.contains("2...\(SceneDocReader.Caps.aloft)") }, "\(Self.readErrors(one))")
        var uneven = doc
        uneven.layers[0].items[1].tracks = ["up", "up3"]
        #expect(Self.readErrors(uneven).contains { $0.path == path && $0.message.contains("end together") }, "\(Self.readErrors(uneven))")
        var unshown = doc
        unshown.scripts["launch"]?.steps[4].show = []
        #expect(Self.readErrors(unshown).contains { $0.path == path && $0.message.contains("alarm names") }, "\(Self.readErrors(unshown))")
    }

    /// A beam with neither ray nor lamp draws nothing, which only an alarm with a script has use for: its own things
    /// are the light. Without one cozy.js refuses it, and so does the reader.
    @Test func aBeamWithoutALampIsForAnAlarmWithAScript() throws {
        var doc = try SceneDocReader.read(Data(try run(Self.alarmTheme(beam: "{ray: false}")).utf8)).get()
        #expect(doc.layers[1].params == .beam(BeamParams(ray: false)))
        let said = thrown(Self.alarmTheme(alarm: #"asking: undefined"#, beam: "{ray: false}"))
        #expect(said?.contains("no ray") == true && said?.contains("lamp") == true, "\(said ?? "no error")")
        // A state with no script of its own is lit by the beam alone (the bug the branch's review found: done had no
        // light at all), so a script for the question only still needs the lamp.
        let one = thrown(Self.alarmTheme(alarm: #"asking: "launch""#, beam: "{ray: false}"))
        #expect(one?.contains("no ray") == true && one?.contains("lamp") == true, "\(one ?? "no error")")
        doc.alarm.done = nil
        #expect(Self.readErrors(doc).contains { $0.path == "layers[1].params.ray" && $0.message.contains("lamp") }, "\(Self.readErrors(doc))")
        doc.alarm.asking = nil
        #expect(Self.readErrors(doc).contains { $0.path == "layers[1].params.ray" && $0.message.contains("lamp") }, "\(Self.readErrors(doc))")
    }

    /// A lights layer over `alarmTheme`'s things whose one light is `light`, and a plain `lamp` that stands at home.
    static func lightOn(_ light: String) -> String {
        #"""
        t.layer({name: "lamps", kind: "sprites", cadence: 1, items: [{id: "lamp", sprite: "b", at: "home"}]});
        t.layer({name: "lights", kind: "lights", cadence: 1, params: {lights: [\#(light)]}});
        """#
    }

    /// A soft light stands at a place or on a hidden thing an alarm's script shows, at a point of its box or its
    /// middle; it bakes with `on`, `x` and `y` and no `at`. What the reader refuses of it, cozy.js refuses at the bake:
    /// both or neither of `at` and `on`, a thing that is no hidden item of the theme's, half a point, an end on a thing
    /// with no course, no colour on a plain thing, a colour on the alarm's light, and a condition.
    @Test func aLightStandsAtAPlaceOrOnAThing() throws {
        let given = ##"{on: "prep", x: 2, y: 3, color: "#ffffff", radius: 12, strength: 0.4}"##
        let baked = try run(Self.alarmTheme(extra: Self.lightOn(given)))
        let doc = try SceneDocReader.read(Data(baked.utf8)).get()
        let lights = try #require(doc.layers.firstIndex { $0.name == "lights" })
        #expect(
            doc.layers[lights].params
                == .lights(LightsParams(lights: [
                    LightSpot(color: "#ffffff", radius: 12, strength: 0.4, on: "prep", x: 2, y: 3)
                ])))
        let json = try #require(try JSONSerialization.jsonObject(with: Data(baked.utf8)) as? [String: Any])
        let layers = try #require(json["layers"] as? [[String: Any]])
        let spot = try #require(((layers[lights]["params"] as? [String: Any])?["lights"] as? [[String: Any]])?.first)
        #expect(Set(spot.keys) == ["on", "x", "y", "color", "radius", "strength"], "\(spot.keys)")

        let path = "layers[\(lights)].params.lights[0]"
        let marked = #", alarmLight: {done: "landDone", urgent: "landUrgent"}"#
        let cases: [(String, String, String, String, (inout LightSpot) -> Void)] = [
            ("both", ##"{at: "home", on: "prep", color: "#ffffff", radius: 12, strength: 0.4}"##, "on",
                "exactly one of at and on", { $0.at = "home" }),
            ("neither", ##"{color: "#ffffff", radius: 12, strength: 0.4}"##, "at", "exactly one of at and on",
                { $0.on = nil; $0.x = nil; $0.y = nil }),
            ("no such thing", ##"{on: "nowhere", color: "#ffffff", radius: 12, strength: 0.4}"##, "on",
                "names no item", { $0.on = "nowhere" }),
            ("not hidden", ##"{on: "lamp", color: "#ffffff", radius: 12, strength: 0.4}"##, "on", "hidden",
                { $0.on = "lamp"; $0.x = nil; $0.y = nil }),
            ("x alone", ##"{on: "prep", x: 2, color: "#ffffff", radius: 12, strength: 0.4}"##, "y", "both or neither",
                { $0.y = nil }),
            ("an end with no course", ##"{on: "prep", end: 0.2, color: "#ffffff", radius: 12, strength: 0.4}"##, "end",
                "runs its course", { $0.end = 0.2 }),
            ("no colour", ##"{on: "prep", radius: 12, strength: 0.4}"##, "color", "colour", { $0.color = nil }),
            ("a condition", ##"{on: "prep", color: "#ffffff", radius: 12, strength: 0.4, when: ["dark"]}"##, "when",
                "showing is its condition", { $0.when = StateCondition(all: ["dark"]) }),
        ]
        for (what, light, key, words, change) in cases {
            let said = thrown(Self.alarmTheme(extra: Self.lightOn(light))) ?? "no error"
            #expect(said.contains(words), "cozy.js, \(what): \(said)")
            var changed = doc
            guard case .lights(var params)? = changed.layers[lights].params else { continue }
            change(&params.lights[0])
            changed.layers[lights].params = .lights(params)
            #expect(
                Self.readErrors(changed).contains { $0.path == "\(path).\(key)" && $0.message.contains(words) },
                "the reader, \(what): \(Self.readErrors(changed))")
        }

        // A light on a thing keeps up with it: its layer is drawn every tick.
        let slow = thrown(Self.alarmTheme(extra: Self.lightOn(given).replacingOccurrences(of: "cadence: 1, params", with: "cadence: 2, params"))) ?? "no error"
        #expect(slow.contains("with a light on a thing is drawn every tick"), "cozy.js, cadence 2: \(slow)")
        var everyOther = doc
        everyOther.layers[lights].cadence = 2
        #expect(
            Self.readErrors(everyOther).contains {
                $0.path == "layers[\(lights)].cadence" && $0.message.contains("with a light on a thing is drawn every tick")
            },
            "the reader, cadence 2: \(Self.readErrors(everyOther))")

        // On the alarm's light its colour is the alarm's: given one, it is refused; without, it bakes.
        let coloured = Self.alarmTheme(extra: Self.alarmPalettes + Self.lightOn(given), prep: marked)
        let said = thrown(coloured) ?? "no error"
        #expect(said.contains("its colour is the alarm's"), "cozy.js: \(said)")
        let alarms = Self.alarmTheme(
            extra: Self.alarmPalettes + Self.lightOn(##"{on: "prep", radius: 12, strength: 0.4}"##), prep: marked)
        var lit = try SceneDocReader.read(Data(try run(alarms).utf8)).get()
        guard case .lights(var params)? = lit.layers[lights].params else { Issue.record("no lights"); return }
        params.lights[0].color = "#ffffff"
        lit.layers[lights].params = .lights(params)
        #expect(
            Self.readErrors(lit).contains { $0.path == "\(path).color" && $0.message.contains("its colour is the alarm's") },
            "the reader: \(Self.readErrors(lit))")
    }
}
