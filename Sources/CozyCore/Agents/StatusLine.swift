import Foundation

/// What cozydev reads of Claude Code's status line JSON, and the short line it prints when the user has no
/// status line of their own.
public enum StatusLine {
    /// The longest model name printed.
    static let longestName = 40

    /// The context's fill as a whole percent, 1...100, from `context_window.used_percentage`. It is a JSON number
    /// that is not a boolean and is finite, rounded to the nearest whole; over 100 it is 100. Anything else, and a
    /// fill that rounds to 0, is no reading.
    static func percent(in json: [String: Any]) -> Int? {
        guard let window = json["context_window"] as? [String: Any], let value = number(window["used_percentage"])
        else { return nil }
        let rounded = value.rounded()
        return rounded < 1 ? nil : Int(min(rounded, 100))
    }

    /// "Opus 5.5 · 37 % context", with whichever half there is; empty when there is neither or the input is not
    /// JSON. The name is plain text: control characters are dropped and it is cut at 40 characters.
    public static func fallback(statusJSON: Data) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: statusJSON) as? [String: Any] else { return "" }
        var parts: [String] = []
        if let name = (json["model"] as? [String: Any])?["display_name"] as? String {
            var plain = String.UnicodeScalarView()
            plain.append(contentsOf: name.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F && !(0x80...0x9F).contains($0.value) })
            let cut = String(String(plain).prefix(longestName))
            if !cut.isEmpty { parts.append(cut) }
        }
        if let percent = percent(in: json) { parts.append("\(percent) % context") }
        return parts.joined(separator: " · ")
    }
}

extension StatusLine {
    /// The plan's usage windows from `rate_limits`: `five_hour` and `seven_day`, each a window when its
    /// `used_percentage` is a number, rounded and held to 0...100, with `resets_at` as its reset when that is a time
    /// after 1970 in seconds, and open otherwise. Claude Code sends them only on a plan that has them, and only after
    /// the session's first answer; anything else is no window.
    static func usage(in json: [String: Any]) -> UsageWindows {
        guard let limits = json["rate_limits"] as? [String: Any] else { return UsageWindows() }
        func window(_ key: String) -> UsageWindow? {
            guard let window = limits[key] as? [String: Any], let used = number(window["used_percentage"]) else { return nil }
            let reset = number(window["resets_at"]).flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0.rounded(.down)) : nil }
            return UsageWindow(used: Int(min(max(used.rounded(), 0), 100)), resetsAt: reset)
        }
        return UsageWindows(five: window("five_hour"), week: window("seven_day"))
    }

    /// A JSON number that is not a boolean and is finite.
    static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        return double.isFinite ? double : nil
    }
}
