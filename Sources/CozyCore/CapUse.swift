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

    /// "frames in a flipbook 64 of 128 (wash)"
    public var text: String { "\(name) \(used) of \(cap)" + (holder.map { " (\($0))" } ?? "") }
}
