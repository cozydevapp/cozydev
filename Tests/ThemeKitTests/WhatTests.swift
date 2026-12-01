import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// `what`: which thing lies at a point, with the source rows that made it, and what a source row draws.
@Suite struct WhatTests {
    let contact: (folder: URL, file: URL)
    init() throws { contact = try Baked.fixture("contact") }

    /// The first line of theme.js (counted from 1) that holds `text`.
    func line(of text: String, in folder: URL? = nil) throws -> Int {
        let source = try String(contentsOf: (folder ?? contact.folder).appendingPathComponent("theme.js"), encoding: .utf8)
        let index = try #require(source.components(separatedBy: "\n").firstIndex { $0.contains(text) })
        return index + 1
    }

    /// A point on the mug at noon, and the one beside it on the table, found from a run's own item states.
    func mugPoint(values: [String: String] = [:]) throws -> (x: Int, y: Int) {
        let (folder, file, _) = try Studio.theme(contact.folder, values: values)
        let moment = try #require(try Moments.load(theme: folder).first { $0.name == "noon" })
        return try Shot.withRenderer { renderer in
            let run = try StudioRun(file: file, source: .recipe(moment), renderer: renderer)
            try run.advance(to: try #require(moment.watch?.to))
            let layer = try #require(run.layerNames.firstIndex(of: "land"))
            let mug = try #require(try run.drawnItems(layer: layer).first { $0.item == "mug" })
            return (mug.x + 1, mug.y + 2)
        }
    }

    func what(
        _ scene: URL? = nil, at: (x: Int, y: Int)? = nil, row: (file: String, line: Int)? = nil,
        values: [String: String] = [:], out: URL? = nil
    ) throws -> StudioOutput {
        try Studio.what(
            scene: scene ?? contact.folder, moment: "noon", size: nil, time: nil, at: at, row: row, values: values, out: out)
    }

    /// The friction that happened: `what` took no moments file as `diff` does, so a moment kept apart from the theme
    /// (the one a probe was made for) could not be asked about. A moments file names one the theme lacks.
    @Test func whatReadsItsMomentFromAnotherFile() throws {
        let point = try mugPoint()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("what-moments-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("elsewhere.json")
        try Data(#"{"moments": [{"name": "elsewhere", "at": "2026-10-26T13:00", "watch": {"from": 0, "to": 2}}]}"#.utf8)
            .write(to: file)
        func ask(_ moments: URL?) throws -> StudioOutput {
            try Studio.what(
                scene: contact.folder, moment: "elsewhere", size: nil, time: nil, at: point, row: nil, values: [:], out: nil,
                moments: moments)
        }
        #expect(throws: StudioError.self) { try ask(nil) }
        let output = try ask(file)
        #expect(output.text.contains("item mug"), "\(output.text)")
        #expect(throws: StudioError.self) { try ask(folder.appendingPathComponent("missing.json")) }
    }

    @Test func whatNamesTheThingItsPlatesRowAndItsLayersRow() throws {
        let point = try mugPoint()
        let output = try what(at: point)
        let first = try #require(output.text.split(separator: "\n").first { $0.hasPrefix("item mug") })
        #expect(first.contains("plate mug theme.js:\(try line(of: #"t.plate("mug""#))"))
        #expect(first.contains("layer land theme.js:\(try line(of: #"t.layer({name: "land""#))"))
        #expect(output.text.hasSuffix("a row is where the thing was made: look at or above it"))
        #expect(output.exit == 0)
    }

    /// An agent edits a source and asks before baking again: the answer must not point at the old rows as true.
    @Test func whatSaysWhenASourceChangedSinceTheBake() throws {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("what-\(UUID().uuidString)")
        try Baked.copy(contact.folder, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let scene = copy.appendingPathComponent(contact.file.lastPathComponent)
        let point = try mugPoint()
        #expect(!(try what(scene, at: point)).text.contains("changed since the bake"))
        let theme = copy.appendingPathComponent("theme.js")
        try (try String(contentsOf: theme, encoding: .utf8) + "// edited\n").write(to: theme, atomically: true, encoding: .utf8)
        let first = try #require(try what(scene, at: point).text.split(separator: "\n").first)
        #expect(first.hasPrefix("theme.js changed since the bake") && first.contains("moved"))
    }

    /// Sea Railway's list: what lay under a thing took one `--at` a column. With the wall up behind the table, every
    /// column under the mug has the table in front and the wall behind it; a thing not drawn is exit 1.
    @Test func whatRestsNamesWhatLiesUnderEachColumn() throws {
        struct Hit: Decodable { var kind: String, name: String }
        struct Column: Decodable { var x: Int, things: [Hit] }
        struct Answer: Decodable { var under: Int?, columns: [Column] }
        func rests(_ subject: String, _ values: [String: String]) throws -> (StudioOutput, Answer) {
            let output = try Studio.what(
                scene: contact.folder, moment: "noon", size: nil, time: nil, at: nil, row: nil, rests: subject,
                values: values, out: nil)
            return (output, try JSONDecoder().decode(Answer.self, from: Data(output.json.utf8)))
        }
        let (output, mug) = try rests("item:mug", ["wall.on": "true"])
        let point = try mugPoint()
        #expect(!mug.columns.isEmpty && mug.columns.allSatisfy { $0.x >= point.x - 1 && $0.x < point.x + 3 })
        for column in mug.columns {
            #expect(column.things.prefix(2).map(\.name) == ["table", "wall"], "column \(column.x)")
            #expect(output.text.contains("  \(column.x)  item table in land, item wall in land"))
        }
        // The answer agrees with --at at a column's point under the mug.
        let column = try #require(mug.columns.first)
        let at = try what(at: (column.x, try #require(mug.under)), values: ["wall.on": "true"])
        #expect(at.text.split(separator: "\n").first { $0.hasPrefix("item ") }?.hasPrefix("item table") == true)
        #expect(try rests("man", [:]).1.columns.allSatisfy { $0.things.first?.name == "floor" })
        let (hidden, _) = try rests("item:flag", [:])
        #expect(hidden.exit == 1 && hidden.text.contains("not drawn"))
        #expect(throws: StudioError.self) { try rests("flag", [:]) }
    }

    @Test func aRowIsAnsweredWithWhatItDraws() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("what-row-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let row = try line(of: #"t.plate("mug""#)
        let output = try what(row: ("theme.js", row), out: out)
        #expect(output.text.contains("plate:mug"))
        #expect(output.text.contains("item mug"))
        #expect(FileManager.default.fileExists(atPath: out.appendingPathComponent("row.png").path))
        #expect(output.pictures.map(\.path) == [out.appendingPathComponent("row.png").path])
    }

    @Test func aRowThatMakesNothingIsAnsweredWithTheNearestThatDo() throws {
        // The comment above `const drop`'s block: the line of the plate "floor" is below it, the palette above.
        let blank = try line(of: "const flagHidden")
        let output = try what(row: ("theme.js", blank))
        #expect(output.exit == 1)
        #expect(output.text.contains("no thing passes through theme.js:\(blank)"))
        #expect(output.text.contains("above") && output.text.contains("below"))
    }

    @Test func whatTakesAVariantsValues() throws {
        let point = try mugPoint()
        #expect(try what(at: point).text.contains("item mug"))
        let lifted = try what(at: point, values: ["mug.lift": "6"])
        #expect(!lifted.text.contains("item mug"))
        #expect(try what(at: (point.x, point.y - 6), values: ["mug.lift": "6"]).text.contains("item mug"))
    }

    @Test func aRowOfNoSourceOrBeyondItsEndIsRefused() throws {
        #expect(throws: StudioError.self) { try what(row: ("nothere.js", 1)) }
        #expect(throws: StudioError.self) { try what(row: ("theme.js", 100_000)) }
        #expect(throws: StudioError.self) { try what() }
    }

    /// The picture is in the JSON as `pictures`, as look, clip and diff give it, since the MCP face reads it from there.
    @Test func aRowsPictureIsInTheJsonsPictures() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("what-json-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let output = try what(row: ("theme.js", try line(of: #"t.plate("mug""#)), out: out)
        let object = try #require(JSONSerialization.jsonObject(with: Data(output.json.utf8)) as? [String: Any])
        let pictures = try #require(object["pictures"] as? [[String: Any]])
        #expect(pictures.first?["kind"] as? String == "outline")
    }

    /// A source whose name is not plain is a number in what the tool says, never its own text.
    @Test func aSourceWithAnAwkwardNameIsANumberInEveryAnswer() throws {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("what-awkward-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: copy) }
        try Baked.copy(contact.folder, to: copy)
        for name in try FileManager.default.contentsOfDirectory(atPath: copy.path)
        where name.hasSuffix(".scene.json") || name.hasSuffix(".scene.map.json") {
            try FileManager.default.removeItem(at: copy.appendingPathComponent(name))
        }
        try FileManager.default.moveItem(
            at: copy.appendingPathComponent("theme.js"), to: copy.appendingPathComponent("the theme.js"))
        let manifest = copy.appendingPathComponent("manifest.json")
        try (try String(contentsOf: manifest, encoding: .utf8)).replacingOccurrences(of: "theme.js", with: "the theme.js")
            .write(to: manifest, atomically: true, encoding: .utf8)
        let sceneFile = URL(fileURLWithPath: try Bake.bake(folder: copy).outputPath)
        let source = try String(contentsOf: copy.appendingPathComponent("the theme.js"), encoding: .utf8)
        let quiet = try #require(source.components(separatedBy: "\n").firstIndex { $0.contains("const flagHidden") }) + 1
        let nothing = try what(sceneFile, row: ("the theme.js", quiet))
        #expect(nothing.text.contains("source 1:\(quiet)"))
        #expect(!nothing.text.contains("the theme"))
        let error = #expect(throws: StudioError.self) { try what(sceneFile, row: ("the theme.js", 100_000)) }
        #expect(error?.description.hasPrefix("source 1 has") == true)
        try (source + "// edited\n").write(to: copy.appendingPathComponent("the theme.js"), atomically: true, encoding: .utf8)
        let changed = try what(sceneFile, row: ("the theme.js", quiet))
        #expect(changed.text.hasPrefix("source 1 changed since the bake"))
    }

    /// Lagoon's Task 12: `itemPixels` wanted the item's index among `drawnItems`, so reading a plate alone took a
    /// lookup by id at every call.
    @Test func anItemsOwnPixelsAreReadByItsId() throws {
        let moment = try #require(try Moments.load(theme: contact.folder).first { $0.name == "noon" })
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: contact.file, source: .recipe(moment), renderer: renderer)
            try run.advance(to: try #require(moment.watch?.to))
            let layer = try #require(run.layerNames.firstIndex(of: "land"))
            let index = try #require(try run.drawnItems(layer: layer).firstIndex { $0.item == "mug" })
            #expect(try run.itemPixels(id: "mug") == (try run.itemPixels(layer: layer, item: index)))
            let region = PixelRect(x: 3, y: 5, w: 40, h: 30)
            #expect(try run.itemPixels(id: "mug", region: region) == (try run.itemPixels(layer: layer, item: index, region: region)))
            let error = #expect(throws: StudioRunError.self) { try run.itemPixels(id: "nothere") }
            #expect(error?.message.contains("nothere") == true, "\(String(describing: error))")
        }
    }

    struct PixelsAnswer: Decodable {
        struct Point: Decodable { var x: Int, y: Int }
        struct Stats: Decodable { var lightest: Point? }
        var box: PixelRect?, hand: Point?, carries: String?, rows: [String]?, stats: Stats?
    }

    func pixels(_ scene: URL, _ moment: String, _ subject: String, tick: Int? = nil) throws -> (StudioOutput, PixelsAnswer) {
        let output = try Studio.what(
            scene: scene, moment: moment, size: nil, time: nil, tick: tick, at: nil, row: nil, pixels: subject, values: [:],
            out: nil)
        return (output, try JSONDecoder().decode(PixelsAnswer.self, from: Data(output.json.utf8)))
    }

    /// Lagoon's Task 6: where his painted pixels and his front hand were on a tick took a scratch test for each pose.
    /// In stock he comes out of the hut with the bundle in his arms: the thing he carries is shown alone, its grip on
    /// the hand point his own answer gives, inside his figure; at noon in the contact fixture he carries nothing.
    @Test func whatShowsWhatHeCarriesOrSaysHeCarriesNothing() throws {
        let lagoon = repo.appendingPathComponent("Themes/lagoon/lagoon.scene.json")
        let (manOutput, man) = try pixels(lagoon, "stock", "man", tick: 960)
        let (output, carried) = try pixels(lagoon, "stock", "carried", tick: 960)
        #expect(output.exit == 0 && output.text.contains("tick 960"), "\(output.text)")
        let id = try #require(carried.carries)
        #expect(output.text.contains(id) && manOutput.text.contains("carries \(id)"), "\(manOutput.text)")
        let box = try #require(carried.box), hand = try #require(man.hand), his = try #require(man.box)
        #expect(hand.x >= box.x && hand.x < box.maxX && hand.y >= box.y && hand.y < box.maxY, "hand \(hand), box \(box)")
        #expect(his.union(box) == his)
        let rows = try #require(carried.rows)
        #expect(rows.count == box.h && rows.allSatisfy { $0.count == box.w })
        let (nothing, _) = try pixels(contact.folder, "noon", "carried")
        #expect(nothing.exit == 1 && nothing.text.contains("he carries nothing on tick 48"), "\(nothing.text)")
    }

    /// An item's own pixels at noon: its box holds the point `--at` names it at, and its lightest pixel is one of
    /// its own. A subject that is none, and `--pixels` beside another question, are refused.
    @Test func whatShowsAnItemsOwnPixelsWithItsLightest() throws {
        let point = try mugPoint()
        let (_, mug) = try pixels(contact.folder, "noon", "item:mug")
        let box = try #require(mug.box), rows = try #require(mug.rows)
        #expect(point.x >= box.x && point.x < box.maxX && point.y >= box.y && point.y < box.maxY)
        func sign(_ x: Int, _ y: Int) -> Character { Array(rows[y - box.y])[x - box.x] }
        #expect(sign(point.x, point.y) != ".")
        let lightest = try #require(mug.stats?.lightest)
        #expect(sign(lightest.x, lightest.y) != ".")
        #expect(throws: StudioError.self) { try pixels(contact.folder, "noon", "mug") }
        #expect(throws: StudioError.self) {
            try Studio.what(
                scene: contact.folder, moment: "noon", size: nil, time: nil, at: point, row: nil, pixels: "man",
                values: [:], out: nil)
        }
    }
}
