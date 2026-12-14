import Foundation
import Testing

@testable import CozyCore

@Suite struct GlyphThresholdTests {
    /// Every rank of a threshold once: what makes the share of a square's lit pixels its tone.
    @Test(arguments: GlyphSurface.Threshold.allCases)
    func eachThresholdHoldsEveryRankOnce(_ kind: GlyphSurface.Threshold) {
        let (side, ranks) = GlyphThreshold.ranks(kind)
        #expect(side > 0 && ranks.map(Int.init).sorted() == Array(0..<side * side), "\(kind): side \(side)")
    }

    /// The least distance, wrapping, between two texels whose rank is under `count`.
    static func closest(under count: Int, side: Int, ranks: [UInt16]) -> Double {
        let low = ranks.indices.filter { Int(ranks[$0]) < count }
        var least = Double.infinity
        for (n, a) in low.enumerated() {
            for b in low[(n + 1)...] {
                let dx = abs(a % side - b % side), dy = abs(a / side - b / side)
                let x = Double(min(dx, side - dx)), y = Double(min(dy, side - dy))
                least = min(least, (x * x + y * y).squareRoot())
            }
        }
        return least
    }

    /// Whether the texels whose rank is under `count` are the same set moved `by` texels across, or down.
    static func repeats(under count: Int, by: Int, side: Int, ranks: [UInt16]) -> Bool {
        let low = Set(ranks.indices.filter { Int(ranks[$0]) < count })
        let across = Set(low.map { $0 / side * side + ($0 % side + by) % side })
        let down = Set(low.map { ($0 / side + by) % side * side + $0 % side })
        return across == low || down == low
    }

    @Test func theBlueThresholdSpreadsItsLowestRanksAndRepeatsNoSmallerTile() {
        let (side, ranks) = GlyphThreshold.ranks(.blue)
        // White noise lays some of its lowest ranks side by side; void and cluster keeps them apart.
        let least = Self.closest(under: 64, side: side, ranks: ranks)
        #expect(least >= 4, "the 64 lowest ranks come within \(least) texels")
        // An ordered matrix tiled is the same set moved by its own side.
        #expect(!Self.repeats(under: 512, by: 8, side: side, ranks: ranks), "the ranks under 512 repeat every 8 texels")
    }

    @Test func aToneCellIsKeptThroughItsSixBytes() {
        let cells = [
            GlyphToneCell(column: 0, row: 0, tone: 0, surface: 0, coverage: 0),
            GlyphToneCell(column: 2047, row: 8191, tone: 255, surface: 31, coverage: 15),
            GlyphToneCell(column: 2047, row: 0, tone: 255, surface: 0, coverage: 15),
            GlyphToneCell(column: 0, row: 8191, tone: 0, surface: 31, coverage: 0),
            GlyphToneCell(column: 1024, row: 4096, tone: 128, surface: 16),
        ]
        var data = Data()
        for cell in cells { cell.append(to: &data) }
        #expect(data.count == cells.count * GlyphToneCell.recordBytes)
        for (i, cell) in cells.enumerated() {
            #expect(GlyphToneCell.at(i, in: data) == cell, "cell \(i)")
        }
    }

    /// Records that, read as cells, are a light that lays and feeds (bits 16, 17, 18 and 25) and a lens put that
    /// emits (bits 17–19 and 47): a tone cell of row 224 and tone 2, and one of row 448 with its top bit set by hand.
    static func misleading() -> Data {
        var data = Data()
        GlyphToneCell(column: 0, row: 224, tone: 2, surface: 0).append(to: &data)
        GlyphToneCell(column: 0, row: 448, tone: 0, surface: 0).append(to: &data)
        data[data.count - 1] |= 0x80
        return data
    }

    @Test(arguments: [GlyphLayer.Kind.still, .loop])
    func aToneLayersRecordsAreNotReadAsCells(_ kind: GlyphLayer.Kind) {
        let data = Self.misleading()
        // As cells, the records would be what the test says they are not.
        #expect(GlyphCell.at(0, in: data).lays && GlyphCell.at(0, in: data).feeds != nil)
        #expect(GlyphCell.at(1, in: data).mark == .lens && GlyphCell.at(1, in: data).emits)
        let layer = GlyphLayer(
            name: "mist", kind: kind, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 2)], cells: data,
            tone: GlyphToneLayer())
        let theme = GlyphTheme(
            name: "tarn", title: "Tarn", author: "Someone", license: "MIT", version: "1.0.0",
            canvas: GlyphCanvas(columns: 120, rows: 300, anchor: .top, cell: GlyphCellSize(width: 2, height: 2), tone: 2),
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 6, alpha: 1)],
            inks: GlyphInks(stops: [.init(elevation: 0, side: .both, colours: [RGB(r: 0, g: 0, b: 0), RGB(r: 255, g: 0, b: 0)])]),
            stack: [.layer(layer)], surfaces: [GlyphSurface(ramp: [0, 1])])
        let traits = GlyphTraits(of: theme)
        #expect(traits.tone)
        #expect(traits.lights.isEmpty && !traits.anyLight, "a tone cell read as a light")
        #expect(traits.rich.isEmpty, "a tone cell read as a rich put")
        #expect(traits.emitters.isEmpty, "a tone cell read as an emitter")
        let cells = GlyphCaps.use(of: theme, fileBytes: 0).first { $0.name == "cells a frame" }
        #expect(cells?.used == 0, "the cells a frame count \(cells?.used ?? -1) tone cells")
    }
}
