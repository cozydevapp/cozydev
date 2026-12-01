import Foundation
import CozyCore

/// The one struct every engine shader receives at fragment buffer 0; each engine kind's params go at buffer 1.
/// Every value comes from the frame's world snapshot. Anything that grows with time reaches the GPU wrapped in
/// `Double` first: `time` is the scene's clock modulo an hour, and the drifts are computed on the CPU from the
/// unwrapped clock, so a week of running neither stutters nor loses a step.
///
/// The layout is all 4-byte scalars and 16-byte vectors in an order that needs no padding, so the Metal struct
/// in Shaders/Engine.h, with the same members in the same order, matches it; `engineUniformsLayoutMatches`
/// compares the two through the pipeline's reflection.
public struct EngineUniforms: Equatable {
    /// The layer's width and height in its own pixels (half on the coarse grid).
    public var size: SIMD2<Float>
    /// The scene's clock modulo `timeLoop` seconds; 0 in a still frame.
    public var time: Float
    /// The first row of the sea, counted from the top in the layer's pixels.
    public var horizonRow: Float
    /// Elevation and azimuth in degrees, the day's progress 0...1 (0.5 where there is no sunrise or sunset),
    /// and 1 by day, 0 by night.
    public var sun: SIMD4<Float>
    /// Elevation and azimuth in degrees, the lit share 0...1, and 1 while waxing.
    public var moon: SIMD4<Float>
    public var nightness: Float
    public var greyness: Float
    /// Cloud cover, 0...1.
    public var cover: Float
    /// m/s, faded.
    public var wind: Float
    /// `WeatherRules.precipitation`: 0 none, 1 drizzle, 2 rain, 3 thunder, 4 snow.
    public var precipitation: Float
    public var stormAmount: Float
    public var aurora: Float
    /// Scene pixels a pixel of the layer each way: 1 on the base grid, 2 on the coarse one.
    public var scale: Float
    /// x: how far the clouds would have drifted at a steady wind, in widths of the layer, wrapped to 0..<1; y, z
    /// and w are 0. No shader reads it: the clouds take their places, added up tick by tick with the wind, from
    /// their own params (DocScene+Weather.swift), and the aurora's four phases go with its own params, each
    /// wrapped where its noise repeats.
    public var drift: SIMD4<Float>

    /// The loop `time` wraps at.
    public static let timeLoop: TimeInterval = 3600
    /// solar-clawd's clouds cross the width in 1400 s at no wind, faster by a fifth for each m/s (clouds.ts:24).
    static let cloudSecondsPerWidth = 1400.0

    public init(world: WorldSnapshot, frame: SceneFrame, horizonRow: Int) {
        let t = frame.time.isFinite ? frame.time : 0
        size = SIMD2(Float(frame.width), Float(frame.height))
        time = frame.still ? 0 : Float(Self.wrap(t, Self.timeLoop))
        self.horizonRow = Float(horizonRow)
        let isDay = world.arc?.isDay ?? (world.sun.elevation > 0)
        sun = SIMD4(
            Float(world.sun.elevation), Float(world.sun.azimuth), Float(world.arc?.progress ?? 0.5), isDay ? 1 : 0)
        moon = SIMD4(
            Float(world.moon.position.elevation), Float(world.moon.position.azimuth), Float(world.moon.illumination),
            world.moon.isWaxing ? 1 : 0)
        nightness = Float(world.nightness)
        greyness = Float(world.greyness)
        cover = Float(world.cover)
        wind = Float(world.wind)
        precipitation = Float(world.precipitation)
        stormAmount = Float(world.stormAmount)
        aurora = Float(world.aurora)
        scale = frame.coarse ? 2 : 1
        let clock = frame.still ? 0 : t
        let windFactor = 1 + (world.wind.isFinite ? max(world.wind, 0) : 0) / 5
        drift = SIMD4(Float(Self.wrap(clock * windFactor / Self.cloudSecondsPerWidth, 1)), 0, 0, 0)
    }

    /// `value` modulo `loop`, in 0..<loop, computed in `Double`.
    static func wrap(_ value: Double, _ loop: Double) -> Double {
        guard value.isFinite, loop > 0 else { return 0 }
        let r = value.truncatingRemainder(dividingBy: loop)
        return r < 0 ? r + loop : r
    }
}
