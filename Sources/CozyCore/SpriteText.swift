import Foundation

/// A small picture of palette indices, row by row from the top.
public struct IndexedSprite: Equatable, Sendable {
    public let width: Int
    public let height: Int
    /// Row-major, top row first; 0 is transparent.
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

/// Reads a sprite written as rows of text, one character per pixel.
public enum SpriteText {
    public static let maxSide = 64
    public static let maxColors = 31

    public enum Failure: Error, Equatable {
        case empty
        case ragged(row: Int)
        case tooLarge
        case unknown(Character, row: Int, column: Int)
        case badIndex(Character)
    }

    /// '.' is always transparent; every other character must be in `key`, with an index 1...31.
    public static func parse(_ rows: [String], key: [Character: UInt8]) throws -> IndexedSprite {
        for (character, index) in key where index < 1 || Int(index) > maxColors {
            throw Failure.badIndex(character)
        }
        guard let first = rows.first, !first.isEmpty else { throw Failure.empty }
        let width = first.count
        guard width <= maxSide, rows.count <= maxSide else { throw Failure.tooLarge }

        var pixels: [UInt8] = []
        pixels.reserveCapacity(width * rows.count)
        for (r, row) in rows.enumerated() {
            guard row.count == width else { throw Failure.ragged(row: r) }
            for (c, character) in row.enumerated() {
                if character == "." {
                    pixels.append(0)
                } else if let index = key[character] {
                    pixels.append(index)
                } else {
                    throw Failure.unknown(character, row: r, column: c)
                }
            }
        }
        return IndexedSprite(width: width, height: rows.count, pixels: pixels)
    }
}
