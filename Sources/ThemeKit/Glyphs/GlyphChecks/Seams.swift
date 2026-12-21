import CozyCore
import Foundation

/// G1: a loop does not jump at its seam, in the density of the theme it is given. The change from its last frame to its first, in cells (or a free loop's
/// marks, or a tone loop's tone cells), is no larger than the largest between two of its frames that follow each other.
/// A tone cell differs when one frame alone holds its place, when its surface or coverage differs, or when its tone
/// differs by more than `toneStep` of 255 (R28).
extension GlyphCheck {
    /// A frame's cells with their places in the whole canvas of a density, `columns` × `rows` of its cells: each
    /// cell's own column and row within its tile, its tile's origin added (R1). The cells lie as the frame's runs lay
    /// them, every tile's shades and then every tile's puts; a count past the cells the layer holds is cut to them. A
    /// tone layer's records are tone cells, never read as cells: it has none here.
    static func placed(_ layer: GlyphLayer, frame: Int, columns: Int, rows: Int)
        -> [(cell: GlyphCell, column: Int, row: Int)]
    {
        guard layer.tone == nil, layer.frames.indices.contains(frame) else { return [] }
        let f = layer.frames[frame]
        let held = layer.cells.count / GlyphCell.bytes
        let tiles = f.tiles.isEmpty ? [GlyphFrame.Tile(shades: f.shades, puts: f.puts)] : f.tiles
        let across = GlyphTiles.across(columns)
        var out: [(cell: GlyphCell, column: Int, row: Int)] = []
        var i = max(f.first, 0)
        for shades in [true, false] {
            for (t, tile) in tiles.enumerated() {
                let origin = GlyphTiles.origin(t, across: across)
                for _ in 0..<max(shades ? tile.shades : tile.puts, 0) where i < held {
                    let cell = GlyphCell.at(i, in: layer.cells)
                    out.append((cell, origin.column + cell.column, origin.row + cell.row))
                    i += 1
                }
            }
        }
        return out
    }

    /// A frame's cells by their place in the whole canvas of a density of `columns` × `rows` cells (`placed`), each as
    /// `value` gives it: a frame keeps one cell a place.
    static func places<Value>(
        _ layer: GlyphLayer, frame: Int, columns: Int, rows: Int, value: (GlyphCell) -> Value
    ) -> [Int: Value] {
        precondition(layer.cloud == nil, "a cloud's points move: it is held whole (cloudChanged)")
        precondition(!layer.free, "a free layer's frame is read by its marks' numbers (records)")
        var cells: [Int: Value] = [:]
        for (cell, column, row) in placed(layer, frame: frame, columns: columns, rows: rows) {
            cells[row << 24 | column] = value(cell)
        }
        return cells
    }

    /// A free layer's frame as its marks by their number in the frame, its records those of `form`, each as `value`
    /// gives it: two frames differ in the marks that differ at the same number, and in every number only one of them
    /// has.
    static func records<Value>(
        _ layer: GlyphLayer, frame: Int, form: GlyphForm, value: (GlyphFreeMark) -> Value
    ) -> [Int: Value] {
        precondition(layer.cloud == nil, "a cloud's points move: it is held whole (cloudChanged)")
        var marks: [Int: Value] = [:]
        guard layer.frames.indices.contains(frame) else { return marks }
        let f = layer.frames[frame]
        for i in f.first..<(f.first + f.cells) {
            marks[i - f.first] = value(GlyphFreeMark.at(i, in: layer.cells, form: form))
        }
        return marks
    }

    /// A tone layer's frame as its tone cells by their place in the layer's own steps (R1); the last record at a place
    /// wins, as the engine lays them. Empty for a layer of cells.
    static func toneCells(_ layer: GlyphLayer, frame: Int) -> [Int: GlyphToneCell] {
        guard layer.tone != nil, layer.frames.indices.contains(frame) else { return [:] }
        let f = layer.frames[frame]
        let held = layer.cells.count / GlyphToneCell.recordBytes
        var cells: [Int: GlyphToneCell] = [:]
        let start = max(f.first, 0), end = min(f.first + f.puts, held)
        guard start < end else { return cells }
        for i in start..<end {
            let cell = GlyphToneCell.at(i, in: layer.cells)
            // A column takes 14 bits (R10), so the row stands above them.
            cells[cell.row << 14 | cell.column] = cell
        }
        return cells
    }

    /// How far apart two tones may lie, of 255, and still be the same to G1 (R28).
    static let toneStep = 32

    /// The places at which two frames' tone cells differ, as G1 counts them: held by one alone, by both in another
    /// surface or coverage, or with tones more than `toneStep` apart.
    static func toneChanged(_ a: [Int: GlyphToneCell], _ b: [Int: GlyphToneCell]) -> Int {
        var count = 0
        for (place, cell) in a {
            guard let other = b[place] else { count += 1; continue }
            if cell.surface != other.surface || cell.coverage != other.coverage || abs(cell.tone - other.tone) > toneStep {
                count += 1
            }
        }
        for place in b.keys where a[place] == nil { count += 1 }
        return count
    }

    /// The places at which two frames' cells differ: held by one alone, or by both with different cells.
    static func changed<Value: Equatable>(_ a: [Int: Value], _ b: [Int: Value]) -> Int {
        var count = 0
        for (place, cell) in a where b[place] != cell { count += 1 }
        for place in b.keys where a[place] == nil { count += 1 }
        return count
    }

    static func seams(_ theme: GlyphTheme) -> [Finding] {
        theme.layers.compactMap { layer in
            guard layer.kind == .loop, layer.frames.count > 1 else { return nil }
            if layer.tone != nil {
                let frames = layer.frames.indices.map { toneCells(layer, frame: $0) }
                let steps = (1..<frames.count).map { toneChanged(frames[$0 - 1], frames[$0]) }
                let largest = steps.max() ?? 0
                let seam = toneChanged(frames[frames.count - 1], frames[0])
                guard seam > largest else { return nil }
                return Finding(
                    rule: "G1", severity: .fail,
                    detail: "tone loop \(layer.name) jumps at its seam: its last frame and its first differ in \(seam) "
                        + "tone cells, its frames that follow each other in at most \(largest)")
            }
            let frames = layer.frames.indices.map {
                layer.free
                    ? records(layer, frame: $0, form: theme.canvas.form) { [$0.raw, UInt64($0.high)] }
                    : places(layer, frame: $0, columns: theme.columns, rows: theme.rows) { [$0.raw] }
            }
            let steps = (1..<frames.count).map { changed(frames[$0 - 1], frames[$0]) }
            let largest = steps.max() ?? 0
            let seam = changed(frames[frames.count - 1], frames[0])
            guard seam > largest else { return nil }
            return Finding(
                rule: "G1", severity: .fail,
                detail: "loop \(layer.name) jumps at its seam: its last frame and its first differ in \(seam) cells, "
                    + "its frames that follow each other in at most \(largest)")
        }
    }
}
