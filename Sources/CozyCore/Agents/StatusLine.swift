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
        guard let window = json["context_window"] as? [String: Any],
            let number = window["used_percentage"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID()
        else { return nil }
        let value = number.doubleValue
        guard value.isFinite else { return nil }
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
