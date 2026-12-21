import Foundation

/// The slow movement of a cloud's camera, one a camera, each coming back to where it began. Its periods are whole
/// ticks; the calm's bounds are `GlyphCaps.turnTicks`, `swingTicks`, `swayDegrees` and `driftShare`.
public enum GlyphCloudMotion: Equatable, Sendable {
    /// The cloud turns about the vertical axis through `pivot` (its x and z), counter-clockwise seen from above
    /// unless `reverse`.
    case turn(ticks: Int, pivot: [Double], reverse: Bool)
    /// The camera swings `degrees` to each side about the vertical axis through what it looks at.
    case sway(ticks: Int, degrees: Double)
    /// The camera goes `along` away and back, three world coordinates.
    case drift(ticks: Int, along: [Double])

    public var ticks: Int {
        switch self {
        case .turn(let ticks, _, _), .sway(let ticks, _), .drift(let ticks, _): ticks
        }
    }
}

/// A cloud's camera: `eye` and `look` are world coordinates, `fov` the degrees over the canvas's height and `centre`
/// where `look` lands, in points from the canvas's top-left.
public struct GlyphCamera: Equatable, Sendable {
    public var eye: [Double], look: [Double], fov: Double, centre: [Double], motion: GlyphCloudMotion?

    public init(eye: [Double], look: [Double], fov: Double, centre: [Double], motion: GlyphCloudMotion? = nil) {
        self.eye = eye
        self.look = look
        self.fov = fov
        self.centre = centre
        self.motion = motion
    }
}

/// A point cloud: the layer's points seen through `camera`. `unit` is a step of a point's x, y and z in world units;
/// `fog` is `[start, length]` in world units (a point's light falls as `exp(−max(d − start, 0) / length)` of its
/// distance `d` from the eye); `sizeAt` the distance at which a point has its own size; `light` the direction toward
/// the light, nil for a cloud its normals' direction does not light; `ambient` what a point facing away from the light
/// keeps; `back` what a point facing away from the eye keeps (1 is all of it); `lit` how much of the glow a point that
/// does not shine takes; `emitters` how many of the first points shine; `chars` whether its points are gathered into
/// characters, each in the theme's material it names (R1), and not drawn as dots; `tone` whether they are gathered to
/// the tone grid instead, each point's five material bits then naming its surface; `front` the last of its drawn
/// points, lifted and perhaps feeding the glow.
public struct GlyphCloud: Equatable, Sendable {
    public var camera: GlyphCamera
    public var unit: Double
    public var fog: [Double]
    public var sizeAt: Double
    public var light: [Double]?
    public var ambient: Double, back: Double, lit: Double
    public var emitters: Int
    public var chars: Bool
    public var tone: Bool
    public var front: GlyphFront?
    /// The point a `turn` and a `tilt` follow turn the cloud about, three world coordinates; nil for the one
    /// `heldPivot` gives.
    public var pivot: [Double]?
    /// The name of the cloud of the same form this one rides: it turns with that cloud's turn as well as its own.
    public var rides: String?

    public init(
        camera: GlyphCamera, unit: Double, fog: [Double], sizeAt: Double, light: [Double]? = nil, ambient: Double,
        back: Double, lit: Double, emitters: Int, chars: Bool = false, tone: Bool = false, front: GlyphFront? = nil,
        pivot: [Double]? = nil, rides: String? = nil
    ) {
        self.camera = camera
        self.unit = unit
        self.fog = fog
        self.sizeAt = sizeAt
        self.light = light
        self.ambient = ambient
        self.back = back
        self.lit = lit
        self.emitters = emitters
        self.chars = chars
        self.tone = tone
        self.front = front
        self.pivot = pivot
        self.rides = rides
    }

    /// The pivot the engine turns and tilts about (R1): the cloud's own, else a turn motion's x and z at height 0, else
    /// the origin; each number held within `±GlyphCaps.cloudReach`, and one that is not finite 0.
    public var heldPivot: SIMD3<Double> {
        func held(_ value: Double) -> Double {
            value.isFinite ? min(max(value, -GlyphCaps.cloudReach), GlyphCaps.cloudReach) : 0
        }
        if let pivot, pivot.count == 3 { return SIMD3(held(pivot[0]), held(pivot[1]), held(pivot[2])) }
        if case .turn(_, let pivot, _)? = camera.motion, pivot.count == 2 { return SIMD3(held(pivot[0]), 0, held(pivot[1])) }
        return SIMD3(0, 0, 0)
    }

    /// Whether the cloud turns: by its camera's turn motion, or by a follow of `turn` among `follows`, its layer's.
    func turns(follows: [GlyphLayerFollow]) -> Bool {
        if case .turn? = camera.motion { return true }
        return follows.contains { $0.what == .turn }
    }
}

/// The front of a cloud in tone: the last `points` of the points it draws, whose tone is raised by `lift` times the
/// front's strength, and which feed the glow as shining points do when it has an `emit`.
public struct GlyphFront: Equatable, Sendable {
    public var points: Int
    public var lift: Double
    public var emit: GlyphEmit?

    public init(points: Int, lift: Double, emit: GlyphEmit? = nil) {
        self.points = points
        self.lift = lift
        self.emit = emit
    }
}

/// What a point of a cloud in characters is drawn in: each cell takes the point nearest the eye of those landing in
/// it, and the character of `among`, the material's ramp of the theme's characters by index, the character of the
/// least light first, that the point's light times `gain` (held to 0…1) falls on; its ink is lit by
/// `dim + (1 − dim) × light`. `ground` is the ink laid under the written cell, nil for none.
public struct GlyphMaterial: Equatable, Sendable {
    public var among: [Int]
    public var gain: Double
    public var dim: Double
    public var ground: Int?

    public init(among: [Int], gain: Double, dim: Double, ground: Int? = nil) {
        self.among = among
        self.gain = gain
        self.dim = dim
        self.ground = ground
    }
}

/// One point of a cloud, 12 bytes (three little-endian `UInt32`). Word 0: `x | y << 16`. Word 1: `z | light << 16 |
/// size << 24`. Word 2: `ink` 12 bits, a `flat` bit (12), the point's material among the theme's in five bits
/// (13–17; 0 in a cloud of dots) and the normal's 14 bits (18–31). `x`, `y` and `z` are `Int16` steps of the cloud's `unit`; `size` is in eighths of a point. Whether a
/// point shines is its place in the cloud, not a bit. A point of a cloud in tone has no ink, and its surface's sixth bit
/// stands in the ink's highest (11), so that it names one of 64 surfaces (R9); in a cloud in characters or of dots
/// that bit is the ink's, and a material is one of 32.
public struct GlyphCloudPoint: Equatable, Sendable {
    public static let bytes = 12

    public var x: Int, y: Int, z: Int, light: Int, size: Int, ink: Int
    /// The index of the theme's material the point is drawn in, 0 to 31 (R1), or in a cloud in tone of its surface,
    /// 0 to 63 (R9).
    public var material: Int
    /// The 14-bit octahedral code of the point's normal; nil is a flat point, which has none.
    public var normal: Int?
    /// What the bits held that no point of the model has: set only by `at`, for the reader to refuse.
    public private(set) var flatHasNormal = false

    /// A point, each part held to its bits (a size of 0 is the reader's to refuse, as a free mark's is).
    public init(x: Int, y: Int, z: Int, light: Int, size: Int, ink: Int, normal: Int? = nil, material: Int = 0) {
        precondition([x, y, z].allSatisfy { (-32768...32767).contains($0) }, "a cloud point's place out of range")
        precondition((0...255).contains(light) && (0...255).contains(size), "a cloud point's light or size out of range")
        precondition((0...4095).contains(ink), "a cloud point's ink out of range")
        precondition(normal.map { (0..<(1 << 14)).contains($0) } ?? true, "a cloud point's normal out of range")
        precondition((0...63).contains(material), "a cloud point's material out of range")
        precondition(material < 32 || ink == 0, "a cloud point's surface past 31 takes its ink's highest bit")
        self.x = x
        self.y = y
        self.z = z
        self.light = light
        self.size = size
        self.ink = ink
        self.normal = normal
        self.material = material
    }

    /// Points across, as the point has its own size.
    public var points: Double { Double(size) / 8 }
    /// What the point covers at its own size, in square points.
    public var area: Double { points * points }

    /// The point at `index` of a cloud's records. The caller keeps `index` inside `data.count / bytes`.
    public static func at(_ index: Int, in data: Data, inTone: Bool = false) -> GlyphCloudPoint {
        let start = data.startIndex + index * bytes
        return GlyphCloudPoint(record: data[start..<(start + bytes)], inTone: inTone)
    }

    /// The point a record of twelve bytes holds: in a cloud in tone (`inTone`) bit 11 is its surface's sixth bit and
    /// its ink 0, in any other its ink's highest bit.
    public init(record: Data, inTone: Bool) {
        let start = record.startIndex
        func word(_ n: Int) -> UInt32 {
            (0..<4).reduce(UInt32(0)) { $0 | UInt32(record[start + 4 * n + $1]) << (8 * UInt32($1)) }
        }
        let w0 = word(0), w1 = word(1), w2 = word(2)
        func signed(_ bits: UInt32) -> Int { Int(Int16(bitPattern: UInt16(truncatingIfNeeded: bits))) }
        let flat = w2 >> 12 & 1 == 1, code = Int(w2 >> 18)
        let sixth = inTone ? w2 >> 11 & 1 : 0
        // The fields are set directly, not through the initialiser's preconditions: a file's bytes may hold what no
        // point of the model has (a surface past 31 beside an ink), which the reader refuses with a line.
        x = signed(w0)
        y = signed(w0 >> 16)
        z = signed(w1)
        light = Int(w1 >> 16 & 0xff)
        size = Int(w1 >> 24)
        ink = Int(w2 & (inTone ? 0x7ff : 0xfff))
        normal = flat ? nil : code
        material = Int(w2 >> 13 & 0x1f | sixth << 5)
        flatHasNormal = flat && code != 0
    }

    /// Appends the point's twelve bytes, lowest first.
    public func append(to data: inout Data) {
        func u16(_ value: Int) -> UInt32 { UInt32(UInt16(bitPattern: Int16(value))) }
        let w0 = u16(x) | u16(y) << 16
        let w1 = u16(z) | UInt32(light) << 16 | UInt32(size) << 24
        let w2 = UInt32(ink) | UInt32(material & 31) << 13 | UInt32(material >> 5) << 11
            | (normal == nil ? 1 << 12 : UInt32(normal ?? 0) << 18)
        for word in [w0, w1, w2] { for i in 0..<4 { data.append(UInt8(truncatingIfNeeded: word >> (8 * UInt32(i)))) } }
    }

    /// The octahedral code (7 + 7 bits) of a direction; a direction of no length is the one along z.
    public static func code(of direction: SIMD3<Double>) -> Int {
        let sum = abs(direction.x) + abs(direction.y) + abs(direction.z)
        guard sum.isFinite, sum > 0 else { return code(of: SIMD3(0, 0, 1)) }
        var u = direction.x / sum, v = direction.y / sum
        if direction.z < 0 {
            let folded = ((1 - abs(v)) * (u < 0 ? -1 : 1), (1 - abs(u)) * (v < 0 ? -1 : 1))
            (u, v) = folded
        }
        func step(_ value: Double) -> Int { min(127, max(0, Int(((value * 0.5 + 0.5) * 127).rounded()))) }
        return step(u) | step(v) << 7
    }

    /// The unit direction a code names.
    public static func direction(of code: Int) -> SIMD3<Double> {
        var u = Double(code & 127) / 127 * 2 - 1, v = Double(code >> 7 & 127) / 127 * 2 - 1
        let z = 1 - abs(u) - abs(v)
        if z < 0 {
            let folded = ((1 - abs(v)) * (u < 0 ? -1 : 1), (1 - abs(u)) * (v < 0 ? -1 : 1))
            (u, v) = folded
        }
        let length = (u * u + v * v + z * z).squareRoot()
        return SIMD3(u, v, z) / length
    }
}
