import Foundation

/// What a theme's stack uses that the engine draws only for a theme that uses it, by stack index, so a theme that does
/// not use a capability pays nothing for it.
public struct GlyphTraits: Equatable, Sendable {
    /// The entries whose marks need the rich marks pass: a layer with a put that is a lens, a square or a ring or is
    /// tiled, a tone with one of the three marks in its ramp, a particles field of one of them.
    public var rich: Set<Int>
    /// The layers that hold a light that lays its ink on its cell.
    public var lights: Set<Int>
    /// Whether any layer holds a light at all, one that lays or not: the shades' pass then leaves lights alone.
    public var anyLight: Bool

    public init(rich: Set<Int> = [], lights: Set<Int> = [], anyLight: Bool = false) {
        self.rich = rich
        self.lights = lights
        self.anyLight = anyLight
    }

    /// The rich marks a mark number is: a lens, a square or a ring.
    static func isRich(_ mark: GlyphMark) -> Bool { mark == .lens || mark == .square || mark == .ring }

    public init(of theme: GlyphTheme) {
        var rich = Set<Int>(), lights = Set<Int>(), anyLight = false
        for (i, entry) in theme.stack.enumerated() {
            switch entry {
            case .layer(let layer):
                if Self.hasRichPut(layer.cells) { rich.insert(i) }
                let found = Self.lights(layer.cells)
                if found.lays { lights.insert(i) }
                if found.any { anyLight = true }
            case .field(_, .tone(let tone), _, _):
                if tone.ramp.contains(where: { Self.isRich($0.mark) }) { rich.insert(i) }
            case .field(_, .particles(let particles), _, _):
                if Self.isRich(particles.mark) { rich.insert(i) }
            case .field(_, .waves, _, _):
                break
            }
        }
        self.rich = rich
        self.lights = lights
        self.anyLight = anyLight
    }

    /// Whether any cell in a layer's cells is a light, and whether any is one that lays: read from the bytes, the
    /// shade flag and the lays bit in the third (bits 16 and 17 of the cell) and the light flag in the fourth (bit 25).
    private static func lights(_ cells: Data) -> (any: Bool, lays: Bool) {
        cells.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var any = false, at = 0
            while at + GlyphCell.bytes <= bytes.count {
                if bytes[at + 2] & 1 == 1 && bytes[at + 3] & 0b10 != 0 {
                    if bytes[at + 2] & 0b10 != 0 { return (true, true) }
                    any = true
                }
                at += GlyphCell.bytes
            }
            return (any, false)
        }
    }

    /// Whether any put in a layer's cells is a lens, a square or a ring, or is tiled: read from the bytes, the shade
    /// flag and mark in the third (bits 16–21 of the cell) and the tile in the sixth (bit 46).
    private static func hasRichPut(_ cells: Data) -> Bool {
        let lens = UInt8(GlyphMark.lens.rawValue), ring = UInt8(GlyphMark.ring.rawValue)
        return cells.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var at = 0
            while at + GlyphCell.bytes <= bytes.count {
                let third = bytes[at + 2]
                if third & 1 == 0 {
                    let mark = third >> 1 & 0x1f
                    if (lens...ring).contains(mark) || bytes[at + 5] >> 6 & 1 == 1 { return true }
                }
                at += GlyphCell.bytes
            }
            return false
        }
    }
}
