import Foundation

// One snapshot holds the whole world for a moment: the sun and moon, the
// weather as the scene shows it, the sky's events and days, the man's hours.
// The scene asks for one each frame. The values without weather follow
// solar-clawd's shader.ts:452-466.

public struct WorldInputs: Equatable, Sendable {
    public var place: Place = Astro.stockholm
    public var weather: Weather?
    public var weatherAt: Date?
    public var kp: Double?
    /// Each satellite's elements as the feed or the studio gives them, held to what an orbit can be only when they are
    /// read (`ISSOrbit.subpoint`, `ISSOrbit.pass`).
    public var satellites: [Satellite: OrbitElements] = [:]
    public var lastRainAt: Date?

    /// The station's elements, which the man's themes read for its pass.
    public var iss: OrbitElements? {
        get { satellites[.iss] }
        set { satellites[.iss] = newValue }
    }

    public init() {}

    /// The inputs with a weather and a Kp given in place of the feed's, as `COZYDEV_WEATHER` and `COZYDEV_KP` give
    /// them. The weather counts as fresh at `day`, the scene's own (the pinned moment when one is set, else the wall
    /// clock), so a pinned evening shows it however long after the launch it is. Both are held to what they can be,
    /// as the feed's are, and a Kp that is not a finite number is no Kp.
    public func overridden(weather: Weather?, kp: Double?, freshAt day: Date) -> WorldInputs {
        var inputs = self
        if let weather {
            inputs.weather = weather.held()
            inputs.weatherAt = day
        }
        if let kp, kp.isFinite { inputs.kp = WorldFeedParsing.heldKp(kp) }
        return inputs
    }
}

public struct WorldSnapshot: Equatable, Sendable {
    public var date: Date
    public var sun: SkyPosition
    public var arc: DayArc?
    public var moon: MoonState
    public var nightness: Double
    public var sky: SkyKind
    public var greyness: Double
    public var cover: Double
    public var temperature: Double
    /// m/s, faded over 6 s after a change.
    public var wind: Double
    public var precipitation: Int
    public var storm: Bool
    /// 0...1, moving over 3 s.
    public var stormAmount: Double
    /// Already times nightness.
    public var aurora: Double
    /// The engine's, the theme's and the shooting star.
    public var events: [ActiveEvent]
    public var skyDays: [ActiveSkyDay]
    public var occasion: Occasion?
    public var activity: DayActivity
    public var rainbow: Bool
    public var comet: SkyPosition?
    public var iss: ISSPass?
    /// Illumination over 0.95 and the moon up.
    public var fullMoon: Bool
    /// The hours 00, 01 and 02 by the snapshot's calendar: after midnight and before the man's bedtime, when he
    /// yawns if you are still typing.
    public var lateNight = false
    /// Set by the scene when the theme lets snow fall as rain: the snow is then wet to him, to the routine, to an
    /// item and to the klump, as the rain is.
    public var snowIsRain = false
    /// Where the snapshot was made, which the moon's bearing and the meteors' radiants are read from.
    public var place: Place = Astro.stockholm
    /// The feed's Kp as the aurora reads it, 0...9; nil while the feed has none.
    public var kp: Double? = nil
    /// Where each satellite with fresh elements an orbit can have stands over the earth; one without is not here.
    public var satellites: [Satellite: Subpoint] = [:]

    /// Drizzle, rain or thunder, and snow where it falls as rain: what makes him, and his things, wet.
    public var wet: Bool {
        switch sky {
        case .drizzle, .rain, .thunder: true
        case .snow: snowIsRain
        default: false
        }
    }
}

public struct WorldTracker {
    public static let staleWeather: TimeInterval = 6 * 3600
    static let windFade: TimeInterval = 6
    static let stormFade: TimeInterval = 3
    static let sleep: TimeInterval = 60
    /// How far back the clock may step and still be the same moment, as a wall clock is slewed; a longer step back
    /// is a jump.
    static let slew: TimeInterval = 1

    private var lastDate: Date?
    private var targetWind = 0.0
    private var windFrom = 0.0
    private var windChangedAt = Date.distantPast
    private var isStorm = false
    private var stormAmount = 0.0

    public init() {}

    private func shownWind(at date: Date) -> Double {
        let t = min(1, max(0, date.timeIntervalSince(windChangedAt) / Self.windFade))
        return windFrom + (targetWind - windFrom) * t
    }

    public mutating func snapshot(
        _ inputs: WorldInputs, at date: Date, calendar: Calendar, themeSchedules: [SlotSchedule]
    ) -> WorldSnapshot {
        var weather = inputs.weather
        if let weatherAt = inputs.weatherAt, date.timeIntervalSince(weatherAt) > Self.staleWeather {
            weather = nil
        }
        let place = inputs.place

        // Fades.
        let target = weather.map { ($0.wind * 2).rounded() / 2 } ?? 3
        // A jump forward past a sleep and a step back of more than a slewed second, as the remote's `at` moves the
        // scene's day, both finish the fades: the fade's start would otherwise lie ahead of the clock, and the
        // wind would stay the old one until the clock came round to it again.
        let step = lastDate.map { date.timeIntervalSince($0) }
        let elapsed = step.map { max(0, $0) }
        let finishing = step.map { $0 > Self.sleep || $0 < -Self.slew } ?? true
        if finishing {
            targetWind = target
            windFrom = target
            windChangedAt = date
        } else if target != targetWind {
            windFrom = shownWind(at: date)
            targetWind = target
            windChangedAt = date
        }
        // The amount moves toward the goal the storm flag had until now, so
        // the snapshot where the wind arrives still shows the old amount.
        let oldGoal = isStorm ? 1.0 : 0.0
        if finishing {
            stormAmount = WeatherRules.storm(was: isStorm, wind: target) ? 1 : 0
        } else if let elapsed {
            let step = elapsed / Self.stormFade
            stormAmount =
                stormAmount < oldGoal
                ? min(oldGoal, stormAmount + step) : max(oldGoal, stormAmount - step)
        }
        let nextStorm = WeatherRules.storm(was: isStorm, wind: target)
        isStorm = nextStorm
        lastDate = date

        // The sky.
        let sun = Astro.sun(at: date, place: place)
        let moon = Astro.moon(at: date, place: place)
        let nightness = Astro.nightness(sunElevation: sun.elevation)
        let sky = weather.map { WeatherRules.sky(code: $0.code) } ?? .clear
        let greyness = WeatherRules.greyness(weather)
        let context = EventContext(
            sunElevation: sun.elevation, sky: sky, greyness: greyness, wind: target,
            month: calendar.component(.month, from: date))
        var events = SkyEvents.active(SkyEvents.engine + themeSchedules, at: date, context: context)
        let rate = SkyEvents.shootingRate(at: date, context: context, calendar: calendar)
        if let star = SkyEvents.shootingStar(at: date, rate: rate) { events.append(star) }

        var comet: SkyPosition?
        if let event = events.first(where: { $0.kind == "comet" }) {
            comet = SkyEvents.cometPosition(seed: event.seed, at: date, place: place)
        }

        return WorldSnapshot(
            date: date, sun: sun, arc: Astro.dayArc(at: date, place: place), moon: moon,
            nightness: nightness, sky: sky, greyness: greyness,
            cover: weather.map { $0.cloudCover / 100 } ?? 0.3,
            temperature: weather.map { $0.temperature.rounded() } ?? 10,
            wind: shownWind(at: date), precipitation: WeatherRules.precipitation(sky),
            storm: isStorm, stormAmount: stormAmount,
            aurora: WeatherRules.aurora(kp: inputs.kp, latitude: place.latitude, greyness: greyness)
                * nightness,
            events: events,
            skyDays: SwedishCalendar.skyDays(
                at: date, sunElevation: sun.elevation, calendar: calendar),
            occasion: SwedishCalendar.occasion(at: date, calendar: calendar),
            activity: ManDay.activity(at: date, calendar: calendar),
            rainbow: SkyEvents.rainbow(lastRainAt: inputs.lastRainAt, at: date, context: context),
            comet: comet,
            iss: inputs.iss.flatMap { ISSOrbit.pass($0, at: date, place: place) },
            fullMoon: moon.illumination > 0.95 && moon.position.elevation > 0,
            lateNight: (0..<3).contains(calendar.component(.hour, from: date)), place: place, kp: inputs.kp,
            satellites: inputs.satellites.compactMapValues { ISSOrbit.subpoint($0, at: date) })
    }
}
