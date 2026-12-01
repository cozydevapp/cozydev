import Foundation

/// The scene's pixel grid, counted in points so the same window gets the
/// same scene on every screen. One scene pixel is 1 × 1 pt, which is 2 × 2
/// device pixels on a Retina screen, and the scene is drawn
/// smooth on it. The guard's coarse step draws the layers that allow it on a
/// 2 × 2 pt grid instead, a quarter of the pixels.
///
/// Only the man is pixel art, drawn in his own overlay a pixel a point from
/// his sheets on every screen, a Retina screen showing each pixel as
/// 2 × 2 (Checkpoint A). His layer never
/// coarsens, so at the guard's coarse step he is drawn as at any other time.
/// His places and his steps keep to his own grid, `manScale` scene pixels
/// apart.
public enum SceneGrid {
    public static let pointsPerPixel = 1.0
    public static let coarsePointsPerPixel = 2.0
    /// The man's places and steps only; theme flipbooks are shapes on the 1-pt grid. He stands and steps on whole
    /// points (Checkpoint B, ruling R36; it was 2). The overlays draw him from his baked sheets a pixel a point, his
    /// box `ManSprites.pointSize`. Everything that leans on his grid reads `manScale`, so this is the one number to
    /// change.
    public static let manPointsPerPixel = 1.0

    /// Scene pixels one step of his grid covers on each side.
    public static var manScale: Int { Int(manPointsPerPixel / pointsPerPixel) }

    /// Scene pixels covering a view of this size in points: ceil of each side, at least 1.
    public static func pixels(width: Double, height: Double, pointsPerPixel: Double) -> (width: Int, height: Int) {
        (side(width, pointsPerPixel), side(height, pointsPerPixel))
    }

    private static func side(_ points: Double, _ pointsPerPixel: Double) -> Int {
        max(1, Int((points / pointsPerPixel).rounded(.up)))
    }
}
