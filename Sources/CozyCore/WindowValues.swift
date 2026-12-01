import Foundation

/// What the settings window has chosen for the text layer. A nil value is
/// left unwritten, so Ghostty's or cozydev's default stands.
public struct WindowValues: Equatable, Sendable {
    public var fontFamily: String?
    public var fontSize: Double?
    public var fontThicken: Bool?

    public init(fontFamily: String? = nil, fontSize: Double? = nil, fontThicken: Bool? = nil) {
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.fontThicken = fontThicken
    }

    /// Size and thickness lines, loaded under the person's file.
    public var lines: String {
        var out = ""
        if let size = fontSize {
            let text = size == size.rounded() && abs(size) < 1e9 ? String(Int(size)) : "\(size)"
            out += "font-size = \(text)\n"
        }
        if let thicken = fontThicken { out += "font-thicken = \(thicken)\n" }
        return out
    }

    /// The family line, loaded after the person's files. Empty when the name
    /// is blank or holds a line break, which could write a second key.
    public var familyLine: String {
        guard let family = fontFamily?.trimmingCharacters(in: .whitespaces), !family.isEmpty,
              !family.contains(where: \.isNewline) else { return "" }
        return "font-family = \(family)\n"
    }
}

/// Reads a key out of a config file's text.
public enum ConfigFileText {
    /// The last assignment of `key`: comments and blank lines skipped, the
    /// value trimmed and unquoted. Nil when the key is not set, or its last
    /// value is empty (Ghostty's reset).
    public static func value(of key: String, in text: String) -> String? {
        guard let found = values(of: key, in: text).last, !found.isEmpty else { return nil }
        return found
    }

    /// The first value of a key that Ghostty keeps as a list, such as
    /// `font-family`: each line appends, and an empty value empties the
    /// list, so the first value after the last empty one is the list's head.
    public static func firstListValue(of key: String, in text: String) -> String? {
        let all = values(of: key, in: text)
        let afterReset = all.lastIndex(where: \.isEmpty).map { all.index(after: $0) } ?? all.startIndex
        return all[afterReset...].first
    }

    /// Every assignment of `key`, in the file's order.
    private static func values(of key: String, in text: String) -> [String] {
        var found: [String] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.hasPrefix("#"), let eq = line.firstIndex(of: "=") else { continue }
            guard line[..<eq].trimmingCharacters(in: .whitespaces) == key else { continue }
            var value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
                value = String(value.dropFirst().dropLast())
            }
            found.append(value)
        }
        return found
    }
}

/// What the person's side decides, each with its value, else nil.
public struct FileWins: Equatable, Sendable {
    public var fontFamily: String?
    public var fontSize: Double?
    public var fontThicken: Bool?

    public init(fontFamily: String? = nil, fontSize: Double? = nil, fontThicken: Bool? = nil) {
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.fontThicken = fontThicken
    }
}

public enum ConfigFileCheck {
    /// Nil for a file that is absent or a readable regular file.
    public static func problem(isThere: Bool, isRegularFile: Bool, isReadable: Bool, path: String) -> String? {
        guard isThere else { return nil }
        if !isRegularFile { return "cozydev could not read \(path): it is a folder" }
        if !isReadable { return "cozydev could not read \(path): it cannot be read" }
        return nil
    }
}
