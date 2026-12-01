import CoreGraphics
import CoreText
import Foundation

/// solar-clawd's prose test (tools/preview/shader.mjs:165-185) over a shot: four paragraphs of a reply, in Menlo
/// 13 pt on 16-pt rows from the frame's top, in cozydev's foreground #f4f1ea, Claude Code's grey #999999, a dim
/// #505050 and the foreground again, to see how text reads over a bright sky. The rim is approximated as the
/// glyphs stroked 2 px out in the ink #0e1430 at the scene's rim alpha; Ghostty's own rim and glyphs differ, so
/// it is a preview, and the caption at the bottom says so. The eye check uses the real app.
public enum TextOverlay {
    static let fontSize = 13.0
    static let rowHeight = 16.0
    static let left = 16.0
    /// The top of the first row, in points from the frame's top.
    static let firstRowTop = 16.0
    /// The caption's row at the bottom, which the prose stops above.
    static let captionHeight = 20.0
    /// How far the rim reaches out from a glyph's edge, in PNG pixels: 2, as Ghostty's radius 2.
    static let rimPixels = 2.0
    static let inks: [(r: Double, g: Double, b: Double)] = [
        (0xf4, 0xf1, 0xea), (0x99, 0x99, 0x99), (0x50, 0x50, 0x50), (0xf4, 0xf1, 0xea),
    ].map { ($0.0 / 255, $0.1 / 255, $0.2 / 255) }
    static let ink = (r: 0x0e / 255.0, g: 0x14 / 255.0, b: 0x30 / 255.0)
    static let words = """
        Det fanns förr en fyrvaktare på en liten ö långt ut i Bottenhavet som hade för vana att skriva ner vädret \
        varje morgon i en tjock, klotbunden bok. Han skrev inte bara vindriktning och lufttryck, utan också hur \
        himlen såg ut.
        """.split(separator: " ").map(String.init)

    public static func caption(rim: Double) -> String {
        "preview, approximate rim at alpha \(String(format: "%.2f", rim))"
    }

    /// The prose's rows as solar-clawd wraps them: each paragraph three times the words from its own start, the
    /// first marked ●, the rest of its lines indented, a blank row after each. The ink is an index into `inks`.
    static func rows(width: Double, font: CTFont) -> [(text: String, ink: Int)] {
        let most = width - 2 * left
        var rows: [(String, Int)] = []
        for p in 0..<4 {
            var line = p == 0 ? "● " : "  "
            for i in 0..<(3 * words.count) {
                let word = words[(i + p * 7) % words.count]
                if measure(line + word, font: font) > most {
                    rows.append((line, p))
                    line = "  "
                }
                line += word + " "
            }
            rows.append((line, p))
            rows.append(("", p))
        }
        return rows
    }

    /// Draws the prose and the caption into a context of PNG pixels, two a point, whose frame is `width` ×
    /// `height` points.
    static func draw(into context: CGContext, width: Double, height: Double, rim: Double) {
        let font = CTFontCreateWithName("Menlo" as CFString, fontSize, nil)
        let ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        func color(_ c: (r: Double, g: Double, b: Double)) -> CGColor {
            CGColor(colorSpace: space, components: [c.r, c.g, c.b, 1])!
        }

        // Each row's text, its ink and its baseline in points from the top.
        var placed: [(text: String, ink: CGColor, baseline: Double)] = []
        let bottom = height - captionHeight
        for (i, row) in rows(width: width, font: font).enumerated() {
            let top = firstRowTop + Double(i) * rowHeight
            guard top + rowHeight <= bottom else { break }
            guard !row.text.isEmpty else { continue }
            placed.append((row.text, color(inks[row.ink]), top + (rowHeight - ascent - descent) / 2 + ascent))
        }
        placed.append((caption(rim: rim), color(inks[0]), height - (captionHeight - ascent - descent) / 2 - descent))

        context.saveGState()
        context.scaleBy(x: 2, y: 2)
        context.setShouldSmoothFonts(false)
        context.setShouldAntialias(true)
        // The rim: every glyph stroked in the ink, all of it laid at the rim's alpha at once, so where two strokes
        // overlap it is no darker.
        let reach = rimPixels / 2  // points out from the outline: the stroke is twice as wide, centred on it
        let strokePercent = 2 * reach / fontSize * 100
        context.setAlpha(min(max(rim.isFinite ? rim : 0, 0), 1))
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        for row in placed {
            draw(row.text, at: row.baseline, height: height, into: context, attributes: [
                kCTFontAttributeName as NSAttributedString.Key: font,
                kCTStrokeColorAttributeName as NSAttributedString.Key: color(ink),
                kCTStrokeWidthAttributeName as NSAttributedString.Key: strokePercent,
            ])
        }
        context.endTransparencyLayer()
        context.setAlpha(1)
        for row in placed {
            draw(row.text, at: row.baseline, height: height, into: context, attributes: [
                kCTFontAttributeName as NSAttributedString.Key: font,
                kCTForegroundColorAttributeName as NSAttributedString.Key: row.ink,
            ])
        }
        context.restoreGState()
    }

    private static func draw(
        _ text: String, at baseline: Double, height: Double, into context: CGContext,
        attributes: [NSAttributedString.Key: Any]
    ) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        context.textPosition = CGPoint(x: left, y: height - baseline)
        CTLineDraw(line, context)
    }

    private static func measure(_ text: String, font: CTFont) -> Double {
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: [kCTFontAttributeName as NSAttributedString.Key: font]))
        return CTLineGetTypographicBounds(line, nil, nil, nil)
    }
}
