import Foundation
import Testing
@testable import ThemeKit

/// What the page's script makes of the picks and notes: run in the theme tool's own sandbox, as the page runs it,
/// with `probe` as the only thing added.
@Suite struct PageAnswerTests {
    static let probe = """
        function probe(input) {
          return {answer: input.key ? pageAnswer(input.key, input.state) : null,
                  hit: input.still ? pageHit(input.still, input.x, input.y, input.depth) : null,
                  point: input.zoom ? pageZoomPoint(input.zoom, input.x, input.y) : null,
                  flip: input.columns ? pageFlip(input.columns, input.shown) : null,
                  ring: input.man ? pageRing(input.man, input.width, input.height) : null,
                  added: input.ref ? pageAdd(input.text, input.ref) : null};
        }
        """

    /// What `probe` makes of the input, with `page.js` as the page carries it.
    static func run(_ input: [String: Any]) throws -> [String: Any] {
        let data = try JSONSerialization.data(withJSONObject: input)
        let ran = try JSSandbox(budget: JSBudget()).run(
            scripts: [(name: "page.js", source: try PageHTML.pageScript()), (name: "probe.js", source: probe)], call: "probe",
            argument: String(decoding: data, as: UTF8.self))
        return try #require(try JSONSerialization.jsonObject(with: Data(ran.json.utf8)) as? [String: Any])
    }

    /// The answer the script gives for a state, as its two lines.
    func answer(_ state: [String: Any]) throws -> (header: String, body: [String: Any]) {
        let key: [String: Any] = [
            "page": "0123456789abcdef0123456789abcdef",
            "rows": [
                ["row": 1, "moment": "noon", "options": [["id": "A", "text": "x"], ["id": "B", "text": "y"]], "proposal": "B"],
                ["row": 2, "moment": "dusk", "question": "Which rock?",
                 "options": [["id": "nine", "text": "var 9:e"], ["id": "keep", "text": "står kvar"]], "proposal": "keep"],
            ],
        ]
        let result = try Self.run(["key": key, "state": state])
        let lines = try #require(result["answer"] as? String).split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.count == 2, "a header and one line of JSON")
        let body = try #require(try JSONSerialization.jsonObject(with: Data(lines[1].utf8)) as? [String: Any])
        return (String(lines[0]), body)
    }

    @Test func picksAndNotesBecomeOneAnswer() throws {
        let made = try answer(["picks": ["1": "A"], "notes": ["1": "ser bra ut"]])
        #expect(made.header == "cozydev-page 01234567")
        let rows = try #require(made.body["rows"] as? [[String: Any]])
        #expect(rows[0]["pick"] as? String == "A" && rows[0]["proposed"] as? Bool == false && rows[0]["note"] as? String == "ser bra ut")
        #expect(rows[1]["pick"] is NSNull)
        #expect(made.body["unanswered"] as? [Int] == [2])
    }

    @Test func takingTheProposalsFillsOnlyTheRowsHeLeft() throws {
        let made = try answer(["picks": ["1": "A"], "takeProposals": true])
        let rows = try #require(made.body["rows"] as? [[String: Any]])
        #expect(rows[0]["pick"] as? String == "A" && rows[0]["proposed"] as? Bool == false)
        #expect(rows[1]["pick"] as? String == "keep" && rows[1]["proposed"] as? Bool == true)
        #expect(made.body["unanswered"] as? [Int] == [])
    }

    @Test func aRowWithANoteButNoPickIsStillUnanswered() throws {
        let made = try answer(["picks": ["1": "B"], "notes": ["2": "vet inte"]])
        #expect(made.body["unanswered"] as? [Int] == [2])
    }

    @Test func aNoteWithQuotesAndNewlinesSurvivesTheAnswer() throws {
        let note = "han sa \"nej\"\nrad två ] \\ 🙂"
        let made = try answer(["picks": ["1": "A"], "notes": ["1": note], "free": note])
        let rows = try #require(made.body["rows"] as? [[String: Any]])
        #expect(rows[0]["note"] as? String == note && made.body["free"] as? String == note)
    }

    /// He took the proposals, then changed row 1 by hand: row 2 keeps its proposal, marked as proposed, and row 1 is his.
    @Test func aPickAfterTakingTheProposalsLeavesTheOtherProposedRowsInTheAnswer() throws {
        let made = try answer(["picks": ["1": "A", "2": "keep"], "proposed": ["2": true]])
        let rows = try #require(made.body["rows"] as? [[String: Any]])
        #expect(rows[0]["pick"] as? String == "A" && rows[0]["proposed"] as? Bool == false)
        #expect(rows[1]["pick"] as? String == "keep" && rows[1]["proposed"] as? Bool == true)
        #expect(made.body["unanswered"] as? [Int] == [])
    }

    /// A zoom is its region magnified by a whole number with a ruler's band at its left and top: 12 px a scene pixel
    /// from (100, 40), a band of 18.
    @Test func aClickInAZoomMapsToItsScenePixelAndOneOnTheRulerToNone() throws {
        let zoom: [String: Any] = ["x": 100, "y": 40, "scale": 4, "inset": 18]
        func point(_ x: Int, _ y: Int) throws -> [Int]? {
            try Self.run(["zoom": zoom, "x": x, "y": y])["point"] as? [Int]
        }
        #expect(try point(18, 18) == [100, 40])
        #expect(try point(18 + 4 * 7 + 3, 18 + 4 * 2) == [107, 42])
        #expect(try point(17, 30) == nil && (try point(30, 17)) == nil)
    }

    /// A ring is sized from the picture's known size: a picture that has none gets no ring, never NaN or Infinity.
    @Test func aRingIsSizedFromThePicturesKnownSizeAndNeverFromNothing() throws {
        func ring(_ width: Int, _ height: Int) throws -> [Double]? {
            try Self.run(["man": [48, 30, 24, 60], "width": width, "height": height])["ring"] as? [Double]
        }
        #expect(try ring(480, 300) == [10, 10, 5, 20])
        #expect(try ring(0, 300) == nil && (try ring(480, 0)) == nil)
    }

    /// At stop 1 the tower stood five times in one note: a thing clicked again is named once.
    @Test func aThingClickedAgainIsNamedOnce() throws {
        let tower = "[lighthouse lighthouse.js:275 item:tower t=192]", rock = "[lighthouse lighthouse.js:252 item:rock t=192]"
        #expect(try Self.run(["text": "", "ref": tower])["added"] as? String == tower)
        #expect(try Self.run(["text": "ser bra ut \(tower)", "ref": tower])["added"] as? String == "ser bra ut \(tower)")
        #expect(try Self.run(["text": tower, "ref": rock])["added"] as? String == "\(tower) \(rock)")
    }
}
