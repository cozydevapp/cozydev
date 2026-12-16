import CozyCore
import CryptoKit
import Foundation
import ImageIO
import SceneEngine
import Testing
@testable import ThemeKit

@Suite struct PageTests {
    let tiny: BakedTiny
    init() throws { tiny = try BakedTiny.shared.get() }

    @Test func theLabelsCountColumnsByLetterAndRowsByNumber() {
        #expect(Page.label(column: 0, row: 0) == "A1" && Page.label(column: 1, row: 2) == "B3" && Page.label(column: 3, row: 15) == "D16")
    }

    @Test func textIsEscaped() {
        #expect(PageHTML.escape(#"<b>"a" & 'b'</b>"#) == "&lt;b&gt;&quot;a&quot; &amp; &#39;b&#39;&lt;/b&gt;")
    }

    /// Three columns, so that one run shows both kinds of difference cell: B is A again, C has tiny's rocks moved.
    @Test func aPageOfThreeColumnsAndTwoRows() throws {
        let base = try themed(#"{"moments": [{"name": "asks", "about": "He is asked", "at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "signal asking"}], "watch": {"from": 0, "to": 2, "regions": ["man"]}, "reads": ["the lantern is <lit>"]}, {"name": "noon", "at": "2026-10-26T13:00", "watch": {"from": 0, "to": 1, "regions": ["man"]}}]}"#)
        let moved = try variant(of: try Shot.sceneFile(base)) { doc in
            var places = doc["places"] as! [String: Any]
            var rocks = places["rocks"] as! [String: Any]
            rocks["x"] = 105                                            // 100 in tiny, as in SceneDiffTests
            places["rocks"] = rocks
            doc["places"] = places
        }
        let spec = PageSpec(
            title: "Tiny & <b>bold</b>", intro: ["Two of the same."],
            columns: [.init(title: "As it is", scene: ".", tag: nil, facts: nil, text: nil),
                      .init(title: "Again", scene: ".", tag: "min rekommendation", facts: [["check", "0 FAIL"]], text: nil),
                      .init(title: "C · Moved", scene: moved.lastPathComponent, tag: nil, facts: nil, text: nil)],
            rows: [.init(moment: "noon", label: "Mitt på dagen", note: nil, night: "asks", clip: nil),
                   .init(moment: "asks", label: nil, note: "Frågan", night: nil, clip: true)],
            closing: ["Inget särskilt."], size: "480x300")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        let result = try Page.make(spec, base: base, out: out, cost: false, open: false)
        #expect(result.labels == ["A1", "A2", "B1", "B2", "C1", "C2"])
        let html = try String(contentsOfFile: result.index, encoding: .utf8)
        for part in [">A1<", ">B2<", "Tiny &amp; &lt;b&gt;bold&lt;/b&gt;", "Läs som", "the lantern is &lt;lit&gt;", "Tvingat", "signal asking",
                     "Grindarna", "Vad jag såg och vad jag är osäker på", ">Dag<", ">Natt<", "min rekommendation"] {
            #expect(html.contains(part), "\(part)")
        }
        #expect(!html.contains("<b>bold</b>"))

        // The difference row comes before the whole frames and the moment rows.
        let row = try #require(html.range(of: "<h3>Skillnad mot A</h3>"))
        let wholeHeading = try #require(html.range(of: "<h3>Hela bilden</h3>"))
        let firstCell = try #require(html.range(of: ">A1<"))
        #expect(row.lowerBound < wholeHeading.lowerBound && row.lowerBound < firstCell.lowerBound)
        let a = try #require(html.range(of: #"id="skillnad-A""#))
        let b = try #require(html.range(of: #"id="skillnad-B""#))
        let c = try #require(html.range(of: #"id="skillnad-C""#))
        let cellA = html[a.upperBound..<b.lowerBound], cellB = html[b.upperBound..<c.lowerBound]
        let cellC = html[c.upperBound..<wholeHeading.lowerBound]
        #expect(cellA.contains("jämförs med") && !cellA.contains("<img"))
        #expect(cellB.contains("ingen synlig skillnad") && !cellB.contains("<img"))
        #expect(cellC.components(separatedBy: "<img").count - 1 == 2)
        #expect(cellC.contains(" px; störst vid x ") && cellC.contains("skiljer"))
        // The captions print the column's title as the column headers do, never the letter before it again.
        #expect(cellA.contains("<figcaption>As it is</figcaption>") && cellC.contains("<figcaption>C · Moved</figcaption>"))
        #expect(!html.contains("C · C · Moved"))
        let diffs = result.pictures.filter { $0.path.contains("/C-skillnad/") }
        #expect(diffs.map(\.kind) == ["outline", "pair"])
        #expect(!result.pictures.contains { $0.path.contains("/B-skillnad/") })
        for picture in result.pictures where picture.kind != "clip" {
            let raster = try Raster.load(URL(fileURLWithPath: picture.path))
            #expect(max(raster.width, raster.height) <= Pictures.longestSide)
        }
        let standalone = try String(contentsOfFile: result.standalone, encoding: .utf8)
        #expect(!standalone.contains(#"src="pictures/"#) && standalone.contains("data:image/png;base64,"))
    }

    @Test func aFolderThatHoldsSomethingElseIsRefusedAndKept() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: out.appendingPathComponent("pictures"), withIntermediateDirectories: true)
        let kept = out.appendingPathComponent("pictures/mine.txt")
        try Data("mine".utf8).write(to: kept)
        let spec = PageSpec(
            title: "x", intro: nil, columns: [.init(title: "x", scene: ".", tag: nil, facts: nil, text: nil)],
            rows: [.init(moment: "01-day-20", label: nil, note: nil, night: nil, clip: nil)], closing: nil)
        #expect(throws: (any Error).self) { try Page.make(spec, base: tiny.folder, out: out, cost: false, open: false) }
        #expect(FileManager.default.fileExists(atPath: kept.path))
    }

    /// A column whose folder is a glyph theme (Fixtures/glyphs/tiny) is refused by name, before anything is baked or
    /// written, with or without values; the scene column's own page is not touched.
    @Test func aPageWithAGlyphColumnIsRefusedNamingIt() throws {
        let glyph = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/glyphs/tiny")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        for values in [nil, ["question": .text("x")]] as [[String: ThemeValue]?] {
            let spec = PageSpec(
                title: "T", intro: nil,
                columns: [.init(title: "tiny", scene: ".", tag: nil, facts: nil, text: nil),
                          .init(title: "crystal", scene: glyph.path, tag: nil, facts: nil, text: nil, values: values)],
                rows: [.init(moment: "noon", label: nil, note: nil, night: nil, clip: nil)], closing: nil)
            do {
                _ = try Page.make(spec, base: tiny.folder, out: out, cost: false, open: false)
                Issue.record("a glyph column was not refused")
            } catch let error as StudioError {
                #expect("\(error)".contains("the column \"crystal\" is a glyph theme") && "\(error)".contains("jobs takes a glyph theme's pictures"), Comment(rawValue: "\(error)"))
            }
        }
        #expect(!FileManager.default.fileExists(atPath: out.path))
    }

    /// An unknown field in one of a page spec's own moments leads the refusal, as it does for a moments file.
    @Test func aPageSpecsMomentWithAnUnknownFieldIsRefusedNamingIt() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let spec = dir.appendingPathComponent("spec.json")
        try Data(#"{"title": "T", "columns": [{"title": "A", "scene": "."}], "rows": [{"moment": "own"}], "moments": [{"name": "own", "wacth": {"from": 0, "to": 1}}]}"#.utf8).write(to: spec)
        do {
            _ = try Studio.page(spec: spec, out: dir.appendingPathComponent("out"), cost: false, open: false)
            Issue.record("an unknown field was not refused")
        } catch let error as StudioError {
            let text = "\(error)"
            #expect(text.contains("the moment own has no field \"wacth\"") && !text.contains("is not a page's spec"), Comment(rawValue: text))
        }
    }

    /// A folder that holds an index.html of its own, a web site's, is not the page's: refused, and its pictures kept.
    /// Only the marker the page writes first makes a folder the page's.
    @Test func aForeignIndexIsNotThePagesMarker() throws {
        let manager = FileManager.default
        let out = manager.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        try manager.createDirectory(at: out.appendingPathComponent("pictures"), withIntermediateDirectories: true)
        try Data("<html>mine</html>".utf8).write(to: out.appendingPathComponent("index.html"))
        let kept = out.appendingPathComponent("pictures/keep.txt")
        try Data("mine".utf8).write(to: kept)
        #expect(throws: StudioError.self) { try Studio.prepare(out: out, subfolders: ["pictures"], command: "page") }
        #expect(manager.fileExists(atPath: kept.path))
        #expect(try String(contentsOf: out.appendingPathComponent("index.html"), encoding: .utf8) == "<html>mine</html>")

        // A folder the page made, even one a failed run left with only its marker, is taken as its own.
        let own = manager.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        try Studio.prepare(out: own, subfolders: ["pictures"], command: "page")
        try manager.createDirectory(at: own.appendingPathComponent("pictures"), withIntermediateDirectories: true)
        try Studio.prepare(out: own, subfolders: ["pictures"], command: "page")
        #expect(!manager.fileExists(atPath: own.appendingPathComponent("pictures").path))
        // The review's marker does not open the page's folder.
        let review = manager.temporaryDirectory.appendingPathComponent("review-\(UUID().uuidString)")
        try Studio.prepare(out: review, subfolders: ["moments"], command: "review")
        #expect(throws: StudioError.self) { try Studio.prepare(out: review, subfolders: ["pictures"], command: "page") }
    }

    @Test func aPageOfFiveColumnsIsRefused() throws {
        let column = PageSpec.Column(title: "x", scene: ".", tag: nil, facts: nil, text: nil)
        let spec = PageSpec(title: "x", intro: nil, columns: Array(repeating: column, count: 5), rows: [.init(moment: "01-day-20", label: nil, note: nil, night: nil, clip: nil)], closing: nil)
        #expect(throws: (any Error).self) { try Page.make(spec, base: tiny.folder, out: FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)"), cost: false, open: false) }
    }

    /// The difference row's markup alone: a page of one column has none.
    @Test func aPageOfOneColumnHasNoDifferenceRow() throws {
        let spec = PageSpec(
            title: "x", intro: nil, columns: [.init(title: "x", scene: ".", tag: nil, facts: nil, text: nil)],
            rows: [.init(moment: "01-day-20", label: nil, note: nil, night: nil, clip: nil)], closing: nil)
        let model = PageHTML.Model(spec: spec, wholes: [], firstMoment: "01-day-20", rows: [], gates: [], differences: [])
        let html = try PageHTML.page(model) { _ in "" }
        #expect(!html.contains("Skillnad mot"))
    }

    // MARK: Clicks and the answer

    /// The first still's things block of a page, as JSON.
    private func firstStill(_ html: String, id: String = "things-1") throws -> [String: Any] {
        let open = try #require(html.range(of: #"id="\#(id)">"#))
        let close = try #require(html.range(of: "</script>", range: open.upperBound..<html.endIndex))
        return try #require(try JSONSerialization.jsonObject(with: Data(html[open.upperBound..<close.lowerBound].utf8)) as? [String: Any])
    }

    private func hit(_ still: [String: Any], _ x: Int, _ y: Int, _ depth: Int) throws -> String? {
        try PageAnswerTests.run(["still": still, "x": x, "y": y, "depth": depth])["hit"] as? String
    }

    /// The contact fixture's `urgent` run to the tick the page's still shows, in the page's window.
    private func contactRun(_ still: [String: Any], renderer: SceneRenderer, file: URL, folder: URL) throws -> StudioRun {
        let moment = try #require(try Moments.load(theme: folder).first { $0.name == "urgent" })
        let run = try StudioRun(file: file, source: .recipe(moment), size: (480, 300), renderer: renderer)
        let tick = try #require(still["tick"] as? Int)
        while (run.ticks.last?.tick ?? -1) < tick { try run.advance() }
        return run
    }

    @Test func aClickOnTheMugNamesItAndAClickBesideItDoesNot() throws {
        let page = try SharedContactPage.shared.get()
        let html = try String(contentsOfFile: page.result.index, encoding: .utf8)
        let still = try firstStill(html)
        let tick = try #require(still["tick"] as? Int)
        let mug = try Shot.withRenderer { renderer -> PixelRect in
            let run = try contactRun(still, renderer: renderer, file: page.file, folder: page.folder)
            return try #require(Sight.things(run: run).first { $0.name == "mug" }).rect
        }
        let named = try #require(try hit(still, mug.x + 1, mug.y + 1, 0))
        #expect(named.hasPrefix("[contact ") && named.hasSuffix("item:mug t=\(tick)]"), "\(named)")
        #expect(named.contains("theme.js:"), "the mug's plate has a row: \(named)")
        #expect(try hit(still, mug.x - 1, mug.y + 1, 0)?.contains("item:mug") != true)
    }

    @Test func aSecondClickGoesToTheThingBehind() throws {
        let page = try SharedContactPage.shared.get()
        let html = try String(contentsOfFile: page.result.index, encoding: .utf8)
        let still = try firstStill(html)
        let (point, count) = try Shot.withRenderer { renderer -> ((x: Int, y: Int), Int) in
            let run = try contactRun(still, renderer: renderer, file: page.file, folder: page.folder)
            let things = Sight.things(run: run)
            let post = try Sight.mask(of: try #require(things.first { $0.name == "post" }), run: run)
            let man = try Sight.mask(of: try #require(things.first { $0.kind == "man" }), run: run)
            let rect = post.thing.rect
            var shared: (x: Int, y: Int)?
            for y in rect.y..<rect.maxY where shared == nil {
                for x in rect.x..<rect.maxX where shared == nil && post.covers(x: x, y: y) && man.covers(x: x, y: y) { shared = (x, y) }
            }
            let point = try #require(shared, "the post and his sprite share no pixel")
            let seen = try Sight.at(x: point.x, y: point.y, run: run)
            var count = 0
            for thing in seen where thing.kind != "layer" { count += 1 }
            return (point, count)
        }
        #expect(try hit(still, point.x, point.y, 0)?.contains("item:post") == true)
        #expect(try hit(still, point.x, point.y, 1)?.contains(" man pose:") == true)
        #expect(try hit(still, point.x, point.y, count) == nil)
    }

    /// An id with markup in it is a name an agent would be handed as text: the page names it by its kind and a number.
    @Test func aThingWithAnAwkwardNameIsWrittenAsItsKindAndANumber() throws {
        let contact = try Baked.fixture("contact")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("awkward-\(UUID().uuidString)")
        try Baked.copy(contact.folder, to: folder)
        let source = folder.appendingPathComponent("theme.js")
        let text = try String(contentsOf: source, encoding: .utf8)
        let awkward = text.replacingOccurrences(of: #"{id: "mug", plate: "mug""#, with: #"{id: "mug <b>", plate: "mug""#)
        #expect(awkward != text, "the fixture's mug is declared as expected")
        try awkward.write(to: source, atomically: true, encoding: .utf8)
        _ = try Bake.bake(folder: folder)
        let spec = PageSpec(
            title: "Awkward", intro: nil,
            columns: [.init(title: "Contact", scene: folder.path, tag: nil, facts: nil, text: nil)],
            rows: [.init(moment: "urgent", label: nil, note: nil, night: nil, clip: nil)], closing: nil, size: "480x300")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        let result = try Page.make(spec, base: folder, out: out, cost: false, open: false)
        let html = try String(contentsOfFile: result.index, encoding: .utf8)
        #expect(!html.contains("mug <b>") && !html.contains("mug \\u003cb>"))
        let things = try #require(try firstStill(html)["things"] as? [[String: Any]])
        let refs = things.compactMap { $0["ref"] as? String }
        #expect(refs.contains { $0.range(of: "item [0-9]+$", options: .regularExpression) != nil }, "\(refs)")
        #expect(!refs.contains { $0.contains("mug") || $0.contains("<") })
    }

    /// A row that shows its region as a zoom takes clicks too: the zoom says where its region begins, its scale and its
    /// ruler's band, and names the frame's things block.
    @Test func aZoomCarriesWhatAClickNeedsToFindItsFrameAndItsPixel() throws {
        let page = try SharedValuedPage.shared.get()
        let html = try String(contentsOfFile: page.result.index, encoding: .utf8)
        let zoom = try #require(page.result.pictures.first { $0.moment == "page-close" && $0.kind == "zoom" })
        let rect = try #require(zoom.rect)
        let wanted = #"data-zoom="\#(rect.x),\#(rect.y),\#(zoom.scale),\#(Pictures.rulerBand)""#
        let attributes = try #require(html.range(of: wanted))
        let start = try #require(html[..<attributes.lowerBound].range(of: "<img", options: .backwards))
        let tag = String(html[start.lowerBound..<attributes.upperBound])
        let marker = try #require(tag.range(of: #"data-things=""#))
        let id = String(tag[marker.upperBound...].prefix { $0 != "\"" })
        let still = try firstStill(html, id: id)
        let things = try #require(still["things"] as? [Any])
        #expect(still["tick"] as? Int == zoom.ticks.last && !things.isEmpty)
    }

    // MARK: Flipping in place

    /// A picture's pixels as RGBA, alpha not premultiplied (white or nothing in a mask).
    private func rgba(_ path: String) throws -> (width: Int, height: Int, alpha: [UInt8]) {
        let source = try #require(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(
            data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return (image.width, image.height, stride(from: 3, to: bytes.count, by: 4).map { bytes[$0] })
    }

    /// The mug's box in the contact fixture's `urgent` at a tick, run on one scene file.
    private func mugBox(file: URL, folder: URL, tick: Int) throws -> PixelRect {
        try Shot.withRenderer { renderer in
            let moment = try #require(try Moments.load(theme: folder).first { $0.name == "urgent" })
            let run = try StudioRun(file: file, source: .recipe(moment), size: (480, 300), renderer: renderer)
            while (run.ticks.last?.tick ?? -1) < tick { try run.advance() }
            return try #require(Sight.things(run: run).first { $0.name == "mug" }).rect
        }
    }

    @Test func theSecondColumnsMaskMarksOnlyWhatDiffers() throws {
        let page = try SharedContactPage.shared.get()
        let masks = page.result.pictures.filter { $0.kind == "mask" }
        #expect(masks.count == 1 && masks[0].path.contains("/B1/"), "only the second column has one: \(masks.map(\.path))")
        let mask = try #require(masks.first)
        #expect(!page.result.pictures.contains { $0.path.contains("/A1/") && $0.kind == "mask" }, "the baseline has none")
        // The still the mask belongs to is a whole frame here, a pixel a scene pixel.
        let shown = try #require(page.result.pictures.first { $0.path.contains("/B1/") && $0.kind == "whole" })
        let tick = try #require(shown.ticks.last)
        let lifted = try Studio.theme(page.folder, values: ["mug.lift": "6"])
        let was = try mugBox(file: page.file, folder: page.folder, tick: tick)
        let now = try mugBox(file: lifted.file, folder: page.folder, tick: tick)
        #expect(was != now, "the lift moved the mug")
        let drawn = try rgba(mask.path)
        var inside = 0
        for y in 0..<drawn.height {
            for x in 0..<drawn.width where drawn.alpha[y * drawn.width + x] != 0 {
                let at = { (r: PixelRect) in x >= r.x && x < r.maxX && y >= r.y && y < r.maxY }
                #expect(at(was) || at(now), "a pixel outside both boxes of the mug is marked: \(x),\(y)")
                inside += 1
            }
        }
        #expect(inside > 0, "the mug's move marks pixels")
    }

    @Test func theStillsOfARowAreStackedForTheFlip() throws {
        let page = try SharedContactPage.shared.get()
        let html = try String(contentsOfFile: page.result.index, encoding: .utf8)
        let open = try #require(html.range(of: #"<div class="stack" data-stack="1" hidden>"#))
        let close = try #require(html.range(of: "</div>", range: open.upperBound..<html.endIndex))
        let stack = String(html[open.upperBound..<close.lowerBound])
        let labels = stack.components(separatedBy: "<img ").dropFirst().compactMap { piece -> String? in
            guard let start = piece.range(of: #"alt=""#) else { return nil }
            return String(piece[start.upperBound...].prefix { $0 != "\"" })
        }
        #expect(labels == ["A1", "B1"], "a picture a column, in the columns' order: \(labels)")
        #expect(!stack.contains(" src="), "the stack borrows its pictures' sources from the grid")
        #expect(stack.components(separatedBy: "data-mask=").count == 2 && stack.contains("B1/mask.png"), "the second still brings its mask")
        // The flip is a pure step: the next column, and the first after the last.
        func flip(_ columns: Int, _ shown: Int) throws -> Int? { try PageAnswerTests.run(["columns": columns, "shown": shown])["flip"] as? Int }
        #expect(try flip(3, 2) == 0)
        #expect(try flip(3, 0) == 1)
    }

    /// The standalone page carries a picture once for each place the page shows it: the stack of a flip borrows its
    /// pictures from the grid instead of carrying a second copy.
    @Test func theStandalonePageHoldsEachPictureOnceForEachPlaceItIsShown() throws {
        let page = try SharedContactPage.shared.get()
        var beside = try String(contentsOfFile: page.result.index, encoding: .utf8)
        let inside = try String(contentsOfFile: page.result.standalone, encoding: .utf8)
        print("standalone bytes:", inside.utf8.count)
        // The stacks are hidden pictures, not places the page shows.
        while let open = beside.range(of: #"<div class="stack""#), let close = beside.range(of: "</div>", range: open.upperBound..<beside.endIndex) {
            beside.removeSubrange(open.lowerBound..<close.upperBound)
        }
        let folder = URL(fileURLWithPath: page.result.index).deletingLastPathComponent().path + "/"
        for picture in page.result.pictures where picture.kind == "whole" {
            let relative = String(picture.path.dropFirst(folder.count))
            let data = try Data(contentsOf: URL(fileURLWithPath: picture.path)).base64EncodedString()
            let placed = beside.components(separatedBy: #"src="\#(relative)""#).count - 1
            let held = inside.components(separatedBy: data).count - 1
            #expect(placed > 0 && held == placed, "\(relative): \(held) copies in \(placed) places")
        }
    }

    /// A whole frame says where he is, in its pixels, so the page can ring him; a frame where he is out of sight says
    /// nothing.
    @Test func aWholeFrameCarriesHisBoxForTheRing() throws {
        let page = try SharedContactPage.shared.get()
        let html = try String(contentsOfFile: page.result.index, encoding: .utf8)
        let still = try firstStill(html)
        let box = try Shot.withRenderer { renderer -> PixelRect in
            let run = try contactRun(still, renderer: renderer, file: page.file, folder: page.folder)
            return try #require(run.manBox()).clipped(run.width, run.height)
        }
        #expect(html.contains(#"data-man="\#(box.x),\#(box.y),\#(box.w),\#(box.h)""#), "his box \(box)")
    }

    // MARK: Values, options, views and the page's own moments

    private func valuedPage(
        columns: [PageSpec.Column], rows: [PageSpec.Row], moments: [Moment]? = nil, size: String? = "480x300"
    ) throws -> (spec: PageSpec, out: URL, folder: URL) {
        let valued = try Baked.fixture("valued")
        let columns = columns.map { column -> PageSpec.Column in
            var column = column
            column.scene = valued.folder.path
            return column
        }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        return (PageSpec(title: "Values", intro: nil, columns: columns, rows: rows, closing: nil, moments: moments, size: size), out, valued.folder)
    }

    private func column(_ title: String, _ values: [String: ThemeValue]? = nil) -> PageSpec.Column {
        .init(title: title, scene: "", tag: nil, facts: nil, text: nil, values: values)
    }

    private func row(_ moment: String = "noon", _ change: (inout PageSpec.Row) -> Void = { _ in }) -> PageSpec.Row {
        var row = PageSpec.Row(moment: moment, label: nil, note: nil, night: nil, clip: nil)
        change(&row)
        return row
    }

    private func pictures(in out: URL) -> [String] {
        let walker = FileManager.default.enumerator(atPath: out.path)
        return (walker?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".png") }
    }

    /// The page's own pictures of one cell, by its label.
    private func cell(_ result: PageResult, _ label: String) -> [Picture] {
        result.pictures.filter { $0.path.contains("/\(label)/") && $0.kind != "mask" }
    }

    private func whole(_ result: PageResult, _ label: String) throws -> Raster {
        let picture = try #require(cell(result, label).first { $0.kind == "whole" })
        return try Raster.load(URL(fileURLWithPath: picture.path))
    }

    @Test func aColumnOfValuesIsShownBesideTheBaseline() throws {
        let page = try SharedValuedPage.shared.get()
        #expect(page.result.labels == ["A1", "A2", "A3", "A4", "B1", "B2", "B3", "B4"])
        let regions = SceneDiff.regions(try whole(page.result, "A1"), try whole(page.result, "B1"))
        // The rock is 12 wide at x 120 and 20 wide in the variant: nothing else moved.
        #expect(!regions.isEmpty && regions.allSatisfy { $0.rect.x >= 120 && $0.rect.maxX <= 140 })
        #expect(try whole(page.result, "A1").width == 480)
        let html = try String(contentsOfFile: page.result.index, encoding: .utf8)
        #expect(html.contains(">Baseline<") && html.contains("rock.w") && html.contains("på variantens scenfil"))
    }

    /// The author wrote "A" for their first column; a baseline put first made "A" the baseline.
    @Test func aProposalByLetterMovesWithTheColumnsWhenABaselineIsPutFirst() throws {
        let rows = [row { $0.proposal = "A" }, row { $0.proposal = "B" }, row { $0.options = [.init(id: "A", text: "a")]; $0.proposal = "A" }]
        let moved = Page.moved(rows, written: 2, shown: 3)
        #expect(moved.map(\.proposal) == ["B", "C", "A"], "a row's own option ids are not letters of columns")
        #expect(Page.moved(rows, written: 2, shown: 2).map(\.proposal) == ["A", "B", "A"])
    }

    @Test func fourVariantsFitBesideTheBaselineAndAFifthDoesNot() throws {
        let valued = try Baked.fixture("valued")
        let four = (1...4).map { n -> PageSpec.Column in
            var column = column("V\(n)", ["rock.w": .number(Double(10 + n))])
            column.scene = valued.folder.path
            return column
        }
        func spec(_ columns: [PageSpec.Column]) -> PageSpec {
            PageSpec(title: "x", intro: nil, columns: columns, rows: [row()], closing: nil)
        }
        let shown = try Page.columns(of: spec(four), base: valued.folder)
        #expect(shown.map(\.title) == ["Baseline", "V1", "V2", "V3", "V4"])
        #expect(throws: StudioError.self) { try Page.columns(of: spec(four + [four[0]]), base: valued.folder) }
    }

    @Test func aRowsOptionsDefaultToTheColumnsAndAProposalIsKept() throws {
        let page = try SharedValuedPage.shared.get()
        let key = page.result.key
        #expect(key.rows[0].options.map(\.id) == ["A", "B"])
        #expect(key.rows[1].options.map(\.text) == ["var 9:e", "står kvar"] && key.rows[1].proposal == "keep")
        #expect(key.rows.map(\.row) == [1, 2, 3, 4] && key.rows[1].question == "Which rock?")
        #expect(key.page == SHA256.hash(data: page.bytes).map { String(format: "%02x", $0) }.joined())
        let html = try String(contentsOfFile: page.result.index, encoding: .utf8)
        #expect(html.contains(#"id="answer-key""#) && html.contains("Förslag") && html.contains("Which rock?"))
    }

    /// Each case is refused for its own reason: the error's type and a piece of its words say which.
    @Test func aPageThatCannotBeMadeIsRefusedBeforeAPictureIsWritten() throws {
        let two = [column("Wide", ["rock.w": .number(20)])]
        let attempts: [(String, [PageSpec.Column], PageSpec.Row, [Moment]?, String)] = [
            ("an option id twice", two, row { $0.options = [.init(id: "nine", text: "a"), .init(id: "nine", text: "b")] }, nil, "twice"),
            ("a proposal that names no option", two, row { $0.proposal = "C" }, nil, "names none of its options"),
            ("a value the theme does not declare", [column("Wide", ["rock.width": .number(20)])], row(), nil, "no cozy.value call reads"),
            ("a page's own moment named as the theme's", two, row(), [Moment(name: "noon")], "also one of the theme's own"),
            ("four close views", two, row { $0.views = Array(repeating: .man, count: 4) }, nil, "close views"),
        ]
        for (what, columns, row, moments, fragment) in attempts {
            let made = try valuedPage(columns: columns, rows: [row], moments: moments)
            do {
                _ = try Page.make(made.spec, base: made.folder, out: made.out, cost: false, open: false)
                Issue.record("\(what) was not refused")
            } catch let error as StudioError {
                #expect(what != "a value the theme does not declare", "\(what): a StudioError")
                #expect(error.message.contains(fragment), "\(what): \(error.message)")
            } catch let error as BakeError {
                #expect(what == "a value the theme does not declare", "\(what): \(error)")
                #expect("\(error)".contains(fragment), "\(what): \(error)")
            }
            #expect(pictures(in: made.out).isEmpty, "\(what)")
        }
    }

    @Test func aPageCarriesItsOwnMomentsWithoutACopyOfTheTheme() throws {
        let page = try SharedValuedPage.shared.get()
        #expect(page.result.pictures.contains { $0.moment == "page-close" && $0.kind == "zoom" })
        let bundled = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/valued/\(Moments.fileName)")
        #expect(try Data(contentsOf: page.folder.appendingPathComponent(Moments.fileName)) == Data(contentsOf: bundled))
        #expect(!FileManager.default.fileExists(atPath: URL(fileURLWithPath: page.result.index).deletingLastPathComponent().appendingPathComponent("moments.json").path))
    }

    /// At stop 1 of pass 1 the difference row compared one tick, and a variant that only moves differently stood as
    /// equal: the drifter is back where it began when the watch ends. It flies 200 above the horizon, which a window
    /// 540 tall holds and one 300 tall does not.
    @Test func aVariantThatOnlyMovesDifferentlyIsSeenInTheDifferenceRow() throws {
        let watch = Moment(name: "drifting", at: "2026-10-26T13:00", watch: .init(from: 0, to: 20, regions: [.man]))
        let made = try valuedPage(columns: [column("Short", ["drift.farX": .number(320)])], rows: [row("drifting")], moments: [watch], size: "480x540")
        let result = try Page.make(made.spec, base: made.folder, out: made.out, cost: false, open: false)
        #expect(SceneDiff.regions(try whole(result, "A1"), try whole(result, "B1")).isEmpty, "the whole frames, at the watch's end, are the same")
        #expect(result.pictures.contains { $0.path.contains("/B-skillnad/") && $0.kind == "pair" })
        let html = try String(contentsOfFile: result.index, encoding: .utf8)
        #expect(!html.contains("ingen synlig skillnad") && html.contains("Störst skillnad vid tick"))
    }

    @Test func aRowShowsItsCloseViewBesideTheWholeAndThePageTakesItsSpecsSize() throws {
        let page = try SharedValuedPage.shared.get()
        #expect(cell(page.result, "B4").map(\.kind) == ["whole", "zoom"])
        #expect(try whole(page.result, "B4").width == 480)
        let html = try String(contentsOfFile: page.result.index, encoding: .utf8)
        #expect(html.contains("närbild 1"))
    }

    // MARK: Clips, movies and variants as equals

    /// The markup of one cell of the grid, from its caption to the end of its figure.
    private func cellMarkup(_ html: String, _ label: String) throws -> String {
        let open = try #require(html.range(of: "<figcaption>\(label)</figcaption>"))
        let close = try #require(html.range(of: "</figure>", range: open.upperBound..<html.endIndex))
        return String(html[open.upperBound..<close.lowerBound])
    }

    /// Lagoon's design session: a page's clip past its length came as a sheet, and only the sheet's tooltip said why.
    @Test func aRowWhoseClipCannotBeMadeSaysSoOnThePage() throws {
        let made = try valuedPage(columns: [column("Plain")], rows: [row { $0.clip = true }])
        var limits = Page.clipLimits
        limits.mostBytes = 1
        let result = try Page.make(made.spec, base: made.folder, out: made.out, cost: false, open: false, clipLimits: limits)
        #expect(!cell(result, "A1").contains { $0.kind == "clip" })
        let note = try #require(cell(result, "A1").first { $0.kind == "sheet" }?.note)
        let html = try String(contentsOfFile: result.index, encoding: .utf8)
        #expect(try cellMarkup(html, "A1").contains(PageHTML.escape(note) + "</p>"), "the note stands in the cell, not only in its title")
        let lines = Studio.pageLines(result, timings: PageTimings(), cost: false)
        #expect(lines.contains { $0.hasPrefix("A1") && $0.contains(note) }, "\(lines)")
    }

    @Test func aMovieIsPlayedByThePageAndNamedInTheCopy() throws {
        let made = try valuedPage(columns: [column("Plain")], rows: [row { $0.clip = true }])
        var limits = Page.clipLimits
        limits.movingPNGUpTo = 0.5                                  // noon's watch is 2 s
        let result = try Page.make(made.spec, base: made.folder, out: made.out, cost: false, open: false, clipLimits: limits)
        let movie = try #require(cell(result, "A1").first { $0.kind == "clip" })
        #expect(movie.path.hasSuffix("/A1/clip.mp4"))
        let html = try String(contentsOfFile: result.index, encoding: .utf8)
        let shown = try cellMarkup(html, "A1")
        #expect(shown.contains("<video") && shown.contains("autoplay loop muted playsinline"), "\(shown)")
        #expect(shown.contains(#"src="pictures/A1/clip.mp4""#), "the movie is named beside the page: \(shown)")
        let standalone = try String(contentsOfFile: result.standalone, encoding: .utf8)
        let copy = try cellMarkup(standalone, "A1")
        #expect(!standalone.contains("data:video") && !copy.contains("<video"))
        let sheet = try #require(cell(result, "A1").first { $0.kind == "sheet" })
        #expect(copy.contains(try Data(contentsOf: URL(fileURLWithPath: sheet.path)).base64EncodedString()), "the copy shows the row's sheet")
        #expect(copy.contains("pictures/A1/clip.mp4"), "the copy names the movie's file: \(copy.prefix(400))")
    }

    @Test func variantsStandAsEqualsWithoutABaseline() throws {
        var made = try valuedPage(
            columns: [column("Wide", ["rock.w": .number(20)]), column("Narrow", ["rock.w": .number(6)])], rows: [row()])
        made.spec.baseline = false
        let result = try Page.make(made.spec, base: made.folder, out: made.out, cost: false, open: false)
        #expect(result.labels == ["A1", "B1"])
        let html = try String(contentsOfFile: result.index, encoding: .utf8)
        #expect(!html.contains("Baseline"))
        let gates = String(html[try #require(html.range(of: "<h3>Grindarna</h3>")).upperBound...])
        for title in ["Wide", "Narrow"] {
            let head = try #require(gates.range(of: "<h2>\(title)</h2><dl><dt>check</dt><dd>"), "\(title) has its gates")
            let check = gates[head.upperBound...].prefix { $0 != "<" }
            #expect(check.hasSuffix("på variantens scenfil, utan temats ögonblick"), "\(title): \(check)")
        }
        // Each column is its own variant: the rocks differ between A and B.
        #expect(!SceneDiff.regions(try whole(result, "A1"), try whole(result, "B1")).isEmpty)
    }

    @Test func aProposalCanNameTheBaseline() throws {
        let made = try valuedPage(columns: [column("Wide", ["rock.w": .number(20)])], rows: [row { $0.proposal = "baseline" }])
        let result = try Page.make(made.spec, base: made.folder, out: made.out, cost: false, open: false)
        #expect(result.key.rows[0].proposal == "A")
        let html = try String(contentsOfFile: result.index, encoding: .utf8)
        #expect(html.contains(#"<b>A</b> Baseline <span class="tag">Förslag</span>"#))
        // A page without a baseline has none to propose.
        var none = try valuedPage(columns: [column("Wide", ["rock.w": .number(20)])], rows: [row { $0.proposal = "baseline" }])
        none.spec.baseline = false
        #expect(throws: StudioError.self) { try Page.make(none.spec, base: none.folder, out: none.out, cost: false, open: false) }
        #expect(pictures(in: none.out).isEmpty)
    }
}

/// The valued theme's page made once a run, as `BakedFixture` bakes a fixture: Baseline beside Wide, four rows (the
/// plain one, one with a question, its own options and a proposal, one of the page's own moments, one with a close
/// view), at 480 × 300.
final class SharedValuedPage {
    static let shared = Result { try SharedValuedPage() }

    let result: PageResult
    let bytes = Data("the spec as written".utf8)
    let folder: URL

    init() throws {
        let valued = try Baked.fixture("valued")
        folder = valued.folder
        func row(_ moment: String, _ change: (inout PageSpec.Row) -> Void = { _ in }) -> PageSpec.Row {
            var row = PageSpec.Row(moment: moment, label: nil, note: nil, night: nil, clip: nil)
            change(&row)
            return row
        }
        let close = Moment(name: "page-close", at: "2026-10-26T13:00", watch: .init(from: 0, to: 1, regions: [.item("rock")]))
        let spec = PageSpec(
            title: "Values", intro: nil,
            columns: [.init(title: "Wide", scene: valued.folder.path, tag: nil, facts: nil, text: nil, values: ["rock.w": .number(20)])],
            rows: [
                row("noon"),
                row("noon") {
                    $0.question = "Which rock?"
                    $0.options = [.init(id: "nine", text: "var 9:e"), .init(id: "keep", text: "står kvar")]
                    $0.proposal = "keep"
                },
                row("page-close"),
                row("noon") { $0.views = [.item("rock")] },
            ],
            closing: nil, moments: [close], size: "480x300")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        result = try Page.make(spec, base: valued.folder, out: out, cost: false, open: false, specBytes: bytes)
    }
}

/// The contact fixture's page made once a run: its baseline beside a column with `mug.lift=6`, one row (`urgent`, where the post covers him), at 480 × 300.
final class SharedContactPage {
    static let shared = Result { try SharedContactPage() }

    let result: PageResult
    let folder: URL, file: URL

    init() throws {
        let contact = try Baked.fixture("contact")
        folder = contact.folder
        file = contact.file
        let spec = PageSpec(
            title: "Contact", intro: nil,
            columns: [.init(
                title: "Lifted", scene: contact.folder.path, tag: nil, facts: nil, text: nil, values: ["mug.lift": .number(6)])],
            rows: [.init(moment: "urgent", label: nil, note: nil, night: nil, clip: nil)], closing: nil, size: "480x300")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString)")
        result = try Page.make(spec, base: contact.folder, out: out, cost: false, open: false)
    }
}
