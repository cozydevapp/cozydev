import Foundation

/// The rules a decoded scene must keep: references that resolve, numbers in their ranges, the caps on the
/// whole doc, the man's grid and his graph of places, and the motion rules a doc can break. Every broken
/// rule is collected with its path; maps are walked in the order of their names, so the errors come out
/// the same on every read. `reported` holds the paths decoding already found wrong: where a kind was
/// refused, a stand-in took its place, and the rules leave that stand-in alone rather than judge it.
enum SceneDocRules {
    static func check(_ doc: SceneDoc, reported: Set<String> = []) -> [SceneDocError] {
        var checker = Checker(doc: doc, reported: reported)
        checker.run()
        return checker.errors
    }

    /// What is wrong with a list of stops' elevations, by index: each is in −90...90, and each rises above the one
    /// before; the first and last stops hold beyond them, so every elevation has a value. Format 2 holds its rim and
    /// inks to the same rules.
    static func elevationProblems(_ values: [Double]) -> [(index: Int, problem: String)] {
        var problems: [(index: Int, problem: String)] = []
        for (k, elevation) in values.enumerated() {
            if !(-90...90).contains(elevation) {
                problems.append((k, "an elevation is −90...90, not \(elevation)"))
            } else if k > 0, elevation <= values[k - 1] {
                problems.append((k, "\(elevation) after \(values[k - 1]): stops go up by elevation"))
            }
        }
        return problems
    }

    /// What is wrong with a rim's alpha, or nil.
    static func alphaProblem(_ alpha: Double) -> String? {
        (0...1).contains(alpha) ? nil : "an alpha is 0...1, not \(alpha)"
    }
}

private typealias Caps = SceneDocReader.Caps

private func key(_ base: String, _ name: String) -> String { base.isEmpty ? name : "\(base).\(name)" }

private func isHexColor(_ text: String) -> Bool {
    let bytes = Array(text.utf8)
    return bytes.count == 7 && bytes[0] == UInt8(ascii: "#") && bytes.dropFirst().allSatisfy { byte in
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains(byte)
            || (UInt8(ascii: "A")...UInt8(ascii: "F")).contains(byte)
    }
}

private func sortedByName<T>(_ map: [String: T]) -> [(name: String, value: T)] {
    map.sorted { $0.key < $1.key }.map { (name: $0.key, value: $0.value) }
}

private struct Checker {
    let doc: SceneDoc
    let reported: Set<String>
    var errors: [SceneDocError] = []

    init(doc: SceneDoc, reported: Set<String>) {
        self.doc = doc
        self.reported = reported
    }

    /// Whether the layer's kind was refused while decoding, so the layer is a stand-in.
    func isStandIn(layer index: Int) -> Bool { reported.contains("layers[\(index)].kind") }

    /// A number as cozy.js writes it, so the two say the same: a whole one with no ".0".
    static func number(_ value: Double) -> String {
        value.isFinite && abs(value) < 1e15 && value == value.rounded() ? String(Int(value)) : String(value)
    }

    mutating func fail(_ path: String, _ message: String) {
        errors.append(SceneDocError(path: path, message: message))
    }

    mutating func run() {
        if doc.format != 1 { fail("format", "format \(doc.format) is not 1, the only one there is") }
        if !(0.2...0.6).contains(doc.horizon) { fail("horizon", "the horizon is 0.2...0.6 of the height, not \(doc.horizon)") }
        if let unit = doc.unit, !SceneDoc.units.contains(unit) {
            fail("unit", "the sky's unit is \(Int(SceneDoc.units.lowerBound))...\(Int(SceneDoc.units.upperBound)) scene pixels, not \(Self.number(unit))")
        }
        if !doc.inputs.isEmpty { fail("inputs", "inputs are reserved and empty in format 1") }
        checkRim()
        checkPalettes()
        checkPlates()
        checkSprites()
        checkTotals()
        checkPlaces()
        checkPaths()
        checkTracks()
        checkPassages()
        checkSchedules()
        checkRoutine()
        checkAlarm()
        checkSpots()
        checkReach()
        checkCarried()
        checkScripts()
        checkAlarmScripts()
        checkSendScript()
        checkLayers()
        checkTheMansGraph()
    }

    // MARK: Colours and the rim

    /// Elevations in −90...90, rising; the first and last stops hold beyond them, so every elevation has a value.
    mutating func checkElevations(_ values: [Double], _ path: (Int) -> String) {
        for (k, problem) in SceneDocRules.elevationProblems(values) { fail(path(k), problem) }
    }

    mutating func checkColor(_ text: String, at path: String) {
        if !isHexColor(text) { fail(path, "\"\(text)\" is not a colour \"#rrggbb\"") }
    }

    mutating func checkRim() {
        if doc.rim.isEmpty { fail("rim", "the rim needs at least one stop") }
        checkElevations(doc.rim.map(\.elevation)) { "rim[\($0)].elevation" }
        for (k, stop) in doc.rim.enumerated() {
            if let problem = SceneDocRules.alphaProblem(stop.alpha) { fail("rim[\(k)].alpha", problem) }
        }
    }

    mutating func checkPalettes() {
        for (name, palette) in sortedByName(doc.palettes) {
            let base = "palettes.\(name).stops"
            if palette.stops.isEmpty { fail(base, "a palette needs at least one stop") }
            checkElevations(palette.stops.map(\.elevation)) { "\(base)[\($0)].elevation" }
            let first = palette.stops.first?.colors.count ?? 0
            for (k, stop) in palette.stops.enumerated() {
                if stop.colors.isEmpty {
                    fail("\(base)[\(k)].colors", "a stop needs at least one colour")
                } else if stop.colors.count != first {
                    fail(
                        "\(base)[\(k)].colors",
                        "\(stop.colors.count) colours where the first stop has \(first): every stop has as many")
                }
                for (c, color) in stop.colors.enumerated() { checkColor(color, at: "\(base)[\(k)].colors[\(c)]") }
            }
        }
    }

    /// How many colours a palette has, or nil when it is missing or broken, so its inks are not judged twice.
    func colorCount(_ palette: String) -> Int? {
        guard let count = doc.palettes[palette]?.stops.map(\.colors.count).min(), count > 0 else { return nil }
        return count
    }

    // MARK: Plates, flipbooks and their shapes

    mutating func checkPlates() {
        for (name, plate) in sortedByName(doc.plates) {
            let base = "plates.\(name)"
            if doc.palettes[plate.palette] == nil { fail("\(base).palette", "no palette \"\(plate.palette)\"") }
            let wide = checkSide(plate.width, at: "\(base).width", cap: Caps.plateSide)
            let tall = checkSide(plate.height, at: "\(base).height", cap: Caps.plateSide)
            let sized = wide && tall
            for (k, shape) in plate.shapes.enumerated() {
                checkShape(
                    shape, at: "\(base).shapes[\(k)]", width: sized ? plate.width : nil, height: plate.height,
                    colors: colorCount(plate.palette))
            }
        }
    }

    mutating func checkSprites() {
        for (name, book) in sortedByName(doc.sprites) {
            let base = "sprites.\(name)"
            if doc.palettes[book.palette] == nil { fail("\(base).palette", "no palette \"\(book.palette)\"") }
            let wide = checkSide(book.width, at: "\(base).width", cap: Caps.frameSide)
            let tall = checkSide(book.height, at: "\(base).height", cap: Caps.frameSide)
            let sized = wide && tall
            if book.frames.isEmpty { fail("\(base).frames", "a flipbook needs at least one frame") }
            if !(book.fps > 0 && book.fps <= Caps.fps) {
                fail("\(base).fps", "fps is more than 0 and at most \(Int(Caps.fps)), one frame a tick, not \(book.fps)")
            }
            if let play = book.play {
                if play.isEmpty { fail("\(base).play", "a flipbook's play names at least one drawing") }
                for (f, drawing) in play.enumerated() where !book.frames.indices.contains(drawing) {
                    fail("\(base).play[\(f)]", "there is no drawing \(drawing) in its frames")
                }
                let played = Set(play)
                if !play.isEmpty, let first = book.frames.indices.first(where: { !played.contains($0) }) {
                    fail("\(base).play", "drawing \(first) is stored but never played")
                }
            }
            for (f, frame) in book.frames.enumerated() {
                for (k, shape) in frame.enumerated() {
                    checkShape(
                        shape, at: "\(base).frames[\(f)][\(k)]", width: sized ? book.width : nil, height: book.height,
                        colors: colorCount(book.palette))
                }
            }
        }
    }

    mutating func checkSide(_ side: Int, at path: String, cap: Int) -> Bool {
        if (1...cap).contains(side) { return true }
        fail(path, "a side is 1...\(cap) scene pixels, not \(side)")
        return false
    }

    /// A shape's numbers, its ink against the palette's colours and, when its box is known (`width` nil
    /// when the box is itself wrong), that it stays inside it.
    mutating func checkShape(_ shape: Shape, at path: String, width: Int?, height: Int, colors: Int?) {
        if shape.ink < 1 || shape.ink > (colors ?? Caps.colors) {
            fail(key(path, "ink"), "ink \(shape.ink) is not one of the palette's colours, 1...\(colors ?? Caps.colors)")
        }
        if let screen = shape.screen {
            if case .line = shape.geometry {
                fail(key(path, "screen"), "a line takes no screen")
            } else {
                checkScreen(screen, at: key(path, "screen"))
            }
        }
        let w = Double(width ?? 0)
        let h = Double(height)
        let box = width == nil ? "" : "\(width!) × \(height)"
        func isInside(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> Bool {
            width == nil || (x0 >= 0 && y0 >= 0 && x1 <= w && y1 <= h)
        }
        let outside = "reaches outside its \(box) box"

        switch shape.geometry {
        case .ellipse(let cx, let cy, let rx, let ry):
            let wide = positive(rx, at: key(path, "rx"), "a radius")
            let tall = positive(ry, at: key(path, "ry"), "a radius")
            if wide && tall && !isInside(cx - rx, cy - ry, cx + rx, cy + ry) { fail(path, outside) }
        case .box(let x, let y, let bw, let bh):
            let wide = positive(bw, at: key(path, "w"), "a width")
            let tall = positive(bh, at: key(path, "h"), "a height")
            if wide && tall && !isInside(x, y, x + bw, y + bh) { fail(path, outside) }
        case .taper(let cx, let top, let bottom, let topWidth, let bottomWidth):
            var sized = true
            if topWidth < 0 { fail(key(path, "topWidth"), "a width is at least 0"); sized = false }
            if bottomWidth < 0 { fail(key(path, "bottomWidth"), "a width is at least 0"); sized = false }
            if sized && topWidth == 0 && bottomWidth == 0 { fail(path, "a taper needs a width at its top or bottom"); sized = false }
            if !(bottom > top) { fail(key(path, "bottom"), "the bottom \(bottom) is below the top \(top)"); sized = false }
            let half = max(topWidth, bottomWidth) / 2
            if sized && !isInside(cx - half, top, cx + half, bottom) { fail(path, outside) }
        case .poly(let points):
            if !(3...Caps.polygonPoints).contains(points.count) {
                fail(key(path, "points"), "a polygon has 3...\(Caps.polygonPoints) points, not \(points.count)")
            }
            for (k, point) in points.enumerated() {
                if point.count != 2 {
                    fail("\(path).points[\(k)]", "a point is two numbers, [x, y]")
                } else if !isInside(point[0], point[1], point[0], point[1]) {
                    fail("\(path).points[\(k)]", outside)
                }
            }
        case .line(let x0, let y0, let x1, let y1, let lineWidth):
            if !Caps.lineWidth.contains(lineWidth) {
                fail(key(path, "width"), "a line is 1...64 scene pixels wide, not \(lineWidth)")
            } else {
                let r = lineWidth / 2
                if !isInside(min(x0, x1) - r, min(y0, y1) - r, max(x0, x1) + r, max(y0, y1) + r) {
                    fail(path, "\(outside), its ends grown by half its width")
                }
            }
        }
    }

    mutating func positive(_ value: Double, at path: String, _ what: String) -> Bool {
        if value > 0 { return true }
        fail(path, "\(what) is more than 0, not \(value)")
        return false
    }

    mutating func checkScreen(_ screen: Screen, at path: String) {
        if !Caps.screenPitch.contains(screen.pitch) {
            fail(key(path, "pitch"), "a screen's pitch is 3...64 scene pixels, not \(screen.pitch)")
        }
        if !(-90...90).contains(screen.angle) { fail(key(path, "angle"), "an angle is −90...90 degrees, not \(screen.angle)") }
        if !(0...1).contains(screen.level) { fail(key(path, "level"), "a level is 0...1, not \(screen.level)") }
        guard let ramp = screen.ramp else { return }
        let reach = Double(Caps.coordinate)
        if [ramp.x0, ramp.y0, ramp.x1, ramp.y1].contains(where: { abs($0) > reach }) {
            fail(key(path, "ramp"), "a ramp's ends are within ±\(Caps.coordinate) scene pixels")
        } else if ramp.x0 == ramp.x1 && ramp.y0 == ramp.y1 {
            fail(key(path, "ramp"), "a ramp from a point to itself has no direction")
        }
        if !(0...1).contains(ramp.to) { fail(key(path, "ramp.to"), "a level is 0...1, not \(ramp.to)") }
    }

    /// The shapes and the frames of the whole doc, plates first, then flipbooks, each in the order of their
    /// names; and the items, layer by layer.
    mutating func checkTotals() {
        var items = 0
        for (i, layer) in doc.layers.enumerated() {
            items += layer.items.count
            if items > Caps.items && items - layer.items.count <= Caps.items {
                fail("layers[\(i)].items", "the doc's items pass \(Caps.items) here")
            }
        }
        var shapes = 0
        var frames = 0
        for (name, plate) in sortedByName(doc.plates) {
            shapes += plate.shapes.count
            if shapes > Caps.shapes && shapes - plate.shapes.count <= Caps.shapes {
                fail("plates.\(name).shapes", "the doc's shapes pass \(Caps.shapes) here")
            }
        }
        for (name, book) in sortedByName(doc.sprites) {
            for (f, frame) in book.frames.enumerated() {
                shapes += frame.count
                if shapes > Caps.shapes && shapes - frame.count <= Caps.shapes {
                    fail("sprites.\(name).frames[\(f)]", "the doc's shapes pass \(Caps.shapes) here")
                }
            }
            frames += book.frames.count
            if frames > Caps.frames && frames - book.frames.count <= Caps.frames {
                fail("sprites.\(name).frames", "the doc's frames pass \(Caps.frames) here")
            }
        }
    }

    // MARK: Places, paths and tracks

    mutating func checkCoordinate(_ value: Int, at path: String) -> Bool {
        if value >= -Caps.coordinate && value <= Caps.coordinate { return true }
        fail(path, "a coordinate is within ±\(Caps.coordinate) scene pixels, not \(value)")
        return false
    }

    mutating func checkPlaces() {
        for (name, place) in sortedByName(doc.places) {
            if name == ScriptStep.carriedPlace {
                fail("places.\(name)", "\"\(name)\" is where a step goes to set a carried thing down, not a place's name")
            }
            for (axis, value) in [("x", place.x), ("y", place.y)] {
                let path = "places.\(name).\(axis)"
                let grid = SceneGrid.manScale
                if checkCoordinate(value, at: path), value % grid != 0 {
                    fail(path, "place \(name): \(axis) \(value) is off the man's grid; places lie on whole multiples of \(grid)")
                }
            }
        }
    }

    mutating func checkPlace(_ name: String, at path: String) {
        if doc.places[name] == nil { fail(path, "no place \"\(name)\"") }
    }

    mutating func checkPaths() {
        for (k, edge) in doc.paths.enumerated() {
            let base = "paths[\(k)]"
            checkPlace(edge.from, at: "\(base).from")
            checkPlace(edge.to, at: "\(base).to")
            if edge.from == edge.to { fail(base, "an edge from \(edge.from) to itself") }
            // A refused kind stands in as walk; whether it takes seconds is not known.
            if reported.contains("\(base).kind") { continue }
            switch (edge.kind, edge.seconds) {
            case (.walk, nil), (.script, nil):
                break
            case (.walk, .some):
                fail("\(base).seconds", "a walk edge is as long as its line and takes no seconds")
            case (.script, .some):
                fail("\(base).seconds", "a script edge takes no seconds: it lasts as long as the script it plays")
            case (_, nil):
                fail("\(base).seconds", "a \(edge.kind.rawValue) edge takes the seconds it hides the man")
            case (_, .some(let seconds)):
                if !(seconds > 0 && seconds <= Caps.stepSeconds) {
                    fail("\(base).seconds", "seconds are more than 0 and at most \(Int(Caps.stepSeconds)), not \(seconds)")
                } else if edge.kind == .door && seconds < Walker.doorSeconds {
                    fail("\(base).seconds", "a door edge takes at least \(Walker.doorSeconds) s, its door's swing, not \(seconds)")
                }
            }
            if edge.kind == .script && edge.scripts == nil {
                fail(base, "the passage \(edge.from) to \(edge.to) names its scripts: scripts {into, out, outQuick}")
            } else if edge.kind != .script && edge.scripts != nil {
                fail("\(base).scripts", "a \(edge.kind.rawValue) edge plays no scripts; a script edge does")
            }
            checkWays(edge, at: base)
        }
    }

    /// The steps a passage's script may take: where he stands, in sight, in its own poses, showing and hiding things.
    static let passageStepKeys = ["seconds", "pose", "frame", "facingRight", "show", "hide"]

    /// Each script edge is a passage: its foot and its nest share a pixel at every window size, its nest is reached by
    /// it alone, and each script it names is its own, played on it alone and in one way, started by nothing else, that
    /// keeps him where he stands in sight for at most `Caps.passageSeconds`. A script's faults are refused at the key of
    /// the edge that names it, its steps' at the steps.
    mutating func checkPassages() {
        let keyed = Set(doc.tracks.values.flatMap(\.keys).compactMap(\.script))
        var played: [String: String] = [:]
        for (k, edge) in doc.paths.enumerated() where edge.kind == .script && !reported.contains("paths[\(k)].kind") {
            guard let scripts = edge.scripts else { continue }
            let base = "paths[\(k)]"
            let passage = "the passage \(edge.from) to \(edge.to)"
            if let foot = doc.places[edge.from], let nest = doc.places[edge.to], foot != nest {
                fail(
                    base,
                    "\(passage) keeps him at one pixel, so \(edge.from) and \(edge.to) have the same x, y and fromRight")
            }
            for (j, other) in doc.paths.enumerated() where j != k && (other.from == edge.to || other.to == edge.to) {
                fail("paths[\(j)]", "\(edge.to) is the nest of \(passage), and no other edge reaches it")
            }
            for (role, name) in scripts.named {
                let at = "\(base).scripts.\(role)"
                if let first = played[name] {
                    fail(at, "\(name) is played by one passage in one way, and \(first) plays it already")
                    continue
                }
                played[name] = "\(passage) (\(role))"
                guard let script = doc.scripts[name] else {
                    fail(at, "no script \"\(name)\"")
                    continue
                }
                let by = "\(name) is played on \(passage)"
                if SceneScript.signalled.contains(name) { fail(at, "\(by), and runs from the signals; a passage plays a script of its own") }
                if !script.schedules.isEmpty { fail(at, "\(by) and names no schedule") }
                if script.starts != nil { fail(at, "\(by) and does not start on a tenth") }
                if script.waits { fail(at, "\(by) and does not wait") }
                if keyed.contains(name) { fail(at, "\(by); no key of a track names it") }
                if doc.alarmScripts.contains(name) { fail(at, "\(by); the alarm does not name it") }
                for (i, step) in script.steps.enumerated() {
                    let used: [(String, Bool)] = [
                        ("place", step.place != nil), ("hidden", step.hidden), ("lift", step.lift != nil),
                        ("ride", !step.rides.isEmpty), ("carry", step.carry != nil), ("alarm", step.alarm != nil),
                    ]
                    for (key, _) in used.filter(\.1) {
                        fail(
                            "scripts.\(name).steps[\(i)].\(key)",
                            "\(by), where he stands in sight in its own poses: a step of it takes "
                                + Self.passageStepKeys.joined(separator: ", ") + ", and no \(key)")
                    }
                }
                let total = script.steps.reduce(0) { $0 + $1.seconds }
                if total > Caps.passageSeconds + 1e-9 {
                    fail(
                        "scripts.\(name).steps",
                        "\(by) and lasts at most \(Self.number(Caps.passageSeconds)) s, not \(Self.number(total)) s")
                }
            }
        }
        // A passage draws nothing in his hands, so a step that carries a thing or his skis into a nest would have it
        // vanish at the foot in plain sight and come back in the nest.
        let nests = Set(doc.paths.filter { $0.kind == .script }.map(\.to))
        for (name, script) in sortedByName(doc.scripts) {
            for (i, step) in script.steps.enumerated() {
                guard let place = step.place, nests.contains(place), step.carry != nil else { continue }
                fail(
                    "scripts.\(name).steps[\(i)].carry",
                    "\(place) is the nest of a passage, which draws nothing in his hands; a step that carries goes "
                        + "to its foot instead")
            }
        }
    }

    /// The most a way moves him, in points as drawn, from one tick to the next: the step every mover keeps to.
    static let wayStep = 12.0
    /// How long at least he is out of sight on an edge with ways, apart from the time the ways take.
    static let wayHidden = 0.5
    /// How far over his top the klump on his cap reaches, which is clipped with him.
    static let wayKlumpRise = 16
    /// How long he is in sight in a door's doorway going in, and coming out (`Walker`'s door swing).
    static let doorwayIn = 1.0, doorwayOut = 0.4

    /// The ways at the ends of a hidden or a door edge. Each message names the edge and the place the way is at.
    mutating func checkWays(_ edge: PathEdge, at base: String) {
        guard let ways = edge.ways else { return }
        let named = "the edge \(edge.from) to \(edge.to)"
        if edge.kind == .walk || edge.kind == .script {
            fail(
                "\(base).ways",
                "\(named) is a \(edge.kind.rawValue) edge, which has no ways: a way is at the end of a hidden or a door edge")
            return
        }
        if ways.inSight {
            checkWayInSight(edge, ways, named: named, at: base)
            return
        }
        if let way = ways.from { checkWay(way, label: "the way at \(edge.from) on \(named)", at: "\(base).ways.from") }
        if let way = ways.to { checkWay(way, label: "the way at \(edge.to) on \(named)", at: "\(base).ways.to") }
        // An edge with no seconds is refused above.
        guard let seconds = edge.seconds else { return }
        // He leaves by one way and arrives by the other, and is out of sight for the rest of the edge. A door edge's
        // first place without a way has its doorway instead: he stands in it for the first second going in, and steps
        // into it for the last 0.4 s coming out (`Walker`).
        let door = edge.kind == .door
        let forward = (ways.from?.secondsIn ?? (door ? Self.doorwayIn : 0)) + (ways.to?.seconds ?? 0)
        let backward = (ways.to?.secondsIn ?? 0) + (ways.from?.seconds ?? (door ? Self.doorwayOut : 0))
        if forward > seconds - Self.wayHidden + 1e-6 {
            fail(
                "\(base).ways",
                "\(named) takes \(seconds) s but its ways take \(forward) s going from \(edge.from) to \(edge.to); he is out of sight at least \(Self.wayHidden) s")
        }
        if backward > seconds - Self.wayHidden + 1e-6 {
            fail(
                "\(base).ways",
                "\(named) takes \(seconds) s but its ways take \(backward) s going from \(edge.to) to \(edge.from); he is out of sight at least \(Self.wayHidden) s")
        }
    }

    /// A way that stays in sight (`Way.sight`) is the one way of a hidden edge and lasts all its seconds, both ways, so
    /// he is out of sight on it at no tick; its far key, where it leaves the place's point, lies on the other place's
    /// point instead of outside the clip, so he is not seen to jump at either end. The two places are anchored from the
    /// same side, or the way between them would change with the window's width.
    mutating func checkWayInSight(_ edge: PathEdge, _ ways: PathWays, named: String, at base: String) {
        if edge.kind != .hidden {
            fail("\(base).ways", "\(named) is a \(edge.kind.rawValue) edge: a way in sight is on a hidden edge")
            return
        }
        guard let (way, place, other, end) = ways.from.map({ ($0, edge.from, edge.to, "from") })
            ?? ways.to.map({ ($0, edge.to, edge.from, "to") })
        else { return }
        if ways.from != nil && ways.to != nil {
            fail("\(base).ways", "\(named) has a way in sight, which is the edge's one way; it has one at each end")
            return
        }
        let label = "the way at \(place) on \(named)"
        if let seconds = edge.seconds {
            for (what, took) in [("out", way.seconds), ("into", way.secondsIn)] where abs(took - seconds) > 1e-6 {
                fail(
                    "\(base).ways.\(end)",
                    "\(label): a way in sight lasts all the edge's \(seconds) s, and its \(what) takes \(took) s")
            }
        }
        var toward: (dx: Int, dy: Int)?
        if let a = doc.places[place], let b = doc.places[other] {
            if a.fromRight != b.fromRight {
                fail(
                    "\(base).ways.\(end)",
                    "\(label): a way in sight joins two places anchored from the same side, and \(place) and \(other) are not")
            } else {
                // Keys are screen axes from the place's point; anchors count y up and x from their side.
                toward = (dx: a.fromRight ? a.x - b.x : b.x - a.x, dy: a.y - b.y)
            }
        }
        checkWay(way, label: label, at: "\(base).ways.\(end)", toward: toward.map { ($0, other) })
    }

    /// `toward`, for a way in sight, is the other place's point from this one's and its name: the far key lies there,
    /// and nothing is asked of the clip.
    mutating func checkWay(_ way: Way, label: String, at path: String, toward: ((dx: Int, dy: Int), String)? = nil) {
        let clip = way.clip
        var clipOK = true
        for (name, value, range) in [
            ("x", clip.x, -SceneDocReader.Caps.coordinate...SceneDocReader.Caps.coordinate),
            ("y", clip.y, -SceneDocReader.Caps.coordinate...SceneDocReader.Caps.coordinate),
            ("width", clip.width, 1...SceneDocReader.Caps.coordinate),
            ("height", clip.height, 1...SceneDocReader.Caps.coordinate),
        ] where !range.contains(value) {
            fail("\(path).clip.\(name)", "\(label): the clip's \(name) is \(range.lowerBound)...\(range.upperBound), not \(value)")
            clipOK = false
        }
        checkWayKeys(
            way.out, label: label, what: "out", at: "\(path).out", clip: clipOK ? clip : nil, leaving: true,
            tucked: way.tucked, inSight: way.sight, toward: toward)
        if let into = way.into {
            checkWayKeys(
                into, label: label, what: "into", at: "\(path).into", clip: clipOK ? clip : nil, leaving: false,
                tucked: way.tucked, inSight: way.sight, toward: toward)
        }
    }

    /// `leaving`: the first key is outside the clip and the last is at the place's point (`out`); else the first is at
    /// the point and the last is outside the clip (`into`). `tucked`: the klump is under his cap, so only his box must
    /// be outside the clip there.
    /// `inSight`: the way stays in sight, so its far key is not held outside the clip, and lies at `toward`'s point
    /// when that is known.
    mutating func checkWayKeys(
        _ keys: [WayKey], label: String, what: String, at path: String, clip: WayClip?, leaving: Bool,
        tucked: Bool, inSight: Bool = false, toward: ((dx: Int, dy: Int), String)? = nil
    ) {
        guard let first = keys.first, let last = keys.last else {
            fail(path, "\(label): \(what) needs at least one key")
            return
        }
        let grid = SceneGrid.manScale
        if first.t != 0 { fail("\(path)[0].t", "\(label): the first key of \(what) is at t 0, not \(first.t)") }
        let atPoint = leaving ? last : first
        if atPoint.dx != 0 || atPoint.dy != 0 {
            fail(
                "\(path)[\(leaving ? keys.count - 1 : 0)]",
                "\(label): the \(leaving ? "last" : "first") key of \(what) is at the place's point, dx 0 and dy 0, not \(atPoint.dx), \(atPoint.dy)")
        }
        if !(last.t <= SceneDocReader.Caps.waySeconds) {
            fail("\(path)[\(keys.count - 1)].t", "\(label): \(what) takes at most \(Int(SceneDocReader.Caps.waySeconds)) s, not \(last.t)")
        }
        // Every key on the scene first, so nothing below reckons on a number that overflows.
        let reach = -SceneDocReader.Caps.coordinate...SceneDocReader.Caps.coordinate
        for (k, key) in keys.enumerated() where !reach.contains(key.dx) || !reach.contains(key.dy) {
            fail("\(path)[\(k)]", "\(label): dx and dy are \(reach.lowerBound)...\(reach.upperBound), not \(key.dx), \(key.dy)")
            return
        }
        for (k, key) in keys.enumerated() {
            let at = "\(path)[\(k)]"
            if !key.t.isFinite || key.t < 0 {
                fail("\(at).t", "\(label): t is a number of seconds from 0, not \(key.t)")
                continue
            }
            if abs(key.t * 24 - (key.t * 24).rounded()) > 1e-6 {
                fail("\(at).t", "\(label): t \(key.t) is not a whole number of ticks, 24 a second")
            }
            if key.dx % grid != 0 || key.dy % grid != 0 {
                fail(at, "\(label): dx \(key.dx) and dy \(key.dy) are off the man's grid; keys lie on whole multiples of \(grid)")
            }
            if !(0...1).contains(key.open) {
                fail("\(at).open", "\(label): open is 0...1, not \(key.open)")
            }
            if k > 0 {
                let before = keys[k - 1]
                if key.t <= before.t {
                    fail("\(at).t", "\(label): \(key.t) after \(before.t): keys go up in t")
                } else {
                    let ticks = (key.t - before.t) * 24
                    let moved = hypot(Double(key.dx - before.dx), Double(key.dy - before.dy))
                    if before.t.isFinite, ticks.rounded() >= 1, moved / ticks.rounded() > Self.wayStep + 1e-6 {
                        fail(
                            at,
                            "\(label): he moves \(moved) pt in \(Int(ticks.rounded())) ticks, more than \(Int(Self.wayStep)) pt a tick")
                    }
                }
            }
        }
        let far = leaving ? first : last
        if inSight {
            if let (point, other) = toward, far.dx != point.dx || far.dy != point.dy {
                fail(
                    "\(path)[\(leaving ? 0 : keys.count - 1)]",
                    "\(label): the \(leaving ? "first" : "last") key of \(what) in sight is at the other place's point, \(other)'s, dx \(point.dx) and dy \(point.dy), not \(far.dx), \(far.dy)")
            }
        } else if let clip {
            let outside = far
            if Self.manBoxOverlaps(outside, clip, klump: !tucked) {
                fail(
                    "\(path)[\(leaving ? 0 : keys.count - 1)]",
                    "\(label): the \(leaving ? "first" : "last") key of \(what) leaves him\(tucked ? "" : " or the klump on his cap") inside the clip; he starts out of sight")
            }
        }
    }

    /// Whether his box at a key, grown `wayKlumpRise` pt up for the klump on his cap unless `klump` is false (a tucked
    /// way has it under the cap), touches the clip. His box is `ManSprites.pointSize` with its left edge at `dx` and
    /// its bottom row just above `dy`, his feet's row (the director puts him at `feetRow - height`); the clip is the
    /// half-open rectangle `x ..< x + width`.
    static func manBoxOverlaps(_ key: WayKey, _ clip: WayClip, klump: Bool = true) -> Bool {
        let left = key.dx, right = key.dx + ManSprites.pointSize.width
        let top = key.dy - ManSprites.pointSize.height - (klump ? wayKlumpRise : 0), bottom = key.dy
        return left < clip.x + clip.width && right > clip.x && top < clip.y + clip.height && bottom > clip.y
    }

    /// Whether a track's keys are in order inside its loop, so their spans can be measured.
    mutating func checkTrack(_ name: String, _ track: Track) -> Bool {
        let base = "tracks.\(name)"
        var ordered = true
        if !(track.loop > 0 && track.loop <= Caps.trackLoop) {
            fail("\(base).loop", "a loop is more than 0 and at most \(Int(Caps.trackLoop)) s, not \(track.loop)")
            ordered = false
        }
        if track.keys.isEmpty { fail("\(base).keys", "a track needs at least one key") }
        for (k, trackKey) in track.keys.enumerated() {
            let path = "\(base).keys[\(k)]"
            if !(trackKey.t >= 0 && trackKey.t < track.loop) {
                fail("\(path).t", "t \(trackKey.t) is outside its loop, 0..<\(track.loop)")
                ordered = false
            } else if k > 0, trackKey.t <= track.keys[k - 1].t {
                fail("\(path).t", "\(trackKey.t) after \(track.keys[k - 1].t): keys go up in t")
                ordered = false
            }
            checkPlace(trackKey.place, at: "\(path).place")
        }
        return ordered
    }

    mutating func checkTracks() {
        // Tracks that move something: an item, or the man on a script step's ride, any of a step's list.
        let items = Set(doc.layers.flatMap(\.items).compactMap(\.track))
        let rides = Set(doc.scripts.values.flatMap(\.steps).flatMap(\.rides))
        let routine = Set(doc.routine.compactMap(\.track))
        // The poses of the steps that ride each track, in the order of the scripts' names: the pose in charge at a
        // ride's key until a key names one.
        var riders: [String: [ManPose]] = [:]
        for (_, script) in sortedByName(doc.scripts) {
            for step in script.steps {
                guard let pose = step.pose else { continue }
                for ride in step.rides where !(riders[ride] ?? []).contains(pose) { riders[ride, default: []].append(pose) }
            }
        }
        for (name, track) in sortedByName(doc.tracks) {
            let ordered = checkTrack(name, track)
            checkKeys(
                name, track, ridden: rides.contains(name), moved: items.contains(name), routine: routine.contains(name),
                riders: riders[name] ?? [])
            if ordered && rides.contains(name) {
                checkRideTicks(name, track)
                checkAirSeconds(name, track)
            }
            if ordered && (items.contains(name) || rides.contains(name)) {
                checkTrackMotion(name, track, ride: rides.contains(name))
            }
        }
    }

    /// A track's rigidity, and a key's frame, offset, cut and script. Rigidity, an offset and a cut are a ride's, a
    /// rigid track takes no cut, and a cut shows a new drawing, so it names a pose or a frame; a script is the
    /// routine's, one without schedules. A routine key holds a frame of the pose it names; a ride's key may name a frame alone, of the
    /// pose a key before it named or, before any key names one, of the pose of every step that rides the track
    /// (`riders`).
    mutating func checkKeys(
        _ name: String, _ track: Track, ridden: Bool, moved: Bool, routine: Bool, riders: [ManPose]
    ) {
        let base = "tracks.\(name)"
        let user = moved ? "moves an item" : "is the routine's"
        if track.rigid && (moved || routine) {
            fail("\(base).rigid", "a rigid track keeps a ride's shape, and track \(name) \(user)")
        }
        var pose: ManPose?
        for (k, key) in track.keys.enumerated() {
            let path = "\(base).keys[\(k)]"
            pose = key.pose ?? pose
            if let frame = key.frame {
                if key.pose == nil && routine {
                    fail("\(path).frame", "a routine's key holds a frame of the pose it names, and this one names no pose")
                } else if pose == nil && ridden && !riders.isEmpty {
                    for rider in riders { checkFrame(frame, of: rider, at: "\(path).frame", "a key of a ride in its step's pose") }
                } else {
                    checkFrame(frame, of: pose, at: "\(path).frame", "a key")
                }
            }
            if let by = key.by {
                for (axis, value) in [("dx", by.dx), ("dy", by.dy)] where !TrackOffset.range.contains(value) {
                    fail("\(path).by.\(axis)", "an offset's \(axis) is −64...64 scene pixels, not \(value)")
                }
                if moved || routine {
                    fail("\(path).by", "an offset moves him on a ride, and track \(name) \(user)")
                }
            }
            if key.jump {
                if track.rigid {
                    fail("\(path).jump", "a rigid track keeps its shape from its first key, and a cut would break it")
                } else if moved || routine {
                    fail("\(path).jump", "a cut puts him somewhere on a ride, and track \(name) \(user)")
                } else if ridden && key.pose == nil && key.frame == nil {
                    fail("\(path).jump", "only a new drawing jumps: a key that cuts names a pose or a frame")
                }
            }
            if key.lift != 0 {
                if !(0...Caps.airHeight).contains(key.lift) {
                    fail("\(path).lift", "a height in the air is 0...\(Int(Caps.airHeight)) scene pixels, not \(key.lift)")
                } else if moved || routine {
                    fail("\(path).lift", "a height lifts him on a rigid ride, and track \(name) \(user)")
                } else if ridden && !track.rigid {
                    fail("\(path).lift", "a height lifts him on a rigid ride, and track \(name) is not rigid")
                } else if ridden && (k == 0 || k == track.keys.count - 1) {
                    fail("\(path).lift", "a ride begins and ends on the ground: its first and its last key have no height")
                }
            }
            if let script = key.script {
                if ridden || moved {
                    fail(
                        "\(path).script",
                        "a key starts a script on the routine's track only, and track \(name) "
                            + (ridden ? "is ridden" : "moves an item"))
                } else if let named = doc.scripts[script] {
                    if SceneScript.signalled.contains(script) {
                        fail("\(path).script", "\(script) runs from the signals; a key cannot start it")
                    } else if named.starts != nil {
                        fail("\(path).script", "\(script) starts on a tenth; a key starts a script that names none")
                    } else if !named.schedules.isEmpty {
                        fail("\(path).script", "\(script) is started by its schedules; a key starts a script that names none")
                    }
                } else {
                    fail("\(path).script", "no script \"\(script)\"")
                }
            }
        }
    }

    /// A held frame: one of the frames of `pose` in his sheet, or, while no pose is known, at least 0.
    mutating func checkFrame(_ frame: Int, of pose: ManPose?, at path: String, _ owner: String) {
        guard let pose else {
            if frame < 0 { fail(path, "a frame is 0 or more, not \(frame)") }
            return
        }
        let count = ManSprites.frames(pose).count
        if !(0..<max(count, 1)).contains(frame) {
            fail(path, "\(owner) holds a frame of \(pose.rawValue), 0...\(max(count, 1) - 1), not \(frame)")
        }
    }

    /// Every key of a ride is on a tick, so a cut lands on one: t × 24 a whole number.
    mutating func checkRideTicks(_ name: String, _ track: Track) {
        let ticks = Double(FrameSchedule.ticksPerSecond)
        for (k, key) in track.keys.enumerated() where abs(key.t * ticks - (key.t * ticks).rounded()) > 1e-6 {
            fail("tracks.\(name).keys[\(k)].t", "a ride's key is on a tick, a whole number of 1/24 s, not \(key.t)")
        }
    }

    /// A ride keeps him in the air at most `airSeconds` at a time: from the last key on the ground before a key with a
    /// height to the first on the ground after it.
    mutating func checkAirSeconds(_ name: String, _ track: Track) {
        var k = 0
        var landed: Int?
        while k < track.keys.count {
            guard track.keys[k].lift != 0, k > 0 else {
                k += 1
                continue
            }
            let up = k
            // He stands on the ground at least a tick between two flights: the tick he lands on is still the ride's
            // (`Director.inTheAir`), so flights joined at one key would hold off the alarm for longer than a flight.
            if let l = landed, track.keys[up - 1].t - track.keys[l].t < 1.0 / 24 - 1e-9 {
                fail(
                    "tracks.\(name).keys[\(up)].lift",
                    "he leaves the ground at \(track.keys[up - 1].t) s, the moment he lands: stand him on it a tick "
                        + "at least between two flights")
            }
            while k < track.keys.count && track.keys[k].lift != 0 { k += 1 }
            guard k < track.keys.count else { return }
            landed = k
            let seconds = track.keys[k].t - track.keys[up - 1].t
            if seconds > Caps.airSeconds + 1e-9 {
                fail(
                    "tracks.\(name).keys[\(up)].lift",
                    "he is in the air from \(track.keys[up - 1].t) s to \(track.keys[k].t) s, more than "
                        + "\(Int(Caps.airSeconds)) s at a time")
            }
        }
    }

    /// A track that moves an item keeps to one edge of the window, so its distances do not follow the
    /// window's width, and moves at most `trackSpeed` scene pixels a second between keys, its wrap included, a key's
    /// offset counted with its place. On a ride a key that cuts is exempt from the span before it, which it holds,
    /// and the ride begins at its first key's place, so an offset there cuts or moves him no more than a pixel.
    /// Where a ride has him in the air (`TrackKey.lift` at either end of a span), the ground under him still moves at
    /// most `trackSpeed`, while his height and his drawn row (the ground raised by it) change by at most `airStep` a
    /// tick. Only a take-off, a span of one tick from no height to a height, where he leaves an edge, may change the
    /// ground's level, and only down (the ground falls away under him), his drawn row then held to `airStep`; a landing
    /// never does, and the ground falls at take-offs by at most `airHeight` in all, so no track glides down a stair.
    mutating func checkTrackMotion(_ name: String, _ track: Track, ride: Bool) {
        let base = "tracks.\(name)"
        let anchors = track.keys.map { doc.places[$0.place] }
        guard let first = anchors.first, let first, anchors.allSatisfy({ $0 != nil }) else { return }
        if let k = anchors.firstIndex(where: { $0!.fromRight != first.fromRight }) {
            let side = { (anchor: Anchor) in anchor.fromRight ? "right" : "left" }
            fail(
                "\(base).keys[\(k)].place",
                "\(track.keys[k].place) counts from the \(side(anchors[k]!)) edge and \(track.keys[0].place) from the "
                    + "\(side(first)): the distance between them would follow the window's width")
            return
        }
        // Each key's spot on screen up to the window's width: x to the right, y up.
        let spots = zip(track.keys, anchors).map { key, anchor in
            (x: (anchor!.fromRight ? -anchor!.x : anchor!.x) + (key.by?.dx ?? 0), y: anchor!.y + (key.by?.dy ?? 0))
        }
        if ride, let by = track.keys[0].by, !track.keys[0].jump, max(abs(by.dx), abs(by.dy)) > SceneGrid.manScale {
            fail(
                "\(base).keys[0].by",
                "a ride begins at its first key's place; an offset of (\(by.dx), \(by.dy)) there would put him elsewhere "
                    + "without a cut")
        }
        guard track.keys.count > 1 else { return }
        // How far the ground has fallen away at take-offs so far, and whether that has been refused.
        var dropped = 0.0, overDropped = false
        for i in track.keys.indices {
            let j = (i + 1) % track.keys.count
            if ride && track.keys[j].jump { continue }
            let seconds = j > i ? track.keys[j].t - track.keys[i].t : track.loop - track.keys[i].t + track.keys[j].t
            let a = spots[i]
            let b = spots[j]
            let across = abs(Double(b.x) - Double(a.x)), down = abs(Double(b.y) - Double(a.y))
            // A hair over the span, as M7 allows: k/24 − j/24 in doubles often falls just short of the ticks between.
            let reach = Caps.trackSpeed * seconds + 1e-9
            let (from, to) = (track.keys[i].lift, track.keys[j].lift)
            guard from != 0 || to != 0 else {
                let pixels = max(across, down)
                if pixels > reach {
                    fail(
                        "\(base).keys[\(j)]",
                        "moves \(pixels) scene pixels in \(seconds) s, more than \(Int(Caps.trackSpeed)) a second")
                }
                continue
            }
            let ticks = seconds * Double(FrameSchedule.ticksPerSecond)
            let fall = Caps.airStep * ticks + 1e-9
            let edge = from == 0 && to != 0 && abs(ticks - 1) < 1e-6
            let drawn = abs(Double(b.y) + to - Double(a.y) - from)
            let rise = Double(b.y) - Double(a.y)
            if edge && -rise > reach { dropped += -rise }
            let problem: String?
            if across > reach || (edge ? rise > reach : down > reach) {
                problem =
                    "the ground under him moves \(edge ? max(across, rise) : max(across, down)) scene pixels in \(seconds) s, "
                    + "more than \(Int(Caps.trackSpeed)) a second"
                    + (across > reach ? "" : "; its level changes only on the tick he leaves an edge, and only down")
            } else if edge && dropped > Caps.airHeight && !overDropped {
                overDropped = true
                problem =
                    "the ground falls away under him by \(dropped) scene pixels in all where he leaves edges, more than "
                    + "\(Int(Caps.airHeight)) in a track"
            } else if !edge && abs(to - from) > fall {
                problem = "his height changes by \(abs(to - from)) scene pixels in \(seconds) s, more than \(Int(Caps.airStep)) a tick"
            } else if drawn > fall {
                problem = "his drawn row moves \(drawn) scene pixels in \(seconds) s, more than \(Int(Caps.airStep)) a tick"
            } else {
                problem = nil
            }
            if let problem { fail("\(base).keys[\(j)]", problem) }
        }
    }

    // MARK: Schedules, the routine, the alarm and the scripts

    var scheduleKinds: Set<String> { Set(doc.schedules.map(\.kind)) }

    mutating func checkSchedules() {
        var kinds = Set<String>()
        var counted: [SlotSchedule] = []
        var activities: [SlotSchedule] = []
        var quiets: [SlotSchedule] = []
        for (k, schedule) in doc.schedules.enumerated() {
            let base = "schedules[\(k)]"
            let before = errors.count
            if schedule.kind.isEmpty {
                fail("\(base).kind", "a schedule needs a kind")
            } else if !kinds.insert(schedule.kind).inserted {
                fail("\(base).kind", "\"\(schedule.kind)\" is already a schedule's kind")
            }
            if !Caps.salt.contains(schedule.salt) {
                fail("\(base).salt", "a salt is 0...\(Caps.salt.upperBound), not \(schedule.salt)")
            }
            if !Caps.slotSeconds.contains(schedule.slotSeconds) {
                fail("\(base).slotSeconds", "a slot is a second to a year, not \(schedule.slotSeconds) s")
            } else if !(schedule.seconds > 0 && schedule.seconds <= schedule.slotSeconds) {
                fail("\(base).seconds", "an event lasts more than 0 s and at most its slot, not \(schedule.seconds) s")
            }
            if !(0...1).contains(schedule.chance) { fail("\(base).chance", "a chance is 0...1, not \(schedule.chance)") }
            for (m, month) in (schedule.when.months ?? []).enumerated() where !(1...12).contains(month) {
                fail("\(base).when.months[\(m)]", "a month is 1...12, not \(month)")
            }
            let isStorm = (schedule.when.windAtLeast ?? 0) >= Caps.stormWind
            if schedule.quiet {
                checkQuiet(schedule, at: "\(base).quiet")
                if errors.count == before { quiets.append(schedule) }
            } else if schedule.activity {
                // The man's own: a script of his starts it, and nothing is drawn by its event, which would make it
                // a sky event.
                let started = doc.scripts.contains {
                    !SceneScript.signalled.contains($0.key) && $0.value.schedules.contains(schedule.kind)
                }
                let drawn = doc.layers.flatMap(\.items).contains { $0.schedule == schedule.kind }
                if !started {
                    fail("\(base).activity", "the man's activity \"\(schedule.kind)\" starts a script of his; no script names it")
                } else if drawn {
                    fail("\(base).activity", "an item is drawn by \"\(schedule.kind)\"'s event, so it is a sky event, not the man's activity")
                }
                if errors.count == before { activities.append(schedule) }
            } else if errors.count == before && !isStorm {
                counted.append(schedule)
            }
        }
        let calm = SkyEvents.liveliness(quiets)
        if calm > Caps.quiet {
            fail(
                "schedules",
                String(
                    format: "the theme's quiet things are up %.1f %% of the time, at most %.0f %%", calm * 100,
                    Caps.quiet * 100))
        }
        let own = SkyEvents.liveliness(activities)
        if own > Caps.activities {
            fail(
                "schedules",
                String(
                    format: "the man's activities are up %.1f %% of the time, at most %.0f %%", own * 100,
                    Caps.activities * 100))
        }
        let share = SkyEvents.liveliness(counted)
        if share > Caps.liveliness {
            fail(
                "schedules",
                String(
                    format: "the theme's events are up %.1f %% of the time, at most %.0f %%", share * 100,
                    Caps.liveliness * 100))
        }
    }

    /// A quiet schedule draws small still things: no script of his names it, none of the man's activity, and at least
    /// one item is drawn by it, each in a sprites layer without a track, not with the man, and with flipbooks of at most
    /// 32 x 32; and its kind is none of the engine's own events.
    /// The items' own faults are the items' to report.
    mutating func checkQuiet(_ schedule: SlotSchedule, at path: String) {
        if schedule.activity {
            fail(path, "a schedule is the man's activity or a quiet thing, not both")
            return
        }
        if SkyEvents.engineKinds.contains(schedule.kind) {
            fail(path, "\"\(schedule.kind)\" is an event the engine draws, so it is a sky event, not a quiet thing")
            return
        }
        if doc.scripts.contains(where: { !SceneScript.signalled.contains($0.key) && $0.value.schedules.contains(schedule.kind) }) {
            fail(path, "the quiet schedule \"\(schedule.kind)\" starts nothing; no script names it")
            return
        }
        var drawn = false
        for (l, layer) in doc.layers.enumerated() {
            for (i, item) in layer.items.enumerated() where item.schedule == schedule.kind {
                drawn = true
                let at = "layers[\(l)].items[\(i)]"
                let side = Caps.quietSide
                if layer.kind != .sprites {
                    fail(at, "a quiet schedule draws small still things: an item of it is in a sprites layer")
                    continue
                }
                if item.track != nil || item.followsMan || item.byMan {
                    fail(at, "a quiet schedule draws small still things: an item of it stands still, on no track and not with the man")
                    continue
                }
                let names = (item.sprite.map { [$0] } ?? []) + (item.variants?.sprites ?? [])
                for name in names {
                    if let book = doc.sprites[name], book.width > side || book.height > side {
                        fail(
                            at,
                            "a quiet schedule draws small still things: flipbook \"\(name)\" is \(book.width) × \(book.height), at most \(side) × \(side)"
                        )
                        break
                    }
                }
            }
        }
        if !drawn { fail(path, "the quiet schedule \"\(schedule.kind)\" draws something; no item is drawn by it") }
    }

    /// Its atoms: each one the reader knows, and an `at:<place>` naming a place, where `places` allows it (an item's
    /// or an engine layer's condition, not the routine's, which says where he goes). `laid:` only where `laid` allows
    /// it: an engine layer is drawn without what the director has laid out.
    mutating func checkCondition(_ condition: StateCondition, at path: String, places: Bool = true, laid: Bool = true) {
        for (k, atom) in condition.all.enumerated() {
            guard let (parsed, _) = StateCondition.parse(atom) else {
                let flags = StateCondition.flags.sorted().joined(separator: ", ")
                fail(
                    "\(path).all[\(k)]",
                    "\"\(atom)\" is not an atom: \(flags), windAtLeast:<m/s> or windBelow:<m/s> (0...60), "
                        + "at:<place>, by:<place>, tenths:<0...10> or laid:<0...10>, each perhaps after not-")
                continue
            }
            if !laid, case .laid = parsed {
                fail("\(path).all[\(k)]", "an engine layer cannot ask what is laid out (\(atom)); an item can")
            }
            let asked: String? = {
                switch parsed {
                case .at(let place), .by(let place): return place
                default: return nil
                }
            }()
            if let place = asked {
                if !places {
                    fail("\(path).all[\(k)]", "the routine says where he goes; it cannot ask where he stands (\(atom))")
                } else if doc.places[place] == nil {
                    fail("\(path).all[\(k)]", "no place \"\(place)\"")
                }
            }
        }
    }

    mutating func checkRoutine() {
        for (k, entry) in doc.routine.enumerated() {
            let base = "routine[\(k)]"
            checkCondition(entry.when, at: "\(base).when", places: false)
            if (entry.place == nil) == (entry.track == nil) { fail(base, "an entry names a place or a track, one of them") }
            if let place = entry.place { checkPlace(place, at: "\(base).place") }
            if let track = entry.track, doc.tracks[track] == nil { fail("\(base).track", "no track \"\(track)\"") }
        }
    }

    mutating func checkAlarm() {
        checkPlace(doc.alarm.place, at: "alarm.place")
        if let index = doc.layers.firstIndex(where: { $0.name == doc.alarm.beamLayer }) {
            let layer = doc.layers[index]
            if layer.kind != .beam && !isStandIn(layer: index) {
                fail("alarm.beamLayer", "layer \(layer.name) is a \(layer.kind.rawValue) layer, not a beam")
            }
        } else {
            fail("alarm.beamLayer", "no layer \"\(doc.alarm.beamLayer)\"")
        }
    }

    /// The tea place and the conjuring place are places, and the garden two of them: left then right, counted from the
    /// same edge so the length between them holds in every window, and no longer and no steeper than its sprite has
    /// room for. That he can walk to his tea and to where he conjures is the graph's rule (`checkTheMansGraph`).
    mutating func checkSpots() {
        guard let spots = doc.spots else { return }
        for (path, place) in spots.stoodAt { if let place { checkPlace(place, at: path) } }
        checkRail(spots)
        // A list decoding refused for its length was read as empty, and has its error.
        guard let garden = spots.garden, !reported.contains("spots.garden") else { return }
        guard garden.count == 2 else {
            fail("spots.garden", "a garden has two ends, left then right, not \(garden.count)")
            return
        }
        for (k, end) in garden.enumerated() { checkPlace(end, at: "spots.garden[\(k)]") }
        let (left, right) = (garden[0], garden[1])
        if left == right {
            fail("spots.garden", "a garden runs between two places, not \"\(left)\" twice")
            return
        }
        guard let a = doc.places[left], let b = doc.places[right] else { return }
        // An end outside the coordinates has its place's error, and its x may be any number an Int holds: the
        // length between two such is not worked out, since their difference can be more than an Int holds.
        let reach = -Caps.coordinate...Caps.coordinate
        guard reach.contains(a.x), reach.contains(b.x) else { return }
        if a.fromRight != b.fromRight {
            fail("spots.garden", "a garden's ends count from the same edge, and \(left) and \(right) do not")
            return
        }
        // Counted from the right edge, the end with the smaller x is the one further right.
        let length = a.fromRight ? a.x - b.x : b.x - a.x
        if length <= 0 {
            fail("spots.garden", "a garden's ends are left then right, and \(right) is not right of \(left)")
        } else if length > Spots.gardenLength {
            fail(
                "spots.garden",
                "a garden is at most \(Spots.gardenLength) scene pixels long, and \(left) to \(right) is \(length)")
        } else if reach.contains(a.y), reach.contains(b.y), abs(a.y - b.y) > Spots.gardenRise {
            // An end whose y is outside the coordinates has its place's error, as one whose x is.
            fail(
                "spots.garden",
                "a garden's ends stand at most \(Spots.gardenRise) scene pixels apart in height, and \(left) to "
                    + "\(right) is \(abs(a.y - b.y))")
        }
    }

    /// The heights his frames are drawn for: a rail needs the tea rail's and the table's, the pose `gaze` anywhere
    /// needs the stars' rail's, and a height given when nothing needs it is held to its value all the same. Run apart
    /// from `checkSpots`, which has nothing to do for a doc with no `spots`.
    mutating func checkReach() {
        let spots = doc.spots
        let gazes =
            doc.alarm.pose == .gaze
            || doc.routine.contains { $0.pose == .gaze }
            || doc.tracks.values.contains { $0.keys.contains { $0.pose == .gaze } }
            || doc.scripts.values.contains { $0.steps.contains { $0.pose == .gaze } }
            || doc.paths.contains { edge in
                [edge.ways?.from, edge.ways?.to].contains { way in
                    guard let way else { return false }
                    return (way.out + (way.into ?? [])).contains { $0.pose == .gaze }
                }
            }
        func hold(_ given: Int?, _ key: String, to want: Int, needed: Bool, what: String, need: String) {
            if let given {
                if given != want { fail("spots.\(key)", "his frames are drawn for \(what) \(want) tall, and this one is \(given)") }
            } else if needed {
                fail("spots.\(key)", need)
            }
        }
        let railed = spots?.rail != nil
        hold(
            spots?.railTall, "railTall", to: ManReach.teaRail, needed: railed, what: "a rail",
            need: "a rail needs its height: railTall, \(ManReach.teaRail)")
        hold(
            spots?.tableTall, "tableTall", to: ManReach.teaTable, needed: railed, what: "a table",
            need: "a rail needs its table's height: tableTall, \(ManReach.teaTable)")
        hold(
            spots?.gazeTall, "gazeTall", to: ManReach.starRail, needed: gazes, what: "the stars' rail",
            need: "a pose gaze needs its rail's height: gazeTall, \(ManReach.starRail)")
    }

    /// The rail: 1...3 spots, each a distinct place he can walk to from the tea place without a door or a hidden
    /// edge, since he carries his mug there. A list that was too long has its error and is read as empty.
    private mutating func checkRail(_ spots: Spots) {
        guard let rail = spots.rail, !reported.contains("spots.rail") else { return }
        guard let tea = spots.tea else {
            fail("spots.rail", "a rail stands at the tea place, and spots.tea names none")
            return
        }
        if rail.isEmpty {
            fail("spots.rail", "a rail has 1...\(Spots.railSpots) spots, not none")
            return
        }
        let walked = reached(from: tea) { $0.kind == .walk }
        let before = errors.count
        var seen = Set<String>()
        for (k, spot) in rail.enumerated() {
            if !seen.insert(spot.place).inserted {
                fail("spots.rail", "a rail's spots are distinct places, and \"\(spot.place)\" is twice")
            } else if doc.places[spot.place] != nil, doc.places[tea] != nil, !walked.contains(spot.place) {
                fail(
                    "spots.rail[\(k)].place",
                    "the rail spot \"\(spot.place)\" is not joined to the tea place \"\(tea)\" by walk edges alone; "
                        + "he carries his mug there, and a door or a hidden edge would take it out of his hand")
            }
        }
        // The floor is closed only if the spots that make it are sound.
        if errors.count == before, doc.places[tea] != nil { checkFloor(walked) }
    }

    /// The floor of the rail, the places he walks between with his mug in hand, is left only by a door or a hidden
    /// edge: nothing else the theme sends him to stands him there, and the way off it has poses that hold the mug.
    private mutating func checkFloor(_ floor: Set<String>) {
        func hold(_ place: String?, at path: String) {
            guard let place, floor.contains(place) else { return }
            fail(
                path,
                "\"\(place)\" is on the floor of the tea's rail, where he still has his mug; only a door or a hidden "
                    + "edge takes it out of sight, so nothing else may stand him there")
        }
        var tracks = Set<String>()
        func holdTrack(_ name: String) {
            guard let track = doc.tracks[name], tracks.insert(name).inserted else { return }
            for (i, key) in track.keys.enumerated() { hold(key.place, at: "tracks.\(name).keys[\(i)].place") }
        }
        for (k, entry) in doc.routine.enumerated() {
            hold(entry.place, at: "routine[\(k)].place")
            if let name = entry.track { holdTrack(name) }
        }
        for (name, script) in sortedByName(doc.scripts) {
            for (k, step) in script.steps.enumerated() {
                hold(step.place, at: "scripts.\(name).steps[\(k)].place")
                for ride in step.rides { holdTrack(ride) }
            }
        }
        hold(doc.alarm.place, at: "alarm.place")
        hold(doc.spots?.conjure, at: "spots.conjure")
        for (k, end) in (doc.spots?.garden ?? []).enumerated() { hold(end, at: "spots.garden[\(k)]") }

        for (k, edge) in doc.paths.enumerated() where edge.kind != .walk {
            let fromOn = floor.contains(edge.from), toOn = floor.contains(edge.to)
            if edge.kind == .script, fromOn || toOn {
                // A passage keeps him in sight, and its steps' poses are its own: the mug would go out of his hand
                // in the open.
                let on = fromOn ? "its foot \"\(edge.from)\"" : "its nest \"\(edge.to)\""
                fail(
                    "paths[\(k)]",
                    "the way into \"\(edge.to)\" has \(on) on the floor of the tea's rail, where he still has his mug; "
                        + "a passage keeps him in sight, so both its ends must be off the rail")
                continue
            }
            guard fromOn != toOn else { continue }
            let (end, way) = fromOn ? ("from", edge.ways?.from) : ("to", edge.ways?.to)
            guard let way, let bad = (way.out + (way.into ?? [])).first(where: { !ManPose.carriesTheMug.contains($0.pose) }) else { continue }
            fail(
                "paths[\(k)].ways.\(end)",
                "he leaves his tea's rail by this way with his mug, and \(bad.pose.rawValue) has none: walk, turn, stand or run")
        }
    }

    /// The places reached from `start` over the paths `follows` lets through, either way, `start` among them.
    private func reached(from start: String, over follows: (PathEdge) -> Bool) -> Set<String> {
        var neighbours: [String: [String]] = [:]
        for edge in doc.paths where follows(edge) {
            neighbours[edge.from, default: []].append(edge.to)
            neighbours[edge.to, default: []].append(edge.from)
        }
        var reached: Set<String> = [start]
        var queue = [start]
        while let place = queue.popLast() {
            for next in neighbours[place] ?? [] where reached.insert(next).inserted { queue.append(next) }
        }
        return reached
    }

    /// Each thing he may carry is a plate of the theme's that no layer's item draws, since it is drawn only in his
    /// hands, no larger than his overlay has room for held that way, gripped at a pixel of it; the plate it stands down
    /// as, if it names one, is a plate of the theme's no larger than that either.
    mutating func checkCarried() {
        let drawn = Set(doc.layers.flatMap(\.items).compactMap(\.plate))
        for (name, thing) in sortedByName(doc.carried) {
            let base = "carried.\(name)"
            let most = thing.held == .arms ? CarriedThing.armsMost : CarriedThing.ledMost
            /// Refused at `path` when `plate` is larger than a thing held this way may be.
            func checkSize(_ plate: Plate, named: String, at path: String) {
                guard plate.width > most.width || plate.height > most.height else { return }
                fail(
                    path,
                    "a thing \(thing.held == .arms ? "held in his arms" : "he leads") is at most \(most.width) × \(most.height) pt, "
                        + "and \"\(named)\" is \(plate.width) × \(plate.height)")
            }
            if let down = thing.down {
                if let plate = doc.plates[down] {
                    checkSize(plate, named: down, at: "\(base).down")
                } else {
                    fail("\(base).down", "no plate \"\(down)\"")
                }
            }
            guard let plate = doc.plates[thing.plate] else {
                fail("\(base).plate", "no plate \"\(thing.plate)\"")
                continue
            }
            if drawn.contains(thing.plate) {
                fail("\(base).plate", "a carried thing is drawn only in his hands, and a layer's item draws \"\(thing.plate)\"")
            }
            checkSize(plate, named: thing.plate, at: "\(base).plate")
            if thing.grip.count != 2 || !(0..<plate.width).contains(thing.grip[0]) || !(0..<plate.height).contains(thing.grip[1]) {
                fail("\(base).grip", "a grip is the x and y of a pixel of its plate, not \(thing.grip)")
            }
            if let when = thing.when { checkCondition(when, at: "\(base).when") }
            if let place = thing.setDown { checkPlace(place, at: "\(base).setDown") }
        }
    }

    /// A step that goes to `ScriptStep.carriedPlace` comes at or after a step that carries the theme's things, the
    /// first of which (`steps`, up to the step) chooses the run's thing; each it may choose has a set-down place.
    mutating func checkCarriedPlace(_ steps: ArraySlice<ScriptStep>, at path: String) {
        let word = "a step goes to \"\(ScriptStep.carriedPlace)\", where the thing it carries is set down"
        let names = steps.lazy.compactMap { step -> [String]? in
            if case .things(let names)? = step.carry { return names }
            return nil
        }.first
        guard let names else {
            fail(path, "\(word), only after a step that carries one")
            return
        }
        for name in names where doc.carried[name].map({ $0.setDown == nil }) == true {
            fail(path, "\(word), and \"\(name)\" has no setDown")
        }
    }

    mutating func checkScripts() {
        let ids = Set(doc.layers.flatMap(\.items).map(\.id))
        let kinds = scheduleKinds
        let keyed = Set(doc.tracks.values.flatMap(\.keys).compactMap(\.script))
        // A script the alarm names that is catch or grill is the alarm's to refuse, and is held here as either.
        let alarmed = doc.alarmScripts.subtracting(SceneScript.signalled)
        // A script a passage plays and the signals start is the passage's to refuse, and is held here as either.
        let passages = doc.passageScripts.subtracting(SceneScript.signalled)
        for (name, script) in sortedByName(doc.scripts) {
            let base = "scripts.\(name)"
            if script.steps.isEmpty { fail("\(base).steps", "a script needs at least one step") }
            for (k, step) in script.steps.enumerated() {
                let path = "\(base).steps[\(k)]"
                if !(step.seconds > 0 && step.seconds <= Caps.stepSeconds) {
                    fail("\(path).seconds", "a step lasts more than 0 and at most \(Int(Caps.stepSeconds)) s, not \(step.seconds)")
                }
                if step.place == ScriptStep.carriedPlace {
                    checkCarriedPlace(script.steps[...k], at: "\(path).place")
                } else if let place = step.place {
                    checkPlace(place, at: "\(path).place")
                }
                if let frame = step.frame {
                    if step.pose == nil {
                        fail("\(path).frame", "a step holds a frame of its pose, and this one names no pose")
                    } else {
                        checkFrame(frame, of: step.pose, at: "\(path).frame", "a step")
                    }
                }
                if step.hidden && step.place != nil {
                    fail("\(path).hidden", "a hidden step hides him where he stands and names no place to walk to unseen")
                } else if step.hidden && step.seconds > Caps.hiddenSeconds {
                    fail("\(path).hidden", "a hidden step lasts at most \(Int(Caps.hiddenSeconds)) s, not \(step.seconds)")
                }
                if let lift = step.lift {
                    for (key, points) in [("from", lift.from), ("to", lift.to)] where !(0...Caps.liftPoints).contains(points) {
                        fail("\(path).lift.\(key)", "a lift is 0...\(Caps.liftPoints) pt, not \(points)")
                    }
                    if step.place != nil {
                        fail("\(path).lift", "a lift raises him where he stands and names no place")
                    } else if step.hidden {
                        fail("\(path).lift", "a lift shows him rising and does not hide him")
                    }
                }
                // Each track of a list may be the one he rides, so each is held as a ride's: a step of one ride is
                // refused at `ride`, and one of a list at the track's place in it.
                for (i, ride) in step.rides.enumerated() {
                    let at = step.rides.count == 1 ? "\(path).ride" : "\(path).ride[\(i)]"
                    if let track = doc.tracks[ride] {
                        if track.keys.count < 2 {
                            fail(at, "a ride's track has at least two keys, and \(ride) has \(track.keys.count)")
                        } else if i > 0, let lead = doc.tracks[step.rides[0]], let a = lead.keys.first, let b = lead.keys.last,
                            let c = track.keys.first, let d = track.keys.last, abs((d.t - c.t) - (b.t - a.t)) > 1e-9
                        {
                            // What the ride shows is timed once for all the tracks of its list.
                            fail(
                                at,
                                "the tracks of a ride's list last as long as its first, \(step.rides[0]) \(b.t - a.t) s, "
                                    + "and \(ride) lasts \(d.t - c.t) s")
                        }
                        // A step never ends with him in the air: it lasts as long as the track that lifts him.
                        if track.keys.contains(where: { $0.lift != 0 }), let first = track.keys.first,
                            let last = track.keys.last, step.seconds < last.t - first.t - 1e-9
                        {
                            fail(
                                "\(path).seconds",
                                "a ride step lasts as long as its track \(ride) that has him in the air, "
                                    + "\(last.t - first.t) s, so that it never ends with him there; not \(step.seconds)")
                        }
                    } else {
                        fail(at, "no track \"\(ride)\"")
                    }
                }
                if !step.rides.isEmpty {
                    if step.place != nil {
                        fail("\(path).ride", "a ride starts at its track's first key and names no place")
                    } else if step.hidden {
                        fail("\(path).ride", "a ride shows him on the track and does not hide him")
                    } else if step.lift != nil {
                        fail("\(path).ride", "a ride keeps his feet on the track and lifts nobody")
                    }
                }
                // He carries on his way to a step's place and standing there; a ride has his feet on its track and a
                // hidden step has him out of sight.
                if step.carry != nil {
                    if !step.rides.isEmpty {
                        fail("\(path).carry", "a ride has him on its track in its own pose, with nothing to carry")
                    } else if step.hidden {
                        fail("\(path).carry", "a hidden step has him out of sight, with nothing to carry")
                    }
                }
                if case .things(let names) = step.carry {
                    if names.isEmpty { fail("\(path).carry", "a step carries the first of 1...\(Caps.carryNames) things, not none") }
                    for (i, name) in names.enumerated() where doc.carried[name] == nil {
                        fail("\(path).carry[\(i)]", "no carried thing \"\(name)\"")
                    }
                }
                for (list, items) in [("show", step.show), ("hide", step.hide)] {
                    for (i, id) in items.enumerated() where !ids.contains(id) {
                        fail("\(path).\(list)[\(i)]", "no item \"\(id)\"")
                    }
                }
            }
            if name != doc.send {
                for (k, step) in script.steps.enumerated() where step.send {
                    fail("\(base).steps[\(k)].send", "a step's send mark is for the script the doc names for the sending")
                }
            }
            if alarmed.contains(name) {
                // Started by the alarm alone: `checkAlarmScripts` holds it to that.
                continue
            }
            if passages.contains(name) {
                // Played by its passage alone, which is what starts it: `checkPassages` holds it to that.
                continue
            }
            for (k, step) in script.steps.enumerated() where step.alarm != nil {
                fail("\(base).steps[\(k)].alarm", "a step's alarm mark is for a script the alarm names")
            }
            if name == doc.send, !SceneScript.signalled.contains(name) {
                // Started by a swarm alone: `checkSendScript` holds it to that.
                continue
            }
            if SceneScript.signalled.contains(name) {
                if script.starts != nil {
                    fail("\(base).starts", "\(name) runs from the signals and takes no starts")
                }
                if !script.schedules.isEmpty {
                    fail("\(base).schedules", "\(name) runs from the signals and names no schedule")
                }
                if script.waits {
                    fail("\(base).waits", "\(name) runs from the signals and does not wait")
                }
            } else if let starts = script.starts {
                // A new tenth starts it, as it would the catch; a key naming it is the key's to report.
                if starts != SceneScript.startsOnATenth {
                    fail("\(base).starts", "a script starts on \"\(SceneScript.startsOnATenth)\", not \"\(starts)\"")
                }
                if !script.schedules.isEmpty {
                    fail("\(base).schedules", "a script that starts on a tenth names no schedule")
                }
            } else if script.schedules.isEmpty && keyed.contains(name) {
                // A key of the routine's track starts it.
            } else if !(1...4).contains(script.schedules.count) {
                fail(
                    "\(base).schedules",
                    "a script other than catch and grill names 1...4 schedules to start it, or a routine's key names it; "
                        + "not \(script.schedules.count)")
            } else {
                for (k, kind) in script.schedules.enumerated() where !kinds.contains(kind) {
                    fail("\(base).schedules[\(k)]", "no schedule of kind \"\(kind)\"")
                }
                // It lasts no longer than the shortest of its schedules' events, so the share of the time its events
                // take is the share it takes, and nothing it hides him for outlasts them.
                let total = script.steps.reduce(0) { $0 + ($1.seconds.isFinite ? max(0, $1.seconds) : 0) }
                let events = doc.schedules.filter { script.schedules.contains($0.kind) }.map(\.seconds)
                if let shortest = events.min(), total > shortest + 1e-6 {
                    fail(
                        "\(base).steps",
                        "a script its schedules start lasts at most its shortest event, \(shortest) s, not \(total) s")
                }
            }
        }
        // One script starts on a tenth: the catch, or one that says so. Each after the first by name is refused at
        // the script itself, since a catch has no starts to point at.
        let tenths = sortedByName(doc.scripts).map(\.name).filter { name in
            name == "catch"
                || !SceneScript.signalled.contains(name) && doc.scripts[name]?.starts == SceneScript.startsOnATenth
        }
        if let first = tenths.first {
            for later in tenths.dropFirst() {
                fail("scripts.\(later)", "one script starts on a tenth; \(first) and \(later) both do")
            }
        }
    }

    /// A script the alarm names (`AlarmSpec.asking`, `done`) is started by the alarm alone, plays at the alarm's place
    /// with its three marks in order, ends shortly, and is the only one that shows or hides what it does. Its own
    /// faults are refused at the alarm's key that names it, a step's at the step; a script both keys name is held once,
    /// at `asking`, and to the question's rule too.
    mutating func checkAlarmScripts() {
        let keyed = Set(doc.tracks.values.flatMap(\.keys).compactMap(\.script))
        let others = doc.scripts.filter { !doc.alarmScripts.contains($0.key) }.values
        for (key, name) in [("asking", doc.alarm.asking), ("done", doc.alarm.done)] {
            guard let name, !(key == "done" && name == doc.alarm.asking) else { continue }
            let at = "alarm.\(key)"
            guard let script = doc.scripts[name] else {
                fail(at, "no script \"\(name)\"")
                continue
            }
            if SceneScript.signalled.contains(name) {
                fail(at, "\(name) runs from the signals; the alarm's script is started by the alarm alone")
                continue
            }
            let base = "scripts.\(name)"
            if !script.schedules.isEmpty { fail(at, "\(name) is started by the alarm alone and names no schedule") }
            if script.starts != nil { fail(at, "\(name) is started by the alarm alone and does not start on a tenth") }
            if script.waits { fail(at, "\(name) is started by the alarm alone and does not wait") }
            if keyed.contains(name) { fail(at, "\(name) is started by the alarm alone; no key of a track names it") }

            for (k, step) in script.steps.enumerated() {
                let path = "\(base).steps[\(k)]"
                if let place = step.place, place != doc.alarm.place {
                    fail("\(path).place", "a step of the alarm's script stays at the alarm's place \(doc.alarm.place), not \(place)")
                } else if k == 0 && step.place == nil {
                    fail("\(path).place", "the alarm's script begins at the alarm's place \(doc.alarm.place), and its first step names none")
                }
                if step.hidden { fail("\(path).hidden", "the alarm's script keeps him in sight; no step is hidden") }
                if step.lift != nil { fail("\(path).lift", "the alarm's script keeps his feet at its place; no step lifts him") }
                if !step.rides.isEmpty { fail("\(path).ride", "the alarm's script keeps him at its place; no step rides") }
                if step.carry != nil { fail("\(path).carry", "the alarm's script needs his hands, and step \(k) carries") }
            }

            let count = { (mark: AlarmMark) in script.steps.filter { $0.alarm == mark }.count }
            let wrong = AlarmMark.allCases.filter { count($0) != 1 }
            if !wrong.isEmpty {
                let said = wrong.map { "\(count($0)) \($0.rawValue)" }.joined(separator: ", ")
                fail(at, "the alarm's script marks one step lit, one held and one back; \(name) has \(said)")
                continue
            }
            guard let marks = script.alarmMarks, marks.lit > 0 else {
                fail(at, "the alarm's script marks lit on a step after its first, held on a later one and back on a later one still")
                continue
            }
            if marks.back != script.steps.count - 1 {
                fail(at, "the step marked back is the alarm's script's last, its way out; \(name) has steps after it")
                continue
            }

            let back = script.steps[marks.back]
            let backPath = "\(base).steps[\(marks.back)]"
            if back.pose == nil { fail("\(backPath).pose", "the way back is in a pose of its own, and this step names none") }
            if !back.show.isEmpty { fail("\(backPath).show", "the way back shows nothing") }
            if !back.hide.isEmpty { fail("\(backPath).hide", "the way back hides nothing") }
            if back.seconds > Caps.alarmBack {
                fail("\(backPath).seconds", "the way back lasts at most \(Caps.alarmBack) s, not \(back.seconds)")
            }
            // The way back comes on top of the lit end: it has its own cap.
            let litEnd = script.steps[marks.lit..<marks.back].enumerated()
                .filter { $0.offset + marks.lit != marks.held }.reduce(0) { $0 + $1.element.seconds }
            if litEnd > Caps.alarmLitEnd + 1e-9 {
                fail(
                    "\(base).steps",
                    "the end after the lighting, from lit up to back without held, lasts at most \(Caps.alarmLitEnd) s, not \(litEnd)")
            }

            for (k, step) in script.steps.enumerated() {
                for (list, ids) in [("show", step.show), ("hide", step.hide)] {
                    for (i, id) in ids.enumerated() where others.contains(where: { other in
                        other.steps.contains { $0.show.contains(id) || $0.hide.contains(id) }
                    }) {
                        fail(
                            "\(base).steps[\(k)].\(list)[\(i)]",
                            "what the alarm's script shows and hides is its own, and another script shows or hides \"\(id)\"")
                    }
                }
                for (i, id) in step.show.enumerated() {
                    guard let item = doc.layers.lazy.flatMap(\.items).first(where: { $0.id == id }), item.runsItsCourse else {
                        continue
                    }
                    if k < marks.lit {
                        fail(
                            "\(base).steps[\(k)].show[\(i)]",
                            "a thing that runs its course is let go after the lighting; \"\(id)\" is shown before the step marked lit")
                    }
                    let round = script.steps[..<marks.back].reduce(0) { $0 + $1.seconds }
                    if key == "asking", let course = doc.courseLength(of: item), course > Double(Caps.aloft) * round + 1e-9 {
                        fail(
                            "\(base).steps[\(k)].show[\(i)]",
                            "a thing the question's script lets go is up for at most \(Caps.aloft) rounds of \(round) s, "
                                + "and \"\(id)\"'s course is \(course) s")
                    }
                }
            }
        }
    }

    /// The script the doc names for the sending (`SceneDoc.send`) is started by a swarm alone, where he stands at rest
    /// at its place, and frees his hands within the lead for the gesture made over its one marked step. Its own faults
    /// are refused at `send`, a step's at the step. Unlike the alarm's, the things it shows and hides may be another
    /// script's too: it sets by the very rod the cast takes up.
    mutating func checkSendScript() {
        guard let name = doc.send else { return }
        let at = "send"
        guard let script = doc.scripts[name] else {
            fail(at, "no script \"\(name)\"")
            return
        }
        if SceneScript.signalled.contains(name) {
            fail(at, "\(name) runs from the signals; the sending's script is started by a swarm alone")
            return
        }
        let keyed = Set(doc.tracks.values.flatMap(\.keys).compactMap(\.script))
        if !script.schedules.isEmpty { fail(at, "\(name) is started by a swarm alone and names no schedule") }
        if script.starts != nil { fail(at, "\(name) is started by a swarm alone and does not start on a tenth") }
        if script.waits { fail(at, "\(name) is started by a swarm alone and does not wait") }
        if keyed.contains(name) { fail(at, "\(name) is started by a swarm alone; no key of a track names it") }
        if doc.alarmScripts.contains(name) { fail(at, "\(name) is started by a swarm alone; the alarm does not name it") }
        if doc.passageScripts.contains(name) { fail(at, "\(name) is started by a swarm alone; no passage plays it") }

        let base = "scripts.\(name)"
        let place = script.steps.first?.place
        for (k, step) in script.steps.enumerated() {
            let path = "\(base).steps[\(k)]"
            if let place, step.place != place {
                fail("\(path).place", "every step of the sending's script names its place \(place), not \(step.place ?? "none")")
            } else if place == nil, k == 0 {
                fail("\(path).place", "the sending's script plays where he stands at its place, and its first step names none")
            }
            if step.hidden { fail("\(path).hidden", "the sending's script keeps him in sight; no step is hidden") }
            if step.lift != nil { fail("\(path).lift", "the sending's script keeps his feet at its place; no step lifts him") }
            if !step.rides.isEmpty { fail("\(path).ride", "the sending's script keeps him at its place; no step rides") }
            if step.carry != nil { fail("\(path).carry", "the sending's script frees his hands, and step \(k) carries") }
        }

        let marked = script.steps.indices.filter { script.steps[$0].send }
        guard marked.count == 1 else {
            fail(at, "the sending's script marks one step send; \(name) has \(marked.count)")
            return
        }
        let mark = marked[0]
        let path = "\(base).steps[\(mark)]"
        if mark == 0 {
            fail("\(path).send", "the step marked send follows the steps that free his hands, and is not the first")
        }
        let step = script.steps[mark]
        if step.pose != .stand {
            fail("\(path).pose", "the gesture is made standing: the step marked send is in pose stand, not \(step.pose?.rawValue ?? "none")")
        }
        let gesture = MomentPlayer.length(.send)
        if !(step.seconds >= gesture - 1e-9) {
            fail(
                "\(path).seconds",
                "the step marked send lasts at least the gesture, \(Self.number(gesture)) s, not \(Self.number(step.seconds)) s")
        }
        let before = script.steps[..<mark].reduce(0) { $0 + $1.seconds }
        if before > Caps.sendBefore + 1e-9 {
            fail(
                "\(base).steps",
                "the steps of \(name) before the one marked send last at most the lead, \(Caps.sendBefore) s, "
                    + "not \(Self.number(before)) s")
        }
    }

    // MARK: Layers and their items

    mutating func checkLayers() {
        var names = Set<String>()
        var ids = Set<String>()
        var men: [Int] = []
        for (i, layer) in doc.layers.enumerated() {
            let base = "layers[\(i)]"
            if layer.name.isEmpty {
                fail("\(base).name", "a layer needs a name")
            } else if !names.insert(layer.name).inserted {
                fail("\(base).name", "\"\(layer.name)\" is already a layer's name")
            }
            if isStandIn(layer: i) { continue }
            if layer.kind == .man { men.append(i) }
            let isTracked = layer.kind == .sprites
                && layer.items.contains {
                    $0.track != nil || $0.tracks != nil || $0.door != nil || $0.followsMan || $0.alarmLight != nil
                }
            if !(0...1440).contains(layer.cadence) {
                fail("\(base).cadence", "a cadence is 0...1440 ticks, not \(layer.cadence)")
            } else if layer.kind == .man && layer.cadence != 1 {
                fail("\(base).cadence", "the man's layer is drawn every tick, at cadence 1")
            } else if isTracked && layer.cadence != 1 {
                fail(
                    "\(base).cadence",
                    "a layer with a tracked flipbook, a door, an item that follows the man or one in the alarm's light is drawn every tick, at cadence 1")
            }
            if layer.kind == .lights {
                // A light's breath and fade move with the scene's seconds, so the layer is asked on a cadence; asked
                // only when another layer draws, a fade would jump.
                if layer.cadence == 0 {
                    fail("\(base).cadence", "a lights layer is asked on a cadence of 1...1440 ticks, not 0")
                }
                if layer.params == nil { fail("\(base).params", "a lights layer needs its lights, 1...\(Caps.lights)") }
                // A light on a thing moves with it every tick, and pulses with the alarm's urgent light.
                if case .lights(let lights)? = layer.params, lights.lights.contains(where: { $0.on != nil }),
                    layer.cadence != 1
                {
                    fail("\(base).cadence", "a lights layer with a light on a thing is drawn every tick, at cadence 1")
                }
            }
            if let params = layer.params { checkParams(params, at: "\(base).params") }
            for (k, item) in layer.items.enumerated() {
                let path = "\(base).items[\(k)]"
                if item.id.isEmpty {
                    fail("\(path).id", "an item needs an id")
                } else if !ids.insert(item.id).inserted {
                    fail("\(path).id", "\"\(item.id)\" is already an item's id")
                }
                checkItem(item, in: layer.kind, at: path)
            }
        }
        // A refused kind may have been meant as the man's, so his absence is told only when every kind was read.
        let anyStandIn = doc.layers.indices.contains { isStandIn(layer: $0) }
        if men.isEmpty && !anyStandIn { fail("layers", "no man layer; a scene has exactly one") }
        for extra in men.dropFirst() { fail("layers[\(extra)]", "a second man layer; a scene has exactly one") }
    }

    mutating func checkParams(_ params: EngineParams, at path: String) {
        switch params {
        case .sky(let sky):
            if let saturation = sky.saturation, !SkyParams.saturations.contains(saturation) {
                fail("\(path).saturation", "the sky's saturation is 0...2, not \(saturation)")
            }
            guard let stops = sky.stops else { return }
            if stops.isEmpty { fail("\(path).stops", "the sky needs at least one stop") }
            checkElevations(stops.map(\.elevation)) { "\(path).stops[\($0)].elevation" }
            for (k, stop) in stops.enumerated() {
                checkColor(stop.top, at: "\(path).stops[\(k)].top")
                checkColor(stop.middle, at: "\(path).stops[\(k)].middle")
                checkColor(stop.horizon, at: "\(path).stops[\(k)].horizon")
            }
        case .sun(let sun):
            if let radius = sun.radius, !SunParams.radii.contains(radius) {
                fail("\(path).radius", "a radius is 0.5...8 units, not \(radius)")
            }
            if let pitch = sun.pitch, !Caps.screenPitch.contains(pitch) {
                fail("\(path).pitch", "a pitch is 3...64 scene pixels, not \(pitch)")
            }
        case .moon(let moon):
            if let radius = moon.radius, !MoonParams.radii.contains(radius) {
                fail("\(path).radius", "a radius is 0.5...8 units, not \(radius)")
            }
        case .stars(let stars):
            if let cell = stars.cell, !StarsParams.cells.contains(cell) {
                fail("\(path).cell", "a cell is 8...256 scene pixels, not \(cell)")
            }
            if let width = stars.lineWidth, !Caps.lineWidth.contains(width) {
                fail("\(path).lineWidth", "a line is 1...64 scene pixels wide, not \(width)")
            }
        case .beam(let beam):
            if let origin = beam.origin { checkPlace(origin, at: "\(path).origin") }
            checkSize(beam.size, at: "\(path).size")
            if let color = beam.asking { checkColor(color, at: "\(path).asking") }
            if let color = beam.done { checkColor(color, at: "\(path).done") }
            if let color = beam.urgent { checkColor(color, at: "\(path).urgent") }
            if !beam.drawsRay && beam.lamp == nil && (doc.alarm.asking == nil || doc.alarm.done == nil) {
                // With an alarm's script for both states the light is the scripts' own things, and the beam may draw
                // nothing; a state without one is lit by the beam alone.
                fail("\(path).ray", "a beam with no ray lights only its lamp, so it needs a lamp, unless the alarm names a script for the question and for done")
            }
            if let lamp = beam.lamp {
                if let at = lamp.at { checkPlace(at, at: "\(path).lamp.at") }
                for (key, value) in [("x", lamp.x), ("y", lamp.y)] where !BeamLamp.offsets.contains(value) {
                    fail("\(path).lamp.\(key)", "a lamp's \(key) is −512...512 scene pixels, not \(value)")
                }
                for (key, value) in [("w", lamp.w), ("h", lamp.h)] where !BeamLamp.sides.contains(value) {
                    fail("\(path).lamp.\(key)", "a lamp's \(key) is 1...512 scene pixels, not \(value)")
                }
            }
        case .fire(let fire):
            if let at = fire.at { checkPlace(at, at: "\(path).at") }
            if let when = fire.when { checkCondition(when, at: "\(path).when", laid: false) }
            checkSize(fire.size, at: "\(path).size")
            if let smoke = fire.smoke { checkSmoke(smoke, at: "\(path).smoke") }
        case .smoke(let smoke):
            checkSmoke(smoke, at: path)
        case .lights(let lights):
            if let fade = lights.fade, !LightsParams.fades.contains(fade) {
                fail("\(path).fade", "a fade is 0...30 seconds, not \(fade)")
            }
            if lights.lights.isEmpty { fail("\(path).lights", "1...\(SceneDocReader.Caps.lights) lights, not none") }
            for (k, light) in lights.lights.enumerated() { checkLight(light, at: "\(path).lights[\(k)]") }
        case .events(let events):
            if let ground = events.ground { checkPlace(ground, at: "\(path).ground") }
            // The reader holds the list to the ground's events' number; a doc made in code is held to it here, so
            // that the checks below look at two names at most.
            let without = events.without ?? []
            let most = EventsParams.groundEvents.count
            guard without.count <= most else {
                fail("\(path).without", "0...\(most) events left out, not \(without.count)")
                return
            }
            for (k, name) in without.enumerated() {
                if !EventsParams.groundEvents.contains(name) {
                    fail("\(path).without[\(k)]", "\"\(name)\" is not one of the ground's events: "
                        + EventsParams.groundEvents.joined(separator: ", "))
                } else if without[..<k].contains(name) {
                    fail("\(path).without[\(k)]", "the layer leaves \"\(name)\" out once, not twice")
                }
            }
        case .sea(let sea):
            guard let lights = sea.lights else { return }
            if lights.isEmpty { fail("\(path).lights", "1...\(SeaParams.maxLights) lights, not none") }
            for (k, light) in lights.enumerated() { checkPlace(light, at: "\(path).lights[\(k)]") }
        case .weather(let weather):
            for (k, land) in (weather.lands ?? []).enumerated() {
                let at = "\(path).lands[\(k)]"
                var inside = true
                for (end, anchor) in [("from", land.from), ("to", land.to)] {
                    for (axis, value) in [("x", anchor.x), ("y", anchor.y)] where !checkCoordinate(value, at: "\(at).\(end).\(axis)") {
                        inside = false
                    }
                }
                if inside && land.from == land.to { fail(at, "a land is a line between two points, not one point twice") }
            }
        default:
            break
        }
    }

    /// A smoke layer's params, or a fire's own smoke.
    mutating func checkSmoke(_ smoke: SmokeParams, at path: String) {
        if let at = smoke.at { checkPlace(at, at: "\(path).at") }
        if let when = smoke.when { checkCondition(when, at: "\(path).when", laid: false) }
        checkSize(smoke.size, at: "\(path).size")
        if let strength = smoke.strength, !(0...1).contains(strength) {
            fail("\(path).strength", "a strength is 0...1, not \(strength)")
        }
    }

    /// One soft light: its place or its thing, colour, ranges, breath and condition.
    mutating func checkLight(_ light: LightSpot, at path: String) {
        switch (light.at, light.on) {
        case (let at?, nil):
            checkPlace(at, at: "\(path).at")
        case (nil, let on?):
            checkLightOn(light, on: on, at: path)
        case (_?, _?):
            fail("\(path).on", "a light stands at a place or on a thing: exactly one of at and on, not both")
        case (nil, nil):
            fail("\(path).at", "a light stands at a place or on a thing: exactly one of at and on, not neither")
        }
        switch (light.x, light.y) {
        case (let x?, let y?):
            if light.on == nil { fail("\(path).x", "x and y are a point on the thing a light stands on, and it stands at a place") }
            _ = checkCoordinate(x, at: "\(path).x")
            _ = checkCoordinate(y, at: "\(path).y")
        case (_?, nil):
            fail("\(path).y", "a light's x and y on its thing are both or neither")
        case (nil, _?):
            fail("\(path).x", "a light's x and y on its thing are both or neither")
        case (nil, nil):
            break
        }
        if let end = light.end {
            if !(0...1).contains(end) { fail("\(path).end", "a light's end is 0...1 of itself, not \(end)") }
            if light.on == nil { fail("\(path).end", "a light's end is on a thing that runs its course, and it stands at a place") }
        }
        if let color = light.color {
            checkColor(color, at: "\(path).color")
        } else if light.on == nil {
            fail("\(path).color", "a light at a place needs its colour, \"#rrggbb\"")
        }
        if !LightSpot.radii.contains(light.radius) {
            fail("\(path).radius", "a light's radius is 4...64 scene pixels, not \(light.radius)")
        }
        if !LightSpot.strengths.contains(light.strength) {
            fail("\(path).strength", "a light's strength is 0...0.6, not \(light.strength)")
        }
        if let breath = light.breath {
            if !Breath.lengths.contains(breath.seconds) {
                fail("\(path).breath.seconds", "a breath is 4...600 seconds, not \(breath.seconds)")
            }
            if !(0...1).contains(breath.depth) {
                fail("\(path).breath.depth", "a breath's depth is 0...1, not \(breath.depth)")
            }
            if let late = breath.late, !(0...1).contains(late) {
                fail("\(path).breath.late", "a breath's lateness is 0...1, not \(late)")
            }
        }
        if let when = light.when { checkCondition(when, at: "\(path).when", laid: false) }
    }

    /// A light on a thing stands on one box of a hidden item a script shows: no count's copies, no
    /// variants, and no condition of its own, since the thing's showing is its condition. Its end is for a thing that
    /// runs its course, and its colour is its own, except on the alarm's light, whose colour is the alarm's.
    mutating func checkLightOn(_ light: LightSpot, on id: String, at path: String) {
        if light.when != nil {
            fail("\(path).when", "a light on a thing has no when: the thing's showing is its condition")
        }
        guard let item = doc.layers.lazy.flatMap(\.items).first(where: { $0.id == id }) else {
            fail("\(path).on", "a light's on names no item \"\(id)\"")
            return
        }
        if !item.hidden {
            fail("\(path).on", "a light stands on a hidden thing a script shows, and \"\(id)\" is not hidden")
        }
        if item.count != nil || item.variants != nil {
            fail("\(path).on", "a light stands on a thing drawn in one box, and \"\(id)\" has a count or variants")
        }
        if light.end != nil, !item.runsItsCourse {
            fail("\(path).end", "a light's end is on a thing that runs its course, and \"\(id)\" does not")
        }
        if item.alarmLight != nil, light.color != nil {
            fail("\(path).color", "a light on \"\(id)\" has no color: its colour is the alarm's")
        }
        if item.alarmLight == nil, light.color == nil {
            fail("\(path).color", "a light on a thing needs its colour, \"#rrggbb\", unless the thing is in the alarm's light")
        }
    }

    /// A lighthouse unit, when one is given.
    mutating func checkSize(_ size: Double?, at path: String) {
        if let size, !BeamParams.sizes.contains(size) { fail(path, "a size is 2...512 scene pixels, not \(size)") }
    }

    mutating func checkItem(_ item: LayerItem, in kind: LayerKind, at path: String) {
        let shows = [item.plate != nil, item.sprite != nil, item.variants != nil].filter { $0 }.count
        var showsRight = true
        if kind == .plates && (item.plate == nil || shows != 1) {
            fail(path, "an item in a plates layer shows a plate")
            showsRight = false
        } else if kind == .sprites && (item.plate != nil || shows != 1) {
            fail(path, "an item in a sprites layer shows a sprite or variants, one of them")
            showsRight = false
        }
        if showsRight {
            if let plate = item.plate, doc.plates[plate] == nil { fail("\(path).plate", "no plate \"\(plate)\"") }
            if let sprite = item.sprite, doc.sprites[sprite] == nil { fail("\(path).sprite", "no flipbook \"\(sprite)\"") }
        }

        let stands = [
            item.at != nil, item.anchor != nil, item.track != nil || item.tracks != nil, item.count != nil,
            item.variants?.places != nil,
        ].filter { $0 }.count
        if stands != 1 {
            fail(
                path,
                "an item stands at one of a place (at), an anchor, a track, a count's line or its variants' places; "
                    + "this one has \(stands)")
        }
        if kind == .plates {
            if item.track != nil { fail("\(path).track", "plates stand still: a plate takes no track") }
            if item.count != nil { fail("\(path).count", "plates stand still: a plate takes no count") }
        }
        if let at = item.at { checkPlace(at, at: "\(path).at") }
        if let anchor = item.anchor {
            _ = checkCoordinate(anchor.x, at: "\(path).anchor.x")
            _ = checkCoordinate(anchor.y, at: "\(path).anchor.y")
        }
        if let track = item.track, doc.tracks[track] == nil { fail("\(path).track", "no track \"\(track)\"") }
        if let schedule = item.schedule, !scheduleKinds.contains(schedule) {
            fail("\(path).schedule", "no schedule of kind \"\(schedule)\"")
        }
        if let when = item.when { checkCondition(when, at: "\(path).when") }
        if let count = item.count { checkCount(count, at: "\(path).count") }
        if let variants = item.variants { checkVariants(variants, at: "\(path).variants") }
        if let door = item.door {
            if kind != .sprites || item.sprite == nil {
                fail("\(path).door", "a door swings a flipbook: a sprites item that shows a sprite")
            } else if !doc.paths.contains(where: { $0.kind == .door && $0.from == door }) && !opensAt(door) {
                fail(
                    "\(path).door",
                    "no door edge starts from \"\(door)\" and no way there opens; a door is at the first place of a door edge or where a way has a key with open above 0")
            }
        }
        if item.followsMan {
            if kind != .sprites {
                fail("\(path).followsMan", "an item that follows the man is a flipbook in a sprites layer, drawn every tick")
            } else if item.byMan {
                fail("\(path).followsMan", "an item follows the man or stands by him as a step began, one of them")
            } else if item.door != nil {
                fail("\(path).followsMan", "a door swings where it stands: an item that follows the man is no door")
            } else if item.anchor == nil {
                fail("\(path).followsMan", "an item that follows the man stands at an anchor, its offset from his spot")
            } else if item.anchor?.fromRight == true {
                fail("\(path).followsMan", "an item that follows the man has an anchor from his left edge, not from the right")
            }
        }
        if let fade = item.fade {
            if kind != .sprites {
                fail("\(path).fade", "a fade is for an item in a sprites layer; a plate stands in the picture")
            }
            if !ItemFade.solidRange.contains(fade.solid) {
                fail("\(path).fade.solid", "a fade's solid is 0...512 points right of the text's edge, not \(fade.solid)")
            }
            if !ItemFade.goneRange.contains(fade.gone) {
                fail("\(path).fade.gone", "a fade's gone is 0...0.5 of the text's width, not \(fade.gone)")
            }
        }
        if item.byMan {
            if !item.hidden {
                fail("\(path).byMan", "an item by the man is hidden until a script shows it, and stands where he is then")
            } else if item.anchor == nil {
                fail("\(path).byMan", "an item by the man stands at an anchor, its offset from his place")
            } else if item.anchor?.fromRight == true {
                fail("\(path).byMan", "an item by the man's anchor is an offset from his left edge, not from the right")
            }
        }
        // It plays out the script that let it go early: one no script shows or hides has nothing to play out.
        if item.playsOut, !doc.scripts.values.contains(where: { script in
            script.steps.contains { $0.show.contains(item.id) || $0.hide.contains(item.id) }
        }) {
            fail(
                "\(path).playsOut",
                "an item plays out a script that shows or hides it, and no script shows or hides \"\(item.id)\"")
        }
        if item.runsItsCourse { checkCourse(item, at: "\(path).runsItsCourse") }
        if let light = item.alarmLight { checkAlarmLight(light, of: item, in: kind, at: "\(path).alarmLight") }
        if let tracks = item.tracks { checkTracks(tracks, of: item, in: kind, at: "\(path).tracks") }
    }

    /// Whether a script the alarm names shows the item.
    func alarmShows(_ id: String) -> Bool {
        doc.alarmScripts.contains { name in doc.scripts[name]?.steps.contains { $0.show.contains(id) } ?? false }
    }

    /// A thing that shows the alarm's light (`LayerItem.alarmLight`) is a flipbook an alarm's script shows, hidden
    /// until then, with a palette for done and one for urgent, each with as many colours as its sprite's own, so each
    /// ink of the drawing has its colour in all three.
    mutating func checkAlarmLight(_ light: AlarmPalettes, of item: LayerItem, in kind: LayerKind, at path: String) {
        if kind != .sprites || item.sprite == nil {
            fail(path, "an alarm's light is drawn in a flipbook's palettes: a sprites item that shows a sprite")
        }
        if !item.hidden { fail(path, "a thing in the alarm's light is hidden until the alarm's script shows it") }
        if !alarmShows(item.id) {
            fail(path, "a thing shows the alarm's light when a script the alarm names shows it, and none shows \"\(item.id)\"")
        }
        let others = [
            ("count", item.count != nil), ("schedule", item.schedule != nil), ("door", item.door != nil),
            ("variants", item.variants != nil),
        ]
        for (field, has) in others where has {
            fail(path, "a thing in the alarm's light is one drawing the alarm's script shows, and takes no \(field)")
        }
        let own = item.sprite.flatMap { doc.sprites[$0] }.flatMap { colorCount($0.palette) }
        for (key, name) in [("done", light.done), ("urgent", light.urgent)] {
            if doc.palettes[name] == nil {
                fail("\(path).\(key)", "no palette \"\(name)\"")
            } else if let own, let count = colorCount(name), count != own {
                fail(
                    "\(path).\(key)",
                    "\(name) has \(count) colours and the sprite's own palette \(own): an alarm's palette has as many")
            }
        }
    }

    /// The tracks a thing the alarm's script lets go takes in turn (`LayerItem.tracks`): instead of a track, two or
    /// more and no more than can be up at once, each the theme's, all ending together so the thing's course is one
    /// length whichever it takes.
    mutating func checkTracks(_ tracks: [String], of item: LayerItem, in kind: LayerKind, at path: String) {
        if item.track != nil { fail(path, "a thing takes tracks in turn instead of a track, not both") }
        if kind == .plates { fail(path, "plates stand still: a plate takes no tracks") }
        if !(2...Caps.aloft).contains(tracks.count) {
            fail(path, "a thing takes 2...\(Caps.aloft) tracks in turn, not \(tracks.count)")
        }
        if !item.runsItsCourse || !alarmShows(item.id) {
            fail(
                path,
                "tracks taken in turn are for a thing that runs its course which a script the alarm names lets go, "
                    + "and \"\(item.id)\" is not one")
        }
        var ends: [Double] = []
        for (k, name) in tracks.enumerated() {
            guard let track = doc.tracks[name] else {
                fail("\(path)[\(k)]", "no track \"\(name)\"")
                continue
            }
            ends.append(track.keys.map(\.t).max() ?? 0)
        }
        if let first = ends.first, ends.contains(where: { abs($0 - first) > 1e-9 }) {
            fail(path, "tracks taken in turn end together, and their last keys are at \(ends.map { "\($0)" }.joined(separator: ", ")) s")
        }
    }

    /// A thing that runs its course (`LayerItem.runsItsCourse`) starts at a step that shows it, hidden until then,
    /// and takes its clock and its place from that step; it does not also play out a script's clock; and it has an
    /// end (`SceneDoc.courseLength`), or it would never go.
    mutating func checkCourse(_ item: LayerItem, at path: String) {
        if !doc.scripts.values.contains(where: { $0.steps.contains { $0.show.contains(item.id) } }) {
            fail(path, "a thing runs its course from the step that shows it, and no script shows \"\(item.id)\"")
        }
        if !item.hidden { fail(path, "a thing that runs its course is hidden until the step that shows it") }
        let others = [
            ("count", item.count != nil), ("schedule", item.schedule != nil), ("followsMan", item.followsMan),
            ("byMan", item.byMan), ("door", item.door != nil), ("variants", item.variants != nil),
        ]
        for (field, has) in others where has {
            fail(path, "a thing that runs its course takes its clock and place from the step that shows it, not a \(field)")
        }
        if item.playsOut { fail(path, "a thing that runs its course does not also play out a script's clock (playsOut)") }
        if doc.courseLength(of: item) == nil {
            fail(path, "a thing that runs its course has an end: a track whose last key is after 0, or a held flipbook")
        }
    }

    /// Whether a way at the place has a key that opens the door: a `from` way on an edge that starts there, a `to`
    /// way on an edge that ends there.
    func opensAt(_ place: String) -> Bool {
        doc.paths.contains { edge in
            (edge.from == place && edge.ways?.from?.keys.contains { $0.open > 0 } == true)
                || (edge.to == place && edge.ways?.to?.keys.contains { $0.open > 0 } == true)
        }
    }

    mutating func checkCount(_ count: CountBinding, at path: String) {
        switch count.signal {
        case "stormAmount":
            if let max = count.max {
                if !CountBinding.stormMax.contains(max) { fail("\(path).max", "a stormAmount count's max is 1...64, not \(max)") }
            } else {
                fail("\(path).max", "a stormAmount count needs a max, 1...64")
            }
        case "contextTenths":
            if count.max != nil { fail("\(path).max", "a contextTenths count has 0...10 items and takes no max") }
        default:
            fail(
                "\(path).signal",
                "\"\(count.signal)\" is not a count's signal: \(CountBinding.signals.joined(separator: ", "))")
        }
        checkPlace(count.from, at: "\(path).from")
        checkPlace(count.to, at: "\(path).to")
    }

    mutating func checkVariants(_ variants: VariantMix, at path: String) {
        let flipbooks = variants.sprites.count
        let flipbooksRight = (2...Caps.variants).contains(flipbooks)
        if !flipbooksRight { fail("\(path).sprites", "variants are 2...\(Caps.variants) flipbooks, not \(flipbooks)") }
        for (k, name) in variants.sprites.enumerated() where doc.sprites[name] == nil {
            fail("\(path).sprites[\(k)]", "no flipbook \"\(name)\"")
        }
        if !(1...Caps.mixStops).contains(variants.stops.count) {
            fail("\(path).stops", "variants have 1...\(Caps.mixStops) stops, not \(variants.stops.count)")
        }
        for (k, stop) in variants.stops.enumerated() {
            let base = "\(path).stops[\(k)]"
            if !StateCondition.windRange.contains(stop.wind) {
                fail("\(base).wind", "a wind is 0...60 m/s, not \(stop.wind)")
            } else if k > 0, stop.wind <= variants.stops[k - 1].wind {
                fail("\(base).wind", "\(stop.wind) after \(variants.stops[k - 1].wind): stops go up by wind")
            }
            var weightsRight = true
            if flipbooksRight && stop.weights.count != flipbooks {
                fail("\(base).weights", "one weight per flipbook: \(flipbooks), not \(stop.weights.count)")
                weightsRight = false
            }
            for (w, weight) in stop.weights.enumerated() where !Caps.weight.contains(weight) {
                fail("\(base).weights[\(w)]", "a weight is 0...\(Int(Caps.weight.upperBound)), not \(weight)")
                weightsRight = false
            }
            if !Caps.weight.contains(stop.none) {
                fail("\(base).none", "none is a weight, 0...\(Int(Caps.weight.upperBound)), not \(stop.none)")
                weightsRight = false
            }
            if weightsRight && stop.weights.reduce(0, +) + stop.none <= 0 {
                fail(base, "the weights and none sum to 0: nothing to pick from")
            }
        }
        if !(1...60).contains(variants.slotSeconds) {
            fail("\(path).slotSeconds", "a slot is 1...60 s, not \(variants.slotSeconds)")
        }
        if !Caps.salt.contains(variants.salt) {
            fail("\(path).salt", "a salt is 0...\(Caps.salt.upperBound), not \(variants.salt)")
        }
        if let places = variants.places {
            if !(1...Caps.mixPlaces).contains(places.count) {
                fail("\(path).places", "variants pick from 1...\(Caps.mixPlaces) places, not \(places.count)")
            }
            for (k, place) in places.enumerated() { checkPlace(place, at: "\(path).places[\(k)]") }
        }
        if let mirror = variants.mirror {
            if let places = variants.places {
                for (k, place) in mirror.enumerated() where !places.contains(place) {
                    fail("\(path).mirror[\(k)]", "\"\(place)\" is not one of the variants' places, which mirror names")
                }
            } else {
                fail("\(path).mirror", "mirror names some of the variants' places, and these variants have none")
            }
        }
    }

    // MARK: The man's graph

    /// Every place the man is sent to, by his routine, its tracks, the scripts and his spots, is reachable from
    /// the alarm's place, since he runs there from wherever he is. Edges are walked both ways.
    mutating func checkTheMansGraph() {
        let start = doc.alarm.place
        guard doc.places[start] != nil else { return }
        let reachable = reached(from: start) { _ in true }
        func needs(_ place: String?, at path: String) -> SceneDocError? {
            guard let place, doc.places[place] != nil, !reachable.contains(place) else { return nil }
            return SceneDocError(path: path, message: "no path from the alarm's place \(start) to \(place)")
        }
        var found: [SceneDocError?] = []
        var tracks = Set<String>()
        for (k, entry) in doc.routine.enumerated() {
            found.append(needs(entry.place, at: "routine[\(k)].place"))
            if let name = entry.track, let track = doc.tracks[name], tracks.insert(name).inserted {
                for (i, trackKey) in track.keys.enumerated() {
                    found.append(needs(trackKey.place, at: "tracks.\(name).keys[\(i)].place"))
                }
            }
        }
        for (name, script) in sortedByName(doc.scripts) {
            for (k, step) in script.steps.enumerated() {
                found.append(needs(step.place, at: "scripts.\(name).steps[\(k)].place"))
            }
        }
        for (name, thing) in sortedByName(doc.carried) { found.append(needs(thing.setDown, at: "carried.\(name).setDown")) }
        for (path, place) in doc.spots?.stoodAt ?? [] { found.append(needs(place, at: path)) }
        errors += found.compactMap { $0 }
    }
}
