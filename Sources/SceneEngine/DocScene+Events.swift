import Foundation
import Metal
import simd
import CozyCore

// The sky's events, the Swedish days and the ISS (Events.metal, from solar-clawd's hooks/glsl/events.ts). Which
// are up comes from the world (`WorldSnapshot.events`, `.skyDays`, `.rainbow`, `.comet`, `.iss`) and the window's
// milestone; where each thing an event draws stands at this moment, how it spins and flickers, is worked out here
// once a frame, in `Double`, from the event's age and the clock, so a long-running clock neither stutters nor
// jumps. Each such piece goes to its kind's shader as one instance with its own box, the stepped values being both
// what the shader receives and the layer's revision. Lengths are scene pixels, one to one with solar-clawd's
// points; its shares of the window's height are of the height whose 0.62 is the theme's horizon, as the dome's are.

/// The kinds the engine draws, in the order main.ts:293-391 lays them: behind the clouds, the shooting star, then
/// events.ts's BEHIND list, the rainbow last and the ISS over them; in front, events.ts's FRONT list.
enum EngineEvent: String, CaseIterable, Hashable {
    case shootingStar, satellite, christmasStar, comet, constellation, rainbow, iss
    case confetti, witch, feathers, flag, maypole, blossom, luciaTrain, sleigh, fireworks, balloon, birds, plane, kite
    case leaves

    var isBehind: Bool {
        switch self {
        case .shootingStar, .satellite, .christmasStar, .comet, .constellation, .rainbow, .iss: return true
        default: return false
        }
    }

    /// What the wind carries and the milestone's rain fall through the whole window, as solar-clawd's do; the
    /// rest are cut at the horizon.
    var clipsAtHorizon: Bool { ![.leaves, .blossom, .confetti, .feathers].contains(self) }

    /// It stands still on the ground, at the place the theme names for it (`EventsParams.ground`).
    var standsOnTheGround: Bool { EventsParams.groundEvents.contains(rawValue) }

    /// One of the at most `DocScene.eventsALayer` a layer draws; the ISS, the comet, the rainbow and the Swedish
    /// days come besides.
    var isCounted: Bool {
        switch self {
        case .shootingStar, .satellite, .constellation, .confetti, .balloon, .birds, .plane, .kite, .leaves, .blossom: return true
        default: return false
        }
    }

    /// Its shader: leaves and blossom share one.
    var fragment: String {
        self == .leaves || self == .blossom ? "scene_event_drift_fragment" : "scene_event_\(rawValue)_fragment"
    }
}

/// Matches `EventsDraw` in Events.metal.
struct EventsDraw: Hashable {
    var sky: SkyLook
    var aurora: AuroraLook
    var look: SIMD4<Float>
    var more: SIMD4<Float>
}

/// Matches `EventPiece` in Events.metal: one thing an event draws, with its box.
struct EventPiece: Hashable {
    var box: SIMD4<Float>
    var at: SIMD4<Float>
    var a: SIMD4<Float> = .zero
    var b: SIMD4<Float> = .zero
    var c: SIMD4<Float> = .zero
}

/// One event's pieces, drawn with its kind's shader.
struct EventGroup: Hashable {
    var kind: EngineEvent
    var pieces: [EventPiece]
}

/// What `DocScene.prepare` makes for the events, once: a pipeline for each kind's shader. Pieces overlap, so they
/// blend, premultiplied source over.
struct EventsGPU {
    let device: MTLDevice
    let pipelines: [String: MTLRenderPipelineState]

    init(renderer: SceneRenderer) throws {
        device = renderer.device
        var made: [String: MTLRenderPipelineState] = [:]
        for fragment in Set(EngineEvent.allCases.map(\.fragment)) {
            made[fragment] = try renderer.pipeline(vertex: "scene_event_vertex", fragment: fragment, blended: true)
        }
        pipelines = made
    }
}

extension DocScene {
    /// How many of the counted events one layer draws at once (`EngineEvent.isCounted`).
    static let eventsALayer = 4
    /// How long a milestone's confetti rains.
    static let confettiSeconds: TimeInterval = 20
    /// Where the comet's grains repeat (GRAINS in Events.metal), so their stream wraps there with no seam.
    static let cometGrains = 4096.0

    /// An event up now, of a kind the engine draws: its seed, and how far through it is.
    struct EventNow {
        var kind: EngineEvent
        var seed: Int
        var age: Double
        var length: Double
        /// A Swedish day's strength: the fireworks' share of the sky.
        var strength: Double = 1

        /// 0...1 through its length; a lasting day has none.
        var t: Double { length > 0 && age.isFinite ? min(max(age / length, 0), 1) : 0 }
    }

    /// Everything up now that the engine draws, one of each kind, in the order main.ts draws them. `date` is the
    /// real clock the window's signals are on, which the milestone's confetti is measured against.
    func eventsNow(_ world: WorldSnapshot, signals: SceneSignals, date: Date) -> [EventNow] {
        var found: [EngineEvent: EventNow] = [:]
        func add(_ event: EventNow) { if found[event.kind] == nil { found[event.kind] = event } }
        for event in world.events {
            guard let kind = EngineEvent(rawValue: event.kind), kind != .iss, kind != .rainbow else { continue }
            if kind == .comet && world.comet == nil { continue }
            add(EventNow(kind: kind, seed: event.seed, age: event.age, length: event.length))
        }
        for day in world.skyDays {
            guard let kind = EngineEvent(rawValue: day.day.rawValue) else { continue }
            add(EventNow(kind: kind, seed: day.seed, age: day.age ?? 0, length: day.length ?? 0, strength: day.strength))
        }
        if let at = signals.milestoneAt {
            let age = date.timeIntervalSince(at)
            if age >= 0 && age < Self.confettiSeconds {
                let seed = Int(SlotHash.hash(Int64(at.timeIntervalSince1970.rounded(.down))) % 1000)
                add(EventNow(kind: .confetti, seed: seed, age: age, length: Self.confettiSeconds))
            }
        }
        if world.rainbow { add(EventNow(kind: .rainbow, seed: 0, age: 0, length: 0)) }
        if world.iss != nil { add(EventNow(kind: .iss, seed: 0, age: 0, length: 0)) }
        return EngineEvent.allCases.compactMap { found[$0] }
    }

    /// The layer's size, the clock and the sky, in scene pixels, seconds and colours.
    struct EventsPlace {
        var width: Double
        var height: Double
        /// The height whose 0.62 is the theme's horizon, which sky.ts's shares of the window's height are of.
        var tall: Double
        /// The theme's horizon as a share of the height from the top, and its row.
        var horizon: Double
        var horizonRow: Double
        var unit: Double
        /// 0 in a still frame.
        var clock: Double
        /// solar-clawd's leaves' travel: the clock's seconds, each times 2 + 0.6 wind as it blew then.
        var leafTravel: Double
        var k: Double
        /// Where the ground's events stand, the theme's place in scene pixels; nil is 0.72 of the width on the horizon.
        var ground: SIMD2<Double>?

        /// The foot of a ground event: the theme's place, or 0.72 of the width on the horizon (Task 16).
        var groundFoot: SIMD2<Double> { ground ?? SIMD2(0.72 * width, horizonRow) }

        var pitch: Double { DocScene.pitch(unit: unit) }

        /// A dome point (window heights from the top centre) as scene pixels.
        func pixel(_ d: (x: Double, y: Double)) -> SIMD2<Double> { SIMD2(width / 2 + d.x * height, d.y * height) }

        func dome(_ at: SkyPosition) -> (x: Double, y: Double) {
            Dome.point(at, horizon: horizon, zenithY: horizon * 40 / 130)
        }
    }

    /// What one of the two events layers draws for this frame.
    func eventsDraw(layer: Int, frame: SceneFrame, moment: Moment) -> EngineDraw {
        let behind = doc.layers[layer].kind == .eventsBehind
        let world = moment.world
        var counted = 0
        // The ground's events the theme leaves out of this layer.
        var without: [String] = []
        if case .events(let params)? = doc.layers[layer].params { without = params.without ?? [] }
        // The window's signals are on the real clock, so a milestone is measured against the frame's date, not a
        // pinned one.
        let events = eventsNow(world, signals: frame.signals, date: frame.date).filter { event in
            guard event.kind.isBehind == behind, !without.contains(event.kind.rawValue) else { return false }
            guard event.kind.isCounted else { return true }
            counted += 1
            return counted <= Self.eventsALayer
        }
        guard !events.isEmpty else { return .nothing }
        let scale = frame.coarse ? 2.0 : 1.0
        let width = Double(max(frame.width, 1)) * scale, height = Double(max(frame.height, 1)) * scale
        let horizon = 1 - min(max(doc.horizon.isFinite ? doc.horizon : Dome.defaultHorizon, 0), 1)
        let sky = skyLook(world)
        let clock = frame.still || !frame.time.isFinite ? 0 : frame.time
        let travel = frame.still || !moment.cloudTravel.isFinite ? 0 : moment.cloudTravel
        // cloudTravel adds up 1 + wind / 5 a second; the leaves' 2 + 0.6 wind is 3 of it less the clock.
        let horizonRow = Double(Self.horizonRow(height: frame.height, horizon: doc.horizon)) * scale
        var ground: SIMD2<Double>?
        if case .events(let params)? = doc.layers[layer].params, let name = params.ground, let anchor = doc.places[name] {
            let spot = Self.spot(anchor, width: Int(width), horizonRow: Int(horizonRow))
            ground = SIMD2(Double(spot.x), Double(spot.y))
        }
        let place = EventsPlace(
            width: width, height: height, tall: horizon * height / 0.62, horizon: horizon, horizonRow: horizonRow,
            unit: skyUnit(height: height), clock: clock, leafTravel: 3 * travel - clock,
            k: Double(sky.top.w), ground: ground)
        var groups: [EventGroup] = []
        for event in events {
            // A ground event at the theme's place stands on that place's row, which may lie below the horizon.
            let clip = event.kind.clipsAtHorizon && !(ground != nil && event.kind.standsOnTheGround)
            let pieces = eventPieces(event, world: world, at: place).compactMap { piece -> EventPiece? in
                var piece = piece
                piece.box = Self.eventBox(piece.box, clip: clip, at: place)
                return piece.box.z > piece.box.x && piece.box.w > piece.box.y ? piece : nil
            }
            if !pieces.isEmpty { groups.append(EventGroup(kind: event.kind, pieces: pieces)) }
        }
        guard !groups.isEmpty else { return .nothing }
        let isFlagDay = world.skyDays.contains { $0.day == .flag } || world.events.contains { $0.kind == "flag" }
        let draw = EventsDraw(
            sky: sky, aurora: auroraBeneath(layer, world: world, clock: clock, height: height, horizon: horizon),
            look: SIMD4(Float(place.unit), Float(place.pitch), Float(place.tall), isFlagDay ? 1 : 0),
            more: SIMD4(Float(width), Float(height), 0, 0))
        return .events(draw, groups: groups)
    }

    /// A piece's box held inside the layer, and above the horizon unless it falls through the window, on whole
    /// scene pixels.
    static func eventBox(_ box: SIMD4<Float>, clip: Bool, at place: EventsPlace) -> SIMD4<Float> {
        let bottom = clip ? place.horizonRow : place.height
        func held(_ v: Float, _ most: Double) -> Float { min(max(v.isFinite ? v : 0, 0), Float(most)) }
        return SIMD4(
            held(box.x, place.width).rounded(.down), held(box.y, bottom).rounded(.down),
            held(box.z, place.width).rounded(.up), held(box.w, bottom).rounded(.up))
    }

    // MARK: solar-clawd's numbers (common.ts:224), wrapping as GLSL's int does

    static func seeded(_ seed: Int, _ salt: Int) -> Double {
        rand(Int32(truncatingIfNeeded: seed) &* 7919 &+ Int32(truncatingIfNeeded: salt) &* 104_729 &+ 3)
    }

    /// GLSL's mod, which keeps the divisor's sign.
    static func glslMod(_ x: Double, _ y: Double) -> Double { x - y * (x / y).rounded(.down) }

    static func fract(_ x: Double) -> Double { x - x.rounded(.down) }

    static func widthShown(_ turn: Double, _ least: Double) -> Double {
        (turn < 0 ? -1 : 1) * (least + (1 - least) * abs(turn))
    }

    /// A box round `p`, `r` each way.
    static func around(_ p: SIMD2<Double>, _ r: SIMD2<Double>) -> SIMD4<Float> {
        SIMD4(Float(p.x - r.x), Float(p.y - r.y), Float(p.x + r.x), Float(p.y + r.y))
    }

    /// The box round every point, grown by `grow`.
    static func around(_ points: [SIMD2<Double>], grow: Double) -> SIMD4<Float> {
        var lo = points[0], hi = points[0]
        for p in points.dropFirst() {
            lo = simd_min(lo, p)
            hi = simd_max(hi, p)
        }
        return SIMD4(Float(lo.x - grow), Float(lo.y - grow), Float(hi.x + grow), Float(hi.y + grow))
    }

    /// A point stepped to 1/16 of a scene pixel, and a turn's cos and sin to 1/4096.
    static func stepped(_ p: SIMD2<Double>) -> SIMD2<Float> { SIMD2(step(p.x, 16), step(p.y, 16)) }
    static func turnOf(_ angle: Double) -> SIMD2<Float> { SIMD2(step(cos(angle), 4096), step(sin(angle), 4096)) }

    static func point(_ p: SIMD2<Double>, _ zw: SIMD2<Float>) -> SIMD4<Float> {
        let at = stepped(p)
        return SIMD4(at.x, at.y, zw.x, zw.y)
    }

    // MARK: Each kind's pieces

    func eventPieces(_ event: EventNow, world: WorldSnapshot, at place: EventsPlace) -> [EventPiece] {
        let (w, tall, u, clock) = (place.width, place.tall, place.unit, place.clock)
        let seed = event.seed, t = event.t
        func seeded(_ salt: Int) -> Double { Self.seeded(seed, salt) }
        func mix(_ a: Double, _ b: Double, _ f: Double) -> Double { a + (b - a) * f }
        func phase(_ speed: Double) -> Double { EngineUniforms.wrap(speed * clock, 2 * .pi) }

        switch event.kind {
        case .shootingStar:
            // events.ts:14-41, its start and way from the event's seed.
            let n = Int32(truncatingIfNeeded: seed)
            let from = SIMD2(ShootingStar.startX(seed: seed, width: w), tall * (0.05 + 0.35 * Self.rand(n &* 3 &+ 3)))
            let dir = simd_normalize(SIMD2(Self.rand(n) < 0.5 ? -1.0 : 1.0, 0.45))
            let age = min(max(event.age.isFinite ? event.age : 0, 0), 0.9)
            let head = from + dir * age * 24 * u
            let tail = 9 * u * min(1, age / 0.15)
            return [
                EventPiece(
                    box: Self.around([head, head - dir * tail], grow: 3),
                    at: Self.point(head, SIMD2<Float>(dir)), a: SIMD4(Float(tail), Self.step(1 - age / 0.9, 1024), 0, 0))
            ]

        case .satellite:
            let a = SIMD2(-0.05 * w, tall * (0.08 + 0.3 * seeded(1)))
            let b = SIMD2(1.05 * w, tall * (0.05 + 0.3 * seeded(2)))
            let at = a + (b - a) * t
            return [EventPiece(box: Self.around(at, SIMD2(repeating: 0.14 * u + 2)), at: Self.point(at, .zero))]

        case .iss:
            // Ruling R7: beyond the window's top it is not shown (iss.ts:132-134), as on the theme's dome.
            guard let pass = world.iss else { return [] }
            let d = place.dome(pass.position)
            guard d.y >= 0, d.y <= place.horizon else { return [] }
            let at = place.pixel(d), back = place.pixel(place.dome(pass.trail))
            // Its glow is gone where 0.4 exp(−d / 0.25u) no longer shows.
            let glow = 0.25 * u * log(0.4 / Self.leastLight)
            let a = Self.stepped(at), b = Self.stepped(back)
            return [EventPiece(box: Self.around([at, back], grow: glow + 2), at: SIMD4(a.x, a.y, b.x, b.y))]

        case .christmasStar:
            // On a pixel's middle, so its rays run down a column and a row of whole pixels.
            let at = SIMD2((0.3 * w).rounded(.down) + 0.5, (0.14 * tall).rounded(.down) + 0.5)
            return [
                EventPiece(
                    box: Self.around(at, SIMD2(repeating: 6 * u + 1)), at: Self.point(at, .zero),
                    a: SIMD4(Self.step(0.9 + 0.1 * sin(phase(1.3)), 1024), 0, 0, 0))
            ]

        case .comet:
            return cometPieces(event, world: world, at: place)

        case .constellation:
            let s = 1.7 * u
            let o = SIMD2(w * (0.08 + 0.22 * seeded(1)), tall * (0.34 + 0.12 * seeded(2)))
            let twinkles = (0..<12).map { (i: Int) -> Float in
                let n = Double(i)
                return Self.step(0.75 + 0.25 * sin(EngineUniforms.wrap(clock * (1.3 + n * 0.37), 2 * .pi) + n), 1024)
            }
            let m = 0.3 * u + 1
            return [
                EventPiece(
                    box: SIMD4(Float(o.x - 0.2 * s - m), Float(o.y - m), Float(o.x + 7.2 * s + m), Float(o.y + 4.4 * s + m)),
                    at: Self.point(o, SIMD2(Float(s), 0)),
                    a: SIMD4(twinkles[0], twinkles[1], twinkles[2], twinkles[3]),
                    b: SIMD4(twinkles[4], twinkles[5], twinkles[6], twinkles[7]),
                    c: SIMD4(twinkles[8], twinkles[9], twinkles[10], twinkles[11]))
            ]

        case .rainbow:
            let c = SIMD2(0.12 * w, 1.2 * tall)
            let radius = 0.78 * tall, band = 0.035 * tall
            let outer = radius + band * 2.1 + 1
            return [
                EventPiece(
                    box: Self.around(c, SIMD2(repeating: outer)), at: Self.point(c, SIMD2(Float(radius), Float(band))),
                    a: SIMD4(Float(tall), Float(max(3, tall / 60 * 0.24)), 0, 0))
            ]

        case .confetti:
            // events.ts:531-549: each piece falls down its own column round and round, over the whole window.
            let fall = place.height + 4 * u
            return (0..<48).map { i in
                let a = seeded(i * 3), b = seeded(i * 3 + 1)
                let x = a * w + sin(clock * (1 + b) + a * 7) * 1.2 * u
                let y = Self.glslMod(b * fall + clock * (2.5 + 3 * a) * u, fall) - 2 * u
                let at = SIMD2(x, y)
                return EventPiece(
                    box: Self.around(at, SIMD2(repeating: u + 1)), at: Self.point(at, Self.turnOf(clock * (2 + 3 * b) + a * 6)),
                    a: SIMD4(Float(i % 5), 0, 0, 0))
            }

        case .witch:
            let c = SIMD2(mix(1.1, -0.1, t) * w, tall * (0.16 + 0.12 * seeded(1)) + sin(t * 18) * 0.4 * u)
            return [
                EventPiece(
                    box: Self.around(c, SIMD2(repeating: 3 * 2.2 * u + 1)), at: Self.point(c, .zero),
                    a: SIMD4(Self.step(0.08 * sin(phase(3)), 4096), 0, 0, 0))
            ]

        case .feathers:
            // events.ts:607-636, fourteen feathers drifting down the whole window.
            return (0..<14).map { i in
                let a = seeded(i * 4 + 50), b = seeded(i * 4 + 51)
                let x = a * w + sin(clock * (0.6 + a) + b * 7) * 1.5 * u
                let y = Self.glslMod(b * place.height + clock * 0.6 * u * (0.6 + a), place.height + 4 * u) - 2 * u
                let sway = 0.6 * sin(clock * (1.1 + a) + b * 5)
                let flip = Self.widthShown(cos(clock * (1.1 + 1.3 * a) + 7 * b), 0.3)
                let at = SIMD2(x, y)
                return EventPiece(
                    box: Self.around(at, SIMD2(repeating: 1.04 * u + 1)), at: Self.point(at, Self.turnOf(sway + 0.5 * .pi)),
                    a: SIMD4(Self.step(flip, 4096), Float(i % 5), 0, 0))
            }

        case .flag:
            let at = place.groundFoot
            let h = 5 * u
            return [
                EventPiece(
                    box: SIMD4(Float(at.x - 0.07 * u - 1), Float(at.y - h - 0.2 * u - 1), Float(at.x + 2.7 * u + 1), Float(at.y)),
                    at: Self.point(at, .zero), a: SIMD4(Self.step(phase(3), 4096), 0, 0, 0))
            ]

        case .maypole:
            let at = place.groundFoot
            return [
                EventPiece(
                    box: SIMD4(
                        Float(at.x - 1.8 * u - 1), Float(at.y - 5.5 * u - 1), Float(at.x + 1.8 * u + 1), Float(at.y + 1)),
                    at: Self.point(at, .zero), a: SIMD4(Self.step(phase(1.2), 4096), 0, 0, 0))
            ]

        case .luciaTrain:
            return (0..<9).map { i in
                let n = Double(i)
                let at = SIMD2((mix(-0.15, 1.15, t) - n * 0.022) * w, place.horizonRow)
                let flicker = 0.75 + 0.25 * sin(EngineUniforms.wrap(clock * (9 + n), 2 * .pi) + n * 2)
                return EventPiece(
                    box: SIMD4(Float(at.x - u), Float(at.y - 2.4 * u), Float(at.x + u), Float(at.y + 0.2 * u)),
                    at: Self.point(at, SIMD2(Self.step(flicker, 1024), i == 0 ? 1 : 0)))
            }

        case .sleigh:
            let c = SIMD2(mix(-0.12, 1.12, t) * w, tall * (0.2 + 0.1 * seeded(2)) - sin(t * 3.14159) * 2 * u)
            return [
                EventPiece(
                    box: Self.around(c, SIMD2(4.5, 2) * 1.7 * u + 1), at: Self.point(c, .zero),
                    a: SIMD4(Self.step(sin(phase(9)) * 0.15, 4096), 0, 0, 0))
            ]

        case .fireworks:
            return fireworkPieces(event, at: place)

        case .balloon:
            let r = 2.2 * u
            let c = SIMD2(
                mix(-0.1, 1.1, t) * w, tall * (0.22 + 0.2 * seeded(1)) - t * 3 * u + sin(phase(0.5)) * 0.3 * u)
            return [
                EventPiece(
                    box: SIMD4(Float(c.x - 2 * r - 1), Float(c.y - 1.6 * r - 1), Float(c.x + 2 * r + 1), Float(c.y + 2.4 * r + 1)),
                    at: Self.point(c, SIMD2(Float(Self.goreOrder(seed)), 0)))
            ]

        case .birds:
            return birdPieces(event, at: place)

        case .plane:
            return planePieces(event, world: world, at: place)

        case .kite:
            let anchor = SIMD2(w * (0.2 + 0.2 * seeded(1)), tall)
            let at = SIMD2(
                w * (0.35 + 0.2 * seeded(2)) + sin(phase(0.7)) * 1.5 * u,
                tall * (0.22 + 0.1 * seeded(3)) + sin(phase(1.1)) * 0.8 * u)
            let kite = [at - SIMD2(1.5 * u + 1, 1.5 * u + 1), at + SIMD2(1.5 * u + 1, 4.9 * u + 1)]
            let a = Self.stepped(anchor)
            return [
                EventPiece(
                    box: Self.around(kite + [anchor, at + SIMD2(0, 1.3 * u)], grow: 2),
                    at: Self.point(at, Self.turnOf(sin(phase(0.9)) * 0.25)),
                    a: SIMD4(a.x, a.y, Self.step(phase(2), 4096), 0))
            ]

        case .leaves, .blossom:
            return driftPieces(event, at: place)
        }
    }

    /// events.ts:440-500, where the comet hangs on the theme's dome (shader.ts:253-262): held a little below the
    /// window's top, its tails pointing away from the sun.
    func cometPieces(_ event: EventNow, world: WorldSnapshot, at place: EventsPlace) -> [EventPiece] {
        guard let comet = world.comet else { return [] }
        let u = place.unit
        var d = place.dome(comet)
        d.y = max(d.y, 0.05 * place.horizon / 0.62)
        let sun = place.dome(world.sun)
        let away = atan2(d.y - sun.y, d.x - sun.x)
        let ion = SIMD2(Double(Self.step(cos(away), 4096)), Double(Self.step(sin(away), 4096)))
        let dir = simd_normalize(ion - SIMD2(-ion.y, ion.x) * 0.18)
        let side = SIMD2(-dir.y, dir.x), ionSide = SIMD2(-ion.y, ion.x)
        let head = place.pixel(d)
        // What each part can touch: the dust tail's screens are gone past about 44u and its grains by 48.5u, within
        // four widths of its bent spine; the ion tail's past 80u; the coma's by 12u.
        let dust = 50 * u, lateral = 4 * (0.5 * u + dust * 0.11) + dust * dust * 0.0006 / u
        let ionReach = 80 * u, ionLateral = 0.2 * u + 0.026 * ionReach + ionReach * 0.012
        let end = head + dir * dust, ionEnd = head + ion * ionReach
        let points = [
            head - SIMD2(repeating: 12 * u), head + SIMD2(repeating: 12 * u),
            head - dir * 2 * u + side * lateral, head - dir * 2 * u - side * lateral,
            end + side * lateral, end - side * lateral,
            ionEnd + ionSide * ionLateral, ionEnd - ionSide * ionLateral,
        ]
        let clock = place.clock
        let at = Self.stepped(head)
        return [
            EventPiece(
                box: Self.around(points, grow: 1), at: SIMD4(at.x, at.y, Float(ion.x), Float(ion.y)),
                a: SIMD4(
                    Float(dir.x), Float(dir.y), Self.step(0.9 + 0.1 * sin(EngineUniforms.wrap(1.6 * clock, 2 * .pi)), 1024),
                    Self.step(EngineUniforms.wrap(0.7 * clock, 2 * .pi), 4096)),
                b: SIMD4(Self.step(EngineUniforms.wrap(0.9 * clock, Self.cometGrains), 1024), Float(event.seed), 0, 0))
        ]
    }

    /// events.ts:733-761: up to eight bursts, each two seconds in a slot of its own on the clock, as many as the
    /// strength calls for (shader.ts:476 rounds it to 0.05).
    func fireworkPieces(_ event: EventNow, at place: EventsPlace) -> [EventPiece] {
        let (w, tall, u, k) = (place.width, place.tall, place.unit, place.k)
        let strength = (Self.clamp01(event.strength) * 20).rounded() / 20
        let colors = [Self.inkPink, Self.inkYellow, Self.inkGreen, Self.inkBlue]
        var pieces: [EventPiece] = []
        for i in 0..<8 {
            let clock = place.clock / 2 + Double(i) * 0.37
            let slot = clock.rounded(.down)
            let whole = Int32(truncatingIfNeeded: Int64(min(max(slot, -1e15), 1e15)))
            let n = whole &* 31 &+ Int32(i) &* 977
            if Self.rand(n) > strength { continue }
            let age = clock - slot
            let c = SIMD2(
                (0.1 + 0.8 * Self.rand(n &+ 1)) * w, (0.08 + 0.35 * Self.rand(n &+ 2)) * tall + age * age * 1.5 * u)
            let reach = (3 + 3 * Self.rand(n &+ 3)) * u * age.squareRoot()
            let index = (Int(Int32(i) &+ whole) % 4 + 4) % 4
            let color = Self.lift(colors[index], k)
            pieces.append(
                EventPiece(
                    box: Self.around(c, SIMD2(repeating: reach + u + 1)),
                    at: Self.point(c, SIMD2(Self.step(reach, 16), Self.step((1 - age) * (1 - age), 1024))),
                    a: Self.step(color, 1024, w: 0)))
        }
        return pieces
    }

    /// events.ts:147-188: a skein of nine in a V behind its leader, each bird its own piece.
    func birdPieces(_ event: EventNow, at place: EventsPlace) -> [EventPiece] {
        let (w, tall, u, clock) = (place.width, place.tall, place.unit, place.clock)
        let seed = event.seed, t = event.t
        let isEast = Self.seeded(seed, 1) < 0.5
        let isCrane = Self.seeded(seed, 3) < 0.5
        let along = isEast ? t : 1 - t
        let lead = SIMD2((-0.15 + 1.3 * along) * w, tall * (0.12 + 0.25 * Self.seeded(seed, 2)))
        let back = isEast ? -1.0 : 1.0
        return (0..<9).map { i in
            let rank = Double((i + 1) / 2)
            let side = i % 2 == 0 ? 1.0 : -1.0
            var at = lead + SIMD2(back * rank * 1.6 * u, side * rank * 0.9 * u)
            at += (SIMD2(Self.seeded(seed, 10 + i * 2), Self.seeded(seed, 11 + i * 2)) - 0.5) * 0.3 * u
            at.y += sin(EngineUniforms.wrap(clock * 0.6, 2 * .pi) - 0.8 * rank) * 0.2 * u
            let s = 0.85 * u * (1 - 0.06 * rank)
            // Its wings beat on its own count, every sixth beat held out in a glide (events.ts:121-131).
            let phase = clock * 6 + 1.3 * Double(i) - 0.6 * rank
            let beat = phase / (2 * .pi)
            let into = Self.fract(beat)
            let glide = Self.glslMod(beat.rounded(.down), 6) > 4.5
                ? Self.smoothstep(0, 0.15, into) * Self.smoothstep(1, 0.85, into) : 0
            let wrapped = EngineUniforms.wrap(phase, 2 * .pi)
            let a1 = 0.55 * sin(wrapped) + (0.15 - 0.55 * sin(wrapped)) * glide
            let a2 = 0.5 * sin(wrapped - 0.6) + (0.1 - 0.5 * sin(wrapped - 0.6)) * glide
            let f1 = 0.2 + 1.6 * a1
            let f2 = f1 + 1.2 * a2 + 0.3
            return EventPiece(
                box: Self.around(at, SIMD2(1.5 * s + 1, 1.4 * s + 1)), at: Self.point(at, SIMD2(Float(s), Float(back))),
                a: SIMD4(Self.step(f1, 4096), Self.step(f2, 4096), isCrane ? 1 : 0, 0))
        }
    }

    /// events.ts:200-247: the airliner, and behind it its contrails as far as they show, within the window.
    func planePieces(_ event: EventNow, world: WorldSnapshot, at place: EventsPlace) -> [EventPiece] {
        let (w, tall, u, clock) = (place.width, place.tall, place.unit, place.clock)
        let seed = event.seed
        let isEast = Self.seeded(seed, 1) < 0.5
        let a = SIMD2(w * (isEast ? -0.05 : 1.05), tall * (0.1 + 0.25 * Self.seeded(seed, 2)))
        let b = SIMD2(w * (isEast ? 1.05 : -0.05), tall * (0.05 + 0.2 * Self.seeded(seed, 3)))
        let at = a + (b - a) * event.t
        let dir = SIMD2<Double>(SIMD2<Float>(simd_normalize(b - a)))
        let n = SIMD2(-dir.y, dir.x)
        let s = 1.1 * u
        let elevation = world.sun.elevation.isFinite ? min(max(world.sun.elevation, -90), 90) : 0
        let isNight = elevation < -4
        var points = [at - SIMD2(repeating: 2.9 * s + 1), at + SIMD2(repeating: 2.9 * s + 1)]
        if !isNight {
            // Its screen is gone 2 widths behind; its lateral reach there.
            let far = 2 * w
            let lateral = 0.6 * s + 0.08 * u + far * 0.01 + 0.8 + 1.6
            points += [at + n * lateral, at - n * lateral, at - dir * far + n * lateral, at - dir * far - n * lateral]
        }
        let strobe: Float = Self.fract(clock * 0.8) >= 0.85 ? 1 : 0
        return [
            EventPiece(
                box: Self.around(points, grow: 1), at: Self.point(at, SIMD2<Float>(dir)),
                a: SIMD4(isNight ? 1 : 0, strobe, Float(Int(Self.seeded(seed, 4) * 3) % 3), Self.step(elevation, 16)))
        ]
    }

    /// events.ts:290-438: eighteen leaves or pieces of blossom on the wind, each its own piece. They travel with
    /// the wind as it blew, added up tick by tick, so a gust never jumps them.
    func driftPieces(_ event: EventNow, at place: EventsPlace) -> [EventPiece] {
        let (w, h, u, clock) = (place.width, place.height, place.unit, place.clock)
        let seed = event.seed
        let isBlossom = event.kind == .blossom
        return (0..<18).map { i in
            let a = Self.seeded(seed, i * 4), b = Self.seeded(seed, i * 4 + 1)
            let kind = isBlossom ? (i % 4 == 0 ? 4 : 3) : (i / 3) % 3
            let size = u * (1.15 + 0.35 * Self.seeded(seed, i * 4 + 2)) * (kind == 4 ? 1.4 : 1)
            let span = w + 4 * u
            var x = Self.glslMod(a * span + place.leafTravel * u * (0.6 + 0.8 * b), span) - 2 * u
            x += sin(clock * 5 + 20 * a) * 0.15 * u
            let y = Self.glslMod(b * h + clock * 0.9 * u * (0.5 + a), h + 4 * u) - 2 * u + sin(clock * 1.7 + a * 9) * u
            let spin = clock * (1.5 + 2 * a) + b * 6
            let turn = cos(clock * (1.1 + 1.3 * a) + 7 * b)
            let flip = kind == 4 ? 0.6 + 0.4 * abs(turn) : Self.widthShown(turn, 0.45)
            let reach = (isBlossom ? 0.5 : 0.75) * size + 1
            let at = SIMD2(x, y)
            return EventPiece(
                box: Self.around(at, SIMD2(repeating: reach)), at: Self.point(at, Self.turnOf(spin)),
                a: SIMD4(Self.step(flip, 4096), Float(size), Float(kind), Float(i)), b: SIMD4(isBlossom ? 1 : 0, 0, 0, 0))
        }
    }

    static let inkGreen = SIMD3(0.0, 0.6627, 0.3608)

    /// Which of the three inks a balloon's first gore takes: its seed mod 3, never below 0, as `int(seed)` orders
    /// them in events.ts for the seeds the events make (0...999), and in range for any seed a forced event brings.
    static func goreOrder(_ seed: Int) -> Int { (seed % 3 + 3) % 3 }

    // MARK: Drawing

    func encodeEvents(
        _ draw: EventsDraw, groups: [EventGroup], uniforms: EngineUniforms, into encoder: MTLRenderCommandEncoder
    ) {
        guard let gpu = eventsGPU else { return }
        var uniforms = uniforms
        var draw = draw
        if eventScreensSolid { draw.more.z = 1 }
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<EngineUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<EngineUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&draw, length: MemoryLayout<EventsDraw>.stride, index: 1)
        for group in groups {
            guard let pipeline = gpu.pipelines[group.kind.fragment] else { continue }
            // Bounded by the engine: each kind's pieces are a fixed count of its own, never empty, at most
            // `eventsALayer` counted events a layer; the length is the array's own, and over 4 KB goes in a buffer.
            group.pieces.withUnsafeBytes { raw in
                if raw.count <= 4096 {
                    encoder.setVertexBytes(raw.baseAddress!, length: raw.count, index: 2)
                    encoder.setFragmentBytes(raw.baseAddress!, length: raw.count, index: 2)
                } else if let buffer = gpu.device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared) {
                    encoder.setVertexBuffer(buffer, offset: 0, index: 2)
                    encoder.setFragmentBuffer(buffer, offset: 0, index: 2)
                }
            }
            encoder.setRenderPipelineState(pipeline)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: group.pieces.count)
        }
    }
}
