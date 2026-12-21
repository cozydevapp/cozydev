import Foundation
import Metal
import CozyCore

/// The uniforms a cloud's shaders read, eleven rows of four floats, in this order and with no padding between them
/// (`GlyphCloudView` in the cloud's Metal source mirrors it row for row):
///
/// 0. `right`: the camera's right, x y z, then 0.
/// 1. `up`: the camera's up, x y z, then 0.
/// 2. `forward`: the direction it looks, x y z, then 0.
/// 3. `eye`: where it stands, x y z, then 0.
/// 4. `lens`: the focal length in points, the centre's x and y in points from the canvas's top-left, `sizeAt`.
/// 5. `canvas`: the canvas's width and height in points, `unit`, the cloud's first point in the buffer.
/// 6. `fog`: its start, its length, `ambient`, `back`.
/// 7. `light`: the unit direction toward the light, x y z, then 1 when the cloud has a light and 0 when not.
/// 8. `turn`: the turn's cosine and sine, the pivot's x and z.
/// 9. `look`: `lit`, `emitters`, what the draw multiplies a point's light by (set by `GlyphClouds.encode`), and 1 for a
///    cloud in tone, whose points' ink the shaders read as eleven bits (its twelfth is the surface's sixth, R9), else 0.
/// 10. `tilt`: the tilt's cosine and sine, the pivot's y, 0; (1, 0, 0, 0) for a cloud without a tilt.
struct GlyphCloudView: Equatable {
    var right: SIMD4<Float> = .zero
    var up: SIMD4<Float> = .zero
    var forward: SIMD4<Float> = .zero
    var eye: SIMD4<Float> = .zero
    var lens: SIMD4<Float> = .zero
    var canvas: SIMD4<Float> = .zero
    var fog: SIMD4<Float> = .zero
    var light: SIMD4<Float> = .zero
    var turn: SIMD4<Float> = .zero
    var look: SIMD4<Float> = .zero
    var tilt: SIMD4<Float> = SIMD4(1, 0, 0, 0)

    /// The rows in their order, for a test to read each.
    var rows: [SIMD4<Float>] { [right, up, forward, eye, lens, canvas, fog, light, turn, look, tilt] }
}

/// How a cloud is posed by the numbers it follows, in degrees: its turn about the vertical axis through its pivot (nil
/// leaves the turn to its camera's motion), its tilt about the x axis through it, and its light's elevation (nil keeps
/// the light as written).
struct GlyphCloudPose: Equatable {
    var turn: Double? = nil
    var tilt: Double = 0
    var elevation: Double? = nil
}

/// A theme's clouds' points, every cloud's end to end in stack order in one buffer, made only for a theme with a cloud
/// that holds a point. The scene keeps no other copy: its layers' bytes are handed here and stripped.
final class GlyphClouds {
    let buffer: MTLBuffer
    /// Where each cloud's points begin in the buffer, in points, and how many it holds, by stack entry; a cloud that
    /// holds none has neither.
    let first: [Int: Int]
    let count: [Int: Int]
    /// The points' draw, and its draw in a frame with a glow: the lit one made only for a theme with a glow.
    private let plain: MTLRenderPipelineState
    private let lit: MTLRenderPipelineState?

    /// `points` are each cloud's records by stack entry. A cloud holds as many points as its frame claims, held to the
    /// whole records its bytes hold and to its kind's caps (R9): a cloud of dots to `GlyphCaps.cloudPoints` and to what
    /// is left of `GlyphCaps.cloudPointsATheme`, a cloud in characters or in tone to what is left of
    /// `GlyphCaps.charCloudPoints`, which the gathered clouds of both kinds share (R15). The members of an `either`
    /// group show one at a time, so a group takes of each kind's room only what its largest member holds, and each
    /// member is given the room left before the group (R16); the buffer holds every member, all of it held to the cap on
    /// decoded bytes at the theme's density on its canvas, which no read theme passes;
    /// nil when no cloud holds one (Metal makes no buffer of no length). `lit` names the reaches of the theme's glow,
    /// nil for a theme without one.
    init?(
        theme: GlyphTheme, points: [Int: Data], device: MTLDevice, library: MTLLibrary,
        lit: (near: Bool, wide: Bool)?
    ) throws {
        var all = Data(), first: [Int: Int] = [:], count: [Int: Int] = [:]
        // The points each kind holds so far: dots, and the gathered clouds, in characters and in tone together.
        var dots = 0, chars = 0
        let memory =
            GlyphCaps.decodedBytes(at: theme.density, area: GlyphCaps.area(of: theme.canvas)) / GlyphCloudPoint.bytes
        for place in theme.places {
            // The most a member of this place holds of each kind.
            var placeDots = 0, placeChars = 0
            for i in place {
                guard case .layer(let layer) = theme.stack[i], let cloud = layer.cloud, let records = points[i] else {
                    continue
                }
                let claimed = max(0, layer.frames.first?.puts ?? 0)
                let gathered = cloud.chars || cloud.tone
                let room = gathered
                    ? GlyphCaps.charCloudPoints - chars : min(GlyphCaps.cloudPoints, GlyphCaps.cloudPointsATheme - dots)
                let n = min(claimed, records.count / GlyphCloudPoint.bytes, room, memory - all.count / GlyphCloudPoint.bytes)
                guard n > 0 else { continue }
                first[i] = all.count / GlyphCloudPoint.bytes
                count[i] = n
                if gathered { placeChars = max(placeChars, n) } else { placeDots = max(placeDots, n) }
                all.append(records.prefix(n * GlyphCloudPoint.bytes))
            }
            chars += placeChars
            dots += placeDots
        }
        guard !all.isEmpty else { return nil }
        let made = all.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: all.count, options: .storageModeShared)
        }
        guard let made else { throw SceneRendererError.noBuffer("glyph cloud points") }
        made.label = "glyph cloud points"
        buffer = made
        self.first = first
        self.count = count
        // The written hides light before it only in a theme with a cloud in characters (R8).
        let hides = theme.stack.contains { if case .layer(let layer) = $0 { layer.cloud?.chars == true } else { false } }
        plain = try Self.pipeline(near: false, wide: false, hides: hides, device: device, library: library)
        self.lit = try lit.map {
            try Self.pipeline(near: $0.near, wide: $0.wide, hides: hides, device: device, library: library)
        }
    }

    /// The points' pipeline, its vertex stage told which reaches of the glow it reads and its fragment whether the
    /// written hides it (R8), blended as the free marks' are: one, one − source alpha, and a point that gives no alpha
    /// is added.
    static func pipeline(near: Bool, wide: Bool, hides: Bool, device: MTLDevice, library: MTLLibrary) throws
        -> MTLRenderPipelineState
    {
        let values = MTLFunctionConstantValues()
        var near = near, wide = wide, hides = hides
        values.setConstantValue(&near, type: .bool, index: 5)
        values.setConstantValue(&wide, type: .bool, index: 6)
        values.setConstantValue(&hides, type: .bool, index: 9)
        let v = try library.makeFunction(name: "glyph_cloud_vertex", constantValues: values)
        let f = try library.makeFunction(name: "glyph_cloud_fragment", constantValues: values)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "glyph_cloud_fragment"
        descriptor.vertexFunction = v
        descriptor.fragmentFunction = f
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// The cloud at stack entry `entry` drawn into the marks' pass, lit by the frame's glow when `lit`: its points at
    /// vertex buffer index 0, `view` at vertex and fragment index 2 and `salt` at vertex index 3, one four-vertex strip
    /// a point from its first. The caller has bound the frame (`GlyphFreeFrame`) at index 1, the inks at vertex texture
    /// 0 and, in a lit frame, the glow's textures at 1 and 2; this sets its own pipeline. Nothing for an entry that
    /// holds no points. `litPipeline` is the lit draw a density made when the clouds' own was made without the glow.
    /// `share` is the share of its points drawn, its first so many, and `light` what their light is multiplied by, each
    /// 1 until a number follows it (R24) and held to 0…1 and 0…4.
    func encode(
        entry: Int, view: GlyphCloudView, lit: Bool, litPipeline: MTLRenderPipelineState? = nil, salt: UInt32,
        share: Double = 1, light: Double = 1, into encoder: MTLRenderCommandEncoder
    ) {
        guard let first = first[entry], let held = count[entry] else { return }
        let count = GlyphToneGather.share(held, share)
        guard count > 0 else { return }
        encoder.setRenderPipelineState(lit ? self.lit ?? litPipeline ?? plain : plain)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        var view = view, salt = salt
        view.look.z = Float(light.isFinite ? min(max(light, 0), 4) : 0)
        encoder.setVertexBytes(&view, length: MemoryLayout<GlyphCloudView>.stride, index: 2)
        encoder.setFragmentBytes(&view, length: MemoryLayout<GlyphCloudView>.stride, index: 2)
        encoder.setVertexBytes(&salt, length: MemoryLayout<UInt32>.stride, index: 3)
        encoder.drawPrimitives(
            type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count, baseInstance: first)
    }

    /// How many points of `cloud`, at stack entry `entry`, shine: its first `emitters`, held to `GlyphCaps.cloudPoints`
    /// as `view` holds them, and to the points it holds, which a cloud in characters may have more of than that.
    func shining(_ cloud: GlyphCloud, entry: Int) -> Int {
        min(max(cloud.emitters, 0), GlyphCaps.cloudPoints, count[entry] ?? 0)
    }

    /// The uniforms for drawing `cloud`, whose points begin at `first` in the buffer, on `canvas`. Every number is
    /// bounded again in `Double` before it becomes a `Float`, as the reader bounds it: one that is not finite becomes
    /// its range's lower bound; an eye nearer its `look` than `GlyphCaps.cloudLookDistance` is moved back along −z to
    /// that distance; a view steeper than `GlyphCaps.cloudSteep` is levelled to it, the eye moved about `look` at the
    /// same distance (a view straight up or down toward +z); a `light` of no length is no light; `first` is held to the
    /// points both kinds of cloud may hold together, so a cloud that begins late still numbers its points from its
    /// own first; `emitters` is held to `GlyphCaps.cloudPoints`, and the shader to the points the cloud holds.
    ///
    /// The pose is the camera at the phase of `tick` in its motion's period (`phase`): a sway turns the eye about the
    /// vertical axis through `look` by `degrees × sin 2πp`, a drift moves the eye and `look` by `along × (1 − cos 2πp)
    /// / 2`, and a turn hands the shader the cosine and sine of `2πp` to turn each point and its normal about the
    /// pivot. A still frame, or a camera without a motion, has the camera as written. `degrees` is held to
    /// `0...GlyphCaps.swayDegrees` and `along` to `GlyphCaps.driftShare` of the distance to `look`, as the reader
    /// holds them.
    ///
    /// `pose` is what the cloud's numbers make of it (R2): the shader tilts each point and its normal about the x axis
    /// through the cloud's `heldPivot` by `pose.tilt`, then turns it about the vertical axis through it by `pose.turn`
    /// added to the camera's turn at the tick, or by the camera's turn alone when `pose.turn` is nil. Its cosines and
    /// sines are taken with `__cospi` and `__sinpi` of degrees / 180, as the motion's are of its phase, so a quarter
    /// turn by a number is a motion's quarter turn to the bit; a pose that is not finite stands at no turn or tilt.
    /// `pose.elevation` raises the written light to that elevation on its own bearing (R6), with the same cosine and
    /// sine, so that 90 is straight up to the bit; the light is not tilted or turned with the cloud.
    static func view(
        of cloud: GlyphCloud, canvas: GlyphCanvas, first: Int, tick: Int, still: Bool,
        pose: GlyphCloudPose = GlyphCloudPose()
    ) -> GlyphCloudView {
        func bounded(_ value: Double, _ range: ClosedRange<Double>) -> Double {
            value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
        }
        /// The first `n` of `values`, each bounded; a missing one is its range's lower bound.
        func vector(_ values: [Double], _ n: Int, _ range: ClosedRange<Double>) -> [Double] {
            (0..<n).map { bounded($0 < values.count ? values[$0] : .nan, range) }
        }
        func float3(_ v: SIMD3<Double>, _ w: Double = 0) -> SIMD4<Float> {
            SIMD4(Float(v.x), Float(v.y), Float(v.z), Float(w))
        }
        let camera = cloud.camera
        let reach = -GlyphCaps.cloudReach...GlyphCaps.cloudReach
        let e = vector(camera.eye, 3, reach), l = vector(camera.look, 3, reach)
        var eye = SIMD3(e[0], e[1], e[2])
        var look = SIMD3(l[0], l[1], l[2])

        // Not nearer its look than the least distance: moved back along −z.
        var toLook = look - eye
        var distance = (toLook * toLook).sum().squareRoot()
        if !(distance >= GlyphCaps.cloudLookDistance) {
            distance = GlyphCaps.cloudLookDistance
            eye = look - SIMD3(0, 0, distance)
            toLook = look - eye
        }
        var forward = toLook / distance
        // No steeper than the bound: levelled about look, toward its own heading or +z when it has none.
        if abs(forward.y) > GlyphCaps.cloudSteep {
            let flat = (forward.x * forward.x + forward.z * forward.z).squareRoot()
            let heading = flat > 1e-9 ? SIMD2(forward.x, forward.z) / flat : SIMD2(0, 1)
            let level = (1 - GlyphCaps.cloudSteep * GlyphCaps.cloudSteep).squareRoot()
            let y = forward.y < 0 ? -GlyphCaps.cloudSteep : GlyphCaps.cloudSteep
            forward = SIMD3(heading.x * level, y, heading.y * level)
            eye = look - forward * distance
        }
        // The motion, on the camera already held to its bounds; a sway and a drift keep its distance and steepness.
        let p = still ? 0 : phase(of: camera.motion, tick: tick)
        var turn = (cos: 1.0, sin: 0.0)
        // The turn a number gives, in half turns, added to the motion's below.
        let posed = pose.turn.map { $0.isFinite ? $0 / 180 : 0 }
        if let posed { turn = (__cospi(posed), __sinpi(posed)) }
        switch camera.motion {
        case nil: break
        case .turn:
            turn = (__cospi(2 * p + (posed ?? 0)), __sinpi(2 * p + (posed ?? 0)))
        case .sway(_, let degrees):
            let angle = bounded(degrees, 0...GlyphCaps.swayDegrees) * __sinpi(2 * p) * .pi / 180
            let d = eye - look, c = cos(angle), s = sin(angle)
            eye = look + SIMD3(c * d.x - s * d.z, d.y, s * d.x + c * d.z)
            let toward = look - eye
            forward = toward / (toward * toward).sum().squareRoot()
        case .drift(_, let along):
            let a = vector(along, 3, reach)
            var offset = SIMD3(a[0], a[1], a[2])
            let length = (offset * offset).sum().squareRoot(), most = GlyphCaps.driftShare * distance
            if length > most { offset *= most / length }
            let share = (1 - __cospi(2 * p)) / 2
            eye += offset * share
            look += offset * share
        }

        // Left-handed: x right, y up, z away; a camera looking along +z has right +x and up +y.
        let worldUp = SIMD3<Double>(0, 1, 0)
        let across = cross(worldUp, forward)
        let right = across / (across * across).sum().squareRoot()
        let up = cross(forward, right)

        // The canvas in the theme's points: its cells, held to its form's cap, times the cell's sides, each bounded
        // first.
        let side = GlyphCaps.cellSide, most = GlyphCaps.canvas(for: canvas.form)
        let cellWidth = min(max(canvas.cell.width, side.lowerBound), side.upperBound)
        let cellHeight = min(max(canvas.cell.height, side.lowerBound), side.upperBound)
        let width = Double(min(max(canvas.columns, 0), most.columns) * cellWidth)
        let height = Double(min(max(canvas.rows, 0), most.rows) * cellHeight)
        let fov = bounded(camera.fov, GlyphCaps.cloudFov) * .pi / 180
        let focal = height / 2 / tan(fov / 2)
        let centre = [
            bounded(camera.centre.first ?? .nan, 0...width),
            bounded(camera.centre.count > 1 ? camera.centre[1] : .nan, 0...height),
        ]
        let sizeAt = bounded(cloud.sizeAt, GlyphCaps.cloudSizeAt)
        let unit = bounded(cloud.unit, GlyphCaps.cloudUnit)
        // A cloud begins within the buffer, which holds at most the densest decoded bytes' worth of points on its canvas
        // (R16).
        let buffered = GlyphCaps.decodedBytes(at: GlyphCaps.densest, area: GlyphCaps.area(of: canvas))
        let start = Double(min(max(first, 0), buffered / GlyphCloudPoint.bytes))
        let fog = vector(cloud.fog, 1, GlyphCaps.cloudFogStart) + [
            bounded(cloud.fog.count > 1 ? cloud.fog[1] : .nan, GlyphCaps.cloudFogLength)
        ]

        var light = SIMD4<Float>.zero
        if let given = cloud.light {
            let lightReach = -GlyphCaps.cloudLightReach...GlyphCaps.cloudLightReach
            let v = vector(given, 3, lightReach)
            let direction = SIMD3(v[0], v[1], v[2])
            let length = (direction * direction).sum().squareRoot()
            if length >= GlyphCaps.cloudLightLength {
                light = float3(direction / length, 1)
                // A light raised by a number keeps its written bearing and stands at the number's elevation (R6): the
                // horizontal part's unit times the cosine, the sine straight up. A light whose horizontal part is
                // under a thousandth of its length, which the reader refuses, stays as written.
                let flat = (direction.x * direction.x + direction.z * direction.z).squareRoot()
                if let elevation = pose.elevation, flat >= length / 1000 {
                    let e = elevation.isFinite ? min(max(elevation, -90), 90) / 180 : 0
                    let c = __cospi(e)
                    light = float3(SIMD3(direction.x / flat * c, __sinpi(e), direction.z / flat * c), 1)
                }
            }
        }
        let pivot = cloud.heldPivot
        let tilted = pose.tilt.isFinite ? pose.tilt / 180 : 0

        var view = GlyphCloudView()
        view.right = float3(right)
        view.up = float3(up)
        view.forward = float3(forward)
        view.eye = float3(eye)
        view.lens = SIMD4(Float(focal), Float(centre[0]), Float(centre[1]), Float(sizeAt))
        view.canvas = SIMD4(Float(width), Float(height), Float(unit), Float(start))
        view.fog = SIMD4(
            Float(fog[0]), Float(fog[1]), Float(bounded(cloud.ambient, 0...1)), Float(bounded(cloud.back, 0...1)))
        view.light = light
        view.turn = SIMD4(Float(turn.cos), Float(turn.sin), Float(pivot.x), Float(pivot.z))
        view.tilt = SIMD4(Float(__cospi(tilted)), Float(__sinpi(tilted)), Float(pivot.y), 0)
        let emitters = Double(min(max(cloud.emitters, 0), GlyphCaps.cloudPoints))
        view.look = SIMD4(Float(bounded(cloud.lit, 0...1)), Float(emitters), 0, cloud.tone ? 1 : 0)
        return view
    }

    /// Where `tick` stands in the motion's period, 0 to under 1: the period held to the calm's bounds first, so it is
    /// never 0, and a reversed turn read backwards, so that it is the turn played back tick for tick. 0 without a
    /// motion.
    static func phase(of motion: GlyphCloudMotion?, tick: Int) -> Double {
        guard let motion else { return 0 }
        let range: ClosedRange<Int>
        var reverse = false
        switch motion {
        case .turn(_, _, let backward):
            range = GlyphCaps.turnTicks
            reverse = backward
        case .sway, .drift: range = GlyphCaps.swingTicks
        }
        let ticks = min(max(motion.ticks, range.lowerBound), range.upperBound)
        let at = ((tick % ticks) + ticks) % ticks
        return Double(reverse ? (ticks - at) % ticks : at) / Double(ticks)
    }

    private static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }
}
