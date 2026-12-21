import Foundation

/// One entry of the stack that shows on a tick, and which of its frames.
public struct GlyphDraw: Equatable, Sendable {
    /// The index in the theme's stack.
    public var entry: Int
    /// Of a layer: one frame, or for `parts` the first n. Empty for a field.
    public var frames: Range<Int>

    public init(entry: Int, frames: Range<Int>) {
        self.entry = entry
        self.frames = frames
    }
}

/// Says which frame of which layer shows on a tick. Pure: the same ticks and conditions give the same answers, ticks
/// may be skipped or asked twice, and a tick lower than the last starts it again.
///
/// Its state: for each layer with `when`, whether it is hidden, entering (its `enter` clip playing since a tick) or
/// shown; the clips playing and the tick each began; the last stamp of each clip's event; and the last tick. A clip on
/// an event shows while its `when` holds, unless it `finishes`: then its `when` is tested once, when its event comes.
public struct GlyphPlayer: Sendable {
    private enum State: Equatable, Sendable { case hidden, entering(began: Int), shown }

    private let theme: GlyphTheme
    /// The stack index of each clip, by name.
    private let clipIndex: [String: Int]
    /// The clips named by some layer's `enter` or `exit`: they show only as that.
    private let named: Set<Int>
    /// The places of the `either` groups, each the range of its members' stack indices (R16).
    private let groups: [Range<Int>]

    private var states: [Int: State] = [:]
    /// The clips playing, by stack index, and the tick each began.
    private var plays: [Int: Int] = [:]
    /// The last stamp each `on` clip's event had.
    private var stamps: [Int: Date] = [:]
    private var lastTick: Int?
    private var lastDraws: [GlyphDraw] = []
    /// What showed on the last step, with every loop's frame left out.
    private var lastSignature: [GlyphDraw]?
    private var playingNow: Set<Int> = []
    private var clockedNow = false
    private var count = 0
    /// The inertia of the follows that decide what shows: a parts layer's `count` and `pick`.
    private var following = GlyphFollowing()

    public init(theme: GlyphTheme) {
        self.theme = theme
        var clips: [String: Int] = [:]
        for (i, entry) in theme.stack.enumerated() {
            if case .layer(let layer) = entry, layer.kind == .clip { clips[layer.name] = i }
        }
        clipIndex = clips
        named = Set(theme.layers.flatMap { [$0.enter, $0.exit].compactMap { $0.flatMap { clips[$0] } } })
        groups = theme.places.filter { theme.stack[$0.lowerBound].either != nil }
    }

    /// What shows on this tick, in stack order. `still`: clips are skipped and states change at once.
    public mutating func step(tick: Int, conditions: GlyphConditions, still: Bool) -> [GlyphDraw] {
        if let last = lastTick, tick < last {
            // The clock set back, or a restart: the scene opens again.
            states = [:]
            plays = [:]
            stamps = [:]
            following.reset()
            lastTick = nil
        }
        let first = lastTick == nil
        if still { plays = [:] }

        let held = holding(conditions)
        for (i, entry) in theme.stack.enumerated() {
            guard case .layer(let layer) = entry, layer.kind != .clip, !layer.when.isEmpty || layer.either != nil
            else { continue }
            let holds = held[i]
            let enter = layer.enter.flatMap { clipIndex[$0] }
            switch states[i] ?? .hidden {
            case .hidden:
                guard holds else { break }
                if let enter, !first, !still {
                    states[i] = .entering(began: tick)
                    plays[enter] = tick
                } else {
                    states[i] = .shown
                }
            case .entering(let began):
                if !holds {
                    if let enter, plays[enter] == began { plays[enter] = nil }
                    states[i] = .hidden
                    playExit(of: layer, at: tick, still: still)
                } else if still || !playing(enter, began: began, at: tick) {
                    states[i] = .shown
                }
            case .shown:
                if !holds {
                    states[i] = .hidden
                    playExit(of: layer, at: tick, still: still)
                }
            }
        }

        for (i, entry) in theme.stack.enumerated() {
            guard case .layer(let layer) = entry, layer.kind == .clip, let event = layer.on else { continue }
            let stamp = conditions.stamp(named: event)
            // A stamp already set when the scene opens is not an event: the scene opened into it. A clip that
            // finishes tests its `when` here, once: it begins only if it holds, and is then played to its end.
            if let stamp, stamp != stamps[i], !first, !still, !layer.finishes || conditions.holds(layer.when) {
                plays[i] = tick
            }
            stamps[i] = stamp
        }

        var draws: [GlyphDraw] = []
        var signature: [GlyphDraw] = []
        var playingNow: Set<Int> = []
        var clocked = false
        for (i, entry) in theme.stack.enumerated() {
            switch entry {
            case .field(_, _, let when, _):
                if conditions.holds(when) {
                    draws.append(GlyphDraw(entry: i, frames: 0..<0))
                    signature.append(draws.last!)
                }
            case .layer(let layer):
                if layer.kind == .clip, named.contains(i) || layer.on != nil {
                    guard let began = plays[i] else { continue }
                    let frame = (tick - began) / layer.every
                    guard frame < layer.frames.count, layer.on == nil || layer.finishes || conditions.holds(layer.when) else {
                        if frame >= layer.frames.count { plays[i] = nil }
                        continue
                    }
                    draws.append(GlyphDraw(entry: i, frames: frame..<frame + 1))
                    signature.append(draws.last!)
                    playingNow.insert(i)
                    clocked = true
                    continue
                }
                if !layer.when.isEmpty || layer.either != nil {
                    // A clip of its own, named by no one and on no event, shows by its `when` as a loop does.
                    let visible = layer.kind == .clip ? held[i] : states[i] == .shown
                    guard visible else { continue }
                }
                guard !layer.frames.isEmpty else { continue }
                switch layer.kind {
                case .still:
                    draws.append(GlyphDraw(entry: i, frames: 0..<1))
                    signature.append(draws.last!)
                case .loop, .clip:
                    let frame = Self.loopFrame(of: layer, tick: tick)
                    draws.append(GlyphDraw(entry: i, frames: frame..<frame + 1))
                    if layer.frames.count > 1 { clocked = true }
                    // A loop's own going round is not a change.
                    signature.append(GlyphDraw(entry: i, frames: 0..<0))
                case .parts:
                    let parts = parts(of: layer, at: i, tick: tick, conditions: conditions)
                    guard !parts.isEmpty else { continue }
                    draws.append(GlyphDraw(entry: i, frames: parts))
                    signature.append(draws.last!)
                }
            }
        }

        if signature != lastSignature {
            count += 1
            lastSignature = signature
        }
        self.playingNow = playingNow
        clockedNow = clocked
        lastDraws = draws
        lastTick = tick
        return draws
    }

    /// The names of the layers and fields that showed on the last step, clips playing left out.
    public var shown: [String] {
        lastDraws.filter { !playingNow.contains($0.entry) }.map { theme.stack[$0.entry].name }
    }

    /// The clips playing on the last step.
    public var playing: [String] {
        lastDraws.filter { playingNow.contains($0.entry) }.map { theme.stack[$0.entry].name }
    }

    /// Whether the last step showed a layer whose frame the tick chooses: a loop of more than one frame, or a clip in
    /// play. A scene whose player is not clocked may rest (R8).
    public var clocked: Bool { clockedNow }

    /// A number that changes when what shows changes other than by a loop's own going round.
    public var revision: Int { count }

    /// The frame of a loop that a tick shows: `(tick / every) % frames.count`.
    public static func loopFrame(of layer: GlyphLayer, tick: Int) -> Int {
        guard !layer.frames.isEmpty else { return 0 }
        let n = layer.frames.count
        return ((tick / max(layer.every, 1)) % n + n) % n
    }

    /// Whether each entry's `when` holds, by stack index (R16): a member of an `either` group holds only when its own
    /// `when` does and no earlier member's of its group does, and one without `when` always holds. An entry of no group
    /// holds by its `when` alone.
    private func holding(_ conditions: GlyphConditions) -> [Bool] {
        var held = theme.stack.map { conditions.holds($0.when) }
        for place in groups {
            var taken = false
            for i in place {
                if taken { held[i] = false } else if held[i] { taken = true }
            }
        }
        return held
    }

    /// The parts a parts layer shows: with a `pick` follow that one alone, with a `count` follow its first so many,
    /// each its value rounded to a whole one and held to the layer's frames (R24); else the first `count` gives, or
    /// all of them.
    private mutating func parts(of layer: GlyphLayer, at i: Int, tick: Int, conditions: GlyphConditions) -> Range<Int> {
        let frames = layer.frames.count
        let seconds = Double(tick) / Double(GlyphCaps.ticksASecond)
        func followed(_ what: GlyphFollowTarget) -> Double? {
            guard let follow = layer.follows.first(where: { $0.what == what })?.follow else { return nil }
            let value = following.value(
                follow, key: GlyphFollowing.key(entry: i, what), conditions: conditions, seconds: seconds)
            return value.isFinite ? value.rounded() : 0
        }
        if let pick = followed(.pick) {
            guard frames > 0 else { return 0..<0 }
            let k = Int(min(max(pick, 0), Double(frames - 1)))
            return k..<k + 1
        }
        if let count = followed(.count) { return 0..<Int(min(max(count, 0), Double(frames))) }
        let n = layer.count.flatMap(GlyphCount.init(rawValue:))
            .map { min(max(conditions.count($0), 0), frames) } ?? frames
        return 0..<n
    }

    /// Whether the clip at `index`, begun at `began`, still has a frame to show on `tick`.
    private func playing(_ index: Int?, began: Int, at tick: Int) -> Bool {
        guard let index, case .layer(let clip) = theme.stack[index] else { return false }
        return (tick - began) / clip.every < clip.frames.count
    }

    private mutating func playExit(of layer: GlyphLayer, at tick: Int, still: Bool) {
        guard !still, let exit = layer.exit.flatMap({ clipIndex[$0] }) else { return }
        plays[exit] = tick
    }
}
