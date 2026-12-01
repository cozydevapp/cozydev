import CoreGraphics
import CozyCore
import Foundation
import SceneEngine
import XCTest

@testable import ThemeKit

final class FigureRasterTests: XCTestCase {
    // Indices: base 1, shadow 2, hi 3, line 4, outline 5, plus 10 for a detail ramp.
    private func idx(_ r: ThemeKit.Ramp, _ s: Shade) -> UInt8 {
        let base: UInt8
        switch r {
        case .eye: base = 10
        default: base = 0
        }
        switch s {
        case .base: return base + 1
        case .shadow: return base + 2
        case .hi: return base + 3
        case .line: return base + 4
        case .outline: return base + 5
        }
    }

    private let box = CGRect(x: 0, y: 0, width: 14, height: 14)

    private func body(_ rect: CGRect = CGRect(x: 2, y: 2, width: 10, height: 10), group: String = "body") -> FigurePart {
        FigurePart(
            name: "body", group: group, ramp: .body, detail: false,
            shapes: [.roundRect(rect, radius: 0)], pivot: .zero)
    }

    private var detail: FigurePart {
        FigurePart(
            name: "eye", group: "body", ramp: .eye, detail: true,
            shapes: [.roundRect(CGRect(x: 5, y: 5, width: 4, height: 4), radius: 0)], pivot: .zero)
    }

    private func render(_ parts: [FigurePart], box: CGRect? = nil, pose: FigurePose = FigurePose()) -> IndexedSprite {
        try! FigureRaster.render(parts, pose: pose, box: box ?? self.box, indices: idx)
    }

    private func px(_ s: IndexedSprite, _ x: Int, _ y: Int) -> UInt8 { s.pixels[y * s.width + x] }

    func testOwnerNeedsHalfCover() {
        // Body ends at x = 6.4 pt: the pixel at column 6 is 40 % covered.
        let s = render([body(CGRect(x: 2, y: 2, width: 4.4, height: 6))])
        XCTAssertEqual(px(s, 5, 4), 1)
        XCTAssertEqual(px(s, 6, 4), 5, "40 % covered is outline, not body")
        // And 60 % covered is the body's.
        let t = render([body(CGRect(x: 2, y: 2, width: 4.6, height: 6))])
        XCTAssertNotEqual(px(t, 6, 4), 5)
        XCTAssertNotEqual(px(t, 6, 4), 0)
    }

    func testOutlineIsFourNeighbour() {
        let s = render([body()])
        // Body occupies pixels 2..<12.
        XCTAssertEqual(px(s, 1, 6), 5)
        XCTAssertEqual(px(s, 12, 6), 5)
        XCTAssertEqual(px(s, 6, 1), 5)
        XCTAssertEqual(px(s, 6, 12), 5)
        XCTAssertEqual(px(s, 1, 1), 0, "diagonal-only is not outline")
        XCTAssertEqual(px(s, 12, 12), 0)
        XCTAssertEqual(px(s, 0, 6), 0)
        for y in 0..<s.height {
            for x in 0..<s.width where px(s, x, y) == 0 {
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, ny >= 0, nx < s.width, ny < s.height else { continue }
                    XCTAssertEqual(px(s, nx, ny) == 0 || px(s, nx, ny) == 5, true, "transparent next to figure at \(x),\(y)")
                }
            }
        }
    }

    func testInnerLineAgainstFrontGroup() {
        let back = body()
        let front = FigurePart(
            name: "arm", group: "arm", ramp: .face, detail: false,
            shapes: [.roundRect(CGRect(x: 8, y: 2, width: 4, height: 10), radius: 0)], pivot: .zero)
        let s = render([back, front])
        // The body column just left of the arm (x = 7) is a line; further left is not.
        XCTAssertEqual(px(s, 7, 6), 4)
        XCTAssertNotEqual(px(s, 5, 6), 4)
        // A detail in front of the body never makes a line.
        let t = render([body(), detail])
        for p in t.pixels { XCTAssertNotEqual(p, 4) }
        XCTAssertEqual(px(t, 6, 6), 11)
    }

    func testShading() {
        let s = render([body()])
        XCTAssertEqual(px(s, 6, 11), 2, "bottom row is shadow")
        XCTAssertEqual(px(s, 6, 2), 3, "top row is hi")
        XCTAssertEqual(px(s, 6, 10), 1, "only the bottom row is shadow")
        XCTAssertEqual(px(s, 6, 6), 1)
        // Never hi on the face, never shadow on the legs.
        let face = FigurePart(name: "f", group: "face", ramp: .face, detail: false, shapes: [.roundRect(CGRect(x: 2, y: 2, width: 10, height: 10), radius: 0)], pivot: .zero)
        let leg = FigurePart(name: "l", group: "leg", ramp: .body, detail: false, shapes: [.roundRect(CGRect(x: 2, y: 2, width: 10, height: 10), radius: 0)], pivot: .zero)
        XCTAssertEqual(px(render([face]), 6, 2), 1)
        XCTAssertEqual(px(render([leg]), 6, 11), 1)
    }

    func testPathParses() throws {
        let cap = "M0.3 5.7 C0.3 2.1 4.9 0.15 10 0.15 C15.1 0.15 19.7 2.1 19.7 5.7 Q10 7.1 0.3 5.7 Z"
        // The box of all points including the curves' control points, which is how the appendix measures it.
        var xs: [Double] = [], ys: [Double] = []
        try FigurePath.parse(cap).applyWithBlock { e in
            let n: Int
            switch e.pointee.type {
            case .moveToPoint, .addLineToPoint: n = 1
            case .addQuadCurveToPoint: n = 2
            case .addCurveToPoint: n = 3
            default: n = 0
            }
            for i in 0..<n {
                xs.append(e.pointee.points[i].x)
                ys.append(e.pointee.points[i].y)
            }
        }
        let b = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        XCTAssertEqual(b.minX, 0.3, accuracy: 1e-6)
        XCTAssertEqual(b.maxX, 19.7, accuracy: 1e-6)
        XCTAssertEqual(b.minY, 0.15, accuracy: 1e-6)
        XCTAssertEqual(b.maxY, 7.1, accuracy: 1e-6)
        XCTAssertThrowsError(try FigurePath.parse("M0 0 A1 1 0 0 0 2 2"))
    }

    func testSmallDetailKeepsAPixel() {
        // An eye a third of a pixel wide covers no pixel by half, but a detail never vanishes: it keeps the pixel it
        // covers most, on the figure.
        let eye = FigurePart(
            name: "eye", group: "body", ramp: .eye, detail: true,
            shapes: [.roundRect(CGRect(x: 6.6, y: 6.2, width: 0.35, height: 0.7), radius: 0)], pivot: .zero)
        let s = render([body(), eye])
        XCTAssertEqual(s.pixels.filter { $0 == 11 }.count, 1)
        XCTAssertEqual(px(s, 6, 6), 11)
        // Off the figure it is not drawn at all.
        let off = FigurePart(
            name: "eye", group: "body", ramp: .eye, detail: true,
            shapes: [.roundRect(CGRect(x: 0.2, y: 0.2, width: 0.3, height: 0.3), radius: 0)], pivot: .zero)
        XCTAssertFalse(render([body(), off]).pixels.contains(11))
    }

    func testDeterministic() {
        let parts = [body(), detail]
        let pose = FigurePose(parts: ["eye": PartMove(dx: 0.3, rotation: 0.2)])
        XCTAssertEqual(render(parts, pose: pose), render(parts, pose: pose))
    }

    // MARK: A carried thing's plate

    /// A thing he carries is drawn in his overlay from its plate turned into pixels on the CPU (`CarriedSprites`), so
    /// that in his arms it is the same thing the theme's layers would draw: Sea Railway's carried things, the crate among
    /// them, and every stack of the goods, and a plate of every kind of shape off the pixel grid (none screened: the raster leaves screens out), each laid out against Plate.metal's own pixels.
    /// Where the shader covers a pixel wholly in one ink the raster has that ink, and where it covers nothing the
    /// raster is transparent; an antialiased edge, partly covered, is the raster's own call.
    func testARasterizedPlateMatchesThePlateShader() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: repo.appendingPathComponent("Themes/sea-railway/sea-railway.scene.json"))
        let seaRailway = try SceneDocReader.read(data).get()
        var plates = seaRailway.plates.filter { $0.key.hasPrefix("goods") || seaRailway.carried[$0.key] != nil }
        XCTAssertNotNil(plates["carryCrate"], "Sea Railway carries no crate")
        plates["shapes"] = Plate(
            palette: "p", width: 16, height: 14,
            shapes: [
                Shape(geometry: .ellipse(cx: 6.3, cy: 5.7, rx: 4.6, ry: 3.2), ink: 1),
                Shape(geometry: .box(x: 8.4, y: 1.3, w: 5.5, h: 6.2), ink: 2),
                Shape(geometry: .taper(cx: 9.5, top: 6.6, bottom: 13.2, topWidth: 3.3, bottomWidth: 9.1), ink: 3),
                Shape(geometry: .poly(points: [[1.2, 8.1], [6.7, 7.4], [5.1, 13.6], [3.3, 9.9]]), ink: 4),
                Shape(geometry: .line(x0: 1.3, y0: 1.4, x1: 14.6, y1: 12.2, width: 1.7), ink: 5),
            ])
        let renderer = try SceneRenderer.make()
        for (name, plate) in plates.sorted(by: { $0.key < $1.key }) {
            try compare(plate, named: name, renderer: renderer)
        }
    }

    /// Each ink a colour no blend of two others lands on.
    private static let distinct = (1...31).map { i in String(format: "#%02x%02x%02x", i * 8, (i * 37 + 11) % 256, 255 - i * 5) }

    private func compare(_ given: Plate, named name: String, renderer: SceneRenderer) throws {
        var plate = given
        plate.palette = "p"
        let width = 960, height = 600, anchor = Anchor(x: 100, y: 300)
        let doc = SceneDoc(
            name: "raster", title: "Raster", author: "cozydev", version: "1", license: "MIT", horizon: 0.3,
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 15, alpha: 0.9)],
            palettes: ["p": Palette(stops: [PaletteStop(elevation: 0, colors: Self.distinct)])], plates: [name: plate],
            places: ["home": Anchor(x: 20, y: 0)], alarm: AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(name: "plates", kind: .plates, cadence: 0, items: [LayerItem(id: name, plate: name, anchor: anchor)]),
                LayerDoc(name: "man", kind: .man, cadence: 1),
                LayerDoc(name: "beam", kind: .beam, cadence: 1),
            ])
        let read = try SceneDocReader.read(try JSONEncoder().encode(doc)).get()
        let date = Date(timeIntervalSince1970: 1_792_400_000)
        let scene = DocScene(doc: read, world: { WorldInputs() }, pinnedDate: { date })
        try scene.prepare(renderer)
        let image = OffscreenRender.render(
            scene, renderer: renderer, width: width, height: height,
            frame: { _ in SceneFrame(width: width, height: height, time: 1, date: date, still: false, light: false, view: 1) },
            layers: [0])
        let origin = DocScene.spot(anchor, width: width, horizonRow: height - Int((0.3 * Double(height)).rounded()))
        let inks = Self.distinct.map { hex -> [UInt8] in
            let v = UInt32(hex.dropFirst(), radix: 16)!
            return [UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)]
        }
        let raster = CarriedSprites.raster(plate)
        XCTAssertEqual(raster.width, plate.width, name)
        XCTAssertEqual(raster.height, plate.height, name)
        var whole = 0
        // A pixel round the plate too, where the shader's edge may reach and the raster has nothing.
        for y in -1...plate.height {
            for x in -1...plate.width {
                let i = ((origin.y + y) * width + origin.x + x) * 4
                let rgba = Array(image.pixels[i..<i + 4])
                let inside = x >= 0 && y >= 0 && x < plate.width && y < plate.height
                let mine = inside ? raster.pixels[y * plate.width + x] : 0
                if rgba[3] == 0 {
                    XCTAssertEqual(mine, 0, "\(name) (\(x), \(y)): the shader covers nothing and the raster has ink \(mine)")
                } else if rgba[3] == 255, let ink = inks.firstIndex(of: Array(rgba[0..<3])) {
                    whole += 1
                    XCTAssertEqual(Int(mine), ink + 1, "\(name) (\(x), \(y)): the shader covers it in ink \(ink + 1)")
                }
            }
        }
        XCTAssertGreaterThan(whole, 0, "\(name): no pixel wholly covered to judge")
    }
}
