import Compression
import Foundation

/// A refusal of a glyph file, one line naming what and where.
public struct GlyphFileError: Error, Equatable, CustomStringConvertible {
    public var description: String

    public init(_ description: String) { self.description = description }
}

/// Format 2: `"CZG2"`, a `u32` head length, the head as UTF-8 JSON, a `u32` block count, a table of `(u32 packed
/// length, u32 unpacked length)` a block, then the blocks, zlib (raw deflate, as `COMPRESSION_ZLIB` makes it). One
/// block a layer, in stack order. All integers little-endian.
///
/// `write` does not judge the theme; `read` does, and refuses whatever it cannot trust before it is used.
public enum GlyphFile {
    public static let magic: [UInt8] = Array("CZG2".utf8)
    public static let format = 2

    /// Whether the data begins as a glyph file does.
    public static func isGlyphFile(_ data: Data) -> Bool { data.prefix(4).elementsEqual(magic) }

    // MARK: Reading

    /// The theme in `data`, or a `GlyphFileError`. `knows` says whether a word of a `when` (without its "!"), an
    /// `on` or a `count` is one the engine has.
    public static func read(_ data: Data, knows: (String) -> Bool = GlyphConditions.knows) throws -> GlyphTheme {
        guard data.count <= GlyphCaps.fileBytes else {
            throw GlyphFileError("the file is \(data.count) bytes, over 6 MiB")
        }
        guard isGlyphFile(data) else { throw GlyphFileError("not a glyph theme: it does not begin with CZG2") }
        let bytes = [UInt8](data)
        var at = 4
        func u32(_ what: String) throws -> Int {
            guard at + 4 <= bytes.count else { throw GlyphFileError("the file ends inside \(what)") }
            defer { at += 4 }
            return Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
        }

        let headLength = try u32("the head's length")
        guard headLength <= GlyphCaps.headBytes else {
            throw GlyphFileError("the head is \(headLength) bytes, over 1 MiB")
        }
        guard at + headLength <= bytes.count else { throw GlyphFileError("the head reaches past the end of the file") }
        let headBytes = Data(bytes[at..<(at + headLength)])
        at += headLength

        let blockCount = try u32("the block count")
        guard blockCount <= GlyphCaps.stack else {
            throw GlyphFileError("the file has \(blockCount) blocks, over the \(GlyphCaps.stack) a stack may hold")
        }
        guard at + blockCount * 8 <= bytes.count else { throw GlyphFileError("the block table reaches past the end") }
        var table: [(packed: Int, unpacked: Int)] = []
        for _ in 0..<blockCount {
            table.append((try u32("the block table"), try u32("the block table")))
        }
        var starts: [Int] = []
        for (i, entry) in table.enumerated() {
            guard at + entry.packed <= bytes.count else {
                throw GlyphFileError("block \(i) reaches past the end of the file")
            }
            starts.append(at)
            at += entry.packed
        }
        guard at == bytes.count else { throw GlyphFileError("\(bytes.count - at) bytes follow the last block") }
        let unpacked = table.reduce(0) { $0 + $1.unpacked }
        guard unpacked <= GlyphCaps.decodedBytes else {
            throw GlyphFileError("the blocks unpack to \(unpacked) bytes, over 16 MiB")
        }

        let shape = try shape(of: headBytes)
        guard shape.layers.count == blockCount else {
            throw GlyphFileError("the head has \(shape.layers.count) layers and the file \(blockCount) blocks")
        }
        var theme = shape.theme
        for (n, place) in shape.layers.enumerated() {
            guard case .layer(var layer) = theme.stack[place.entry] else { continue }
            let want = place.cells * layer.recordBytes
            guard table[n].unpacked == want else {
                throw GlyphFileError(
                    "layer \(layer.name): its block unpacks to \(table[n].unpacked) bytes, its frames hold \(want)")
            }
            layer.cells = try unpack(bytes, from: starts[n], packed: table[n].packed, to: want, layer: layer.name)
            theme.stack[place.entry] = .layer(layer)
        }
        try judge(theme, knows: knows)
        return theme
    }

    /// The theme a head and its layers' cells describe, unpacked, one `Data` a layer in stack order, judged as `read`
    /// judges a file: what a bake has before it writes one.
    public static func theme(head headBytes: Data, cells: [Data], knows: (String) -> Bool = GlyphConditions.knows)
        throws -> GlyphTheme
    {
        guard headBytes.count <= GlyphCaps.headBytes else {
            throw GlyphFileError("the head is \(headBytes.count) bytes, over 1 MiB")
        }
        let unpacked = cells.reduce(0) { $0 + $1.count }
        guard unpacked <= GlyphCaps.decodedBytes else {
            throw GlyphFileError("the layers' cells come to \(unpacked) bytes, over 16 MiB")
        }
        let shape = try shape(of: headBytes)
        guard shape.layers.count == cells.count else {
            throw GlyphFileError("the head has \(shape.layers.count) layers and \(cells.count) blocks of cells are given")
        }
        var theme = shape.theme
        for (n, place) in shape.layers.enumerated() {
            guard case .layer(var layer) = theme.stack[place.entry] else { continue }
            let want = place.cells * layer.recordBytes
            guard cells[n].count == want else {
                throw GlyphFileError("layer \(layer.name): its cells are \(cells[n].count) bytes, its frames hold \(want)")
            }
            layer.cells = cells[n]
            theme.stack[place.entry] = .layer(layer)
        }
        try judge(theme, knows: knows)
        return theme
    }

    /// The head's JSON read as far as the model, its format first: a newer one may have keys this reader does not know.
    private static func shape(of headBytes: Data) throws -> GlyphShape {
        guard let tree = try? JSONSerialization.jsonObject(with: headBytes), let head = tree as? [String: Any] else {
            throw GlyphFileError("the head is not a JSON object")
        }
        let format = try GlyphHead(head, at: "head", keys: [], open: true).int("format")
        guard format <= Self.format else { throw GlyphFileError("needs a newer cozydev (format \(format))") }
        guard format == Self.format else { throw GlyphFileError("head: format \(format) is not a glyph format (2)") }
        return try GlyphShape(head)
    }

    /// Exactly `count` bytes from the block, or a refusal: one more byte of room shows a block that holds more.
    private static func unpack(_ bytes: [UInt8], from start: Int, packed: Int, to count: Int, layer: String) throws
        -> Data
    {
        if count == 0 {
            guard packed == 0 else { throw GlyphFileError("layer \(layer): an empty block of \(packed) packed bytes") }
            return Data()
        }
        var out = [UInt8](repeating: 0, count: count + 1)
        let made = bytes.withUnsafeBufferPointer { source in
            out.withUnsafeMutableBufferPointer { target in
                compression_decode_buffer(
                    target.baseAddress!, target.count, source.baseAddress! + start, packed, nil, COMPRESSION_ZLIB)
            }
        }
        guard made == count else {
            throw GlyphFileError(
                "layer \(layer): its block unpacks to \(made > count ? "more than \(count)" : "\(made)") bytes, "
                    + "the table says \(count)")
        }
        return Data(out[0..<count])
    }

    /// Everything the head says that the bytes alone do not: caps, names, cells, inks, fields and signals.
    private static func judge(_ theme: GlyphTheme, knows: (String) -> Bool) throws {
        let canvas = theme.canvas
        guard (1...GlyphCaps.columns).contains(canvas.columns), (1...GlyphCaps.rows).contains(canvas.rows) else {
            throw GlyphFileError(
                "canvas: \(canvas.columns) × \(canvas.rows) cells, it must be 1 to \(GlyphCaps.columns) × 1 to \(GlyphCaps.rows)")
        }
        let cell = canvas.cell
        guard GlyphCaps.cellSide.contains(cell.width), GlyphCaps.cellSide.contains(cell.height) else {
            throw GlyphFileError(
                "canvas: a cell of \(cell.width) × \(cell.height) pt, each side must be \(GlyphCaps.cellSide.lowerBound) "
                    + "to \(GlyphCaps.cellSide.upperBound) pt")
        }
        try checkName(theme.name, at: "head: name")
        let stops = theme.inks.stops
        guard !stops.isEmpty, stops.count <= GlyphCaps.inkStops else {
            throw GlyphFileError("inks: \(stops.count) stops, it must be 1 to \(GlyphCaps.inkStops)")
        }
        let inks = theme.inks.count
        guard inks <= GlyphCaps.inks else { throw GlyphFileError("inks: \(inks) a stop, over \(GlyphCaps.inks)") }
        for (i, stop) in stops.enumerated() where stop.colours.count != inks {
            throw GlyphFileError("inks: stop \(i) has \(stop.colours.count) colours, stop 0 has \(inks)")
        }
        // The rim and the inks keep format 1's rules for stops by the sun, the inks once for each side: the stops that
        // hold for the rising sun (both and rising) go up by elevation, and so do those for the setting sun.
        guard !theme.rim.isEmpty else { throw GlyphFileError("rim: the rim needs at least one stop") }
        if let first = SceneDocRules.elevationProblems(theme.rim.map(\.elevation)).first {
            throw GlyphFileError("rim[\(first.index)].elevation: \(first.problem)")
        }
        for (k, stop) in theme.rim.enumerated() {
            if let problem = SceneDocRules.alphaProblem(stop.alpha) { throw GlyphFileError("rim[\(k)].alpha: \(problem)") }
        }
        for side in [GlyphInks.Side.rising, .setting] {
            let held = stops.indices.filter { stops[$0].side == .both || stops[$0].side == side }
            guard !held.isEmpty else {
                throw GlyphFileError("inks: no stop holds for the \(side.rawValue) sun; a stop is both, rising or setting")
            }
            if let first = SceneDocRules.elevationProblems(held.map { stops[$0].elevation }).first {
                throw GlyphFileError(
                    "inks.stops[\(held[first.index])].elevation, for the \(side.rawValue) sun: \(first.problem)")
            }
        }
        guard theme.stack.count <= GlyphCaps.stack else {
            throw GlyphFileError("stack: \(theme.stack.count) entries, over \(GlyphCaps.stack)")
        }
        if let glow = theme.glow {
            guard glow.near != nil || glow.wide != nil else {
                throw GlyphFileError("glow: it has neither a near reach nor a wide one")
            }
            for reach in [GlyphReach.near, .wide] {
                guard let spread = glow.spread(reach) else { continue }
                try within(spread.reach, GlyphCaps.reach(reach), "glow: the \(reach.rawValue) reach")
                try within(spread.gain, GlyphCaps.glowGain, "glow: the \(reach.rawValue) gain")
            }
            try within(glow.haze, GlyphCaps.haze, "glow: haze")
        }
        // Whether the theme's glow has a reach an emitter names.
        func glows(_ reach: GlyphReach, _ at: String) throws {
            guard theme.glow?.spread(reach) != nil else {
                throw GlyphFileError("\(at) feeds the glow's \(reach.rawValue) reach, which the theme's glow does not have")
            }
        }

        var names = Set<String>()
        for entry in theme.stack {
            try checkName(entry.name, at: "stack: an entry's name")
            guard names.insert(entry.name).inserted else {
                throw GlyphFileError("stack: the name \(entry.name) is used twice")
            }
        }
        let clips = Set(theme.layers.filter { $0.kind == .clip }.map(\.name))
        func ink(_ value: Int, _ at: String) throws {
            guard (0..<inks).contains(value) else { throw GlyphFileError("\(at): ink \(value), the inks are 0 to \(inks - 1)") }
        }
        func signal(_ word: String, _ at: String) throws {
            guard knows(word) else { throw GlyphFileError("\(at): the engine does not know \"\(word)\"") }
        }

        var cellsAFrame = 0
        var freeArea = 0.0
        var grains = 0
        var cloudPoints = 0
        var cloudCover = 0.0
        for entry in theme.stack {
            let at = "\(entry.name)"
            for atom in entry.when { try signal(atom.hasPrefix("!") ? String(atom.dropFirst()) : atom, "\(at): when") }
            switch entry {
            case .layer(let layer):
                guard (1...4).contains(layer.every) else {
                    throw GlyphFileError("\(at): every \(layer.every), it must be 1 to 4")
                }
                let ticks = layer.frames.count * layer.every
                if layer.kind == .loop, ticks > GlyphCaps.loopTicks {
                    throw GlyphFileError("\(at): a loop of \(ticks) ticks, over 120 s")
                }
                if layer.kind == .clip, ticks > GlyphCaps.clipTicks {
                    throw GlyphFileError("\(at): a clip of \(ticks) ticks, over 30 s")
                }
                if let cloud = layer.cloud {
                    let held = try judgeCloud(layer, cloud, at: at, canvas: canvas, ink: ink, glows: glows)
                    cloudPoints += held.points
                    cloudCover += held.cover
                    continue
                }
                for (word, target) in [("enter", layer.enter), ("exit", layer.exit)] {
                    if let target, !clips.contains(target) {
                        throw GlyphFileError("\(at): \(word) names \(target), which is not a clip of the stack")
                    }
                }
                if let emit = layer.emit {
                    try within(emit.strength, GlyphCaps.emitStrength, "\(at): emit strength")
                    try glows(emit.reach, "\(at): emit")
                }
                if let on = layer.on { try signal(on, "\(at): on") }
                if let count = layer.count { try signal(count, "\(at): count") }
                if layer.free || layer.kind == .loop || layer.kind == .clip {
                    cellsAFrame += layer.frames.map(\.cells).max() ?? 0
                }
                if layer.free {
                    freeArea += try judgeFree(layer, at: at, canvas: canvas, ink: ink)
                    continue
                }
                for (f, frame) in layer.frames.enumerated() {
                    for i in frame.first..<(frame.first + frame.cells) {
                        let cell = GlyphCell.at(i, in: layer.cells)
                        let place = "\(at): frame \(f), cell \(i - frame.first)"
                        let shade = i < frame.first + frame.shades
                        guard cell.isShade == shade else {
                            throw GlyphFileError("\(place) is a \(cell.isShade ? "shade" : "put") where a \(shade ? "shade" : "put") belongs")
                        }
                        guard !cell.hasSpareBits else { throw GlyphFileError("\(place) has spare bits set") }
                        guard cell.column < canvas.columns, cell.row < canvas.rows else {
                            throw GlyphFileError(
                                "\(place) at column \(cell.column), row \(cell.row) lies outside the canvas of \(canvas.columns) × \(canvas.rows)")
                        }
                        if cell.isLight {
                            guard cell.lays || cell.feeds != nil else {
                                throw GlyphFileError("\(place) is a light that neither lays nor feeds, and so does nothing")
                            }
                            if let reach = cell.feeds { try glows(reach, "\(place), a light,") }
                            try ink(cell.lightInk, place)
                        }
                        if !shade {
                            guard GlyphMark(rawValue: cell.markNumber) != nil else {
                                throw GlyphFileError("\(place) has mark \(cell.markNumber), which the engine does not have")
                            }
                            try ink(cell.ink, place)
                            if cell.emits, layer.emit == nil {
                                throw GlyphFileError("\(place) is a put that emits in a layer without emit")
                            }
                        }
                    }
                }
            case .field(_, let field, _, let follows):
                var params: Set<String> = []
                switch field {
                case .waves(let waves):
                    params = ["live"]
                    guard waves.waves.count <= GlyphCaps.waves else {
                        throw GlyphFileError("\(at): \(waves.waves.count) waves, over \(GlyphCaps.waves)")
                    }
                    try within(waves.live, 0...1, "\(at): live")
                    try within(waves.spark, 0...1, "\(at): spark")
                    try within(waves.dashBelow, 0...1, "\(at): dashBelow")
                    for (w, wave) in waves.waves.enumerated() where !wave.phase.isFinite {
                        throw GlyphFileError("\(at): wave \(w)'s phase is not finite")
                    }
                    for (name, value) in [
                        ("shallow", waves.shallow), ("middle", waves.middle), ("deep", waves.deep), ("glint", waves.glint),
                    ] { try ink(value, "\(at): \(name)") }
                    if let drops = waves.drops {
                        try within(drops.rate, GlyphCaps.dropRate, "\(at): the drops' rate")
                        try within(drops.life, GlyphCaps.dropLife, "\(at): the drops' life")
                        try within(drops.speed, GlyphCaps.dropSpeed, "\(at): the drops' speed")
                        try within(drops.wavelength, GlyphCaps.dropWavelength, "\(at): the drops' wavelength")
                        try within(drops.strength, GlyphCaps.dropStrength, "\(at): the drops' strength")
                        guard drops.rings <= Double(GlyphCaps.ringsAPlace) else {
                            throw GlyphFileError(
                                "\(at): its drops ask for \(drops.rings) rings at once in one place, where the water "
                                    + "holds \(GlyphCaps.ringsAPlace); lower the rate, the life or the speed")
                        }
                    }
                case .tone(let tone):
                    guard (1...GlyphCaps.rampSteps).contains(tone.ramp.count) else {
                        throw GlyphFileError("\(at): a ramp of \(tone.ramp.count) steps, it must be 1 to \(GlyphCaps.rampSteps)")
                    }
                    guard tone.length > 0 else { throw GlyphFileError("\(at): length \(tone.length), it must be over 0") }
                    if case .point(let column, let row) = tone.from,
                       !(0..<canvas.columns).contains(column) || !(0..<canvas.rows).contains(row) {
                        throw GlyphFileError("\(at): from column \(column), row \(row) lies outside the canvas")
                    }
                    for (s, step) in tone.ramp.enumerated() {
                        if s > 0, step.at <= tone.ramp[s - 1].at {
                            throw GlyphFileError("\(at): ramp step \(s) does not rise in at")
                        }
                        try ink(step.ink, "\(at): ramp step \(s)")
                        try within(Double(step.size), 0...63, "\(at): ramp step \(s) size")
                    }
                case .particles(let particles):
                    params = ["count", "velocity"]
                    if let free = particles.free {
                        try within(Double(particles.count), 0...Double(GlyphCaps.grains), "\(at): count")
                        guard GlyphFreeMark.marks.contains(particles.mark) else {
                            throw GlyphFileError("\(at): its grains are free, so its mark is a dot, a lens, a square or a ring")
                        }
                        guard !particles.over else {
                            throw GlyphFileError("\(at): its grains are free and drawn over the marks; it has no over")
                        }
                        guard free.size > 0, free.size <= GlyphCaps.freeMarkPoints else {
                            throw GlyphFileError(
                                "\(at): a grain's size \(free.size) pt, it must be over 0 to \(GlyphCaps.freeMarkPoints)")
                        }
                        try within(free.sizeSpread, 0...1, "\(at): size spread")
                        try within(Double(free.weight), 0...7, "\(at): weight")
                        if let glow = free.glow {
                            try within(glow.strength, GlyphCaps.emitStrength, "\(at): glow strength")
                            try glows(glow.reach, "\(at): glow")
                        }
                        grains += GlyphCaps.grains(particles, follows: follows)
                        freeArea += GlyphCaps.grainArea(particles, follows: follows)
                    } else {
                        try within(Double(particles.count), 0...Double(GlyphCaps.particles), "\(at): count")
                    }
                    try within(particles.spread, 0...Double.greatestFiniteMagnitude, "\(at): spread")
                    // At least a tick: a shorter life would have the engine count more lives than a number holds.
                    let tick = 1 / Double(GlyphCaps.ticksASecond)
                    guard particles.life.isFinite, particles.life >= tick else {
                        throw GlyphFileError("\(at): life \(particles.life) s, it must be at least a tick, 1/24 s")
                    }
                    try within(Double(particles.size), 0...63, "\(at): size")
                    try ink(particles.ink, "\(at): ink")
                    if let fade = particles.fade {
                        guard fade.count == 2 else {
                            throw GlyphFileError("\(at): a fade of \(fade.count) numbers, it must be 2 (in and out)")
                        }
                        try within(fade[0], 0...1, "\(at): fade in")
                        try within(fade[1], 0...1, "\(at): fade out")
                        guard fade[0] + fade[1] <= 1 else {
                            throw GlyphFileError(
                                "\(at): a fade in of \(fade[0]) and out of \(fade[1]) sum over its life, 1")
                        }
                    }
                    if let tail = particles.tail { try within(Double(tail), 1...Double(GlyphCaps.tail), "\(at): tail") }
                    if particles.along == true, particles.mark != .lens {
                        throw GlyphFileError("\(at): turned along its path, its mark must be a lens")
                    }
                    if let sway = particles.sway {
                        try within(sway.amount, GlyphCaps.swayAmount, "\(at): sway amount")
                        try within(sway.period, GlyphCaps.swayPeriod, "\(at): sway period")
                    }
                    if let area = particles.area {
                        guard area.column >= 0, area.row >= 0, area.columns >= 1, area.rows >= 1,
                              area.column + area.columns <= canvas.columns, area.row + area.rows <= canvas.rows
                        else { throw GlyphFileError("\(at): the area lies outside the canvas") }
                    }
                }
                for follow in follows {
                    guard params.contains(follow.param) else {
                        throw GlyphFileError("\(at): follows \(follow.param), which the field does not have")
                    }
                    guard follow.low < follow.high else {
                        throw GlyphFileError("\(at): follows \(follow.param) from low \(follow.low) to high \(follow.high), low must be under high")
                    }
                    switch follow.param {
                    case "live":
                        try within(follow.from, 0...1, "\(at): follows live from")
                        try within(follow.to, 0...1, "\(at): follows live to")
                    case "count":
                        var cap = GlyphCaps.particles
                        if case .particles(let particles) = field, particles.free != nil { cap = GlyphCaps.grains }
                        try within(follow.from, 0...Double(cap), "\(at): follows count from")
                        try within(follow.to, 0...Double(cap), "\(at): follows count to")
                    default: break
                    }
                }
            }
        }
        guard cellsAFrame <= GlyphCaps.cellsAFrame else {
            throw GlyphFileError(
                "stack: loops, clips and free layers draw \(cellsAFrame) cells a frame, over the \(GlyphCaps.cellsAFrame) "
                    + "of the cap on cells a frame")
        }
        guard grains <= GlyphCaps.grainsATheme else {
            throw GlyphFileError(
                "stack: the free particles fields hold \(grains) grains, over the \(GlyphCaps.grainsATheme) of the cap on "
                    + "free grains")
        }
        guard freeArea <= Double(GlyphCaps.freeArea) else {
            throw GlyphFileError(
                "stack: the free marks cover \(Int(freeArea.rounded(.up))) pt² a frame, over the \(GlyphCaps.freeArea) "
                    + "of the cap on free marks' area a frame")
        }
        guard cloudPoints <= GlyphCaps.cloudPointsATheme else {
            throw GlyphFileError(
                "stack: the clouds hold \(cloudPoints) points, over the \(GlyphCaps.cloudPointsATheme) of the cap on cloud "
                    + "points")
        }
        guard cloudCover <= GlyphCaps.cloudArea else {
            throw GlyphFileError(
                "stack: the clouds cover \(Int(cloudCover.rounded(.up))) pt² at their points' own size, over the "
                    + "\(Int(GlyphCaps.cloudArea)) of the cap on cloud area")
        }
        guard theme.stack.contains(where: { $0.when.contains("asking") }) else {
            throw GlyphFileError("stack: no entry shows when asking, so the question would not show")
        }
        guard theme.stack.contains(where: { $0.when.contains("urgent") }) else {
            throw GlyphFileError("stack: no entry shows when urgent, so urgency would not show")
        }
    }

    /// A free layer's frames and marks: no shades, and each mark one of the free marks, of one of the theme's inks,
    /// of a size over 0, its centre inside the canvas. The largest summed area of a frame, in square points.
    private static func judgeFree(
        _ layer: GlyphLayer, at: String, canvas: GlyphCanvas, ink: (Int, String) throws -> Void
    ) throws -> Double {
        guard layer.kind != .parts else { throw GlyphFileError("\(at): a free layer is a still, a loop or a clip, not parts") }
        guard layer.emit == nil else {
            throw GlyphFileError("\(at): a free layer has emit, but its marks feed no glow")
        }
        let width = Double(canvas.columns * canvas.cell.width), height = Double(canvas.rows * canvas.cell.height)
        var largest = 0.0
        for (f, frame) in layer.frames.enumerated() {
            guard frame.shades == 0 else {
                throw GlyphFileError("\(at): frame \(f) has \(frame.shades) shades; a free layer's frames hold only marks")
            }
            var area = 0.0
            for i in frame.first..<(frame.first + frame.cells) {
                let mark = GlyphFreeMark.at(i, in: layer.cells)
                let place = "\(at): frame \(f), mark \(i - frame.first)"
                guard GlyphFreeMark.marks.contains(where: { $0.rawValue == mark.markNumber }) else {
                    throw GlyphFileError("\(place) has mark \(mark.markNumber), which is not a dot, a lens, a square or a ring")
                }
                try ink(mark.ink, place)
                guard mark.sizeStep > 0 else { throw GlyphFileError("\(place) has size 0; a free mark's size is over 0") }
                guard mark.fromRight <= width, mark.y <= height else {
                    throw GlyphFileError(
                        "\(place) at \(mark.fromRight) pt from the right edge and \(mark.y) pt down lies outside the "
                            + "canvas of \(width) × \(height) pt")
                }
                area += mark.area
            }
            largest = max(largest, area)
        }
        return largest
    }

    /// A cloud layer: a still of one frame of points and nothing else a layer has but `when` and `emit`, a camera and a
    /// look within the calm's bounds, and points of an ink the theme has, a size over 0 and no bit that is not the
    /// model's. Gives the cloud's points and what they cover at their own size, in square points.
    private static func judgeCloud(
        _ layer: GlyphLayer, _ cloud: GlyphCloud, at: String, canvas: GlyphCanvas, ink: (Int, String) throws -> Void,
        glows: (GlyphReach, String) throws -> Void
    ) throws -> (points: Int, cover: Double) {
        guard !layer.free else { throw GlyphFileError("\(at): a cloud is not a free layer") }
        guard layer.kind == .still, layer.frames.count == 1, layer.frames[0].first == 0, layer.frames[0].shades == 0 else {
            throw GlyphFileError("\(at): a cloud is a still of one frame of points, with no shades")
        }
        for (word, value) in [("enter", layer.enter), ("exit", layer.exit), ("on", layer.on), ("count", layer.count)]
        where value != nil {
            throw GlyphFileError("\(at): a cloud has no \(word); it has only when and emit")
        }
        let count = layer.frames[0].puts
        guard count > 0 else { throw GlyphFileError("\(at): a cloud of no points") }
        guard count <= GlyphCaps.cloudPoints else {
            throw GlyphFileError("\(at): a cloud of \(count) points, over the \(GlyphCaps.cloudPoints) of the cap on points in a cloud")
        }
        guard layer.cells.count == count * GlyphCloudPoint.bytes else {
            throw GlyphFileError(
                "\(at): a cloud's \(layer.cells.count) bytes are not \(count) points of \(GlyphCloudPoint.bytes) bytes")
        }

        func numbers(_ values: [Double], _ count: Int, _ name: String) throws {
            guard values.count == count else { throw GlyphFileError("\(at): a cloud's \(name) is \(values.count) numbers, it must be \(count)") }
            guard values.allSatisfy(\.isFinite) else { throw GlyphFileError("\(at): a cloud's \(name) is not finite") }
        }
        try within(cloud.unit, GlyphCaps.cloudUnit, "\(at): a cloud's unit")
        let camera = cloud.camera
        try numbers(camera.eye, 3, "eye")
        try numbers(camera.look, 3, "look")
        try numbers(camera.centre, 2, "centre")
        try numbers(cloud.fog, 2, "fog")
        let reach = -GlyphCaps.cloudReach...GlyphCaps.cloudReach
        for (name, vector) in [("eye", camera.eye), ("look", camera.look)] {
            for (i, value) in vector.enumerated() { try within(value, reach, "\(at): a cloud's \(name)[\(i)]") }
        }
        try within(camera.fov, GlyphCaps.cloudFov, "\(at): a cloud's fov")
        try within(camera.centre[0], 0...Double(canvas.columns * canvas.cell.width), "\(at): a cloud's centre x")
        try within(camera.centre[1], 0...Double(canvas.rows * canvas.cell.height), "\(at): a cloud's centre y")
        let view = (0..<3).map { camera.look[$0] - camera.eye[$0] }
        let distance = view.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard distance >= GlyphCaps.cloudLookDistance else {
            throw GlyphFileError(
                "\(at): a cloud's eye is \(distance) from its look, it must be at least \(GlyphCaps.cloudLookDistance)")
        }
        guard abs(view[1]) / distance <= GlyphCaps.cloudSteep else {
            throw GlyphFileError("\(at): a cloud's view is steeper than \(GlyphCaps.cloudSteep) of straight down or up")
        }
        switch camera.motion {
        case nil: break
        case .turn(let ticks, let pivot, _)?:
            try within(Double(ticks), Double(GlyphCaps.turnTicks.lowerBound)...Double(GlyphCaps.turnTicks.upperBound), "\(at): a cloud's turn ticks")
            try numbers(pivot, 2, "pivot")
            for (i, value) in pivot.enumerated() { try within(value, reach, "\(at): a cloud's pivot[\(i)]") }
        case .sway(let ticks, let degrees)?:
            try within(Double(ticks), Double(GlyphCaps.swingTicks.lowerBound)...Double(GlyphCaps.swingTicks.upperBound), "\(at): a cloud's sway ticks")
            guard degrees.isFinite, degrees > 0, degrees <= GlyphCaps.swayDegrees else {
                throw GlyphFileError("\(at): a cloud's sway of \(degrees) degrees, it must be over 0 to \(GlyphCaps.swayDegrees)")
            }
        case .drift(let ticks, let along)?:
            try within(Double(ticks), Double(GlyphCaps.swingTicks.lowerBound)...Double(GlyphCaps.swingTicks.upperBound), "\(at): a cloud's drift ticks")
            try numbers(along, 3, "drift")
            let length = along.reduce(0) { $0 + $1 * $1 }.squareRoot()
            guard length.isFinite, length <= GlyphCaps.driftShare * distance else {
                throw GlyphFileError(
                    "\(at): a cloud's drift goes \(length), it may go at most \(GlyphCaps.driftShare) of the \(distance) to what it looks at")
            }
        }
        try within(cloud.fog[0], GlyphCaps.cloudFogStart, "\(at): a cloud's fog start")
        try within(cloud.fog[1], GlyphCaps.cloudFogLength, "\(at): a cloud's fog length")
        try within(cloud.sizeAt, GlyphCaps.cloudSizeAt, "\(at): a cloud's sizeAt")
        if let light = cloud.light {
            try numbers(light, 3, "light")
            for (i, value) in light.enumerated() { try within(value, -GlyphCaps.cloudLightReach...GlyphCaps.cloudLightReach, "\(at): a cloud's light[\(i)]") }
            guard light.reduce(0, { $0 + $1 * $1 }).squareRoot() >= GlyphCaps.cloudLightLength else {
                throw GlyphFileError("\(at): a cloud's light is shorter than \(GlyphCaps.cloudLightLength), it has no direction")
            }
        }
        try within(cloud.ambient, 0...1, "\(at): a cloud's ambient")
        try within(cloud.back, 0...1, "\(at): a cloud's back")
        try within(cloud.lit, 0...1, "\(at): a cloud's lit")
        guard (0...count).contains(cloud.emitters) else {
            throw GlyphFileError("\(at): a cloud's \(cloud.emitters) emitters, it has \(count) points")
        }
        if let emit = layer.emit {
            try within(emit.strength, GlyphCaps.emitStrength, "\(at): emit strength")
            try glows(emit.reach, "\(at): emit")
            guard cloud.emitters > 0 else { throw GlyphFileError("\(at): a cloud has emit but no shining points") }
        } else if cloud.emitters > 0 {
            throw GlyphFileError("\(at): a cloud has shining points but no emit")
        }

        var cover = 0.0
        for i in 0..<count {
            let point = GlyphCloudPoint.at(i, in: layer.cells)
            let place = "\(at): a cloud's point \(i)"
            guard point.size > 0 else { throw GlyphFileError("\(place) has size 0; a point's size is over 0") }
            try ink(point.ink, place)
            guard !point.hasSpareBits else { throw GlyphFileError("\(place) has spare bits set") }
            guard !point.flatHasNormal else { throw GlyphFileError("\(place) is flat and has a normal's bits set") }
            cover += point.area * (i < cloud.emitters ? 9 : 1)
        }
        return (count, cover)
    }

    private static func within(_ value: Double, _ range: ClosedRange<Double>, _ at: String) throws {
        guard range.contains(value) else {
            throw GlyphFileError("\(at): \(value), it must be \(range.lowerBound) to \(range.upperBound)")
        }
    }

    private static func checkName(_ name: String, at: String) throws {
        let fits = (1...40).contains(name.utf8.count) && name.utf8.allSatisfy {
            (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0) || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0)
                || $0 == UInt8(ascii: "-")
        }
        guard fits else { throw GlyphFileError("\(at) \"\(name)\" is not 1 to 40 of a-z, 0-9 and -") }
    }

    // MARK: Writing

    /// The file for `theme`, the same bytes for the same theme. It throws only for a theme it cannot write: frames
    /// that do not lie end to end over the layer's cells, or a block that does not pack.
    public static func write(_ theme: GlyphTheme) throws -> Data {
        let head = try headJSON(theme)
        let layers = theme.layers
        var blocks: [(packed: Data, unpacked: Int)] = []
        for layer in layers { blocks.append((try pack(layer.cells, layer: layer.name), layer.cells.count)) }
        var file = Data(magic)
        func u32(_ value: Int) { file.append(contentsOf: [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: value >> $0) }) }
        u32(head.count)
        file.append(head)
        u32(blocks.count)
        for block in blocks {
            u32(block.packed.count)
            u32(block.unpacked)
        }
        for block in blocks { file.append(block.packed) }
        return file
    }

    /// The head's length for `theme`, 0 when it cannot be written.
    public static func headBytes(of theme: GlyphTheme) -> Int { (try? headJSON(theme))?.count ?? 0 }

    private static func pack(_ data: Data, layer: String) throws -> Data {
        guard !data.isEmpty else { return Data() }
        let source = [UInt8](data)
        var out = [UInt8](repeating: 0, count: source.count + source.count / 8 + 1024)
        let made = source.withUnsafeBufferPointer { from in
            out.withUnsafeMutableBufferPointer { into in
                compression_encode_buffer(into.baseAddress!, into.count, from.baseAddress!, from.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard made > 0 else { throw GlyphFileError("layer \(layer): its cells did not pack") }
        return Data(out[0..<made])
    }

    private static func headJSON(_ theme: GlyphTheme) throws -> Data {
        var stack: [[String: Any]] = []
        var block = 0
        for entry in theme.stack {
            var object: [String: Any]
            switch entry {
            case .layer(let layer):
                var next = 0
                for frame in layer.frames {
                    guard frame.first == next, frame.shades >= 0, frame.puts >= 0 else {
                        throw GlyphFileError("layer \(layer.name): its frames do not lie end to end from 0")
                    }
                    next += frame.cells
                }
                guard next * layer.recordBytes == layer.cells.count else {
                    throw GlyphFileError(
                        "layer \(layer.name): its frames hold \(next) cells, its data \(layer.cells.count) bytes")
                }
                object = [
                    "layer": layer.name, "kind": layer.kind.rawValue, "every": layer.every, "block": block,
                    "frames": layer.frames.map { [$0.shades, $0.puts] },
                ]
                block += 1
                for (key, value) in [("enter", layer.enter), ("exit", layer.exit), ("on", layer.on), ("count", layer.count)] {
                    if let value { object[key] = value }
                }
                if let emit = layer.emit {
                    object["emit"] = ["strength": emit.strength, "reach": emit.reach.rawValue] as [String: Any]
                }
                if layer.free { object["free"] = true }
                if let cloud = layer.cloud {
                    var head: [String: Any] = [
                        "unit": cloud.unit, "eye": cloud.camera.eye, "look": cloud.camera.look, "fov": cloud.camera.fov,
                        "centre": cloud.camera.centre, "fog": cloud.fog, "sizeAt": cloud.sizeAt, "ambient": cloud.ambient,
                        "back": cloud.back, "lit": cloud.lit, "emitters": cloud.emitters,
                    ]
                    if let light = cloud.light { head["light"] = light }
                    switch cloud.camera.motion {
                    case nil: break
                    case .turn(let ticks, let pivot, let reverse)?:
                        head["motion"] = ["kind": "turn", "ticks": ticks, "pivot": pivot, "reverse": reverse] as [String: Any]
                    case .sway(let ticks, let degrees)?:
                        head["motion"] = ["kind": "sway", "ticks": ticks, "degrees": degrees] as [String: Any]
                    case .drift(let ticks, let along)?:
                        head["motion"] = ["kind": "drift", "ticks": ticks, "along": along] as [String: Any]
                    }
                    object["cloud"] = head
                }
            case .field(let name, let field, _, let follows):
                object = ["name": name]
                switch field {
                case .waves(let waves):
                    object["field"] = "waves@1"
                    var params: [String: Any] = [
                        "waves": waves.waves.map {
                            ["kx": $0.kx, "ky": $0.ky, "speed": $0.speed, "slope": $0.slope, "phase": $0.phase]
                        },
                        "caustic": waves.caustic, "live": waves.live, "shallow": waves.shallow,
                        "middle": waves.middle, "deep": waves.deep, "glint": waves.glint, "spark": waves.spark,
                        "dashBelow": waves.dashBelow,
                    ]
                    if let drops = waves.drops {
                        params["drops"] = [
                            "rate": drops.rate, "life": drops.life, "speed": drops.speed,
                            "wavelength": drops.wavelength, "strength": drops.strength,
                        ]
                    }
                    object["params"] = params
                case .tone(let tone):
                    object["field"] = "tone@1"
                    let from: Any = switch tone.from {
                    case .top: "top"
                    case .left: "left"
                    case .point(let column, let row): ["column": column, "row": row]
                    }
                    object["params"] = [
                        "from": from, "length": tone.length,
                        "ramp": tone.ramp.map { ["at": $0.at, "ink": $0.ink, "mark": $0.mark.rawValue, "size": $0.size] },
                    ] as [String: Any]
                case .particles(let particles):
                    object["field"] = "particles@1"
                    var params: [String: Any] = [
                        "count": particles.count, "velocity": particles.velocity, "spread": particles.spread,
                        "life": particles.life, "mark": particles.mark.rawValue, "size": particles.size,
                        "ink": particles.ink, "over": particles.over,
                    ]
                    if let area = particles.area {
                        params["area"] = ["column": area.column, "row": area.row, "columns": area.columns, "rows": area.rows]
                    }
                    if let fade = particles.fade { params["fade"] = fade }
                    if let tail = particles.tail { params["tail"] = tail }
                    if let along = particles.along { params["along"] = along }
                    if let sway = particles.sway { params["sway"] = ["amount": sway.amount, "period": sway.period] }
                    if let free = particles.free {
                        var object: [String: Any] = [
                            "size": free.size, "sizeSpread": free.sizeSpread, "add": free.add, "weight": free.weight,
                        ]
                        if let glow = free.glow { object["glow"] = ["strength": glow.strength, "reach": glow.reach.rawValue] }
                        params["free"] = object
                    }
                    object["params"] = params
                }
                if !follows.isEmpty {
                    object["follows"] = follows.map {
                        ["of": $0.of.rawValue, "param": $0.param, "from": $0.from, "to": $0.to, "low": $0.low, "high": $0.high]
                            as [String: Any]
                    }
                }
            }
            if !entry.when.isEmpty { object["when"] = entry.when }
            stack.append(object)
        }
        // A 3 × 3 cell is the one a file without `cell` has, and is written without it.
        var canvas: [String: Any] = [
            "columns": theme.canvas.columns, "rows": theme.canvas.rows, "anchor": theme.canvas.anchor.rawValue,
        ]
        if theme.canvas.cell != .standard { canvas["cell"] = [theme.canvas.cell.width, theme.canvas.cell.height] }
        var head: [String: Any] = [
            "format": format, "name": theme.name, "title": theme.title, "author": theme.author,
            "license": theme.license, "version": theme.version,
            "canvas": canvas,
            "rim": theme.rim.map { ["elevation": $0.elevation, "alpha": $0.alpha] },
            "inks": ["stops": theme.inks.stops.map {
                ["elevation": $0.elevation, "side": $0.side.rawValue, "colours": $0.colours.map(\.hex)] as [String: Any]
            }],
            "stack": stack,
        ]
        if let glow = theme.glow {
            var object: [String: Any] = ["haze": glow.haze]
            for reach in [GlyphReach.near, .wide] {
                if let spread = glow.spread(reach) { object[reach.rawValue] = ["reach": spread.reach, "gain": spread.gain] }
            }
            head["glow"] = object
        }
        guard JSONSerialization.isValidJSONObject(head) else {
            throw GlyphFileError("the head holds a number JSON cannot (not finite)")
        }
        return try JSONSerialization.data(withJSONObject: head, options: [.sortedKeys])
    }
}

// MARK: The head, read strictly

/// One JSON object of the head: every key it has must be one of `keys`, and each value is read as the model needs it.
private struct GlyphHead {
    let object: [String: Any]
    let at: String

    init(_ value: Any?, at: String, keys: Set<String>, open: Bool = false) throws {
        guard let object = value as? [String: Any] else { throw GlyphFileError("\(at) is not an object") }
        if !open, let unknown = object.keys.sorted().first(where: { !keys.contains($0) }) {
            throw GlyphFileError("\(at): unknown key \"\(unknown)\"")
        }
        self.object = object
        self.at = at
    }

    func has(_ key: String) -> Bool { object[key] != nil }

    private func value(_ key: String) throws -> Any {
        guard let value = object[key] else { throw GlyphFileError("\(at): \(key) is missing") }
        return value
    }

    private func number(_ any: Any, _ key: String) throws -> NSNumber {
        guard let number = any as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
            throw GlyphFileError("\(at): \(key) is not a number")
        }
        return number
    }

    func string(_ key: String) throws -> String {
        guard let string = try value(key) as? String else { throw GlyphFileError("\(at): \(key) is not a string") }
        return string
    }

    func optionalString(_ key: String) throws -> String? { has(key) ? try string(key) : nil }

    func int(_ key: String) throws -> Int { try Self.int(number(value(key), key), at: "\(at): \(key)") }

    static func int(_ number: NSNumber, at: String) throws -> Int {
        let double = number.doubleValue
        guard double.rounded() == double, abs(double) <= 1e9 else { throw GlyphFileError("\(at) is not a whole number") }
        return Int(double)
    }

    func double(_ key: String) throws -> Double {
        let double = try number(value(key), key).doubleValue
        guard double.isFinite else { throw GlyphFileError("\(at): \(key) is not finite") }
        return double
    }

    func bool(_ key: String) throws -> Bool {
        guard let number = try value(key) as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
            throw GlyphFileError("\(at): \(key) is not true or false")
        }
        return number.boolValue
    }

    func list(_ key: String) throws -> [Any] {
        guard let list = try value(key) as? [Any] else { throw GlyphFileError("\(at): \(key) is not a list") }
        return list
    }

    func doubles(_ key: String) throws -> [Double] {
        try list(key).enumerated().map { i, any in
            let double = try number(any, "\(key)[\(i)]").doubleValue
            guard double.isFinite else { throw GlyphFileError("\(at): \(key)[\(i)] is not finite") }
            return double
        }
    }

    func ints(_ key: String) throws -> [Int] {
        try list(key).enumerated().map { i, any in
            try Self.int(number(any, "\(key)[\(i)]"), at: "\(at): \(key)[\(i)]")
        }
    }

    func strings(_ key: String) throws -> [String] {
        try list(key).enumerated().map { i, any in
            guard let string = any as? String else { throw GlyphFileError("\(at): \(key)[\(i)] is not a string") }
            return string
        }
    }

    func object(_ key: String, keys: Set<String>) throws -> GlyphHead {
        try GlyphHead(value(key), at: "\(at): \(key)", keys: keys)
    }

    func objects(_ key: String, keys: Set<String>) throws -> [GlyphHead] {
        try list(key).enumerated().map { i, any in try GlyphHead(any, at: "\(at): \(key)[\(i)]", keys: keys) }
    }

    func choice<T: RawRepresentable>(_ key: String, _: T.Type) throws -> T where T.RawValue == String {
        let word = try string(key)
        guard let value = T(rawValue: word) else { throw GlyphFileError("\(at): \(key) \"\(word)\" is not one the engine has") }
        return value
    }

    func mark(_ key: String) throws -> GlyphMark {
        let number = try int(key)
        guard let mark = GlyphMark(rawValue: number) else {
            throw GlyphFileError("\(at): \(key) \(number) is not a mark the engine has")
        }
        return mark
    }
}

/// The theme as the head describes it, its layers' cells still empty, and where each layer stands in the stack.
private struct GlyphShape {
    var theme: GlyphTheme
    var layers: [(entry: Int, cells: Int)] = []

    /// A layer's `cloud` object, as the model holds it; the judge holds its numbers to their bounds.
    static func cloud(_ c: GlyphHead) throws -> GlyphCloud {
        var motion: GlyphCloudMotion?
        if c.has("motion") {
            let m = try c.object("motion", keys: ["kind", "ticks", "pivot", "reverse", "degrees", "along"])
            let ticks = try m.int("ticks")
            let kind = try m.string("kind")
            let keys: Set<String>
            switch kind {
            case "turn": keys = ["kind", "ticks", "pivot", "reverse"]
            case "sway": keys = ["kind", "ticks", "degrees"]
            case "drift": keys = ["kind", "ticks", "along"]
            default: throw GlyphFileError("\(m.at): kind \"\(kind)\" is not a turn, a sway or a drift")
            }
            let strict = try GlyphHead(m.object, at: m.at, keys: keys)
            switch kind {
            case "turn": motion = .turn(ticks: ticks, pivot: try strict.doubles("pivot"), reverse: try strict.bool("reverse"))
            case "sway": motion = .sway(ticks: ticks, degrees: try strict.double("degrees"))
            default: motion = .drift(ticks: ticks, along: try strict.doubles("along"))
            }
        }
        return GlyphCloud(
            camera: GlyphCamera(
                eye: try c.doubles("eye"), look: try c.doubles("look"), fov: try c.double("fov"),
                centre: try c.doubles("centre"), motion: motion),
            unit: try c.double("unit"), fog: try c.doubles("fog"), sizeAt: try c.double("sizeAt"),
            light: c.has("light") ? try c.doubles("light") : nil, ambient: try c.double("ambient"),
            back: try c.double("back"), lit: try c.double("lit"), emitters: try c.int("emitters"))
    }

    init(_ json: [String: Any]) throws {
        let head = try GlyphHead(json, at: "head", keys: [
            "format", "name", "title", "author", "license", "version", "canvas", "rim", "inks", "stack", "glow",
        ])
        var glow: GlyphGlow?
        if head.has("glow") {
            let g = try head.object("glow", keys: ["near", "wide", "haze"])
            func spread(_ key: String) throws -> GlyphGlow.Spread? {
                guard g.has(key) else { return nil }
                let s = try g.object(key, keys: ["reach", "gain"])
                return .init(reach: try s.double("reach"), gain: try s.double("gain"))
            }
            glow = GlyphGlow(near: try spread("near"), wide: try spread("wide"), haze: g.has("haze") ? try g.double("haze") : 0)
        }
        let canvas = try head.object("canvas", keys: ["columns", "rows", "anchor", "cell"])
        var cell = GlyphCellSize.standard
        if canvas.has("cell") {
            let sides = try canvas.ints("cell")
            guard sides.count == 2 else {
                throw GlyphFileError("\(canvas.at): cell is \(sides.count) numbers, it must be 2 (its width and height)")
            }
            cell = GlyphCellSize(width: sides[0], height: sides[1])
        }
        let rim = try head.objects("rim", keys: ["elevation", "alpha"]).map {
            RimStop(elevation: try $0.double("elevation"), alpha: try $0.double("alpha"))
        }
        let inks = try head.object("inks", keys: ["stops"])
        let stops = try inks.objects("stops", keys: ["elevation", "side", "colours"]).map { stop in
            let colours = try stop.strings("colours")
            guard colours.count <= GlyphCaps.inks else {
                throw GlyphFileError("\(stop.at): \(colours.count) colours, over \(GlyphCaps.inks)")
            }
            return GlyphInks.Stop(
                elevation: try stop.double("elevation"), side: try stop.choice("side", GlyphInks.Side.self),
                colours: try colours.map { hex in
                    guard hex.count == 7, let rgb = RGB(hex: hex) else {
                        throw GlyphFileError("\(stop.at): colour \"\(hex)\" is not #rrggbb")
                    }
                    return rgb
                })
        }
        let entries = try head.list("stack")
        guard entries.count <= GlyphCaps.stack else {
            throw GlyphFileError("stack: \(entries.count) entries, over \(GlyphCaps.stack)")
        }
        var stack: [GlyphEntry] = []
        var layers: [(entry: Int, cells: Int)] = []
        for (i, any) in entries.enumerated() {
            let at = "stack[\(i)]"
            guard let object = any as? [String: Any] else { throw GlyphFileError("\(at) is not an object") }
            if object["layer"] != nil {
                let entry = try GlyphHead(object, at: at, keys: [
                    "layer", "kind", "every", "frames", "block", "when", "enter", "exit", "on", "count", "emit", "free", "cloud",
                ])
                let cloud = entry.has("cloud") ? try Self.cloud(entry.object("cloud", keys: [
                    "unit", "eye", "look", "fov", "centre", "motion", "fog", "sizeAt", "light", "ambient", "back", "lit",
                    "emitters",
                ])) : nil
                let free = entry.has("free") ? try entry.bool("free") : false
                let recordBytes = cloud != nil ? GlyphCloudPoint.bytes : free ? GlyphFreeMark.bytes : GlyphCell.bytes
                var emit: GlyphEmit?
                if entry.has("emit") {
                    let e = try entry.object("emit", keys: ["strength", "reach"])
                    emit = GlyphEmit(strength: try e.double("strength"), reach: try e.choice("reach", GlyphReach.self))
                }
                let name = try entry.string("layer")
                let named = "\(at) (\(name))"
                guard try entry.int("block") == layers.count else {
                    throw GlyphFileError("\(named): block \(try entry.int("block")), the layers' blocks go 0, 1, 2 in stack order")
                }
                var frames: [GlyphFrame] = []
                var cells = 0
                for (f, pair) in try entry.list("frames").enumerated() {
                    guard let pair = pair as? [Any], pair.count == 2, let shades = pair[0] as? NSNumber,
                          let puts = pair[1] as? NSNumber
                    else { throw GlyphFileError("\(named): frame \(f) is not [shades, puts]") }
                    let s = try GlyphHead.int(shades, at: "\(named): frame \(f)")
                    let p = try GlyphHead.int(puts, at: "\(named): frame \(f)")
                    guard s >= 0, p >= 0 else { throw GlyphFileError("\(named): frame \(f) has a count under 0") }
                    frames.append(GlyphFrame(first: cells, shades: s, puts: p))
                    cells += s + p
                    guard cells * recordBytes <= GlyphCaps.decodedBytes else {
                        throw GlyphFileError("\(named): its frames hold more cells than 16 MiB")
                    }
                }
                layers.append((stack.count, cells))
                stack.append(.layer(GlyphLayer(
                    name: name, kind: try entry.choice("kind", GlyphLayer.Kind.self), every: try entry.int("every"),
                    frames: frames, cells: Data(), when: entry.has("when") ? try entry.strings("when") : [],
                    enter: try entry.optionalString("enter"), exit: try entry.optionalString("exit"),
                    on: try entry.optionalString("on"), count: try entry.optionalString("count"), emit: emit, free: free, cloud: cloud)))
            } else if object["field"] != nil {
                let entry = try GlyphHead(object, at: at, keys: ["field", "name", "params", "when", "follows"])
                let name = try entry.string("name")
                let named = "\(at) (\(name))"
                let kind = try entry.string("field")
                let field: GlyphField
                switch kind {
                case "waves@1":
                    let p = try entry.object("params", keys: [
                        "waves", "caustic", "live", "shallow", "middle", "deep", "glint", "spark", "dashBelow", "drops",
                    ])
                    let waves = try p.list("waves")
                    guard waves.count <= GlyphCaps.waves else {
                        throw GlyphFileError("\(named): \(waves.count) waves, over \(GlyphCaps.waves)")
                    }
                    let caustic = try p.doubles("caustic")
                    guard caustic.count == 4 else {
                        throw GlyphFileError("\(named): a caustic of \(caustic.count) numbers, it must be 4")
                    }
                    field = .waves(GlyphWaves(
                        waves: try p.objects("waves", keys: ["kx", "ky", "speed", "slope", "phase"]).map {
                            .init(kx: try $0.double("kx"), ky: try $0.double("ky"), speed: try $0.double("speed"),
                                  slope: try $0.double("slope"), phase: try $0.double("phase"))
                        },
                        caustic: caustic, live: try p.double("live"), shallow: try p.int("shallow"),
                        middle: try p.int("middle"), deep: try p.int("deep"), glint: try p.int("glint"),
                        spark: try p.double("spark"), dashBelow: try p.double("dashBelow"),
                        drops: p.has("drops") ? try {
                            let d = try p.object("drops", keys: ["rate", "life", "speed", "wavelength", "strength"])
                            return .init(
                                rate: try d.double("rate"), life: try d.double("life"), speed: try d.double("speed"),
                                wavelength: try d.double("wavelength"), strength: try d.double("strength"))
                        }() : nil))
                case "tone@1":
                    let p = try entry.object("params", keys: ["from", "length", "ramp"])
                    let from: GlyphTone.From
                    switch p.object["from"] {
                    case let word as String where word == "top": from = .top
                    case let word as String where word == "left": from = .left
                    case let word as String: throw GlyphFileError("\(named): from \"\(word)\" is not top, left or a point")
                    default:
                        let point = try p.object("from", keys: ["column", "row"])
                        from = .point(column: try point.int("column"), row: try point.int("row"))
                    }
                    let ramp = try p.list("ramp")
                    guard ramp.count <= GlyphCaps.rampSteps else {
                        throw GlyphFileError("\(named): a ramp of \(ramp.count) steps, over \(GlyphCaps.rampSteps)")
                    }
                    field = .tone(GlyphTone(
                        from: from, length: try p.double("length"),
                        ramp: try p.objects("ramp", keys: ["at", "ink", "mark", "size"]).map {
                            .init(at: try $0.double("at"), ink: try $0.int("ink"), mark: try $0.mark("mark"),
                                  size: try $0.int("size"))
                        }))
                case "particles@1":
                    let p = try entry.object("params", keys: [
                        "count", "area", "velocity", "spread", "life", "mark", "size", "ink", "over", "fade", "tail",
                        "along", "sway", "free",
                    ])
                    var area: GlyphParticles.Area?
                    if p.has("area") {
                        let a = try p.object("area", keys: ["column", "row", "columns", "rows"])
                        area = .init(column: try a.int("column"), row: try a.int("row"), columns: try a.int("columns"),
                                     rows: try a.int("rows"))
                    }
                    let velocity = try p.doubles("velocity")
                    guard velocity.count == 2 else {
                        throw GlyphFileError("\(named): a velocity of \(velocity.count) numbers, it must be 2 (x and y)")
                    }
                    field = .particles(GlyphParticles(
                        count: try p.int("count"), area: area, velocity: velocity, spread: try p.double("spread"),
                        life: try p.double("life"), mark: try p.mark("mark"), size: try p.int("size"),
                        ink: try p.int("ink"), over: try p.bool("over"),
                        fade: p.has("fade") ? try p.doubles("fade") : nil,
                        tail: p.has("tail") ? try p.int("tail") : nil,
                        along: p.has("along") ? try p.bool("along") : nil,
                        sway: p.has("sway") ? try {
                            let sway = try p.object("sway", keys: ["amount", "period"])
                            return .init(amount: try sway.double("amount"), period: try sway.double("period"))
                        }() : nil,
                        free: p.has("free") ? try {
                            let free = try p.object("free", keys: ["size", "sizeSpread", "add", "weight", "glow"])
                            return .init(
                                size: try free.double("size"), sizeSpread: try free.double("sizeSpread"),
                                add: try free.bool("add"), weight: try free.int("weight"),
                                glow: free.has("glow") ? try {
                                    let glow = try free.object("glow", keys: ["strength", "reach"])
                                    return GlyphEmit(
                                        strength: try glow.double("strength"), reach: try glow.choice("reach", GlyphReach.self))
                                }() : nil)
                        }() : nil))
                default:
                    throw GlyphFileError("\(named): field \"\(kind)\" is not one the engine has")
                }
                let follows = entry.has("follows")
                    ? try entry.objects("follows", keys: ["of", "param", "from", "to", "low", "high"]).map {
                        GlyphFollows(
                            of: try $0.choice("of", GlyphFollows.Of.self), param: try $0.string("param"),
                            from: try $0.double("from"), to: try $0.double("to"), low: try $0.double("low"),
                            high: try $0.double("high"))
                    } : []
                stack.append(.field(
                    name: name, field, when: entry.has("when") ? try entry.strings("when") : [], follows: follows))
            } else {
                throw GlyphFileError("\(at) is neither a layer nor a field")
            }
        }
        self.layers = layers
        theme = GlyphTheme(
            name: try head.string("name"), title: try head.string("title"), author: try head.string("author"),
            license: try head.string("license"), version: try head.string("version"),
            canvas: GlyphCanvas(
                columns: try canvas.int("columns"), rows: try canvas.int("rows"),
                anchor: try canvas.choice("anchor", GlyphCanvas.Anchor.self), cell: cell),
            rim: rim, inks: GlyphInks(stops: stops), stack: stack, glow: glow)
    }
}
