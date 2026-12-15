import Foundation
import Metal

/// A scene that draws its whole frame itself, straight into the target, rather than layer by layer into textures the
/// compositor stacks: a glyph scene, whose marks are drawn in the window's own pixels. The renderer hands it the frame
/// (`SceneRenderer.encodeFrame`), the view makes its drawable `pixelsPerPoint` times the base grid, and no layer
/// texture is made for it. Its one layer spec is still asked for its cadence and revision, as any content's are.
public protocol SceneSelfDrawing: SceneContent {
    /// Target pixels a point the content wants; the view gives at most the screen's.
    var pixelsPerPoint: Double { get }
    /// The whole frame into `target`, in one uncommitted command buffer. The tick is the frame's own: Int(frame.time × 24).
    func encodeFrame(queue: MTLCommandQueue, frame: SceneFrame, target: MTLTexture, timing: LayerTimer.Frame?)
        -> MTLCommandBuffer
    /// Whether the view's alarm moves the scene at `now` on the wall clock and `day` on the scene's: in a saving mode
    /// the scene then moves in light while it holds, and shows a still frame after. False unless the content says.
    func alarmMoves(view: Int, now: Date, day: Date) -> Bool
    /// The most passes a frame samples into its timing beyond one a layer and the compositor's: a timer for the content
    /// (`LayerTimer(device:content:)`) has room for them. 0 unless the content says.
    var timedPasses: Int { get }
    /// `redraw` is called on the main thread when what the content shows has changed without any frame asking, as
    /// when a glyph scene's density lands while its windows stand still; the engine hands it its windows' redraw.
    /// Nothing is called unless the content says.
    func whenChanged(_ redraw: @escaping () -> Void)
    /// Whether the scene grows with its window, so that the window gives its strip room in proportion to the height
    /// (`TextWidth.gapFactor`). False unless the content says.
    var scalesWithWindow: Bool { get }
    /// Whether what the scene shows reads the numbers the agent layer's stamps give (`GlyphNumber`), so a change of
    /// those stamps alone must ask it again. False unless the content says.
    var readsNumbers: Bool { get }
}

extension SceneSelfDrawing {
    public func alarmMoves(view: Int, now: Date, day: Date) -> Bool { false }
    public var timedPasses: Int { 0 }
    public func whenChanged(_ redraw: @escaping () -> Void) {}
    public var scalesWithWindow: Bool { false }
    public var readsNumbers: Bool { false }
}
