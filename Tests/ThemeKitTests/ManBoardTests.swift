import CoreGraphics
import CozyCore
import Foundation
import Testing

@testable import ThemeKit

@Suite struct ManBoardTests {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    /// The JSON the page embeds.
    static func embedded(_ html: String) throws -> [String: Any] {
        let open = try #require(html.range(of: "<script type=\"application/json\" id=\"board\">"))
        let close = try #require(html.range(of: "</script>", range: open.upperBound..<html.endIndex))
        let json = String(html[open.upperBound..<close.lowerBound])
        return try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    @Test func writesEveryPoseAndDraft() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("man-board-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let raised = FigurePose(parts: ["armL": PartMove(dx: -3, dy: -16)])
        let a = FigurePose(), b = raised
        try ManBoard.write(
            to: out, theme: Self.repo.appendingPathComponent("Themes/lighthouse"),
            drafts: ["wave": ["a": [a, b], "b": [b]]], klumpDrafts: ["watch": ["a": [FigurePose()]]])
        let files = try FileManager.default.contentsOfDirectory(atPath: out.path)
        #expect(files == ["index.html"])
        let html = try String(contentsOf: out.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(!html.contains("http://") && !html.contains("https://") && !html.contains("src=\""))
        let board = try Self.embedded(html)
        let entries = try #require(board["entries"] as? [[String: Any]])
        let names = entries.map { $0["name"] as? String }
        for name in ["stand", "wave/a", "wave/b", "klump/watch/a"] { #expect(names.contains(name), "\(name)") }
        let wave = try #require(entries.first { $0["name"] as? String == "wave/a" })
        let frames = try #require(wave["frames"] as? [[String: Any]])
        #expect(frames.count == 2)
        let rows = try #require(frames[1]["rows"] as? [String])
        let at = try #require(frames[1]["at"] as? [Int])
        #expect(rows.count > 22 && rows.allSatisfy { $0.count == rows[0].count && $0.allSatisfy(\.isHexDigit) })
        #expect(at.count == 2 && at[1] < 0, "a raised arm reaches above his box: \(at)")
        let times = try #require(board["times"] as? [String: [String: Any]])
        #expect(Set(times.keys) == ["dawn", "day", "dusk", "night"])
        #expect(html.contains("#ffe866"))
        #expect(Set((board["faces"] as? [String: Any])?.keys.map { $0 } ?? []) == ["rest", "asking", "done", "sleep"])
    }

    @Test func standIsTheSheetsStand() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("man-board-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        try ManBoard.write(to: out, theme: Self.repo.appendingPathComponent("Themes/lighthouse"))
        let board = try Self.embedded(String(contentsOf: out.appendingPathComponent("index.html"), encoding: .utf8))
        let entries = try #require(board["entries"] as? [[String: Any]])
        let stand = try #require(entries.first { $0["name"] as? String == "stand" })
        let frame = try #require((stand["frames"] as? [[String: Any]])?.first)
        let sheet = ManSprites.frames(.stand)[0].sprite
        let rows = try #require(frame["rows"] as? [String])
        let expected = (0..<sheet.height).map { y in
            String((0..<sheet.width).map { x in
                String(sheet.pixels[y * sheet.width + x], radix: 16).first!
            })
        }
        #expect(rows == expected)
    }

    /// The board written with these drafts, as the JSON it embeds.
    static func board(
        thingDrafts: [String: [String: ThingFigure.Drawing]] = [:],
        faceDrafts: [String: [String: ManFigure.FaceDrawing]] = [:]
    ) throws -> [String: Any] {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("man-board-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        try ManBoard.write(
            to: out, theme: repo.appendingPathComponent("Themes/lighthouse"), drafts: [:], klumpDrafts: [:],
            thingDrafts: thingDrafts, faceDrafts: faceDrafts)
        return try embedded(String(contentsOf: out.appendingPathComponent("index.html"), encoding: .utf8))
    }

    @Test func faceDraftsAreLeftOutOfTheBakeAndShownOnTheBoard() throws {
        // A face whose `ManFace` case does not exist yet is drafted by name. It stops the bake, and the board shows
        // it on a standing man, a frame of his for each of the face's.
        #expect(ManFigure.faceDrafts.isEmpty)
        let dot = FigureShape.roundRect(CGRect(x: 0, y: 0, width: 1, height: 1), radius: 0)
        let wide = FigureShape.roundRect(CGRect(x: 4, y: 1, width: 2, height: 1), radius: 0)
        let zz = ManFigure.FaceDrawing(size: CGSize(width: 6, height: 4), frames: [[dot], [dot, wide]])
        #expect(throws: ManBake.Failure.draftsLeft(["face/zz/a"])) {
            try ManBake.sheets(drafts: [:], klumpDrafts: [:], thingDrafts: [:], faceDrafts: ["zz": ["a": zz]])
        }
        let board = try Self.board(faceDrafts: ["zz": ["a": zz]])
        let entries = try #require(board["entries"] as? [[String: Any]])
        let entry = try #require(entries.first { $0["name"] as? String == "face/zz/a" })
        #expect(entry["kind"] as? String == "man" && entry["variant"] as? String == "a")
        let frames = try #require(entry["frames"] as? [[String: Any]])
        let stand = try #require(entries.first { $0["name"] as? String == "stand" }?["frames"] as? [[String: Any]])
        #expect(frames.count == 2)
        for frame in frames { #expect(frame["rows"] as? [String] == stand[0]["rows"] as? [String]) }
        // Its own frames are drawn over him, not the picker's face.
        let faces = try #require(entry["faces"] as? [[String: Any]])
        #expect(faces.count == 2)
        let eye = String(ManSprites.Index.eye, radix: 16)
        let lit = faces.map { ($0["rows"] as? [String] ?? []).joined().filter { String($0) == eye }.count }
        #expect(lit == [1, 3], "\(lit)")
        #expect((entry["holds"] as? [Double])?.count == 2)
    }

    @Test func theBoardShowsThingsAndTheirDrafts() throws {
        let small = try #require(ThingFigure.things["small"])
        let board = try Self.board(thingDrafts: ["small": ["a": small]])
        let entries = try #require(board["entries"] as? [[String: Any]])
        let names = entries.compactMap { $0["name"] as? String }
        // Every thing, then the draft, all after the klump's entries.
        let things = names.filter { $0.hasPrefix("thing/") }
        #expect(things == ThingSprites.frameNames.map { "thing/\($0)" } + ["thing/small/a"])
        let lastKlump = try #require(names.lastIndex { $0.hasPrefix("klump/") })
        let firstThing = try #require(names.firstIndex { $0.hasPrefix("thing/") })
        #expect(firstThing > lastKlump)
        for entry in entries where (entry["name"] as? String ?? "").hasPrefix("thing/") {
            let name = entry["name"] as? String ?? ""
            #expect(entry["kind"] as? String == "thing", "\(name)")
            // The small klump takes the klump's colours, a mushroom the garden's, in each of its four caps.
            #expect(entry["colours"] as? String == (name.contains("mushroom") ? "garden" : "klump"), "\(name)")
            // More than one frame, so each moves by its holds.
            let frames = try #require(entry["frames"] as? [[String: Any]])
            #expect(frames.count > 1 && (entry["holds"] as? [Double])?.count == frames.count, "\(name)")
        }
        let draft = try #require(entries.first { $0["name"] as? String == "thing/small/a" })
        #expect(draft["variant"] as? String == "a")
        // The frames are the sheet's.
        let shown = try #require(entries.first { $0["name"] as? String == "thing/small" }?["frames"] as? [[String: Any]])
        #expect(shown.first?["rows"] as? [String] == ManBoard.rows(ThingSprites.smallKlump[0].sprite))
        let times = try #require(board["times"] as? [String: [String: Any]])
        for (time, colours) in times { #expect((colours["garden"] as? [String])?.count == 8, "\(time)") }
        #expect(board["capColours"] as? Int == ThingSprites.capColours)
        #expect(board["capIndex"] as? Int == Int(ThingSprites.Index.cap))
    }

    /// The cap's four effects on him standing, 48 ticks each at a tick a frame: the rain's drops over his cap, and
    /// the star, the aurora and the comet on it, in inks the page's palettes hold.
    @Test func theBoardShowsTheCapsEffects() throws {
        let board = try Self.board()
        let entries = try #require(board["entries"] as? [[String: Any]])
        let stand = ManBoard.rows(ManSprites.frames(.stand)[0].sprite)
        let inks: [String: [UInt8]] = [
            "rain": [CapEffects.Ink.drop, CapEffects.Ink.dropFading], "star": [CapEffects.Ink.star],
            "aurora": [CapEffects.Ink.aurora], "comet": [CapEffects.Ink.comet],
        ]
        let names = entries.compactMap { $0["name"] as? String }.filter { $0.hasPrefix("effect/") }
        #expect(names == ["effect/rain", "effect/star", "effect/aurora", "effect/comet"])
        for (effect, own) in inks {
            let entry = try #require(entries.first { $0["name"] as? String == "effect/\(effect)" })
            #expect(entry["kind"] as? String == "man" && entry["variant"] == nil)
            let frames = try #require(entry["frames"] as? [[String: Any]])
            #expect(frames.count == 48)
            #expect(entry["holds"] as? [Double] == Array(repeating: 1.0 / 24, count: 48))
            let digits = Set(own.map { Character(String($0, radix: 36)) })
            var lit = 0, shown: Set<[String]> = []
            for frame in frames {
                let rows = try #require(frame["rows"] as? [String])
                #expect(rows.allSatisfy { $0.count == rows[0].count })
                lit += rows.joined().filter(digits.contains).count
                shown.insert(rows)
            }
            #expect(lit > 0, "\(effect) shows in its own ink")
            #expect(shown.count > 1, "\(effect) moves")
            // The aurora and the comet are on him all the while; the star crosses and is gone, and the rain comes in drops.
            if effect == "aurora" || effect == "comet" { #expect(!shown.contains(stand), "\(effect)") } else {
                #expect(shown.contains(stand), "\(effect)")
            }
        }
        // The page's palettes hold the inks, and it reads a digit a pixel past the hex ones.
        let times = try #require(board["times"] as? [String: [String: Any]])
        for (time, colours) in times { #expect((colours["man"] as? [String])?.count == 24, "\(time)") }
    }

    /// His drawings of a pose as a picture for the review packet: the board's own frames, none for a name that is no pose.
    @Test func aPosesDrawingsAreOneSheetAndANameThatIsNoPoseHasNone() throws {
        let sheet = try #require(try ManBoard.sheet(pose: "sit"))
        let frames = try ManBake.drawn(pose: "sit").count
        #expect(sheet.width >= ManBoard.sheetScale * frames && sheet.height > 0)
        #expect(try ManBoard.sheet(pose: "no-such-pose") == nil)
    }
}
