import Foundation

// Small, rare things in the sky: balloons, planes, birds passing, a comet some
// nights. Which are up is a pure function of the time and the sky then. Each
// has a slot it may come once in, a chance that it does, a length and a
// condition. A port of solar-clawd's events.ts:93-119, 237-257 and 352-362.
// Slots are counted from the Unix epoch in UTC, so a clock change moves none.

public enum SunWhen: String, CaseIterable, Sendable, Codable { case day, night, low }

/// Every field that is set must hold. Shared by the engine's events and a theme's schedules.
public struct EventCondition: Equatable, Sendable, Codable {
    public var sun: SunWhen?
    public var clearAtMost: Double?
    public var windBelow: Double?
    public var windAtLeast: Double?
    public var windAtMost: Double?
    public var dry: Bool?
    public var months: [Int]?
    public var elevationAbove: Double?
    public var elevationBelow: Double?

    public init(
        sun: SunWhen? = nil, clearAtMost: Double? = nil, windBelow: Double? = nil,
        windAtLeast: Double? = nil, windAtMost: Double? = nil, dry: Bool? = nil,
        months: [Int]? = nil, elevationAbove: Double? = nil, elevationBelow: Double? = nil
    ) {
        self.sun = sun
        self.clearAtMost = clearAtMost
        self.windBelow = windBelow
        self.windAtLeast = windAtLeast
        self.windAtMost = windAtMost
        self.dry = dry
        self.months = months
        self.elevationAbove = elevationAbove
        self.elevationBelow = elevationBelow
    }
}

public struct SlotSchedule: Equatable, Sendable, Codable {
    public var kind: String
    public var salt: Int
    public var slotSeconds: Double
    public var chance: Double
    public var seconds: Double
    public var when: EventCondition
    /// The man's own activity, as his fishing is (Lighthouse's surf): its events start one of his scripts and are not sky
    /// events, so they stay out of the events' share of the time and have a share of their own.
    public var activity: Bool
    /// Small still things (fireflies): up to a quarter of the time, counted apart from the events' and the man's
    /// activities' shares.
    public var quiet: Bool

    public init(
        kind: String, salt: Int, slotSeconds: Double, chance: Double, seconds: Double,
        when: EventCondition, activity: Bool = false, quiet: Bool = false
    ) {
        self.kind = kind
        self.salt = salt
        self.slotSeconds = slotSeconds
        self.chance = chance
        self.seconds = seconds
        self.when = when
        self.activity = activity
        self.quiet = quiet
    }
}

public struct ActiveEvent: Equatable, Sendable {
    public var kind: String
    public var seed: Int
    public var age: TimeInterval
    public var length: TimeInterval
    /// The number of the slot it came in, counted from the epoch: scripts that share its schedule take turns by it.
    /// A forced event counts its forcings instead.
    public var slot: Int

    public init(kind: String, seed: Int, age: TimeInterval, length: TimeInterval, slot: Int = 0) {
        self.kind = kind
        self.seed = seed
        self.age = age
        self.length = length
        self.slot = slot
    }
}

/// What an event's condition may look at. `month` is the local month (1...12).
public struct EventContext: Equatable, Sendable {
    public var sunElevation: Double
    public var sky: SkyKind
    public var greyness: Double
    public var wind: Double
    public var month: Int

    public init(sunElevation: Double, sky: SkyKind, greyness: Double, wind: Double, month: Int) {
        self.sunElevation = sunElevation
        self.sky = sky
        self.greyness = greyness
        self.wind = wind
        self.month = month
    }
}

public enum SkyEvents {
    /// The kinds of event the engine draws itself (SceneEngine's `EngineEvent`; a test there holds the two the same).
    /// A theme's schedule of one of these kinds is drawn by the engine whatever it is marked.
    public static let engineKinds: Set<String> = [
        "shootingStar", "satellite", "christmasStar", "comet", "constellation", "rainbow", "iss", "confetti", "witch",
        "feathers", "flag", "maypole", "blossom", "luciaTrain", "sleigh", "fireworks", "balloon", "birds", "plane", "kite",
        "leaves",
    ]

    private static let minute = 60.0
    private static let hour = 3600.0
    private static let day = 86400.0

    /// The salts are each one's place in the list from before the dolphins
    /// left it for the theme Lighthouse (7 and 8 are theirs).
    public static let engine: [SlotSchedule] = [
        SlotSchedule(
            kind: "balloon", salt: 0, slotSeconds: 3 * hour, chance: 1, seconds: 4 * minute,
            when: EventCondition(sun: .day, windBelow: 6, dry: true)),
        SlotSchedule(
            kind: "birds", salt: 1, slotSeconds: 40 * minute, chance: 1, seconds: 90,
            when: EventCondition(
                dry: true, months: [3, 4, 5, 8, 9, 10], elevationAbove: -3, elevationBelow: 15)),
        SlotSchedule(
            kind: "plane", salt: 2, slotSeconds: hour, chance: 1, seconds: 2 * minute,
            when: EventCondition(sun: .day, clearAtMost: 0.3)),
        SlotSchedule(
            kind: "kite", salt: 3, slotSeconds: hour, chance: 1, seconds: 5 * minute,
            when: EventCondition(sun: .day, windAtLeast: 6, windAtMost: 12, dry: true)),
        SlotSchedule(
            kind: "leaves", salt: 4, slotSeconds: hour, chance: 0.8, seconds: 3 * minute,
            when: EventCondition(windAtLeast: 5, months: [9, 10, 11], elevationAbove: -6)),
        SlotSchedule(
            kind: "blossom", salt: 5, slotSeconds: hour, chance: 0.8, seconds: 3 * minute,
            when: EventCondition(months: [5], elevationAbove: -6)),
        SlotSchedule(
            kind: "comet", salt: 6, slotSeconds: 60 * day, chance: 1, seconds: 3 * day,
            when: EventCondition(sun: .night, clearAtMost: 0.6)),
        SlotSchedule(
            kind: "constellation", salt: 9, slotSeconds: 3.5 * day, chance: 1, seconds: 10 * minute,
            when: EventCondition(sun: .night, clearAtMost: 0.5)),
    ]

    private static func holds(_ when: EventCondition, _ ctx: EventContext) -> Bool {
        let elevation = ctx.sunElevation
        if when.sun == .day && !(elevation > 2) { return false }
        if when.sun == .night && !(elevation < -8) { return false }
        if when.sun == .low && !(elevation > -3 && elevation < 15) { return false }
        if let most = when.clearAtMost, !(ctx.greyness <= most) { return false }
        if let below = when.windBelow, !(ctx.wind < below) { return false }
        if let least = when.windAtLeast, !(ctx.wind >= least) { return false }
        if let most = when.windAtMost, !(ctx.wind <= most) { return false }
        if when.dry == true && WeatherRules.isWet(ctx.sky) { return false }
        if let months = when.months, !months.contains(ctx.month) { return false }
        if let above = when.elevationAbove, !(elevation > above) { return false }
        if let below = when.elevationBelow, !(elevation < below) { return false }
        return true
    }

    private static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded(.down))
    }

    /// The events up at a moment: those of `schedules` whose slot holds one and
    /// whose condition holds.
    public static func active(_ schedules: [SlotSchedule], at date: Date, context: EventContext)
        -> [ActiveEvent]
    {
        let ms = milliseconds(date)
        var events: [ActiveEvent] = []
        for spec in schedules {
            let slotMs = Int64((spec.slotSeconds * 1000).rounded())
            let lengthMs = spec.seconds * 1000
            let slot = Int64((Double(ms) / Double(slotMs)).rounded(.down))
            let seed = SlotHash.hash(Int64(spec.salt) * 1_000_003 + slot * 7919 + 17)
            if SlotHash.rand(Int64(seed)) >= spec.chance { continue }
            let room = Double(slotMs) - lengthMs
            let start = slot * slotMs + Int64((SlotHash.rand(Int64(seed) + 1) * room).rounded(.down))
            let age = Double(ms - start)
            if age < 0 || age >= lengthMs || !holds(spec.when, context) { continue }
            events.append(
                ActiveEvent(
                    kind: spec.kind, seed: Int(seed % 1000), age: age / 1000,
                    length: spec.seconds, slot: Int(slot)))
        }
        return events
    }

    /// Shooting stars per hour: 0 unless night and greyness at most 0.3; 10 in
    /// the Perseids (11-13 Aug) and Geminids (13-14 Dec), otherwise 2.
    public static func shootingRate(at date: Date, context: EventContext, calendar: Calendar)
        -> Double
    {
        guard context.sunElevation < -8, context.greyness <= 0.3 else { return 0 }
        let parts = calendar.dateComponents([.month, .day], from: date)
        let month = parts.month ?? 0
        let dayOfMonth = parts.day ?? 0
        if month == 8 && dayOfMonth >= 11 && dayOfMonth <= 13 { return 10 }
        if month == 12 && dayOfMonth >= 13 && dayOfMonth <= 14 { return 10 }
        return 2
    }

    /// One shooting star at most per slot of 3600/rate s, 0.9 s long, seeded
    /// like the other events (salt 100, clear of the engine's and Lighthouse's).
    public static func shootingStar(at date: Date, rate: Double) -> ActiveEvent? {
        guard rate > 0 else { return nil }
        let spec = SlotSchedule(
            kind: "shootingStar", salt: 100, slotSeconds: 3600 / rate, chance: 1,
            seconds: 0.9, when: EventCondition())
        return active(
            [spec], at: date,
            context: EventContext(sunElevation: 0, sky: .clear, greyness: 0, wind: 0, month: 1)
        ).first
    }

    /// Rain within the last 30 minutes, dry now, and the sun between 0 and 42 degrees.
    public static func rainbow(lastRainAt: Date?, at date: Date, context: EventContext) -> Bool {
        guard let lastRainAt else { return false }
        let since = date.timeIntervalSince(lastRainAt)
        let isRecent = since >= 0 && since < 30 * 60
        return isRecent && !WeatherRules.isWet(context.sky) && context.sunElevation > 0
            && context.sunElevation < 42
    }

    /// Where a comet of this seed stands: a point among the stars that the seed picks, turning with the sky, held
    /// at least 4 degrees up so it is always seen.
    public static func cometPosition(seed: Int, at date: Date, place: Place) -> SkyPosition {
        let seed = Int64(seed)
        let at = Astro.horizontal(
            rightAscension: SlotHash.rand(seed) * 360,
            declination: 45 + 30 * SlotHash.rand(seed + 1), at: date, place: place)
        return SkyPosition(elevation: max(at.elevation, 4), azimuth: at.azimuth)
    }

    /// Sum of chance * seconds / slotSeconds: the share of time something is up.
    public static func liveliness(_ schedules: [SlotSchedule]) -> Double {
        schedules.reduce(0) { $0 + $1.chance * $1.seconds / $1.slotSeconds }
    }
}

/// common.ts's numbers on the CPU, wrapping as GLSL's int does: the engine draws its events with them, and the
/// director reads where a shooting star starts from the same seed.
public enum EventHash {
    public static func hashu(_ v: UInt32) -> UInt32 {
        var x = v
        x ^= x >> 16; x = x &* 0x7feb352d
        x ^= x >> 15; x = x &* 0x846ca68b
        x ^= x >> 16
        return x
    }

    public static func rand(_ n: Int32) -> Double { Double(hashu(UInt32(bitPattern: n)) >> 8) / 16_777_216 }
}

/// A shooting star's way across the sky, from its event's seed (events.ts:14-41).
public enum ShootingStar {
    /// Where it starts, across a layer `width` wide.
    public static func startX(seed: Int, width: Double) -> Double {
        let n = Int32(truncatingIfNeeded: seed)
        return width * (0.1 + 0.8 * EventHash.rand(n &* 3 &+ 2))
    }
}
