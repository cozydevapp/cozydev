import Foundation

/// His two hands, by role: `front` is the one toward where he faces, `back` the other.
public enum ManHand: String, CaseIterable, Sendable {
    case front, back
}

/// One baked frame of the man or his klump: the sprite of palette indices; where the sprite starts in his box (a
/// pose that reaches out starts left of or above it, at most 6 px sideways and 8 px up); and for the man the pixel
/// the face sprites are drawn from (the top left of an upright face centred on his eyes; standing, the left eye's top
/// left), the pixels of his hands and the pixel between his eyes. Every point is in pixels of his box, facing right;
/// facing left it mirrors with `ManSprites.mirrored`. The klump's frames start at its box's top left and have none.
public struct ManFrame: Equatable, Sendable {
    public let sprite: IndexedSprite
    public let origin: (x: Int, y: Int)
    public let face: (x: Int, y: Int)?
    public let hands: [ManHand: (x: Int, y: Int)]
    public let eyes: (x: Int, y: Int)?

    public init(
        sprite: IndexedSprite, face: (x: Int, y: Int)?, origin: (x: Int, y: Int) = (0, 0),
        hands: [ManHand: (x: Int, y: Int)] = [:], eyes: (x: Int, y: Int)? = nil
    ) {
        self.sprite = sprite
        self.origin = origin
        self.face = face
        self.hands = hands
        self.eyes = eyes
    }

    public static func == (a: ManFrame, b: ManFrame) -> Bool {
        func same(_ p: (x: Int, y: Int)?, _ q: (x: Int, y: Int)?) -> Bool { p?.x == q?.x && p?.y == q?.y }
        return a.sprite == b.sprite && a.origin == b.origin && same(a.face, b.face) && same(a.eyes, b.eyes)
            && a.hands.count == b.hands.count && a.hands.allSatisfy { same($0.value, b.hands[$0.key]) }
    }
}

/// Reads a sheet that `cozydev-theme man` bakes. Each frame is a line `frame <name> <index> <width> <height>`,
/// optionally followed by any of `at <x> <y>` (where the sprite starts in his box, else its top left), `face <x> <y>`,
/// `front <x> <y>`, `back <x> <y>` and `eyes <x> <y>`, each once, and then its rows, one character a pixel: `.` for
/// index 0, `a`–`z` for 1–26 and `A`–`E` for 27–31. A pose's frames come in order from 0.
public enum ManSheet {
    public enum Failure: Error, Equatable {
        case badHeader(line: Int)
        case rows(frame: String)
        case outOfOrder(frame: String)
        case sprite(frame: String, SpriteText.Failure)
    }

    /// The characters for indices 1–31.
    public static let characters = Array("abcdefghijklmnopqrstuvwxyzABCDE")

    static let key: [Character: UInt8] = Dictionary(
        uniqueKeysWithValues: characters.enumerated().map { ($0.element, UInt8($0.offset + 1)) })

    public static func parse(_ text: String) throws -> [String: [ManFrame]] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var sheet: [String: [ManFrame]] = [:]
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.isEmpty { i += 1; continue }
            let words = line.split(separator: " ").map(String.init)
            guard words.count >= 5, words.count % 3 == 2, words[0] == "frame",
                let index = Int(words[2]), let width = Int(words[3]), let height = Int(words[4]),
                width > 0, height > 0
            else { throw Failure.badHeader(line: i + 1) }
            // The points after the size, each a key and two numbers.
            var points: [String: (x: Int, y: Int)] = [:]
            for k in stride(from: 5, to: words.count, by: 3) {
                guard ["at", "face", "front", "back", "eyes"].contains(words[k]), points[words[k]] == nil,
                    let x = Int(words[k + 1]), let y = Int(words[k + 2])
                else { throw Failure.badHeader(line: i + 1) }
                points[words[k]] = (x, y)
            }
            var hands: [ManHand: (x: Int, y: Int)] = [:]
            for hand in ManHand.allCases { hands[hand] = points[hand.rawValue] }
            let name = words[1]
            guard index == sheet[name, default: []].count else { throw Failure.outOfOrder(frame: "\(name) \(index)") }
            let rows = Array(lines[(i + 1)..<min(i + 1 + height, lines.count)])
            guard rows.count == height, rows.allSatisfy({ $0.count == width && !$0.hasPrefix("frame") }) else {
                throw Failure.rows(frame: "\(name) \(index)")
            }
            let sprite: IndexedSprite
            do {
                sprite = try SpriteText.parse(rows, key: key)
            } catch let failure as SpriteText.Failure {
                throw Failure.sprite(frame: "\(name) \(index)", failure)
            }
            sheet[name, default: []].append(
                ManFrame(
                    sprite: sprite, face: points["face"], origin: points["at"] ?? (0, 0), hands: hands,
                    eyes: points["eyes"]))
            i += 1 + height
        }
        return sheet
    }
}
