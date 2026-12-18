import Foundation
import Metal
import CozyCore

/// A theme of more than the strip, shown to each view in the form it is for: a terminal window and the panel the
/// strip's, when the theme has one, and every other surface the screen's, when it has one; else the form it has
/// (`form(for:)`). Each form is a `GlyphScene` of its own, made by `maker` from the form's part of the file with its
/// own densities.
///
/// The first form any view asks for (or the rim, before any view) is made and prepared at once, as a scene is made at
/// launch. A further form is read and made on a utility queue of its own and prepared on the main thread when it
/// lands, as `GlyphDensities` reads a density: no frame waits for it, the view goes on drawing the scene it has (a new
/// view the one held), and the windows are asked to draw again when it lands. A form that cannot be made is given up
/// with one line, and its views show the other. A form's scene is let go when no open view shows or wants it
/// (`viewClosed`), never by a count of frames, so a background that rests under a covering window keeps its form;
/// one scene is always held.
///
/// What the engine hands the content once (the redraw `whenChanged` gives, the tune, the renderer `prepare` gives) is
/// kept and handed to every scene made later too. `viewClosed` and `worldChanged` go to every scene held; every
/// other call goes to the scene of the frame's or the view's form.
public final class GlyphFormScenes: SceneSelfDrawing {
    /// Reads a form's part and makes its scene; called off the main thread for every form but the first.
    public typealias Maker = @Sendable (GlyphForm) throws -> GlyphScene

    /// The forms the file holds, in its order.
    public let forms: [GlyphForm]
    private let maker: Maker
    private let log: @Sendable (String) -> Void
    private let queue = DispatchQueue(label: "cozydev glyph forms", qos: .utility)
    private let inbox = Inbox()

    /// The scenes made and held, by form.
    private var held: [GlyphForm: GlyphScene] = [:]
    /// The forms being made on the queue, and those given up.
    private var reading: Set<GlyphForm> = []
    private var givenUp: Set<GlyphForm> = []
    /// The form each view drew in its last frame, and the one it is for.
    private var drawnBy: [Int: GlyphForm] = [:]
    private var wantedBy: [Int: GlyphForm] = [:]
    /// What the engine handed the content, kept for the scenes made later.
    private var renderer: SceneRenderer?
    private var redraw: (() -> Void)?
    private var tune: SceneTune?

    public let layers = [SceneLayerSpec(name: "glyphs", cadence: .everyTicks(1), coarsens: false)]

    /// `forms` is the file's list, never empty; `log` takes the line said for a form that cannot be made.
    public init(forms: [GlyphForm], maker: @escaping Maker, log: @escaping @Sendable (String) -> Void = GlyphFormScenes.standardError) {
        self.forms = forms.isEmpty ? [.strip] : forms
        self.maker = maker
        self.log = log
    }

    /// One line to the standard error, as the app logs.
    public static let standardError: @Sendable (String) -> Void = { line in
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }

    // MARK: Which form

    /// The form a frame's view is for: the strip's in a strip when the theme has one, the screen's outside one when
    /// it has one, else the form it has. It goes by the view's kind alone, never by its width.
    public func form(for frame: SceneFrame) -> GlyphForm {
        form(inStrip: frame.inStrip)
    }

    private func form(inStrip: Bool) -> GlyphForm {
        let fits: GlyphForm = inStrip ? .strip : .screen
        return forms.contains(fits) ? fits : forms[0]
    }

    /// The scene `view` drew its last frame with; nil before its first.
    public func scene(view: Int) -> GlyphScene? { drawnBy[view].flatMap { held[$0] } }

    /// The scene a frame is drawn with, chosen at the top of the frame: the frame's form when it is held, else the one
    /// the view drew last, else one held; a form not held is made at once when no view has drawn yet (so the first
    /// frame of the first view is of its own form, whatever the rim made before it), else asked for on the queue; and
    /// what no view shows or wants any longer is let go.
    private func chosen(for frame: SceneFrame) -> GlyphScene? {
        // A form taken here may be one another view waits for: the windows are asked to draw again, after this frame.
        if drain(), let redraw { DispatchQueue.main.async { redraw() } }
        let view = frame.view, wanted = form(for: frame)
        wantedBy[view] = wanted
        if held[wanted] == nil {
            if drawnBy.isEmpty { makeNow(wanted) } else { read(wanted) }
        }
        let last = drawnBy[view].flatMap { held[$0] != nil ? $0 : nil }
        guard let drawn = held[wanted] != nil ? wanted : last ?? firstHeld else { return nil }
        // A view that moves to another form leaves the one it drew, its state and its density with it.
        if let before = drawnBy[view], before != drawn { held[before]?.viewClosed(view) }
        drawnBy[view] = drawn
        letGo()
        return held[drawn]
    }

    /// The held form first in the file's order.
    private var firstHeld: GlyphForm? { forms.first { held[$0] != nil } }

    /// `form` made and prepared on this thread, and failing that each other form not held or given up, until one is
    /// held: `form` when it can be, else any.
    private func makeNow(_ form: GlyphForm) {
        for each in [form] + forms.filter({ $0 != form })
        where held[form] == nil && (each == form || held.isEmpty) && held[each] == nil && !givenUp.contains(each) {
            do {
                try take(try maker(each), as: each)
            } catch {
                giveUp(each, error)
            }
        }
    }

    /// One read of `form` started on the queue, unless it is held, being read or given up.
    private func read(_ form: GlyphForm) {
        guard held[form] == nil, !reading.contains(form), !givenUp.contains(form) else { return }
        reading.insert(form)
        let maker = self.maker, inbox = self.inbox, nudge = Nudge(self)
        queue.async {
            do {
                inbox.put(form, .success(try maker(form)))
            } catch {
                inbox.put(form, .failure(error))
            }
            // Nothing is drawn from here: the main thread takes the scene, and asks for a redraw when a view wants it.
            DispatchQueue.main.async { nudge.scenes?.landed() }
        }
    }

    /// `scene` held as `form`'s, handed what the engine handed the content, and prepared when a renderer is known.
    private func take(_ scene: GlyphScene, as form: GlyphForm) throws {
        if let renderer { try scene.prepare(renderer) }
        if let tune { scene.tuned(tune) }
        if let redraw { scene.whenChanged(redraw) }
        held[form] = scene
    }

    private func giveUp(_ form: GlyphForm, _ error: Error) {
        givenUp.insert(form)
        let said = (error as? GlyphFileError)?.description ?? "\(error)"
        let other = forms.first { $0 != form && held[$0] != nil }.map { ", and its views show the \($0.rawValue)'s" } ?? ""
        log("cozydev: the glyph theme's \(form.rawValue) form cannot be shown\(other): "
            + said.split(whereSeparator: \.isNewline).joined(separator: " "))
    }

    /// What the queue has made since the last frame, taken on the main thread: a form some view wants is prepared and
    /// held, one that lands for nobody is dropped, and one that could not be made is given up with one line.
    /// Whether a form some view wants was taken.
    @discardableResult
    private func drain() -> Bool {
        var taken = false
        for (form, made) in inbox.take() {
            reading.remove(form)
            switch made {
            case .success(let scene):
                guard held[form] == nil, wantedBy.values.contains(form) else { continue }
                do {
                    try take(scene, as: form)
                    taken = true
                } catch {
                    giveUp(form, error)
                }
            case .failure(let error):
                giveUp(form, error)
            }
        }
        return taken
    }

    /// On the main thread, after a read: what landed is taken, and the windows draw again when a view wants it.
    private func landed() {
        if drain() { redraw?() }
    }

    /// Every held form no open view shows or wants let go, one always kept.
    private func letGo() {
        let kept = Set(drawnBy.values).union(wantedBy.values)
        for form in forms where held[form] != nil && !kept.contains(form) && held.count > 1 { held[form] = nil }
    }

    /// For the tests: waits until every read started has left its scene in the inbox.
    func settle() { queue.sync {} }

    /// What the queue hands the main thread: a form's scene made, or why it could not be.
    private final class Inbox: @unchecked Sendable {
        private let lock = NSLock()
        private var landed: [(form: GlyphForm, made: Result<GlyphScene, Error>)] = []

        func put(_ form: GlyphForm, _ made: Result<GlyphScene, Error>) {
            lock.withLock { landed.append((form, made)) }
        }

        func take() -> [(form: GlyphForm, made: Result<GlyphScene, Error>)] {
            lock.withLock {
                defer { landed = [] }
                return landed
            }
        }
    }

    /// The scenes as the queue may name them: looked at only on the main thread.
    private final class Nudge: @unchecked Sendable {
        weak var scenes: GlyphFormScenes?
        init(_ scenes: GlyphFormScenes) { self.scenes = scenes }
    }

    // MARK: SceneContent

    /// The renderer kept for the scenes made later, and every scene held prepared.
    public func prepare(_ renderer: SceneRenderer) throws {
        self.renderer = renderer
        for scene in held.values { try scene.prepare(renderer) }
    }

    public func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {}

    /// The rim of a scene held, the strip's first, since the forms share their rim; before anything is held, a
    /// terminal window's form is made for it, and let go at the first frame of a view of another form.
    public func textRim(at date: Date) -> Double {
        if held.isEmpty { makeNow(form(inStrip: true)) }
        guard let scene = held[form(inStrip: true)] ?? firstHeld.flatMap({ held[$0] }) else { return InkContent.rim }
        return scene.textRim(at: date)
    }

    public func revision(layer: Int, frame: SceneFrame) -> Int? {
        chosen(for: frame)?.revision(layer: layer, frame: frame) ?? 0
    }

    public func viewClosed(_ view: Int) {
        drawnBy[view] = nil
        wantedBy[view] = nil
        for scene in held.values { scene.viewClosed(view) }
        letGo()
    }

    public func worldChanged() {
        for scene in held.values { scene.worldChanged() }
    }

    public func tuned(_ tune: SceneTune) {
        self.tune = tune
        for scene in held.values { scene.tuned(tune) }
    }

    // MARK: SceneSelfDrawing

    public var pixelsPerPoint: Double { firstHeld.flatMap { held[$0]?.pixelsPerPoint } ?? 2 }

    /// The most passes any form's scene may time, so the timer made once for the content has room for every form.
    public var timedPasses: Int { GlyphScene.mostTimedPasses }

    public var scalesWithWindow: Bool { true }

    /// Whether a scene held reads the numbers the agent layer's stamps give.
    public var readsNumbers: Bool { held.values.contains { $0.readsNumbers } }

    public func alarmMoves(view: Int, now: Date, day: Date) -> Bool {
        scene(view: view)?.alarmMoves(view: view, now: now, day: day) ?? false
    }

    public func whenChanged(_ redraw: @escaping () -> Void) {
        self.redraw = redraw
        for scene in held.values { scene.whenChanged(redraw) }
    }

    public func encodeFrame(queue: MTLCommandQueue, frame: SceneFrame, target: MTLTexture, timing: LayerTimer.Frame?)
        -> MTLCommandBuffer
    {
        if let scene = chosen(for: frame) {
            return scene.encodeFrame(queue: queue, frame: frame, target: target, timing: timing)
        }
        // No form could be made: plain ink, as a launch shows for a file that does not read.
        guard let buffer = queue.makeCommandBuffer() else {
            fatalError("GlyphFormScenes: the queue gave no command buffer")
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = SceneRenderer.ink
        pass.colorAttachments[0].storeAction = .store
        buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        return buffer
    }

    /// The scale the panel's strip is drawn at in a view `height` points high (`GlyphScene.scale(forHeight:)`), from a
    /// terminal window's form; nil when no scene is held.
    public func scale(forHeight height: Double, pixelsPerPoint: Double) -> Double? {
        (held[form(inStrip: true)] ?? firstHeld.flatMap { held[$0] })?
            .scale(forHeight: height, pixelsPerPoint: pixelsPerPoint)
    }
}
