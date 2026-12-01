import Foundation

/// What forcing an event needs whatever forces it, `cozydev-theme shot --event` or the app's remote: how long a
/// kind lasts, and the seed it is forced with.
extension SkyEvents {
    /// A forced kind that neither the engine nor the theme gives a length.
    public static let forcedOtherSeconds: TimeInterval = 60

    /// The engine's schedules, then the theme's, then a theme script that one of its kinds starts; the shooting
    /// star's 0.9 s, and the satellite's minute (solar-clawd only ever forces it, events.ts:122).
    public static func forcedLength(of kind: String, doc: SceneDoc) -> TimeInterval {
        if let schedule = (engine + doc.schedules).first(where: { $0.kind == kind }) { return schedule.seconds }
        switch kind {
        case "shootingStar": return 0.9
        case "satellite": return 60
        default: break
        }
        for name in doc.scripts.keys.sorted() {
            guard let script = doc.scripts[name], script.schedules.contains(kind) else { continue }
            let total = script.steps.reduce(0) { $0 + ($1.seconds.isFinite ? max(0, $1.seconds) : 0) }
            if total > 0 { return total }
        }
        return forcedOtherSeconds
    }

    /// A seed of the kind's name alone (FNV-1a, below 1000 as the slots' are), so the same kind is forced the same.
    public static func forcedSeed(_ kind: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in kind.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return Int(hash % 1000)
    }
}
