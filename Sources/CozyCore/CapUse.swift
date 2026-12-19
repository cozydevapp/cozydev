import Foundation

/// What a scene uses of one counted cap. For a cap a container, `holder` is the fullest one's name.
public struct CapUse: Equatable, Codable, Sendable {
    /// As the line says it: "shapes", "frames in a flipbook", "colours in a palette", …
    public var name: String
    public var used: Int
    public var cap: Int
    public var holder: String?
    /// A cap on the whole scene (its layers, shapes, places, file), which stops the theme when reached; the others
    /// hold one container each (a palette, a flipbook, a condition), and the next thing can take a new one.
    public var wholeScene: Bool

    public init(name: String, used: Int, cap: Int, holder: String? = nil, wholeScene: Bool = false) {
        self.name = name
        self.used = used
        self.cap = cap
        self.holder = holder
        self.wholeScene = wholeScene
    }

    /// The share of the cap used; 1 at the cap.
    public var share: Double { cap > 0 ? Double(used) / Double(cap) : 0 }

    /// "frames in a flipbook 64 of 128 (wash)"; the file's bytes in bytes and MiB, "file bytes 20 791 296 B (19.8 MiB)
    /// of 25 165 824 B (24.0 MiB)", the unit a person weighs a file in.
    public var text: String {
        let amounts = name == "file bytes" ? "\(Self.bytes(used)) of \(Self.bytes(cap))" : "\(used) of \(cap)"
        return "\(name) \(amounts)" + (holder.map { " (\($0))" } ?? "")
    }

    /// "20 791 296 B (19.8 MiB)"
    static func bytes(_ count: Int) -> String {
        "\(grouped(count)) B (\(String(format: "%.1f", Double(count) / 1_048_576)) MiB)"
    }

    /// A whole number in groups of three digits split by spaces: "2 040 000".
    public static func grouped(_ value: Int) -> String {
        let digits = String(value.magnitude)
        var groups: [Substring] = []
        var end = digits.endIndex
        while end > digits.startIndex {
            let start = digits.index(end, offsetBy: -3, limitedBy: digits.startIndex) ?? digits.startIndex
            groups.insert(digits[start..<end], at: 0)
            end = start
        }
        return (value < 0 ? "-" : "") + groups.joined(separator: " ")
    }
}
