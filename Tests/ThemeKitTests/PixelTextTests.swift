import CoreGraphics
import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// `pixels`: a picture read as text.
@Suite struct PixelTextTests {
    /// The planted fixture with a moments file, copied so that the shared bake is left as it is.
    static func plantedFolder() throws -> URL {
        let planted = try BakedPlanted.shared.get()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pixels-\(UUID().uuidString)")
        try Baked.copy(planted.folder, to: folder)
        try Data(#"{"moments": [{"name": "noon", "at": "2026-10-26T13:00", "watch": {"from": 0, "to": 2}}]}"#.utf8)
            .write(to: folder.appendingPathComponent(Moments.fileName))
        return folder
    }

    @Test func aPictureIsReadAsText() throws {
        let folder = try Self.plantedFolder()
        let out = folder.appendingPathComponent("look")
        _ = try Studio.look(scene: folder, moment: "noon", size: nil, time: nil, zoom: nil, map: false, out: out)
        let whole = out.appendingPathComponent("whole.png")
        let frame = try Raster.load(whole)
        // The rock stands where the run puts it: its box, found in a run of the same moment.
        let rock = try Shot.withRenderer { renderer -> PixelRect in
            let moment = try PlantedTests.noon().moment
            let run = try StudioRun(file: try Baked.fixture("planted").file, source: .recipe(moment), renderer: renderer)
            try run.advance(to: 1)
            return try Pictures.rect(of: .item("rock"), run: run, last: nil).grown(-Pictures.itemMargin)
        }
        let (x, y) = (rock.x + rock.w / 2, rock.y + rock.h / 2)
        let held = frame[x, y]
        let word = String(format: "%02x%02x%02x", Int(held.x), Int(held.y), Int(held.z))
        let at = try Studio.pixels(png: whole, at: [(x, y)], box: nil, count: nil)
        #expect(at.text == "#\(word) alpha 255")
        let count = try Studio.pixels(png: whole, at: [], box: nil, count: "#\(word)")
        let found = try #require(Int(count.text.split(separator: " ").first ?? ""))
        #expect(found >= rock.w * rock.h && rock.w * rock.h == 96)
        let box = try Studio.pixels(png: whole, at: [], box: PixelRect(x: x, y: y, w: 2, h: 2), count: nil)
        let rows = box.text.split(separator: "\n").map { $0.split(separator: " ") }
        #expect(rows.count == 2 && rows.allSatisfy { $0.count == 2 })
        #expect(rows[0][0] == word)
    }

    @Test func aBoxLargerThanTheReaderTakesIsRefused() throws {
        let folder = try Self.plantedFolder()
        let out = folder.appendingPathComponent("look")
        _ = try Studio.look(scene: folder, moment: "noon", size: nil, time: nil, zoom: nil, map: false, out: out)
        let error = #expect(throws: StudioError.self) {
            try Studio.pixels(
                png: out.appendingPathComponent("whole.png"), at: [],
                box: PixelRect(x: 0, y: 0, w: PixelText.largestBox + 1, h: 1), count: nil)
        }
        #expect(error?.message.contains("\(PixelText.largestBox)") == true)
    }

    /// A transparent pixel reads as black; it was counted as one, so a white-on-transparent mask was mostly "black".
    @Test func aTransparentPixelIsNotCountedAsBlack() throws {
        // Two pixels: one transparent, one opaque black.
        let bytes: [UInt8] = [0, 0, 0, 0, 0, 0, 0, 255]
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        let image = try #require(CGImage(
            width: 2, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pixels-\(UUID().uuidString).png")
        try Shot.encode(image).write(to: url)
        let count = try Studio.pixels(png: url, at: [], box: nil, count: "#000000")
        #expect(count.text.hasPrefix("1 "))
    }

    /// A box whose side is near Int's end trapped on overflow instead of being refused.
    @Test func aBoxAtTheEndOfTheNumbersIsRefused() throws {
        let folder = try Self.plantedFolder()
        let out = folder.appendingPathComponent("look")
        _ = try Studio.look(scene: folder, moment: "noon", size: nil, time: nil, zoom: nil, map: false, out: out)
        #expect(throws: StudioError.self) {
            try Studio.pixels(
                png: out.appendingPathComponent("whole.png"), at: [], box: PixelRect(x: Int.max, y: 0, w: 1, h: 1),
                count: nil)
        }
    }

    /// A raster of `width` × `height` whose pixel at (x, y) is (x, y, 7), written as a PNG.
    static func written(_ width: Int, _ height: Int, change: (inout Raster) -> Void = { _ in }) throws -> URL {
        var raster = Raster(width: width, height: height)
        for y in 0..<height { for x in 0..<width { raster[x, y] = SIMD3(Double(x), Double(y), 7) } }
        change(&raster)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pixels-\(UUID().uuidString).png")
        try raster.write(url)
        return url
    }

    /// Comparing two PNGs took a script of one's own.
    @Test func twoPicturesAreComparedPixelByPixel() throws {
        let a = try Self.written(40, 30)
        let b = try Self.written(40, 30) { raster in
            for y in 5..<7 { for x in 10..<13 { raster[x, y] = SIMD3(255, 0, 0) } }
        }
        struct Answer: Decodable { var count: Int, box: PixelRect? }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("pixels-\(UUID().uuidString)-diff.png")
        let differ = try Studio.pixelsDiff(a: a, b: b, box: nil, out: out)
        let answer = try JSONDecoder().decode(Answer.self, from: Data(differ.json.utf8))
        #expect(answer.count == 6 && answer.box == PixelRect(x: 10, y: 5, w: 3, h: 2))
        #expect(differ.exit == 1)
        // The picture lays a first, then b.
        let laid = try Raster.load(out)
        #expect(laid.cropped(PixelRect(x: 0, y: 0, w: 40, h: 30)) == (try Raster.load(a)))
        #expect(max(laid.width, laid.height) <= Pictures.longestSide)

        let elsewhere = try Studio.pixelsDiff(a: a, b: b, box: PixelRect(x: 20, y: 10, w: 10, h: 10), out: nil)
        #expect(try JSONDecoder().decode(Answer.self, from: Data(elsewhere.json.utf8)).count == 0)
        #expect(elsewhere.exit == 0)
    }

    @Test func picturesOfTwoSizesAreRefused() throws {
        let error = #expect(throws: StudioError.self) {
            try Studio.pixelsDiff(a: try Self.written(40, 30), b: try Self.written(40, 31), box: nil, out: nil)
        }
        #expect(error?.message.contains("40 × 30") == true && error?.message.contains("40 × 31") == true)
    }

    @Test func severalPointsAreReadInOneCall() throws {
        let png = try Self.written(40, 30)
        let read = try Studio.pixels(png: png, at: [(x: 1, y: 2), (x: 30, y: 20)], box: nil, count: nil)
        #expect(read.text == "1,2 #010207 alpha 255\n30,20 #1e1407 alpha 255")
    }

    /// A picture of straight pixels, a row of (r, g, b, a) after another.
    static func image(_ rows: [[(UInt8, UInt8, UInt8, UInt8)]]) -> RGBAImage {
        RGBAImage(
            width: rows[0].count, height: rows.count, pixels: rows.flatMap { $0.flatMap { [$0.0, $0.1, $0.2, $0.3] } })
    }
    static let red: (UInt8, UInt8, UInt8, UInt8) = (255, 0, 0, 255), blue: (UInt8, UInt8, UInt8, UInt8) = (0, 0, 255, 255)
    static let clear: (UInt8, UInt8, UInt8, UInt8) = (0, 0, 0, 0)

    /// Lagoon's list: a thing's pixels as rrggbb words could not be read, so every builder wrote a PNG reader.
    @Test func aSmallPictureIsReadSignBySign() throws {
        let image = Self.image([[Self.red, Self.red, Self.clear], [Self.blue, Self.red, Self.clear]])
        let (rows, legend) = try PixelText.grid(image, box: PixelRect(x: 0, y: 0, w: 3, h: 2))
        #expect(rows == ["##.", "+#."])
        #expect(legend.map(\.count) == [3, 1] && legend[0].colour == "#ff0000" && legend[1].colour == "#0000ff")
    }

    @Test func aBoxOfTooManyColoursIsRefusedWithTheirCount() throws {
        // 9 × 8 pixels, each its own colour: 72, more than the grid has signs.
        let image = RGBAImage(
            width: 9, height: 8,
            pixels: (0..<72).flatMap { [UInt8($0), UInt8(255 - $0), 7, 255] })
        let error = #expect(throws: StudioError.self) {
            try PixelText.grid(image, box: PixelRect(x: 0, y: 0, w: 9, h: 8))
        }
        #expect(error?.message.contains("72 colours") == true, "\(String(describing: error))")
        #expect(error?.message.contains("a smaller box, or --stats") == true)
    }

    /// Lagoon's Task 15: a thing's lightest pixel took 468 calls of one point each.
    @Test func theLightestPixelIsFoundWithItsPlace() throws {
        let white: (UInt8, UInt8, UInt8, UInt8) = (255, 255, 255, 255)
        let image = Self.image([[Self.red, Self.red, Self.clear], [Self.blue, Self.red, white]])
        let stats = PixelText.stats(image, box: PixelRect(x: 0, y: 0, w: 3, h: 2))
        #expect(stats.lightest.map { [$0.x, $0.y] } == [2, 1] && stats.lightest?.colour == "#ffffff")
        #expect(stats.darkest.map { [$0.x, $0.y] } == [0, 1] && stats.darkest?.colour == "#0000ff")
        #expect(stats.colours == 3 && stats.visible == 5)
        let mean = try #require(stats.meanLuma)
        #expect(abs(mean - (3 * 0.2126 + 0.0722 + 1) / 5) < 0.001)
        // A box of part of it reads only that part.
        #expect(PixelText.stats(image, box: PixelRect(x: 0, y: 0, w: 2, h: 1)).lightest?.colour == "#ff0000")
    }

    /// --grid reads a box and --stats a box or the whole picture, and neither goes with --at or --count.
    @Test func aGridIsOfABoxAndStatsAreOfABoxOrTheWholePicture() throws {
        let png = try Self.written(40, 30)
        let grid = try Studio.pixels(png: png, at: [], box: PixelRect(x: 0, y: 0, w: 2, h: 1), count: nil, grid: true)
        #expect(grid.text.contains("#+") && grid.text.contains("# #000007 1"), "\(grid.text)")
        let whole = try Studio.pixels(png: png, at: [], box: nil, count: nil, stats: true)
        #expect(whole.text.contains("lightest #271d07 at 39,29"), "\(whole.text)")
        for (at, box, count, grid, stats) in [
            ([], nil, nil, true, false), ([(x: 1, y: 1)], nil, nil, false, true), ([], nil, "#000007", false, true),
            ([], PixelRect(x: 0, y: 0, w: 2, h: 2), nil, true, true),
        ] as [([(x: Int, y: Int)], PixelRect?, String?, Bool, Bool)] {
            let error = #expect(throws: StudioError.self) {
                try Studio.pixels(png: png, at: at, box: box, count: count, grid: grid, stats: stats)
            }
            #expect(error?.message.contains(grid ? "--grid" : "--stats") == true, "\(String(describing: error))")
        }
    }

    /// A picture of `width` × `height` straight pixels, (x, y, 7) each, so that every pixel's place can be read back.
    static func placed(_ width: Int, _ height: Int) -> RGBAImage {
        RGBAImage(
            width: width, height: height,
            pixels: (0..<(width * height)).flatMap { [UInt8($0 % width % 256), UInt8($0 / width % 256), 7, 255] })
    }

    /// The pond's lotus is wider than a grid's 64: `what --pixels` gave its stats and "no grid", and its pixels could
    /// not be seen at all.
    @Test func aLayerTooLargeForAGridIsDrawnAsAPicture() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("pixels-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        // The largest whole magnification that keeps the 100 px side within a picture's longest.
        let scale = Pictures.longestSide / 100
        let shown = try PixelText.layer(Self.placed(100, 20), out: out)
        guard case .picture(let path, let line, let magnified) = shown else {
            Issue.record("a 100 × 20 layer was shown as \(shown)")
            return
        }
        #expect(magnified == scale)
        #expect(path == out.appendingPathComponent("pixels.png"))
        #expect(line.contains("magnified \(scale)×"), "\(line)")
        let drawn = try Raster.load(path)
        #expect(drawn.width == 100 * scale && drawn.height == 20 * scale)
        // Each pixel a block of scale × scale: the block at (37, 11) holds the layer's pixel there.
        #expect(drawn[37 * scale + scale - 1, 11 * scale] == SIMD3(37, 11, 7))
        // A box small enough for a grid but of more colours than it has signs is drawn too.
        let many = try PixelText.layer(Self.placed(9, 8), out: out)
        guard case .picture(_, let manyLine, _) = many else {
            Issue.record("a 9 × 8 layer of 72 colours was shown as \(many)")
            return
        }
        #expect(manyLine.contains("72 colours"), "\(manyLine)")
    }

    @Test func aPictureOverTheLimitIsMadeSmaller() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("pixels-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        // Half as wide again as a picture may be: one pixel of every two brings it within.
        let width = Pictures.longestSide + Pictures.longestSide / 2
        let shown = try PixelText.layer(Self.placed(width, 10), out: out)
        guard case .picture(let path, let line, let magnified) = shown else {
            Issue.record("a \(width) × 10 layer was shown as \(shown)")
            return
        }
        #expect(magnified == 1)
        #expect(line.contains("reduced 2×"), "\(line)")
        let drawn = try Raster.load(path)
        #expect(drawn.width <= Pictures.longestSide && drawn.width == (width + 1) / 2 && drawn.height == 5)
    }

    @Test func aSmallLayerStillGetsItsGrid() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("pixels-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let image = Self.image(Array(repeating: Array(repeating: Self.red, count: 10), count: 10))
        let shown = try PixelText.layer(image, out: out)
        guard case .grid(let rows, let legend) = shown else {
            Issue.record("a 10 × 10 layer was shown as \(shown)")
            return
        }
        #expect(rows == Array(repeating: String(repeating: "#", count: 10), count: 10))
        #expect(legend.map(\.colour) == ["#ff0000"])
        #expect(!FileManager.default.fileExists(atPath: out.path))
    }
}
