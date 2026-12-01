import Foundation

/// One of the day's mushrooms, as the garden's layout places it.
public struct Mushroom: Equatable, Sendable {
    /// Its foot's middle, in points from the garden's left end.
    public var x: Int
    /// 0 in the front row, 1 in the back row, which stands a point higher and is drawn first.
    public var row: Int
    public var size: MushroomSize
    /// 0..<ThingSprites.capColours.
    public var colour: Int
    /// 1 for the day's first mushroom, up to 12.
    public var planted: Int
}

/// Where the day's mushrooms stand on the garden's ground, and how large each has grown.
///
/// Commits 1...12 plant a small mushroom each; 13...20 grow the eight oldest to medium in the order they came;
/// 21...24 grow the four oldest to large; after that nothing more shows. There are twelve spots, six in a front
/// row and six in a back row half a spot to the side. Which mushroom comes up at which spot, its cap's colour
/// and a point's jitter either way follow from the day's name alone, so every window shows the same garden, a
/// later commit moves none that stood, and the next day's garden looks different.
public enum GardenLayout {
    /// The mushrooms a garden holds, and how many stand in a row.
    static let spots = 12
    static let perRow = 6
    /// How many of the oldest grow to medium, and how many of those on to large.
    static let mediums = 8
    static let larges = 4

    /// The mushrooms that stand after `commits` commits on `day` (`GardenDay.name`), on a ground `length` points
    /// long, in the order they were planted. None for no commits or a ground with no length.
    public static func mushrooms(commits: Int, day: String, length: Int) -> [Mushroom] {
        let count = min(max(commits, 0), spots)
        guard count > 0, length > 0 else { return [] }
        var numbers = Numbers(state: hash(day))
        // The day's order of the spots: mushroom k comes up at the k:th of them.
        var order = Array(0..<spots)
        for i in stride(from: spots - 1, to: 0, by: -1) { order.swapAt(i, numbers.next(i + 1)) }
        let pitch = Double(length) / Double(perRow)
        return (1...count).map { planted in
            let spot = order[planted - 1]
            let row = spot / perRow
            let colour = numbers.next(ThingSprites.capColours)
            let jitter = numbers.next(3) - 1
            // The front row's spots a quarter of a spot in from the left end, the back row's half a spot on.
            let middle = (Double(spot % perRow) + (row == 0 ? 0.25 : 0.75)) * pitch
            let x = min(max(Int(middle.rounded(.down)) + jitter, 0), length - 1)
            let size: MushroomSize
            if planted <= larges, commits >= spots + mediums + planted {
                size = .large
            } else if planted <= mediums, commits >= spots + planted {
                size = .medium
            } else {
                size = .small
            }
            return Mushroom(x: x, row: row, size: size, colour: colour, planted: planted)
        }
    }

    /// The mushroom the newest commit planted or grew, by its `planted` number; nil for 0 commits and past 24.
    public static func newest(commits: Int) -> Int? {
        switch commits {
        case 1...spots: return commits
        case (spots + 1)...(spots + mediums): return commits - spots
        case (spots + mediums + 1)...(spots + mediums + larges): return commits - spots - mediums
        default: return nil
        }
    }

    /// How many rows the garden's ground has climbed `x` points from its left end: the straight line to its right
    /// end, `length` points on and `rise` rows above the left, at the nearest row. The mushrooms stand on this row.
    public static func climb(rise: Int, at x: Double, length: Int) -> Int {
        guard length > 0, x.isFinite else { return 0 }
        return Int((Double(rise) * x / Double(length)).rounded())
    }

    /// FNV-1a over the text's UTF-8, 64 bits: the same number for the same day at every launch and on every Mac,
    /// which Swift's own `Hasher` is not.
    static func hash(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return hash
    }

    /// The numbers a day's layout is drawn from, one after another: SplitMix64 from the day's hash.
    private struct Numbers {
        var state: UInt64

        /// The next number, in 0..<`count`.
        mutating func next(_ count: Int) -> Int {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return Int(z % UInt64(max(count, 1)))
        }
    }
}
