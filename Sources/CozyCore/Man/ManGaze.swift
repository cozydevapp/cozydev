import Foundation

/// Where his eyes look: a pixel's move of the face on his screen, each of `dx` and `dy` −1, 0 or 1, in his box facing
/// right (y down). Facing left it is drawn mirrored with him, so `ahead` is always toward where he faces.
public struct ManGaze: Hashable, Sendable {
    public var dx: Int
    public var dy: Int

    /// Each held to −1...1.
    public init(dx: Int, dy: Int) {
        self.dx = min(max(dx, -1), 1)
        self.dy = min(max(dy, -1), 1)
    }

    public static let straight = ManGaze(dx: 0, dy: 0)
    public static let ahead = ManGaze(dx: 1, dy: 0)
    public static let up = ManGaze(dx: 0, dy: -1)
    public static let downAhead = ManGaze(dx: 1, dy: 1)

    /// As it is seen on the screen: facing left, the sideways part the other way.
    public func onScreen(facingRight: Bool) -> ManGaze {
        facingRight ? self : ManGaze(dx: -dx, dy: dy)
    }

    /// The gaze as it can be drawn on this frame with this face. The face moves only as far as its eyes stay on his
    /// dark screen, in every frame of the face, so the brim and the outline never get an eye pixel and a face that
    /// changes does not move its eyes back and forth. An eye pixel the screen does not show looking straight (a hand
    /// raised in front of a wide face) is not asked about. Where a gaze has no room, ruling R9: sideways is shown
    /// down to that side, which reads clearly, up is left out, and a diagonal keeps one of its parts or neither. A
    /// frame without a face anchor has no gaze: lying or turned, its eyes are drawn in; seen from behind, on the lift,
    /// it has no face at all.
    public func shown(on frame: ManFrame, faces: [IndexedSprite]) -> ManGaze {
        guard let anchor = frame.face, self != .straight else { return .straight }
        let at = (x: anchor.x - frame.origin.x, y: anchor.y - frame.origin.y)
        let candidates: [ManGaze]
        if dy == 0 {
            candidates = [self, ManGaze(dx: dx, dy: 1)]
        } else if dx == 0 {
            candidates = [self]
        } else {
            candidates = [self, ManGaze(dx: dx, dy: 0), ManGaze(dx: 0, dy: dy)]
        }
        return candidates.first { Self.fits($0, faces: faces, on: frame.sprite, at: at) } ?? .straight
    }

    /// `shown(on:faces:)` with every frame of one of his faces.
    public func shown(on frame: ManFrame, face: ManFace) -> ManGaze {
        let count = max(ManSprites.faceFrameCount(face), 1)
        return shown(on: frame, faces: (0..<count).map { ManSprites.face(face, frame: $0) })
    }

    /// His dark face screen's palette indices: the only pixels an eye is drawn on.
    public static let screen = ManSprites.Index.faceShadow...ManSprites.Index.faceHi

    /// Every eye pixel of every face that lands on the screen at `at` lands on it moved by the gaze too.
    static func fits(_ gaze: ManGaze, faces: [IndexedSprite], on sprite: IndexedSprite, at: (x: Int, y: Int)) -> Bool {
        func onScreen(_ x: Int, _ y: Int) -> Bool {
            x >= 0 && y >= 0 && x < sprite.width && y < sprite.height && screen.contains(sprite.pixels[y * sprite.width + x])
        }
        for face in faces {
            for y in 0..<face.height {
                for x in 0..<face.width where face.pixels[y * face.width + x] != 0 {
                    let sx = at.x + x, sy = at.y + y
                    if onScreen(sx, sy), !onScreen(sx + gaze.dx, sy + gaze.dy) { return false }
                }
            }
        }
        return true
    }
}
