import Foundation

/// The city of the Mac's time zone, from the system's own `zone.tab`: no network, no permission.
public enum ZoneTable {
    /// `/usr/share/zoneinfo/zone.tab`
    public static let path = "/usr/share/zoneinfo/zone.tab"

    /// The names macOS still uses that the table lists under another. Found by comparing every name in
    /// `TimeZone.knownTimeZoneIdentifiers` that the table lacks with the table's zones' compiled files under
    /// `/usr/share/zoneinfo`; where several zones share a file the one nearest in name is kept.
    public static let aliases: [String: String] = [
        "America/Godthab": "America/Nuuk",
        "America/Montreal": "America/Toronto",
        "America/Nipigon": "America/Toronto",
        "America/Pangnirtung": "America/Iqaluit",
        "America/Rainy_River": "America/Winnipeg",
        "America/Santa_Isabel": "America/Tijuana",
        "America/Shiprock": "America/Denver",
        "America/Thunder_Bay": "America/Toronto",
        "America/Yellowknife": "America/Edmonton",
        "Antarctica/South_Pole": "Pacific/Auckland",
        "Asia/Calcutta": "Asia/Kolkata",
        "Asia/Choibalsan": "Asia/Ulaanbaatar",
        "Asia/Chongqing": "Asia/Shanghai",
        "Asia/Harbin": "Asia/Shanghai",
        "Asia/Kashgar": "Asia/Urumqi",
        "Asia/Katmandu": "Asia/Kathmandu",
        "Asia/Rangoon": "Asia/Yangon",
        "Australia/Currie": "Australia/Hobart",
        "Europe/Kiev": "Europe/Kyiv",
        "Europe/Uzhgorod": "Europe/Kyiv",
        "Europe/Zaporozhye": "Europe/Kyiv",
        "Pacific/Enderbury": "Pacific/Kanton",
        "Pacific/Johnston": "Pacific/Honolulu",
        "Pacific/Ponape": "Pacific/Pohnpei",
        "Pacific/Truk": "Pacific/Chuuk",
    ]

    /// The place of `zone` ("Europe/Stockholm") in the text of the system's zone.tab; nil when neither the zone
    /// nor its alias is in it, or its line cannot be read. The name is the zone's last part, spaces for underscores.
    public static func place(of zone: String, in table: String) -> Place? {
        guard !zone.isEmpty else { return nil }
        let names = [zone, aliases[zone]].compactMap { $0 }
        for name in names {
            for line in table.split(separator: "\n") where !line.hasPrefix("#") {
                let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
                guard fields.count >= 3, fields[2] == name else { continue }
                guard let (latitude, longitude) = coordinates(String(fields[1])) else { continue }
                let last = name.split(separator: "/").last.map(String.init) ?? name
                return Place(name: last.replacingOccurrences(of: "_", with: " "), latitude: latitude, longitude: longitude)
            }
        }
        return nil
    }

    /// The two-letter country of `zone` in the table, or of its alias; nil when neither is there.
    public static func country(of zone: String, in table: String) -> String? {
        guard !zone.isEmpty else { return nil }
        for name in [zone, aliases[zone]].compactMap({ $0 }) {
            for line in table.split(separator: "\n") where !line.hasPrefix("#") {
                let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
                guard fields.count >= 3, fields[2] == name else { continue }
                let code = String(fields[0])
                return code.count == 2 && code.allSatisfy({ $0.isASCII && $0.isUppercase }) ? code : nil
            }
        }
        return nil
    }

    /// "+5920+01803" or "+340308-1181434": degrees, minutes and optionally seconds, each half signed.
    private static func coordinates(_ text: String) -> (Double, Double)? {
        guard let split = text.dropFirst().firstIndex(where: { $0 == "+" || $0 == "-" }) else { return nil }
        guard let latitude = degrees(text[..<split], degreeDigits: 2),
            let longitude = degrees(text[split...], degreeDigits: 3)
        else { return nil }
        return (latitude, longitude)
    }

    private static func degrees(_ half: Substring, degreeDigits: Int) -> Double? {
        guard let sign = half.first, sign == "+" || sign == "-" else { return nil }
        let digits = half.dropFirst()
        guard digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber),
            digits.count == degreeDigits + 2 || digits.count == degreeDigits + 4
        else { return nil }
        let number = { (range: Range<Int>) -> Double in
            let start = digits.index(digits.startIndex, offsetBy: range.lowerBound)
            let end = digits.index(digits.startIndex, offsetBy: range.upperBound)
            return Double(digits[start..<end]) ?? 0
        }
        let seconds = digits.count == degreeDigits + 4 ? number((degreeDigits + 2)..<(degreeDigits + 4)) : 0
        let value = number(0..<degreeDigits) + number(degreeDigits..<(degreeDigits + 2)) / 60 + seconds / 3600
        return sign == "-" ? -value : value
    }
}
