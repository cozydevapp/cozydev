import Foundation

// Where the five bright planets stand, by JPL's "Approximate Positions of the Planets"
// (E. M. Standish and J. G. Williams), https://ssd.jpl.nasa.gov/planets/approx_pos.html,
// read 2026-12-20: Table 1, the Keplerian elements and their rates for 1800 AD to 2050 AD
// with respect to the mean ecliptic and equinox of J2000, and the page's steps.
//
// Each planet's elements are carried to the date, Kepler's equation is solved for the
// place in the orbit, the orbit is turned into the J2000 ecliptic, and the Earth's place
// (the Earth–Moon barycentre's row) is taken from it. The page's last step turns the
// result into the J2000 equator; here it is first carried to the equinox of date by the
// precession in longitude `Astro` uses, and then turned by the obliquity of date `Astro`
// places the sun by, so that the right ascension is in the frame of the sidereal angle
// `Astro.horizontal` and `Astro.subpoint` read. The page's time is TDB; a moment's
// clock time is used as it, about a minute off, which no planet notices.
//
// Outside 1800–2050 the elements are carried on by the same rates. The page says the
// table is not fit there, so the place grows less exact with the centuries, but it is a
// place; the eccentricity is held below 0.9 and the distance above nothing so that no
// date, however far, makes the sums fail, and an answer that is still not finite reads
// as the place 0, 0.

/// The five planets the eye finds in the sky.
public enum Planet: String, CaseIterable, Sendable {
    case mercury, venus, mars, jupiter, saturn
}

public enum Planets {
    private static let rad = Double.pi / 180

    /// One row pair of Table 1: each element's value at J2000.0 and its rate a Julian century. The semi-major axis
    /// in au, the eccentricity bare, the inclination, the mean longitude, the longitude of perihelion and the
    /// longitude of the ascending node in degrees.
    struct Elements {
        var a: (Double, Double)
        var e: (Double, Double)
        var i: (Double, Double)
        var l: (Double, Double)
        var perihelion: (Double, Double)
        var node: (Double, Double)
    }

    static let earthMoon = Elements(
        a: (1.00000261, 0.00000562), e: (0.01671123, -0.00004392), i: (-0.00001531, -0.01294668),
        l: (100.46457166, 35999.37244981), perihelion: (102.93768193, 0.32327364), node: (0.0, 0.0))

    static func elements(_ planet: Planet) -> Elements {
        switch planet {
        case .mercury:
            Elements(
                a: (0.38709927, 0.00000037), e: (0.20563593, 0.00001906), i: (7.00497902, -0.00594749),
                l: (252.25032350, 149472.67411175), perihelion: (77.45779628, 0.16047689),
                node: (48.33076593, -0.12534081))
        case .venus:
            Elements(
                a: (0.72333566, 0.00000390), e: (0.00677672, -0.00004107), i: (3.39467605, -0.00078890),
                l: (181.97909950, 58517.81538729), perihelion: (131.60246718, 0.00268329),
                node: (76.67984255, -0.27769418))
        case .mars:
            Elements(
                a: (1.52371034, 0.00001847), e: (0.09339410, 0.00007882), i: (1.84969142, -0.00813131),
                l: (-4.55343205, 19140.30268499), perihelion: (-23.94362959, 0.44441088),
                node: (49.55953891, -0.29257343))
        case .jupiter:
            Elements(
                a: (5.20288700, -0.00011607), e: (0.04838624, -0.00013253), i: (1.30439695, -0.00183714),
                l: (34.39644051, 3034.74612775), perihelion: (14.72847983, 0.21252668),
                node: (100.47390909, 0.20469106))
        case .saturn:
            Elements(
                a: (9.53667594, -0.00125060), e: (0.05386179, -0.00050991), i: (2.48599187, 0.00193609),
                l: (49.95424423, 1222.49362201), perihelion: (92.59887831, -0.41897216),
                node: (113.66242448, -0.28867794))
        }
    }

    /// The heliocentric place in the J2000 ecliptic, in au, `t` Julian centuries from J2000.0, by the page's steps
    /// 1 to 5.
    static func heliocentric(_ el: Elements, _ t: Double) -> (Double, Double, Double) {
        func at(_ pair: (Double, Double)) -> Double { pair.0 + pair.1 * t }
        let a = max(at(el.a), 0.01)
        let e = min(max(at(el.e), 0), 0.9)
        let i = at(el.i) * rad
        let perihelion = at(el.perihelion), node = at(el.node)
        let omega = (perihelion - node) * rad
        let bigOmega = node * rad
        // The mean anomaly brought within −180…180, and Kepler's equation solved in degrees as the page does.
        var m = fmod(at(el.l) - perihelion, 360)
        if m > 180 { m -= 360 } else if m < -180 { m += 360 }
        let eStar = e / rad
        var bigE = m + eStar * sin(m * rad)
        for _ in 0..<30 {
            let dM = m - (bigE - eStar * sin(bigE * rad))
            let dE = dM / (1 - e * cos(bigE * rad))
            bigE += dE
            if abs(dE) <= 1e-6 { break }
        }
        let x1 = a * (cos(bigE * rad) - e)
        let y1 = a * (1 - e * e).squareRoot() * sin(bigE * rad)
        let (cw, sw, cn, sn, ci, si) = (cos(omega), sin(omega), cos(bigOmega), sin(bigOmega), cos(i), sin(i))
        return (
            (cw * cn - sw * sn * ci) * x1 + (-sw * cn - cw * sn * ci) * y1,
            (cw * sn + sw * cn * ci) * x1 + (-sw * sn + cw * cn * ci) * y1,
            (sw * si) * x1 + (cw * si) * y1
        )
    }

    /// The planet's geocentric right ascension (0..<360) and declination at a moment, in degrees, in the equator and
    /// equinox of date.
    public static func equatorial(_ planet: Planet, at date: Date) -> (rightAscension: Double, declination: Double) {
        let d = date.timeIntervalSince1970 / 86_400 - 10957.5
        let t = d / 36525
        let p = heliocentric(elements(planet), t), earth = heliocentric(earthMoon, t)
        let (x, y, z) = (p.0 - earth.0, p.1 - earth.1, p.2 - earth.2)
        // To the equinox of date: a turn about the ecliptic's pole by the precession since J2000.0.
        let turn = Astro.precessionPerCentury * t * rad
        let xd = x * cos(turn) - y * sin(turn), yd = x * sin(turn) + y * cos(turn)
        let tilt = Astro.obliquity(d) * rad
        let (xq, yq, zq) = (xd, cos(tilt) * yd - sin(tilt) * z, sin(tilt) * yd + cos(tilt) * z)
        let ra = atan2(yq, xq) / rad
        let dec = atan2(zq, (xq * xq + yq * yq).squareRoot()) / rad
        guard ra.isFinite, dec.isFinite else { return (0, 0) }
        return (ra < 0 ? ra + 360 : ra, dec)
    }

    /// Where the planet stands in the zenith at a moment, by the sidereal angle `Astro.horizontal` reads.
    public static func subpoint(_ planet: Planet, at date: Date) -> Subpoint {
        let place = equatorial(planet, at: date)
        let sub = Astro.subpoint(rightAscension: place.rightAscension, declination: place.declination, at: date)
        guard sub.latitude.isFinite, sub.longitude.isFinite else { return Subpoint(latitude: 0, longitude: 0) }
        return sub
    }
}
