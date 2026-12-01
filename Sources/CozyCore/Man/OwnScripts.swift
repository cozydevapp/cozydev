import Foundation

/// What the man does of his own accord, strongest first when more than one is due.
public enum OwnScript: String, CaseIterable, Sendable { case welcome, pack, conjure, tea, yawn }

/// cozydev's own scripts for the man: when each is due, and the steps the director's script machinery plays. They
/// are a theme's script steps, so a place, a pose and a held frame are all they say; the director starts them last
/// and lets everything of the theme's take him from them (`Director.updateScripts`).
enum OwnScripts {
    /// The tea break: the first comes `teaFirst` into the agent's unbroken work and the next every `teaEvery` after
    /// it; he sits for `teaSeconds`; a pause that cannot start within `teaGrace` of being due is skipped.
    static let teaFirst: TimeInterval = 180, teaEvery: TimeInterval = 600
    static let teaSeconds: TimeInterval = 120, teaGrace: TimeInterval = 120

    /// How long he reads before he turns a page, and from there before he sips: something at least every 20 s.
    static let teaReads: (toTurn: TimeInterval, toSip: TimeInterval) = (12, 13.8)
    /// `sit`'s frames and how long each is held: he reads in frame 0, a page turns in frame 1, and a sip is the
    /// cup lifted, sipped from and lowered.
    static let teaReading = 0
    static let teaTurn: [(frame: Int, seconds: TimeInterval)] = [(1, 0.4)]
    static let teaSip: [(frame: Int, seconds: TimeInterval)] = [(2, 0.5), (3, 0.9), (2, 0.4)]

    /// The pause that may start now: slot n starts teaFirst + n × teaEvery into the work and may start for teaGrace.
    static func teaSlot(worked: TimeInterval) -> Int? {
        guard worked.isFinite, worked >= teaFirst else { return nil }
        let slot = Int(min((worked - teaFirst) / teaEvery, 1e9).rounded(.down))
        return worked - teaFirst - Double(slot) * teaEvery <= teaGrace ? slot : nil
    }

    /// How long a welcome or a yawn that is due waits for him to stand calmly, on the world's clock for one asked
    /// for at a moment and on the scene's for a yawn of the night; after it, it is dropped.
    static let wait: TimeInterval = 10

    /// How long he waves you welcome.
    static let welcomeSeconds: TimeInterval = 1.5

    /// The yawns of a late night: yawn n, from 1, is due `yawnEvery` × n into the scene's clock, moved by up to
    /// `yawnJitter` either way, so they come 5 to 10 minutes apart; and only while you typed in cozydev within
    /// `typedWithin`.
    static let yawnEvery: TimeInterval = 450, yawnJitter: TimeInterval = 75
    static let typedWithin: TimeInterval = 300
    /// `yawn`'s frames and how long each is held: the breath in, wide with his hand at his mouth, settling.
    static let yawnFrames: [(frame: Int, seconds: TimeInterval)] = [(0, 0.3), (1, 0.9), (2, 0.3)]

    /// The packing: he puts things in the jar, `pack`'s frames 0 and 1 by turns, `packTurn` each for
    /// `packPutting`, and then ties it shut, frame 2, for `packTying`. In a theme with no scene of its own for a
    /// compaction he packs from its start until `packAfter` past its end.
    static let packTurn: TimeInterval = 0.5, packPutting: TimeInterval = 4, packTying: TimeInterval = 1
    static let packAfter: TimeInterval = 8

    /// The conjuring: he walks to the garden at most once in `conjureEvery`, counted from his setting off, and a
    /// commit waits at most `conjureGrace` for him before it comes up of itself. His arms are up for
    /// `conjureArms` and he looks at what came up for `conjureLook`.
    static let conjureEvery: TimeInterval = 600, conjureGrace: TimeInterval = 120
    static let conjureArms: TimeInterval = 2, conjureLook: TimeInterval = 1
    /// His arms are out `conjureSparksAfter` into his gesture, and the sparks begin with them. The first mushroom
    /// begins `conjureRiseAfter` into the gesture, and a mushroom's sprout takes `conjureSprout`.
    static let conjureSparksAfter: TimeInterval = 0.3
    static let conjureRiseAfter: TimeInterval = 0.4, conjureSprout: TimeInterval = 0.5
    /// `conjure`'s frames after the first, by turns for the rest of `conjureArms`: his arms out, and stretched.
    static let conjureTurns = [1, 2, 1, 2]
    /// A window whose count was last seen longer ago than this was not drawn, and shows the whole garden at once.
    static let conjureGap: TimeInterval = 120

    /// The time between two of `n` mushrooms that come up at one gesture: 0.3 s, and less when they are more
    /// than four, so that the last one stands grown as his arms go down (0.275 for five, 0.1 for twelve).
    static func conjureStep(waiting n: Int) -> TimeInterval {
        guard n > 1 else { return 0.3 }
        return min(0.3, (conjureArms - conjureRiseAfter - conjureSprout) / Double(n - 1))
    }

    /// When yawn n of a late night is due, on the scene's clock: n × `yawnEvery`, moved by a hash of n and the
    /// seed, as the director's glances are.
    static func yawnStart(_ n: Int, seed: UInt64) -> TimeInterval {
        Double(n) * yawnEvery + yawnJitter * (2 * FaceChooser.unit(n, seed: seed ^ 0x2A2A_5EED) - 1)
    }

    /// The yawn of a late night that may start at `t` on the scene's clock: the one due at most `wait` ago.
    static func yawnDue(at t: TimeInterval, seed: UInt64) -> Int? {
        guard t.isFinite, t >= 0 else { return nil }
        let slot = Int(min(t / yawnEvery, 1e9).rounded(.down))
        for n in max(slot - 1, 1)...max(slot + 1, 1) {
            let start = yawnStart(n, seed: seed)
            if t >= start && t <= start + wait { return n }
        }
        return nil
    }

    /// The scene time the face's clock counts from through a yawn that began at `start`, so that `zz` shows its
    /// one z through the breath in and gets its second on the tick his mouth opens wide. The wide frame, where
    /// his hand covers most of the one z, so shows the two for as long as the face holds a frame, 2/3 s of its
    /// 0.9 s; the one z is back for the rest of it and, whole again, as he settles.
    static func zzSince(yawnFrom start: TimeInterval) -> TimeInterval {
        start + yawnFrames[0].seconds - 1 / ManSprites.faceFrameRate(.zz)
    }

    /// The steps of one of his own. The tea's first step names the tea place, so it waits for him there as any
    /// step at a place does, and its seconds run from when he sits; without a tea place no step names one and he
    /// sits where he stands. From there `teaSeconds` in `sit`: reading, with a page turn and a sip in turn. The
    /// welcome, the packing and the yawn name no place, so he does them where he stands: the welcome is `wave` on
    /// the clock's frames for `welcomeSeconds`, the yawn `yawnFrames`, and the packing the putting and then the
    /// tying.
    ///
    /// The conjuring's first step names the place he conjures at and waits for him there: `conjure`'s frame 0
    /// for `conjureSparksAfter`, his arms on their way out, then `conjureTurns` for the rest of `conjureArms`,
    /// and `look` for `conjureLook`. Without a place it has no steps: he conjures nowhere else.
    ///
    /// With a `rail` the tea is drunk standing instead: he pours at the table (`teaPour`, the first step naming the
    /// tea place and `teaFacingRight`), then goes to each spot in turn and spends an equal share of what is left
    /// of `teaSeconds` there, leaning with the mug (`cup`, on the clock's frames, for `teaLeans`) and sipping
    /// (`teaRailSip`) over and over. A sip is not begun unless it fits whole, so a spot's last step is always a
    /// `cup` that takes the rest. He keeps the mug at the end: the director holds it in his hand until a door takes
    /// him out of sight (`Director.mugInHand`). A first spot at the tea place names no place, since he is there
    /// already. Without a rail the tea is the seated one.
    static func steps(
        _ own: OwnScript, teaPlace: String?, conjurePlace: String? = nil, rail: [RailSpot] = [],
        teaFacingRight: Bool? = nil
    ) -> [ScriptStep] {
        if own == .tea, !rail.isEmpty {
            return railTeaSteps(teaPlace: teaPlace, rail: rail, teaFacingRight: teaFacingRight)
        }
        switch own {
        case .welcome: return [ScriptStep(seconds: welcomeSeconds, pose: .wave)]
        case .yawn: return yawnFrames.map { ScriptStep(seconds: $0.seconds, pose: .yawn, frame: $0.frame) }
        case .pack:
            let turns = Int((packPutting / packTurn).rounded())
            return (0..<turns).map { ScriptStep(seconds: packTurn, pose: .pack, frame: $0 % 2) }
                + [ScriptStep(seconds: packTying, pose: .pack, frame: 2)]
        case .conjure:
            guard let conjurePlace else { return [] }
            let turn = (conjureArms - conjureSparksAfter) / Double(conjureTurns.count)
            return [ScriptStep(seconds: conjureSparksAfter, place: conjurePlace, pose: .conjure, frame: 0)]
                + conjureTurns.map { ScriptStep(seconds: turn, pose: .conjure, frame: $0) }
                + [ScriptStep(seconds: conjureLook, pose: .look)]
        case .tea: break
        }
        var steps: [ScriptStep] = []
        var left = teaSeconds
        func hold(_ frame: Int, _ seconds: TimeInterval) {
            let seconds = min(seconds, left)
            // What is left of the two minutes after the sums' rounding is no step.
            guard seconds > 1e-6 else { return }
            steps.append(ScriptStep(seconds: seconds, place: steps.isEmpty ? teaPlace : nil, pose: .sit, frame: frame))
            left -= seconds
        }
        var turns = true
        while left > 1e-6 {
            hold(teaReading, turns ? teaReads.toTurn : teaReads.toSip)
            for move in turns ? teaTurn : teaSip { hold(move.frame, move.seconds) }
            turns.toggle()
        }
        return steps
    }

    // MARK: The tea at a railing

    /// His pouring at the table, frame by frame.
    static let teaPour: [(frame: Int, seconds: TimeInterval)] = [(0, 0.6), (1, 0.5), (2, 1.3), (1, 0.35), (3, 0.7)]
    /// How long he leans between two sips, and a sip: the mug lifted, sipped from and lowered.
    static let teaLeans: TimeInterval = 10
    static let teaRailSip: [(frame: Int, seconds: TimeInterval)] = [(0, 0.45), (1, 1.0), (0, 0.4)]

    private static func railTeaSteps(teaPlace: String?, rail: [RailSpot], teaFacingRight: Bool?) -> [ScriptStep] {
        var steps: [ScriptStep] = []
        for (i, move) in teaPour.enumerated() {
            steps.append(ScriptStep(
                seconds: move.seconds, place: i == 0 ? teaPlace : nil, pose: .pour, frame: move.frame,
                facingRight: i == 0 ? teaFacingRight : nil))
        }
        let poured = teaPour.reduce(0) { $0 + $1.seconds }
        let share = (teaSeconds - poured) / Double(rail.count)
        let sipSeconds = teaRailSip.reduce(0) { $0 + $1.seconds }
        for (i, spot) in rail.enumerated() {
            var left = share
            var first = true
            func add(_ pose: ManPose, _ seconds: TimeInterval, _ frame: Int?) {
                // He is at the tea place already after the pour, so a first spot there needs no walk.
                let named = first && !(i == 0 && spot.place == teaPlace)
                steps.append(ScriptStep(
                    seconds: seconds, place: named ? spot.place : nil, pose: pose, frame: frame,
                    facingRight: first ? spot.facingRight : nil))
                first = false
            }
            while true {
                // Lean for a full `teaLeans` only if a sip fits whole after it; otherwise the rest is one lean.
                guard left > teaLeans + sipSeconds + 1e-6 else {
                    add(.cup, left, nil)
                    break
                }
                add(.cup, teaLeans, nil)
                for move in teaRailSip { add(.sip, move.seconds, move.frame) }
                left -= teaLeans + sipSeconds
            }
        }
        return steps
    }
}
