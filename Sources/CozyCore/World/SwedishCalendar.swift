import Foundation

// The Swedish days and what each puts in the sky. A port of solar-clawd's
// astro.ts calendar and events.ts dayEventsAt; the local date is always the
// caller's Calendar.

public enum Occasion: String, Sendable {
    case newYear, lucia, christmas, midsummer, halloween, cinnamonBun, semla
}

public enum SkyDay: String, CaseIterable, Sendable, Codable {
    case witch, feathers, flag, maypole, luciaTrain, christmasStar, sleigh, fireworks
}

public struct ActiveSkyDay: Equatable, Sendable {
    public var day: SkyDay
    public var seed: Int
    public var strength: Double
    /// For passes (witch, sleigh, Lucia train): seconds into the pass and its length.
    public var age: TimeInterval?
    public var length: TimeInterval?

    public init(
        day: SkyDay, seed: Int, strength: Double, age: TimeInterval? = nil,
        length: TimeInterval? = nil
    ) {
        self.day = day
        self.seed = seed
        self.strength = strength
        self.age = age
        self.length = length
    }
}

public enum SwedishCalendar {
    /// Easter Sunday (the anonymous Gregorian algorithm).
    public static func easter(year: Int) -> (month: Int, day: Int) {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        return (month: (h + l - 7 * m + 114) / 31, day: ((h + l - 7 * m + 114) % 31) + 1)
    }

    /// The local date and time of day, as the checks below read them.
    private struct Local {
        var year, month, day, hour, minute, second: Int
        /// 0 Sunday to 6 Saturday, as JavaScript counts.
        var weekday: Int
        var minutes: Int { hour * 60 + minute }
    }

    private static func local(_ date: Date, _ calendar: Calendar) -> Local {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: date)
        return Local(
            year: c.year!, month: c.month!, day: c.day!, hour: c.hour!, minute: c.minute!,
            second: c.second!,
            weekday: c.weekday! - 1)
    }

    /// Days since 1970-01-01 of a civil date, with no time zone in it.
    private static func epochDay(_ year: Int, _ month: Int, _ day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// Midsummer's Eve: the Friday from 19 to 25 June.
    private static func isMidsummerEve(_ t: Local) -> Bool {
        t.month == 6 && t.day >= 19 && t.day <= 25 && t.weekday == 5
    }

    public static func occasion(at date: Date, calendar: Calendar) -> Occasion? {
        occasion(local(date, calendar))
    }

    private static func occasion(_ t: Local) -> Occasion? {
        if (t.month == 12 && t.day == 31 && t.hour >= 20) || (t.month == 1 && t.day == 1 && t.hour < 2) {
            return .newYear
        }
        if t.month == 12 && t.day == 13 { return .lucia }
        if (t.month == 12 && t.day >= 10) || (t.month == 1 && t.day <= 6) { return .christmas }
        if isMidsummerEve(t) { return .midsummer }
        if t.month == 10 && t.day == 31 { return .halloween }
        if t.month == 10 && t.day == 4 { return .cinnamonBun }
        // Shrove Tuesday: 47 days before Easter Sunday.
        let e = easter(year: t.year)
        if epochDay(t.year, t.month, t.day) == epochDay(t.year, e.month, e.day) - 47 {
            return .semla
        }
        return nil
    }

    private static let minuteMs = 60_000.0

    /// Days from Easter Sunday to this local date.
    private static func fromEaster(_ t: Local) -> Int {
        let e = easter(year: t.year)
        return epochDay(t.year, t.month, t.day) - epochDay(t.year, e.month, e.day)
    }

    /// One pass of `passMs` in each `slotMinutes` slot from local minute `from`
    /// to `to`, each at a moment its seed picks.
    private static func pass(
        _ day: SkyDay, ms: Double, _ t: Local, from: Int, to: Int, slotMinutes: Int, passMs: Double
    ) -> ActiveSkyDay? {
        let minutes = t.minutes
        if minutes < from || minutes >= to { return nil }
        let slot = (minutes - from) / slotMinutes
        let seed = SlotHash.hash(Int64(t.year * 10_000 + t.month * 400 + t.day * 12 + slot))
        let intoMinute = ms - floor(ms / minuteMs) * minuteMs
        let slotStart = ms - Double(minutes - from - slot * slotMinutes) * minuteMs - intoMinute
        let offset = floor(SlotHash.rand(Int64(seed)) * (Double(slotMinutes) * minuteMs - passMs))
        let start = slotStart + offset
        if ms < start || ms >= start + passMs { return nil }
        return ActiveSkyDay(
            day: day, seed: Int(seed % 1000), strength: (ms - start) / passMs,
            age: (ms - start) / 1000, length: passMs / 1000)
    }

    /// Up all through the local day.
    private static func lasting(_ day: SkyDay, _ t: Local, strength: Double = 1) -> ActiveSkyDay {
        ActiveSkyDay(day: day, seed: t.year % 1000, strength: strength)
    }

    /// The fireworks' strength: a rocket now and then through the evening, the
    /// whole sky from ten to midnight to a quarter past, dying out by half past.
    /// The ramp is continuous in the seconds, unlike solar-clawd's whole minutes.
    private static func fireworks(_ t: Local) -> Double? {
        let minutes = Double(t.minutes) + Double(t.second) / 60
        if t.month == 12 && t.day == 31 && minutes >= 18 * 60 {
            return minutes >= 23 * 60 + 50 ? 1 : 0.15
        }
        if t.month == 1 && t.day == 1 && minutes < 30 {
            return minutes < 15 ? 1 : 1 - (minutes - 15) / 15
        }
        return nil
    }

    /// The Swedish days up at a moment: Easter, the national day, Midsummer's
    /// Eve, Lucia, Christmas Eve and New Year.
    public static func skyDays(at date: Date, sunElevation: Double, calendar: Calendar)
        -> [ActiveSkyDay]
    {
        let t = local(date, calendar)
        let ms = (date.timeIntervalSince1970 * 1000).rounded(.down)
        var days: [ActiveSkyDay] = []
        let sinceEaster = fromEaster(t)
        if sinceEaster == -3,
            let witch = pass(
                .witch, ms: ms, t, from: 19 * 60, to: 23 * 60, slotMinutes: 40, passMs: 3 * minuteMs)
        {
            days.append(witch)
        }
        if sinceEaster >= -3 && sinceEaster <= 1 { days.append(lasting(.feathers, t)) }
        if t.month == 6 && t.day == 6 { days.append(lasting(.flag, t)) }
        if isMidsummerEve(t) { days.append(lasting(.maypole, t)) }
        if t.month == 12 && t.day == 13 && t.hour >= 5 && t.hour < 8 && sunElevation < -3 {
            let span = 3 * minuteMs
            let start = floor(ms / span) * span
            days.append(
                ActiveSkyDay(
                    day: .luciaTrain, seed: 13, strength: (ms - start) / span,
                    age: (ms - start) / 1000, length: span / 1000))
        }
        if t.month == 12 && t.day == 24 {
            days.append(lasting(.christmasStar, t))
            if let sleigh = pass(
                .sleigh, ms: ms, t, from: 15 * 60, to: 15 * 60 + 2, slotMinutes: 2,
                passMs: 2 * minuteMs)
                ?? pass(
                    .sleigh, ms: ms, t, from: 17 * 60, to: 22 * 60, slotMinutes: 30,
                    passMs: 2 * minuteMs)
            {
                days.append(sleigh)
            }
        }
        if let strength = fireworks(t) { days.append(lasting(.fireworks, t, strength: strength)) }
        return days
    }
}
