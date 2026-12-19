import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The compare's pictures: labelled panels side by side, ΔE heat maps and animated PNGs.
public enum CompareImages {
    static let background = SIMD3<Double>(24, 26, 32)
    static let maskedColour = SIMD3<Double>(70, 70, 70)

    /// Panels in a row (or a column) with a label strip over each, on a dark ground.
    public static func panels(_ items: [(String, Raster)], vertical: Bool = false, gap: Int = 8) -> Raster {
        let maxH = items.map(\.1.height).max() ?? 0, maxW = items.map(\.1.width).max() ?? 0
        let label = max(22, min(44, (vertical ? maxW : maxH) / 40 + 18))
        let width = vertical ? maxW + 2 * gap : items.map(\.1.width).reduce(0, +) + gap * (items.count + 1)
        let height = vertical
            ? items.map { $0.1.height + label }.reduce(0, +) + gap * (items.count + 1) : maxH + label + 2 * gap
        var out = Raster(width: max(width, 1), height: max(height, 1), fill: background)
        var x = gap, y = gap
        var labels: [(String, Int, Int)] = []
        for (title, image) in items {
            labels.append((title, x, y))
            out.paste(image, x: x, y: y + label)
            if vertical { y += image.height + label + gap } else { x += image.width + gap }
        }
        return drawLabels(out, labels, size: Double(label) * 0.62)
    }

    /// Text drawn onto the image, each at its top left, in a light grey or in `colours`, one a label.
    static func drawLabels(
        _ image: Raster, _ labels: [(String, Int, Int)], size: Double, colours: [SIMD3<Double>]? = nil
    ) -> Raster {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return image }
        context.draw(image.cgImage(), in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let font = CTFontCreateWithName("Menlo" as CFString, size, nil)
        for (i, (text, x, y)) in labels.enumerated() {
            let colour = colours.flatMap { i < $0.count ? $0[i] / 255 : nil } ?? SIMD3(0.86, 0.87, 0.9)
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(
                    colorSpace: space, components: [colour.x, colour.y, colour.z, 1])!,
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            context.textPosition = CGPoint(x: Double(x) + 2, y: Double(image.height - y) - size * 1.15)
            CTLineDraw(line, context)
        }
        guard let made = context.makeImage(), let out = try? Raster(made) else { return image }
        return out
    }

    /// The ΔE between two images of one size, a pixel a pixel, as a heat map; masked pixels grey. Also the mean
    /// ΔE and the share over 10, of the pixels not masked.
    public static func heat(_ a: LabImage, _ b: LabImage, mask: PixelMask?, top: Double = 20) -> (Raster, mean: Double, over10: Double) {
        var out = Raster(width: a.width, height: a.height)
        var sum = 0.0, n = 0.0, over = 0.0
        for y in 0..<a.height {
            for x in 0..<a.width {
                if mask?[x, y] ?? false {
                    out[x, y] = (x / 4 + y / 4) % 2 == 0 ? maskedColour : maskedColour * 0.7
                    continue
                }
                let e = Double(LabImage.distance(a[x, y], b[x, y]))
                out[x, y] = Colour.heat(e, top: top)
                sum += e
                n += 1
                if e > 10 { over += 1 }
            }
        }
        return (out, n > 0 ? sum / n : 0, n > 0 ? over / n : 0)
    }

    /// An animated PNG, looping, each frame shown 1/fps s. Frames of another size are laid on the first's.
    public static func apng(_ frames: [Raster], fps: Double, to url: URL) throws {
        guard let first = frames.first else { throw CompareError("no frames for \(url.lastPathComponent)") }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, frames.count, nil)
        else { throw CompareError("ImageIO makes no PNG at \(url.path)") }
        CGImageDestinationSetProperties(
            destination,
            [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 0]] as CFDictionary)
        let delay = [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: 1 / fps, kCGImagePropertyAPNGUnclampedDelayTime: 1 / fps]] as CFDictionary
        for frame in frames {
            var f = frame
            if frame.width != first.width || frame.height != first.height {
                f = Raster(width: first.width, height: first.height, fill: background)
                f.paste(frame, x: 0, y: 0)
            }
            CGImageDestinationAddImage(destination, f.cgImage(), delay)
        }
        guard CGImageDestinationFinalize(destination) else { throw CompareError("the animated PNG \(url.path) did not encode") }
    }

    /// A strip of thumbnails in a row, each with its label.
    public static func strip(_ items: [(String, Raster)]) -> Raster { panels(items, gap: 4) }
}
