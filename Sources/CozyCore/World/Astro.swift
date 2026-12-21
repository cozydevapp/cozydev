import Foundation

// Where the sun and the moon stand over a place, and where the current day or
// night is. A port of solar-clawd's astro.ts; local time is the caller's
// Calendar, not something this file knows.

public struct Place: Equatable, Sendable, Codable {
    public var name: String
    public var latitude: Double
    public var longitude: Double

    public init(name: String, latitude: Double, longitude: Double) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// Degrees; azimuth from north, clockwise.
public struct SkyPosition: Equatable, Sendable {
    public var elevation: Double
    public var azimuth: Double

    public init(elevation: Double, azimuth: Double) {
        self.elevation = elevation
        self.azimuth = azimuth
    }
}

public struct MoonState: Equatable, Sendable {
    public var position: SkyPosition
    /// The lit share of the disc, 0 new to 1 full.
    public var illumination: Double
    public var isWaxing: Bool

    public init(position: SkyPosition, illumination: Double, isWaxing: Bool) {
        self.position = position
        self.illumination = illumination
        self.isWaxing = isWaxing
    }
}

/// Where a body stands in the zenith, in degrees: north and east positive, the longitude in −180…180.
public struct Subpoint: Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// Where the current day or night is: true and 0...1 from sunrise to sunset,
/// false and 0...1 from sunset to sunrise.
public struct DayArc: Equatable, Sendable {
    public var isDay: Bool
    public var progress: Double

    public init(isDay: Bool, progress: Double) {
        self.isDay = isDay
        self.progress = progress
    }
}

public enum Astro {
    public static let stockholm = Place(name: "Stockholm", latitude: 59.3293, longitude: 18.0686)

    private static let rad = Double.pi / 180
    private static let dayMs = 86_400_000.0
    // Days from the Unix epoch to J2000.0 (2000-01-01 12:00 UTC).
    private static let j2000Days = 10957.5
    private static let synodicDays = 29.530588853

    private static func milliseconds(_ date: Date) -> Double {
        date.timeIntervalSince1970 * 1000
    }

    /// A value wrapped into 0..<modulus, also when it is negative.
    private static func wrap(_ value: Double, _ modulus: Double) -> Double {
        let r = fmod(value, modulus)
        return r < 0 ? r + modulus : r
    }

    /// asin of a sine that rounding may have carried just past ±1, as at the zenith, where it would be NaN.
    private static func safeAsin(_ x: Double) -> Double {
        asin(min(1, max(-1, x)))
    }

    /// Azimuth from north, clockwise, given the hour angle and declination
    /// (radians) and the latitude (degrees).
    private static func horizontal(hourAngle: Double, declination: Double, latitude: Double)
        -> SkyPosition
    {
        let phi = latitude * rad
        let elevation =
            safeAsin(sin(phi) * sin(declination) + cos(phi) * cos(declination) * cos(hourAngle)) / rad
        let fromSouth = atan2(
            sin(hourAngle), cos(hourAngle) * sin(phi) - tan(declination) * cos(phi))
        return SkyPosition(elevation: elevation, azimuth: wrap(fromSouth / rad + 540, 360))
    }

    /// Greenwich mean sidereal time, in degrees.
    static func gmstDegrees(_ ms: Double) -> Double {
        let d = ms / dayMs - j2000Days
        return wrap((18.697374558 + 24.06570982441908 * d) * 15, 360)
    }

    /// NOAA's low-precision solar position: a fraction of a degree off, plenty
    /// for a sky.
    public static func sun(at date: Date, place: Place) -> SkyPosition {
        let ms = milliseconds(date)
        let (x, y, z) = sunDirection(ms)
        return horizontal(
            hourAngle: (gmstDegrees(ms) + place.longitude) * rad - atan2(y, x),
            declination: safeAsin(z), latitude: place.latitude)
    }

    /// The sun's ecliptic longitude of date in degrees, not wrapped, `d`
    /// days from J2000.0 (NOAA's low-precision series, as `sunDirection`).
    private static func sunEclipticLongitude(_ d: Double) -> Double {
        let g = (357.529 + 0.98560028 * d) * rad
        let q = 280.459 + 0.98564736 * d
        return q + 1.915 * sin(g) + 0.02 * sin(2 * g)
    }

    /// The sun's ecliptic longitude of date, in degrees 0..<360: 0 at the
    /// March equinox, 90 at the June solstice. Not the longitude of the
    /// sun's subpoint, which `sunSubpoint(at:)` gives.
    public static func eclipticLongitude(at date: Date) -> Double {
        wrap(sunEclipticLongitude(milliseconds(date) / dayMs - j2000Days), 360)
    }

    /// The sun's longitude in the equinox of J2000.0, as meteor calendars give
    /// a shower's maximum: the longitude of date less the precession since
    /// 2000, 1.397 degrees a century (about 0.36 in 2026; without it every
    /// peak would come about nine hours early).
    public static func sunLongitudeJ2000(at date: Date) -> Double {
        let d = milliseconds(date) / dayMs - j2000Days
        return wrap(sunEclipticLongitude(d) - precessionPerCentury * (d / 365.25) / 100, 360)
    }

    /// The sun's direction from the Earth, a unit vector in equatorial
    /// coordinates (x to the March equinox, z to the north pole).
    static func sunDirection(_ ms: Double) -> (Double, Double, Double) {
        let d = ms / dayMs - j2000Days
        let l = sunEclipticLongitude(d) * rad
        let tilt = obliquity(d) * rad
        return (cos(l), cos(tilt) * sin(l), sin(tilt) * sin(l))
    }

    /// The tilt of the equator of date to the ecliptic in degrees, `d` days from J2000.0 (NOAA's, as the sun is
    /// placed by).
    static func obliquity(_ d: Double) -> Double {
        23.439 - 0.00000036 * d
    }

    /// The general precession in ecliptic longitude, degrees a Julian century: what turns the equinox of J2000.0
    /// into the equinox of date.
    static let precessionPerCentury = 1.397

    /// Where a star (right ascension and declination, in degrees) stands from
    /// a place at a moment.
    public static func horizontal(
        rightAscension: Double, declination: Double, at date: Date, place: Place
    ) -> SkyPosition {
        horizontal(
            hourAngle: (gmstDegrees(milliseconds(date)) + place.longitude - rightAscension) * rad,
            declination: declination * rad, latitude: place.latitude)
    }

    /// Where a star (right ascension and declination, in degrees) stands in
    /// the zenith at a moment, by the sidereal angle `horizontal` reads: its
    /// hour angle is nothing on the meridian whose longitude is its right
    /// ascension less that angle.
    public static func subpoint(rightAscension: Double, declination: Double, at date: Date) -> Subpoint {
        Subpoint(
            latitude: declination,
            longitude: folded(rightAscension - gmstDegrees(milliseconds(date))))
    }

    /// Where the sun stands in the zenith at a moment, by the sidereal angle
    /// `sun(at:place:)` reads.
    public static func sunSubpoint(at date: Date) -> Subpoint {
        let ms = milliseconds(date)
        let (x, y, z) = sunDirection(ms)
        return Subpoint(
            latitude: safeAsin(z) / rad, longitude: folded(atan2(y, x) / rad - gmstDegrees(ms)))
    }

    /// Where the moon stands in the zenith at a moment, by the sidereal angle
    /// `moon(at:place:)` reads, which is not quite `gmstDegrees`.
    public static func moonSubpoint(at date: Date) -> Subpoint {
        let d = milliseconds(date) / dayMs - j2000Days
        let (ra, dec) = moonEquatorial(d)
        return Subpoint(
            latitude: dec / rad, longitude: folded(ra / rad - moonSidereal(d) / rad))
    }

    /// The longitude under the March equinox's point (right ascension 0) at
    /// a moment, −180…180: a star stands over this plus its right ascension.
    public static func starsLongitude(at date: Date) -> Double {
        folded(-gmstDegrees(milliseconds(date)))
    }

    /// Degrees folded into −180..<180.
    private static func folded(_ degrees: Double) -> Double {
        wrap(degrees + 180, 360) - 180
    }

    /// The moon's right ascension and declination in radians, `d` days from
    /// J2000.0 (the series SunCalc uses).
    private static func moonEquatorial(_ d: Double) -> (rightAscension: Double, declination: Double) {
        let meanLongitude = (218.316 + 13.176396 * d) * rad
        let anomaly = (134.963 + 13.064993 * d) * rad
        let distance = (93.272 + 13.22935 * d) * rad
        let l = meanLongitude + 6.289 * rad * sin(anomaly)
        let b = 5.128 * rad * sin(distance)
        let tilt = 23.4397 * rad
        let ra = atan2(sin(l) * cos(tilt) - tan(b) * sin(tilt), cos(l))
        let dec = safeAsin(sin(b) * cos(tilt) + cos(b) * sin(tilt) * sin(l))
        return (ra, dec)
    }

    /// The sidereal angle at Greenwich the moon is placed by, in radians, `d`
    /// days from J2000.0.
    private static func moonSidereal(_ d: Double) -> Double {
        (280.16 + 360.9856235 * d) * rad
    }

    /// The moon's place to about a degree (the series SunCalc uses) and its
    /// phase from the mean synodic month since the new moon of 2000-01-06.
    public static func moon(at date: Date, place: Place) -> MoonState {
        let ms = milliseconds(date)
        let d = ms / dayMs - j2000Days
        let (ra, dec) = moonEquatorial(d)
        let sidereal = moonSidereal(d) + place.longitude * rad

        let age = wrap(ms / dayMs + 2440587.5 - 2451550.1, synodicDays)

        return MoonState(
            position: horizontal(
                hourAngle: sidereal - ra, declination: dec, latitude: place.latitude),
            illumination: (1 - cos(2 * Double.pi * age / synodicDays)) / 2,
            isWaxing: age < synodicDays / 2)
    }

    /// How far through its day (sunrise to sunset) or its night (sunset to the
    /// next sunrise) the sky is; nil where the sun does not rise or set within
    /// a day and a half (a polar summer or winter).
    public static func dayArc(at date: Date, place: Place) -> DayArc? {
        let ms = milliseconds(date)
        func isUp(_ at: Double) -> Bool {
            sun(at: Date(timeIntervalSince1970: at / 1000), place: place).elevation > -0.83
        }
        let isDay = isUp(ms)
        let step = 10.0 * 60_000
        // The moment the sun last (or next) crossed the horizon, to the minute.
        func crossing(_ direction: Double) -> Double? {
            var at = ms
            for _ in 0..<216 {
                let next = at + direction * step
                if isUp(next) != isDay {
                    var near = at
                    var far = next
                    while abs(far - near) > 60_000 {
                        let middle = (near + far) / 2
                        if isUp(middle) == isDay { near = middle } else { far = middle }
                    }
                    return near
                }
                at = next
            }
            return nil
        }
        guard let start = crossing(-1), let end = crossing(1) else { return nil }
        return DayArc(isDay: isDay, progress: (ms - start) / max(1, end - start))
    }

    /// 0 by day, 1 past nautical twilight: smoothstep(−5, −13) of the sun's
    /// elevation.
    public static func nightness(sunElevation: Double) -> Double {
        let t = min(1, max(0, (sunElevation - -5) / (-13 - -5)))
        return t * t * (3 - 2 * t)
    }
}
