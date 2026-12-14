import Foundation

/// The thresholds a toned pixel's tone is held against, each a square of ranks laid row-major, every rank of
/// `0..<side × side` once, so that a tone of k / (side × side) lights exactly k texels of a square (R6).
public enum GlyphThreshold {
    public static func ranks(_ kind: GlyphSurface.Threshold) -> (side: Int, ranks: [UInt16]) {
        switch kind {
        case .bayer: (8, bayer)
        case .blue: (64, blue)
        }
    }

    /// The 8 × 8 ordered matrix: a texel's rank is the bits of `x xor y` and of `y` interleaved, read reversed.
    static let bayer: [UInt16] = (0..<64).map { i in
        let x = i % 8, y = i / 8
        var rank = 0
        for bit in 0..<3 {
            rank |= ((x ^ y) >> bit & 1) << (2 * (2 - bit) + 1) | (y >> bit & 1) << (2 * (2 - bit))
        }
        return UInt16(rank)
    }

    /// 64 × 64 ranks of blue noise, made by `scripts/make-blue-noise` and read once from CozyCore's resources.
    static let blue: [UInt16] = blue(from: resource)

    /// The ranks a file holds, 4 096 little-endian `UInt16`s; for anything else Bayer's ranks tiled eight times each
    /// way, each tile's ranks after the tile before's, so every rank is still there once, and a line on stderr.
    static func blue(from data: Data?) -> [UInt16] {
        let count = 64 * 64
        if let data, data.count == count * 2 {
            let bytes = [UInt8](data)
            let ranks = (0..<count).map { UInt16(bytes[2 * $0]) | UInt16(bytes[2 * $0 + 1]) << 8 }
            if Set(ranks).count == count, ranks.allSatisfy({ Int($0) < count }) { return ranks }
        }
        FileHandle.standardError.write(Data(
            "GlyphThreshold: blue-64.bin is \(data.map { "\($0.count) bytes" } ?? "missing") or not every rank once, so blue noise is Bayer's matrix tiled\n".utf8))
        return (0..<count).map { i in
            let x = i % 64, y = i / 64
            return bayer[y % 8 * 8 + x % 8] * 64 + UInt16(y / 8 * 8 + x / 8)
        }
    }

    /// The file's bytes. In the app the bundle sits in Contents/Resources, which SwiftPM's generated accessor does not
    /// look in, so the app's copy is looked for first, and `Bundle.module` (the tests and the tools) only after.
    private static var resource: Data? {
        let bundle = Bundle.main.resourceURL.flatMap { Bundle(url: $0.appendingPathComponent("cozydev_CozyCore.bundle")) }
            ?? Bundle.module
        return bundle.url(forResource: "blue-64", withExtension: "bin", subdirectory: "Glyphs")
            .flatMap { try? Data(contentsOf: $0) }
    }
}
