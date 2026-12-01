import Foundation

/// One thing wrong with a scene file, at its JSON path: "layers[3].items[0].plate"; "" is the whole file.
public struct SceneDocError: Equatable, Sendable, Error {
    public var path: String
    public var message: String

    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }
}

/// Every error one read found, in the order found.
public struct SceneDocErrors: Error, Equatable, Sendable {
    public var errors: [SceneDocError]

    public init(errors: [SceneDocError]) { self.errors = errors }
}

/// The boundary between a theme's data and the app. A scene file passes it whole or not at all: a file too
/// large, not JSON, past a cap or breaking a rule is refused with every error found and its path, and
/// nothing is allocated from a count before the count has passed its cap.
public enum SceneDocReader {
    /// Sides, widths, pitches and coordinates in scene pixels (1 pt); `shapes` and `frames` count the whole
    /// doc [mitt].
    public enum Caps {
        public static let fileBytes = 4 << 20
        public static let layers = 16
        public static let palettes = 32
        public static let colors = 31
        public static let paletteStops = 12
        public static let plates = 64
        public static let plateSide = 1024
        public static let shapesPerPlate = 256
        public static let shapes = 16_384
        public static let polygonPoints = 64
        public static let lineWidth = 1.0...64.0
        public static let screenPitch = 3.0...64.0
        public static let sprites = 64
        public static let frameSide = 1024
        public static let framesPerFlipbook = 128
        /// Frames a flipbook plays through `play`: a minute at 24 a second [R50].
        public static let playPerFlipbook = 1440
        public static let shapesPerFrame = 64
        public static let frames = 1536
        public static let places = 96
        public static let lights = 16
        public static let paths = 128
        public static let tracks = 32
        public static let trackKeys = 128
        public static let trackLoop = 600.0
        /// Keys in one way's `out`, and as many in its `into`, and the seconds either takes.
        public static let wayKeys = 48
        public static let waySeconds = 4.0
        /// Seconds a passage's script may play: his way into the place he rests at, or out of it.
        public static let passageSeconds = 1.5
        public static let schedules = 32
        public static let routine = 16
        public static let scripts = 16
        public static let scriptSteps = 32
        public static let coordinate = 4096
        public static let liveliness = 0.08
        /// The share of the time the man's own activities (schedules marked `activity`) may be up, apart from the
        /// events' `liveliness`.
        public static let activities = 0.08
        /// The share of the time a theme's quiet things (schedules marked `quiet`) may be up, apart from the other two.
        public static let quiet = 0.25
        /// The side of the box a quiet schedule's flipbook may have, in scene pixels.
        public static let quietSide = 32
        public static let variants = 8
        public static let mixStops = 8
        public static let mixPlaces = 8
        public static let itemsPerLayer = 256
        /// Items in the whole doc.
        public static let items = 1024
        public static let inputs = 8
        /// Item ids in a script step's `show`, and as many in its `hide`.
        public static let shown = 32
        public static let scriptSchedules = 4
        /// Atoms in a condition.
        public static let atoms = 8
        /// Lines a weather layer's rain splashes on.
        public static let rainLands = 8
        /// A variant's weight, and its `none`; eight of them sum to a finite number.
        public static let weight = 0.0...1000.0

        // Beyond the plan's list: bounds that keep the engine's arithmetic safe and the rules exact.

        /// A tracked flipbook moves at most a scene pixel a tick, 24 a second, by max(|Δx|, |Δy|).
        public static let trackSpeed = 24.0
        /// Scene pixels a rigid ride's key may have him in the air over the ground (`TrackKey.lift`).
        public static let airHeight = 96.0
        /// Scene pixels his height in the air, and his drawn row while he is in it, may change in a tick: about where a
        /// fall of his size ends, so a jump is shown as it falls and not a pixel a tick.
        public static let airStep = 6.0
        /// Seconds a ride may keep him in the air at a time, from the key he leaves the ground at to the one he lands
        /// at, so that no theme holds the alarm off with a flight.
        public static let airSeconds = 3.0
        /// Tracks a script step's list of rides names (`ScriptStep.rides`); one is written as its name.
        public static let rideTracks = 2...8
        /// Frames a second: at most one a tick.
        public static let fps = 24.0
        /// Seconds for a script's step or a hidden or door edge.
        public static let stepSeconds = 600.0
        /// Seconds a hidden step may have him out of sight where he stands.
        public static let hiddenSeconds = 60.0
        /// Points a step may lift his feet over where he stands (`ScriptLift`).
        public static let liftPoints = 64
        /// Things a theme may have him carry (`SceneDoc.carried`), and names a step's `carry` may list.
        public static let carried = 16
        public static let carryNames = 16
        /// A schedule's slot, from a second to a year, so slots counted in milliseconds fit an Int64.
        public static let slotSeconds = 1.0...(366 * 86_400.0)
        /// A schedule's or a variant's salt, small enough that the slot arithmetic never overflows.
        public static let salt = 0...1_000_000
        /// Nesting; a scene needs eight levels at most.
        public static let depth = 32
        /// A schedule at least this windy blows only in a storm: weather, not an event, and outside `liveliness`.
        public static let stormWind = 9.0
        /// Seconds the `back` step of a script the alarm names may take: his way out of it, once the wait is over.
        public static let alarmBack = 2.0
        /// Seconds the steps of a script the alarm names may take from `lit` up to `back`, `held` passed over: the
        /// end it plays once the wait is over after the lighting, with the way back (`alarmBack`) on top.
        public static let alarmLitEnd = 10.0
        /// Courses at once of a thing a question's script lets go (`LayerItem.runsItsCourse`).
        public static let aloft = 4
        /// Seconds the steps of the sending's script before its marked step may take together: the lead a swarm gives him
        /// before the gesture (`LightTimeline.leadSeconds`), in which he frees his hands.
        public static let sendBefore = LightTimeline.leadSeconds
    }

    /// The doc in `data`, or every error found in it. The size comes first, then the text (numbers no
    /// Double holds, nesting too deep), then decoding. While decoding, an unknown key, a name outside its
    /// set or a list past its cap is collected and decoding goes on; a structural error (a missing key, a
    /// value of the wrong type) ends decoding with that error and the ones found before it. The doc's rules
    /// run only on a decoded doc, so a structurally broken file reports its decoding errors and no rule's.
    public static func read(_ data: Data) -> Result<SceneDoc, SceneDocErrors> {
        let (doc, errors) = readAll(data)
        if let doc, errors.isEmpty { return .success(doc) }
        return .failure(SceneDocErrors(errors: errors))
    }

    /// The doc as decoded, whether or not it keeps the rules, and every error `read` would give: for
    /// `cozydev-theme check`, which goes on to the doc's own rules after the reader's. The doc is nil when
    /// the file never decoded (too large, not JSON, a structural error); where decoding refused a value,
    /// the doc holds what stands in for it, as the rules see it. Only a doc with no errors is for the app.
    public static func readAll(_ data: Data) -> (doc: SceneDoc?, errors: [SceneDocError]) {
        guard data.count <= Caps.fileBytes else {
            return (nil, [SceneDocError(path: "", message: "the file is \(data.count) bytes, at most \(Caps.fileBytes)")])
        }
        let textErrors = DocTextCheck.errors(data, maxDepth: Caps.depth)
        if !textErrors.isEmpty { return (nil, textErrors) }

        let sink = DocErrorSink()
        let decoder = JSONDecoder()
        decoder.userInfo[.sceneDocErrors] = sink
        let doc: SceneDoc
        do {
            doc = try decoder.decode(SceneDoc.self, from: data)
        } catch let error as DecodingError {
            return (nil, sink.errors + [describe(error)])
        } catch {
            return (nil, sink.errors + [SceneDocError(path: "", message: "\(error)")])
        }

        // A rule broken where decoding already found something wrong is that thing's consequence (a
        // list past its cap reads as empty, then has too few), so it is not told twice; the rules also
        // skip what stands in for a refused kind.
        let reported = Set(sink.errors.map(\.path))
        let ruled = SceneDocRules.check(doc, reported: reported).filter { !reported.contains($0.path) }
        return (doc, sink.errors + ruled)
    }

    private static func describe(_ error: DecodingError) -> SceneDocError {
        switch error {
        case .keyNotFound(let key, let context):
            return SceneDocError(path: docPath(context.codingPath + [key]), message: "missing")
        case .typeMismatch(let type, let context):
            return SceneDocError(path: docPath(context.codingPath), message: "should be \(name(of: type))")
        case .valueNotFound(let type, let context):
            return SceneDocError(path: docPath(context.codingPath), message: "null where \(name(of: type)) belongs")
        case .dataCorrupted(let context):
            let underlying = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
            return SceneDocError(path: docPath(context.codingPath), message: underlying ?? context.debugDescription)
        @unknown default:
            return SceneDocError(path: "", message: "\(error)")
        }
    }

    private static func name(of type: Any.Type) -> String {
        switch type {
        case is Double.Type: "a number"
        case is Int.Type: "a whole number"
        case is String.Type: "a string"
        case is Bool.Type: "true or false"
        default: String(describing: type).hasPrefix("Array") ? "a list" : "an object"
        }
    }
}
