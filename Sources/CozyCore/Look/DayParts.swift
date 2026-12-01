import Foundation

// The four parts of a day a moment is made of, and the values a look sets per
// part. A port of solar-clawd's phaseWeights and previewMoment (hooks/tune.ts).

public enum DayPart: String, CaseIterable, Sendable { case dawn, day, dusk, night }

public struct DayWeights: Equatable, Sendable {
    public var dawn: Double
    public var day: Double
    public var dusk: Double
    public var night: Double

    public init(dawn: Double, day: Double, dusk: Double, night: Double) {
        self.dawn = dawn
        self.day = day
        self.dusk = dusk
        self.night = night
    }

    public subscript(part: DayPart) -> Double {
        switch part {
        case .dawn: dawn
        case .day: day
        case .dusk: dusk
        case .night: night
        }
    }
}

public enum DayParts {
    private static let horizon = -0.83
    private static let dayMs = 86_400_000.0
    private static let hourMs = 3_600_000.0

    private static func smoothstep(_ lo: Double, _ hi: Double, _ v: Double) -> Double {
        let t = min(1, max(0, (v - lo) / (hi - lo)))
        return t * t * (3 - 2 * t)
    }

    /// How much of each part a moment is: day and night by the sun's height,
    /// the twilight between split into dawn and dusk at the middle of the day
    /// or night. They sum to 1 and change smoothly with the sun.
    public static func weights(elevation: Double, isDay: Bool, progress: Double) -> DayWeights {
        let day = smoothstep(4, 12, elevation)
        let night = smoothstep(-5, -13, elevation)
        let twilight = max(0, 1 - day - night)
        let half = smoothstep(0.35, 0.65, progress)
        let evening = isDay ? half : 1 - half
        return DayWeights(dawn: twilight * (1 - evening), day: day, dusk: twilight * evening, night: night)
    }

    /// A moment without an arc (no sunrise or sunset that day) is day while the
    /// sun is up, at progress 0.5.
    public static func weights(at date: Date, place: Place) -> DayWeights {
        let elevation = Astro.sun(at: date, place: place).elevation
        let arc = Astro.dayArc(at: date, place: place)
        return weights(
            elevation: elevation, isDay: arc?.isDay ?? (elevation > 0), progress: arc?.progress ?? 0.5)
    }

    /// The moment a preview shows a part at: today's sunrise, the sun at its
    /// highest, sunset, and twelve hours after noon, today being the place's
    /// solar day. Where that gives the part less than 0.9, the same on the
    /// days a week apart outward (later, then earlier, up to 26 weeks), the
    /// first that gives 0.9; when none does, today's.
    public static func previewMoment(_ part: DayPart, now: Date, place: Place) -> Date {
        let today = moment(part, now: now, place: place)
        func enough(_ at: Date) -> Bool { weights(at: at, place: place)[part] >= 0.9 }
        if enough(today) { return today }
        for week in 1...26 {
            for sign in [1.0, -1.0] {
                let shifted = moment(part, now: now.addingTimeInterval(sign * Double(week) * 7 * 86_400), place: place)
                if enough(shifted) { return shifted }
            }
        }
        return today
    }

    private static func moment(_ part: DayPart, now: Date, place: Place) -> Date {
        func elevation(_ ms: Double) -> Double {
            Astro.sun(at: Date(timeIntervalSince1970: ms / 1000), place: place).elevation
        }
        let nowMs = now.timeIntervalSince1970 * 1000
        let shift = place.longitude / 360 * dayMs
        let midnight = ((nowMs + shift) / dayMs).rounded(.down) * dayMs - shift
        var from = midnight + 11.5 * hourMs
        var to = midnight + 12.5 * hourMs
        while to - from > 1000 {
            let a = from + (to - from) / 3
            let b = to - (to - from) / 3
            if elevation(a) < elevation(b) { from = a } else { to = b }
        }
        let noon = ((from + to) / 2).rounded()
        let before = noon - 12 * hourMs
        let after = noon + 12 * hourMs
        if elevation(noon) <= horizon || elevation(before) >= horizon || elevation(after) >= horizon {
            return now
        }
        func crossing(_ low: Double, _ top: Double) -> Double {
            var a = low
            var b = top
            while abs(b - a) > 1000 {
                let middle = (a + b) / 2
                if elevation(middle) < horizon { a = middle } else { b = middle }
            }
            return ((a + b) / 2).rounded()
        }
        let ms: Double
        switch part {
        case .dawn: ms = crossing(before, noon)
        case .dusk: ms = crossing(after, noon)
        case .day: ms = noon
        case .night: ms = after
        }
        return Date(timeIntervalSince1970: ms / 1000)
    }
}

/// What a look sets per part of the day: the shadow behind the text (0...1,
/// added) and the sky's dimming (0...0.5, taken away), each weighted as the
/// moment is made of the parts.
public struct SceneTune: Equatable, Sendable {
    public var shadow: [DayPart: Double]
    public var skyDim: [DayPart: Double]

    public init(shadow: [DayPart: Double] = [:], skyDim: [DayPart: Double] = [:]) {
        self.shadow = shadow
        self.skyDim = skyDim
    }

    private static func blend(_ values: [DayPart: Double], _ w: DayWeights) -> Double {
        DayPart.allCases.reduce(0) { $0 + (values[$1] ?? 0) * w[$1] }
    }

    public func shadow(at weights: DayWeights) -> Double { Self.blend(shadow, weights) }
    public func skyDim(at weights: DayWeights) -> Double { Self.blend(skyDim, weights) }

    public var isNeutral: Bool {
        shadow.values.allSatisfy { $0 == 0 } && skyDim.values.allSatisfy { $0 == 0 }
    }
}
