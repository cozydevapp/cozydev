import Foundation

/// A theme's characters: their set, in the order a cell names them, and their images (R1). A character's image is its
/// coverage, a byte a pixel, in four levels, each drawn at its own size: for a cell of *w* × *h* pt the levels are
/// 8*w* × 8*h*, 4*w* × 4*h*, 2*w* × 2*h* and *w* × *h* pixels, the largest first. `images` holds level 0 of every
/// character in order, then level 1, 2 and 3, each image row-major from the top-left. The same in every density: they
/// are drawn for density 1's cell.
///
/// Nothing here traps on a hand-made value: an index, a level or a cell it does not have, or images that do not fit
/// their cell, give nothing.
public struct GlyphChars: Equatable, Sendable {
    /// The characters in order, counted in Unicode scalars.
    public var set: String
    public var images: Data

    public init(set: String, images: Data) {
        self.set = set
        self.images = images
    }

    /// The levels a character's images have.
    public static let levels = 4

    /// A level's image in pixels for a cell: the cell's sides times `8 >> level`, the cell's sides held to
    /// `GlyphCaps.cellSide` and the level to 0…3 first.
    public static func side(of cell: GlyphCellSize, level: Int) -> (width: Int, height: Int) {
        let sides = GlyphCaps.cellSide
        let w = min(max(cell.width, sides.lowerBound), sides.upperBound)
        let h = min(max(cell.height, sides.lowerBound), sides.upperBound)
        let l = min(max(level, 0), levels - 1)
        return (w * (8 >> l), h * (8 >> l))
    }

    /// Every level's images of `count` characters in a cell: `count × width × height × 85` (64 + 16 + 4 + 1 pixels a
    /// point of the cell), the count held to 0 and to more than any file holds.
    public static func bytes(count: Int, cell: GlyphCellSize) -> Int {
        let smallest = side(of: cell, level: levels - 1)
        return min(max(count, 0), 1 << 24) * smallest.width * smallest.height * 85
    }

    /// The characters in the set.
    public var count: Int { self.set.unicodeScalars.count }

    /// Where a character stands in the set, the first place if it stands twice.
    public func index(of scalar: Unicode.Scalar) -> Int? {
        let scalars = self.set.unicodeScalars
        return scalars.firstIndex(of: scalar).map { scalars.distance(from: scalars.startIndex, to: $0) }
    }

    /// Whether the images are those of the set's characters in `cell`, every level.
    private func fits(_ cell: GlyphCellSize) -> Bool {
        GlyphCaps.cellSide.contains(cell.width) && GlyphCaps.cellSide.contains(cell.height)
            && images.count == Self.bytes(count: count, cell: cell)
    }

    /// The character's coverage in a level, row-major from the top-left; empty for an index or a level it does not
    /// have, or images that do not fit the cell.
    public func image(_ index: Int, level: Int, cell: GlyphCellSize) -> Data {
        let count = count
        guard (0..<count).contains(index), (0..<Self.levels).contains(level), fits(cell) else { return Data() }
        var start = 0
        for l in 0..<level {
            let side = Self.side(of: cell, level: l)
            start += count * side.width * side.height
        }
        let side = Self.side(of: cell, level: level), size = side.width * side.height
        start += index * size
        let from = images.startIndex + start
        return Data(images[from..<(from + size)])
    }

    /// Each character's coverage over the six boxes of its cell, two across and three down, row-major from the
    /// top-left (R6): read from its largest level, whose rows are split at ⌊h/3 + ½⌋ and ⌊2h/3 + ½⌋ and its columns at
    /// the middle, a box's mean coverage 0…1, divided by the largest any of the characters has in that box (0 where
    /// none has ink). Empty when the images do not fit the cell.
    public func shapes(cell: GlyphCellSize) -> [[Double]] {
        let boxes = (0..<count).map { means(of: $0, cell: cell) }
        guard boxes.allSatisfy({ $0.count == 6 }) else { return [] }
        let most = (0..<6).map { b in boxes.map { $0[b] }.max() ?? 0 }
        return boxes.map { mine in (0..<6).map { most[$0] > 0 ? mine[$0] / most[$0] : 0 } }
    }

    /// Each character's coverage over its whole cell, 0…1, from its largest level. Empty when the images do not fit.
    public func covers(cell: GlyphCellSize) -> [Double] {
        guard fits(cell) else { return [] }
        return (0..<count).map { i in
            let image = image(i, level: 0, cell: cell)
            return image.isEmpty ? 0 : Double(image.reduce(0) { $0 + Int($1) }) / (255 * Double(image.count))
        }
    }

    /// A character's mean coverage in each of its six boxes, unscaled; empty when the images do not fit.
    private func means(of index: Int, cell: GlyphCellSize) -> [Double] {
        let image = image(index, level: 0, cell: cell)
        guard !image.isEmpty else { return [] }
        let side = Self.side(of: cell, level: 0)
        let h = Double(side.height)
        let rows = [0, Int((h / 3 + 0.5).rounded(.down)), Int((2 * h / 3 + 0.5).rounded(.down)), side.height]
        let columns = [0, side.width / 2, side.width]
        var sums = [Int](repeating: 0, count: 6)
        image.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            for down in 0..<3 {
                for row in rows[down]..<rows[down + 1] {
                    for across in 0..<2 {
                        for column in columns[across]..<columns[across + 1] {
                            sums[down * 2 + across] += Int(bytes[row * side.width + column])
                        }
                    }
                }
            }
        }
        return (0..<6).map { b in
            let area = (rows[b / 2 + 1] - rows[b / 2]) * (columns[b % 2 + 1] - columns[b % 2])
            return area > 0 ? Double(sums[b]) / (255 * Double(area)) : 0
        }
    }

    /// What is wrong with a set of characters, or nil: one to `GlyphCaps.chars`, each once, none a control character
    /// (U+0000…U+001F, U+007F…U+009F).
    public static func problem(_ set: String) -> String? {
        let scalars = Array(set.unicodeScalars)
        guard !scalars.isEmpty else { return "chars: no character; a theme with chars has at least one" }
        guard scalars.count <= GlyphCaps.chars else {
            return "chars: \(scalars.count) characters, over the \(GlyphCaps.chars) a theme may have"
        }
        var seen = Set<Unicode.Scalar>()
        for (i, scalar) in scalars.enumerated() {
            let code = String(format: "U+%04X", scalar.value)
            guard !(0...0x1f).contains(scalar.value), !(0x7f...0x9f).contains(scalar.value) else {
                return "chars: character \(i) is a control character, \(code)"
            }
            guard seen.insert(scalar).inserted else { return "chars: \"\(scalar)\" (\(code)) is there twice" }
        }
        return nil
    }

    /// What is wrong with images of `count` characters for a cell, or nil: they are `bytes(count:cell:)` bytes.
    public static func imagesProblem(_ bytes: Int, count: Int, cell: GlyphCellSize) -> String? {
        let want = Self.bytes(count: count, cell: cell)
        guard bytes != want else { return nil }
        return "chars: the images are \(bytes) bytes; \(count) characters in a cell of \(cell.width) × \(cell.height) pt "
            + "take \(want)"
    }
}
