import CoreGraphics

/// One shape of a figure part, in points with the origin at the top left and y growing downward.
public enum FigureShape {
    case roundRect(CGRect, radius: Double)
    /// `rotation` is in radians, about the centre.
    case ellipse(center: CGPoint, rx: Double, ry: Double, rotation: Double)
    case circles([(center: CGPoint, r: Double)])
    /// Absolute SVG path data, see `FigurePath`.
    case path(String)
}

/// Which colours a part is painted with; the caller maps a ramp and a shade to a palette index.
public enum Ramp: Equatable, Sendable {
    case cap, spot(group: Int), face, eye, body, ski, klump, klumpEye, stem, ball, gloss
}

public enum Shade: Equatable, Sendable {
    case outline, line, shadow, base, hi
}

/// A part of the figure. Parts are listed back to front.
public struct FigurePart {
    public var name: String
    /// Parts in the same group do not draw inner lines or shade against each other.
    public var group: String
    public var ramp: Ramp
    /// A detail (eyes, spots) is flat: it takes part in neither lines nor shading.
    public var detail: Bool
    public var shapes: [FigureShape]
    /// The point a part's rotation turns about.
    public var pivot: CGPoint
    /// A hairline (a pole's shaft, the lift's rod) is a detail drawn a pixel thick in the line's ink, as a line of
    /// pixels is drawn by hand: one pixel for each row it crosses, or each column when it lies flatter than steep, the
    /// one it covers most, and any it covers nearly whole. No outline is drawn round it, so a thin thing stays thin.
    public var hairline: Bool
    /// A bare part (a ski, the pair he carries or leans on the wall) is painted in its ramp's light and shade with no
    /// line round it and none where it meets another part, only a key of one pixel in the line's ink under it, where
    /// nothing else is, so a thing two pixels wide stays two pixels wide and slimmer than the boot on it. The key is
    /// under it only, never at a side, so a drawing and its mirror keep it alike.
    public var bare: Bool

    public init(
        name: String, group: String, ramp: Ramp, detail: Bool, shapes: [FigureShape], pivot: CGPoint,
        hairline: Bool = false, bare: Bool = false
    ) {
        self.name = name
        self.group = group
        self.ramp = ramp
        self.detail = detail || hairline
        self.shapes = shapes
        self.pivot = pivot
        self.hairline = hairline
        self.bare = bare
    }
}

/// How far one part is moved from its rest place. Rotation is in radians about the part's pivot. `scaleY` stretches
/// the part up and down about its pivot, above 1 taller and below 1 squashed, while its width keeps: the squash and
/// stretch of a hop or a drop. A part moved `front` is drawn in front of every part that is not, as a hand raised over
/// the face or onto the cap is, and one moved `back` behind every part that is not, as a ski's tail is behind his
/// boots (the man's rig puts them there, `ManFigure.rig(for:)`).
public struct PartMove {
    public var dx = 0.0, dy = 0.0, rotation = 0.0, scaleY = 1.0, hidden = false, front = false, back = false

    public init(
        dx: Double = 0, dy: Double = 0, rotation: Double = 0, scaleY: Double = 1, hidden: Bool = false,
        front: Bool = false, back: Bool = false
    ) {
        self.dx = dx
        self.dy = dy
        self.rotation = rotation
        self.scaleY = scaleY
        self.hidden = hidden
        self.front = front
        self.back = back
    }
}

/// Moves by part name; a part without an entry stays at rest.
public struct FigurePose {
    public var parts: [String: PartMove]
    /// How many pixels the man's face is drawn from where his face part puts it, so his eyes lead or look without
    /// the face moving: (1, 0) a pixel ahead, the way he faces.
    public var faceShift: (x: Int, y: Int)

    public init(parts: [String: PartMove] = [:], faceShift: (x: Int, y: Int) = (0, 0)) {
        self.parts = parts
        self.faceShift = faceShift
    }
}
