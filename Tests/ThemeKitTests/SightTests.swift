import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// Which thing drew a pixel, read from what each layer last drew.
@Suite struct SightTests {
    let contact: (folder: URL, file: URL)
    init() throws { contact = try Baked.fixture("contact") }

    /// The contact fixture's moment run to its watch's end, or to `seconds`.
    func run(_ name: String, renderer: SceneRenderer, to seconds: Double? = nil) throws -> StudioRun {
        let moment = try #require(try Moments.load(theme: contact.folder).first { $0.name == name })
        let run = try StudioRun(file: contact.file, source: .recipe(moment), renderer: renderer)
        try run.advance(to: try seconds ?? #require(moment.watch?.to))
        return run
    }

    func layer(_ name: String, _ run: StudioRun) throws -> Int {
        try #require(run.layerNames.firstIndex(of: name))
    }

    /// A mug set down on a table: the point on the mug is the mug, the point a row under its foot is the table.
    @Test func thePointOnTheMugIsTheMugThenWhatLiesBehind() throws {
        try Shot.withRenderer { renderer in
            let run = try run("noon", renderer: renderer)
            let mug = try #require(try run.drawnItems(layer: layer("land", run)).first { $0.item == "mug" })
            let plate = try #require(run.doc.plates[mug.source])
            let on = try Sight.at(x: mug.x + 1, y: mug.y + 2, run: run)
            #expect(on.first?.name == "mug")
            #expect(on.last?.kind == "layer")
            let under = try Sight.at(x: mug.x + 1, y: mug.y + plate.height, run: run)
            #expect(under.first?.name == "table")
        }
    }

    /// The post stands in front of him at the alarm's place: where the two share a pixel the post comes first, then
    /// he, and the sky last, as a layer.
    @Test func thePostStandsInFrontOfHimAndTheSkyComesLast() throws {
        try Shot.withRenderer { renderer in
            let run = try run("urgent", renderer: renderer)
            let things = Sight.things(run: run)
            let post = try Sight.mask(of: try #require(things.first { $0.name == "post" }), run: run)
            let man = try Sight.mask(of: try #require(things.first { $0.kind == "man" }), run: run)
            let rect = post.thing.rect
            let shared = (rect.y..<rect.maxY).lazy.flatMap { y in (rect.x..<rect.maxX).lazy.map { (x: $0, y: y) } }
                .first { post.covers(x: $0.x, y: $0.y) && man.covers(x: $0.x, y: $0.y) }
            let point = try #require(shared, "the post and his sprite share no pixel at the end of urgent")
            let seen = try Sight.at(x: point.x, y: point.y, run: run)
            #expect(seen.prefix(2).map(\.name) == ["post", "man"])
            #expect(seen.last?.kind == "layer")
        }
    }

    /// A layer of cadence four holds its dot where it drew it: between its draws the thing is where the frame shows
    /// the dot, not where the director has it now.
    @Test func aThingInAHeldLayerIsWhereTheLayerDrewIt() throws {
        let planted = try BakedPlanted.shared.get()
        try Shot.withRenderer { renderer in
            let run = try StudioRun(
                file: planted.file, source: .recipe(try recipe(#""at": "2026-10-26T13:00""#)), renderer: renderer,
                change: plant("held-layer"))
            let held = try #require(run.layerNames.firstIndex(of: "held"))
            var wished: ItemState?
            for _ in 0..<12 {
                try run.advance()
                if run.items(layer: held).first?.x != (try run.drawnItems(layer: held).first?.x) {
                    wished = run.items(layer: held).first
                    break
                }
            }
            let now = try #require(wished, "the held layer never lagged the director")
            let thing = try #require(Sight.things(run: run).first { $0.name == "holder" })
            #expect(thing.rect.x != now.x)
            let mask = try Sight.mask(of: thing, run: run)
            let frame = try run.frame()
            let layer = try run.layerImage(held)
            var covered = 0
            for y in thing.rect.y..<thing.rect.maxY {
                for x in thing.rect.x..<thing.rect.maxX where mask.covers(x: x, y: y) {
                    covered += 1
                    let i = 3 * (y * frame.width + x)
                    #expect(Array(frame.rgb[i..<i + 3]) == Array(layer.rgb[i..<i + 3]), "(\(x), \(y))")
                }
            }
            #expect(covered == 16, "the dot is 4 × 4")
        }
    }

    /// A click outside the window is refused with the frame's size, and a crate half outside it is clipped to it.
    @Test func aPointOutsideTheFrameIsRefusedAndAHalfHiddenItemIsClipped() throws {
        try Shot.withRenderer { renderer in
            let run = try run("noon", renderer: renderer)
            #expect {
                try Sight.at(x: -1, y: 10, run: run)
            } throws: { error in
                "\(error)".contains("\(run.width) × \(run.height)")
            }
            #expect(throws: (any Error).self) { try Sight.at(x: run.width, y: 10, run: run) }
            let crate = try #require(Sight.things(run: run).first { $0.name == "crate" })
            #expect(crate.rect.x == 0 && crate.rect.w < 20)
            #expect(try Sight.mask(of: crate, run: run).alpha.count == crate.rect.w * crate.rect.h)
        }
    }

    /// The hill of the planted scene: an ellipse, a screened box over its lower part and a line along row 26. On the
    /// line the hint names the line, the last shape there; on the ellipse above the box, the ellipse.
    @Test func thePointOnTheHillsLineIsItsThirdShape() throws {
        let planted = try BakedPlanted.shared.get()
        try Shot.withRenderer { renderer in
            let run = try StudioRun(
                file: planted.file, source: .recipe(try recipe(#""at": "2026-10-26T13:00""#)), renderer: renderer)
            try run.advance()
            let hill = try #require(Sight.things(run: run).first { $0.name == "hill" })
            #expect(Sight.shape(of: hill, x: hill.box.x + 20, y: hill.box.y + 26, doc: run.doc) == 2)
            #expect(Sight.shape(of: hill, x: hill.box.x + 20, y: hill.box.y + 14, doc: run.doc) == 0)
        }
    }

    /// A mask is read back from the item's own rect, not from the frame: whatever the rect's offset, its pixels are those
    /// the whole read gives.
    @Test func aRegionReadOfAnItemIsTheSameAsTheWholeReadCropped() throws {
        let lighthouse = repo.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: lighthouse, source: .shot(ShotOptions()), renderer: renderer)
            try run.advance(to: 0.5)
            var checked = 0
            for layer in run.doc.layers.indices where run.lastDraw(layer: layer) != nil {
                let drawn = try #require(run.lastDraw(layer: layer))
                for index in drawn.items.indices.prefix(3) {
                    let whole = try run.itemPixels(layer: layer, item: index)
                    for region in [PixelRect(x: 101, y: 203, w: 37, h: 21), PixelRect(x: 0, y: 0, w: 5, h: 5),
                        PixelRect(x: whole.width - 3, y: whole.height - 3, w: 3, h: 3)] {
                        let part = try run.itemPixels(layer: layer, item: index, region: region)
                        var same = part.width == region.w && part.height == region.h
                        for y in 0..<region.h where same {
                            for x in 0..<region.w where same {
                                for c in 0..<4 {
                                    same = same && part.pixels[4 * (y * region.w + x) + c]
                                        == whole.pixels[4 * ((region.y + y) * whole.width + region.x + x) + c]
                                }
                            }
                        }
                        #expect(same, "layer \(layer) item \(index) region \(region)")
                        checked += 1
                    }
                }
            }
            #expect(checked > 0)
        }
    }
}
