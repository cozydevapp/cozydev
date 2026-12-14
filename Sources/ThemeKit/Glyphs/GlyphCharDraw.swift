import CoreGraphics
import CoreText
import CozyCore
import Foundation

/// A theme's characters drawn from the font the tool carries, JetBrains Mono Regular, as the images `GlyphChars` reads
/// (R1, R3). The engine has no font: the bake draws every character here, and nothing is ever drawn from a font of the
/// system.
public enum GlyphCharDraw {
    /// The characters a theme that asks for `chars: true` is given, in the order a cell names them.
    public static let standard = " .':-~=+*ox%#@0123456789v^AIlitrcseanmwMWNHKXZTLJY/\\|()[]<>,;_\"!"

    /// The font at `size` points, made from the resource's file and never looked up by name.
    public static func font(size: Double) throws -> CTFont {
        CTFontCreateWithFontDescriptor(try descriptor(), CGFloat(size), nil)
    }

    /// Every level's images of the characters of `set` (counted in Unicode scalars) in a cell: level 0 of each in
    /// order, then level 1, 2 and 3, each image row-major from the top-left, a byte of coverage a pixel. Each level is
    /// drawn at its own size. Throws `BakeError.glyphs` naming the first character the font has no glyph for.
    public static func images(of set: String, cell: GlyphCellSize) throws -> Data {
        let base = try font(size: 1)
        let glyphs = try set.unicodeScalars.map { try glyph(for: $0, in: base) }
        let fit = sitting(in: cell, font: base)
        var out = Data(capacity: GlyphChars.bytes(count: glyphs.count, cell: cell))
        for level in 0..<GlyphChars.levels {
            let side = GlyphChars.side(of: cell, level: level)
            let scale = CGFloat(8 >> level)
            let sized = try font(size: Double(fit.size * scale))
            let origin = CGPoint(x: fit.origin.x * scale, y: fit.origin.y * scale)
            for glyph in glyphs {
                out.append(draw(glyph, font: sized, at: origin, width: side.width, height: side.height))
            }
        }
        return out
    }

    /// How a letter sits in a cell of the smallest level (a pixel a point): the font's size in points and the glyph's
    /// origin from the cell's bottom-left. The size is the largest at which the advance fits the width and the tallest
    /// reach of printable ASCII fits the height; the advance is centred across and the reach down, and the origin is
    /// snapped to whole pixels of the 2× level.
    static func sitting(in cell: GlyphCellSize, font base: CTFont) -> (size: CGFloat, origin: CGPoint) {
        let side = GlyphChars.side(of: cell, level: GlyphChars.levels - 1)
        let w = CGFloat(side.width), h = CGFloat(side.height)
        var ascii = Array("!\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~".utf16)
        var glyphs = [CGGlyph](repeating: 0, count: ascii.count)
        _ = CTFontGetGlyphsForCharacters(base, &ascii, &glyphs, ascii.count)
        var rects = [CGRect](repeating: .zero, count: glyphs.count)
        CTFontGetBoundingRectsForGlyphs(base, .horizontal, glyphs, &rects, glyphs.count)
        let top = rects.map(\.maxY).max() ?? 1, bottom = rects.map(\.minY).min() ?? 0
        var advance = CGSize.zero
        CTFontGetAdvancesForGlyphs(base, .horizontal, glyphs, &advance, 1)
        let reach = max(top - bottom, 0.001), wide = max(advance.width, 0.001)
        let size = min(w / wide, h / reach)
        let x = (w - wide * size) / 2
        let y = (h - reach * size) / 2 - bottom * size
        return (size, CGPoint(x: (x * 2).rounded() / 2, y: (y * 2).rounded() / 2))
    }

    /// The font's own glyph for a character, or the refusal that names it.
    private static func glyph(for scalar: Unicode.Scalar, in font: CTFont) throws -> CGGlyph {
        var units = Array(String(scalar).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        guard CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count), glyphs[0] != 0 else {
            throw BakeError.glyphs(
                "chars: the font has no glyph for \"\(scalar)\" (\(String(format: "U+%04X", scalar.value))); "
                    + "a theme's characters are drawn from JetBrains Mono alone")
        }
        return glyphs[0]
    }

    /// One glyph's coverage, row-major from the top: drawn antialiased into an alpha-only bitmap, without font
    /// smoothing or subpixel positioning; what reaches past the bitmap is cut.
    private static func draw(_ glyph: CGGlyph, font: CTFont, at origin: CGPoint, width: Int, height: Int) -> Data {
        var pixels = [UInt8](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)
            else { return }
            context.setAllowsAntialiasing(true)
            context.setShouldAntialias(true)
            context.setAllowsFontSmoothing(false)
            context.setShouldSmoothFonts(false)
            context.setAllowsFontSubpixelPositioning(false)
            context.setShouldSubpixelPositionFonts(false)
            context.setAllowsFontSubpixelQuantization(false)
            context.setShouldSubpixelQuantizeFonts(false)
            context.setFillColor(gray: 1, alpha: 1)
            var glyph = glyph, position = origin
            CTFontDrawGlyphs(font, &glyph, &position, 1, context)
            context.flush()
        }
        return Data(pixels)
    }

    nonisolated(unsafe) private static var loaded: CTFontDescriptor?
    private static let lock = NSLock()

    /// The font's descriptor, made once from the resource's bytes.
    private static func descriptor() throws -> CTFontDescriptor {
        lock.lock()
        defer { lock.unlock() }
        if let loaded { return loaded }
        guard let url = Bundle.module.url(forResource: "JetBrainsMono-Regular", withExtension: "ttf", subdirectory: "Fonts"),
            let data = try? Data(contentsOf: url),
            let made = CTFontManagerCreateFontDescriptorFromData(data as CFData)
        else { throw BakeError.glyphs("chars: the tool's font, Fonts/JetBrainsMono-Regular.ttf, cannot be read") }
        loaded = made
        return made
    }
}
