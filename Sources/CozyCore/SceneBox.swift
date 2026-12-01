import Foundation

/// A rectangle of scene pixels on the base grid: its top left, x from the left and y from the top, and its size.
public struct SceneBox: Hashable, Sendable {
    public var x: Int, y: Int, width: Int, height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}
