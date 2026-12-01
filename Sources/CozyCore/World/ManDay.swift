import Foundation

public enum DayActivity: Int, CaseIterable, Sendable {
    case sleep, earlyBird, coffee, work, vibe, nightOwl
}

public enum ManDay {
    /// The same day every day: up with the birds at six, coffee till noon, work
    /// till four, then vibing, a night owl from ten, and asleep from three; but
    /// up all New Year's night, and early for the Lucia train.
    public static func activity(at date: Date, calendar: Calendar) -> DayActivity {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 3..<6:
            // Departs from hours.ts on purpose: there the newYear occasion ends at
            // 02:00, before sleep begins, so the rule never fired. Here the man
            // stays awake all of New Year's night, until the morning of 1 January.
            let day = calendar.dateComponents([.month, .day], from: date)
            if day.month == 1 && day.day == 1 { return .nightOwl }
            let occasion = SwedishCalendar.occasion(at: date, calendar: calendar)
            if occasion == .lucia && hour >= 5 { return .earlyBird }
            return .sleep
        case 6..<8: return .earlyBird
        case 8..<12: return .coffee
        case 12..<16: return .work
        case 16..<22: return .vibe
        default: return .nightOwl
        }
    }
}
