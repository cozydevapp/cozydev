import Foundation

/// A number a glyph theme can ask for, by its name: the work day's, the window's, the moon's, the weather's, the plan's
/// share done, the quiet, the minutes to the limit's reset, the counts the scene gives, and the world's shape: where the
/// sun, the moon, the three satellites and the five planets stand in the zenith, the sun seen from the place, the stars'
/// longitude, the season, the place and Kp.
public enum GlyphNumber: String, CaseIterable, Sendable, Codable {
    case worked, waited, activity, moonlight, moonPhase, moonBearing, moonElevation, weekday, wind, cover, commits,
        contextTenths, agents, progress, quiet, reset, sessions, sessionsWorking, sessionsAsking, sessionsDone,
        sessionsFailed, background, steps, stepsDone
    case sunLatitude, sunLongitude, sunBearing, sunElevation, moonLatitude, moonLongitude, starsLongitude, season,
        placeLatitude, placeLongitude, kp
    case issLatitude, issLongitude, hubbleLatitude, hubbleLongitude, tiangongLatitude, tiangongLongitude
    case mercuryLatitude, mercuryLongitude, venusLatitude, venusLongitude, marsLatitude, marsLongitude, jupiterLatitude,
        jupiterLongitude, saturnLatitude, saturnLongitude

    /// Whether the number is the world's and the moment's alone, the same in every window: the moon's, the sun's, the
    /// satellites', the planets', the stars', the season, the place, Kp, the wind and the cover. The others read the window's or the app's signals.
    public var isWorlds: Bool {
        switch self {
        case .moonlight, .moonPhase, .moonBearing, .moonElevation, .wind, .cover, .sunLatitude, .sunLongitude,
            .sunBearing, .sunElevation, .moonLatitude, .moonLongitude, .starsLongitude, .season, .placeLatitude,
            .placeLongitude, .kp, .issLatitude, .issLongitude, .hubbleLatitude, .hubbleLongitude, .tiangongLatitude,
            .tiangongLongitude, .mercuryLatitude, .mercuryLongitude, .venusLatitude, .venusLongitude, .marsLatitude,
            .marsLongitude, .jupiterLatitude, .jupiterLongitude, .saturnLatitude, .saturnLongitude:
            true
        default: false
        }
    }

    /// The values the number takes; whatever is pinned or worked out is held to it.
    public var span: ClosedRange<Double> {
        switch self {
        case .worked: 0...24
        case .waited: 0...240
        case .activity, .moonlight, .moonPhase, .cover: 0...1
        case .moonBearing, .sunBearing, .sunLongitude, .moonLongitude, .starsLongitude, .placeLongitude, .issLongitude,
            .hubbleLongitude, .tiangongLongitude, .mercuryLongitude, .venusLongitude, .marsLongitude, .jupiterLongitude,
            .saturnLongitude:
            -180...180
        case .moonElevation, .sunElevation, .sunLatitude, .moonLatitude, .placeLatitude, .issLatitude, .hubbleLatitude,
            .tiangongLatitude, .mercuryLatitude, .venusLatitude, .marsLatitude, .jupiterLatitude, .saturnLatitude:
            -90...90
        case .season: 0...360
        case .kp: 0...9
        case .weekday: 1...7
        case .wind: 0...GlyphNumbers.strongestWind
        case .commits: 0...Double(GardenState.full)
        case .contextTenths: 0...10
        case .agents, .sessions, .sessionsWorking, .sessionsAsking, .sessionsDone, .sessionsFailed, .background:
            0...Double(TabAgent.agentCap)
        case .progress: 0...1
        case .quiet: 0...60
        case .reset: 0...SceneSignals.longestReset
        case .steps, .stepsDone: 0...Double(SceneSignals.stepCap)
        }
    }
}

/// Each number worked out from the window's signals, the world and the moment. The signals hold stamps and sums only,
/// so a number that moves with the clock (the wait, the work day, the activity) is worked out here at every asking.
public enum GlyphNumbers {
    /// What `activity` never falls under while a tab of the window works.
    public static let activityFloor = 0.15
    /// The seconds `activity` takes to fall from 1 to nothing after an event, were there no floor.
    public static let activityFall = 30.0
    /// The strongest wind `wind` gives, in m/s: past any gust the weather feed reports.
    public static let strongestWind = 60.0

    /// The number at `date`, before it is held to its span. A stamp after the moment (a clock set back, a stamp kept
    /// across a restart) counts as the moment itself: the wait is nothing, the activity at its event, and the work day
    /// its sum without the stretch.
    public static func value(
        _ number: GlyphNumber, world: WorldSnapshot, signals: SceneSignals, at date: Date
    ) -> Double {
        func age(_ stamp: Date) -> TimeInterval { max(date.timeIntervalSince(stamp), 0) }
        switch number {
        case .worked:
            let seconds = signals.worked + (signals.workedSince.map(age) ?? 0)
            return min(max(seconds, 0), WorkDay.longest) / 3600
        case .waited:
            guard let since = signals.waitedSince else { return 0 }
            return min(age(since) / 60, number.span.upperBound)
        case .activity:
            guard signals.tabsWorking else { return 0 }
            guard let at = signals.activityAt else { return activityFloor }
            return max(activityFloor, 1 - age(at) / activityFall)
        case .moonlight:
            let moon = world.moon
            let height = max(sin(moon.position.elevation * .pi / 180), 0)
            return moon.illumination * height * (1 - 0.85 * world.cover)
        case .moonPhase:
            // The lit share is (1 − cos(2π × phase)) / 2, so the phase is read back from it, and the wane is the
            // second half of the turn.
            let lit = min(max(world.moon.illumination, 0), 1)
            let half = acos(1 - 2 * lit) / (2 * .pi)
            return world.moon.isWaxing ? half : 1 - half
        case .moonBearing:
            return bearing(world.moon.position.azimuth, latitude: world.place.latitude)
        case .moonElevation:
            return world.moon.position.elevation
        case .sunBearing: return bearing(world.sun.azimuth, latitude: world.place.latitude)
        case .sunElevation: return world.sun.elevation
        case .sunLatitude: return Astro.sunSubpoint(at: date).latitude
        case .sunLongitude: return Astro.sunSubpoint(at: date).longitude
        case .moonLatitude: return Astro.moonSubpoint(at: date).latitude
        case .moonLongitude: return Astro.moonSubpoint(at: date).longitude
        case .starsLongitude: return Astro.starsLongitude(at: date)
        case .season: return Astro.eclipticLongitude(at: date)
        case .placeLatitude: return world.place.latitude
        case .placeLongitude: return world.place.longitude
        // Nought without a Kp; `kpKnown` tells the two apart.
        case .kp: return world.kp ?? 0
        // Nought for a satellite that is not shown; its atom tells the two apart.
        case .issLatitude: return world.satellites[.iss]?.latitude ?? 0
        case .issLongitude: return world.satellites[.iss]?.longitude ?? 0
        case .hubbleLatitude: return world.satellites[.hubble]?.latitude ?? 0
        case .hubbleLongitude: return world.satellites[.hubble]?.longitude ?? 0
        case .tiangongLatitude: return world.satellites[.tiangong]?.latitude ?? 0
        case .tiangongLongitude: return world.satellites[.tiangong]?.longitude ?? 0
        case .mercuryLatitude: return Planets.subpoint(.mercury, at: date).latitude
        case .mercuryLongitude: return Planets.subpoint(.mercury, at: date).longitude
        case .venusLatitude: return Planets.subpoint(.venus, at: date).latitude
        case .venusLongitude: return Planets.subpoint(.venus, at: date).longitude
        case .marsLatitude: return Planets.subpoint(.mars, at: date).latitude
        case .marsLongitude: return Planets.subpoint(.mars, at: date).longitude
        case .jupiterLatitude: return Planets.subpoint(.jupiter, at: date).latitude
        case .jupiterLongitude: return Planets.subpoint(.jupiter, at: date).longitude
        case .saturnLatitude: return Planets.subpoint(.saturn, at: date).latitude
        case .saturnLongitude: return Planets.subpoint(.saturn, at: date).longitude
        case .weekday:
            if (1...7).contains(signals.weekday) { return Double(signals.weekday) }
            // No work day yet: the 06–06 day the moment itself lies in.
            let calendar = Calendar.autoupdatingCurrent
            var day = WorkDay()
            day.day = GardenDay.name(at: date, calendar: calendar)
            return Double(day.weekday(calendar: calendar))
        case .wind: return world.wind
        case .cover: return world.cover
        case .commits: return Double(signals.commits)
        case .contextTenths: return Double(signals.contextTenths ?? 0)
        case .agents: return Double(signals.agents)
        case .progress:
            let steps = count(.steps, signals: signals), done = count(.stepsDone, signals: signals)
            return steps >= 1 ? Double(done) / Double(steps) : 0
        case .quiet:
            guard let since = signals.quietSince else { return 0 }
            return age(since) / 60
        case .reset:
            // Not limited, or limited with a reset nobody knows: a week, so no dawn comes on a guess. A reset that has
            // passed while the session still rests is nothing: the dawn has come and stays.
            guard signals.limitedSince != nil, let at = signals.limitResetAt else { return SceneSignals.longestReset }
            return max(at.timeIntervalSince(date), 0) / 60
        case .sessions, .sessionsWorking, .sessionsAsking, .sessionsDone, .sessionsFailed, .background, .steps,
            .stepsDone:
            return Double(GlyphCount(rawValue: number.rawValue).map { count($0, signals: signals) } ?? 0)
        }
    }

    /// A count of the sessions or the plan as it is, before any cap: the one pinned by name when there is one, else the
    /// signals' own. The plan's share done is worked out from these true values.
    public static func count(_ count: GlyphCount, signals: SceneSignals) -> Int {
        if let pinned = signals.counts[count.rawValue] { return pinned }
        switch count {
        case .commits: return signals.commits
        case .contextTenths: return signals.contextTenths ?? 0
        case .agents: return signals.agents
        case .sessions: return signals.sessions.all
        case .sessionsWorking: return signals.sessions.working
        case .sessionsAsking: return signals.sessions.asking
        case .sessionsDone: return signals.sessions.done
        case .sessionsFailed: return signals.sessions.failed
        case .background: return signals.sessions.background
        case .steps: return signals.steps
        case .stepsDone: return signals.stepsDone
        }
    }

    /// A body's bearing from the place: nothing where it stands highest, which north of the equator is the south
    /// (azimuth 180) and south of it the north.
    static func bearing(_ azimuth: Double, latitude: Double) -> Double {
        wrapped(latitude >= 0 ? azimuth - 180 : azimuth)
    }

    /// Degrees wrapped to −180…180.
    static func wrapped(_ degrees: Double) -> Double {
        let turned = (degrees + 180).truncatingRemainder(dividingBy: 360)
        return (turned < 0 ? turned + 360 : turned) - 180
    }
}
