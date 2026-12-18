import Foundation

/// R1: a density's canvas wider than 128 columns or taller than 512 rows is cut into tiles of at most 128 × 512 cells,
/// row-major, so a cell keeps its six bytes and says its place within its tile. Tile *t* has its origin at column
/// `128 × (t mod across)` and row `512 × (t / across)`; the last tile of a row or a column may be smaller. A strip
/// canvas in density 1 is one tile; a screen canvas wider than 128 columns is several in every density, density 1's
/// too. Every function bounds its inputs, so a hand-made count never traps.
public enum GlyphTiles {
    public static let columns = 128, rows = 512
    /// The most cells a side the functions count with: past every density's canvas.
    static let most = 1 << 20

    /// The tiles across a canvas of `columns`: at least one.
    public static func across(_ columns: Int) -> Int { max(1, (bound(columns) + Self.columns - 1) / Self.columns) }

    /// The tiles down a canvas of `rows`: at least one.
    public static func down(_ rows: Int) -> Int { max(1, (bound(rows) + Self.rows - 1) / Self.rows) }

    /// Where tile `tile` begins, in a canvas `across` tiles wide.
    public static func origin(_ tile: Int, across: Int) -> (column: Int, row: Int) {
        let t = bound(tile), a = max(1, bound(across))
        return (columns * (t % a), rows * (t / a))
    }

    /// Tile `tile`'s columns and rows in a canvas of `columns` × `rows`: 128 × 512, or what is left at the right edge
    /// and at the bottom; 0 × 0 for a tile past the canvas.
    public static func size(_ tile: Int, columns: Int, rows: Int) -> (columns: Int, rows: Int) {
        let c = bound(columns), r = bound(rows)
        let origin = origin(tile, across: across(c))
        let width = min(Self.columns, max(0, c - origin.column)), height = min(Self.rows, max(0, r - origin.row))
        return width == 0 || height == 0 ? (0, 0) : (width, height)
    }

    /// The tiles of a canvas of `columns` × `rows`.
    public static func count(columns: Int, rows: Int) -> Int { across(columns) * down(rows) }

    private static func bound(_ n: Int) -> Int { min(max(n, 0), most) }
}
