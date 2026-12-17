import CoreGraphics
import Testing
@testable import CozyCore

/// The panel's own shadow, the pictures captured from macOS's shadow of it: there for both sides and both lights,
/// the left a mirror of the right, and stretched only where stretching moves no pixel.
@Suite struct PanelShadowArtTests {
    private func pixels(_ image: CGImage) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        // The context writes through the pointer while it draws, so it lives only inside the closure that lends it.
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }

    @Test(arguments: [PanelShadowArt.Part.shadow, .rim], [false, true])
    func everyPictureIsThereForBothSidesAndTheLeftMirrorsTheRight(part: PanelShadowArt.Part, dark: Bool) throws {
        let right = try #require(PanelShadowArt.image(part, dark: dark, left: false))
        let left = try #require(PanelShadowArt.image(part, dark: dark, left: true))
        #expect(left.width == right.width && left.height == right.height)
        let r = pixels(right), l = pixels(left), w = right.width
        var unlike = 0
        for y in 0..<right.height {
            for x in 0..<w where r[(y * w + x) * 4 ..< (y * w + x) * 4 + 4] != l[(y * w + w - 1 - x) * 4 ..< (y * w + w - x) * 4] {
                unlike += 1
            }
        }
        #expect(unlike == 0)
    }

    @Test(arguments: [PanelShadowArt.Part.shadow, .rim], [false, true])
    func theStretchedBandIsTheSameAlongItsLength(part: PanelShadowArt.Part, dark: Bool) throws {
        // Stretching repeats the band's middle rows and columns, so a corner keeps its shape only when every row
        // in the band is the same, and every column.
        let image = try #require(PanelShadowArt.image(part, dark: dark, left: false))
        let p = pixels(image), w = image.width, h = image.height
        let c = PanelShadowArt.center
        let x0 = Int((c.minX * Double(w)).rounded()), x1 = Int((c.maxX * Double(w)).rounded())
        let y0 = Int((c.minY * Double(h)).rounded()), y1 = Int((c.maxY * Double(h)).rounded())
        #expect(x1 - x0 >= 2 && y1 - y0 >= 2)
        func row(_ y: Int) -> ArraySlice<UInt8> { p[y * w * 4 ..< (y + 1) * w * 4] }
        func column(_ x: Int) -> [UInt8] { (0..<h).flatMap { y in p[(y * w + x) * 4 ..< (y * w + x) * 4 + 4] } }
        for y in y0..<y1 { #expect(row(y) == row(y0)) }
        for x in x0..<x1 { #expect(column(x) == column(x0)) }
    }

    @Test func theDarkAndLightShadowsDiffer() throws {
        // macOS draws the panel's shadow otherwise in the dark, so the dark picture must be its own.
        let dark = try #require(PanelShadowArt.image(.shadow, dark: true, left: false))
        let light = try #require(PanelShadowArt.image(.shadow, dark: false, left: false))
        #expect(pixels(dark) != pixels(light))
    }
}
