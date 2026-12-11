import Foundation

extension GlyphInks {
    /// Every ink at this elevation: between the two nearest stops that hold for the side, linearly, rounded to 8 bits;
    /// at or beyond the outermost such stop, that stop's.
    public func colours(elevation: Double, rising: Bool) -> [RGB] {
        let side: Side = rising ? .rising : .setting
        let held = stops.filter { $0.side == .both || $0.side == side }.sorted { $0.elevation < $1.elevation }
        guard let first = held.first, let last = held.last else { return [] }
        if elevation <= first.elevation { return first.colours }
        if elevation >= last.elevation { return last.colours }
        guard let upper = held.firstIndex(where: { $0.elevation >= elevation }) else { return last.colours }
        let a = held[upper - 1], b = held[upper]
        let span = b.elevation - a.elevation
        guard span > 0 else { return b.colours }
        let t = (elevation - a.elevation) / span
        func mix(_ x: UInt8, _ y: UInt8) -> UInt8 {
            UInt8(max(0, min(255, (Double(x) + (Double(y) - Double(x)) * t).rounded())))
        }
        return zip(a.colours, b.colours).map { RGB(r: mix($0.r, $1.r), g: mix($0.g, $1.g), b: mix($0.b, $1.b)) }
    }
}
