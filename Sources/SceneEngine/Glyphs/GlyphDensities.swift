import Foundation
import Metal
import CozyCore

/// One density a glyph scene can draw: its cell layers' frames as runs in its own buffer of cells, what those cells
/// use, and the pipelines and the glow made for that (R7). What the scene holds once (the free marks, the clouds'
/// points, the inks, each view's player) is not in it. Made whole before it is handed to the frame, and never changed.
final class GlyphDensity: @unchecked Sendable {
    let number: Double
    /// Each cell layer's frames as runs of cells in `cells`, by stack index.
    let runs: [Int: [[GlyphScene.Run]]]
    let cells: MTLBuffer
    let traits: GlyphTraits
    let pipelines: GlyphScene.Pipelines
    /// The glow: the scene's own when it has one, else one made for this density when its cells feed a glow.
    let light: GlyphLight?
    /// The clouds' lit draw, made for this density when it brings the glow and the scene's clouds were made unlit.
    let cloudsLit: MTLRenderPipelineState?
    /// Its tone layers' records and frames: made only for a theme drawn in tone.
    let tones: GlyphTones.Layers?

    init(
        number: Double, runs: [Int: [[GlyphScene.Run]]], cells: MTLBuffer, traits: GlyphTraits,
        pipelines: GlyphScene.Pipelines, light: GlyphLight?, cloudsLit: MTLRenderPipelineState? = nil,
        tones: GlyphTones.Layers? = nil
    ) {
        self.number = number
        self.runs = runs
        self.cells = cells
        self.traits = traits
        self.pipelines = pipelines
        self.light = light
        self.cloudsLit = cloudsLit
        self.tones = tones
    }
}

/// The densities a glyph scene holds, and which each view draws and wants (the design's "Bytet", R6 to R8).
///
/// Every frame, on the thread that draws, a view says the density its window wants (`choose`); it draws that one when
/// it is loaded, else the one it drew last, and the scene's own for a new view. A density neither loaded nor being
/// read nor given up is read once, on a utility queue of its own: the reading, the unpacking, the judging, the
/// buffer's making and its pipelines are all the queue's. What the queue makes it leaves in a lock-guarded inbox that
/// the main thread takes, at the top of the next frame or when the queue nudges it after a read (`drain`), so a view
/// swaps between two frames and no frame waits; a density some view wants asks its windows to draw again
/// (`onLanded`), so a still one shows it at once. A density no
/// view draws or wants is let go, the scene's own never; one that cannot be read is given up with one line, and the
/// view goes on drawing what it has.
final class GlyphDensities {
    typealias Reader = @Sendable (Double) throws -> GlyphTheme

    /// What the queue hands the frame: a density made, or why it could not be.
    final class Inbox: @unchecked Sendable {
        private let lock = NSLock()
        private var landed: [(density: Double, made: Result<GlyphDensity, GlyphFileError>)] = []

        func put(_ density: Double, _ made: Result<GlyphDensity, GlyphFileError>) {
            lock.withLock { landed.append((density, made)) }
        }

        func take() -> [(density: Double, made: Result<GlyphDensity, GlyphFileError>)] {
            lock.withLock {
                defer { landed = [] }
                return landed
            }
        }
    }

    /// What the queue needs to make a density: the scene's theme without its cells, which a density read must match,
    /// and the device and library the scene was prepared with.
    struct Maker: @unchecked Sendable {
        let shape: GlyphTheme
        /// Whether the scene holds its characters' texture, which this density's marks then take as its own did.
        let chars: Bool
        /// Whether the theme has a free layer, so its free marks' pipelines are made.
        let freeLayers: Bool
        /// Whether the written hides the light before it (R8): the scene's, true only in a theme with a cloud in
        /// characters.
        let hides: Bool
        let device: MTLDevice
        let library: MTLLibrary
        /// The scene's glow, made at `prepare` when its own density feeds one.
        let light: GlyphLight?
        /// Whether the scene has clouds whose draw was made without the glow.
        let cloudsUnlit: Bool

        /// `theme`, read at `density`, made into what a frame draws from; a `GlyphFileError` for a theme whose stack
        /// is not the scene's.
        func make(_ theme: GlyphTheme, at density: Double) throws -> GlyphDensity {
            if let problem = Self.mismatch(theme, shape) {
                throw GlyphFileError("density \(GlyphScene.number(density)) \(problem)")
            }
            let traits = GlyphTraits(of: theme)
            let laid = GlyphScene.cellLayers(of: theme, density: density)
            let cells = try GlyphScene.buffer(laid.cells, device: device, label: "glyph cells \(density)")
            // The scene's ground and characters, as its own density's pipelines were made with.
            let pipelines = try GlyphScene.pipelines(
                traits: traits, glow: shape.glow, ground: shape.canvas.ground, chars: chars, freeLayers: freeLayers,
                hides: hides, device: device, library: library)
            let glows = GlyphScene.feedsGlow(traits, shape.glow)
            var light = self.light
            if light == nil, glows, let glow = shape.glow {
                light = try GlyphLight(
                    glow: glow, grains: traits.grains.contains { traits.emitters.contains($0) },
                    clouds: traits.clouds.contains { traits.emitters.contains($0) }, tone: traits.toneEmits,
                    device: device, library: library)
            }
            let reaches = GlyphScene.reaches(shape.glow)
            let cloudsLit = glows && cloudsUnlit
                ? try GlyphClouds.pipeline(
                    near: reaches.near, wide: reaches.wide, hides: hides, device: device, library: library)
                : nil
            let tones = traits.tone
                ? try GlyphTones.layers(
                    GlyphTones.laid(of: theme), device: device, label: "glyph tone cells \(density)")
                : nil
            return GlyphDensity(
                number: density, runs: laid.runs, cells: cells, traits: traits, pipelines: pipelines, light: light,
                cloudsLit: cloudsLit, tones: tones)
        }

        /// What differs between a density's stack and the scene's in what the frame reads from the scene's alone:
        /// the canvas, each entry's kind, name and frame count; nil when nothing does.
        static func mismatch(_ theme: GlyphTheme, _ shape: GlyphTheme) -> String? {
            guard theme.canvas.columns == shape.canvas.columns, theme.canvas.rows == shape.canvas.rows,
                theme.canvas.cell == shape.canvas.cell
            else { return "is on another canvas" }
            guard theme.stack.count == shape.stack.count else {
                return "has \(theme.stack.count) entries, the scene \(shape.stack.count)"
            }
            for (i, (a, b)) in zip(theme.stack, shape.stack).enumerated() {
                switch (a, b) {
                case (.layer(let a), .layer(let b))
                    where a.name == b.name && a.kind == b.kind && a.free == b.free && (a.cloud == nil) == (b.cloud == nil)
                        && a.tone == b.tone && a.frames.count == b.frames.count:
                    continue
                case (.field(let a, _, _, _), .field(let b, _, _, _)) where a == b:
                    continue
                default:
                    return "differs from the scene's stack at entry \(i)"
                }
            }
            return nil
        }
    }

    /// The density the scene was given: drawn by a new view, and never let go (R6).
    let given: Double
    private let reader: Reader?
    private let log: @Sendable (String) -> Void
    private let queue = DispatchQueue(label: "cozydev glyph densities", qos: .utility)
    private let inbox = Inbox()
    private var maker: Maker?

    /// The densities loaded, the scene's own among them once it is prepared.
    private(set) var loaded: [Double: GlyphDensity] = [:]
    /// Those being read, and those given up.
    private(set) var reading: Set<Double> = []
    private(set) var givenUp: Set<Double> = []
    /// Called on the main thread when a density some view wants has landed, so that a still window draws it at once
    /// rather than at its next redraw.
    var onLanded: (() -> Void)?
    /// What each view drew in its last frame, and what its window wants.
    private var drawnBy: [Int: Double] = [:]
    private var wantedBy: [Int: Double] = [:]

    init(given: Double, reader: Reader?, log: @escaping @Sendable (String) -> Void) {
        self.given = given
        self.reader = reader
        self.log = log
    }

    /// The scene's own density, made at `prepare`, and what a read needs to make another.
    func prepared(_ first: GlyphDensity, maker: Maker) {
        loaded[given] = first
        self.maker = maker
    }

    /// Whether the scene reads other densities at all.
    var reads: Bool { reader != nil }

    /// A density of the scene's: one of the canvas's that is the scene's own within a billionth is that one.
    private func named(_ density: Double) -> Double { abs(density - given) <= 1e-9 ? given : density }

    /// One read of `density` started on the queue, unless it is loaded, being read or given up, or the scene has no
    /// reader or is not prepared.
    func wanted(_ density: Double) {
        let density = named(density)
        guard let reader, let maker, loaded[density] == nil, !reading.contains(density), !givenUp.contains(density)
        else { return }
        reading.insert(density)
        let inbox = self.inbox, nudge = Nudge(self)
        queue.async {
            do {
                let theme = try reader(density)
                inbox.put(density, .success(try maker.make(theme, at: density)))
            } catch let error as GlyphFileError {
                inbox.put(density, .failure(error))
            } catch {
                inbox.put(density, .failure(GlyphFileError("\(error)")))
            }
            // Nothing is drawn from here: the main thread takes the density, and asks for a redraw when a view
            // wants it.
            DispatchQueue.main.async { nudge.densities?.landed() }
        }
    }

    /// The densities as the queue may name them: looked at only on the main thread.
    private final class Nudge: @unchecked Sendable {
        weak var densities: GlyphDensities?
        init(_ densities: GlyphDensities) { self.densities = densities }
    }

    /// On the main thread, after a read: what landed is taken, and a density some view wants asks for a redraw.
    private func landed() {
        if drain() { onLanded?() }
    }

    /// What the queue has made since the last frame, taken at the top of a frame on the thread that draws: a density
    /// some view wants is loaded, one that lands for nobody is dropped, and one that could not be read is given up
    /// with one line.
    /// Whether a density some view wants was loaded.
    @discardableResult
    func drain() -> Bool {
        var wanted = false
        for (density, made) in inbox.take() {
            reading.remove(density)
            switch made {
            case .success(let made):
                if wantedBy.values.contains(density) {
                    loaded[density] = made
                    wanted = true
                }
            case .failure(let error):
                givenUp.insert(density)
                log("cozydev: the glyph theme's density \(GlyphScene.number(density)) cannot be read, and the one "
                    + "drawn is drawn larger: \(error.description)")
            }
        }
        return wanted
    }

    /// The density `view` draws in a frame whose window wants `wanted`: that one when it is loaded, else what the view
    /// drew last, else the scene's own; the wanted one is asked for, and whatever no view draws or wants is let go.
    /// Without a reader, the scene's own at every scale.
    @discardableResult
    func choose(view: Int, wanted: Double) -> GlyphDensity? {
        guard reader != nil else {
            drawnBy[view] = given
            return loaded[given]
        }
        let wanted = named(wanted)
        wantedBy[view] = wanted
        self.wanted(wanted)
        let last = drawnBy[view].flatMap { loaded[$0] != nil ? $0 : nil }
        let drawn = loaded[wanted] != nil ? wanted : last ?? given
        drawnBy[view] = drawn
        letGo()
        return loaded[drawn]
    }

    /// The density `view` drew in its last frame; the scene's own before its first.
    func drawn(by view: Int) -> Double { drawnBy[view] ?? given }

    /// The density `view`'s window wants, when it is being read.
    func reading(for view: Int) -> Double? { wantedBy[view].flatMap { reading.contains($0) ? $0 : nil } }

    func viewClosed(_ view: Int) {
        drawnBy[view] = nil
        wantedBy[view] = nil
        letGo()
    }

    /// Every loaded density no view draws or wants let go, the scene's own never.
    private func letGo() {
        let kept = Set(drawnBy.values).union(wantedBy.values)
        for density in loaded.keys where density != given && !kept.contains(density) { loaded[density] = nil }
    }

    /// For the tests: waits until every read started has left its density in the inbox.
    func settle() { queue.sync {} }
}
