import Foundation

// A theme as the app reads it: data only, baked from the theme's JavaScript at authoring time.
// Coordinates are in scene pixels of 1 pt; the man's own pixels (SceneGrid.manScale scene pixels) never appear in a doc. Each
// type decodes strictly (an unknown key is an error, every list is checked against its cap before
// it is read) and encodes back to the same JSON, so a doc written by `cozydev-theme bake` and one
// re-encoded from this model read alike. SceneDocReader checks the rules that span the whole doc.
// Each type's memberwise init is public, for code that builds a doc; its decoding is in an extension.

private typealias Caps = SceneDocReader.Caps

public struct SceneDoc: Equatable, Sendable, Codable {
    public var format: Int
    public var name, title, author, version, license: String
    /// The share of the height below the horizon, 0.2...0.6.
    public var horizon: Double
    /// The sky's unit, solar-clawd's `u`, which the engine's layers are measured in (the sun's and the moon's
    /// radii, the halftone's pitch, the clouds' size, the sea's ripples and glitter, rain and snow, the events), in
    /// `units` scene pixels; nil is solar-clawd's own, max(4, round(height / 60)) of the layer's height, so the
    /// sky grows with the window. A theme whose scenery has a fixed size sets it, so the sky keeps to it.
    public var unit: Double?
    /// The glyph rim by the sun's elevation.
    public var rim: [RimStop]
    public var palettes: [String: Palette]
    public var plates: [String: Plate]
    public var sprites: [String: Flipbook]
    public var places: [String: Anchor]
    public var paths: [PathEdge]
    public var tracks: [String: Track]
    /// The theme's own events.
    public var schedules: [SlotSchedule]
    /// By priority: the first entry that holds wins.
    public var routine: [RoutineEntry]
    public var alarm: AlarmSpec
    /// "catch" and "grill" in version 1, scripts that schedules or routine keys start, and at most one that starts
    /// on a tenth in the catch's stead.
    public var scripts: [String: SceneScript]
    public var layers: [LayerDoc]
    /// Reserved; empty in version 1.
    public var inputs: [String]
    /// The places the theme gives cozydev's own doings; nil is none of them.
    public var spots: Spots?
    /// The things a script step may have him carry, by name (`ScriptStep.carry`): each a plate of the theme's that no
    /// layer draws, laid at his hand while he carries it.
    public var carried: [String: CarriedThing]
    /// The theme's script for the sending: played when a swarm starts while he stands at rest at its place in a pose
    /// the gesture has no drawing over, so he frees his hands within the lead and makes the gesture over its step
    /// marked `send` (`SceneScript.sendMark`). Nil in a theme without one, and left out of the JSON then.
    public var send: String?

    public init(
        format: Int = 1, name: String, title: String, author: String, version: String, license: String,
        horizon: Double, unit: Double? = nil, rim: [RimStop], palettes: [String: Palette], plates: [String: Plate] = [:],
        sprites: [String: Flipbook] = [:], places: [String: Anchor] = [:], paths: [PathEdge] = [],
        tracks: [String: Track] = [:], schedules: [SlotSchedule] = [], routine: [RoutineEntry] = [],
        alarm: AlarmSpec, scripts: [String: SceneScript] = [:], layers: [LayerDoc], inputs: [String] = [],
        spots: Spots? = nil, carried: [String: CarriedThing] = [:], send: String? = nil
    ) {
        self.format = format
        self.name = name
        self.title = title
        self.author = author
        self.version = version
        self.license = license
        self.horizon = horizon
        self.unit = unit
        self.rim = rim
        self.palettes = palettes
        self.plates = plates
        self.sprites = sprites
        self.places = places
        self.paths = paths
        self.tracks = tracks
        self.schedules = schedules
        self.routine = routine
        self.alarm = alarm
        self.scripts = scripts
        self.layers = layers
        self.inputs = inputs
        self.spots = spots
        self.carried = carried
        self.send = send
    }

    /// The sky units a doc may set, in scene pixels: solar-clawd's least, 4, up to that of a window 3840 pt tall.
    public static let units = 4.0...64.0

    /// The script a new tenth of the context starts: the one whose `starts` is "tenth", else the catch when there is
    /// one, else none.
    public var tenthScript: String? {
        let named = scripts.keys.sorted().first {
            !SceneScript.signalled.contains($0) && scripts[$0]?.starts == SceneScript.startsOnATenth
        }
        return named ?? (scripts["catch"] != nil ? "catch" : nil)
    }

    /// Whether the theme has a scene of its own for a compaction: a `grill` script, or a condition anywhere in it
    /// (a routine entry's, an item's, a fire's, a smoke's or a light's `when`) that names the `compacting` atom, negated or
    /// not. In a theme without one the man packs through a compaction (`OwnScript.pack`).
    public var namesCompacting: Bool {
        func names(_ when: StateCondition?) -> Bool {
            when?.all.contains { StateCondition.parse($0)?.atom == .flag("compacting") } ?? false
        }
        if scripts["grill"] != nil || routine.contains(where: { names($0.when) }) { return true }
        return layers.contains { layer in
            if layer.items.contains(where: { names($0.when) }) { return true }
            switch layer.params {
            case .fire(let fire)?: return names(fire.when) || names(fire.smoke?.when)
            case .smoke(let smoke)?: return names(smoke.when)
            case .lights(let lights)?: return lights.lights.contains { names($0.when) }
            default: return false
            }
        }
    }
}

extension SceneDoc {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(
            decoder,
            keys: [
                "format", "name", "title", "author", "version", "license", "horizon", "unit", "rim", "palettes",
                "plates", "sprites", "places", "paths", "tracks", "schedules", "routine", "alarm", "scripts", "layers", "inputs",
                "spots", "carried", "send",
            ])
        self.init(
            format: try f.required("format"), name: try f.required("name"), title: try f.required("title"),
            author: try f.required("author"), version: try f.required("version"), license: try f.required("license"),
            horizon: try f.required("horizon"), unit: try f.optional("unit"),
            rim: try f.list("rim", cap: Caps.paletteStops),
            palettes: try f.map("palettes", cap: Caps.palettes),
            plates: try f.map("plates", cap: Caps.plates, default: [:]),
            sprites: try f.map("sprites", cap: Caps.sprites, default: [:]),
            places: try f.map("places", cap: Caps.places, default: [:]),
            paths: try f.list("paths", cap: Caps.paths, default: []),
            tracks: try f.map("tracks", cap: Caps.tracks, default: [:]),
            schedules: try f.list("schedules", cap: Caps.schedules, default: []),
            routine: try f.list("routine", cap: Caps.routine, default: []), alarm: try f.required("alarm"),
            scripts: try f.map("scripts", cap: Caps.scripts, default: [:]),
            layers: try f.list("layers", cap: Caps.layers),
            inputs: try f.list("inputs", cap: Caps.inputs, default: []), spots: try f.optional("spots"),
            carried: try f.map("carried", cap: Caps.carried, default: [:]), send: try f.optional("send"))
    }

    /// Every field as the synthesized coding would write it, but `carried` only when the theme has a thing to carry,
    /// and `send` only when the theme names a script for the sending, so a theme without either bakes to the bytes it
    /// did.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DocKey.self)
        try c.encode(format, forKey: DocKey("format"))
        try c.encode(name, forKey: DocKey("name"))
        try c.encode(title, forKey: DocKey("title"))
        try c.encode(author, forKey: DocKey("author"))
        try c.encode(version, forKey: DocKey("version"))
        try c.encode(license, forKey: DocKey("license"))
        try c.encode(horizon, forKey: DocKey("horizon"))
        try c.encodeIfPresent(unit, forKey: DocKey("unit"))
        try c.encode(rim, forKey: DocKey("rim"))
        try c.encode(palettes, forKey: DocKey("palettes"))
        try c.encode(plates, forKey: DocKey("plates"))
        try c.encode(sprites, forKey: DocKey("sprites"))
        try c.encode(places, forKey: DocKey("places"))
        try c.encode(paths, forKey: DocKey("paths"))
        try c.encode(tracks, forKey: DocKey("tracks"))
        try c.encode(schedules, forKey: DocKey("schedules"))
        try c.encode(routine, forKey: DocKey("routine"))
        try c.encode(alarm, forKey: DocKey("alarm"))
        try c.encode(scripts, forKey: DocKey("scripts"))
        try c.encode(layers, forKey: DocKey("layers"))
        try c.encode(inputs, forKey: DocKey("inputs"))
        try c.encodeIfPresent(spots, forKey: DocKey("spots"))
        if !carried.isEmpty { try c.encode(carried, forKey: DocKey("carried")) }
        try c.encodeIfPresent(send, forKey: DocKey("send"))
    }
}

/// A thing of the theme's a script step may have him carry (`ScriptStep.carry`): a plate no layer draws, how he holds
/// it, the pixel of the plate his hand takes it by (`grip`, x and y from its top left), laid on his pose's hand point
/// (`ManHold.hand`, `ManLead.hand`), and when it is the one he carries: a step that names several carries the first
/// whose `when` holds as it begins. `setDown` is the place he stands at to set it down, where it lands as it stands
/// on the theme's ground: a later step of the script whose place is `ScriptStep.carriedPlace` walks there. `down` is
/// the plate drawn while it stands set down, in place of `plate`, no larger than a thing held that way may be; left out
/// of the file when it has none, so a theme without one bakes to the bytes it did.
public struct CarriedThing: Equatable, Sendable, Codable {
    public var plate: String
    public var held: Held
    public var grip: [Int]
    public var when: StateCondition?
    public var setDown: String?
    public var down: String?

    public init(
        plate: String, held: Held, grip: [Int], when: StateCondition? = nil, setDown: String? = nil, down: String? = nil
    ) {
        self.plate = plate
        self.held = held
        self.grip = grip
        self.when = when
        self.setDown = setDown
        self.down = down
    }

    /// The largest plate he holds in his arms, and the largest he leads, in points: what his overlay has room for
    /// round him.
    public static let armsMost = (width: 12, height: 12)
    public static let ledMost = (width: 16, height: 14)
}

extension CarriedThing {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["plate", "held", "grip", "when", "setDown", "down"])
        self.init(
            plate: try f.required("plate"),
            held: try f.choice("held", placeholder: Held.arms, what: "how he holds a thing he carries"),
            grip: try f.list("grip", cap: 2), when: try f.optional("when"), setDown: try f.optional("setDown"),
            down: try f.optional("down"))
    }
}

/// How he holds a thing he carries: in his arms before his chest (`ManPose.hold`), or led beside him by a hand on it,
/// as a bicycle by its handlebar (`ManPose.lead`).
public enum Held: String, CaseIterable, Equatable, Sendable, Codable {
    case arms, led

    /// The pose he walks, turns and stands in while he holds a thing this way.
    public var pose: ManPose { self == .arms ? .hold : .lead }
}

public struct RimStop: Equatable, Sendable, Codable {
    public var elevation: Double
    public var alpha: Double

    public init(elevation: Double, alpha: Double) {
        self.elevation = elevation
        self.alpha = alpha
    }
}

extension RimStop {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["elevation", "alpha"])
        self.init(elevation: try f.required("elevation"), alpha: try f.required("alpha"))
    }
}

public struct Palette: Equatable, Sendable, Codable {
    public var stops: [PaletteStop]

    public init(stops: [PaletteStop]) { self.stops = stops }
}

extension Palette {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["stops"])
        self.init(stops: try f.list("stops", cap: Caps.paletteStops))
    }
}

public struct PaletteStop: Equatable, Sendable, Codable {
    public var elevation: Double
    /// "#rrggbb", index 1 first.
    public var colors: [String]

    public init(elevation: Double, colors: [String]) {
        self.elevation = elevation
        self.colors = colors
    }
}

extension PaletteStop {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["elevation", "colors"])
        self.init(elevation: try f.required("elevation"), colors: try f.list("colors", cap: Caps.colors))
    }
}

/// A plate: shapes painted in list order, later over earlier, inside a box of `width` × `height` scene pixels
/// whose top left sits at the item's place or anchor. The engine draws them with antialiased edges.
public struct Plate: Equatable, Sendable, Codable {
    public var palette: String
    public var width: Int
    public var height: Int
    public var shapes: [Shape]

    public init(palette: String, width: Int, height: Int, shapes: [Shape]) {
        self.palette = palette
        self.width = width
        self.height = height
        self.shapes = shapes
    }
}

extension Plate {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["palette", "width", "height", "shapes"])
        self.init(
            palette: try f.required("palette"), width: try f.required("width"), height: try f.required("height"),
            shapes: try f.list("shapes", cap: Caps.shapesPerPlate))
    }
}

/// One shape in one ink (a palette index, 1...31, opaque), optionally toned by a halftone screen.
/// JSON: {"kind": "ellipse", "ink": 3, "cx": 12, "cy": 8, "rx": 4, "ry": 3, "screen": {…}} and so on per kind.
public struct Shape: Equatable, Sendable, Codable {
    public var geometry: ShapeGeometry
    public var ink: Int
    public var screen: Screen?

    public init(geometry: ShapeGeometry, ink: Int, screen: Screen? = nil) {
        self.geometry = geometry
        self.ink = ink
        self.screen = screen
    }

    public func encode(to encoder: Encoder) throws {
        try geometry.encode(to: encoder)
        var container = encoder.container(keyedBy: DocKey.self)
        try container.encode(ink, forKey: DocKey("ink"))
        try container.encodeIfPresent(screen, forKey: DocKey("screen"))
    }
}

extension Shape {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder)
        let kind: String = try f.required("kind")
        guard let keys = ShapeGeometry.keys[kind] else {
            try f.report("kind", ShapeGeometry.unknownKind(kind))
            // A stand-in that passes every later check, so the kind is this shape's one error.
            self.init(geometry: .box(x: 0, y: 0, w: 1, h: 1), ink: 1)
            return
        }
        try f.refuseKeys(besides: ["kind", "ink", "screen"] + keys)
        self.init(
            geometry: try ShapeGeometry(kind: kind, from: f), ink: try f.required("ink"),
            screen: try f.optional("screen"))
    }
}

public enum ShapeGeometry: Equatable, Sendable, Codable {
    case ellipse(cx: Double, cy: Double, rx: Double, ry: Double)
    case box(x: Double, y: Double, w: Double, h: Double)
    /// A quad with level top and bottom edges centred on `cx`: a tower, a lantern room, a cupola's drum.
    case taper(cx: Double, top: Double, bottom: Double, topWidth: Double, bottomWidth: Double)
    /// A closed polygon of 3...64 points, filled by the nonzero rule; JSON "points": [[x, y], …].
    case poly(points: [[Double]])
    /// A straight stroke with round ends, `width` 1...64; it takes no screen.
    case line(x0: Double, y0: Double, x1: Double, y1: Double, width: Double)

    /// Each kind's keys besides "kind"; a key of another kind is an unknown key.
    static let keys: [String: [String]] = [
        "ellipse": ["cx", "cy", "rx", "ry"],
        "box": ["x", "y", "w", "h"],
        "taper": ["cx", "top", "bottom", "topWidth", "bottomWidth"],
        "poly": ["points"],
        "line": ["x0", "y0", "x1", "y1", "width"],
    ]

    static func unknownKind(_ kind: String) -> String {
        "unknown kind \"\(kind)\"; a shape is an ellipse, box, taper, poly or line"
    }

    public var kind: String {
        switch self {
        case .ellipse: "ellipse"
        case .box: "box"
        case .taper: "taper"
        case .poly: "poly"
        case .line: "line"
        }
    }

    init(kind: String, from f: DocFields) throws {
        switch kind {
        case "ellipse":
            self = .ellipse(cx: try f.required("cx"), cy: try f.required("cy"), rx: try f.required("rx"), ry: try f.required("ry"))
        case "box":
            self = .box(x: try f.required("x"), y: try f.required("y"), w: try f.required("w"), h: try f.required("h"))
        case "taper":
            self = .taper(
                cx: try f.required("cx"), top: try f.required("top"), bottom: try f.required("bottom"),
                topWidth: try f.required("topWidth"), bottomWidth: try f.required("bottomWidth"))
        case "poly":
            // A point is read as at most three numbers, enough to tell it is not two.
            self = .poly(
                points: try f.list("points", cap: Caps.polygonPoints) { items in
                    var numbers = try items.nestedUnkeyedContainer()
                    var point: [Double] = []
                    while !numbers.isAtEnd && point.count < 3 { point.append(try numbers.decode(Double.self)) }
                    return point
                })
        case "line":
            self = .line(
                x0: try f.required("x0"), y0: try f.required("y0"), x1: try f.required("x1"), y1: try f.required("y1"),
                width: try f.required("width"))
        default:
            throw DecodingError.dataCorrupted(
                .init(codingPath: f.container.codingPath, debugDescription: ShapeGeometry.unknownKind(kind)))
        }
    }

    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder)
        let kind: String = try f.required("kind")
        try f.refuseKeys(besides: ["kind"] + (ShapeGeometry.keys[kind] ?? []))
        try self.init(kind: kind, from: f)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DocKey.self)
        try c.encode(kind, forKey: DocKey("kind"))
        let numbers: [(String, Double)]
        switch self {
        case .ellipse(let cx, let cy, let rx, let ry):
            numbers = [("cx", cx), ("cy", cy), ("rx", rx), ("ry", ry)]
        case .box(let x, let y, let w, let h):
            numbers = [("x", x), ("y", y), ("w", w), ("h", h)]
        case .taper(let cx, let top, let bottom, let topWidth, let bottomWidth):
            numbers = [("cx", cx), ("top", top), ("bottom", bottom), ("topWidth", topWidth), ("bottomWidth", bottomWidth)]
        case .poly(let points):
            try c.encode(points, forKey: DocKey("points"))
            numbers = []
        case .line(let x0, let y0, let x1, let y1, let width):
            numbers = [("x0", x0), ("y0", y0), ("x1", x1), ("y1", y1), ("width", width)]
        }
        for (key, value) in numbers { try c.encode(value, forKey: DocKey(key)) }
    }
}

/// Round dots of the shape's ink on a grid `pitch` scene pixels apart (3...64), turned by `angle` degrees
/// (−90...90), covering `level` of the area (0...1); with a ramp the level goes linearly from `level` at
/// (x0, y0) to `to` at (x1, y1), clamped beyond. Where the dots are not, the shape leaves what is under it.
/// Above half the ink is everywhere but round holes between where the dots were; toward half both square up and
/// meet as a checkerboard, so a ramp across half has no seam.
public struct Screen: Equatable, Sendable, Codable {
    public var pitch: Double
    public var angle: Double
    public var level: Double
    public var ramp: Ramp?

    public init(pitch: Double, angle: Double, level: Double, ramp: Ramp? = nil) {
        self.pitch = pitch
        self.angle = angle
        self.level = level
        self.ramp = ramp
    }
}

extension Screen {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["pitch", "angle", "level", "ramp"])
        self.init(
            pitch: try f.required("pitch"), angle: try f.required("angle"), level: try f.required("level"),
            ramp: try f.optional("ramp"))
    }
}

public struct Ramp: Equatable, Sendable, Codable {
    public var x0, y0, x1, y1: Double
    public var to: Double

    public init(x0: Double, y0: Double, x1: Double, y1: Double, to: Double) {
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
        self.to = to
    }
}

extension Ramp {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["x0", "y0", "x1", "y1", "to"])
        self.init(
            x0: try f.required("x0"), y0: try f.required("y0"), x1: try f.required("x1"), y1: try f.required("y1"),
            to: try f.required("to"))
    }
}

/// Frames of shapes, each painted like a plate inside the same `width` × `height` box, one frame shown at a time
/// at `fps` (boiling when `boil`, held on its last frame when `hold`). JSON: {"palette", "width", "height",
/// "frames": [[shape, …], …], "play", "fps", "boil", "hold"}. When a drawing plays more than once, `frames` holds each drawing once and `play` the drawings in the
/// order they play, a drawing's index a frame [R50]; without `play` the frames play in their order.
public struct Flipbook: Equatable, Sendable, Codable {
    public var palette: String
    public var width: Int
    public var height: Int
    /// The drawings, each stored once when `play` is given.
    public var frames: [[Shape]]
    /// The drawing each frame plays, by its index in `frames`, or nil when the frames play in their order.
    public var play: [Int]?
    public var fps: Double
    public var boil: Bool
    /// Held on its last frame once its frames have played, instead of looping: for what a script shows once and
    /// leaves shown (Lighthouse's wave, which is gone in its last frame; the UFO's beam switching on).
    public var hold: Bool

    public init(
        palette: String, width: Int, height: Int, frames: [[Shape]], play: [Int]? = nil, fps: Double, boil: Bool = false,
        hold: Bool = false
    ) {
        self.palette = palette
        self.width = width
        self.height = height
        self.frames = frames
        self.play = play
        self.fps = fps
        self.boil = boil
        self.hold = hold
    }

    /// How many frames the flipbook plays: its loop is this many frames at `fps`.
    public var frameCount: Int { play?.count ?? frames.count }

    /// The drawing that frame `frame` plays, an index in `frames`; 0 for a frame past the end.
    public func drawing(at frame: Int) -> Int {
        guard let play else { return frame }
        return play.indices.contains(frame) ? play[frame] : 0
    }
}

extension Flipbook {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["palette", "width", "height", "frames", "play", "fps", "boil", "hold"])
        let frames: [[Shape]] = try f.list("frames", cap: Caps.framesPerFlipbook) { items in
            var frame = try items.nestedUnkeyedContainer()
            return try cappedList(&frame, decoder: f.decoder, cap: Caps.shapesPerFrame) { try $0.decode(Shape.self) }
        }
        let play: [Int]? = f.has("play") ? try f.list("play", cap: Caps.playPerFlipbook) : nil
        self.init(
            palette: try f.required("palette"), width: try f.required("width"), height: try f.required("height"),
            frames: frames, play: play, fps: try f.required("fps"), boil: try f.value("boil", default: false),
            hold: try f.value("hold", default: false))
    }
}

/// y: scene pixels above the horizon row. A place's x and y are whole multiples of `SceneGrid.manScale` (the man's own
/// grid; any pixel while he is 1 pt a pixel); an item's anchor may be any pixel.
public struct Anchor: Equatable, Sendable, Codable {
    public var x: Int
    public var y: Int
    public var fromRight: Bool

    public init(x: Int, y: Int, fromRight: Bool = false) {
        self.x = x
        self.y = y
        self.fromRight = fromRight
    }
}

extension Anchor {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["x", "y", "fromRight"])
        self.init(x: try f.required("x"), y: try f.required("y"), fromRight: try f.value("fromRight", default: false))
    }
}

/// A walk edge is walked; a hidden or a door edge hides him for its seconds; a script edge is a passage, between a
/// place on the ground (its foot, `from`) and the place he rests at (its nest, `to`) at the same pixel, played by the
/// scripts it names (`PathScripts`).
public enum EdgeKind: String, CaseIterable, Equatable, Sendable, Codable { case walk, hidden, door, script }

/// A walk edge is as long as the line between its places; a hidden or a door edge takes `seconds`; a script edge takes
/// as long as the script it plays.
public struct PathEdge: Equatable, Sendable, Codable {
    public var from: String
    public var to: String
    public var kind: EdgeKind
    public var seconds: Double?
    /// The short clipped movements that carry him in and out at the edge's ends, on a hidden or a door edge. Absent
    /// from every scene baked before ways, and from the file when there are none.
    public var ways: PathWays?
    /// The scripts a script edge plays going in and coming out. Absent on every other kind, and from every scene baked
    /// before passages.
    public var scripts: PathScripts?

    public init(
        from: String, to: String, kind: EdgeKind, seconds: Double? = nil, ways: PathWays? = nil, scripts: PathScripts? = nil
    ) {
        self.from = from
        self.to = to
        self.kind = kind
        self.seconds = seconds
        self.ways = ways
        self.scripts = scripts
    }
}

extension PathEdge {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["from", "to", "kind", "seconds", "ways", "scripts"])
        self.init(
            from: try f.required("from"), to: try f.required("to"),
            kind: try f.choice("kind", placeholder: EdgeKind.walk, what: "an edge kind"),
            seconds: try f.optional("seconds"), ways: try f.optional("ways"), scripts: try f.optional("scripts"))
    }
}

/// The scripts a passage plays: `into` going from its foot to its nest, `out` coming back, and `outQuick`, when given,
/// coming back when the alarm calls him. Each plays where he stands, in sight, for at most
/// `SceneDocReader.Caps.passageSeconds`.
public struct PathScripts: Equatable, Sendable, Codable {
    public var into: String
    public var out: String
    public var outQuick: String?

    public init(into: String, out: String, outQuick: String? = nil) {
        self.into = into
        self.out = out
        self.outQuick = outQuick
    }

    /// Each script it names, with its key.
    public var named: [(role: String, script: String)] {
        [("into", into), ("out", out)] + (outQuick.map { [("outQuick", $0)] } ?? [])
    }
}

extension PathScripts {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["into", "out", "outQuick"])
        self.init(into: try f.required("into"), out: try f.required("out"), outQuick: try f.optional("outQuick"))
    }
}

extension SceneDoc {
    /// Every script a passage plays: the scripts its script edges name.
    public var passageScripts: Set<String> {
        Set(paths.compactMap(\.scripts).flatMap { $0.named.map(\.script) })
    }

    /// How long the script plays, the sum of its steps' seconds; nil when there is no such script.
    public func seconds(ofScript name: String) -> Double? {
        scripts[name].map { $0.steps.reduce(0) { $0 + $1.seconds } }
    }
}

/// One key of a way: where he is `t` seconds into it, `dx` and `dy` scene pixels from the place's point (x right, y
/// down the screen), and how he is drawn there. `open` is how far the door at the place stands open (0 shut, 1 wide).
public struct WayKey: Equatable, Sendable, Codable {
    public var t: Double
    public var dx: Int
    public var dy: Int
    public var pose: ManPose
    public var facingRight: Bool
    public var open: Double

    public init(t: Double, dx: Int, dy: Int, pose: ManPose = .walk, facingRight: Bool, open: Double = 0) {
        self.t = t
        self.dx = dx
        self.dy = dy
        self.pose = pose
        self.facingRight = facingRight
        self.open = open
    }
}

extension WayKey {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["t", "dx", "dy", "pose", "facingRight", "open"])
        self.init(
            t: try f.required("t"), dx: try f.required("dx"), dy: try f.required("dy"),
            pose: try f.pose("pose") ?? .walk, facingRight: try f.required("facingRight"),
            open: try f.value("open", default: 0.0))
    }
}

/// The rectangle a way is seen through: his left edge and his feet's row as the place's point, the rectangle's top
/// left an offset from it, screen axes. Nothing of him or of the klump on his cap is drawn outside it.
public struct WayClip: Equatable, Sendable, Codable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

extension WayClip {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["x", "y", "width", "height"])
        self.init(
            x: try f.required("x"), y: try f.required("y"), width: try f.required("width"),
            height: try f.required("height"))
    }
}

/// A short movement at the end of an edge, played inside its clip: `out` leaves the place's point and ends in `dx 0,
/// dy 0` with him at the place; `into` arrives, and when it is nil `out` is played backwards. `tucked` has the klump
/// under his cap while the way plays, as in the rain, so only he must fit the clip (a low door).
///
/// `sight` has the way stay in sight (a ladder): it is the one way of a hidden edge and lasts all the edge's seconds,
/// from the other place's point to its own, so he is seen all along the edge and never out of sight on it.
public struct Way: Equatable, Sendable, Codable {
    public var out: [WayKey]
    public var into: [WayKey]?
    public var clip: WayClip
    public var tucked: Bool
    public var sight: Bool

    public init(out: [WayKey], into: [WayKey]? = nil, clip: WayClip, tucked: Bool = false, sight: Bool = false) {
        self.out = out
        self.into = into
        self.clip = clip
        self.tucked = tucked
        self.sight = sight
    }

    /// The seconds `out` takes.
    public var seconds: Double { out.last?.t ?? 0 }
    /// Every key of both movements.
    var keys: [WayKey] { out + (into ?? []) }
    /// The seconds arriving takes.
    public var secondsIn: Double { into?.last?.t ?? seconds }
}

extension Way {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["out", "into", "clip", "tucked", "sight"])
        self.init(
            out: try f.list("out", cap: SceneDocReader.Caps.wayKeys),
            into: f.has("into") ? try f.list("into", cap: SceneDocReader.Caps.wayKeys) : nil,
            clip: try f.required("clip"), tucked: try f.value("tucked", default: false),
            sight: try f.value("sight", default: false))
    }

    /// `tucked` and `sight` only when true, so a way without them encodes as before.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DocKey.self)
        try c.encode(out, forKey: DocKey("out"))
        try c.encodeIfPresent(into, forKey: DocKey("into"))
        try c.encode(clip, forKey: DocKey("clip"))
        if tucked { try c.encode(true, forKey: DocKey("tucked")) }
        if sight { try c.encode(true, forKey: DocKey("sight")) }
    }
}

/// The ways at the two ends of an edge: `from` at its first place, `to` at its second.
public struct PathWays: Equatable, Sendable, Codable {
    public var from: Way?
    public var to: Way?

    public init(from: Way? = nil, to: Way? = nil) {
        self.from = from
        self.to = to
    }

    /// A way of the edge stays in sight (`Way.sight`): he is never out of sight on it, so nothing that reads a hidden
    /// edge as a way out of sight (the small klumps' doors, a route that hides him, M1) counts it.
    public var inSight: Bool { from?.sight == true || to?.sight == true }
}

extension PathWays {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["from", "to"])
        self.init(from: try f.optional("from"), to: try f.optional("to"))
    }
}

public struct Track: Equatable, Sendable, Codable {
    public var loop: Double
    public var keys: [TrackKey]
    /// A ride's track that keeps its shape at every window size: only its first key's place is held in the window,
    /// and every other key is placed from it as the places lie unclamped (`spot(at:clamped:unclamped:)`).
    public var rigid: Bool

    public init(loop: Double, keys: [TrackKey], rigid: Bool = false) {
        self.loop = loop
        self.keys = keys
        self.rigid = rigid
    }
}

extension Track {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["loop", "keys", "rigid"])
        self.init(
            loop: try f.required("loop"), keys: try f.list("keys", cap: Caps.trackKeys),
            rigid: try f.value("rigid", default: false))
    }

    /// `rigid` only when true, so a track without it encodes as before.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DocKey.self)
        try c.encode(loop, forKey: DocKey("loop"))
        try c.encode(keys, forKey: DocKey("keys"))
        if rigid { try c.encode(true, forKey: DocKey("rigid")) }
    }
}

extension Track {
    /// Where the track puts what rides it at `clock`: linear between its keys' spots, round the loop from the last
    /// key to the first, rounded to whole scene pixels. A key's spot is its place moved by its offset (`by`, dy up, so
    /// the row goes up as dy does); a key that jumps holds what rides at the key before's spot until its own time and
    /// then puts it at its own. A pure function of the clock; the keys must be sorted by t. `place` gives a key's place
    /// as a point, its row y down, nil for one that is not there.
    public func spot(at clock: Double, _ place: (String) -> (x: Int, y: Int)?) -> (x: Int, y: Int)? {
        exact(at: clock, place).map { (Int($0.x.rounded()), Int($0.y.rounded())) }
    }

    /// Where the track puts what rides it at `clock` before rounding, and its height in the air there (`TrackKey.lift`),
    /// each linear between the keys as `spot(at:_:)` has it, a key that jumps holding the key before's.
    func exact(at clock: Double, _ place: (String) -> (x: Int, y: Int)?) -> (x: Double, y: Double, lift: Double)? {
        guard let first = keys.first else { return nil }
        guard keys.count > 1, loop > 0, loop.isFinite, clock.isFinite else {
            return Self.spot(of: first, place).map { (Double($0.x), Double($0.y), first.lift) }
        }
        var phase = clock.truncatingRemainder(dividingBy: loop)
        if phase < 0 { phase += loop }
        let from: Int, to: Int
        let fromT: Double, toT: Double
        if let i = keys.lastIndex(where: { $0.t <= phase }) {
            from = i
            fromT = keys[i].t
            to = i + 1 < keys.count ? i + 1 : 0
            toT = i + 1 < keys.count ? keys[i + 1].t : keys[0].t + loop
        } else {
            from = keys.count - 1
            fromT = keys[from].t - loop
            to = 0
            toT = keys[0].t
        }
        guard let a = Self.spot(of: keys[from], place), let b = Self.spot(of: keys[to], place) else { return nil }
        let f = toT > fromT && !keys[to].jump ? min(max((phase - fromT) / (toT - fromT), 0), 1) : 0
        return (
            Double(a.x) + Double(b.x - a.x) * f, Double(a.y) + Double(b.y - a.y) * f,
            keys[from].lift + (keys[to].lift - keys[from].lift) * f
        )
    }

    /// Where the track puts what rides it at `clock`, the place of each key given twice: `clamped`, held in the
    /// window, and `unclamped`, as the anchor lies for this size wherever that is. A track that is not rigid reads its
    /// places clamped, as `spot(at:_:)` does. A rigid one holds only its first key's place P₀ in the window and puts
    /// key k at clamped(P₀) + (unclamped(P_k) + by_k − unclamped(P₀)), so the ride keeps its shape at every window
    /// size and may take him out of the window, under its bottom edge; where he is set down when it ends is as for
    /// any ride.
    public func spot(
        at clock: Double, clamped: (String) -> (x: Int, y: Int)?, unclamped: (String) -> (x: Int, y: Int)?
    ) -> (x: Int, y: Int)? {
        placed(at: clock, clamped: clamped, unclamped: unclamped).map { ($0.x, $0.y) }
    }

    /// Where the track puts him at `clock`, as `spot(at:clamped:unclamped:)` does, and his height in the air over that
    /// spot in whole scene pixels: the row he is drawn at, the spot's row less the height, is rounded once, and the
    /// height is the spot's row less it, so the two roundings never add (`TrackKey.lift`).
    public func placed(
        at clock: Double, clamped: (String) -> (x: Int, y: Int)?, unclamped: (String) -> (x: Int, y: Int)?
    ) -> (x: Int, y: Int, lift: Int)? {
        let found: (x: Double, y: Double, lift: Double)?
        if rigid {
            guard let first = keys.first, let held = clamped(first.place), let origin = unclamped(first.place) else {
                return nil
            }
            found = exact(at: clock) { name in
                unclamped(name).map { (held.x + $0.x - origin.x, held.y + $0.y - origin.y) }
            }
        } else {
            found = exact(at: clock, clamped)
        }
        guard let e = found else { return nil }
        let row = Int(e.y.rounded())
        return (Int(e.x.rounded()), row, row - Int((e.y - e.lift).rounded()))
    }

    /// A key's place moved by its offset: right by dx, up by dy, so its row (y down) less dy.
    public static func spot(of key: TrackKey, _ place: (String) -> (x: Int, y: Int)?) -> (x: Int, y: Int)? {
        guard let p = place(key.place) else { return nil }
        guard let by = key.by else { return p }
        return (p.x + by.dx, p.y - by.dy)
    }

    /// The drawing the track's keys give at `clock`, on the track's own time and not round its loop: the pose of the
    /// last key at or before it that names a pose, and the frame of the last key at or before it that names a pose or
    /// a frame, nil when that key names a pose and no frame (the clock's frame of the pose). Nil and nil before
    /// the first key that names either. The keys must be sorted by t.
    public func drawing(at clock: Double) -> (pose: ManPose?, frame: Int?) {
        let reached = keys.prefix { $0.t <= clock }
        let pose = reached.last(where: { $0.pose != nil })?.pose
        let frame = reached.last(where: { $0.pose != nil || $0.frame != nil })?.frame
        return (pose, frame)
    }
}

/// How far a key moves what rides its track from the key's place, in whole scene pixels: dx to the right on
/// screen and dy up, each −64...64 (`TrackOffset.range`).
public struct TrackOffset: Equatable, Sendable, Codable {
    public var dx: Int
    public var dy: Int

    public static let range = -64...64

    public init(dx: Int, dy: Int) {
        self.dx = dx
        self.dy = dy
    }
}

extension TrackOffset {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["dx", "dy"])
        self.init(dx: try f.required("dx"), dy: try f.required("dy"))
    }
}

/// A key of a track: when, at which place, and what the man shows there. `frame` holds a frame of the key's pose (or,
/// on a ride, of the pose in charge) instead of the clock's. On a ride only, `by` moves him from the place and `jump`
/// cuts: he stays where the key before had him until this key's time, then is put here with the key's new drawing.
/// On a routine's track only, `script` names a script without schedules that starts when he is there at the key's
/// time. On a rigid ride only, `lift` is his height in the air over the ground the key puts him on, in scene pixels,
/// 0...`Caps.airHeight`: he is drawn that much higher, and the ground under him, where his shadow lies, is the key's
/// spot.
public struct TrackKey: Equatable, Sendable, Codable {
    public var t: Double
    public var place: String
    public var pose: ManPose?
    public var frame: Int?
    public var facingRight: Bool?
    public var walk: Bool
    public var by: TrackOffset?
    public var jump: Bool
    public var script: String?
    public var lift: Double

    public init(
        t: Double, place: String, pose: ManPose? = nil, frame: Int? = nil, facingRight: Bool? = nil, walk: Bool = false,
        by: TrackOffset? = nil, jump: Bool = false, script: String? = nil, lift: Double = 0
    ) {
        self.t = t
        self.place = place
        self.pose = pose
        self.frame = frame
        self.facingRight = facingRight
        self.walk = walk
        self.by = by
        self.jump = jump
        self.script = script
        self.lift = lift
    }
}

extension TrackKey {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(
            decoder, keys: ["t", "place", "pose", "frame", "facingRight", "walk", "by", "jump", "script", "lift"])
        self.init(
            t: try f.required("t"), place: try f.required("place"), pose: try f.pose("pose"),
            frame: try f.optional("frame"), facingRight: try f.optional("facingRight"),
            walk: try f.value("walk", default: false), by: try f.optional("by"), jump: try f.value("jump", default: false),
            script: try f.optional("script"), lift: try f.value("lift", default: 0))
    }

    /// As a key was written before heights, `lift` only when it is not 0.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DocKey.self)
        try c.encode(t, forKey: DocKey("t"))
        try c.encode(place, forKey: DocKey("place"))
        try c.encodeIfPresent(pose, forKey: DocKey("pose"))
        try c.encodeIfPresent(frame, forKey: DocKey("frame"))
        try c.encodeIfPresent(facingRight, forKey: DocKey("facingRight"))
        try c.encode(walk, forKey: DocKey("walk"))
        try c.encodeIfPresent(by, forKey: DocKey("by"))
        try c.encode(jump, forKey: DocKey("jump"))
        try c.encodeIfPresent(script, forKey: DocKey("script"))
        if lift != 0 { try c.encode(lift, forKey: DocKey("lift")) }
    }
}

/// Atoms, all of which must hold; "not-" negates: day, dark, storm, wet, asleep, aurora, fullMoon, compacting, lit,
/// pouring (while he pours his tea, which the scene says), always, the wind's bands "windAtLeast:<m/s>" and "windBelow:<m/s>" (a finite number 0...60, read against the
/// faded wind), "at:<place>", while the man stands at that place in sight, and "by:<place>", while he is at it in
/// sight or out of sight on a hidden step there (each an item's or an engine layer's, never the
/// routine's), and "tenths:<n>", while the window's context shows exactly n tenths (a whole number 0...10 in decimal;
/// none read as 0), so a theme can draw one thing per count, as Lighthouse's swing to the slot of the newest fish; and
/// "laid:<n>", while exactly n of the tenths' things stand laid out (`DirectorOutput.laid`: the tenths a waiting tenth's
/// script has carried out, the context's tenths in a theme without one): an item's, a carried thing's or the routine's,
/// never an engine layer's, which is drawn without the director. `lit` holds while the lantern is on, asking, urgent or done, until it goes out (ruling R31): with
/// "not-lit", Lighthouse's dark glass shows only while the lantern is off, so the beam's lamp fills its rect when lit.
public struct StateCondition: Equatable, Sendable, Codable {
    public var all: [String]

    public enum Atom: Equatable, Sendable {
        case flag(String)
        case windAtLeast(Double)
        case windBelow(Double)
        /// The man stands at a place: the walker has him arrived at it, by name, and in sight.
        case at(String)
        /// The man is at a place, in sight or out of sight on a hidden step there (taken up into Lighthouse's UFO).
        case by(String)
        /// The window's context shows exactly this many tenths, 0...10.
        case tenths(Int)
        /// Exactly this many of the tenths' things stand laid out, 0...10 (`DirectorOutput.laid`).
        case laid(Int)
    }

    public static let flags: Set<String> = [
        "day", "dark", "storm", "wet", "asleep", "aurora", "fullMoon", "compacting", "lit", "pouring", "always",
    ]
    public static let windRange = 0.0...60.0
    public static let tenthsRange = 0...10

    public init(all: [String]) { self.all = all }

    /// An atom and whether "not-" negates it; nil when the text is not an atom. A wind's number is written
    /// in decimal ("9", "14.5"), never as a hex float or a word Double would read.
    public static func parse(_ text: String) -> (atom: Atom, negated: Bool)? {
        let negated = text.hasPrefix("not-")
        let body = negated ? String(text.dropFirst(4)) : text
        if flags.contains(body) { return (.flag(body), negated) }
        if body.hasPrefix("at:") {
            let place = String(body.dropFirst(3))
            return place.isEmpty ? nil : (.at(place), negated)
        }
        if body.hasPrefix("by:") {
            let place = String(body.dropFirst(3))
            return place.isEmpty ? nil : (.by(place), negated)
        }
        for (prefix, atom) in [("tenths:", Atom.tenths), ("laid:", Atom.laid)] where body.hasPrefix(prefix) {
            let digits = body.dropFirst(prefix.count)
            guard !digits.isEmpty, digits.count <= 2, digits.allSatisfy({ $0.isASCII && $0.isNumber }),
                let n = Int(digits), tenthsRange.contains(n)
            else { return nil }
            return (atom(n), negated)
        }
        let parts = body.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, isDecimal(parts[1]), let speed = Double(parts[1]), speed.isFinite,
            windRange.contains(speed)
        else {
            return nil
        }
        switch parts[0] {
        case "windAtLeast": return (.windAtLeast(speed), negated)
        case "windBelow": return (.windBelow(speed), negated)
        default: return nil
        }
    }

    private static func isDecimal(_ text: Substring) -> Bool {
        !text.isEmpty && text.allSatisfy { "0123456789.-+eE".contains($0) }
    }
}

extension StateCondition {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["all"])
        self.init(all: try f.list("all", cap: Caps.atoms))
    }
}

public struct RoutineEntry: Equatable, Sendable, Codable {
    public var name: String
    public var when: StateCondition
    public var place: String?
    public var pose: ManPose?
    public var facingRight: Bool?
    public var track: String?

    public init(
        name: String, when: StateCondition, place: String? = nil, pose: ManPose? = nil, facingRight: Bool? = nil,
        track: String? = nil
    ) {
        self.name = name
        self.when = when
        self.place = place
        self.pose = pose
        self.facingRight = facingRight
        self.track = track
    }
}

extension RoutineEntry {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["name", "when", "place", "pose", "facingRight", "track"])
        self.init(
            name: try f.required("name"), when: try f.required("when"), place: try f.optional("place"),
            pose: try f.pose("pose"), facingRight: try f.optional("facingRight"), track: try f.optional("track"))
    }
}

/// Where the man runs when a tab waits, in which pose, and the beam layer he lights. `asking` and `done` name scripts
/// of the theme's he plays there instead of standing in the pose, one while a question waits (urgent too) and one
/// when Claude is done: each round runs to the step marked `back` (`AlarmMark`). Each is nil without one, and left
/// out of the JSON then.
public struct AlarmSpec: Equatable, Sendable, Codable {
    public var place: String
    public var pose: ManPose
    public var beamLayer: String
    public var asking: String?
    public var done: String?

    public init(place: String, pose: ManPose, beamLayer: String, asking: String? = nil, done: String? = nil) {
        self.place = place
        self.pose = pose
        self.beamLayer = beamLayer
        self.asking = asking
        self.done = done
    }
}

extension AlarmSpec {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["place", "pose", "beamLayer", "asking", "done"])
        self.init(
            place: try f.required("place"),
            pose: try f.requiredPose("pose"),
            beamLayer: try f.required("beamLayer"),
            asking: try f.optional("asking"), done: try f.optional("done"))
    }
}

/// The three marks on the steps of a script the alarm names. `lit` is the step from which the alarm's light is on;
/// `held` is the step he holds while the wait lasts past its round (done's, and a question's after `Director.sweep`);
/// `back` is the last step, his way out of the script, in a pose of its own, once the wait is over.
public enum AlarmMark: String, CaseIterable, Equatable, Sendable, Codable {
    case lit, held, back
}

extension SceneDoc {
    /// The script the alarm plays for `waiting`, if the theme gives one.
    public func alarmScript(_ waiting: SceneSignals.Waiting) -> String? {
        switch waiting {
        case .asking: return alarm.asking
        case .done: return alarm.done
        case .none: return nil
        }
    }

    /// The names of the scripts the alarm gives, none in a theme without.
    public var alarmScripts: Set<String> { Set([alarm.asking, alarm.done].compactMap { $0 }) }
}

/// One spot at a railing where the man can lean for his tea: a place, and which way he faces there.
public struct RailSpot: Equatable, Sendable, Codable {
    public var place: String
    public var facingRight: Bool

    public init(place: String, facingRight: Bool) {
        self.place = place
        self.facingRight = facingRight
    }
}

extension RailSpot {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["place", "facingRight"])
        self.init(place: try f.required("place"), facingRight: try f.required("facingRight"))
    }
}

/// The places a theme gives cozydev's own doings: where the man drinks his tea, the ground his garden grows on, and
/// where he stands to conjure the garden's waiting mushrooms.
/// Each is optional: without the tea place he sits down where he stands, without the garden none is drawn, and
/// without the conjure place the mushrooms come up by themselves.
/// `rail` gives him 1...3 spots at a railing where he drinks his tea standing instead of sitting; it needs the tea
/// place, which is where the table stands, and `teaFacingRight` says which way he faces that table.
public struct Spots: Equatable, Sendable, Codable {
    public var tea: String?
    /// Which way he faces the table at `tea`; nil keeps the way he arrived.
    public var teaFacingRight: Bool?
    /// The spots at the railing, 1...`railSpots` of them, each at a place reached from `tea` by walking alone.
    public var rail: [RailSpot]?
    /// The garden's two ends, left then right.
    public var garden: [String]?
    public var conjure: String?
    /// How tall the tea rail and the table are, and the stars' rail: his frames are drawn for `ManReach`'s, and the
    /// reader holds the theme to them.
    public var railTall: Int?
    public var tableTall: Int?
    public var gazeTall: Int?

    /// The spots he is sent to, each with its path in the doc: the reader holds every one of them to the same two
    /// rules, that it names a place and that the place is reached from the alarm's.
    var stoodAt: [(path: String, place: String?)] {
        [("spots.tea", tea), ("spots.conjure", conjure)]
            + (rail ?? []).enumerated().map { ("spots.rail[\($0.offset)].place", $0.element.place) }
    }

    /// The most spots a rail may have.
    public static let railSpots = 3

    /// The longest garden, in scene pixels: its sprite is one overlay's, at most 64 wide with the caps' reach.
    public static let gardenLength = 56
    /// The most rows one end of the garden may stand above the other: its sprite is one overlay's, at most 64 tall
    /// with the mushrooms on it, and a steeper garden would not be drawn.
    public static let gardenRise = 48

    public init(
        tea: String? = nil, teaFacingRight: Bool? = nil, rail: [RailSpot]? = nil, garden: [String]? = nil,
        conjure: String? = nil, railTall: Int? = nil, tableTall: Int? = nil, gazeTall: Int? = nil
    ) {
        self.railTall = railTall
        self.tableTall = tableTall
        self.gazeTall = gazeTall
        self.tea = tea
        self.teaFacingRight = teaFacingRight
        self.rail = rail
        self.garden = garden
        self.conjure = conjure
    }
}

extension Spots {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["tea", "teaFacingRight", "rail", "garden", "conjure", "railTall", "tableTall", "gazeTall"])
        self.init(
            tea: try f.optional("tea"), teaFacingRight: try f.optional("teaFacingRight"),
            rail: f.has("rail") ? try f.list("rail", cap: Spots.railSpots) : nil, garden: f.has("garden") ? try f.list("garden", cap: 2) : nil,
            conjure: try f.optional("conjure"), railTall: try f.optional("railTall"),
            tableTall: try f.optional("tableTall"), gazeTall: try f.optional("gazeTall"))
    }
}

/// "catch" and "grill" run from the signals and name no schedule; a script that says it `starts` on a tenth runs as
/// the catch does, in its stead, and names no schedule either; any other script names 1...4 schedules and runs
/// whenever one of their events begins (a gust in any wind band, the UFO's visit), paused while the alarm has the man,
/// or names none and is started by a key of the routine's track that names it (`TrackKey.script`). A step that names a place begins once the man stands there, arrived and in sight: until then its seconds do not
/// run and it shows and hides nothing, so a catch is landed at his rod however far he walked to it. A place he cannot
/// get to is not waited for.
public struct SceneScript: Equatable, Sendable, Codable {
    public var steps: [ScriptStep]
    public var schedules: [String]
    /// "tenth" for the script a new tenth of the context starts in the catch's stead; nil for any other, and left out
    /// of the JSON then.
    public var starts: String?
    /// It never cuts in on a script that has him, a routine key's or another of the theme's: a schedule's waits for
    /// him to be free and starts where its event's clock stands then, or not at all once it is past its end. One of
    /// cozydev's own it takes as any script of the theme's does. Never the catch's or the grill's.
    public var waits: Bool

    /// The scripts the signals start.
    public static let signalled: Set<String> = ["catch", "grill"]

    /// The one value `starts` takes.
    public static let startsOnATenth = "tenth"

    public init(steps: [ScriptStep], schedules: [String] = [], starts: String? = nil, waits: Bool = false) {
        self.steps = steps
        self.schedules = schedules
        self.starts = starts
        self.waits = waits
    }
}

extension SceneScript {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["steps", "schedules", "starts", "waits"])
        self.init(
            steps: try f.list("steps", cap: Caps.scriptSteps),
            schedules: try f.list("schedules", cap: Caps.scriptSchedules, default: []),
            starts: try f.optional("starts"), waits: try f.value("waits", default: false))
    }

    /// The indices of its steps marked `lit`, `held` and `back`, when it has exactly one of each and they come in
    /// that order; nil otherwise, as in every script the alarm does not name.
    public var alarmMarks: (lit: Int, held: Int, back: Int)? {
        func only(_ mark: AlarmMark) -> Int? {
            let marked = steps.indices.filter { steps[$0].alarm == mark }
            return marked.count == 1 ? marked[0] : nil
        }
        guard let lit = only(.lit), let held = only(.held), let back = only(.back), lit < held, held < back else {
            return nil
        }
        return (lit, held, back)
    }

    /// The index of its one step marked `send`, when it has exactly one and it is not the first; nil otherwise, as in
    /// every script but the sending's (`SceneDoc.send`).
    public var sendMark: Int? {
        let marked = steps.indices.filter { steps[$0].send }
        return marked.count == 1 && marked[0] > 0 ? marked[0] : nil
    }

    /// `waits` only when true, so a script without it encodes as before.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DocKey.self)
        try c.encode(steps, forKey: DocKey("steps"))
        try c.encode(schedules, forKey: DocKey("schedules"))
        try c.encodeIfPresent(starts, forKey: DocKey("starts"))
        if waits { try c.encode(true, forKey: DocKey("waits")) }
    }
}

/// One step of a script: how long, where he goes, his pose and which way he faces there once he is at rest (nil
/// keeps the way he faced on arriving), the items it shows and hides, whether he is out of sight for it, whether
/// it lifts him, and whether he rides a track through it.
public struct ScriptStep: Equatable, Sendable, Codable {
    public var seconds: Double
    /// Where he goes. The word `carriedPlace` is no place of the theme's: it is the set-down place
    /// (`CarriedThing.setDown`) of the thing the script's run carries, chosen at the step that carries it.
    public var place: String?
    public var pose: ManPose?
    /// The frame of the step's pose he holds for the step instead of the clock's.
    public var frame: Int?
    public var facingRight: Bool?
    public var show: [String]
    public var hide: [String]
    /// He is out of sight for the step's seconds where he stands (taken up into Lighthouse's UFO), and in sight there again
    /// after it, so he neither walks nor jumps unseen; a hidden step names no place.
    public var hidden: Bool
    /// His feet are lifted over where he stands for the step's seconds (up Lighthouse's UFO beam); a lift names no place and
    /// does not hide him.
    public var lift: ScriptLift?
    /// The tracks he may ride for the step's seconds (Lighthouse's surf), empty for a step that rides none: one, written as its
    /// name, or a list of `Caps.rideTracks` names, of which the running script's number picks one (`Director`), so a
    /// round's rides vary from one event to the next; a list may name a track twice. He walks to the track's first
    /// key's place, where the step waits for him as a step at a place does, then his feet follow the track from its
    /// first key's time to its last's, linear between its keys' places as an item's would, in his pose, and the step
    /// leaves him at the key the track has reached. A ride names no place of its own, is not hidden and lifts nobody.
    public var rides: [String]
    /// What he carries while the step is in charge: walking and running to its place, turning, and standing there
    /// in no pose of the step's own. A step at a place or with none carries; a ride or a hidden step does not.
    /// Nothing is kept once the step ends.
    public var carry: Carried?
    /// Its mark in a script the alarm names (`AlarmMark`); nil on every other step, and left out of the JSON then.
    public var alarm: AlarmMark?
    /// The step of the sending's script (`SceneDoc.send`) the gesture is made over; false on every other step, and
    /// left out of the JSON then.
    public var send: Bool

    public init(
        seconds: Double, place: String? = nil, pose: ManPose? = nil, frame: Int? = nil, facingRight: Bool? = nil,
        show: [String] = [], hide: [String] = [], hidden: Bool = false, lift: ScriptLift? = nil, ride: String? = nil,
        rides: [String] = [], carry: Carried? = nil, alarm: AlarmMark? = nil, send: Bool = false
    ) {
        self.alarm = alarm
        self.send = send
        self.seconds = seconds
        self.place = place
        self.pose = pose
        self.frame = frame
        self.facingRight = facingRight
        self.show = show
        self.hide = hide
        self.hidden = hidden
        self.lift = lift
        // One ride is given by its name, several by `rides`.
        self.rides = ride.map { [$0] } ?? rides
        self.carry = carry
    }

    /// The place a step names to go where the thing its script carries is set down.
    public static let carriedPlace = "carried"
}

/// What a script step may have him carry: his skis under his arm (`ManPose.skiCarry`), written `"skis"`; his skis and
/// poles on his back (`ManPose.skiBack`, and `ladderCarry` on a way in `ladder`), written `"skisOnBack"`; or one of the
/// theme's carried things (`SceneDoc.carried`), written as a list of their names, of which he carries the first whose
/// `when` holds as the step begins.
public enum Carried: Equatable, Sendable, Codable {
    case skis
    case skisOnBack
    case things([String])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let word = try? c.decode(String.self) {
            if word == "skisOnBack" {
                self = .skisOnBack
                return
            }
            if word != "skis" {
                try reportDocError(
                    decoder, at: decoder.codingPath,
                    "\"\(word)\" is not something he carries: skis, skisOnBack, or a list of the theme's carried things")
            }
            self = .skis
            return
        }
        var items = try decoder.unkeyedContainer()
        self = .things(try cappedList(&items, decoder: decoder, cap: Caps.carryNames) { try $0.decode(String.self) })
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .skis: try c.encode("skis")
        case .skisOnBack: try c.encode("skisOnBack")
        case .things(let names): try c.encode(names)
        }
    }
}

extension ScriptStep {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(
            decoder,
            keys: ["seconds", "place", "pose", "frame", "facingRight", "show", "hide", "hidden", "lift", "ride", "carry", "alarm", "send"])
        self.init(
            seconds: try f.required("seconds"), place: try f.optional("place"), pose: try f.pose("pose"),
            frame: try f.optional("frame"), facingRight: try f.optional("facingRight"), show: try f.list("show", cap: Caps.shown, default: []),
            hide: try f.list("hide", cap: Caps.shown, default: []), hidden: try f.value("hidden", default: false),
            lift: try f.optional("lift"), rides: try Self.rides(f),
            carry: try f.optional("carry"), alarm: try f.optionalChoice("alarm", placeholder: AlarmMark.lit, what: "an alarm mark"),
            send: try f.value("send", default: false))
    }

    /// A step's `ride`: a track's name, or a list of `Caps.rideTracks` names; none when the key is left out. A list
    /// of another length is recorded and read as none.
    private static func rides(_ f: DocFields) throws -> [String] {
        guard f.has("ride") else { return [] }
        if let one = try? f.container.decode(String.self, forKey: DocKey("ride")) { return [one] }
        var items = try f.container.nestedUnkeyedContainer(forKey: DocKey("ride"))
        let count = items.count ?? 0
        let range = Caps.rideTracks
        guard count >= range.lowerBound else {
            try f.report(
                "ride", "a ride names a track, or a list of \(range.lowerBound)...\(range.upperBound) tracks; not a list of \(count)")
            return []
        }
        return try cappedList(&items, decoder: f.decoder, cap: range.upperBound) { try $0.decode(String.self) }
    }

    /// Every field as the synthesized coding would write it, but `send` only when true, so a step without it encodes
    /// as before; one ride as its name, as before there were lists, and several as the list.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DocKey.self)
        try c.encode(seconds, forKey: DocKey("seconds"))
        try c.encodeIfPresent(place, forKey: DocKey("place"))
        try c.encodeIfPresent(pose, forKey: DocKey("pose"))
        try c.encodeIfPresent(frame, forKey: DocKey("frame"))
        try c.encodeIfPresent(facingRight, forKey: DocKey("facingRight"))
        try c.encode(show, forKey: DocKey("show"))
        try c.encode(hide, forKey: DocKey("hide"))
        try c.encode(hidden, forKey: DocKey("hidden"))
        try c.encodeIfPresent(lift, forKey: DocKey("lift"))
        if rides.count == 1 {
            try c.encode(rides[0], forKey: DocKey("ride"))
        } else if !rides.isEmpty {
            try c.encode(rides, forKey: DocKey("ride"))
        }
        try c.encodeIfPresent(carry, forKey: DocKey("carry"))
        try c.encodeIfPresent(alarm, forKey: DocKey("alarm"))
        if send { try c.encode(true, forKey: DocKey("send")) }
    }
}

/// How far a step lifts his feet over where he stands, in whole points, 0...`Caps.liftPoints`: from `from` at the
/// step's start to `to` at its end, eased in and out (smoothstep) over its seconds.
public struct ScriptLift: Equatable, Sendable, Codable {
    public var from: Int
    public var to: Int

    public init(from: Int, to: Int) {
        self.from = from
        self.to = to
    }

    /// The points up `elapsed` seconds into a step of `seconds`, rounded to a whole point.
    public func points(at elapsed: Double, of seconds: Double) -> Int {
        let s = seconds > 0 && elapsed.isFinite ? min(max(elapsed / seconds, 0), 1) : 1
        let eased = s * s * (3 - 2 * s)
        return Int((Double(from) + Double(to - from) * eased).rounded())
    }
}

extension ScriptLift {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["from", "to"])
        self.init(from: try f.required("from"), to: try f.required("to"))
    }
}

public enum LayerKind: String, CaseIterable, Equatable, Sendable, Codable {
    case sky, sun, moon, stars, aurora, clouds, weather, sea, beam, fire, smoke, lights, eventsBehind, eventsFront  // the engine's
    case plates, sprites, man  // the theme's

    /// The engine draws it from params; the theme's kinds draw items, or the man.
    public var isEngine: Bool { self != .plates && self != .sprites && self != .man }
}

public struct LayerDoc: Equatable, Sendable, Codable {
    public var name: String
    public var kind: LayerKind
    /// Ticks, 1...1440; 0 is drawn on change only; 1 for the man's layer and any layer with a tracked
    /// flipbook, so a moving thing moves at most a pixel a drawn frame.
    public var cadence: Int
    /// False is forced for plates, sprites and man. Absent, an engine layer coarsens.
    public var coarsens: Bool
    /// Engine kinds only.
    public var params: EngineParams?
    /// Plates and sprites layers only.
    public var items: [LayerItem]

    public init(
        name: String, kind: LayerKind, cadence: Int, coarsens: Bool? = nil, params: EngineParams? = nil,
        items: [LayerItem] = []
    ) {
        self.name = name
        self.kind = kind
        self.cadence = cadence
        self.coarsens = kind.isEngine ? (coarsens ?? true) : false
        self.params = params
        self.items = items
    }
}

extension LayerDoc {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["name", "kind", "cadence", "coarsens", "params", "items"])
        let name: String = try f.required("name")
        let cadence: Int = try f.required("cadence")
        let kindName: String = try f.required("kind")
        guard let kind = LayerKind(rawValue: kindName) else {
            let kinds = LayerKind.allCases.map(\.rawValue).joined(separator: ", ")
            try f.report("kind", "\"\(kindName)\" is not a layer kind: \(kinds)")
            // A stand-in, its params and items unread; the rules skip a layer whose kind was refused.
            self.init(name: name, kind: .sky, cadence: cadence)
            return
        }
        var params: EngineParams?
        if kind.isEngine {
            params = f.has("params") ? try EngineParams(kind: kind, from: f, key: "params") : nil
        } else if f.has("params") {
            try f.report("params", "a \(kind.rawValue) layer takes no params")
        }
        var items: [LayerItem] = try f.list("items", cap: Caps.itemsPerLayer, default: [])
        if !(kind == .plates || kind == .sprites || items.isEmpty) {
            try f.report("items", "a \(kind.rawValue) layer has no items")
            items = []
        }
        self.init(
            name: name, kind: kind, cadence: cadence, coarsens: try f.optional("coarsens"), params: params,
            items: items)
    }
}

/// A plate or a flipbook placed at a place or an anchor, optionally moved by a track, shown while a schedule's
/// event is active or a condition holds, or repeated `count` times along a line, the count bound to a signal.
/// An item with a `schedule` is hidden while no event of that schedule is active; while one is, its flipbook plays
/// from frame 0 at the event's start (frame = age × fps, held on its last frame) and its track runs from the event's
/// age (age mod the track's loop), so a dolphin leaps from its first key each time. A hidden item a script shows runs
/// its frames and track from the start of the step that shows it, looping, so a swing shown for its step plays from
/// its first frame. Otherwise frames and tracks run on the scene's clock. With `variants`, the item shows one of several flipbooks per slot, picked by the slot's hash
/// against weights that follow the wind; with `count` as well, each copy picks on its own. With `door`, a flipbook
/// follows the man through the door at that place, the first place of a door edge: its frame is how far the door
/// stands open, frame 0 shut and the last wide open (`Walker`'s swing).
public struct LayerItem: Equatable, Sendable, Codable {
    public var id: String
    public var plate: String?
    public var sprite: String?
    /// Instead of `sprite`.
    public var variants: VariantMix?
    public var at: String?
    public var anchor: Anchor?
    public var track: String?
    public var schedule: String?
    public var when: StateCondition?
    public var count: CountBinding?
    /// Hidden until a script shows it; then played from the start of the step that shows it.
    public var hidden: Bool
    /// The door it swings with: a place a door edge starts from.
    public var door: String?
    /// It stands by the man: a hidden item whose anchor is an offset from where he is when the step that shows it
    /// begins, x right of his left edge and y up from his feet (the place he stands at, or walks to), so what a theme's
    /// event brings (Lighthouse's UFO) comes to him wherever he is.
    public var byMan: Bool
    /// It follows the man: it stands at his live spot every frame while it shows, its anchor an offset from his left
    /// edge and his feet (Lighthouse's surfboard under him as he paddles and rides). `byMan` is set once as a step begins and
    /// stays; this one moves with him, a pixel a tick as he does, so its layer is drawn every tick.
    public var followsMan: Bool
    /// A sprites item that fades toward the text's edge: opaque `solid` points right of it, nought `gone` of the
    /// text's width left of it. Without a strip right of the text it does not fade (`ItemFade.ramp`).
    public var fade: ItemFade?
    /// It plays out: when a script that shows or hides it is let go before its end (the alarm, a script that cuts
    /// in), it goes on being shown and hidden on that script's clock until the script's time is out. Only on an item
    /// a script shows or hides.
    public var playsOut: Bool
    /// It runs its course: its condition is read once, as the step that shows it begins, and if it holds then the
    /// item is shown to the end of its track (or, without one, of its held frames), whatever its condition says later
    /// and however the script that showed it ends; a later step of a script that hides it ends it early. For a thing a
    /// script sets going that must go its way out of sight, as Mountain Hut's snowballs roll down the slope. Only on a
    /// hidden item a script shows, with an end (`SceneDoc.courseLength`).
    public var runsItsCourse: Bool
    /// It shows the alarm's light: drawn in its sprite's own palette while a question is asked, in `done`'s once
    /// done and in `urgent`'s when urgent, which comes in over urgent's 2 s and pulses with it. The theme draws the
    /// thing in all three; the engine picks. Only on a hidden sprites item an alarm's script shows.
    public var alarmLight: AlarmPalettes?
    /// Instead of `track`: the tracks a thing an alarm's script lets go takes in turn, each let-go the next, so the
    /// things up at once drift their own ways (`DirectorOutput.aloft`). 2...`Caps.aloft` of them, all ending at
    /// the same time.
    public var tracks: [String]?

    public init(
        id: String, plate: String? = nil, sprite: String? = nil, variants: VariantMix? = nil, at: String? = nil,
        anchor: Anchor? = nil, track: String? = nil, schedule: String? = nil, when: StateCondition? = nil,
        count: CountBinding? = nil, hidden: Bool = false, door: String? = nil, byMan: Bool = false,
        followsMan: Bool = false, fade: ItemFade? = nil, playsOut: Bool = false, runsItsCourse: Bool = false,
        alarmLight: AlarmPalettes? = nil, tracks: [String]? = nil
    ) {
        self.alarmLight = alarmLight
        self.tracks = tracks
        self.fade = fade
        self.playsOut = playsOut
        self.runsItsCourse = runsItsCourse
        self.byMan = byMan
        self.followsMan = followsMan
        self.id = id
        self.plate = plate
        self.sprite = sprite
        self.variants = variants
        self.at = at
        self.anchor = anchor
        self.track = track
        self.schedule = schedule
        self.when = when
        self.count = count
        self.hidden = hidden
        self.door = door
    }
}

extension SceneDoc {
    /// How long a thing that runs its course (`LayerItem.runsItsCourse`) is shown from the step that shows it: to its
    /// track's last key when it has a track (the first of its `tracks`, which all end together), otherwise through its flipbook's frames once, held on the last (`hold`).
    /// Nil when it has no such end, or one that is not above 0: a plate without a track, a flipbook that loops.
    public func courseLength(of item: LayerItem) -> TimeInterval? {
        let length: Double?
        if let name = item.track ?? item.tracks?.first {
            length = tracks[name]?.keys.map(\.t).max()
        } else if let name = item.sprite, let book = sprites[name], book.hold, book.fps > 0, book.fps.isFinite {
            length = Double(book.frameCount) / book.fps
        } else {
            length = nil
        }
        guard let length, length.isFinite, length > 0 else { return nil }
        return length
    }
}

extension LayerItem {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(
            decoder,
            keys: [
                "id", "plate", "sprite", "variants", "at", "anchor", "track", "schedule", "when", "count", "hidden", "door",
                "byMan", "followsMan", "fade", "playsOut", "runsItsCourse", "alarmLight", "tracks",
            ])
        self.init(
            id: try f.required("id"), plate: try f.optional("plate"), sprite: try f.optional("sprite"),
            variants: try f.optional("variants"), at: try f.optional("at"), anchor: try f.optional("anchor"),
            track: try f.optional("track"), schedule: try f.optional("schedule"), when: try f.optional("when"),
            count: try f.optional("count"), hidden: try f.value("hidden", default: false), door: try f.optional("door"),
            byMan: try f.value("byMan", default: false), followsMan: try f.value("followsMan", default: false),
            fade: try f.optional("fade"), playsOut: try f.value("playsOut", default: false),
            runsItsCourse: try f.value("runsItsCourse", default: false), alarmLight: try f.optional("alarmLight"),
            tracks: f.has("tracks") ? try f.list("tracks", cap: Caps.aloft) : nil)
    }

    /// `playsOut` and `runsItsCourse` only when true, and `alarmLight` and `tracks` only when given, so an item
    /// without them encodes as before.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DocKey.self)
        try c.encode(id, forKey: DocKey("id"))
        try c.encodeIfPresent(plate, forKey: DocKey("plate"))
        try c.encodeIfPresent(sprite, forKey: DocKey("sprite"))
        try c.encodeIfPresent(variants, forKey: DocKey("variants"))
        try c.encodeIfPresent(at, forKey: DocKey("at"))
        try c.encodeIfPresent(anchor, forKey: DocKey("anchor"))
        try c.encodeIfPresent(track, forKey: DocKey("track"))
        try c.encodeIfPresent(schedule, forKey: DocKey("schedule"))
        try c.encodeIfPresent(when, forKey: DocKey("when"))
        try c.encodeIfPresent(count, forKey: DocKey("count"))
        try c.encode(hidden, forKey: DocKey("hidden"))
        try c.encodeIfPresent(door, forKey: DocKey("door"))
        try c.encode(byMan, forKey: DocKey("byMan"))
        try c.encode(followsMan, forKey: DocKey("followsMan"))
        try c.encodeIfPresent(fade, forKey: DocKey("fade"))
        if playsOut { try c.encode(true, forKey: DocKey("playsOut")) }
        if runsItsCourse { try c.encode(true, forKey: DocKey("runsItsCourse")) }
        try c.encodeIfPresent(alarmLight, forKey: DocKey("alarmLight"))
        try c.encodeIfPresent(tracks, forKey: DocKey("tracks"))
    }
}

/// The palettes a thing that shows the alarm's light (`LayerItem.alarmLight`) is drawn in once done and when urgent;
/// while a question is asked it keeps its sprite's own. Each has as many colours as the sprite's palette.
public struct AlarmPalettes: Equatable, Sendable, Codable {
    public var done: String
    public var urgent: String

    public init(done: String, urgent: String) {
        self.done = done
        self.urgent = urgent
    }

    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["done", "urgent"])
        self.init(done: try f.required("done"), urgent: try f.required("urgent"))
    }
}

/// How a sprites item fades toward the text's edge. `solid` is points right of the edge from where it is opaque
/// (0...512); `gone` is the share of the text's width left of the edge where it is nought (0...0.5).
public struct ItemFade: Codable, Hashable, Sendable {
    public var solid: Double
    public var gone: Double

    public static let solidRange = 0.0...512.0
    public static let goneRange = 0.0...0.5

    public init(solid: Double, gone: Double) {
        self.solid = solid
        self.gone = gone
    }

    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["solid", "gone"])
        self.init(solid: try f.required("solid"), gone: try f.required("gone"))
    }
}

/// "contextTenths" (0...10 items) between two places, or "stormAmount" (round(amount × max) items, max 1...64),
/// so storm things grow in by their count, never by alpha. While a running script shows the counted item at a step
/// not yet begun, or a catch waiting its turn shows it, the count holds back its newest copy, the last a full count
/// lays: a catch that shows the line's fish once the fish is landed keeps the new one off the line until then.
public struct CountBinding: Equatable, Sendable, Codable {
    public var signal: String
    public var from: String
    public var to: String
    public var max: Int?

    public static let signals = ["contextTenths", "stormAmount"]
    public static let stormMax = 1...64

    public init(signal: String, from: String, to: String, max: Int? = nil) {
        self.signal = signal
        self.from = from
        self.to = to
        self.max = max
    }
}

extension CountBinding {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["signal", "from", "to", "max"])
        self.init(
            signal: try f.required("signal"), from: try f.required("from"), to: try f.required("to"),
            max: try f.optional("max"))
    }
}

/// 2...8 flipbooks and 1...8 stops; in each slot of `slotSeconds` (1...60) one of them, or none, plays from frame 0
/// at the slot's start, held on its last frame, picked against the weights at the current wind by
/// `SlotHash.rand(n)` with n = (salt × 100 003 + slot) × 128 + 2 × copy (copy is 0 without `count`, else the copy's
/// index, so counted copies differ). With `places` (1...8, instead of the item's `at` or `anchor`) the slot also
/// picks where, uniformly, by `SlotHash.rand(n + 1)`. The weights at each stop (one per flipbook, 0...1000) and `none`
/// (0...1000, the weight of showing nothing that slot), summing > 0, are blended linearly between stops sorted by
/// wind, held beyond the ends. `mirror` names those of its places (0...8 of them) where the slot's flipbook is drawn
/// turned left for right about its box's middle, as a breaker on the far side of a rock rears the other way.
public struct VariantMix: Equatable, Sendable, Codable {
    public var sprites: [String]
    public var stops: [MixStop]
    public var slotSeconds: Double
    public var salt: Int
    public var places: [String]?
    public var mirror: [String]?

    public init(
        sprites: [String], stops: [MixStop], slotSeconds: Double, salt: Int, places: [String]? = nil,
        mirror: [String]? = nil
    ) {
        self.sprites = sprites
        self.stops = stops
        self.slotSeconds = slotSeconds
        self.salt = salt
        self.places = places
        self.mirror = mirror
    }
}

extension VariantMix {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["sprites", "stops", "slotSeconds", "salt", "places", "mirror"])
        self.init(
            sprites: try f.list("sprites", cap: Caps.variants), stops: try f.list("stops", cap: Caps.mixStops),
            slotSeconds: try f.required("slotSeconds"), salt: try f.required("salt"),
            places: f.has("places") ? try f.list("places", cap: Caps.mixPlaces) : nil,
            mirror: f.has("mirror") ? try f.list("mirror", cap: Caps.mixPlaces) : nil)
    }
}

public struct MixStop: Equatable, Sendable, Codable {
    public var wind: Double
    public var weights: [Double]
    public var none: Double

    public init(wind: Double, weights: [Double], none: Double = 0) {
        self.wind = wind
        self.weights = weights
        self.none = none
    }
}

extension MixStop {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["wind", "weights", "none"])
        self.init(
            wind: try f.required("wind"), weights: try f.list("weights", cap: Caps.variants),
            none: try f.required("none"))
    }
}

// The engine's schedules and the theme's share these types; in a scene file they decode as
// strictly as the rest of the doc.

extension EventCondition {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(
            decoder,
            keys: [
                "sun", "clearAtMost", "windBelow", "windAtLeast", "windAtMost", "dry", "months", "elevationAbove",
                "elevationBelow",
            ])
        self.init(
            sun: try f.optionalChoice("sun", placeholder: SunWhen.day, what: "a time of the sun"),
            clearAtMost: try f.optional("clearAtMost"), windBelow: try f.optional("windBelow"),
            windAtLeast: try f.optional("windAtLeast"), windAtMost: try f.optional("windAtMost"),
            dry: try f.optional("dry"), months: f.has("months") ? try f.list("months", cap: 12) : nil,
            elevationAbove: try f.optional("elevationAbove"), elevationBelow: try f.optional("elevationBelow"))
    }
}

extension SlotSchedule {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["kind", "salt", "slotSeconds", "chance", "seconds", "when", "activity", "quiet"])
        self.init(
            kind: try f.required("kind"), salt: try f.required("salt"), slotSeconds: try f.required("slotSeconds"),
            chance: try f.required("chance"), seconds: try f.required("seconds"), when: try f.required("when"),
            activity: try f.value("activity", default: false), quiet: try f.value("quiet", default: false))
    }
}

extension Anchor {
    /// The anchor in a layer's pixels, as a column and a row, its numbers held to the reader's coordinate cap:
    /// where the theme put it. The scene draws by this, and so does the director for what is no place of the
    /// man's to stand at (the garden's ends), which his graph would move to where his box fits.
    public func spot(width: Int, horizonRow: Int) -> (x: Int, y: Int) {
        let reach = SceneDocReader.Caps.coordinate
        let x = min(max(self.x, -reach), reach), y = min(max(self.y, -reach), reach)
        return (fromRight ? width - x : x, horizonRow - y)
    }
}
