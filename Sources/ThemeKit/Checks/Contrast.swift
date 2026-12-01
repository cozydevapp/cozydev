import CozyCore
import Foundation
import SceneEngine

/// The readability rules: the text's contrast over the window (R1), plates no lighter than the sky (R2) and the
/// stars by the text (R3). The contrast is spike/readability/contrast.py's, ported exactly: WCAG's ratio of the text
/// over each sampled pixel, with the rim, the ink #0e1430 at the rim's alpha, mixed over the pixel first, and the 5th
/// percentile of those ratios.
public enum Contrast {
    /// cozydev's foreground and Claude Code's grey, which must reach `target` (contrast.py:25-26).
    static let foreground = (244.0, 241.0, 234.0)
    static let grey = (153.0, 153.0, 153.0)
    static let target = 4.9
    /// The ink under every scene, which the rim is drawn in.
    static let ink = (Double(Shot.ink.r), Double(Shot.ink.g), Double(Shot.ink.b))

    /// R1's moments [the brief's], in Stockholm, each clear and with code 3.
    static let moments = [
        "2026-06-21T04:00", "2026-06-21T06:00", "2026-06-21T13:00", "2026-06-21T18:00", "2026-06-21T21:30",
        "2026-06-21T23:30", "2026-12-21T08:45", "2026-12-21T12:00", "2026-12-21T15:00", "2026-12-21T22:00",
    ]
    /// Clear and overcast (code 3) as `--weather` takes them: code, °C, wind, cover.
    static let weathers = [("clear", "0,10,3,0"), ("code 3", "3,10,3,100")]

    /// WCAG's relative luminance of a colour in 0...255 (contrast.py:29-35).
    static func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// A channel in 0...255 made linear, as contrast.py's `lin`.
    static func lin(_ c: Double) -> Double {
        let c = c / 255
        return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    /// WCAG's contrast ratio of two luminances (contrast.py:38-41).
    static func ratio(_ la: Double, _ lb: Double) -> Double {
        (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// `top` at `alpha` over `under`, each channel rounded half up as contrast.py's `over` does (contrast.py:44-45).
    static func over(_ top: Double, _ alpha: Double, _ under: Int) -> Int {
        Int(top * alpha + Double(under) * (1 - alpha) + 0.5)
    }

    /// A premultiplied pixel over the ink, as the window shows it: each channel rounded half up.
    static func shown(_ image: RGBAImage, _ i: Int) -> (Int, Int, Int) {
        let a = Double(image.pixels[i + 3]) / 255
        // Held to 255, for a pixel that is not premultiplied (a channel above its alpha).
        func channel(_ c: UInt8, _ ink: Double) -> Int { min(Int(Double(c) + ink * (1 - a) + 0.5), 255) }
        return (channel(image.pixels[i], ink.0), channel(image.pixels[i + 1], ink.1), channel(image.pixels[i + 2], ink.2))
    }

    /// WCAG ratio of `text` over each pixel, the 5th percentile, every 4th pixel (contrast.py:29-41, 239-250).
    ///
    /// `text` is in 0...255 as contrast.py's colours are. The image is the scene's layers, premultiplied over
    /// transparency as `OffscreenRender` reads them back; each pixel is first shown over the ink, then the rim, the
    /// ink at `rimAlpha`, is mixed over it, and the text's ratio taken against that. The pixels are sampled every 4th
    /// column of every 4th row from the top left, counted by colour, and the 5th percentile is the ratio at which the
    /// count passes int(0.05 × (total − 1)).
    public static func fifthPercentile(text: (Double, Double, Double), over image: RGBAImage, rimAlpha: Double) -> Double {
        guard image.width > 0, image.height > 0, image.pixels.count >= image.width * image.height * 4 else { return 0 }
        var counts: [UInt32: Int] = [:]
        for y in stride(from: 0, to: image.height, by: 4) {
            for x in stride(from: 0, to: image.width, by: 4) {
                let (r, g, b) = shown(image, (y * image.width + x) * 4)
                counts[UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b), default: 0] += 1
            }
        }
        let lt = luminance(text.0, text.1, text.2)
        let ratios = counts.map { key, n -> (Double, Int) in
            let r = Int(key >> 16), g = Int((key >> 8) & 0xFF), b = Int(key & 0xFF)
            let under = (over(ink.0, rimAlpha, r), over(ink.1, rimAlpha, g), over(ink.2, rimAlpha, b))
            return (ratio(lt, luminance(Double(under.0), Double(under.1), Double(under.2))), n)
        }.sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
        let total = counts.values.reduce(0, +)
        let k = Int(0.05 * Double(total - 1))
        var seen = 0
        for (r, n) in ratios {
            seen += n
            if seen > k { return r }
        }
        return ratios.last?.0 ?? 0
    }

    // MARK: R1 and R2

    /// R1 at each moment and weather: the foreground's 5th percentile at least `target` without the rim or with the
    /// doc's rim at that hour, whichever is higher, else a fail naming the moment and both numbers; the grey below it
    /// is a warn. R2 at each clear moment: a plate whose mean luminance is above the sky's behind it, a warn a plate.
    static func readability(file: URL, doc: SceneDoc, renderer: SceneRenderer) throws -> [Finding] {
        var findings: [Finding] = []
        let sky = doc.layers.firstIndex { $0.kind == .sky }
        let plates = doc.layers.indices.filter { doc.layers[$0].kind == .plates }
        /// Each plate lighter than the sky: at how many moments, and the moment with the most.
        var lighter: [String: (count: Int, moment: String, plate: Double, sky: Double)] = [:]
        var order: [String] = []
        var judged = 0
        for moment in moments {
            for (name, weather) in weathers {
                let options = try ShotOptions.parse(["--at", moment, "--weather", weather])
                let run = try ShotRun(file: file, options: options, renderer: renderer)
                let t = options.seconds
                let image = run.render(at: t, still: false)
                let rim = run.scene.textRim(at: options.at)
                for (colour, hex, severity) in [(foreground, "#f4f1ea", Severity.fail), (grey, "#999999", .warn)] {
                    let bare = fifthPercentile(text: colour, over: image, rimAlpha: 0)
                    let rimmed = fifthPercentile(text: colour, over: image, rimAlpha: rim)
                    guard max(bare, rimmed) < target else { continue }
                    findings.append(Finding(
                        rule: "R1", severity: severity,
                        detail: "\(moment) \(name): \(hex) reaches \(fixed(bare)) without the rim and \(fixed(rimmed)) "
                            + "with its alpha \(fixed(rim)), under \(target)"))
                }

                guard name == "clear", let sky else { continue }
                judged += 1
                let skyLuminance = CoverSums.skyLuminance(run.render(at: t, still: false, layers: [sky]))
                for layer in plates {
                    // Once a layer and a moment, so each of its plates, however many and however large, costs four
                    // lookups a table.
                    let sums = CoverSums(
                        layer: run.render(at: t, still: false, layers: [layer]), skyLuminance: skyLuminance)
                    var counted = Set<String>()
                    for box in run.scene.shownPlates(layer: layer, frame: run.frame(at: t)) {
                        guard let (plate, behind) = sums.means(in: box), plate > behind else { continue }
                        let key = "\(box.plate) in layer \(doc.layers[layer].name)"
                        if lighter[key] == nil { order.append(key) }
                        var found = lighter[key] ?? (0, moment, plate, behind)
                        // A plate shown by several items counts a moment once.
                        if counted.insert(key).inserted { found.count += 1 }
                        if plate - behind > found.plate - found.sky { (found.moment, found.plate, found.sky) = (moment, plate, behind) }
                        lighter[key] = found
                    }
                }
            }
        }
        for key in order {
            let found = lighter[key]!
            findings.append(Finding(
                rule: "R2", severity: .warn,
                detail: "plate \(key) is lighter than the sky behind it at \(found.count) of \(judged) clear moments, "
                    + "most at \(found.moment): mean luminance \(fixed(found.plate)) against \(fixed(found.sky))"))
        }
        return findings
    }

    /// R2's sums over one plates layer's render and the sky's, as summed-area tables: a plate's box's means are then
    /// four lookups a table, whatever the box's size, so a doc of a thousand items over the whole window costs what
    /// one does. Where the layer has any cover: its luminance, its colour unpremultiplied; how many pixels; and the
    /// sky's luminance over the ink.
    struct CoverSums {
        let width: Int, height: Int
        /// (width + 1) × (height + 1), a row and a column of zeros first: each entry sums the pixels above and to
        /// the left of its corner.
        private var plate: [Double], covered: [Int], sky: [Double]

        /// lin() of each byte, so a pixel of whole bytes is three lookups; equal to `luminance` on the bytes.
        static let lin = (0..<256).map { Contrast.lin(Double($0)) }

        /// The sky's luminance over the ink at each pixel, as `shown` has it: once a moment, for every plates layer.
        static func skyLuminance(_ sky: RGBAImage) -> [Double] {
            let n = sky.width * sky.height
            guard sky.pixels.count >= n * 4 else { return [] }
            let ink = Contrast.ink
            return lin.withUnsafeBufferPointer { lin in
                sky.pixels.withUnsafeBufferPointer { s in
                    (0..<n).map { p in
                        let i = p * 4
                        let k = 1 - Double(s[i + 3]) / 255
                        // A pixel that is not premultiplied (a channel above its alpha) would go past 255 over the
                        // ink; it is held to the table, which the unchecked read must never leave.
                        func at(_ c: UInt8, _ ink: Double) -> Double {
                            lin[min(max(Int(Double(c) + ink * k + 0.5), 0), 255)]
                        }
                        return 0.2126 * at(s[i], ink.0) + 0.7152 * at(s[i + 1], ink.1) + 0.0722 * at(s[i + 2], ink.2)
                    }
                }
            }
        }

        /// The tables for a plates layer's render over the sky's luminance from `skyLuminance`.
        init(layer: RGBAImage, skyLuminance behind: [Double]) {
            let width = layer.width, height = layer.height
            (self.width, self.height) = (width, height)
            let stride = width + 1, count = stride * (height + 1)
            var plate = [Double](repeating: 0, count: count), sky = plate
            var covered = [Int](repeating: 0, count: count)
            guard behind.count == width * height, layer.pixels.count >= width * height * 4 else {
                (self.plate, self.covered, self.sky) = (plate, covered, sky)
                return
            }
            Self.lin.withUnsafeBufferPointer { lin in
                layer.pixels.withUnsafeBufferPointer { p in
                    behind.withUnsafeBufferPointer { s in
                        plate.withUnsafeMutableBufferPointer { plate in
                            sky.withUnsafeMutableBufferPointer { sky in
                                covered.withUnsafeMutableBufferPointer { covered in
                                    for y in 0..<height {
                                        var rowPlate = 0.0, rowSky = 0.0, rowCovered = 0
                                        for x in 0..<width {
                                            let i = (y * width + x) * 4
                                            let a = Int(p[i + 3])
                                            if a == 255 {
                                                rowPlate += 0.2126 * lin[Int(p[i])] + 0.7152 * lin[Int(p[i + 1])]
                                                    + 0.0722 * lin[Int(p[i + 2])]
                                            } else if a > 0 {
                                                let d = Double(a)
                                                rowPlate += luminance(
                                                    Double(p[i]) * 255 / d, Double(p[i + 1]) * 255 / d,
                                                    Double(p[i + 2]) * 255 / d)
                                            }
                                            if a > 0 {
                                                rowSky += s[y * width + x]
                                                rowCovered += 1
                                            }
                                            let j = (y + 1) * stride + x + 1
                                            plate[j] = plate[j - stride] + rowPlate
                                            sky[j] = sky[j - stride] + rowSky
                                            covered[j] = covered[j - stride] + rowCovered
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            (self.plate, self.covered, self.sky) = (plate, covered, sky)
        }

        /// The mean luminance of the layer where it covers the box, inside the window, and of the sky in the same
        /// pixels; nil when it covers none of them.
        func means(in box: (plate: String, x: Int, y: Int, width: Int, height: Int)) -> (plate: Double, sky: Double)? {
            let x0 = min(max(box.x, 0), width), y0 = min(max(box.y, 0), height)
            let x1 = min(max(box.x + box.width, 0), width), y1 = min(max(box.y + box.height, 0), height)
            guard x1 > x0, y1 > y0 else { return nil }
            let stride = width + 1
            let n = covered[y1 * stride + x1] - covered[y0 * stride + x1] - covered[y1 * stride + x0]
                + covered[y0 * stride + x0]
            guard n > 0 else { return nil }
            func sum(_ table: [Double]) -> Double {
                table[y1 * stride + x1] - table[y0 * stride + x1] - table[y1 * stride + x0] + table[y0 * stride + x0]
            }
            return (sum(plate) / Double(n), sum(sky) / Double(n))
        }
    }

    // MARK: R3

    /// NIGHT, as the contact sheet has it.
    static let night = "2026-10-24T22:00"

    /// R3: at NIGHT with the rim at 0, the pixels over the ink lighter than luminance 0.6 in the upper two thirds of
    /// the window, a note for the open question of the stars by the text.
    static func starsByTheText(file: URL, renderer: SceneRenderer) throws -> Finding {
        let options = try ShotOptions.parse(["--at", night])
        let run = try ShotRun(file: file, options: options, renderer: renderer)
        let image = run.render(at: options.seconds, still: false)
        var count = 0
        for y in 0..<(image.height * 2 / 3) {
            for x in 0..<image.width {
                let s = shown(image, (y * image.width + x) * 4)
                if luminance(Double(s.0), Double(s.1), Double(s.2)) > 0.6 { count += 1 }
            }
        }
        return Finding(
            rule: "R3", severity: .info,
            detail: "\(count) scene pixels lighter than luminance 0.6 in the upper two thirds at \(night), the rim at 0")
    }

    /// A number to two decimals, whatever the locale.
    static func fixed(_ x: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), x) }
}
