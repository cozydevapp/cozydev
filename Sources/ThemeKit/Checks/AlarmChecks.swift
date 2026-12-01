import CozyCore
import Foundation
import SceneEngine
import simd

/// The alarm's rules: asking, done and urgent read apart in a still (A1), urgent's beam is more than asking's, or a
/// lamp-only urgent pulses (A2), and the light comes on in time from wherever he is (A3).
public enum AlarmChecks {
    /// A1's threshold [plan 3's 50 pixels of 2 pt]: pixels that differ by more than `channel` in a channel.
    static let pixels = 200
    static let channel = 24
    /// A2: urgent's light past three lantern sizes at least this share of asking's.
    static let more = 1.3

    /// A1: at DAY with the man at the lantern, a still frame of the whole window over the ink asking, done and urgent,
    /// each pair differing in at least `pixels` scene pixels by more than `channel` in a channel. The signals stand
    /// from the clock's start, so the director starts him at the alarm's place and the light is on from the first
    /// tick; urgent has waited 120 s more, past its 2 s fade.
    ///
    /// In a theme whose alarm names a script, the lights are the things its script shows in the alarm's light, drawn
    /// in its three palettes: each state is shot a second into its script's `held` step (`heldMoment`), in motion, and
    /// the fix names the palettes. A state with no script of its own is shot as above.
    static func a1(file: URL, doc: SceneDoc, renderer: SceneRenderer) throws -> [Finding] {
        let scripted = !doc.alarmScripts.isEmpty
        let rayless = doc.layers.contains {
            if $0.name == doc.alarm.beamLayer, case .beam(let params)? = $0.params { return !params.drawsRay }
            return false
        }
        let fix = scripted
            ? "An alarm's script is told apart by its lights: the things marked `alarmLight` are drawn in their own "
                + "palette while asking and in their `done` and `urgent` palettes after, so make the three palettes read "
                + "apart, with about \(pixels) scene pixels of them showing past what lies over them"
            : rayless
            ? "The beam has no ray, so its lamp alone tells them apart: make the lamp show about \(pixels) scene pixels "
                + "past what lies over it (a 15 × 15 pane, or more where bars cross it)"
            : "A standing beam's flash is small, so give the beam layer a `lamp` rectangle over the lantern's glass, lit "
                + "in the alarm's colour, with about \(pixels) scene pixels of it showing past what lies over it (a 15 × 15 "
                + "pane, or more where bars cross it)"
        let lights = ["asking", "done", "urgent"]
        let images = try lights.map { signal -> RGBAImage in
            if scripted, let held = heldMoment(doc, signal == "done" ? .done : .asking) {
                let options = try ShotOptions.parse(["--at", Check.day, "--signals", signal, "--time", Check.seconds(held)])
                return try ShotRun(file: file, options: options, renderer: renderer).render(at: options.seconds, still: false)
            }
            let options = try ShotOptions.parse(["--at", Check.day, "--signals", signal, "--still"])
            return try ShotRun(file: file, options: options, renderer: renderer).render(at: options.seconds, still: true)
        }
        let when = scripted ? "a second into its script's held step" : "still"
        var findings: [Finding] = []
        for i in lights.indices {
            for j in lights.indices where j > i {
                let n = differing(images[i], images[j])
                guard n < pixels else { continue }
                findings.append(Finding(
                    rule: "A1", severity: .fail,
                    detail: "\(lights[i]) and \(lights[j]) differ in \(n) scene pixels by more than \(channel) in a "
                        + "channel at DAY, \(when); \(pixels) needed. \(fix)"))
            }
        }
        return findings
    }

    /// The scene seconds a second into the `held` step of the script the alarm names for `waiting`, where A1 and A2
    /// judge an alarm's script; nil when it names none. The signals stand from the clock's start and his first place
    /// is the script's first step's, the alarm's, so the script runs from the clock's start and its seconds are the
    /// clock's.
    static func heldMoment(_ doc: SceneDoc, _ waiting: SceneSignals.Waiting) -> Double? {
        guard let name = doc.alarmScript(waiting), let script = doc.scripts[name], let marks = script.alarmMarks else {
            return nil
        }
        return script.steps[..<marks.held].reduce(0) { $0 + $1.seconds } + 1
    }

    /// The seconds from a script's start to the start of its `lit` step: how long he readies the light once there.
    static func litOffset(_ doc: SceneDoc, _ waiting: SceneSignals.Waiting) -> Double? {
        guard let name = doc.alarmScript(waiting), let script = doc.scripts[name], let marks = script.alarmMarks else {
            return nil
        }
        return script.steps[..<marks.lit].reduce(0) { $0 + $1.seconds }
    }

    /// The pixels of two renders, each over the ink, that differ by more than `channel` in a channel.
    static func differing(_ a: RGBAImage, _ b: RGBAImage) -> Int {
        guard a.width == b.width, a.height == b.height else { return 0 }
        var n = 0
        for i in stride(from: 0, to: a.pixels.count, by: 4) {
            let p = Contrast.shown(a, i), q = Contrast.shown(b, i)
            if abs(p.0 - q.0) > channel || abs(p.1 - q.1) > channel || abs(p.2 - q.2) > channel { n += 1 }
        }
        return n
    }

    /// A2 (ruling R25): the beam layer's alpha summed past three lantern sizes from the lantern, where the flash
    /// has faded below a step of 255, with each beam caught pointing straight across, where its wedge reaches
    /// furthest: the calm beam at a turn of 11π at 0.6 rad/s, the hurried one at 23π at 1.2 rad/s
    /// (DocScene.lantern). Urgent's sum is at least `more` × asking's. Light faded smoothly by alpha has no "lit
    /// pixels" to count (R23), so the light itself is summed, drawn without the lamp, the same in both (ruling R32).
    /// A beam that reaches no further than three sizes is noted. A beam with no ray has no wedge: its urgent lamp must
    /// pulse instead (`lampPulse`, ruling R52).
    ///
    /// In a theme whose alarm names a script for a question, the light is the things its script shows in the alarm's
    /// light (`LayerItem.alarmLight`), which pulse while urgent as a lamp-only beam does: `alarmPulse`.
    static func a2(file: URL, doc: SceneDoc, renderer: SceneRenderer) throws -> [Finding] {
        if let held = heldMoment(doc, .asking) {
            return try alarmPulse(file: file, doc: doc, renderer: renderer, held: held)
        }
        guard let beam = doc.layers.firstIndex(where: { $0.name == doc.alarm.beamLayer && $0.kind == .beam }) else {
            return []
        }
        // A lamp-only alarm (ruling R51) has no wedge: urgent is more by its pulse (ruling R52), its lamp's light
        // summed on a whole pulse of the engine's, where it is brightest, and half a pulse later, where it is
        // dimmest. The whole pulse is the one nearest 20 s, when the lantern is long lit.
        if case .beam(let params)? = doc.layers[beam].params, !params.drawsRay {
            let pulseHz = DocScene.pulseHz
            let whole = (20 * pulseHz).rounded() / pulseHz
            func lamp(at seconds: Double) throws -> Int {
                let options = try ShotOptions.parse(["--at", Check.day, "--signals", "urgent", "--time", Check.seconds(seconds)])
                let image = try ShotRun(file: file, options: options, renderer: renderer)
                    .render(at: options.seconds, still: false, layers: [beam])
                return stride(from: 3, to: image.pixels.count, by: 4).reduce(0) { $0 + Int(image.pixels[$1]) }
            }
            let bright = try lamp(at: whole), dim = try lamp(at: whole + 0.5 / pulseHz)
            return [lampPulse(bright: bright, dim: dim)].compactMap { $0 }
        }
        func across(_ signal: String, turn: Double) throws -> Result<Int, ShotError> {
            let options = try ShotOptions.parse(["--at", Check.day, "--signals", signal, "--time", "\(turn)"])
            // Drawn without its lamp, the same in both states, so the sums are the beam's light alone.
            let run = try ShotRun(file: file, options: options, renderer: renderer) { doc in
                if case .beam(var params)? = doc.layers[beam].params {
                    params.lamp = nil
                    doc.layers[beam].params = .beam(params)
                }
            }
            let image = run.render(at: options.seconds, still: false, layers: [beam])
            guard let lantern = run.scene.beamLantern(layer: beam, frame: run.frame(at: options.seconds)) else {
                return .failure(ShotError("the lantern is not lit \(signal) at DAY \(Check.seconds(options.seconds)) s"))
            }
            guard lantern.across else {
                return .failure(ShotError("the \(signal) beam does not point straight across at \(Check.seconds(options.seconds)) s"))
            }
            let far = 3 * lantern.size
            var sum = 0
            for y in 0..<image.height {
                for x in 0..<image.width
                where simd_distance(SIMD2(Double(x) + 0.5, Double(y) + 0.5), lantern.origin) > far {
                    sum += Int(image.pixels[(y * image.width + x) * 4 + 3])
                }
            }
            return .success(sum)
        }
        let asking = try across("asking", turn: 11 * .pi / 0.6)
        let urgent = try across("urgent", turn: 23 * .pi / 1.2)
        switch (asking, urgent) {
        case (.failure(let said), _), (_, .failure(let said)):
            return [Finding(rule: "A2", severity: .fail, detail: said.message)]
        case (.success(let a), .success(let u)):
            if a == 0 {
                return [Finding(
                    rule: "A2", severity: .info,
                    detail: "the beam shows no light past 3 lantern sizes, asked or urgent, so there is no wedge to "
                        + "compare")]
            }
            guard Double(u) < more * Double(a) else { return [] }
            return [Finding(
                rule: "A2", severity: .fail,
                detail: "urgent's beam sums \(u) of alpha past 3 lantern sizes against asking's \(a), "
                    + "\(Contrast.fixed(Double(u) / Double(a))) of it; at least \(more)")]
        }
    }

    /// A2 for a lamp-only beam: urgent's lamp half a pulse after its brightest holds at most this share of its light.
    static let pulseDim = 0.7
    /// A2 for an alarm's script: its lights half a pulse after their brightest hold at most this share. The pulse
    /// falls by `DocScene.thingPulseDepth`, a quarter, and only in the light's own inks, so their boxes summed with
    /// the unlit paper fall by less; a fifth of the depth still tells a pulse from none.
    static let thingPulseDim = 1 - DocScene.thingPulseDepth / 5

    /// A2 for a lamp-only beam (ruling R52): urgent's lamp, its alpha summed at its brightest and half a pulse later,
    /// falls to `pulseDim` of itself or less; nil when it does.
    static func lampPulse(bright: Int, dim: Int) -> Finding? {
        if bright > 0 && Double(dim) <= pulseDim * Double(bright) { return nil }
        return Finding(
            rule: "A2", severity: .fail,
            detail: bright == 0
                ? "the beam has no ray and its lamp shows nothing urgent at DAY, so urgent has no pulse to tell it apart"
                : "the beam has no ray, so urgent's lamp should pulse: half a pulse after its brightest it holds \(dim) "
                    + "of \(bright) alpha, \(Contrast.fixed(Double(dim) / Double(bright))) of it; at most \(pulseDim)")
    }

    /// A2 for an alarm's script: urgent's alarm lights, red, green and blue summed over the boxes the things in the
    /// alarm's light are drawn at, in a render of their layers alone, on the engine's whole pulse nearest `held` (a
    /// second into the question's script's `held` step), where they are brightest, and half a pulse later, where they
    /// are dimmest. Summed over their boxes alone, so a thing beside them in their layer that never pulses does not
    /// hide that they do not. No light drawn then fails, and so does a half that holds more than `thingPulseDim` of
    /// the whole.
    static func alarmPulse(file: URL, doc: SceneDoc, renderer: SceneRenderer, held: Double) throws -> [Finding] {
        let layers = doc.layers.indices.filter { doc.layers[$0].items.contains { $0.alarmLight != nil } }
        let pulseHz = DocScene.pulseHz
        let whole = (held * pulseHz).rounded() / pulseHz
        func lights(at seconds: Double) throws -> Int {
            guard !layers.isEmpty else { return 0 }
            let options = try ShotOptions.parse(["--at", Check.day, "--signals", "urgent", "--time", Check.seconds(seconds)])
            let run = try ShotRun(file: file, options: options, renderer: renderer)
            let image = run.render(at: options.seconds, still: false, layers: layers)
            // A pixel two boxes share is counted once.
            var counted = Set<Int>()
            var sum = 0
            for box in run.scene.alarmLightBoxes(frame: run.frame(at: options.seconds)) {
                for y in stride(from: max(0, box.y), to: min(image.height, box.y + box.height), by: 1) {
                    for x in stride(from: max(0, box.x), to: min(image.width, box.x + box.width), by: 1) {
                        let i = y * image.width + x
                        guard counted.insert(i).inserted else { continue }
                        sum += Int(image.pixels[i * 4]) + Int(image.pixels[i * 4 + 1]) + Int(image.pixels[i * 4 + 2])
                    }
                }
            }
            return sum
        }
        let bright = try lights(at: whole), dim = try lights(at: whole + 0.5 / pulseHz)
        if bright == 0 {
            return [Finding(
                rule: "A2", severity: .fail,
                detail: "no alarm's light shows urgent at DAY a second into the question's script's held step, so urgent "
                    + "has no pulse to tell it apart: mark the things the script shows lit `alarmLight`")]
        }
        guard Double(dim) > thingPulseDim * Double(bright) else { return [] }
        return [Finding(
            rule: "A2", severity: .fail,
            detail: "urgent's alarm lights should pulse: half a pulse after their brightest they hold \(dim) of \(bright) "
                + "in red, green and blue, \(Contrast.fixed(Double(dim) / Double(bright))) of it; at most "
                + "\(Contrast.fixed(thingPulseDim))")]
    }

    /// A3: from every place of the routine (its entries' places and their tracks' keys'), the director, starting him
    /// there at rest, has the light on within `Director.lightDeadline` of a question; and so it has when the question
    /// comes while the first tick of his way into a nest has him. The longest run to the lantern, by the walker at a run, is a
    /// note, with the latest the light was on by. With an alarm's script for a question, so is each case in which the
    /// light is on before the script's `lit` step has begun, before he has stood at the alarm's place for the steps
    /// before it: there the light stands at its place without him.
    static func a3(doc: SceneDoc) -> [Finding] {
        let graph = MotionChecks.placeGraph(doc, MotionChecks.size)
        let places = a3Places(doc)
        var findings: [Finding] = []
        var longest: (place: String, seconds: Double)?
        for place in places {
            if let seconds = Walker(graph: graph, at: place).seconds(to: doc.alarm.place, run: true),
                seconds > (longest?.seconds ?? -1)
            {
                longest = (place, seconds)
            }
        }
        var latest: (seconds: Double, from: String, onTheWayIn: Bool)?
        for time in alarmTimes(doc: doc, graph: graph, places: places) {
            let from = time.onTheWayIn ? "from \(time.from), asked on his way in," : "from \(time.from)"
            if time.beforeHim, let seconds = time.seconds {
                findings.append(Finding(
                    rule: "A3", severity: .info,
                    detail: "\(from) the light stands there before him: it is on \(Contrast.fixed(seconds)) s after a "
                        + "question, before the script's lit step has begun"))
            }
            if time.wayInNeverPlayed {
                findings.append(Finding(
                    rule: "A3", severity: .fail,
                    detail: "\(from) the way in never played within its seconds and five more, so no "
                        + "question could come on it"))
                continue
            }
            guard let seconds = time.seconds, seconds <= Director.lightDeadline + 1e-9 else {
                findings.append(Finding(
                    rule: "A3", severity: .fail,
                    detail: "\(from) the light is not on \(Check.seconds(Director.lightDeadline)) s after a question"))
                continue
            }
            if seconds > (latest?.seconds ?? 0) { latest = (seconds, time.from, time.onTheWayIn) }
        }
        if let longest {
            let way = latest.map { $0.onTheWayIn ? ", the latest from \($0.from), asked on his way in" : "" } ?? ""
            findings.append(Finding(
                rule: "A3", severity: .info,
                detail: "the longest run to the lantern is \(Contrast.fixed(longest.seconds)) s, from \(longest.place); "
                    + "the light was on by \(Contrast.fixed(latest?.seconds ?? 0)) s from every place\(way)"))
        }
        return findings
    }

    /// The places A3 starts him at: the routine's entries' places and their tracks' keys', each once, in the order
    /// the routine names them; the alarm's place when it names none.
    static func a3Places(_ doc: SceneDoc) -> [String] {
        var places: [String] = []
        for entry in doc.routine {
            places += [entry.place].compactMap { $0 }
            if let name = entry.track, let track = doc.tracks[name] { places += track.keys.map(\.place) }
        }
        var seen = Set<String>()
        places = places.filter { doc.places[$0] != nil && seen.insert($0).inserted }
        if places.isEmpty, doc.places[doc.alarm.place] != nil { places = [doc.alarm.place] }
        return places
    }

    /// How long after a question the director has the light on, case by case: from each of `places`, where he stands
    /// at rest and is asked a tick later, and from each script edge's nest, asked while the first tick of his way in from
    /// its foot has him, and dated on the next, when the director first has it. `seconds` is nil when the light is not on by a second past `Director.lightDeadline`; `beforeHim` says the
    /// light was on before the alarm's script's lit step had begun, counted from when he first stood at the alarm's
    /// place after the question.
    static func alarmTimes(doc: SceneDoc, graph: PlaceGraph, places: [String])
        -> [(from: String, onTheWayIn: Bool, seconds: Double?, beforeHim: Bool, wayInNeverPlayed: Bool)]
    {
        let readying = litOffset(doc, .asking)
        let base = Check.world(doc: doc, at: Check.dayDate)
        let tick = MotionChecks.tick

        /// Runs `director` on, tick by tick from its update on tick `asked`, the question's, which it has not had yet
        /// unless `seen`, to the light, at most the deadline and a second after the question.
        func light(_ director: inout Director, asked: Int, seen: Bool) -> (seconds: Double?, beforeHim: Bool) {
            var signals = SceneSignals()
            signals.waiting = .asking
            signals.waitingSince = base.date.addingTimeInterval(Double(asked) * tick)
            var world = base
            // When he first stood at the alarm's place after the question, where its script's first step begins.
            var there: Double?
            var k = seen ? asked : asked + 1
            while Double(k - asked) * tick <= Director.lightDeadline + 1 + 1e-9 {
                let t = Double(k) * tick
                world.date = base.date.addingTimeInterval(t)
                let output = director.update(world: world, signals: signals, at: t)
                if there == nil, output.man.place == doc.alarm.place { there = t }
                if output.light != .off {
                    // A tick's grace: a step pinned to its offset may begin a hair early.
                    let before = readying.map { t < (there ?? .infinity) + $0 - tick } ?? false
                    return (t - Double(asked) * tick, before)
                }
                k += 1
            }
            return (nil, false)
        }

        var times: [(from: String, onTheWayIn: Bool, seconds: Double?, beforeHim: Bool, wayInNeverPlayed: Bool)] = []
        for place in places {
            // He stands there, then is asked a tick later.
            var stay = doc
            stay.routine = [RoutineEntry(name: "check", when: StateCondition(all: ["always"]), place: place)]
            var director = Director(doc: stay, graph: graph)
            _ = director.update(world: base, signals: SceneSignals(), at: 0)
            let (seconds, before) = light(&director, asked: 1, seen: true)
            times.append((place, false, seconds, before, false))
        }
        for edge in doc.paths where edge.kind == .script {
            guard let into = edge.scripts?.into, let inSeconds = doc.seconds(ofScript: into),
                doc.places[edge.from] != nil, doc.places[edge.to] != nil
            else { continue }
            // A track of two walk keys, the foot at 0 and the nest a tick past the way in: a key sets off its walking
            // time before it, so the foot's is in charge at 0 and he is made there, and the nest's then sends him in.
            // Its loop outlasts the run.
            var going = doc
            let track = "a3WayIn"
            going.tracks[track] = Track(
                loop: 3600,
                keys: [
                    TrackKey(t: 0, place: edge.from, walk: true),
                    TrackKey(t: inSeconds + 2 * tick, place: edge.to, walk: true),
                ])
            going.routine = [RoutineEntry(name: "check", when: StateCondition(all: ["always"]), track: track)]
            var director = Director(doc: going, graph: graph)
            var world = base
            _ = director.update(world: world, signals: SceneSignals(), at: 0)
            // The question comes while the way in's first tick has him, and is seen on the next: dated there, as the
            // director first has it. (A question on the update that would begin the way in sends him from the foot.)
            var asked: Int?
            var k = 1
            while Double(k) * tick <= inSeconds + 5 + 1e-9 {
                let t = Double(k) * tick
                world.date = base.date.addingTimeInterval(t)
                if director.update(world: world, signals: SceneSignals(), at: t).man.passage?.script == into {
                    asked = k + 1
                    break
                }
                k += 1
            }
            guard let asked else {
                times.append((edge.to, true, nil, false, true))
                continue
            }
            let (seconds, before) = light(&director, asked: asked, seen: true)
            times.append((edge.to, true, seconds, before, false))
        }
        return times
    }
}
