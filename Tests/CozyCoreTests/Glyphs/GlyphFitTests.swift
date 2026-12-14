import Foundation
import Testing

@testable import CozyCore

/// The windows, cells, screens and density lists the fit and the grid are tried over.
enum FitCases {
    struct Window { let width: Int, height: Int, textRight: Double? }

    /// The text's right edge by the app's rule in a window showing a glyph theme: the scene's gap of 240 pt times the
    /// height over 600, in steps of a sixth held to 1...4, the text between 80 and 120 columns (680 and 1 000 pt).
    static func appTextRight(width: Int, height: Int) -> Double {
        let factor = min(max((Double(height) / 600 * 6).rounded(.down) / 6, 1), 4)
        return min(max(Double(width) - 240 * factor, 680), 1000)
    }

    static let widths = [300, 481, 700, 960, 1200, 1512, 1728, 2560, 3456, 5200]
    static let heights = [1, 7, 150, 300, 499, 600, 601, 733, 900, 982, 1117, 1440, 2234, 3000]
    /// Each width and height with the text's edge the app's rule gives, with none, and with one past the window.
    static let windows: [Window] = widths.flatMap { w in
        heights.flatMap { h in
            [Window(width: w, height: h, textRight: appTextRight(width: w, height: h)),
             Window(width: w, height: h, textRight: nil),
             Window(width: w, height: h, textRight: Double(w) + 10)]
        }
    }
    static let cells = [
        GlyphCellSize(width: 3, height: 3), GlyphCellSize(width: 2, height: 2), GlyphCellSize(width: 4, height: 6),
        GlyphCellSize(width: 5, height: 7), GlyphCellSize(width: 8, height: 8),
    ]
    static let screens = [1.0, 2.0]
    static let lists: [[Double]] = [[1], [1, 1.5], [1, 4.0 / 3], [1, 2, 4], [1, 1.25, 1.5, 3]]

    /// The strip a window leaves the scene, in screen points.
    static func strip(_ w: Window) -> Double {
        Double(w.width) - min(max(w.textRight ?? 0, 0), Double(w.width))
    }

    /// Whether `x` lies within a millionth of a whole number.
    static func whole(_ x: Double) -> Bool { abs(x - x.rounded()) < 1e-6 }

    static let eps = 1e-9
}

@Suite struct GlyphFitTests {
    @Test func theScaleIsTheLargestStepThatFits() {
        for cell in FitCases.cells {
            for screen in FitCases.screens {
                for list in FitCases.lists {
                    for density in list {
                        for w in FitCases.windows {
                            let desired = GlyphFit.desired(
                                width: Double(w.width), height: Double(w.height), textRight: w.textRight)
                            let fit = GlyphFit(desired: desired, cell: cell, density: density, pixelsPerPoint: screen)
                            let next = fit.scale
                                + GlyphFit.step(cell: cell, density: density, pixelsPerPoint: screen)
                            #expect(
                                next > desired + FitCases.eps || next > GlyphFit.ceiling + FitCases.eps,
                                "\(w) \(cell) \(density) @\(screen)x: \(fit.scale), a step more \(next) still fits \(desired)")
                        }
                    }
                }
            }
        }
    }

    @Test func noWindowGivesAScaleOutsideItsFloorAndCeiling() {
        let sizes: [(Int, Int)] = [(1, 1), (100_000, 100_000), (960, 600), (-5, 300), (300, 0)]
        let edges: [Double?] = [nil, .nan, -5, .infinity, -.infinity, 720]
        let cells = [GlyphCellSize(width: 0, height: 0), GlyphCellSize(width: 9, height: 40), .standard]
        let densities = [Double.nan, 1, 1.5, 4, 100, -2]
        for (width, height) in sizes {
            for edge in edges {
                for cell in cells {
                    for screen in [0, 2.5, 1, 2, .nan, .infinity] {
                        for density in densities {
                            let canvas = GlyphCanvas(
                                columns: 80, rows: 200, anchor: .middle, cell: cell, densities: [1, 1.5, 4])
                            let grid = GlyphGrid(
                                width: width, height: height, textRight: edge, canvas: canvas,
                                pixelsPerPoint: screen, drawn: density)
                            let unbounded = GlyphFit(
                                desired: .infinity, cell: cell, density: density, pixelsPerPoint: screen)
                            for fit in [grid.fit, unbounded] {
                                let floor = GlyphFit.floor(cell: cell, density: fit.density, pixelsPerPoint: screen)
                                #expect(
                                    fit.scale.isFinite && fit.scale >= floor - FitCases.eps
                                        && fit.scale <= GlyphFit.ceiling,
                                    "\(width) × \(height), edge \(String(describing: edge)), \(cell) @\(screen)x d \(density): \(fit.scale)")
                            }
                        }
                    }
                }
            }
        }
    }

    @Test func theDensestDensityNotOverTheDesiredScaleIsShown() {
        for list in FitCases.lists {
            for tenth in 2...60 {
                for desired in [Double(tenth) / 10, 4.0 / 3] {
                    let chosen = GlyphFit.density(desired: desired, of: list)
                    if desired < 1 {
                        #expect(chosen == list[0], "\(list) at \(desired): \(chosen)")
                    } else {
                        #expect(chosen <= desired + FitCases.eps, "\(list) at \(desired): \(chosen)")
                        let between = list.filter { $0 > chosen && $0 <= desired + FitCases.eps }
                        #expect(between.isEmpty, "\(list) at \(desired): \(chosen), but \(between) are nearer")
                    }
                }
            }
        }
    }
}

extension GlyphFitTests {
    /// R12: a canvas of 2 × 2 pt cells with tone cells of 1 pt fits where the tone cell is whole pixels, not only the
    /// cell, and its floor is still the cell's.
    @Test func aTonedThemeStepsWhereItsToneCellIsWholePixels() {
        let cell = GlyphCellSize(width: 2, height: 2)
        let canvas = GlyphCanvas(columns: 120, rows: 300, anchor: .top, cell: cell, densities: [1, 2], tone: 2)
        let tone = canvas.drawnTone, side = Double(canvas.toneCell?.width ?? 0)
        #expect(tone == 2 && side == 1)

        #expect(GlyphFit.step(cell: cell, density: 1, pixelsPerPoint: 2, tone: tone) == 0.5)
        #expect(GlyphFit(desired: 1.3, cell: cell, density: 1, pixelsPerPoint: 2, tone: tone).scale == 1)
        #expect(GlyphFit(desired: 1.6, cell: cell, density: 1, pixelsPerPoint: 2, tone: tone).scale == 1.5)
        for density in [1.0, 2.0] {
            let step = GlyphFit.step(cell: cell, density: density, pixelsPerPoint: 2, tone: tone)
            var scale = GlyphFit.floor(cell: cell, density: density, pixelsPerPoint: 2, tone: tone)
            while scale <= GlyphFit.ceiling + FitCases.eps {
                let fit = GlyphFit(desired: scale, cell: cell, density: density, pixelsPerPoint: 2, tone: tone)
                let pixels = side * fit.scale / density * 2
                #expect(
                    FitCases.whole(pixels) && fit.tonePixels.width == Int(pixels.rounded())
                        && fit.tonePixels.height == fit.tonePixels.width,
                    "density \(density) at \(fit.scale): a tone cell of \(pixels) pixels, \(fit.tonePixels)")
                scale += step
            }
        }

        #expect(GlyphFit.step(cell: cell, density: 2, pixelsPerPoint: 2, tone: tone) == 1)
        #expect(GlyphFit(desired: 1.2, cell: cell, density: 2, pixelsPerPoint: 2, tone: tone).scale == 1)
        #expect(GlyphFit.step(cell: cell, density: 1, pixelsPerPoint: 2) == 0.25)

        // The grid hands the canvas's tone to its fit.
        let desired = GlyphFit.desired(width: 960, height: 600, textRight: 720)
        let grid = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: canvas, pixelsPerPoint: 2)
        #expect(grid.fit == GlyphFit(desired: desired, cell: cell, density: 1, pixelsPerPoint: 2, tone: tone))
        #expect(grid.fit.scale.truncatingRemainder(dividingBy: 0.5) == 0)
    }
}
