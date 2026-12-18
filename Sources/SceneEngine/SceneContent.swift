import Foundation
import Metal
import CozyCore

/// One layer of a scene: what it is called, how often it changes, whether
/// the guard may draw it on the coarse grid, and whether it is the man's.
/// Sprites never coarsen, so the man keeps his size.
public struct SceneLayerSpec: Sendable {
    public let name: String
    public let cadence: LayerCadence
    public let coarsens: Bool
    /// The man's layer: the one layer that moves in the alarm (`SceneMotion.alarm`).
    public let isMan: Bool
    /// What the layer draws can change with the man (a door he opens, the lantern's beam), so the alarm looks at
    /// its revision with each of his frames and draws it, still, when that changed.
    public let followsMan: Bool
    /// What the layer draws reads the lantern but does not otherwise follow the man (Lighthouse's sea, its glow on the
    /// lens), so the alarm looks at it on the tick the view's lantern changes (`SceneContent.lantern(view:)`).
    public let readsLantern: Bool

    public init(
        name: String, cadence: LayerCadence, coarsens: Bool, isMan: Bool = false, followsMan: Bool = false,
        readsLantern: Bool = false
    ) {
        self.name = name
        self.cadence = cadence
        self.coarsens = coarsens
        self.isMan = isMan
        self.followsMan = followsMan
        self.readsLantern = readsLantern
    }
}

/// A rectangle of scene pixels on the base grid, from (x0, y0) at its top left up to but not including (x1, y1).
public struct LayerBox: Equatable, Sendable {
    public var x0: Int, y0: Int, x1: Int, y1: Int

    public init(x0: Int, y0: Int, x1: Int, y1: Int) {
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
    }

    /// The smallest box of whole pixels holding a box of fractional ones, x0, y0, x1, y1.
    public init(_ box: SIMD4<Float>) {
        func whole(_ v: Float, _ rule: FloatingPointRoundingRule) -> Int {
            v.isFinite ? Int(max(min(v.rounded(rule), 1e9), -1e9)) : (v > 0 ? Int(1e9) : Int(-1e9))
        }
        self.init(x0: whole(box.x, .down), y0: whole(box.y, .down), x1: whole(box.z, .up), y1: whole(box.w, .up))
    }

    /// Both boxes, and what lies between them.
    public func union(_ other: LayerBox) -> LayerBox {
        LayerBox(x0: min(x0, other.x0), y0: min(y0, other.y0), x1: max(x1, other.x1), y1: max(y1, other.y1))
    }
}

/// What a layer is drawn for.
public struct SceneFrame: Sendable {
    /// This layer's texture, in its own grid's pixels.
    public let width: Int, height: Int
    /// Seconds since the engine's origin (on the CACurrentMediaTime base),
    /// that is since cozydev started. A `Float` of it loses precision as it
    /// grows: after a day a step is about 8 ms, a third of a frame, and after
    /// some days motion visibly stutters. Content wraps it by its own loop
    /// lengths, in `Double`, before it converts it for a shader.
    public let time: TimeInterval
    /// The wall clock, for the day.
    public let date: Date
    public let still: Bool
    public let light: Bool
    /// The number of the `SceneView` the layer is drawn for, 1, 2, 3… as the
    /// engine made them; a content keeps what differs between windows (the
    /// man, his signals) by it.
    public let view: Int
    /// What the agent in that window's selected tab is doing.
    public let signals: SceneSignals
    /// Whether the layer is on the coarse grid, two scene pixels a texel each way, so a layer that counts its
    /// lengths in scene pixels draws the same picture at half the resolution.
    public let coarse: Bool
    /// Whether the scene stands still for the whole frame, which the world a content updates once a frame (the
    /// man's director) goes by. It is the frame's, the same for every layer, while `still` is how this layer is
    /// drawn: in the alarm every layer but the man's is drawn still and the man walks. Unless given, it is `still`.
    public let directorStill: Bool
    /// Whether the scene is in everyday motion: moving at its own cadences (`SceneMotion.moving`) with Reduce Motion
    /// off. The man's small moments (the greeting, the cap's settle, his breath, his glances) play only then.
    public let everyday: Bool
    /// Whether everyday motion can be counted on to come back: the scene has it now, or the window not being in
    /// front is all that keeps it from it (`MotionPolicy.everydayCanReturn`). A commit waits for the man to conjure
    /// it only then; wherever anything else holds the scene still (Motion "Stilla", the pause key, Reduce Motion,
    /// Low Power Mode, heat, the saver mode on battery, nobody at the Mac) its mushroom comes up at once.
    public let everydayCanReturn: Bool
    /// The text's right edge in points from the layer's left edge, or nil when nobody said. It stays in points on
    /// a coarse layer, whose draws scale it.
    public let textRight: Double?
    /// Whether the frame's view is a terminal window or the panel, whose scene keeps to the strip right of the text,
    /// and not a surface the scene has to itself (a background, a window of its own). Unless given it is a terminal's,
    /// as the studio's and the tests' frames are. It does not go by `textRight`, which a terminal's view lacks until its
    /// first layout.
    public let inStrip: Bool

    public init(
        width: Int, height: Int, time: TimeInterval, date: Date, still: Bool, light: Bool, view: Int = 0,
        signals: SceneSignals = SceneSignals(), coarse: Bool = false, directorStill: Bool? = nil, everyday: Bool = false,
        textRight: Double? = nil, everydayCanReturn: Bool = false, inStrip: Bool = true
    ) {
        self.width = width
        self.height = height
        self.time = time
        self.date = date
        self.still = still
        self.light = light
        self.view = view
        self.signals = signals
        self.coarse = coarse
        self.directorStill = directorStill ?? still
        self.everyday = everyday
        self.everydayCanReturn = everydayCanReturn
        self.textRight = textRight
        self.inStrip = inStrip
    }
}

/// A scene: a stack of layers, each drawn into its own texture.
public protocol SceneContent: AnyObject {
    var layers: [SceneLayerSpec] { get }
    /// Builds the pipelines and resources the scene needs, once.
    func prepare(_ renderer: SceneRenderer) throws
    /// Draws one layer, premultiplied, into a texture already cleared to transparent.
    func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder)
    /// How strong the glyph rim should be over this scene now, 0...1.
    func textRim(at date: Date) -> Double
    /// A number that changes whenever the layer's pixels would; nil means always redraw. A due layer whose
    /// revision equals the one last drawn is skipped, and no buffer is made when no due layer is left.
    func revision(layer: Int, frame: SceneFrame) -> Int?
    /// Whether the layer draws nothing for this frame, so its texture stays transparent: the compositor does not
    /// stack it. Asked when the layer is drawn, after `encode`; it must be true only when `encode` drew nothing.
    func drawsNothing(layer: Int, frame: SceneFrame) -> Bool
    /// Where the layer's pixels can be other than transparent for this frame, in scene pixels of the base grid
    /// (a coarse layer's too), or nil when they can be anywhere. Asked with `drawsNothing`. It may be larger than
    /// what is drawn, never smaller: the compositor stacks the layer only inside it.
    func box(layer: Int, frame: SceneFrame) -> LayerBox?
    /// The view is gone: whatever the content kept for it can go too.
    func viewClosed(_ view: Int)
    /// What the world is seen from changed (the remote's place, weather or events): whatever the content made of
    /// the world for a tick is made again at the next frame, though the tick and the day stand still.
    func worldChanged()
    /// What the person's look sets per part of the day (the shadow behind the text, the sky's dimming): the content
    /// keeps it and reads it from then on.
    func tuned(_ tune: SceneTune)
    /// A number that changes whenever the view's lantern does, as of the last frame drawn for the view, or nil
    /// when the content has none. The alarm looks at the layers that read it (`SceneLayerSpec.readsLantern`) only
    /// on a tick it changed.
    func lantern(view: Int) -> Int?
    /// The alarm's tail as of the last frame drawn for the view (`DirectorOutput.alarmTail`, `alarmRests`): the
    /// scene seconds its script's end and what it let go would need were the wait over now, and whether nothing
    /// moves while the wait lasts. Nil when there is none, as in a content without an alarm's script.
    func alarmTail(view: Int) -> (seconds: TimeInterval, rests: Bool)?
    /// What the figure overlays draw over the scene for the frame of the man's layer, the man first: each in his
    /// own small layer, since the man's layer itself draws nothing.
    func figureDraws(frame: SceneFrame) -> [FigureDraw]
    /// Where the man's cap is in the view's points (x from the left, y down from the top), as of the last frame
    /// drawn for the view, or nil when the content has no man or has drawn none: where the fireflies leave from.
    func hatPoint(view: Int) -> SIMD2<Double>?
    /// The doc a still of the scene is drawn from by a scene of its own (`StillScene`), or nil when the content has
    /// none, as plain ink has not.
    var stillDoc: SceneDoc? { get }
}

extension SceneContent {
    /// Always redrawn, as every layer was before revisions.
    public func revision(layer: Int, frame: SceneFrame) -> Int? { nil }

    /// Every layer is stacked, as every layer was before blank layers were skipped.
    public func drawsNothing(layer: Int, frame: SceneFrame) -> Bool { false }

    /// The whole layer.
    public func box(layer: Int, frame: SceneFrame) -> LayerBox? { nil }

    /// Nothing is kept per view.
    public func viewClosed(_ view: Int) {}

    /// Nothing is kept of the world.
    public func worldChanged() {}

    /// No look of its own: the theme's rim and sky as they are.
    public func tuned(_ tune: SceneTune) {}

    /// No lantern.
    public func lantern(view: Int) -> Int? { nil }

    /// No alarm's script, no tail.
    public func alarmTail(view: Int) -> (seconds: TimeInterval, rests: Bool)? { nil }

    /// No figures.
    public func figureDraws(frame: SceneFrame) -> [FigureDraw] { [] }

    /// No man, no cap.
    public func hatPoint(view: Int) -> SIMD2<Double>? { nil }

    /// No doc, no still.
    public var stillDoc: SceneDoc? { nil }
}
