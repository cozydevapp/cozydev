import Foundation

/// What the man's face shows: only the eyes change on the dark screen. Each face is baked into his sheets as the
/// frames `face-<case>` (`ManSprites.face`). `zz` is his yawn's: a small z where an eye was, and then a second beside
/// it.
public enum ManFace: String, CaseIterable, Sendable {
    case rest, blink, asking, done, command, edit, read, web, other, lookUp, happy, sleep, zz

    /// The face a tool shows while the agent uses it; no tool is the rest face.
    public static func of(_ tool: ToolKind) -> ManFace {
        switch tool {
        case .none: return .rest
        case .command: return .command
        case .edit: return .edit
        case .read: return .read
        case .web: return .web
        case .other: return .other
        }
    }
}

/// Picks the man's face from what the selected tab's agent does, strongest first: sleep, `zz` while he yawns, the
/// happy face after the klump comes home, a glance up at it, a question or a finish, the tool, a blink, and rest.
///
/// It keeps only what it must remember to hold a face for its time: the tool shown and since when, and when the
/// agent last finished. The blinks are fixed by the time alone, so the same `t` always gives the same answer.
public struct FaceChooser: Sendable {
    /// How long a tool's face holds from its last change, so a quick run of tools does not flicker.
    public static let toolHold: TimeInterval = 1.5
    /// How long the quick `^ ^` of a finish shows.
    public static let doneShown: TimeInterval = 1.0
    /// How long a blink lasts.
    public static let blinkLength: TimeInterval = 0.15
    /// The blinks come about this often, each one moved by up to `blinkJitter` either way, so the gaps between them
    /// are 4–6 s.
    public static let blinkEvery: TimeInterval = 5
    public static let blinkJitter: TimeInterval = 0.5

    /// What moves the blinks; two choosers with the same seed blink together.
    public var seed: UInt64

    private var shownTool: ToolKind = .none
    private var toolSince = -Double.infinity
    private var lastWaiting: SceneSignals.Waiting = .none
    private var doneSince: TimeInterval?

    public init(seed: UInt64 = 0) {
        self.seed = seed
    }

    public mutating func face(
        signals: SceneSignals, asleep: Bool, yawning: Bool = false, glanceUntil: TimeInterval?,
        happyUntil: TimeInterval?, at t: TimeInterval
    ) -> ManFace {
        // What is remembered is noted whatever wins, so a tool or a finish that began under another face is timed
        // from when it really began.
        if signals.tool != shownTool && t - toolSince >= Self.toolHold {
            shownTool = signals.tool
            toolSince = t
        }
        if signals.waiting == .done && lastWaiting != .done { doneSince = t }
        lastWaiting = signals.waiting

        if asleep { return .sleep }
        if yawning { return .zz }
        if let until = happyUntil, t < until { return .happy }
        if let until = glanceUntil, t < until { return .lookUp }
        switch signals.waiting {
        case .asking: return .asking
        case .done:
            if let since = doneSince, t - since < Self.doneShown { return .done }
        case .none: break
        }
        if shownTool != .none { return ManFace.of(shownTool) }
        return blinking(at: t) ? .blink : .rest
    }

    /// Whether `t` falls in a blink. Blink n starts at n × `blinkEvery`, moved by a hash of n and the seed; a start
    /// can fall into the slot before or after its own, so the three slots round `t` are asked.
    func blinking(at t: TimeInterval) -> Bool {
        let slot = Int((t / Self.blinkEvery).rounded(.down))
        for n in (slot - 1)...(slot + 1) {
            let start = Double(n) * Self.blinkEvery + Self.blinkJitter * (2 * unit(n) - 1)
            if t >= start && t < start + Self.blinkLength { return true }
        }
        return false
    }

    private func unit(_ n: Int) -> Double { Self.unit(n, seed: seed) }

    /// A number in 0..<1 from slot n and the seed (SplitMix64).
    static func unit(_ n: Int, seed: UInt64) -> Double {
        var z = (UInt64(bitPattern: Int64(n)) ^ (seed &* 0xD1B5_4A32_D192_ED03)) &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
