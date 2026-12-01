import Foundation

/// The sky as a dome seen lying on your back, feet to the south: south at the
/// horizon line, the zenith above it, the north beyond at the top, east on the
/// left and west on the right. Distances from the zenith are kept (an
/// azimuthal equidistant projection), so constellations keep their shapes.
/// Points are in units of the scene's height. A port of solar-clawd's dome.ts.
public enum Dome {
    /// The horizon's distance from the top as a share of the height, in
    /// solar-clawd. A theme sets its own.
    public static let defaultHorizon = 0.62

    /// x from the scene's centre, y from its top; `horizon` is the horizon's
    /// distance from the top as a share of the height, `zenithY` the zenith's.
    public static func point(_ p: SkyPosition, horizon: Double, zenithY: Double) -> (x: Double, y: Double) {
        let scale = (horizon - zenithY) / 90
        let r = (90 - p.elevation) * scale
        let az = p.azimuth * Double.pi / 180
        return (x: -r * sin(az), y: zenithY - r * cos(az))
    }
}
