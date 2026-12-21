import Foundation

/// Meteors under the real showers: each shower's rate an hour at a moment and
/// place, from how far the sun stands from the shower's maximum and how high
/// its radiant stands, and the moments a sky holds a meteor, which the date
/// alone settles.
public enum Meteors {
    public struct Shower: Equatable, Sendable {
        public var name: String
        /// The sun's longitude at the maximum, degrees in the equinox of J2000.0.
        public var longitude: Double
        /// The zenithal hourly rate at the maximum.
        public var zhr: Double
        /// The radiant, in degrees.
        public var rightAscension: Double
        public var declination: Double

        public init(name: String, longitude: Double, zhr: Double, rightAscension: Double, declination: Double) {
            self.name = name
            self.longitude = longitude
            self.zhr = zhr
            self.rightAscension = rightAscension
            self.declination = declination
        }
    }

    // The nine major showers, entered by hand from Table 5 ("Working List of
    // Visual Meteor Showers") of the International Meteor Organization's 2026
    // Meteor Shower Calendar, https://www.imo.net/files/meteor-shower/cal2026.pdf:
    // the solar longitude of the maximum (J2000.0), the ZHR and the radiant's
    // right ascension and declination. Nothing else of the calendar is used.
    public static let showers: [Shower] = [
        Shower(name: "Quadrantids", longitude: 283.15, zhr: 80, rightAscension: 230, declination: 49),
        Shower(name: "April Lyrids", longitude: 32.32, zhr: 18, rightAscension: 271, declination: 34),
        Shower(name: "η-Aquariids", longitude: 45.5, zhr: 50, rightAscension: 338, declination: -1),
        Shower(name: "Southern δ-Aquariids", longitude: 128, zhr: 25, rightAscension: 340, declination: -16),
        Shower(name: "Perseids", longitude: 140.0, zhr: 100, rightAscension: 48, declination: 58),
        Shower(name: "Orionids", longitude: 208, zhr: 20, rightAscension: 95, declination: 16),
        Shower(name: "Leonids", longitude: 235.27, zhr: 15, rightAscension: 152, declination: 22),
        Shower(name: "Geminids", longitude: 262.2, zhr: 150, rightAscension: 112, declination: 33),
        Shower(name: "Ursids", longitude: 270.7, zhr: 10, rightAscension: 217, declination: 76),
    ]

    /// How fast a shower falls off either side of its maximum: a tenth of a
    /// power of ten for each third of a degree of the sun's longitude.
    static let slope = 0.3
    /// A shower counts only while it gives at least this share of its ZHR.
    static let least = 0.05
    /// Time is cut in slots this long, each holding at most one meteor.
    static let slotSeconds = 20.0
    /// The meteors' own salt for `SlotHash`, so no other slotted thing lines up with them.
    private static let salt: Int64 = 0x4d45_5445

    /// The sun's mean motion, degrees a day.
    private static let degreesADay = 0.98560028

    /// A difference of longitudes wrapped to -180..<180.
    private static func signed(_ degrees: Double) -> Double {
        let r = fmod(degrees + 180, 360)
        return (r < 0 ? r + 360 : r) - 180
    }

    /// The moment in `year` (UTC) the sun reaches the shower's longitude.
    public static func peak(of shower: Shower, year: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
        let ahead = signed(shower.longitude - Astro.sunLongitudeJ2000(at: start))
        let days = ahead < 0 ? ahead + 360 : ahead
        var at = start.addingTimeInterval(days / degreesADay * 86_400)
        for _ in 0..<4 {
            let off = signed(shower.longitude - Astro.sunLongitudeJ2000(at: at))
            at = at.addingTimeInterval(off / degreesADay * 86_400)
        }
        return at
    }

    /// Meteors an hour over a place: each shower's ZHR thinned by the sun's
    /// distance from its maximum and by its radiant's height, summed, and then
    /// by the night, the moon, the cloud cover and the share of the sky the
    /// theme sees (`sky`).
    public static func rate(
        at date: Date, place: Place, nightness: Double, moonlight: Double, cover: Double, sky: Double
    ) -> Double {
        let longitude = Astro.sunLongitudeJ2000(at: date)
        var sum = 0.0
        for shower in showers {
            let share = pow(10, -slope * abs(signed(longitude - shower.longitude)))
            if share < least { continue }
            let radiant = Astro.horizontal(
                rightAscension: shower.rightAscension, declination: shower.declination, at: date, place: place)
            sum += shower.zhr * share * max(sin(radiant.elevation * .pi / 180), 0)
        }
        return sum * nightness * (1 - 0.7 * moonlight) * (1 - cover) * sky
    }

    /// Sporadic meteors an hour, which fall whatever the showers do (R17).
    public static let sporadic = 6.0

    /// Meteors an hour seen from above (R17): each shower's ZHR thinned by the sun's distance from its maximum alone,
    /// summed with the sporadic floor, and then thinned by the share of the sky the theme sees. From space neither the
    /// night, the moon, the cloud nor the radiant's height at the place thins them.
    public static func rateBelow(at date: Date, sky: Double) -> Double {
        let longitude = Astro.sunLongitudeJ2000(at: date)
        var sum = sporadic
        for shower in showers {
            let share = pow(10, -slope * abs(signed(longitude - shower.longitude)))
            if share >= least { sum += shower.zhr * share }
        }
        return sum * sky
    }

    /// The latest moment within the last `seconds` before `date` (not after it)
    /// that holds a meteor, or nil. A slot holds one when its hash is under the
    /// chance the rate (an hour, asked at the slot's start) gives a slot, at a
    /// moment in it its hash also settles; so the date alone decides.
    public static func latest(at date: Date, within seconds: TimeInterval, rate: (Date) -> Double) -> Date? {
        let now = date.timeIntervalSince1970
        var slot = Int64((now / slotSeconds).rounded(.down))
        let first = Int64(((now - seconds) / slotSeconds).rounded(.down))
        while slot >= first {
            let start = Double(slot) * slotSeconds
            let seed = Int64(SlotHash.hash(salt &* 1_000_003 &+ slot &* 7919 &+ 17))
            let chance = rate(Date(timeIntervalSince1970: start)) * slotSeconds / 3600
            if SlotHash.rand(seed) < chance {
                let at = start + SlotHash.rand(seed &+ 1) * slotSeconds
                if at <= now && at >= now - seconds { return Date(timeIntervalSince1970: at) }
            }
            slot -= 1
        }
        return nil
    }
}
