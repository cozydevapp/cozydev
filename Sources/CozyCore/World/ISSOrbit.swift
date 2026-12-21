import Foundation

/// CelesTrak's OMM JSON fields, as decoded.
public struct OrbitElements: Equatable, Sendable, Codable {
    public var epoch: Date
    /// Revolutions a day.
    public var meanMotion: Double
    public var eccentricity: Double
    /// Degrees.
    public var inclination: Double
    public var raOfAscNode: Double
    public var argOfPericenter: Double
    public var meanAnomaly: Double
    /// Half the rate of the mean motion's change, rev/day^2, as TLEs give it.
    public var meanMotionDot: Double

    public init(
        epoch: Date, meanMotion: Double, eccentricity: Double, inclination: Double,
        raOfAscNode: Double, argOfPericenter: Double, meanAnomaly: Double, meanMotionDot: Double
    ) {
        self.epoch = epoch
        self.meanMotion = meanMotion
        self.eccentricity = eccentricity
        self.inclination = inclination
        self.raOfAscNode = raOfAscNode
        self.argOfPericenter = argOfPericenter
        self.meanAnomaly = meanAnomaly
        self.meanMotionDot = meanMotionDot
    }
}

extension OrbitElements {
    /// Whether the elements are within what a low orbit can be (R16): an eccentricity from 0 to under 0.1, 11 to 17
    /// revolutions a day, an inclination of 0 to 180 degrees, the node, the pericentre and the anomaly finite within
    /// 720 degrees either way, a mean motion that changes by at most 0.01 a day, and an epoch that is a moment. A NaN
    /// fails every one of these, since no comparison holds for it. Whatever comes over the network passes this before
    /// it places anything.
    public var plausible: Bool {
        let angles = [raOfAscNode, argOfPericenter, meanAnomaly]
        return eccentricity >= 0 && eccentricity < 0.1
            && (11...17).contains(meanMotion)
            && (0...180).contains(inclination)
            && angles.allSatisfy { (-720...720).contains($0) }
            && abs(meanMotionDot) <= 0.01
            && epoch.timeIntervalSince1970.isFinite
    }
}

/// The satellites the world follows, each by its catalog number at CelesTrak.
public enum Satellite: String, CaseIterable, Sendable, Codable {
    case iss, hubble, tiangong

    /// The NORAD catalog number: the station's Zarya module, the Hubble Space Telescope and Tiangong's core module
    /// Tianhe.
    public var catalog: Int {
        switch self {
        case .iss: 25544
        case .hubble: 20580
        case .tiangong: 48274
        }
    }
}

public struct ISSPass: Equatable, Sendable {
    public var position: SkyPosition
    /// Where the station was 20 s before.
    public var trail: SkyPosition

    public init(position: SkyPosition, trail: SkyPosition) {
        self.position = position
        self.trail = trail
    }
}

/// The International Space Station from its orbital elements: where it stands
/// from a place, and when it is the bright point worth showing. A Kepler orbit
/// with the Earth's flattening (J2) turning its plane and perigee, and its
/// decay from the mean motion's change: within a day of epoch it keeps to SGP4
/// within a degree or so. A port of solar-clawd's iss.ts.
public enum ISSOrbit {
    /// Older elements than this show no ISS: they would put it in the wrong place.
    public static let maxElementAge: TimeInterval = 3 * 86_400

    private static let rad = Double.pi / 180
    private static let mu = 398600.4418
    private static let earthKm = 6378.137
    private static let j2 = 1.08262668e-3
    private static let flattening = 0.00669438
    /// sqrt(GM) in Earth radii per minute, as SGP4 has it.
    private static let xke = 60 / (earthKm * earthKm * earthKm / mu).squareRoot()

    /// The station's position in equatorial coordinates (km). The elements'
    /// mean motion is Kozai's, as SGP4 reads it: recovered to Brouwer's first,
    /// so the J2 drift is not counted twice.
    private static func equatorial(_ el: OrbitElements, at date: Date) -> (Double, Double, Double) {
        let days = date.timeIntervalSince(el.epoch) / 86_400
        let minutes = days * 1440
        let e = el.eccentricity
        let i = el.inclination * rad
        let cos2 = pow(cos(i), 2)
        let beta2 = 1 - e * e
        let beta = beta2.squareRoot()
        let k2 = 0.5 * j2
        let kozai = el.meanMotion * 2 * Double.pi / 1440
        let a1 = pow(xke / kozai, 2.0 / 3)
        let d1 = 1.5 * k2 * (3 * cos2 - 1) / (a1 * a1 * beta * beta2)
        let a0 = a1 * (1 - d1 * (1.0 / 3 + d1 * (1 + (134.0 / 81) * d1)))
        let d0 = 1.5 * k2 * (3 * cos2 - 1) / (a0 * a0 * beta * beta2)
        let n = kozai / (1 + d0)
        let a = a0 / (1 - d0) * earthKm
        // The secular drifts, per minute.
        let t1 = 3 * k2 * n / pow(a / earthKm * beta2, 2)
        let raan = el.raOfAscNode * rad - t1 * cos(i) * minutes
        let argp = el.argOfPericenter * rad - 0.5 * t1 * (1 - 5 * cos2) * minutes
        let meanAnomaly =
            el.meanAnomaly * rad + (n + 0.5 * t1 * beta * (3 * cos2 - 1)) * minutes
            + 2 * Double.pi * el.meanMotionDot * days * days
        var eccentricAnomaly = meanAnomaly
        for _ in 0..<8 {
            eccentricAnomaly -=
                (eccentricAnomaly - e * sin(eccentricAnomaly) - meanAnomaly)
                / (1 - e * cos(eccentricAnomaly))
        }
        let nu =
            2 * atan2(
                (1 + e).squareRoot() * sin(eccentricAnomaly / 2),
                (1 - e).squareRoot() * cos(eccentricAnomaly / 2))
        let r = a * (1 - e * cos(eccentricAnomaly))
        let u = argp + nu
        return (
            r * (cos(raan) * cos(u) - sin(raan) * sin(u) * cos(i)),
            r * (sin(raan) * cos(u) + cos(raan) * sin(u) * cos(i)),
            r * sin(u) * sin(i)
        )
    }

    /// Where the station stands from `place` (degrees, azimuth from north).
    public static func position(_ elements: OrbitElements, at date: Date, place: Place)
        -> SkyPosition
    {
        let (x, y, z) = equatorial(elements, at: date)
        let theta = Astro.gmstDegrees(date.timeIntervalSince1970 * 1000) * rad
        let sx = x * cos(theta) + y * sin(theta)
        let sy = -x * sin(theta) + y * cos(theta)
        let phi = place.latitude * rad
        let lambda = place.longitude * rad
        let n = earthKm / (1 - flattening * pow(sin(phi), 2)).squareRoot()
        let rx = sx - n * cos(phi) * cos(lambda)
        let ry = sy - n * cos(phi) * sin(lambda)
        let rz = z - n * (1 - flattening) * sin(phi)
        let south = sin(phi) * cos(lambda) * rx + sin(phi) * sin(lambda) * ry - cos(phi) * rz
        let east = -sin(lambda) * rx + cos(lambda) * ry
        let up = cos(phi) * cos(lambda) * rx + cos(phi) * sin(lambda) * ry + sin(phi) * rz
        let range = (rx * rx + ry * ry + rz * rz).squareRoot()
        var azimuth = fmod(atan2(east, -south) / rad, 360)
        if azimuth < 0 { azimuth += 360 }
        // Clamped, since rounding may carry the sine just past 1 straight overhead.
        return SkyPosition(elevation: asin(min(1, max(-1, up / range))) / rad, azimuth: azimuth)
    }

    /// The radius of the sphere the globe is drawn as, which a satellite's height is counted over (R14).
    public static let sphereKm = 6371.0

    /// Whether the elements may place a satellite at `date`: within what an orbit can be and no farther than
    /// `maxElementAge` from their epoch, before it or after.
    public static func usable(_ elements: OrbitElements, at date: Date) -> Bool {
        elements.plausible && abs(date.timeIntervalSince(elements.epoch)) <= maxElementAge
    }

    /// The point on the earth straight under the satellite, in degrees, north and east positive, the longitude in
    /// −180…180. The latitude is geocentric, as the globe is a sphere (R14). Nil for elements that are not usable.
    public static func subpoint(_ elements: OrbitElements, at date: Date) -> Subpoint? {
        guard usable(elements, at: date) else { return nil }
        let (x, y, z) = equatorial(elements, at: date)
        // Turned with the earth by the sidereal time, as `position` turns it.
        let theta = Astro.gmstDegrees(date.timeIntervalSince1970 * 1000) * rad
        let sx = x * cos(theta) + y * sin(theta)
        let sy = -x * sin(theta) + y * cos(theta)
        let latitude = atan2(z, (sx * sx + sy * sy).squareRoot()) / rad
        return Subpoint(latitude: latitude, longitude: GlyphNumbers.wrapped(atan2(sy, sx) / rad))
    }

    /// The satellite's height in kilometres over a sphere of `sphereKm`; nil for elements that are not usable.
    public static func altitude(_ elements: OrbitElements, at date: Date) -> Double? {
        guard usable(elements, at: date) else { return nil }
        let (x, y, z) = equatorial(elements, at: date)
        return (x * x + y * y + z * z).squareRoot() - sphereKm
    }

    /// Whether the sun lights the station: it is out of the Earth's shadow, a
    /// cylinder behind it.
    static func isSunlit(_ elements: OrbitElements, at date: Date) -> Bool {
        let (x, y, z) = equatorial(elements, at: date)
        let sun = Astro.sunDirection(date.timeIntervalSince1970 * 1000)
        let along = x * sun.0 + y * sun.1 + z * sun.2
        let off = ((x - along * sun.0) * (x - along * sun.0)
            + (y - along * sun.1) * (y - along * sun.1)
            + (z - along * sun.2) * (z - along * sun.2)).squareRoot()
        return along > 0 || off > earthKm
    }

    /// Visible: above 10 degrees, sunlit, the sun below -6 degrees, elements an
    /// orbit can have and at most 3 days old. The trail is 20 s earlier.
    public static func pass(_ elements: OrbitElements, at date: Date, place: Place) -> ISSPass? {
        guard usable(elements, at: date) else { return nil }
        let now = position(elements, at: date, place: place)
        guard now.elevation > 10, isSunlit(elements, at: date),
            Astro.sun(at: date, place: place).elevation < -6
        else { return nil }
        let before = position(elements, at: date.addingTimeInterval(-20), place: place)
        return ISSPass(position: now, trail: before)
    }
}
