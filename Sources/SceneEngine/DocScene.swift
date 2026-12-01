import Foundation
import Metal
import CozyCore

/// A scene file that did not load: the file and every error the reader found, the first one named.
public struct DocSceneError: Error, CustomStringConvertible {
    public var file: URL
    public var errors: [SceneDocError]

    public init(file: URL, errors: [SceneDocError]) {
        self.file = file
        self.errors = errors
    }

    public var description: String {
        guard let first = errors.first else { return "\(file.path): the scene did not load" }
        let at = first.path.isEmpty ? "" : "\(first.path): "
        let more = errors.count > 1 ? " (and \(errors.count - 1) more)" : ""
        return "\(file.path): \(at)\(first.message)\(more)"
    }
}

/// A scene built from a SceneDoc: the theme's plates and flipbooks at its places, the engine's own layers
/// with the theme's params, and the man, who is cozydev's, wherever the director puts him in each window.
///
/// The world is one snapshot a tick, shared by every window. What differs between windows is kept by the
/// frame's `view`: one `Director` per view, made on the view's first frame and resized with its layer, so
/// each window's man answers its own signals. Each layer reports a revision built from what its pixels
/// depend on, so a due layer that would come out the same is not redrawn.
///
/// Lengths are scene pixels of 1 pt. A place or an anchor counts x from the layer's left edge (from its right
/// with `fromRight`) and y upward from the horizon row, and an item's box has its top left there. The man is
/// pixel art at `SceneGrid.manScale` scene pixels a pixel of his own; nothing else is.
public final class DocScene: SceneContent {
    public let doc: SceneDoc
    public let layers: [SceneLayerSpec]

    private let world: () -> WorldInputs
    private let calendar: Calendar
    private let pinnedDate: (() -> Date)?
    /// Changes each snapshot after the tracker made it: for tests that set the sun, the wind or the storm, and for
    /// `cozydev-theme shot`, which forces events, the rainbow and the comet. The app sets it only with the developer
    /// switch on, for the remote's `event`.
    public var adjustWorld: ((inout WorldSnapshot) -> Void)?
    /// What the person's look sets per part of the day: its shadow is added to the theme's rim (`textRim(at:)`), and
    /// its dimming taken from the sky (`skyLook(_:)`).
    public var tune = SceneTune()

    private var tracker = WorldTracker()
    private var moment: Moment?
    /// The world's inputs or adjustments changed since `moment` was made (`worldChanged()`), so the next frame
    /// makes it again even on the same tick and day.
    private var momentIsStale = false
    private var views: [Int: ViewState] = [:]
    /// The palettes by name, and each one's stops as numbers in that order, read once.
    let paletteNames: [String]
    let paletteIndex: [String: Int]
    let paletteStops: [[(elevation: Double, colors: [SIMD3<Double>])]]
    /// Each layer's palettes, as indices into `paletteNames`, in order: the ones its revision follows. The palettes of
    /// the alarm's light (`LayerItem.alarmLight`) it follows only while a draw is in them (`revision`).
    let layerPalettes: [[Int]]
    /// Each layer's fades toward the text's edge, each once, in the items' order: the ramps its revision follows.
    let layerFades: [[ItemFade]]
    /// Each layer holds an item in the alarm's light (`LayerItem.alarmLight`), whose draws' palettes its revision
    /// follows; no other layer looks at its draws' lights.
    let layerLights: [Bool]
    /// The doc's tracks with their keys sorted by t, each layer's items with their variants' stops sorted by
    /// wind, and the rim's stops sorted by elevation, so nothing is sorted a frame.
    let tracks: [String: Track]
    let items: [[LayerItem]]
    let rim: [RimStop]
    /// The sky's stops and saturation, from the first sky layer's params, which every layer over the sky
    /// mixes its colours into.
    let skyStops: SkyStops
    let skySaturation: Double
    /// What the first weather layer's params say falls whatever the weather; nil lets fall what the weather says.
    /// The rain, the sea's rings and the drops on his cap all follow it through `rainLook`.
    let falls: WeatherParams.Falls?
    /// Each thing he may carry, its plate turned into his overlay's pixels as the theme loads (`CarriedSprites`).
    let carriedSprites: [String: IndexedSprite]
    /// Each thing he may carry as it stands on the ground (`downDraw`): its `down` plate, or its plate without one,
    /// turned into pixels as the theme loads.
    let downSprites: [String: IndexedSprite]
    /// The ids of the items the doc marks `hidden`: what a script alone brings into sight, and all the state's `shown`
    /// lists.
    let hiddenItems: Set<String>
    /// A carried thing's palette as his overlay takes it, by its index in `paletteNames`: the blended bytes it was
    /// made from, so it is made again only when the palette changes.
    var carriedPalettes: [Int: (bytes: [UInt8], rgba: [UInt32])] = [:]
    /// What `prepare` made.
    var gpu: ThemeGPU?
    var skyGPU: SkyGPU?
    var weatherGPU: WeatherGPU?
    var eventsGPU: EventsGPU?
    /// The stars' chart of the last minute drawn.
    var starChartCache: StarChart?
    /// The garden's sprite as last composed and what it shows (`gardenDraw`), and the garden's day as last asked
    /// of the calendar (`gardenDay`).
    var gardenCache: (key: GardenKey, sprite: IndexedSprite)?
    var knownGardenDay: (name: String, from: Date, until: Date)?
    /// How many times the garden's sprite has been composed, for the tests: once for each garden it showed.
    var gardenComposes = 0
    /// For the tests' oracle only: the events print every screen solid where its tone shows, so a pixel partly
    /// covered in the real frame but whole here is a halftone dot's rim, not a fade. The app never sets it.
    var eventScreensSolid = false
    /// For the tests only: every cloud drawn over the whole layer instead of its tight quad. The app never sets it.
    var cloudQuadsWhole = false
    /// Every ask of a lights layer settles every light, as if its condition had held long: for the tools that draw
    /// single pictures (`ShotRun`). The app never sets it, and a light then fades over its `fade` in each window.
    public var lightsSettled = false

    /// The world at one tick: its snapshot and the palettes blended at its sun.
    struct Moment {
        var tick: Int
        var time: TimeInterval
        var date: Date
        var place: Place
        /// What the snapshot was made from, for the scene's state; nothing drawn reads it.
        var inputs: WorldInputs
        var world: WorldSnapshot
        var palettes: BlendedPalettes
        /// How far the clouds have gone, in seconds at no wind: the clock's seconds, each times 1 + wind / 5 as it
        /// blew then (clouds.ts:24). Added up from one tick to the next in `Double`, so the clouds speed up and slow
        /// down with the faded wind and never jump.
        var cloudTravel: Double
    }

    /// One window's man and what was last planned for its layers.
    private final class ViewState {
        var director: Director
        var width: Int
        var height: Int
        /// What `output` was asked with. The signals are among it since the direction carries the garden's show,
        /// which follows the day's count: a frame of the same tick with another count has its own garden.
        var key: (time: TimeInterval, date: Date, signals: SceneSignals)?
        var output: DirectorOutput?
        /// The world `output` was asked in, what it was made from, and the signals it was asked with: the view's
        /// state is of this tick, whatever tick another window has moved the shared world on to since.
        var seen: (world: WorldSnapshot, inputs: WorldInputs, signals: SceneSignals)?
        /// The lantern as of `output` (`DocScene.lanternKey`).
        var lantern: Int?
        var plans: [Int: (key: PlanKey, plan: LayerPlan)] = [:]
        /// Each lights layer's fades in this window (DocScene+Lights.swift).
        let lights = LightFades()

        init(director: Director, width: Int, height: Int) {
            self.director = director
            self.width = width
            self.height = height
        }
    }

    private struct PlanKey: Equatable {
        var time: TimeInterval
        var date: Date
        var width: Int
        var height: Int
        var signals: SceneSignals
        /// A still frame draws an urgent alarm's light whole and steady, so it is not the moving frame's plan.
        var still: Bool
    }

    /// What one layer draws this frame. Its hash, with the size and the palettes it uses, is its revision.
    enum LayerPlan: Hashable {
        case items([ItemDraw])
        /// The man, nil while he is inside, his klump, nil while it is under his cap, the small klumps on their
        /// way, and the thing he set down, nil while none stands on the ground.
        case man(ManDraw?, KlumpDraw?, [SmallDraw], SetDown?)
        /// An engine kind's params for its shader (DocScene+Sky.swift, DocScene+Weather.swift, DocScene+Events.swift).
        case engine(EngineDraw)
    }

    /// The doc is used as given: one loaded from a file goes through `load`, which reads it with the reader.
    /// `world` is asked once a tick; `pinnedDate` fixes the clock the world is seen at.
    public init(
        doc: SceneDoc, world: @escaping () -> WorldInputs, calendar: Calendar = .current,
        pinnedDate: (() -> Date)? = nil
    ) {
        self.doc = doc
        self.world = world
        self.calendar = calendar
        self.pinnedDate = pinnedDate
        // Only an engine kind may coarsen, whatever the flag says: plates, flipbooks and the man keep their size.
        let scripted = Set(doc.scripts.values.flatMap { $0.steps.flatMap { $0.show + $0.hide } })
        layers = doc.layers.map { layer in
            let follows = Self.followsMan(layer, alarm: doc.alarm, scripted: scripted)
            return SceneLayerSpec(
                name: layer.name, cadence: Self.cadence(layer),
                coarsens: layer.kind.isEngine && layer.coarsens, isMan: layer.kind == .man,
                followsMan: follows, readsLantern: !follows && Self.readsLantern(layer))
        }
        let names = doc.palettes.keys.sorted()
        let index = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($0.element, $0.offset) })
        paletteNames = names
        paletteIndex = index
        paletteStops = names.map { Self.parse(doc.palettes[$0]!) }
        layerPalettes = doc.layers.map { layer in
            var used = Set<Int>()
            for item in layer.items {
                let books = [item.sprite].compactMap { $0 } + (item.variants?.sprites ?? [])
                let palettes = [item.plate.flatMap { doc.plates[$0]?.palette }] + books.map { doc.sprites[$0]?.palette }
                for name in palettes.compactMap({ $0 }) { if let i = index[name] { used.insert(i) } }
            }
            return used.sorted()
        }
        layerLights = doc.layers.map { layer in layer.items.contains { $0.alarmLight != nil } }
        layerFades = doc.layers.map { layer in
            layer.items.compactMap(\.fade).reduce(into: [ItemFade]()) { if !$0.contains($1) { $0.append($1) } }
        }
        tracks = doc.tracks.mapValues { Track(loop: $0.loop, keys: $0.keys.sorted { $0.t < $1.t }) }
        items = doc.layers.map { layer in
            layer.items.map { item in
                var sorted = item
                sorted.variants?.stops.sort { $0.wind < $1.wind }
                return sorted
            }
        }
        rim = doc.rim.sorted { $0.elevation < $1.elevation }
        var sky = SkyParams()
        if case .sky(let given) = doc.layers.first(where: { $0.kind == .sky })?.params { sky = given }
        skyStops = SkyStops(sky.stops ?? SkyParams.defaultStops)
        let saturation = sky.saturation ?? SkyParams.defaultSaturation
        skySaturation = saturation.isFinite ? min(max(saturation, 0), 2) : SkyParams.defaultSaturation
        if case .weather(let weather) = doc.layers.first(where: { $0.kind == .weather })?.params {
            falls = weather.falls
        } else {
            falls = nil
        }
        carriedSprites = doc.carried.compactMapValues { thing in doc.plates[thing.plate].map(CarriedSprites.raster) }
        hiddenItems = Set(doc.layers.flatMap { $0.items.filter(\.hidden).map(\.id) })
        downSprites = doc.carried.compactMapValues { thing in
            doc.plates[thing.down ?? thing.plate].map(CarriedSprites.raster)
        }
    }

    /// Reads a scene file through the reader, at most `SceneDocReader.Caps.fileBytes` of it, and makes its
    /// scene; a file too large, unreadable or refused by the reader throws a `DocSceneError` naming the first error.
    public static func load(
        _ url: URL, world: @escaping () -> WorldInputs, calendar: Calendar = .current,
        pinnedDate: (() -> Date)? = nil
    ) throws -> DocScene {
        try load(read(url), from: url, world: world, calendar: calendar, pinnedDate: pinnedDate)
    }

    /// A scene file's bytes, read once: only a regular file (through a link, if it is one), so a FIFO or a device
    /// is refused before it is opened, and at most `SceneDocReader.Caps.fileBytes` of it, one byte more telling
    /// that it is too large. Throws a `DocSceneError` saying why.
    public static func read(_ url: URL) throws -> Data {
        let cap = SceneDocReader.Caps.fileBytes
        func refused(_ message: String) -> DocSceneError {
            DocSceneError(file: url, errors: [SceneDocError(path: "", message: message)])
        }
        let target = url.resolvingSymlinksInPath()
        let values: URLResourceValues
        do {
            values = try target.resourceValues(forKeys: [.isRegularFileKey])
        } catch {
            throw refused("cannot be read: \(error.localizedDescription)")
        }
        guard values.isRegularFile == true else { throw refused("cannot be read: not a regular file") }
        let data: Data
        do {
            let handle = try FileHandle(forReadingFrom: target)
            defer { try? handle.close() }
            data = try handle.read(upToCount: cap + 1) ?? Data()
        } catch {
            throw refused("cannot be read: \(error.localizedDescription)")
        }
        guard data.count <= cap else { throw refused("the file is over \(cap) bytes") }
        return data
    }

    /// As `read(_:)`, but with `followsLinks` false through `PlainFile`: a link is refused, and a FIFO never waits.
    /// Throws a `DocSceneError` either way.
    public static func read(_ url: URL, followsLinks: Bool) throws -> Data {
        let cap = SceneDocReader.Caps.fileBytes
        func refused(_ message: String) -> DocSceneError {
            DocSceneError(file: url, errors: [SceneDocError(path: "", message: message)])
        }
        do {
            return try PlainFile.read(url, limit: cap, followsLinks: followsLinks)
        } catch PlainFile.Refusal.tooLarge {
            throw refused("the file is over \(cap) bytes")
        } catch PlainFile.Refusal.notPlain {
            throw refused("cannot be read: not a plain file")
        } catch PlainFile.Refusal.missing {
            throw refused("cannot be read: no such file")
        } catch PlainFile.Refusal.unreadable(let reason) {
            throw refused("cannot be read: \(reason)")
        } catch {
            throw refused("cannot be read: \(error.localizedDescription)")
        }
    }

    /// The first half of `load(_:from:world:calendar:pinnedDate:)`: the cap and the reader, with no scene made.
    /// Safe off the main thread: it touches no shared state and `SceneDoc` is Sendable.
    public static func decode(_ data: Data, from url: URL) throws -> SceneDoc {
        let cap = SceneDocReader.Caps.fileBytes
        guard data.count <= cap else {
            throw DocSceneError(file: url, errors: [SceneDocError(path: "", message: "the file is over \(cap) bytes")])
        }
        switch SceneDocReader.read(data) {
        case .success(let doc): return doc
        case .failure(let refused): throw DocSceneError(file: url, errors: refused.errors)
        }
    }

    /// The scene of a file's bytes, as `read` gives them, through the reader; `url` names the file in the errors.
    public static func load(
        _ data: Data, from url: URL, world: @escaping () -> WorldInputs, calendar: Calendar = .current,
        pinnedDate: (() -> Date)? = nil
    ) throws -> DocScene {
        DocScene(doc: try decode(data, from: url), world: world, calendar: calendar, pinnedDate: pinnedDate)
    }

    // MARK: SceneContent

    public func prepare(_ renderer: SceneRenderer) throws {
        if gpu == nil { gpu = try ThemeGPU(doc: doc, renderer: renderer) }
        if skyGPU == nil { skyGPU = try SkyGPU(renderer: renderer) }
        if weatherGPU == nil { weatherGPU = try WeatherGPU(renderer: renderer) }
        if eventsGPU == nil { eventsGPU = try EventsGPU(renderer: renderer) }
    }

    /// A layer's cadence: on change for 0, else every that many ticks up to a minute. The man's layer is due every
    /// tick, as the reader insists: it is the clock his director and his klump move by, and in the alarm, which runs
    /// the link for his layer alone, the only one.
    static func cadence(_ layer: LayerDoc) -> LayerCadence {
        if layer.kind == .man { return .everyTicks(1) }
        return layer.cadence <= 0 ? .onChange : .everyTicks(min(layer.cadence, 1440))
    }

    /// Whether the layer's pixels can change with the man, so the alarm looks at it with each of his frames: the
    /// lantern's beam, which the director lights; a fire, smoke or light whose atoms name him, his pour or the
    /// lantern, and a light that stands on a thing a script shows; and a theme layer with an item that swings with a
    /// door, stands by him or follows him, is hidden until a script shows it, is shown or hidden by a script, or whose
    /// atoms name him, his pour or the lantern (`asksTheDirector`). The man's own layer moves anyway.
    static func followsMan(_ layer: LayerDoc, alarm: AlarmSpec, scripted: Set<String>) -> Bool {
        switch layer.kind {
        case .man: return false
        case .beam: return true
        case .plates, .sprites:
            return layer.items.contains { item in
                item.door != nil || item.byMan || item.followsMan || item.hidden || scripted.contains(item.id)
                    || asksTheDirector(item.when)
            }
        default:
            if layer.name == alarm.beamLayer { return true }
            switch layer.params {
            case .fire(let fire)?: return asksTheDirector(fire.when) || asksTheDirector(fire.smoke?.when)
            case .smoke(let smoke)?: return asksTheDirector(smoke.when)
            case .lights(let lights)?: return lights.lights.contains { $0.on != nil || asksTheDirector($0.when) }
            default: return false
            }
        }
    }

    /// Whether the layer's draw reads the lantern (`lantern(_:frame:moment:)`) without otherwise following the man:
    /// a sea with lit places, whose glow on them is the lantern's. The beam reads it too, and follows him anyway.
    static func readsLantern(_ layer: LayerDoc) -> Bool {
        guard layer.kind == .sea, case .sea(let sea)? = layer.params else { return false }
        return !(sea.lights ?? []).isEmpty
    }

    /// What the alarm watches of the lantern for the layers that read it: the director's light, whether it sweeps,
    /// and, while an urgent light fades in over its 2 s, the fade in eighths, so a sea glowing with it follows the
    /// fade in a few steps and ends on its last.
    static func lanternKey(_ output: DirectorOutput, signals: SceneSignals, date: Date) -> Int {
        var hasher = Hasher()
        hasher.combine(output.light)
        hasher.combine(output.lightSweeps)
        if output.light == .urgent, signals.waiting == .asking, let since = signals.waitingSince {
            let fade = smoothstep(0, 2, date.timeIntervalSince(since) - SceneSignals.urgentAfter)
            hasher.combine(Int((fade * 8).rounded(.down)))
        }
        return hasher.finalize()
    }

    public func lantern(view: Int) -> Int? {
        views[view]?.lantern
    }

    public func alarmTail(view: Int) -> (seconds: TimeInterval, rests: Bool)? {
        guard let output = views[view]?.output, let seconds = output.alarmTail else { return nil }
        return (seconds, output.alarmRests)
    }

    /// A theme layer's revision is what it draws (each item's source, frame and spot), its size and the blended
    /// palettes it uses. An engine layer's is its size, its grid and its `EngineDraw`, which holds every input its
    /// shader reads, rounded as finely as its pixels can show. The man's layer draws nothing, so its revision is
    /// only its size: asking it still updates his director, and his overlay follows `figureDraws` instead.
    public func revision(layer: Int, frame: SceneFrame) -> Int? {
        guard doc.layers.indices.contains(layer) else { return nil }
        var hasher = Hasher()
        hasher.combine(layer)
        hasher.combine(frame.width)
        hasher.combine(frame.height)
        hasher.combine(frame.coarse)
        let plan = plan(layer: layer, frame: frame)
        if case .man = plan { return hasher.finalize() }
        hasher.combine(plan)
        if case .items(let draws) = plan {
            // A fading item's ramp follows the text's edge, which the plan does not hold: the ramp itself, so a
            // text edge that moves while there is no ramp (no strip) draws nothing new.
            for fade in layerFades[layer] {
                let ramp = fade.ramp(textRight: frame.textRight, width: Double(frame.width))
                hasher.combine(ramp?.gone)
                hasher.combine(ramp?.solid)
            }
            let palettes = moment(for: frame).palettes
            for index in layerPalettes[layer] { hasher.combine(palettes.bytes[index]) }
            // The palette of the alarm's light a draw is in: only while it shows, so a new urgent palette draws
            // nothing new while a question is asked.
            if layerLights[layer] {
                for draw in draws {
                    if let light = draw.light, palettes.bytes.indices.contains(light.to) { hasher.combine(palettes.bytes[light.to]) }
                }
            }
        }
        return hasher.finalize()
    }

    public func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {
        guard doc.layers.indices.contains(layer), let gpu else { return }
        switch plan(layer: layer, frame: frame) {
        case .items(let draws): encodeItems(draws, frame: frame, palettes: moment(for: frame).palettes, gpu: gpu, into: encoder)
        // The man is drawn in his own overlay (`figureDraws`); his layer keeps its place in the order.
        case .man: return
        case .engine(let draw): encodeEngine(draw, frame: frame, into: encoder)
        }
    }

    /// A theme layer drawn from these item states and no others, in their order, with the palettes of `frame`. It
    /// asks the director nothing, so it can draw what a layer drew at an earlier tick. An engine layer or the man's
    /// draws nothing, and so does a state whose item the layer does not hold or whose source the doc does not. For
    /// the tools: the app never draws through it.
    public func encode(layer: Int, items: [ItemState], frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {
        guard doc.layers.indices.contains(layer), !doc.layers[layer].kind.isEngine, doc.layers[layer].kind != .man,
            let gpu
        else { return }
        let declared = items.isEmpty ? [] : self.items[layer]
        let draws = items.compactMap { state -> ItemDraw? in
            guard let item = declared.first(where: { $0.id == state.item }) else { return nil }
            let isPlate = item.plate != nil
            let palette = isPlate ? doc.plates[state.source]?.palette : doc.sprites[state.source]?.palette
            guard let palette else { return nil }
            return ItemDraw(
                item: state.item, copy: state.copy, source: state.source, isPlate: isPlate, palette: paletteIndex(of: palette),
                frame: state.frame, x: state.x, y: state.y, mirrored: state.mirrored, fade: isPlate ? nil : item.fade)
        }
        encodeItems(draws, frame: frame, palettes: palettes(for: frame), gpu: gpu, into: encoder)
    }

    /// The palettes `moment(for:)` blends for a frame, without making the frame the scene's moment: the moment's own
    /// when it is of the frame's tick, else blended at the sun of a snapshot for the frame's own date, in the world the
    /// scene is given now, made on a copy of the tracker, so a frame of an earlier tick changes nothing the next tick
    /// draws.
    func palettes(for frame: SceneFrame) -> BlendedPalettes {
        let time = frame.time.isFinite ? min(max(frame.time, -1e12), 1e12) : 0
        let tick = Int((time * Double(FrameSchedule.ticksPerSecond)).rounded())
        let date = pinnedDate?() ?? frame.date
        if !momentIsStale, let moment, moment.tick == tick,
            abs(moment.date.timeIntervalSince(date)) < 1 / Double(FrameSchedule.ticksPerSecond)
        {
            return moment.palettes
        }
        var tracker = self.tracker
        var snapshot = tracker.snapshot(world(), at: frame.date, calendar: calendar, themeSchedules: doc.schedules)
        adjustWorld?(&snapshot)
        return Self.blendPalettes(paletteStops, at: snapshot.sun.elevation, previous: nil)
    }

    /// A layer whose plan is nothing: an engine kind with nothing to show (`.nothing`), the man's layer, whose
    /// figure the overlays draw, or a theme layer with no item to draw.
    public func drawsNothing(layer: Int, frame: SceneFrame) -> Bool {
        guard doc.layers.indices.contains(layer), gpu != nil else { return true }
        switch plan(layer: layer, frame: frame) {
        case .items(let draws): return draws.isEmpty
        case .man: return true
        case .engine(let draw): return draw == .nothing
        }
    }

    /// Where the layer draws, from the boxes its plan already holds: each engine kind's quads are drawn over their
    /// `box` (the stars' lines and stars stop at the horizon, as their box does), the items inside the scissor of
    /// their box. The sky covers the whole layer, as the rain does until someone says where the text ends: then it
    /// falls only right of that. The man's layer draws nothing.
    public func box(layer: Int, frame: SceneFrame) -> LayerBox? {
        guard doc.layers.indices.contains(layer), gpu != nil else { return nil }
        switch plan(layer: layer, frame: frame) {
        case .items(let draws):
            var union: LayerBox?
            for draw in draws {
                let size = draw.isPlate
                    ? doc.plates[draw.source].map { ($0.width, $0.height) } : doc.sprites[draw.source].map { ($0.width, $0.height) }
                guard let size else { continue }
                let box = LayerBox(x0: draw.x, y0: draw.y, x1: draw.x + size.0, y1: draw.y + size.1)
                union = union.map { $0.union(box) } ?? box
            }
            return union
        case .man:
            return nil
        case .engine(let draw):
            switch draw {
            case .nothing, .sky: return nil
            case .weather(let d, _): return d.box.x > 0 ? LayerBox(d.box) : nil
            case .aurora(let d): return LayerBox(d.box)
            case .sun(let d): return LayerBox(d.box)
            case .moon(let d): return LayerBox(d.box)
            case .stars(let d, _, _): return LayerBox(d.box)
            case .clouds(let d, _): return LayerBox(d.box)
            case .sea(let d): return LayerBox(d.box)
            case .beam(let d): return LayerBox(d.box)
            case .fire(let fire, let smoke):
                let boxes = [fire?.box, smoke?.box].compactMap { $0 }.map { LayerBox($0) }
                return boxes.dropFirst().reduce(boxes.first) { $0?.union($1) }
            case .smoke(let d): return LayerBox(d.box)
            case .lights(let slots):
                let boxes = slots.map { LayerBox($0.box) }
                return boxes.dropFirst().reduce(boxes.first) { $0?.union($1) }
            case .events(_, let groups):
                let boxes = groups.flatMap(\.pieces).map { LayerBox($0.box) }
                return boxes.dropFirst().reduce(boxes.first) { $0?.union($1) }
            }
        }
    }

    /// The rim at the sun of the tick's snapshot, the one the layers were drawn with; when no frame was drawn
    /// in the last minute, at the sun of a snapshot made for the date.
    public func textRim(at date: Date) -> Double {
        let when = pinnedDate?() ?? date
        if let moment, abs(moment.date.timeIntervalSince(when)) < 60 {
            return tunedRim(moment.world)
        }
        var snapshot = tracker.snapshot(world(), at: when, calendar: calendar, themeSchedules: doc.schedules)
        adjustWorld?(&snapshot)
        return tunedRim(snapshot)
    }

    /// The theme's rim at the snapshot's sun, plus the look's shadow for the parts of the day the same sun and arc
    /// make, held at 1.
    private func tunedRim(_ world: WorldSnapshot) -> Double {
        let theme = Self.rimAlpha(rim, elevation: world.sun.elevation)
        guard !tune.shadow.isEmpty else { return theme }
        return min(theme + max(tune.shadow(at: Self.dayWeights(world)), 0), 1)
    }

    /// What the look takes from the sky at the snapshot's sun, 0...0.5 in hundredths: `SkyLook.place.y`.
    func skyDim(_ world: WorldSnapshot) -> Float {
        guard !tune.skyDim.isEmpty else { return 0 }
        let dim = tune.skyDim(at: Self.dayWeights(world))
        return Self.step(dim.isFinite ? min(max(dim, 0), 0.5) : 0, 100)
    }

    /// How much of each part of the day the snapshot's sun and arc make. Without an arc the day is read as the sky
    /// reads it: up while the sun is, at progress 0.5.
    static func dayWeights(_ world: WorldSnapshot) -> DayWeights {
        let elevation = world.sun.elevation
        let progress = world.arc.map { $0.progress.isFinite ? min(max($0.progress, 0), 1) : 0.5 } ?? 0.5
        return DayParts.weights(elevation: elevation, isDay: world.arc?.isDay ?? (elevation > 0), progress: progress)
    }

    public func tuned(_ tune: SceneTune) {
        self.tune = tune
    }

    public var stillDoc: SceneDoc? { doc }

    /// The theme's own rim and the parts of the day at the snapshot of the last frame drawn, or nil before the first:
    /// what a still (`StillScene`) tells of the moment it shows.
    var drawnMoment: (themeRim: Double, weights: DayWeights)? {
        moment.map { (Self.rimAlpha(rim, elevation: $0.world.sun.elevation), Self.dayWeights($0.world)) }
    }

    public func viewClosed(_ view: Int) {
        views[view] = nil
    }

    /// The next frame asks the world again and every view's man and plans are made again from it, though the tick
    /// and the day stand where they were, as they do in a paused scene.
    public func worldChanged() {
        momentIsStale = true
        for state in views.values {
            state.key = nil
            state.plans = [:]
        }
    }

    // MARK: The world and the man

    /// The first row of the sea in a layer this high: the height less `horizon` of it.
    public static func horizonRow(height: Int, horizon: Double) -> Int {
        let below = Double(height) * (horizon.isFinite ? min(max(horizon, 0), 1) : 0)
        return height - Int(below.rounded())
    }

    /// The sky's unit for a layer `height` scene pixels tall, which every engine layer is measured in: the doc's
    /// `unit`, so the sky keeps to scenery of a fixed size, or else solar-clawd's own, max(4, round(height / 60)),
    /// which grows with the window (main.ts:337).
    func skyUnit(height: Double) -> Double {
        if let unit = doc.unit, unit.isFinite { return min(max(unit, SceneDoc.units.lowerBound), SceneDoc.units.upperBound) }
        return max(4, (height / 60 + 0.5).rounded(.down))
    }

    /// The rim by the sun's elevation: linear between the stops, sorted by elevation, held beyond the first
    /// and the last.
    static func rimAlpha(_ sorted: [RimStop], elevation: Double) -> Double {
        guard let first = sorted.first, let last = sorted.last else { return 0 }
        guard elevation > first.elevation else { return first.alpha }
        guard elevation < last.elevation else { return last.alpha }
        guard let j = sorted.firstIndex(where: { $0.elevation > elevation }), j > 0 else { return last.alpha }
        let a = sorted[j - 1], b = sorted[j]
        let f = (elevation - a.elevation) / (b.elevation - a.elevation)
        return a.alpha + (b.alpha - a.alpha) * f
    }

    /// The snapshot for a frame, made once a tick: a second window drawing the same tick takes the same one.
    func moment(for frame: SceneFrame) -> Moment {
        let date = pinnedDate?() ?? frame.date
        let time = frame.time.isFinite ? min(max(frame.time, -1e12), 1e12) : 0
        let tick = Int((time * Double(FrameSchedule.ticksPerSecond)).rounded())
        if !momentIsStale, let moment, moment.tick == tick,
            abs(moment.date.timeIntervalSince(date)) < 1 / Double(FrameSchedule.ticksPerSecond)
        {
            return moment
        }
        let inputs = world()
        var snapshot = tracker.snapshot(inputs, at: date, calendar: calendar, themeSchedules: doc.schedules)
        // Snow that falls as rain is wet to the routine, to an item and to the klump, so every snapshot of such a
        // theme says so.
        snapshot.snowIsRain = falls == .rain
        adjustWorld?(&snapshot)
        let palettes = Self.blendPalettes(paletteStops, at: snapshot.sun.elevation, previous: moment?.palettes)
        let speed = 1 + (snapshot.wind.isFinite ? min(max(snapshot.wind, 0), 100) : 0) / 5
        let travel = moment.map { $0.cloudTravel + (time - $0.time) * speed } ?? time * speed
        let made = Moment(
            tick: tick, time: time, date: date, place: inputs.place, inputs: inputs, world: snapshot, palettes: palettes,
            cloudTravel: travel)
        moment = made
        momentIsStale = false
        return made
    }

    /// The garden's day at a moment (`GardenDay.name`), asked of the calendar once a day: the name holds from the
    /// moment it was asked at until the next 06:00.
    func gardenDay(at date: Date) -> String {
        if let known = knownGardenDay, date >= known.from, date < known.until { return known.name }
        let name = GardenDay.name(at: date, calendar: calendar)
        knownGardenDay = (name, date, GardenDay.next(after: date, calendar: calendar))
        return name
    }

    /// The view's director, made or resized for this frame's layer, updated once for the frame's time.
    private func viewState(for frame: SceneFrame, moment: Moment) -> ViewState {
        let horizonRow = Self.horizonRow(height: frame.height, horizon: doc.horizon)
        func graph() -> PlaceGraph {
            PlaceGraph(doc: doc, width: frame.width, height: frame.height, horizonRow: horizonRow)
        }
        let state: ViewState
        if let existing = views[frame.view] {
            state = existing
            if state.width != frame.width || state.height != frame.height {
                state.director.resize(graph())
                state.width = frame.width
                state.height = frame.height
                state.key = nil
            }
        } else {
            state = ViewState(director: Director(doc: doc, graph: graph()), width: frame.width, height: frame.height)
            views[frame.view] = state
        }
        if state.output == nil || state.key?.time != frame.time || state.key?.date != moment.date
            || state.key?.signals != frame.signals
        {
            state.output = state.director.update(
                world: moment.world, signals: frame.signals, at: frame.time, still: frame.directorStill,
                everyday: frame.everyday, everydayCanReturn: frame.everydayCanReturn)
            state.lantern = Self.lanternKey(state.output!, signals: frame.signals, date: moment.date)
            state.seen = (moment.world, moment.inputs, frame.signals)
            state.key = (frame.time, moment.date, frame.signals)
        }
        return state
    }

    /// The director's direction for this frame of the man's layer, asked once a tick for each view.
    func direction(for frame: SceneFrame, moment: Moment) -> DirectorOutput? {
        viewState(for: frame, moment: moment).output
    }

    /// What the layer draws for this frame, planned once for each view, frame and size.
    func plan(layer: Int, frame: SceneFrame) -> LayerPlan {
        let spec = doc.layers[layer]
        if spec.kind.isEngine { return .engine(engineDraw(layer: layer, frame: frame)) }
        let moment = moment(for: frame)
        let state = viewState(for: frame, moment: moment)
        let key = PlanKey(time: frame.time, date: moment.date, width: frame.width, height: frame.height, signals: frame.signals, still: frame.still)
        if let cached = state.plans[layer], cached.key == key { return cached.plan }
        let output = state.output!
        let plan: LayerPlan
        if spec.kind == .man {
            plan = .man(
                manDraw(output.man, face: output.face, at: frame.time - output.faceSince, carried: output.carried),
                klumpDraw(output.klump),
                output.smalls.map(smallDraw), output.down)
        } else {
            plan = .items(itemDraws(layer: layer, frame: frame, world: moment.world, output: output))
        }
        state.plans[layer] = (key, plan)
        return plan
    }

    // MARK: For tests and the engine's later kinds

    /// The plates or flipbook frames a theme layer draws for a frame.
    func draws(layer: Int, frame: SceneFrame) -> [ItemDraw] {
        guard doc.layers.indices.contains(layer), case .items(let draws) = plan(layer: layer, frame: frame) else { return [] }
        return draws
    }

    /// What the view's director said last.
    public func directorOutput(view: Int) -> DirectorOutput? {
        views[view]?.output
    }

    /// The view's scene as of its last frame: where its director has him, in the world he was placed in and with
    /// the signals the view was drawn with then, all of one tick. Nil before the view's first frame. His `shown` lists
    /// only the items the doc marks `hidden`, which a script alone brings into sight; one it names that stands in sight
    /// anyway is not counted. The director's own `shown`, which the layers are drawn from, is left as it is.
    public func state(view: Int) -> SceneState? {
        guard let state = views[view], let output = state.output, let seen = state.seen else { return nil }
        var scene = SceneState(output: output, world: seen.world, inputs: seen.inputs, signals: seen.signals)
        scene.man?.shown.removeAll { !hiddenItems.contains($0) }
        return scene
    }

    /// What a theme layer draws for a frame, item by item, in the order it draws them; empty for an engine layer.
    public func itemStates(layer: Int, frame: SceneFrame) -> [ItemState] {
        guard doc.layers.indices.contains(layer), !doc.layers[layer].kind.isEngine else { return [] }
        return draws(layer: layer, frame: frame).map {
            ItemState(
                item: $0.item, copy: $0.copy, source: $0.source, frame: $0.frame, x: $0.x, y: $0.y, mirrored: $0.mirrored)
        }
    }

    /// His cap where the director last put him, inside or out: the middle of the cap's pixels in the frame he is
    /// drawn with, a moment's while one plays (the cap lifted as he sends the light), turned the way he faces, so a
    /// man asleep or braced against the wind has it where it is drawn. A frame with no cap gives his box's middle,
    /// 3 pt below its top. Lifted (up Lighthouse's UFO beam) his box, and the cap with it, is drawn that many points higher.
    /// A scene pixel is a point.
    public func hatPoint(view: Int) -> SIMD2<Double>? {
        guard let man = views[view]?.output?.man else { return nil }
        return Self.hatPoint(of: man)
    }

    /// His cap's point for a placement, as `hatPoint(view:)` gives it.
    static func hatPoint(of man: ManPlacement) -> SIMD2<Double>? {
        let box = manBox
        let top = Double(man.feetRow - box.height - max(man.lift, 0))
        if let frame = shownFrame(man), let cap = capMiddle(frame, mirrored: !man.facingRight) {
            return SIMD2(Double(man.x) + cap.x, top + cap.y)
        }
        return SIMD2(Double(man.x) + Double(box.width) / 2, top + 3)
    }

    /// The frame he is drawn with: the moment's that plays over his pose, else his pose's; nil when there is none.
    static func shownFrame(_ man: ManPlacement) -> ManFrame? {
        shownFrame(pose: man.pose, frame: man.frame, moment: man.moment)
    }

    static func shownFrame(pose: ManPose, frame: Int, moment: MomentFrame?) -> ManFrame? {
        if let moment {
            let frames = ManSprites.moment(moment.moment)
            if frames.indices.contains(moment.frame) { return frames[moment.frame] }
        }
        let frames = ManSprites.frames(pose)
        guard !frames.isEmpty else { return nil }
        let count = frames.count
        return frames[((frame % count) + count) % count]
    }

    /// The palette indices of his cap: its shadow, its colour and its light, and the stars on it.
    static let capIndices: ClosedRange<UInt8> = ManSprites.Index.capShadow...ManSprites.Index.spotShadow

    /// The middle of a frame's cap pixels, from his box's top left: the sprite's own middle moved by where the
    /// sprite starts in his box, which mirrors with him as `FigureDraw.spriteRect` does.
    static func capMiddle(_ frame: ManFrame, mirrored: Bool) -> SIMD2<Double>? {
        let sprite = frame.sprite
        guard let middle = capMiddle(sprite, mirrored: mirrored) else { return nil }
        let x = mirrored ? manBox.width - frame.origin.x - sprite.width : frame.origin.x
        return middle + SIMD2(Double(x), Double(frame.origin.y))
    }

    /// The middle of a sprite's cap pixels, from its top left in its own pixels, each pixel counted at its centre
    /// and the sprite turned round when `mirrored`; nil when it has none.
    static func capMiddle(_ sprite: IndexedSprite, mirrored: Bool) -> SIMD2<Double>? {
        var sum = SIMD2<Double>(0, 0)
        var count = 0
        for y in 0..<sprite.height {
            for x in 0..<sprite.width where capIndices.contains(sprite.pixels[y * sprite.width + x]) {
                let column = mirrored ? sprite.width - 1 - x : x
                sum += SIMD2(Double(column) + 0.5, Double(y) + 0.5)
                count += 1
            }
        }
        return count > 0 ? sum / Double(count) : nil
    }

    /// What the view's director says for an engine layer's frame, the beam's or the sea's. The director lives on
    /// the base grid, the theme layers' size: a coarse layer's frame is half that, so it is asked at the size the
    /// view's director already has, or at twice the coarse frame's when it has none yet.
    func engineDirectorOutput(for frame: SceneFrame) -> DirectorOutput {
        viewState(for: baseFrame(frame), moment: moment(for: frame)).output!
    }

    /// The fades of the view's lights, kept with the rest of the view's state and dropped with it in `viewClosed`.
    func lightFades(for frame: SceneFrame) -> LightFades {
        viewState(for: baseFrame(frame), moment: moment(for: frame)).lights
    }

    /// An engine layer's frame on the base grid the view's director lives on (`engineDirectorOutput`), which the
    /// theme layers are drawn on.
    func baseFrame(_ frame: SceneFrame) -> SceneFrame {
        var width = frame.width, height = frame.height
        if frame.coarse {
            if let state = views[frame.view] {
                width = state.width
                height = state.height
            } else {
                width *= 2
                height *= 2
            }
        }
        return SceneFrame(
            width: width, height: height, time: frame.time, date: frame.date, still: frame.still, light: frame.light,
            view: frame.view, signals: frame.signals, directorStill: frame.directorStill, everyday: frame.everyday,
            everydayCanReturn: frame.everydayCanReturn)
    }

    /// What an engine layer's shader would receive at buffer 0 for this frame.
    func engineUniforms(for frame: SceneFrame) -> EngineUniforms {
        EngineUniforms(
            world: moment(for: frame).world, frame: frame,
            horizonRow: Self.horizonRow(height: frame.height, horizon: doc.horizon))
    }
}

/// One plate or flipbook frame a theme layer draws, as a tool reads it: the item, which of a counted item's copies,
/// the plate or flipbook it shows and that flipbook's frame (0 for a plate), its box's top left in scene pixels, and
/// whether it is drawn turned about its box's middle, as a variant at one of its `mirror` places is.
public struct ItemState: Codable, Equatable, Sendable {
    public var item: String
    public var copy: Int
    public var source: String
    public var frame: Int
    public var x: Int, y: Int
    public var mirrored: Bool

    public init(item: String, copy: Int, source: String, frame: Int, x: Int, y: Int, mirrored: Bool = false) {
        self.item = item
        self.copy = copy
        self.source = source
        self.frame = frame
        self.x = x
        self.y = y
        self.mirrored = mirrored
    }
}
