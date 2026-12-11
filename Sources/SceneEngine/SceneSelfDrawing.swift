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
    /// Whether the view's alarm moves the scene at `date`, the scene's day: in a saving mode the scene then moves
    /// at 12 frames a second while it holds, and shows a still frame after. False unless the content says.
    func alarmMoves(view: Int, at date: Date) -> Bool
}

extension SceneSelfDrawing {
    public func alarmMoves(view: Int, at date: Date) -> Bool { false }
}
