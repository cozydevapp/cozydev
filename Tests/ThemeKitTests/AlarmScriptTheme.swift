import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A small theme whose alarm names a script, written against cozy.js: the routine and the alarm at `home`; `launch`,
/// the alarm's script for a question and for done, readies `prep` (the lantern folded), lights it as `full` (16 × 16
/// lit pixels), holds it and lets `risen` go up its 25 s track, then goes back; the three of them in the alarm's light,
/// drawn in `glow` while asking, `glowDone` once done and `glowUrgent` when urgent. A `post` as large as the lantern
/// stands in the lanterns' layer, never in the alarm's light, so a rule that sums the whole layer would see more than
/// the lights. A soft light rides on `risen`. The beam layer holds the alarm's colours and draws nothing.
enum AlarmScriptTheme {
    /// The theme's folder, its routine at the alarm's place.
    static var files: [String: String] { files(away: 0) }

    /// The theme's folder with its routine at `far`, `away` points left of the alarm's place along a walked path; at
    /// the alarm's place itself when `away` is 0. With `nest`, a hammock 100 points left of the alarm's place: its
    /// `foot` walked to from `home`, and the `nest` reached from it by a passage that plays `lieDown` (1 s) in, `getUp`
    /// out and `rollOut` out at a question; the routine has him at `home` in the wet and lying in the nest otherwise.
    static func files(away: Int, nest: Bool = false) -> [String: String] {
        var far = away > 0
            ? #"t.place("far", {x: \#(160 + away), y: 0, fromRight: true}); t.path("far", "home", "walk");"#
            : ""
        var routine = away > 0 ? #"{name: "day", when: ["always"], place: "far"}"# : #"{name: "day", when: ["always"], place: "home"}"#
        if nest {
            far += #"""
                t.place("foot", {x: 260, y: 0, fromRight: true});
                t.place("nest", {x: 260, y: 0, fromRight: true});
                t.path("home", "foot", "walk");
                t.path("foot", "nest", "script", {into: "lieDown", out: "getUp", outQuick: "rollOut"});
                t.script("lieDown", [{seconds: 0.5, pose: "sit"}, {seconds: 0.5, pose: "lie"}]);
                t.script("getUp", [{seconds: 0.5, pose: "sit"}, {seconds: 0.5, pose: "stand"}]);
                t.script("rollOut", [{seconds: 0.25, pose: "stand"}]);
                """#
            routine = #"{name: "rain", when: ["wet"], place: "home"}, {name: "rest", when: ["always"], place: "nest", pose: "lie"}"#
        }
        let theme = #"""
            function generate(input) {
              const t = cozy.theme({
                name: "alarmscript", title: "Alarm script", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4,
              });
              t.rim([[-6, 0.9], [15, 0.9]]);
              t.palette("glow", [[0, ["#ff8a2a", "#ffd27a"]]]);
              t.palette("glowDone", [[0, ["#f4f0e0", "#ffffff"]]]);
              t.palette("glowUrgent", [[0, ["#e8241c", "#ff6a50"]]]);
              t.palette("birch", [[0, ["#f0ece0", "#d8d0c0"]]]);

              t.flipbook("folded", "glow", 16, 8, 1, (k, f) => f.box(0, 0, 16, 8, 1), {fps: 1});
              t.flipbook("lantern", "glow", 16, 16, 1, (k, f) => { f.fill(1); f.box(5, 5, 6, 6, 2); }, {fps: 1});
              t.flipbook("post", "birch", 16, 16, 1, (k, f) => f.fill(1), {fps: 1});

              t.place("home", {x: 160, y: 0, fromRight: true});
              t.place("lamp", {x: 130, y: 40, fromRight: true});
              t.place("stake", {x: 60, y: 40, fromRight: true});
              t.place("high", {x: 110, y: 220, fromRight: true});
              \#(far)
              t.track("rise", 51, [{t: 0, place: "lamp"}, {t: 25, place: "high"}]);

              t.script("launch", [
                {seconds: 1, place: "home", pose: "light", show: ["prep"]},
                {seconds: 2, pose: "hold"},
                {seconds: 1, pose: "lantern", hide: ["prep"], show: ["full"], alarm: "lit"},
                {seconds: 4, pose: "lantern", alarm: "held"},
                {seconds: 2, pose: "look", hide: ["full"], show: ["risen"]},
                {seconds: 1, pose: "light", alarm: "back"},
              ]);
              t.routine([\#(routine)]);

              const lit = {done: "glowDone", urgent: "glowUrgent"};
              t.layer({name: "sky", kind: "sky", cadence: 240});
              t.layer({name: "beam", kind: "beam", cadence: 1, params: {ray: false}});
              t.layer({name: "man", kind: "man", cadence: 1});
              t.layer({name: "lanterns", kind: "sprites", cadence: 1, items: [
                {id: "prep", sprite: "folded", hidden: true, at: "lamp", alarmLight: lit},
                {id: "full", sprite: "lantern", hidden: true, at: "lamp", alarmLight: lit},
                {id: "risen", sprite: "lantern", hidden: true, track: "rise", runsItsCourse: true, alarmLight: lit},
                {id: "post", sprite: "post", at: "stake"},
              ]});
              t.layer({name: "lights", kind: "lights", cadence: 1, params: {fade: 4, lights: [
                {on: "risen", radius: 18, strength: 0.4, end: 0.3},
              ]}});
              t.alarm({place: "home", pose: "lantern", beamLayer: "beam", asking: "launch", done: "launch"});
              return t.doc();
            }
            """#
        return ["manifest.json": #"{"name": "alarmscript", "sources": ["theme.js"]}"#, "theme.js": theme]
    }

    /// The theme baked once a test run (its routine `away` points from the alarm's place, with a nest or not): its
    /// scene file, in a temp folder that lives as long as the run, and the doc the reader made of it.
    static func baked(away: Int = 0, nest: Bool = false) throws -> (file: URL, doc: SceneDoc) {
        lock.lock()
        defer { lock.unlock() }
        let key = "\(away)\(nest ? " nest" : "")"
        if let known = bakes[key] { return try known.get() }
        let made = Result { () throws -> (file: URL, doc: SceneDoc) in
            let folder = try TempTheme(files: files(away: away, nest: nest))
            folders.append(folder)
            let file = URL(fileURLWithPath: try Bake.bake(folder: folder.url).outputPath)
            return (file, try SceneDocReader.read(Data(contentsOf: file)).get())
        }
        bakes[key] = made
        return try made.get()
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var bakes: [String: Result<(file: URL, doc: SceneDoc), any Error>] = [:]
    /// The folders the bakes live in, kept for the run.
    nonisolated(unsafe) private static var folders: [TempTheme] = []
}
