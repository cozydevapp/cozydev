import CoreGraphics
import CozyCore
import Foundation
import ImageIO
import SceneEngine
import UniformTypeIdentifiers

/// A shot that could not be made: no Metal device, a PNG that would not encode.
public struct ShotError: Error, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// At 2 PNG pixels a point, as the app shows the 1-pt grid on a Retina screen: each scene pixel is a 2 × 2 block
/// (the layer is magnified nearest, as `SceneView`'s is), so one of the man's pixels is 4 × 4.
///
/// A shot is a pure function of its options. The scene's world is seen at a clock that runs with the scene's own:
/// at the scene time s it is `at` − (`seconds` − s), so the shot's moment is `at` at `seconds`. The man is walked
/// there from the clock's start: a fresh scene, its director made at s = 0 where the director starts him, then
/// asked once a tick (1/24 s) up to the shot, so two shots of the same options agree and a sheet's frames are
/// consistent. Forced events age on that clock, and so do the signals: the ones that last (asking, done, urgent,
/// the grill) began at the clock's start, so he has had the whole run to answer them; the moments (a catch, the
/// embers, a milestone) are `eventAge` through their length at the shot, as a forced event is. A signal is not
/// seen before its time. The subagents (agents=7) are there from the clock's start, so the small klumps leave
/// in the run's first seconds, and with home=6 they are done 6 s into it and come home. With --still the run moves and only the shot's own frame stands still: the picture the
/// app shows when motion stops at that moment.
public enum Shot {
    /// The engine's lengths for the signals' moments: the embers after a compaction (Director.emberSeconds), the
    /// milestone's confetti (DocScene.confettiSeconds), and a catch for a theme without a catch script.
    static let emberSeconds: TimeInterval = 3
    static let confettiSeconds: TimeInterval = 20
    static let catchSeconds: TimeInterval = 2.5
    /// The ink #0e1430 under every scene.
    static let ink: (r: UInt8, g: UInt8, b: UInt8) = (0x0e, 0x14, 0x30)

    public static func png(scene: URL, options: ShotOptions) throws -> Data {
        try png(scene: scene, options: options, layers: nil)
    }

    /// The shot with only the given layers over the ink, for tests.
    static func png(scene: URL, options: ShotOptions, layers: [Int]?) throws -> Data {
        try encode(try picture(file: try sceneFile(scene), options: options, layers: layers))
    }

    /// A theme folder is baked first, and its scene file is shot; a file is shot as it is.
    static func sceneFile(_ scene: URL) throws -> URL {
        var isFolder: ObjCBool = false
        if FileManager.default.fileExists(atPath: scene.path, isDirectory: &isFolder), isFolder.boolValue {
            return URL(fileURLWithPath: try Bake.bake(folder: scene).outputPath)
        }
        return scene
    }

    /// The doc of a scene file, read through the reader with the file's size checked first.
    static func doc(_ file: URL) throws -> SceneDoc {
        try SceneFiles.shared.doc(file)
    }

    /// The first layer of a kind in a scene file.
    static func layer(_ kind: LayerKind, of file: URL) throws -> Int? {
        try doc(file).layers.firstIndex { $0.kind == kind }
    }

    /// One renderer for the process: the device, its queue and the shader library are made once.
    private static let renderer = Result { try SceneRenderer.make() }

    /// Draws share the renderer: its pipeline cache has a lock of its own, and its queue takes command buffers
    /// from several threads at once. `cost` holds it alone.
    private static let hold = RendererHold()

    /// The renderer while `body` draws with it, beside any other draw. Not to be taken inside another hold.
    static func withRenderer<T>(_ body: (SceneRenderer) throws -> T) throws -> T {
        try hold.shared { try body(try made()) }
    }

    /// The renderer while `body` draws with it and nothing else draws: for `cost`, which reads the GPU time the
    /// process spends.
    static func withRendererAlone<T>(_ body: (SceneRenderer) throws -> T) throws -> T {
        try hold.exclusive { try body(try made()) }
    }

    private static func made() throws -> SceneRenderer {
        do {
            return try renderer.get()
        } catch {
            throw ShotError("no Metal renderer: \(error)")
        }
    }

    /// The shot as an image, two PNG pixels a point, with its text when asked.
    static func picture(file: URL, options: ShotOptions, layers: [Int]? = nil) throws -> CGImage {
        try withRenderer { renderer in
            let run = try ShotRun(file: file, options: options, renderer: renderer)
            let image = run.render(at: options.seconds, still: options.still, layers: layers)
            return try magnified(image, text: options.text ? run.scene.textRim(at: options.at) : nil)
        }
    }

    /// The layers laid over the ink (`RGBAImage.opaque(over:)`, so a light of alpha 0 adds to it), each scene pixel a
    /// 2 × 2 block (drawn with no interpolation, so nearest), then the prose when `text` gives its rim.
    private static func magnified(_ image: RGBAImage, text rim: Double?) throws -> CGImage {
        let w = image.width, h = image.height
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        let flat = image.opaque(over: ink)
        for i in 0..<(w * h) { for c in 0..<3 { rgba[4 * i + c] = flat[3 * i + c] } }
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
            let layers = CGImage(
                width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent),
            let context = CGContext(
                data: nil, width: 2 * w, height: 2 * h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw ShotError("no \(2 * w) × \(2 * h) image") }
        context.interpolationQuality = .none
        context.draw(layers, in: CGRect(x: 0, y: 0, width: 2 * w, height: 2 * h))
        if let rim { TextOverlay.draw(into: context, width: Double(w), height: Double(h), rim: rim) }
        guard let made = context.makeImage() else { throw ShotError("no \(2 * w) × \(2 * h) image") }
        return made
    }

    /// PNG bytes, the same for the same image.
    static func encode(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw ShotError("ImageIO makes no PNG")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ShotError("the PNG did not encode") }
        return data as Data
    }
}

/// The events a shot forces, each at its share of its length at the shot, ageing with the clock before it; the
/// rainbow, which has no length, only on or off.
struct Forcing {
    struct Event {
        var kind: String
        var seed: Int
        /// Seconds into it at the shot.
        var age: TimeInterval
        var length: TimeInterval
        /// Its place among the shot's forcings, counted up from 0: the slot it is forced in.
        var slot: Int
    }

    var events: [Event] = []
    var rainbow = false
    var at: Date

    init(options: ShotOptions, doc: SceneDoc) {
        at = options.at
        for kind in options.events {
            if kind == "rainbow" {
                rainbow = true
                continue
            }
            let length = Self.length(of: kind, doc: doc)
            // A share of 1, or past it, would have ended the event: it is held just inside its length.
            let share = options.eventAge.isFinite ? max(0, options.eventAge) : 0
            let age = min(share * length, length.nextDown)
            events.append(Event(kind: kind, seed: Self.seed(kind), age: age, length: length, slot: events.count))
        }
    }

    /// How long a forced kind lasts (`SkyEvents.forcedLength`), which the remote forces by too.
    static func length(of kind: String, doc: SceneDoc) -> TimeInterval {
        SkyEvents.forcedLength(of: kind, doc: doc)
    }

    /// The seed a kind is forced with (`SkyEvents.forcedSeed`).
    static func seed(_ kind: String) -> Int {
        SkyEvents.forcedSeed(kind)
    }

    /// The snapshot with each forced kind in place of whatever of that kind was up, and a forced comet's place.
    func apply(_ world: inout WorldSnapshot, place: Place) {
        let shift = world.date.timeIntervalSince(at)
        for event in events {
            world.events.removeAll { $0.kind == event.kind }
            if event.kind == "comet" { world.comet = nil }
            let age = event.age + shift
            guard age >= 0, age < event.length else { continue }
            world.events.append(
                ActiveEvent(kind: event.kind, seed: event.seed, age: age, length: event.length, slot: event.slot))
            if event.kind == "comet" {
                world.comet = SkyEvents.cometPosition(seed: event.seed, at: world.date, place: place)
            }
        }
        if rainbow { world.rainbow = true }
    }
}

/// The shot's signals on the shot's clock.
struct TimedSignals {
    var all: SceneSignals

    init(options: ShotOptions, doc: SceneDoc) throws {
        let start = options.at.addingTimeInterval(-options.seconds)
        do {
            all = try SceneSignals.parse(options.signals, now: start)
        } catch let error as SceneSignalsError {
            throw ShotOptionsError("--signals: no signal called \(error.word)")
        }
        func moment(_ length: TimeInterval) -> Date { options.at.addingTimeInterval(-options.eventAge * length) }
        if all.lastTenthAt != nil {
            let steps = doc.tenthScript.flatMap { doc.scripts[$0]?.steps } ?? []
            let total = steps.reduce(0) { $0 + ($1.seconds.isFinite ? max(0, $1.seconds) : 0) }
            all.lastTenthAt = moment(total > 0 ? total : Shot.catchSeconds)
        }
        // "embers" is a compaction's end timed to the shot; "compacted=<s>" keeps its own moment in the run.
        if all.compactedAt == start { all.compactedAt = moment(Shot.emberSeconds) }
        if all.milestoneAt != nil { all.milestoneAt = moment(Shot.confettiSeconds) }
    }

    /// What the window says at a moment of the run: nothing that has not happened yet.
    func seen(at date: Date) -> SceneSignals {
        var signals = all
        if let since = signals.waitingSince, since > date {
            signals.waiting = .none
            signals.waitingSince = nil
        }
        if let at = signals.lastTenthAt, at > date { signals.lastTenthAt = nil }
        if let at = signals.compactingSince, at > date { signals.compactingSince = nil }
        if let at = signals.compactedAt, at > date { signals.compactedAt = nil }
        if let at = signals.milestoneAt, at > date { signals.milestoneAt = nil }
        // The subagents are done at their moment: the scene is told the count, as the app's windows tell it.
        if let at = signals.agentsHomeAt, at <= date { signals.agents = 0 }
        signals.agentsHomeAt = nil
        return signals
    }
}

/// A fresh scene for a shot's options, walked tick by tick from the clock's start and drawn at the moments asked,
/// in order: the run a shot makes, which `cozydev-theme check` also draws several frames of. The scene's world is
/// seen at the clock `at` − (`seconds` − s), as a shot's is.
final class ShotRun {
    /// The clock the scene's world is seen at, which the run moves tick by tick.
    private final class Clock {
        var date: Date
        init(_ date: Date) { self.date = date }
    }

    let scene: DocScene
    let options: ShotOptions
    private let renderer: SceneRenderer
    private let signals: TimedSignals
    private let clock: Clock
    private let start: Date
    private let man: Int?
    /// The next tick the walk asks for.
    private var tick = 0

    /// The scene of a scene file, read through the reader, and then made as the doc's is.
    convenience init(
        file: URL, options: ShotOptions, renderer: SceneRenderer, change: ((inout SceneDoc) -> Void)? = nil
    ) throws {
        try self.init(doc: try SceneFiles.shared.doc(file), options: options, renderer: renderer, change: change)
    }

    /// The scene of a doc the reader took, made for the options and prepared; the renderer must be held
    /// (`Shot.withRenderer`) while the run lives. `change` alters the doc first, for the checks that draw a theme
    /// with something left out: M2 with its screens off, A2 with no lamp.
    init(
        doc: SceneDoc, options: ShotOptions, renderer: SceneRenderer, change: ((inout SceneDoc) -> Void)? = nil
    ) throws {
        self.options = options
        self.renderer = renderer
        let start = options.at.addingTimeInterval(-options.seconds)
        self.start = start
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = options.timeZone
        var inputs = WorldInputs()
        inputs.place = options.place
        inputs.weather = options.weather
        inputs.weatherAt = options.weather.map { _ in start }
        inputs.kp = options.kp
        inputs.iss = options.iss ? ShotOptions.issElements : nil
        inputs.lastRainAt = options.rainedMinutes.map { options.at.addingTimeInterval(-60 * $0) }
        let world = inputs
        let clock = Clock(start)
        self.clock = clock
        var doc = doc
        change?(&doc)
        scene = DocScene(doc: doc, world: { world }, calendar: calendar, pinnedDate: { clock.date })
        let forced = Forcing(options: options, doc: scene.doc)
        scene.adjustWorld = { forced.apply(&$0, place: world.place) }
        // A shot is a single picture: its lights stand as if their conditions had held long.
        scene.lightsSettled = true
        try scene.prepare(renderer)
        signals = try TimedSignals(options: options, doc: scene.doc)
        man = scene.doc.layers.firstIndex { $0.kind == .man }
    }

    /// The world's date at the scene time `s`: the shot's own moment at its own time.
    func date(at s: Double) -> Date {
        s == options.seconds ? options.at : start.addingTimeInterval(s)
    }

    /// The frame at the scene time `s`, at the run's size, with the options' text edge. With --everyday it is in
    /// everyday motion, unless the shot stands still (--still) or this frame does.
    func frame(at s: Double, still: Bool = false) -> SceneFrame {
        let date = date(at: s)
        // A run's motion is what its options say: where it is everyday it can come back, and nowhere else.
        let everyday = options.everyday && !options.still && !still
        return SceneFrame(
            width: options.width, height: options.height, time: s, date: date, still: still, light: options.light,
            view: 1, signals: signals.seen(at: date), everyday: everyday, textRight: options.textRight,
            everydayCanReturn: everyday)
    }

    /// Walks the ticks before `s` not yet walked: the man's layer asked once a tick, which updates his director
    /// (every layer when there is no man), then `each` given the tick's frame.
    func walk(to s: Double, each: ((SceneFrame) -> Void)? = nil) {
        while true {
            let at = Double(tick) / Double(FrameSchedule.ticksPerSecond)
            guard at < s else { return }
            clock.date = date(at: at)
            let frame = frame(at: at)
            for layer in man.map({ [$0] }) ?? Array(scene.layers.indices) {
                _ = scene.revision(layer: layer, frame: frame)
            }
            each?(frame)
            tick += 1
        }
    }

    /// The layers at the scene time `s`, every one or the given ones, over transparency, a pixel a scene pixel with
    /// the man's figure drawn at the same scale; the run is walked there first.
    func render(at s: Double, still: Bool, layers: [Int]? = nil) -> RGBAImage {
        walk(to: s)
        clock.date = date(at: s)
        let frame = frame(at: s, still: still)
        return OffscreenRender.render(
            scene, renderer: renderer, width: options.width, height: options.height, frame: { _ in frame },
            layers: layers, coarse: options.coarse)
    }
}
