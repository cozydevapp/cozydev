import CozyCore
import Foundation
import Metal
import SceneEngine

/// One tick of a run: what the app's schedule looked at and drew, the recipe's steps applied on it, and the scene's
/// state after it.
public struct TickState: Codable, Equatable {
    /// 0, 1, 2 … at 24 a second.
    public var tick: Int
    /// tick / 24.
    public var seconds: Double
    public var looked: [Int]
    public var drawn: [Int]
    /// A step redrew every layer on this tick, as the app's handler does.
    public var refreshed: Bool
    /// The recipe's steps applied on this tick.
    public var steps: [Int]
    public var scene: SceneState
}

/// A run that could not be made or go on: a word the remote does not read, a run past its limit, a frame asked of a
/// run that draws nothing.
public struct StudioRunError: Error, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// A moment played tick by tick as the app would draw it: a theme's recipe through the remote's overrides, or a
/// reference's or the sheet's shot through its `ShotRun`. Each tick the app's frame decisions (`LiveSchedule`) say
/// which layers are looked at and which drawn, the drawn ones are encoded into a target the run keeps, and the
/// scene's state is kept.
///
/// A recipe's run has a wall clock of its own that starts at a fixed instant and moves a tick at a time, and holds
/// one `SceneOverrides` that its world, its day, its events and its signals are seen through, as `DeveloperTools`
/// plumbs them in the app. The header's words are applied before tick 0, and the steps from tick 1 on: the man's
/// first update makes his walker where he is first wanted, so a signal before it would stand him at the lantern.
///
/// The renderer must be held (`Shot.withRenderer`) while the run lives, and nothing here takes its hold.
public final class StudioRun {
    public enum Source { case recipe(Moment), shot(ShotOptions) }
    public static let longest = 600.0

    /// What the app's developer tools give a scene, for a recipe: the remote's overrides, and the moment of the
    /// run's own clocks. The scene's closures read it, so it is a class the run and they share.
    private final class Plumbing {
        var overrides = SceneOverrides()
        var real: Date
        var engine: TimeInterval = 0

        init(real: Date) { self.real = real }

        /// No `COZYDEV_SCENE_DATE`: the world's own day is the wall clock.
        var moment: RemoteMoment { RemoteMoment(real: real, live: real, engine: engine) }
        var day: Date { overrides.clock.date(real: real, live: real) }
        var inputs: WorldInputs { overrides.inputs(over: WorldInputs(), day: day) }
    }

    private enum Driver {
        case recipe(Plumbing)
        case shot(ShotRun)
    }

    /// The instant a recipe's wall clock starts at. The recipe's `at` pins the day, so which instant it is does not
    /// matter, only that it is always the same.
    static let wallStart = Date(timeIntervalSince1970: 1_767_225_600)
    static let perSecond = Double(FrameSchedule.ticksPerSecond)

    public let doc: SceneDoc
    public let width: Int, height: Int
    public let horizonRow: Int
    public var layerNames: [String] { scene.layers.map(\.name) }
    /// Where he stands at each of the doc's places in this window, his left edge and his feet's row: the place
    /// graph's points, as the director reads them (`graph.point(place)`, `Director.swift:395`).
    public let placeSpots: [String: ManSpot]
    public private(set) var ticks: [TickState] = []
    /// For each of the recipe's steps, the tick it was applied on; nil while it waits or after it gave up.
    public private(set) var appliedAt: [Int?]
    /// The recipe's steps' words, in their order; empty for a shot.
    public var stepWords: [String] { steps.map(\.do) }
    /// The steps whose `when` did not hold within their wait.
    public private(set) var gaveUp: [Int] = []
    /// For each tick, the event the recipe's remote forced on it and which showing of it is up; nil while nothing is
    /// forced, or a showing forced once is over.
    private(set) var forcedTicks: [ForcedTick?] = []
    /// His placement at each tick, the director's own (`DocScene.directorOutput(view:)`), for the check's detector
    /// of jumps.
    public private(set) var placements: [ManPlacement] = []

    /// The colour drift's planted fault (Task 8) turns it off: a new speed then keeps the old cadences. Nothing else
    /// sets it.
    var cadencesFollowSpeed = true

    let scene: DocScene
    private let renderer: SceneRenderer
    private let driver: Driver
    private let draws: Bool
    private let man: Int
    private let steps: [Moment.Step]
    private let commands: [RemoteCommand]
    /// Each step's `when` split in two: the atoms the state reads, and the sight atoms read on the frame, each with
    /// whether it is turned round by its `not-`.
    private let stateWhens: [[String]]
    private let sightWhens: [[(atom: SightAtom, negated: Bool)]]
    /// The text's right edge every frame is made with; nil for none.
    let textRight: Double?
    private let calendar = Moments.calendar
    /// The signals the overrides are laid over: a start's tenths, laid out from the first frame with no new tenth's
    /// moment, as `shot --signals fish=<n>` gives them; otherwise none.
    private let feed: SceneSignals

    private var schedule: LiveSchedule
    /// The day's speed the schedule's cadences are kept to.
    private var speed = 1.0
    private var still = false
    private var light = false
    /// The layers that coarsen are on the coarse grid: a shot's `--coarse`, or the guard's level held at 2 pt.
    private var coarse = false
    /// The next step to apply, and the second its wait counts from.
    private var nextStep = 0
    private var waitFrom = 0.0
    /// The tick the next step's `when` first held on, while its `wait` holds its word back.
    private var heldOn: Int?
    /// The last tick's frame, before it is made for a layer.
    private var lastFrame: SceneFrame?
    /// For each theme layer, what it drew last: its item states and the frame it drew them for, on its own grid. A
    /// layer of cadence over 1 keeps a tick's for the ticks after it, as its texture does. Kept only with `draws`.
    private var lastDrawn: [Int: (items: [ItemState], frame: SceneFrame)] = [:]

    private let textures: LayerTextures?
    private let target: MTLTexture?
    private let stack: LayerStack?
    private var lastBuffer: MTLCommandBuffer?

    /// `size` is the window's in points: the moment's first size or 960 × 600 without one. `change` alters the doc
    /// once it is read, for the planted faults. Without `draws` nothing is drawn and `frame()` throws, unless a step's
    /// `when` waits on what is seen: such a run draws whatever it was asked, since the step is judged on its frames.
    public init(
        file: URL, source: Source, size: (width: Int, height: Int)? = nil, renderer: SceneRenderer, draws: Bool = true,
        change: ((inout SceneDoc) -> Void)? = nil
    ) throws {
        let file = try Shot.sceneFile(file)
        self.renderer = renderer
        switch source {
        case .shot(var options):
            if let size { (options.width, options.height) = size }
            let shot = try ShotRun(file: file, options: options, renderer: renderer, change: change)
            scene = shot.scene
            (width, height) = (max(options.width, 1), max(options.height, 1))
            driver = .shot(shot)
            steps = []
            commands = []
            textRight = options.textRight
            coarse = options.coarse
            feed = SceneSignals()
        case .recipe(let moment):
            let window: (width: Int, height: Int)
            if let size {
                window = size
            } else if let first = moment.sizes?.first {
                guard let options = try? ShotOptions.parse(["--size", first]) else {
                    throw StudioRunError("sizes: \(Printable.quoted(first)) is neither full nor points like 960x600")
                }
                window = (options.width, options.height)
            } else {
                window = (960, 600)
            }
            (width, height) = (max(window.width, 1), max(window.height, 1))
            textRight = Self.textRight(width: width, height: height, given: moment.textRight)

            let plumbing = Plumbing(real: Self.wallStart)
            let calendar = Moments.calendar
            for word in Moments.header(moment) {
                plumbing.overrides.apply(try Self.parse(word, calendar: calendar), at: plumbing.moment, calendar: calendar)
            }
            let steps = moment.steps ?? []
            for (i, step) in steps.enumerated() where (step.at == nil) == (step.when == nil) {
                throw StudioRunError("steps[\(i)] should have one of at and when")
            }
            self.steps = steps
            commands = try steps.map { try Self.parse($0.do, calendar: calendar) }

            var doc = try Shot.doc(file)
            if let start = moment.start { try Self.stage(&doc, start) }
            var feed = SceneSignals()
            feed.contextTenths = moment.start?.tenths
            self.feed = feed
            change?(&doc)
            let made = DocScene(doc: doc, world: { plumbing.inputs }, calendar: calendar, pinnedDate: { plumbing.day })
            let staged = made.doc
            made.adjustWorld = { world in
                plumbing.overrides.adjust(&world, doc: staged, place: plumbing.inputs.place)
            }
            try made.prepare(renderer)
            scene = made
            driver = .recipe(plumbing)
        }
        appliedAt = Array(repeating: nil, count: steps.count)
        stateWhens = steps.map { ($0.when ?? []).filter { SightAtom.parse($0) == nil } }
        sightWhens = steps.map { ($0.when ?? []).compactMap { SightAtom.parse($0) } }
        self.draws = draws || sightWhens.contains { !$0.isEmpty }
        doc = scene.doc
        guard let man = scene.layers.firstIndex(where: \.isMan) else { throw StudioRunError("the scene has no man's layer") }
        self.man = man
        let horizonRow = DocScene.horizonRow(height: height, horizon: doc.horizon)
        self.horizonRow = horizonRow
        let graph = PlaceGraph(doc: doc, width: width, height: height, horizonRow: horizonRow)
        var spots: [String: ManSpot] = [:]
        for place in doc.places.keys {
            if let point = graph.point(place) { spots[place] = ManSpot(x: point.x, feetRow: point.y) }
        }
        placeSpots = spots
        schedule = LiveSchedule(cadences: scene.layers.map(\.cadence))

        if self.draws {
            let textures = LayerTextures(device: renderer.device)
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = [.renderTarget]
            guard let target = renderer.device.makeTexture(descriptor: descriptor) else {
                throw StudioRunError("no \(width) × \(height) target")
            }
            self.textures = textures
            self.target = target
            stack = LayerStack(device: renderer.device)
        } else {
            textures = nil
            target = nil
            stack = nil
        }
        // The header's motion, level and speed, as the app's tools push them when the scene is made.
        if case .recipe = driver { takeOverrides() }
        resizeTextures()
    }

    // MARK: Ticks

    @discardableResult public func advance() throws -> TickState {
        let tick = ticks.count
        let seconds = Double(tick) / Self.perSecond
        guard seconds <= Self.longest else {
            throw StudioRunError("a run lasts at most \(Moments.plain(Self.longest)) s")
        }
        var applied: [Int] = []
        var forced: ForcedTick?
        let frame: SceneFrame
        switch driver {
        case .recipe(let plumbing):
            plumbing.real = Self.wallStart.addingTimeInterval(seconds)
            plumbing.engine = seconds
            if tick >= 1 { applied = try applySteps(at: seconds, tick: tick, plumbing: plumbing) }
            if !applied.isEmpty {
                // As `DeveloperTools.handle` after `overrides.apply`: the engine takes the motion, the level and the
                // day's speed, and `refresh` redraws every layer.
                takeOverrides()
                resizeTextures()
                schedule.invalidateAll()
                stack?.invalidate()
                // And as `refresh`: the scene makes its world and its plans for this tick again.
                scene.worldChanged()
            }
            frame = SceneFrame(
                width: width, height: height, time: plumbing.overrides.clock.time(engine: plumbing.engine),
                date: plumbing.day, still: still, light: light, view: 1,
                signals: plumbing.overrides.signals(over: feed), everyday: !still, textRight: textRight,
                everydayCanReturn: !still)
            forced = Self.forced(plumbing.overrides, day: plumbing.day, doc: doc)
            // The man's layer is asked every tick, changed or not, so the director moves every tick.
            _ = scene.revision(layer: man, frame: layerFrame(frame, man))
        case .shot(let shot):
            // The shot's walk asks the man's layer itself.
            var walked: SceneFrame?
            shot.walk(to: (Double(tick) + 0.5) / Self.perSecond) { walked = $0 }
            guard let walked else { throw StudioRunError("the shot's walk gave no frame for tick \(tick)") }
            // With --still only the shot's own frame stands still.
            let own = shot.options.still && abs(seconds - shot.options.seconds) < 0.5 / Self.perSecond
            frame = own ? shot.frame(at: walked.time, still: true) : walked
        }
        lastFrame = frame
        forcedTicks.append(forced)

        let decision = schedule.decide(at: seconds, still: frame.still) {
            self.scene.revision(layer: $0, frame: self.layerFrame(frame, $0))
        }
        if draws, !decision.changed.isEmpty, let textures, let target, let stack {
            for layer in decision.changed where scene.layers.indices.contains(layer) && !doc.layers[layer].kind.isEngine {
                let made = layerFrame(frame, layer)
                lastDrawn[layer] = (scene.itemStates(layer: layer, frame: made), made)
            }
            // The target starts transparent, as `OffscreenRender`'s does, and the ink is laid under it when it is
            // read: the same pixels as the app's target cleared to the ink, and byte for byte a shot's.
            let buffer = renderer.encodeFrame(
                content: scene, textures: textures, due: decision.changed, frame: { self.layerFrame(frame, $0) },
                target: target, stack: stack, tick: tick, clear: MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0))
            buffer.commit()
            lastBuffer = buffer
        }
        schedule.drew(decision, at: seconds)

        guard let state = scene.state(view: 1), let output = scene.directorOutput(view: 1) else {
            throw StudioRunError("the scene has no state after tick \(tick)")
        }
        placements.append(output.man)
        let made = TickState(
            tick: tick, seconds: seconds, looked: decision.looked, drawn: decision.changed, refreshed: !applied.isEmpty,
            steps: applied, scene: state)
        ticks.append(made)
        return made
    }

    /// Ticks until the last tick's seconds reach `seconds`: `advance(to: 1)` leaves ticks 0 to 24. Past `longest`
    /// it throws at once, before a tick is run.
    public func advance(to seconds: Double) throws {
        guard seconds.isFinite, seconds <= Self.longest else {
            throw StudioRunError(
                "a run lasts at most \(Moments.plain(Self.longest)) s, not \(seconds.isFinite ? Moments.plain(seconds) : "\(seconds)")")
        }
        while (ticks.last?.seconds ?? -1) < seconds { try advance() }
    }

    /// The steps due on this tick, in their order: one with `at` once the tick's seconds reach it, one with `when`
    /// once the last tick holds it, or given up when its wait passes first.
    private func applySteps(at seconds: Double, tick: Int, plumbing: Plumbing) throws -> [Int] {
        var applied: [Int] = []
        // Made only when a step's sight atoms are asked on this tick, and then once for every step that asks.
        var view: SightView?
        while nextStep < steps.count {
            let i = nextStep
            let step = steps[i]
            if let at = step.at {
                guard seconds >= at else { break }
            } else if let held = heldOn {
                // Its atoms held: the word goes once its wait has passed, whether they still hold or not.
                guard Double(tick - held) >= (step.wait ?? 0) * Self.perSecond - 1e-9 else { break }
            } else if !applied.isEmpty {
                // A `when` watches the scene react to the step before it: the last tick's state is from before a step
                // applied on this one, so it is judged from the next tick on. A give-up changes nothing, so a `when`
                // after one is judged at once.
                break
            } else if try !whenHolds(i, view: &view) {
                guard seconds - waitFrom >= (step.within ?? Moments.defaultWait) else { break }
                gaveUp.append(i)
                waitFrom = seconds
                nextStep += 1
                continue
            } else if let wait = step.wait, wait > 0 {
                // Held on this tick, where it would be applied without its wait: it is applied that long after.
                heldOn = tick
                break
            }
            heldOn = nil
            plumbing.overrides.apply(commands[i], at: plumbing.moment, calendar: calendar)
            appliedAt[i] = tick
            applied.append(i)
            waitFrom = seconds
            nextStep += 1
        }
        return applied
    }

    /// Whether step `i`'s `when` holds at the last tick: its state atoms in that tick's state, and only when they
    /// hold its sight atoms, on what that tick drew. Nothing has drawn the tick being made yet, so the frame the sight
    /// atoms read is the last tick's, as the state is.
    private func whenHolds(_ i: Int, view: inout SightView?) throws -> Bool {
        guard ticks.last?.scene.holds(stateWhens[i]) == true else { return false }
        for (atom, negated) in sightWhens[i] {
            let made = view ?? SightView(run: self)
            view = made
            guard try atom.holds(made) != negated else { return false }
        }
        return true
    }

    /// One tick's forced event: its kind, the forcing it is of (the overrides' count of forcings, which a jump of the
    /// day leaves as it is), and which of its showings is up, counted from 0. A showing lasts the kind's forced
    /// length, as `SceneOverrides.adjust` ages it.
    struct ForcedTick: Equatable {
        var kind: String
        var forcing: Int
        var showing: Int
    }

    /// The forced event up at `day`: none for no event at all, or for one forced once past its length.
    static func forced(_ overrides: SceneOverrides, day: Date, doc: SceneDoc) -> ForcedTick? {
        guard case .forced(let kind, let since, let once, _)? = overrides.event else { return nil }
        let elapsed = day.timeIntervalSince(since)
        let length = SkyEvents.forcedLength(of: kind, doc: doc)
        guard length > 0 else { return nil }
        let forcing = overrides.forcings
        if once { return elapsed < length ? ForcedTick(kind: kind, forcing: forcing, showing: 0) : nil }
        // A rainbow forced on is held the whole time, not shown again and again: one showing.
        if kind == "rainbow" { return ForcedTick(kind: kind, forcing: forcing, showing: 0) }
        return ForcedTick(kind: kind, forcing: forcing, showing: Int((elapsed / length).rounded(.down)))
    }

    /// The motion, the level and the day's speed from the overrides, as `DeveloperTools.push` gives them the engine.
    /// A new speed makes a new schedule with the cadences at that speed, as `SceneEngine.daySpeed` starts every
    /// window over.
    private func takeOverrides() {
        guard case .recipe(let plumbing) = driver else { return }
        let overrides = plumbing.overrides
        still = overrides.motion == .still || overrides.guardLevel == .still
        light = overrides.motion == .moving(light: true)
        coarse = overrides.guardLevel?.coarsens == true && !still
        let speed = overrides.clock.isPaused ? 1 : overrides.clock.speed
        if speed != self.speed {
            self.speed = speed
            if cadencesFollowSpeed { schedule = LiveSchedule(cadences: scene.layers.map { $0.cadence.atDaySpeed(speed) }) }
        }
    }

    /// The layer textures on the grids the run is on; a change redraws every layer, as `SceneView` does.
    private func resizeTextures() {
        guard let textures else { return }
        if textures.resize(
            base: (width, height), coarse: ((width + 1) / 2, (height + 1) / 2), specs: scene.layers, useCoarse: coarse)
        {
            schedule.invalidateAll()
            stack?.invalidate()
        }
    }

    private func isCoarse(_ layer: Int) -> Bool { coarse && scene.layers[layer].coarsens }

    /// The frame a layer is drawn for, on its own grid.
    private func layerFrame(_ frame: SceneFrame, _ layer: Int) -> SceneFrame {
        let coarse = isCoarse(layer)
        return LiveSchedule.layerFrame(
            frame, width: coarse ? (width + 1) / 2 : width, height: coarse ? (height + 1) / 2 : height, coarse: coarse,
            still: frame.still)
    }

    // MARK: What a tick shows

    /// The scene as composed at the last tick with the figures over it, on the ink, a pixel a scene pixel.
    public func frame() throws -> Raster {
        let (copy, buffer) = try composed()
        return try read(copy, buffer: buffer)
    }

    /// The part of `frame()` inside `rect` (clipped to the frame), read from the GPU without the rest: the same
    /// pixels as a crop of the whole, for a caller that wants a small region on every tick.
    public func frame(in rect: PixelRect) throws -> Raster {
        let (copy, buffer) = try composed()
        return try read(copy, buffer: buffer, region: rect.clipped(width, height))
    }

    /// The last tick's finished frame kept on the GPU and not read: a later tick can read a box of it with
    /// `frame(_:in:)`, when it turns out to be needed, without reading the whole frame on every tick.
    public struct KeptFrame {
        fileprivate let texture: MTLTexture
        fileprivate let buffer: MTLCommandBuffer
    }

    /// `frame()` at the last tick, composed and kept, its buffer committed but not waited for.
    public func keptFrame() throws -> KeptFrame {
        let (copy, buffer) = try composed()
        buffer.commit()
        return KeptFrame(texture: copy, buffer: buffer)
    }

    /// The part of a kept frame inside `rect` (clipped to the frame), the same pixels as `frame(in:)` gave on its tick.
    public func frame(_ kept: KeptFrame, in rect: PixelRect) throws -> Raster {
        let pixels = try readCommitted(
            kept.texture, buffer: kept.buffer, region: rect.clipped(kept.texture.width, kept.texture.height))
        var raster = Raster(width: pixels.width, height: pixels.height)
        raster.rgb = pixels.opaque(over: Shot.ink)
        return raster
    }

    /// The last tick's target copied with the figures over it, and the buffer that does it, not yet committed.
    private func composed() throws -> (MTLTexture, MTLCommandBuffer) {
        let (textures, target, frame) = try drawn()
        let copy = try sharedTexture(width: width, height: height, usage: [.renderTarget, .shaderRead])
        guard let buffer = renderer.queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() else {
            throw StudioRunError("no command buffer to read the frame")
        }
        blit.copy(from: target, to: copy)
        blit.endEncoding()
        // The figures over a copy, as `OffscreenRender` draws them: the layers above the man's in front of them.
        let draws = scene.figureDraws(frame: layerFrame(frame, man))
        if !draws.isEmpty {
            let pipeline: MTLRenderPipelineState
            do {
                pipeline = try FigureOverlay.pipeline(renderer)
            } catch {
                throw StudioRunError("no pipeline for the figures: \(error)")
            }
            let above = scene.layers.indices.filter { $0 > man }.map {
                (texture: textures.texture($0), coarse: textures.isCoarse($0))
            }
            for draw in draws {
                FigureOverlay.encode(
                    draw, above: above, scale: 1, offset: .zero, pipeline: pipeline, into: buffer, target: copy,
                    load: .load)
            }
        }
        return (copy, buffer)
    }

    /// One layer alone at the last tick, on the ink. The layers' textures are private to the GPU
    /// (`LayerTextures.swift:59`), so this blits the layer to a shared texture and reads that. A coarse layer is
    /// magnified to the window's pixels, as the compositor stacks it.
    public func layerImage(_ layer: Int) throws -> Raster {
        let pixels = try layerPixels(layer)
        var raster = Raster(width: pixels.width, height: pixels.height)
        raster.rgb = pixels.opaque(over: Shot.ink)
        return raster
    }

    /// One layer alone at the last tick as its texture holds it, premultiplied, with its alpha: what the measures
    /// weigh a layer's light by. A coarse layer is magnified to the window's pixels.
    public func layerPixels(_ layer: Int) throws -> RGBAImage {
        let (textures, _, _) = try drawn()
        guard scene.layers.indices.contains(layer) else {
            throw StudioRunError("no layer \(layer): the scene has \(scene.layers.count)")
        }
        let texture = textures.texture(layer)
        let copy = try sharedTexture(width: texture.width, height: texture.height, usage: [.shaderRead])
        guard let buffer = renderer.queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() else {
            throw StudioRunError("no command buffer to read the layer")
        }
        blit.copy(from: texture, to: copy)
        blit.endEncoding()
        let image = try readPixels(copy, buffer: buffer)
        return textures.isCoarse(layer) ? magnified(image) : image
    }

    /// A coarse layer's pixels at the window's: each pixel a 2 × 2 block, cut to the window, as the compositor
    /// stacks it.
    private func magnified(_ image: RGBAImage) -> RGBAImage {
        var out = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let from = 4 * (min(y / 2, image.height - 1) * image.width + min(x / 2, image.width - 1))
                let to = 4 * (y * width + x)
                for c in 0..<4 { out[to + c] = image.pixels[from + c] }
            }
        }
        return RGBAImage(width: width, height: height, pixels: out)
    }

    /// What the director has a layer draw at the last tick, which a layer of cadence over 1 may not have drawn yet:
    /// `drawnItems(layer:)` is what its texture holds.
    public func items(layer: Int) -> [ItemState] {
        guard let lastFrame, scene.layers.indices.contains(layer) else { return [] }
        return scene.itemStates(layer: layer, frame: layerFrame(lastFrame, layer))
    }

    /// What a theme layer's texture holds: the item states and the frame of the layer's last draw, which for a
    /// layer of cadence over 1 is older than the last tick. Empty for an engine layer. It throws as `frame()` does.
    public func drawnItems(layer: Int) throws -> [ItemState] {
        _ = try drawn()
        guard scene.layers.indices.contains(layer) else {
            throw StudioRunError("no layer \(layer): the scene has \(scene.layers.count)")
        }
        return lastDrawn[layer]?.items ?? []
    }

    /// A theme layer's last draw, its item states and the frame on its own grid; nil for a layer that has not drawn.
    func lastDraw(layer: Int) -> (items: [ItemState], frame: SceneFrame)? {
        lastDrawn[layer]
    }

    /// One of `drawnItems(layer:)` alone, as the layer's texture holds it, premultiplied with alpha, at the window's
    /// size: drawn again by the engine's own `encode(layer:items:frame:into:)` with the frame of the layer's draw.
    /// With `region` (within the window) only those pixels are read back, and the image is the region's size: a mask
    /// of a small thing then costs its own area rather than the frame's.
    public func itemPixels(layer: Int, item index: Int, region: PixelRect? = nil) throws -> RGBAImage {
        _ = try drawn()
        let items = try drawnItems(layer: layer)
        guard let kept = lastDrawn[layer], items.indices.contains(index) else {
            throw StudioRunError("layer \(layer) drew \(items.count) items, so it has no item \(index)")
        }
        return try itemPixels(layer: layer, state: items[index], frame: kept.frame, region: region)
    }

    /// The item `id` alone as `itemPixels(layer:item:region:)` draws it, found by its id among every theme layer's
    /// `drawnItems`, back to front: an item drawn in several copies is read by the first. An id no layer drew at the
    /// last tick is refused, named.
    public func itemPixels(id: String, region: PixelRect? = nil) throws -> RGBAImage {
        for layer in scene.layers.indices {
            if let index = try drawnItems(layer: layer).firstIndex(where: { $0.item == id }) {
                return try itemPixels(layer: layer, item: index, region: region)
            }
        }
        throw StudioRunError("no layer drew an item called \(Printable.name(id)) at the last tick")
    }

    /// An item state alone as `itemPixels(layer:item:region:)` draws it, with the frame of the draw it came from: for
    /// one that an earlier tick's draw held (`lastDraw(layer:)` kept from that tick), which the layer no longer draws.
    func itemPixels(layer: Int, state: ItemState, frame: SceneFrame, region: PixelRect? = nil) throws -> RGBAImage {
        _ = try drawn()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: max(frame.width, 1), height: max(frame.height, 1), mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget]
        guard let texture = renderer.device.makeTexture(descriptor: descriptor) else {
            throw StudioRunError("no \(frame.width) × \(frame.height) texture to draw an item into")
        }
        // The texture's own pixels the region covers: on a coarse grid each is 2 × 2 of the window's.
        let grid = frame.coarse ? 2 : 1
        let part = region.map { r -> PixelRect in
            let x0 = max(r.x / grid, 0), y0 = max(r.y / grid, 0)
            let x1 = min((r.maxX + grid - 1) / grid, texture.width), y1 = min((r.maxY + grid - 1) / grid, texture.height)
            return PixelRect(x: x0, y: y0, w: max(x1 - x0, 0), h: max(y1 - y0, 0))
        }
        let copy = try sharedTexture(
            width: max(part?.w ?? texture.width, 1), height: max(part?.h ?? texture.height, 1), usage: [.shaderRead])
        guard let buffer = renderer.queue.makeCommandBuffer() else {
            throw StudioRunError("no command buffer to draw an item")
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw StudioRunError("no encoder to draw an item")
        }
        scene.encode(layer: layer, items: [state], frame: frame, into: encoder)
        encoder.endEncoding()
        guard let blit = buffer.makeBlitCommandEncoder() else { throw StudioRunError("no blit to read an item") }
        if let part {
            if part.w > 0, part.h > 0 {
                blit.copy(
                    from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: part.x, y: part.y, z: 0),
                    sourceSize: MTLSize(width: part.w, height: part.h, depth: 1), to: copy, destinationSlice: 0,
                    destinationLevel: 0, destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
            }
        } else {
            blit.copy(from: texture, to: copy)
        }
        blit.endEncoding()
        let image = try readPixels(copy, buffer: buffer)
        guard let region, let part else { return frame.coarse ? magnified(image) : image }
        guard part.w > 0, part.h > 0 else { return RGBAImage(width: region.w, height: region.h, pixels: [UInt8](repeating: 0, count: region.w * region.h * 4)) }
        // The region's pixels out of the block read: each window pixel from the texture pixel it lies in.
        var out = [UInt8](repeating: 0, count: region.w * region.h * 4)
        for y in 0..<region.h {
            for x in 0..<region.w {
                let sx = (region.x + x) / grid - part.x, sy = (region.y + y) / grid - part.y
                guard sx >= 0, sy >= 0, sx < part.w, sy < part.h else { continue }
                let from = 4 * (sy * part.w + sx), to = 4 * (y * region.w + x)
                for c in 0..<4 { out[to + c] = image.pixels[from + c] }
            }
        }
        return RGBAImage(width: region.w, height: region.h, pixels: out)
    }

    /// The figures' draws at the last tick, named, in the order they are drawn over the layers.
    func figures() throws -> [(label: String, draw: FigureDraw)] {
        let (_, _, frame) = try drawn()
        return scene.labelledFigureDraws(frame: layerFrame(frame, man))
    }

    /// The index of the man's layer, where the figures stand in the order.
    var manLayer: Int { man }

    /// His sprite's box at the last tick, or nil while he is out of sight.
    public func manBox() -> PixelRect? {
        guard let man = placements.last, !man.hidden else { return nil }
        let box = manBox(at: ManSpot(x: man.x, feetRow: man.feetRow))
        return PixelRect(x: box.x, y: box.y - max(man.lift, 0), w: box.w, h: box.h)
    }

    /// The box his sprite would fill standing at a spot.
    public func manBox(at spot: ManSpot) -> PixelRect {
        let size = ManSprites.pointSize
        return PixelRect(x: spot.x, y: spot.feetRow - size.height, w: size.width, h: size.height)
    }

    /// What the run drew into, once the buffers drawn so far are done.
    private func drawn() throws -> (LayerTextures, MTLTexture, SceneFrame) {
        guard draws, let textures, let target else { throw StudioRunError("this run draws nothing: it was made without draws") }
        guard let lastFrame else { throw StudioRunError("the run has no tick yet") }
        lastBuffer?.waitUntilCompleted()
        if let lastBuffer, lastBuffer.status != .completed { throw StudioRunError("a frame did not complete") }
        return (textures, target, lastFrame)
    }

    private func sharedTexture(width: Int, height: Int, usage: MTLTextureUsage) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = usage
        guard let texture = renderer.device.makeTexture(descriptor: descriptor) else {
            throw StudioRunError("no \(width) × \(height) texture to read into")
        }
        return texture
    }

    /// The texture's premultiplied pixels once `buffer` is done, laid over the ink; only `region`'s when given.
    private func read(_ texture: MTLTexture, buffer: MTLCommandBuffer, region: PixelRect? = nil) throws -> Raster {
        let pixels = try readPixels(texture, buffer: buffer, region: region)
        var raster = Raster(width: pixels.width, height: pixels.height)
        raster.rgb = pixels.opaque(over: Shot.ink)
        return raster
    }

    /// The texture's premultiplied pixels once `buffer` is done, red, green, blue and alpha; only `region`'s, which
    /// lies within the texture, when given.
    private func readPixels(_ texture: MTLTexture, buffer: MTLCommandBuffer, region: PixelRect? = nil) throws -> RGBAImage {
        buffer.commit()
        return try readCommitted(texture, buffer: buffer, region: region)
    }

    /// `readPixels` for a buffer already committed.
    private func readCommitted(_ texture: MTLTexture, buffer: MTLCommandBuffer, region: PixelRect? = nil) throws -> RGBAImage {
        buffer.waitUntilCompleted()
        guard buffer.status == .completed else { throw StudioRunError("reading the picture did not complete") }
        let part = region ?? PixelRect(x: 0, y: 0, w: texture.width, h: texture.height)
        let w = part.w, h = part.h
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        if w > 0, h > 0 {
            texture.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(part.x, part.y, w, h), mipmapLevel: 0)
        }
        // b g r a to r g b a, through a buffer, which a debug build also runs fast enough for a frame a tick.
        bytes.withUnsafeMutableBufferPointer { buffer in
            for i in stride(from: 0, to: buffer.count, by: 4) { buffer.swapAt(i, i + 2) }
        }
        return RGBAImage(width: w, height: h, pixels: bytes)
    }

    // MARK: Reading a recipe

    /// The text's right edge by the header's rule: the moment's own (none for `"none"`); else none in a window
    /// `surface` says is a scene outside the terminal (a size named corner, half or panel); else, for a glyph theme,
    /// the app's in a window of any size (`glyphText`); else 720 at 960 × 600 and 1010 at full, and none in a window
    /// of another size.
    static func textRight(
        width: Int, height: Int, given: Moment.TextRight?, glyphs: Bool = false, surface: Bool = false
    ) -> Double? {
        if let given { return given.points }
        if surface { return nil }
        if glyphs { return glyphText(width: width, height: height) }
        if (width, height) == (960, 600) { return 720 }
        if (width, height) == ShotOptions.fullSize { return 1010 }
        return nil
    }

    /// The app's text with the default font, as its remote says it: 8 pt a column with 40 pt beside the columns, so
    /// 80 columns end at 680 pt and 120 at 1 000.
    static let textColumn: CGFloat = 8, textPadding: CGFloat = 40

    /// The text's right edge the app gives a glyph theme's window of `width` × `height` points with the default
    /// settings: `TextWidth` at its defaults, in the app's columns, its gap grown with the window's height.
    static func glyphText(width: Int, height: Int) -> Double {
        Double(TextWidth().width(
            available: CGFloat(width), cell: textColumn, padding: textPadding, sceneHeight: CGFloat(height)))
    }

    static func parse(_ word: String, calendar: Calendar) throws -> RemoteCommand {
        do {
            return try RemoteCommand.parse(word, calendar: calendar)
        } catch {
            throw StudioRunError("the remote does not read \(Printable.quoted(word)): \(Printable.quoted("\(error)"))")
        }
    }

    /// Stands him at the start: a track `staged` of one key at the place, walked to, in the pose and facing as given
    /// (right unless said), looping every 10 s, and a routine of the one entry `staged`, always, on it. A start that
    /// yields holds the entry while none of its atoms does, and the theme's own routine follows it, so what it yields
    /// to takes him as it would unstaged. A start that carries a thing has the key start a script `staged` of one step
    /// at the place, as long as a step may last, with the thing in his hands: the key starts it on the second tick,
    /// once he stands there, and he holds it from then on as a theme's script has him hold it, so the alarm that finds
    /// him with it sets it aside.
    static func stage(_ doc: inout SceneDoc, _ start: Moment.Start) throws {
        guard doc.places[start.place] != nil else {
            throw StudioRunError("start: the scene has no place called \(Printable.name(start.place))")
        }
        guard let pose = ManPose(rawValue: start.pose) else {
            throw StudioRunError("start: \(Printable.name(start.pose)) is no pose of the man's")
        }
        if let problem = Moments.carryProblem(start, doc: doc) { throw StudioRunError("start: \(problem)") }
        if let thing = start.carry {
            doc.scripts["staged"] = SceneScript(
                steps: [ScriptStep(seconds: SceneDocReader.Caps.stepSeconds, place: start.place, carry: .things([thing]))])
        }
        doc.tracks["staged"] = Track(
            loop: 10,
            keys: [
                TrackKey(
                    t: 0, place: start.place, pose: pose, facingRight: start.facingRight ?? true, walk: true,
                    script: start.carry.map { _ in "staged" })
            ])
        guard let yields = start.yields else {
            doc.routine = [RoutineEntry(name: "staged", when: StateCondition(all: ["always"]), track: "staged")]
            return
        }
        for atom in yields where StateCondition.parse(atom) == nil {
            throw StudioRunError("start: yields to \(Printable.quoted(atom)), which is no atom of the format's conditions")
        }
        let unless = yields.map { $0.hasPrefix("not-") ? String($0.dropFirst(4)) : "not-" + $0 }
        doc.routine.insert(
            RoutineEntry(name: "staged", when: StateCondition(all: unless.isEmpty ? ["always"] : unless), track: "staged"),
            at: 0)
    }
}

extension ResolvedMoment {
    /// How a run of it is made: `.shot` for a reference's or the sheet's, `.recipe` for a theme's own.
    public var source: StudioRun.Source {
        shot.map { .shot($0) } ?? .recipe(moment)
    }
}
