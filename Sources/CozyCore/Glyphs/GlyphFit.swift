import Foundation

/// A glyph cell's sides, whole: in the theme's points for a canvas's cell, in pixels for `GlyphFit.cellPixels`.
public struct GlyphCellSize: Equatable, Sendable, Codable {
    public var width: Int, height: Int
    public static let standard = GlyphCellSize(width: 3, height: 3)

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

/// How a glyph theme is drawn in a window: the screen points a theme point (`scale`), the density drawn, and a cell's
/// sides in whole pixels. The scale is the largest step at which a cell is whole pixels on the screen, not over what
/// the window asks for (`desired`, where the core lies wholly in the strip and the height) and not over the ceiling,
/// and never under the floor, where the canvas is cut from the edge farthest from its anchor.
public struct GlyphFit: Equatable, Sendable {
    public static let ceiling = 4.0
    /// The floor's shortest side of the theme's cell on the screen, in points.
    public static let smallestSide = 2.0
    /// What a fit bounds its inputs to: a cell's side in points, a density, and the pixels a point.
    static let sides = GlyphCaps.cellSide, densities = 1.0...4.0, pixels = 1.0...8.0
    /// A tone cell's side in the theme's points: a cell's side over its tone, so down to 1 (R12).
    static let toneSides = 1...8
    /// Below this a whole number of steps is counted as reached: a density of 4/3 is a step of itself.
    static let slack = 1e-9

    /// Screen points a theme point.
    public let scale: Double
    /// The density drawn.
    public let density: Double
    /// Density 1's cell in the theme's points, bounded; the drawn density's is its sides over `density`.
    public let cell: GlyphCellSize
    /// A cell of the density drawn, its sides in whole pixels.
    public let cellPixels: GlyphCellSize
    /// The screen's pixels a point, a whole number.
    public let pixelsPerPoint: Double
    /// A tone cell of the density drawn, its sides in whole pixels; the cell's own without tone.
    public let tonePixels: GlyphCellSize

    /// The scale at which the core (240 × 600 of the theme's points) lies wholly in the strip (the width right of the
    /// text's edge, the whole width without one) and the height; 0 with no strip and for anything not finite.
    public static func desired(width: Double, height: Double, textRight: Double?) -> Double {
        let edge = textRight ?? 0
        guard width.isFinite, height.isFinite, edge.isFinite, width > 0, height > 0 else { return 0 }
        // A text edge left of the window is the window's edge.
        let strip = width - min(max(edge, 0), width)
        guard strip > 0 else { return 0 }
        return min(strip / GlyphGrid.core.width, height / GlyphGrid.core.height)
    }

    /// The densest of `densities` not over `desired`; the first when none is, and 1 for an empty list.
    public static func density(desired: Double, of densities: [Double]) -> Double {
        guard let first = densities.first else { return 1 }
        return densities.filter { $0 <= desired + slack }.max() ?? first
    }

    /// The step a scale is counted in: the least scale at which a cell of `density` is whole pixels on the screen, and
    /// with a `tone` its tone cell too (R12).
    public static func step(cell: GlyphCellSize, density: Double, pixelsPerPoint: Double, tone: Int = 1) -> Double {
        let (c, d, p) = bounded(cell, density, pixelsPerPoint)
        return d / (p * Double(whole(toneCell(c, tone))))
    }

    /// R6's floor: the scale at which the theme's cell (density 1's) has its shorter side `smallestSide` on the screen,
    /// raised to the nearest step of the density drawn, and in density 1 never over 1.
    public static func floor(cell: GlyphCellSize, density: Double, pixelsPerPoint: Double, tone: Int = 1) -> Double {
        let (c, d, p) = bounded(cell, density, pixelsPerPoint)
        let per = p * Double(whole(toneCell(c, tone)))
        let least = smallestSide / Double(min(c.width, c.height))
        let steps = (least * per / d - slack).rounded(.up)
        let raised = steps * d / per
        return d == 1 ? min(raised, 1) : raised
    }

    /// The scale and density at which a canvas covers a view `width` × `height` screen points, as a background image
    /// fills: for each of the canvas's densities, densest first, the least scale in that density's own steps at which
    /// the canvas covers the view, held to the floor and the ceiling; the first density whose scale is at least the
    /// density itself and whose canvas covers the view at it is taken (a density whose steps stop short of the ceiling
    /// may not cover where another does), else the first whose scale is at least the density, and density 1 when none
    /// is. The density follows the scale drawn, not the unrounded one.
    public static func cover(width: Double, height: Double, canvas: GlyphCanvas, pixelsPerPoint: Double)
        -> (scale: Double, density: Double)
    {
        var fallback: (scale: Double, density: Double)?
        for density in canvas.densities.sorted(by: >) {
            let scale = cover(
                width: width, height: height, canvas: canvas, pixelsPerPoint: pixelsPerPoint, drawn: density)
            guard scale >= bounded(canvas.cell, density, pixelsPerPoint).density - slack else { continue }
            if covers(width: width, height: height, canvas: canvas, density: density, scale: scale) {
                return (scale, density)
            }
            fallback = fallback ?? (scale, density)
        }
        return fallback
            ?? (cover(width: width, height: height, canvas: canvas, pixelsPerPoint: pixelsPerPoint, drawn: 1), 1)
    }

    /// Whether the canvas, drawn in `density` at `scale`, is at least as wide and as tall as the view.
    static func covers(width: Double, height: Double, canvas: GlyphCanvas, density: Double, scale: Double) -> Bool {
        let c = canvas.cell
        let wide = Double(canvas.columns(at: density) * c.width) / density * scale
        let tall = Double(canvas.rows(at: density) * c.height) / density * scale
        return wide >= width - 1e-6 && tall >= height - 1e-6
    }

    /// The least scale in the steps of density `drawn` at which the canvas covers a view `width` × `height` screen
    /// points, held to the floor and to the largest step not over the ceiling; the floor for a view that is not finite.
    public static func cover(
        width: Double, height: Double, canvas: GlyphCanvas, pixelsPerPoint: Double, drawn: Double
    ) -> Double {
        let (c, d, p) = bounded(canvas.cell, drawn, pixelsPerPoint)
        let tone = canvas.drawnTone
        let step = Self.step(cell: c, density: d, pixelsPerPoint: p, tone: tone)
        let least = Self.floor(cell: c, density: d, pixelsPerPoint: p, tone: tone)
        // The canvas in the theme's points, in the drawn density's cells.
        let wide = Double(canvas.columns(at: d) * c.width) / d, tall = Double(canvas.rows(at: d) * c.height) / d
        guard width.isFinite, height.isFinite, wide > 0, tall > 0 else { return least }
        let needed = max(max(width, 0) / wide, max(height, 0) / tall)
        let steps = min((needed / step - slack).rounded(.up), (ceiling / step + slack).rounded(.down))
        return max(steps * step, least)
    }

    public init(
        desired: Double, cell: GlyphCellSize = .standard, density: Double = 1, pixelsPerPoint: Double = 2,
        tone: Int = 1
    ) {
        let (c, d, p) = Self.bounded(cell, density, pixelsPerPoint)
        let t = Self.toneCell(c, tone)
        let per = p * Double(Self.whole(t))
        let wanted = desired.isFinite ? min(max(desired, 0), Self.ceiling) : 0
        // Whole steps, counted over the scale; the step's own value is d / per.
        let steps = (wanted * per / d + Self.slack).rounded(.down)
        let scale = max(steps * d / per, Self.floor(cell: c, density: d, pixelsPerPoint: p, tone: tone))
        self.scale = scale
        self.density = d
        self.cell = c
        self.pixelsPerPoint = p
        cellPixels = GlyphCellSize(
            width: Int((Double(c.width) * scale / d * p).rounded()),
            height: Int((Double(c.height) * scale / d * p).rounded()))
        tonePixels = GlyphCellSize(
            width: Int((Double(t.width) * scale / d * p).rounded()),
            height: Int((Double(t.height) * scale / d * p).rounded()))
    }

    /// The tone cell of a bounded cell in the theme's points: its sides over `tone`, each 1...8; the cell itself for a
    /// tone that is not one of `GlyphCaps.tones` or does not divide both sides, drawn as a canvas without tone.
    static func toneCell(_ cell: GlyphCellSize, _ tone: Int) -> GlyphCellSize {
        guard GlyphCaps.tones.contains(tone), cell.width % tone == 0, cell.height % tone == 0 else { return cell }
        return GlyphCellSize(
            width: min(max(cell.width / tone, toneSides.lowerBound), toneSides.upperBound),
            height: min(max(cell.height / tone, toneSides.lowerBound), toneSides.upperBound))
    }

    /// The largest side, in the theme's points, of which both of a cell's sides are whole multiples.
    static func whole(_ cell: GlyphCellSize) -> Int { gcd(cell.width, cell.height) }

    static func bounded(_ cell: GlyphCellSize, _ density: Double, _ pixels: Double)
        -> (cell: GlyphCellSize, density: Double, pixels: Double)
    {
        let c = GlyphCellSize(
            width: min(max(cell.width, sides.lowerBound), sides.upperBound),
            height: min(max(cell.height, sides.lowerBound), sides.upperBound))
        let d = density.isFinite ? min(max(density, densities.lowerBound), densities.upperBound) : 1
        let p = pixels.isFinite ? min(max(pixels.rounded(), GlyphFit.pixels.lowerBound), GlyphFit.pixels.upperBound) : 1
        return (c, d, p)
    }

    static func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
}
