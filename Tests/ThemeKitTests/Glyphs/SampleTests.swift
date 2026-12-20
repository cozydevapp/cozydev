import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The sample scenes (Samples/), drawn for the tests, the studio and the cost cases rather than for the app: each bakes,
/// fits every cap, and passes its check, its own moments of the question and the urgency included.
@Suite struct SampleTests {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let glade = repo.appendingPathComponent("Samples/glade")

    @Test func theGladeBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.glade)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let fails = try GlyphCheck.run(folder: Self.glade).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let tree = repo.appendingPathComponent("Samples/tree")

    /// The turning conifer of light, the step's sample of a point cloud: it bakes, its clouds fit the clouds' caps and
    /// every other, and it passes its check, the question and the urgency in its own moments included.
    @Test func theTreeBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.tree)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let fails = try GlyphCheck.run(folder: Self.tree).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let path = repo.appendingPathComponent("Samples/path")

    /// The path into a wood, seen by a camera that walks up it and back, the step's sample of clouds that share one
    /// camera and of the fill's cap: it bakes, its clouds fit the clouds' caps, the area among them, and every other,
    /// and it passes its check, the question and the urgency in its own moments included.
    @Test func thePathBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.path)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let fails = try GlyphCheck.run(folder: Self.path).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let gorge = repo.appendingPathComponent("Samples/gorge")

    /// The gorge at night, the step's sample of a world of letters: a wall whose characters are picked by the shape of
    /// its light, a heron in fine free marks, and a question that flips in over the wall as a split-flap. Its density 1
    /// bakes within the bake's budget, fits every cap, and passes its check in that density alone (its 1.5 is baked
    /// and checked whole from the command line, R13), the question and the urgency in its own moments included.
    @Test func theGorgeBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.gorge)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.gorge.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        #expect(Set(["asking", "urgent"]).isSubset(of: named), "the moments the check holds: \(named)")
        let fails = try GlyphCheck.run(folder: Self.gorge, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let moss = repo.appendingPathComponent("Samples/moss")

    /// The moss at night, the step's sample of a hard ground: a whole scene in 2 pt cells, a pixel a cell, lit by its
    /// own glowing plants through the glow's two reaches. Its density 1 bakes within the bake's budget, fits every cap,
    /// and passes its check in that density alone (its 1.5 is baked and checked whole from the command line, R13), the
    /// question and the urgency in its own moments included.
    @Test func theMossBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.moss)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.moss.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        #expect(Set(["asking", "urgent"]).isSubset(of: named), "the moments the check holds: \(named)")
        let fails = try GlyphCheck.run(folder: Self.moss, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let spruce = repo.appendingPathComponent("Samples/spruce")

    /// The spruce at night, the step's sample of a cloud gathered into characters: a conifer of points turning under a
    /// light that does not turn, each cell the character its nearest point's light has on a ramp. Its density 1 bakes
    /// within the bake's budget, fits every cap, and passes its check in that density alone (its 1.5 is baked and
    /// checked whole from the command line, R13), the question and the urgency in its own moments included.
    @Test func theSpruceBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.spruce)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.spruce.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        #expect(Set(["asking", "urgent"]).isSubset(of: named), "the moments the check holds: \(named)")
        let fails = try GlyphCheck.run(folder: Self.spruce, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let cliffhut = repo.appendingPathComponent("Samples/cliffhut")

    /// The cliff hut under the northern lights, the pass's sample scene of letters in materials: logs, boards, snow,
    /// stone, needles, far fells and windows each in characters of their own, each solid with a body, the aurora behind
    /// the written and the smoke and glitter over it. Its density 1 bakes within the bake's budget, fits every cap, and
    /// passes its check in that density alone (its 1.5 is baked and checked whole from the command line, R12); its
    /// moments hold the three lights it is judged in and the question and the urgency the check holds.
    @Test func theCliffHutBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.cliffhut)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.cliffhut.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        #expect(Set(["night", "dusk", "day", "asking", "urgent"]).isSubset(of: named), "the moments: \(named)")
        let fails = try GlyphCheck.run(folder: Self.cliffhut, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let caps = repo.appendingPathComponent("Samples/caps-1")

    /// The scene the step's cost is measured on stands at its caps: the stack, the cells and free marks a frame, the
    /// free grains and the free marks' and grains' area each at 95 % of its cap or over, and nothing over a cap, so
    /// what it costs is what the heaviest theme the reader takes could cost.
    @Test func theSceneAtTheCapsStandsAtThem() throws {
        let theme = try GlyphBake.theme(folder: Self.caps)
        let file = try GlyphFile.write(theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        let over = uses.filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let held = ["stack entries", "cells a frame", "free grains", "free marks' area a frame"]
        let short = held.compactMap { name -> String? in
            guard let use = uses.first(where: { $0.name == name }) else { return "\(name): not counted" }
            return Double(use.used) >= 0.95 * Double(use.cap) ? nil : "\(name) \(use.used)/\(use.cap)"
        }
        #expect(short.isEmpty, "under 95 % of the cap: \(short)")
    }

    static let capsChars = repo.appendingPathComponent("Samples/caps-chars")

    /// The scene the gather in characters' own time is read on stands at half the gather's cap, which clouds in
    /// characters and in tone share: its points in clouds in characters at 95 % of half the cap or over, nothing over
    /// a cap, and its check passes in density 1 (its 1.5 is baked and checked whole from the command line, R12), the
    /// question and the urgency in its own moments included. `caps-tone` carries the whole shared cap.
    @Test func theSceneOfTheGatherInCharactersStandsAtHalfTheSharedCap() throws {
        let theme = try GlyphBake.theme(folder: Self.capsChars)
        let file = try GlyphFile.write(theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        let over = uses.filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let use = try #require(uses.first { $0.name == "points gathered" })
        #expect(use.cap == GlyphCaps.charCloudPoints)
        #expect(Double(use.used) >= 0.95 * Double(use.cap / 2), "\(use.used)/\(use.cap)")
        let fails = try GlyphCheck.run(folder: Self.capsChars, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let capsTone = repo.appendingPathComponent("Samples/caps-tone")

    /// The scene the tone's own time is read on stands at the tone's caps: its tone loops lay exactly the tone cells a
    /// frame may hold, and its turning cloud in tone exactly the points gathered may hold, nothing is over a cap, and
    /// its check passes in density 1 (its 1.5 is baked and checked whole from the command line, R29), the question and
    /// the urgency in its own moments included.
    @Test func theCapsSceneInToneStandsAtItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.capsTone)
        let file = try GlyphFile.write(theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        let over = uses.filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let short = ["tone cells a frame", "points gathered"].compactMap { name -> String? in
            guard let use = uses.first(where: { $0.name == name }) else { return "\(name): not counted" }
            return use.used == use.cap ? nil : "\(name) \(use.used)/\(use.cap)"
        }
        #expect(short.isEmpty, "not at the cap: \(short)")
        let fails = try GlyphCheck.run(folder: Self.capsTone, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let signals = repo.appendingPathComponent("Samples/signals")

    /// The board that shows every signal by itself, a test piece and no theme: it bakes, fits its caps, and passes its
    /// check, each of its moments held to what it must and must never show: a failed turn apart from a finish, the
    /// limit with a reset known apart from one nobody knows, a stall, the plan and a step of it done, the sessions by
    /// what they do, the background tasks, and the flashes of an interruption and of a session that went on.
    @Test func theSignalsBoardShowsEverySignalByItselfAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.signals)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.signals.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        let board = [
            "failed", "done-not-failed", "limited-45", "limited-unknown", "stalled", "plan-2-of-5", "plan-step-done",
            "sessions-3-one-asks", "background-2", "interrupted", "resumed", "fails-in-a-tab",
        ]
        #expect(Set(board).isSubset(of: named), "the board's moments: \(named)")
        let fails = try GlyphCheck.run(folder: Self.signals).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let tarn = repo.appendingPathComponent("Samples/tarn")

    /// The tarn among boulders under a low mist, the sample of drawing in tone: its density 1 bakes, every tone loop's
    /// frames stay within the tone cells a frame may hold and nothing else is over a cap, and its check passes in that
    /// density (its 1.5 is baked and checked whole from the command line, R29), its own moments of the question and the
    /// urgency in night, dusk and day and of a full and a new moon included.
    @Test func theTarnBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.tarn)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let fails = try GlyphCheck.run(folder: Self.tarn, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }
}
