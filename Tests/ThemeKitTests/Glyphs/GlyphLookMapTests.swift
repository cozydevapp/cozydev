import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// A glyph theme's map: `look` with `map` draws each layer's own box, as `layer:<name>` counts it, over the frame it
/// already drew, and over the halved frame halved with it. The theme is written here: a bed of reeds low on the canvas
/// and a stone high at its right, beside the question's and the urgency's stills every source has.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphLookMapTests {
    static let body = """
        g.still("bed", (f) => { for (let c = 2; c <= 9; c++) for (let r = 12; r <= 15; r++) f.put(c, r, {mark: "dot", ink: white}); });
          g.still("stone", (f) => { for (let r = 3; r <= 5; r++) f.put(16, r, {mark: "dot", ink: white}); });
        """

    static func options(width: Int = 960, height: Int = 600) -> ShotOptions {
        var options = ShotOptions()
        (options.width, options.height, options.textRight) = (width, height, 720)
        return options
    }

    static func out(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("glyph-look-map-\(name)-\(UUID().uuidString)")
    }

    static func picture(_ output: StudioOutput, _ kind: String) throws -> Raster {
        let path = try #require(output.pictures.first { $0.kind == kind }?.path, "no \(kind) in \(output.text)")
        return try Reference.load(URL(fileURLWithPath: path))
    }

    /// The pixel at (x, y) as its three bytes.
    static func rgb(_ picture: Raster, _ x: Int, _ y: Int) -> [UInt8] {
        let i = 3 * (y * picture.width + x)
        return Array(picture.rgb[i..<(i + 3)])
    }

    @Test func everyLayerHasItsBoxOnTheMap() throws {
        let folder = try GlyphDensityBakeTests.folder(canvas: GlyphToneBakeTests.canvas, body: Self.body)
        let theme = try GlyphBake.theme(folder: folder.url, loopTicks: 0...0)
        let options = Self.options()
        let boxes = try GlyphShot.layerBoxes(theme: theme, options: options, tick: 0)
        #expect(Set(boxes.map(\.name)).isSuperset(of: ["bed", "stone"]), "\(boxes.map(\.name))")
        #expect(boxes.map(\.name) == theme.layers.map(\.name))
        for (name, box) in boxes {
            #expect(box == (try GlyphShot.rect("layer:\(name)", theme: theme, options: options, tick: 0, scale: GlyphShot.scale)), "\(name)")
        }
    }

    /// A model reading a frame of 1-pt dither sees false blocks; tone is judged from a low-passed copy, which look
    /// writes beside the whole frame and names in its text. A 1-pt checkerboard of ink 0 and 255 low-passed is flat.
    @Test func lookWritesALowPassedFrameBesideTheWhole() throws {
        // A checkerboard of 1-pt squares at two pixels a point; read in the interior, at least 4 pt from each edge.
        let (w, h, p) = (40, 30, 2)
        var pixels = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w where (x / p + y / p) % 2 == 0 {
                for c in 0..<3 { pixels[4 * (y * w + x) + c] = 0 }
            }
        }
        let blurred = RGBAImage(width: w, height: h, pixels: pixels).boxBlurred(points: 4, pixelsPerPoint: p)
        #expect(blurred.width == w && blurred.height == h)
        let margin = 4 * p
        for y in margin..<(h - margin) {
            for x in margin..<(w - margin) {
                for c in 0..<3 {
                    let v = Double(blurred.pixels[4 * (y * w + x) + c])
                    #expect(abs(v - 127.5) <= 2, "(\(x), \(y)) channel \(c) is \(v)")
                }
            }
        }

        let folder = try GlyphDensityBakeTests.folder(canvas: GlyphToneBakeTests.canvas, body: Self.body)
        let out = Self.out("lowpass")
        defer { try? FileManager.default.removeItem(at: out) }
        let output = try GlyphStudio.look(folder: folder.url, options: Self.options(), out: out)
        let path = out.appendingPathComponent("whole-lowpass.png").path
        #expect(FileManager.default.fileExists(atPath: path), "\(output.text)")
        #expect(output.text.contains(path), "\(output.text)")
        let whole = try Self.picture(output, "whole")
        let low = try Reference.load(URL(fileURLWithPath: path))
        #expect(low.width == whole.width && low.height == whole.height)
    }

    @Test func aMapOfAGlyphThemeIsDrawn() throws {
        let folder = try GlyphDensityBakeTests.folder(canvas: GlyphToneBakeTests.canvas, body: Self.body)
        let out = Self.out("drawn")
        defer { try? FileManager.default.removeItem(at: out) }
        let output = try GlyphStudio.look(folder: folder.url, options: Self.options(), map: true, out: out)
        #expect(FileManager.default.fileExists(atPath: out.appendingPathComponent("map.png").path), "\(output.text)")
        let map = try Self.picture(output, "map"), whole = try Self.picture(output, "whole")
        #expect(map.width == whole.width && map.height == whole.height)
        // The bed's box is outlined on the frame: its corner is drawn over, and the frame elsewhere is left alone.
        let theme = try GlyphBake.theme(folder: folder.url, loopTicks: 0...0)
        let bed = try GlyphShot.rect("layer:bed", theme: theme, options: Self.options(), tick: 0, scale: GlyphShot.scale)
        #expect(Self.rgb(map, bed.x, bed.y) != Self.rgb(whole, bed.x, bed.y))
        #expect(Self.rgb(map, 10, map.height - 10) == Self.rgb(whole, 10, map.height - 10))
    }

    @Test func aHalvedFramesMapIsHalvedToo() throws {
        // Full screen at two pixels a point is over what a picture holds a side: the whole frame and its map at half.
        let folder = try GlyphDensityBakeTests.folder(canvas: GlyphToneBakeTests.canvas, body: Self.body)
        let out = Self.out("halved")
        defer { try? FileManager.default.removeItem(at: out) }
        let options = Self.options(width: 1512, height: 982)
        let output = try GlyphStudio.look(folder: folder.url, options: options, map: true, out: out)
        let map = try Self.picture(output, "map"), whole = try Self.picture(output, "whole")
        #expect(whole.width == 1512 && map.width == whole.width && map.height == whole.height)
        let theme = try GlyphBake.theme(folder: folder.url, loopTicks: 0...0)
        let bed = try GlyphShot.rect("layer:bed", theme: theme, options: options, tick: 0, scale: GlyphShot.scale)
        // The box's corner at half its pixels is drawn over; the bed's middle at half is the frame's own.
        #expect(Self.rgb(map, bed.x / 2, bed.y / 2) != Self.rgb(whole, bed.x / 2, bed.y / 2), "\(bed)")
        let middle = (x: (bed.x + bed.w / 2) / 2, y: (bed.y + bed.h / 2) / 2)
        #expect(Self.rgb(map, middle.x, middle.y) == Self.rgb(whole, middle.x, middle.y))
    }

    @Test func twoLayersAtOnePlaceKeepTheirLabelsApart() throws {
        // Two layers drawn on the same cells, and a third whose box shares their corner: three labels at one spot.
        let body = """
            g.still("reed", (f) => { for (let r = 8; r <= 10; r++) f.put(12, r, {mark: "dot", ink: white}); });
              g.still("reed-shadow", (f) => { for (let r = 8; r <= 10; r++) f.put(12, r, {mark: "dot", ink: white}); });
              g.still("reed-tip", (f) => f.put(12, 10, {mark: "dot", ink: white}));
            """
        let folder = try GlyphDensityBakeTests.folder(canvas: GlyphToneBakeTests.canvas, body: body)
        let theme = try GlyphBake.theme(folder: folder.url, loopTicks: 0...0)
        let options = Self.options()
        let boxes = try GlyphShot.layerBoxes(theme: theme, options: options, tick: 0)
        let size = GlyphStudio.mapLabelSize(halved: false)
        let grounds = GlyphStudio.labelGrounds(
            boxes.map { ($0.name, $0.box) }, width: options.width * 2, height: options.height * 2, size: size)
        #expect(grounds.count == boxes.count)
        for (i, a) in grounds.enumerated() {
            #expect(a.x >= 0 && a.y >= 0 && a.maxX <= options.width * 2 && a.maxY <= options.height * 2, "\(boxes[i].name) \(a)")
            for (j, b) in grounds.enumerated() where j > i {
                let apart = a.maxX <= b.x || b.maxX <= a.x || a.maxY <= b.y || b.maxY <= a.y
                #expect(apart, "\(boxes[i].name) \(a) and \(boxes[j].name) \(b)")
            }
        }
    }

    @Test func aLayerThatDrawsNothingIsNamedNotBoxed() throws {
        // A loop that puts nothing in its first frame: on tick 0 it has no box, and the map's line says so.
        let body = """
            g.still("bed", (f) => f.put(4, 12, {mark: "dot", ink: white}));
              g.loop("blink", {seconds: 1, every: 1}, (f, k) => { if (k > 0) f.put(6, 6, {mark: "dot", ink: white}); });
            """
        let folder = try GlyphDensityBakeTests.folder(canvas: GlyphToneBakeTests.canvas, body: body)
        let out = Self.out("nothing")
        defer { try? FileManager.default.removeItem(at: out) }
        let mapped = try GlyphShot.mapped(
            theme: try GlyphBake.theme(folder: folder.url, loopTicks: 0...0), options: Self.options(), tick: 0)
        #expect(!mapped.boxes.contains { $0.name == "blink" })
        let output = try GlyphStudio.look(folder: folder.url, options: Self.options(), map: true, out: out)
        let line = try #require(output.pictures.first { $0.kind == "map" }?.line)
        #expect(line.contains("blink"), "\(line)")
    }
}
