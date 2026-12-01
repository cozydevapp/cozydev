import Foundation
import simd
import CozyCore

// The lights layer (Lights.metal): a soft gaussian light at each of its places, added to what lies under it. What
// a light gives the shader is stepped to whole bytes, so the layer's revision moves only when a light's colour
// would change by a level somewhere, and a breath redraws the layer only that often.

/// Matches `LightSlot` in Lights.metal.
struct LightSlot: Hashable {
    /// x, y in scene pixels, sigma (radius / 2), 0.
    var at: SIMD4<Float>
    /// The colour × the level × the presence, each channel stepped to 1/255; w 0.
    var color: SIMD4<Float>
    /// at ± 1.7 × radius, clipped to the layer, on whole pixels: the strongest allowed light is under half a level
    /// there.
    var box: SIMD4<Float>
}

/// One window's fades of its lights: for each lights layer, the scene second it was last asked at and one
/// `LightFade` a light. A class, so the view's state hands out the one it keeps.
final class LightFades {
    var layers: [Int: (time: TimeInterval, fades: [LightFade])] = [:]
}

extension DocScene {
    /// How far out a light's quad reaches, in radii: 0.6 × 255 × exp(−2 × 1.7²) is under half a level.
    static let lightReach = 1.7

    /// The lights a layer draws this frame, each at its fade's share of itself: a light at a place once, a light on a
    /// thing once for each box the thing is drawn at (`thingSlots`). Past `Caps.lights` slots the things aloft lose
    /// theirs, the oldest first.
    func lightsDraw(_ params: LightsParams, layer: Int, frame: SceneFrame, world: WorldSnapshot, at place: Layout)
        -> EngineDraw
    {
        let presences = lightPresences(params, layer: layer, frame: frame, world: world)
        let fade = Self.fadeSeconds(params.fade)
        var slots: [LightSlot] = []
        // Where each thing aloft's slot is, and when it was let go.
        var aloft: [(since: Double, index: Int)] = []
        // Each thing's boxes, asked once a frame however many lights stand on it.
        var boxes: [String: [ItemBox]] = [:]
        for index in params.lights.indices {
            let spot = params.lights[index]
            if let on = spot.on {
                let found = boxes[on] ?? itemBoxes(on, frame: frame)
                boxes[on] = found
                for (slot, since) in thingSlots(spot, on: on, boxes: found, fade: fade, frame: frame, world: world, at: place) {
                    if let since { aloft.append((since, slots.count)) }
                    slots.append(slot)
                }
            } else if let slot = lightSlot(spot, presence: presences[index], still: frame.still, at: place) {
                slots.append(slot)
            }
        }
        let cap = SceneDocReader.Caps.lights
        if slots.count > cap {
            let oldest = aloft.enumerated().sorted { ($0.element.since, $0.offset) < ($1.element.since, $1.offset) }
            let dropped = Set(oldest.prefix(slots.count - cap).map(\.element.index))
            slots = slots.indices.filter { !dropped.contains($0) }.map { slots[$0] }
            // Each thing not aloft has one box, so a layer of at most `Caps.lights` lights is within it by now.
            slots = Array(slots.prefix(cap))
        }
        return slots.isEmpty ? .nothing : .lights(slots)
    }

    /// A light on a thing: a slot for each of `boxes`, where the thing is drawn (`itemBoxes`), its middle the box's top left
    /// plus its `x` and `y`, or the box's middle, each with when its thing was let go when the thing is aloft. On a
    /// thing aloft it is whole from the thing's first frame and, with an `end`, falls linearly over the course to
    /// that share of its radius and level, the radius on half pixels; on any other it comes up over the layer's fade
    /// from the thing's showing, whole at once while `lightsSettled` and in a still frame. On a thing in the alarm's
    /// light its colour is the beam layer's for the thing's light, and a thing not lit yet has none.
    func thingSlots(
        _ spot: LightSpot, on id: String, boxes: [ItemBox], fade: Double, frame: SceneFrame, world: WorldSnapshot,
        at place: Layout
    ) -> [(slot: LightSlot, since: Double?)] {
        guard !boxes.isEmpty, let item = items.lazy.flatMap({ $0 }).first(where: { $0.id == id }) else { return [] }
        let output = engineDirectorOutput(for: frame)
        let own = spot.color.map(SkyStops.rgb)
        let length = doc.courseLength(of: item)
        let level = Self.clamp01(frame.still ? spot.stillLevel : spot.level(at: place.clock))
        let radius = spot.radius.isFinite ? max(spot.radius, 1) : LightSpot.radii.lowerBound
        // The beam's colour for each light the boxes show, asked once a light rather than once a box.
        var colours: [AlarmLight: SIMD3<Double>?] = [:]
        return boxes.compactMap { box in
            let rgb: SIMD3<Double>
            if item.alarmLight != nil {
                guard let light = box.aloft?.light ?? output.itemLights[id] else { return nil }
                if colours[light] == nil { colours[light] = alarmColour(light, output: output, frame: frame, date: world.date) }
                guard let lit = colours[light]! else { return nil }
                rgb = lit
            } else {
                guard let own else { return nil }
                rgb = own
            }
            let middle = SIMD2(
                Double(box.x) + (spot.x.map(Double.init) ?? Double(box.width) / 2),
                Double(box.y) + (spot.y.map(Double.init) ?? Double(box.height) / 2))
            var share = 1.0, reach = radius
            if box.aloft != nil {
                if let end = spot.end, let length {
                    let fall = 1 - (1 - Self.clamp01(end)) * Self.clamp01(box.age / length)
                    share = fall
                    reach = max((radius * fall * 2).rounded() / 2, 0.5)
                }
            } else if !lightsSettled, !frame.still {
                var coming = LightFade(holds: false)
                coming.step(holds: true, elapsed: box.age, fade: fade)
                share = coming.eased
            }
            guard let slot = lightSlot(middle: middle, rgb: rgb, level: level * share, radius: reach, at: place) else {
                return nil
            }
            return (slot, box.aloft?.since)
        }
    }

    /// The alarm's beam layer's colour for a light, as the lantern takes it: `asking`, `done`, or `urgent`, which
    /// comes in over asking and pulses while the output's light is urgent and stands whole after; nil for off.
    func alarmColour(_ light: AlarmLight, output: DirectorOutput, frame: SceneFrame, date: Date) -> SIMD3<Double>? {
        var beam = BeamParams()
        if let layer = doc.layers.first(where: { $0.name == doc.alarm.beamLayer && $0.kind == .beam }),
            case .beam(let given)? = layer.params
        {
            beam = given
        }
        let asking = SkyStops.rgb(beam.asking ?? BeamParams.defaultAsking)
        switch light {
        case .off:
            return nil
        case .asking:
            return asking
        case .done:
            return SkyStops.rgb(beam.done ?? BeamParams.defaultDone)
        case .urgent:
            let urgent = SkyStops.rgb(beam.urgent ?? BeamParams.defaultUrgent)
            // Whole and steady in a still frame, as the thing it stands on (`itemDraws`).
            guard output.light == .urgent, !frame.still else { return urgent }
            let glow = alarmGlow(output, frame: frame, date: date, depth: Self.thingPulseDepth)
            return Self.mix(asking, urgent, glow.urgent) * glow.pulse
        }
    }

    /// Each light's share of itself this frame, eased, after its fade is stepped from the view's last ask of the
    /// layer to this frame's second. The view's first ask settles every light, as does a still frame and every ask
    /// while `lightsSettled`; a second ask at the same second steps by 0. The seconds are the scene's own, not the
    /// day's, which can run fast.
    func lightPresences(_ params: LightsParams, layer: Int, frame: SceneFrame, world: WorldSnapshot) -> [Double] {
        let holds = params.lights.map { holds($0.when, world: world, frame: frame) }
        let book = lightFades(for: frame)
        if !lightsSettled, !frame.still, var kept = book.layers[layer], kept.fades.count == holds.count {
            let elapsed = frame.time - kept.time
            let fade = Self.fadeSeconds(params.fade)
            for i in kept.fades.indices { kept.fades[i].step(holds: holds[i], elapsed: elapsed, fade: fade) }
            kept.time = frame.time
            book.layers[layer] = kept
            return kept.fades.map(\.eased)
        }
        let settled = holds.map(LightFade.init(holds:))
        book.layers[layer] = (frame.time, settled)
        return settled.map(\.eased)
    }

    /// A layer's fade in seconds: `LightsParams.defaultFade` when not given or not finite, held to `fades`.
    static func fadeSeconds(_ given: Double?) -> Double {
        guard let given, given.isFinite else { return LightsParams.defaultFade }
        return min(max(given, LightsParams.fades.lowerBound), LightsParams.fades.upperBound)
    }

    /// One light at a place, its slot at `presence`, or nil when it shows nothing: no such place, no colour of its
    /// own, a colour that steps to 0 in every channel, or a box that clips to nothing.
    func lightSlot(_ spot: LightSpot, presence: Double, still: Bool, at place: Layout) -> LightSlot? {
        guard presence > 0, let middle = point(spot.at, at: place), let hex = spot.color else { return nil }
        let level = Self.clamp01(still ? spot.stillLevel : spot.level(at: place.clock)) * Self.clamp01(presence)
        let radius = spot.radius.isFinite ? max(spot.radius, 1) : LightSpot.radii.lowerBound
        return lightSlot(middle: middle, rgb: SkyStops.rgb(hex), level: level, radius: radius, at: place)
    }

    /// A slot at a point in scene pixels, its colour times the level stepped to whole bytes; nil when the colour steps
    /// to 0 in every channel or the box clips to nothing.
    func lightSlot(middle: SIMD2<Double>, rgb: SIMD3<Double>, level: Double, radius: Double, at place: Layout) -> LightSlot? {
        guard level > 0 else { return nil }
        let color = Self.step(rgb * Self.clamp01(level), 255, w: 0)
        guard color.x > 0 || color.y > 0 || color.z > 0 else { return nil }
        let reach = Self.lightReach * radius
        let box = Self.clipped(
            SIMD4(middle.x - reach, middle.y - reach, middle.x + reach, middle.y + reach), at: place)
        guard box.x < box.z, box.y < box.w else { return nil }
        return LightSlot(
            at: SIMD4(Float(middle.x), Float(middle.y), Float(radius / 2), 0), color: color, box: box)
    }
}
