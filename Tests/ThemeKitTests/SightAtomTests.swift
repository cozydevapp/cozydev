import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// The atoms that see things: what a moment of the contact fixture promises about what touches what.
@Suite struct SightAtomTests {
    let contact: (folder: URL, file: URL)
    init() throws { contact = try Baked.fixture("contact") }

    /// Whether the atom holds at the end of the fixture's moment, baked with the values.
    func holds(_ atom: String, moment name: String, values: [String: String]) throws -> Bool {
        let (folder, file, _) = try Studio.theme(contact.folder, values: values)
        let moment = try #require(try Moments.load(theme: folder).first { $0.name == name })
        let parsed = try #require(SightAtom(atom), "\(atom) is no sight atom")
        return try Shot.withRenderer { renderer in
            let run = try StudioRun(file: file, source: .recipe(moment), renderer: renderer)
            try run.advance(to: try #require(moment.watch?.to))
            return try parsed.holds(run: run)
        }
    }

    @Test func aMugOnTheTableMeetsItAndALiftedOneDoesNot() throws {
        let lifted = ["mug.lift": "6"]
        #expect(try holds("meets:mug:table", moment: "noon", values: [:]))
        #expect(try !holds("meets:mug:table", moment: "noon", values: lifted))
        #expect(try holds("rests:mug", moment: "noon", values: [:]))
        #expect(try !holds("rests:mug", moment: "noon", values: lifted))
        #expect(try holds("meets:mug:@tabletop", moment: "noon", values: [:]))
        #expect(try !holds("meets:mug:@tabletop", moment: "noon", values: lifted))
    }

    @Test func thePostCoversHimOnlyWhenItStandsInFront() throws {
        #expect(try holds("over:post:man", moment: "urgent", values: [:]))
        #expect(try holds("meets:man:post", moment: "urgent", values: [:]))
        #expect(try !holds("over:man:post", moment: "urgent", values: [:]))
        let behind = ["post.inFront": "false"]
        #expect(try holds("over:man:post", moment: "urgent", values: behind))
        #expect(try !holds("over:post:man", moment: "urgent", values: behind))
        // Standing away from the post he shares no pixel with it, and does not meet it.
        #expect(try holds("clear:man:post", moment: "noon", values: [:]))
        #expect(try !holds("meets:man:post", moment: "noon", values: [:]))
        #expect(try !holds("clear:man:post", moment: "urgent", values: [:]))
    }

    @Test func heRestsOnTheFloorUntilItIsLowered() throws {
        #expect(try holds("rests:man", moment: "noon", values: [:]))
        #expect(try !holds("rests:man", moment: "noon", values: ["floor.drop": "3"]))
    }

    /// Sea Railway's list: `rests:<a>` held whatever lay in the row under a thing, also what is drawn behind what it
    /// should stand on. With the wall up behind the table, the row under the mug holds both, and only the table is in
    /// front there; lifted off the table the mug hangs before the wall, which is then what lies under it.
    @Test func theMugRestsOnTheTableAndNotOnWhatIsBehindIt() throws {
        let wall = ["wall.on": "true"]
        #expect(try holds("rests:mug", moment: "noon", values: wall))
        #expect(try holds("rests:mug:table", moment: "noon", values: wall))
        #expect(try !holds("rests:mug:wall", moment: "noon", values: wall))
        let lifted = ["wall.on": "true", "mug.lift": "6"]
        #expect(try !holds("rests:mug:table", moment: "noon", values: lifted))
        #expect(try holds("rests:mug:wall", moment: "noon", values: lifted))
    }

    @Test func theFlagIsShownOnlyWhileTheAgentAsks() throws {
        #expect(try !holds("shown:flag", moment: "noon", values: [:]))
        #expect(try holds("shown:flag", moment: "asking", values: [:]))
    }

    /// A thing that is not drawn keeps clear of nothing, or an item a theme hid would pass every `clear`.
    @Test func aThingThatIsNotDrawnIsNotClearOfAnything() throws {
        #expect(try !holds("clear:flag:man", moment: "noon", values: [:]))
    }

    @Test func aMomentThatPromisesContactFailsCheckWhenItIsBroken() throws {
        let moment = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 2, "holds": ["meets:mug:table"]}]"#)
        func checked(_ values: [String: String]) throws -> ExpectationResult {
            let (_, file, _) = try Studio.theme(contact.folder, values: values)
            return try Shot.withRenderer { try Expectations.check(moment, file: file, renderer: $0).results[0] }
        }
        let whole = try checked([:])
        #expect(whole.holds && whole.judged)
        let broken = try checked(["mug.lift": "6"])
        #expect(!broken.holds && broken.judged)
    }

    @Test func aNotBeforeASightAtomTurnsItRound() throws {
        let moment = try recipe(#""at": "2026-10-26T13:00", "expect": [{"by": 2, "holds": ["not-meets:mug:table"]}]"#)
        let (_, file, _) = try Studio.theme(contact.folder, values: ["mug.lift": "6"])
        let result = try Shot.withRenderer { try Expectations.check(moment, file: file, renderer: $0).results[0] }
        #expect(result.holds)
    }

    /// A sight atom is read back only on the ticks where it can decide: a `by` until it holds, an `after` from its
    /// step until it holds, a `never` while its state atoms hold. The verdicts, their seconds and their details are
    /// those of a run that asks every atom on every tick.
    @Test func sightIsAskedOnlyWhereItCanDecide() throws {
        let moment = try recipe(
            #""at": "2026-10-26T13:00", "steps": [{"at": 1, "do": "signal asking"}], "expect": [{"by": 2, "holds": ["meets:mug:table"]}, {"after": 0, "within": 1, "holds": ["rests:mug"]}, {"never": true, "holds": ["not-at:a-stand", "over:man:post"]}]"#)
        let file = contact.file
        let all = try Shot.withRenderer { try Expectations.checked(moment, file: file, renderer: $0, everyTick: true) }
        let few = try Shot.withRenderer { try Expectations.checked(moment, file: file, renderer: $0) }
        #expect(few.results == all.results && few.gaveUp == all.gaveUp)   // verdict, second and detail
        #expect(few.asked < all.asked / 2)
    }

    /// Asked for with COZYDEV_WHOLE_RUN=1, since it runs every moment of the four themes twice.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["COZYDEV_WHOLE_RUN"] == "1"))
    func theThemesHoldAsBeforeWhenSightIsAskedLess() throws {
        for name in ["lighthouse", "deepwood", "mountain-hut", "sea-railway"] {
            let folder = repo.appendingPathComponent("Themes/\(name)")
            let file = folder.appendingPathComponent("\(name).scene.json")
            try Shot.withRenderer { renderer in
                for moment in try Moments.load(theme: folder) where !moment.isAgents {
                    let all = try Expectations.checked(moment, file: file, renderer: renderer, everyTick: true)
                    let few = try Expectations.checked(moment, file: file, renderer: renderer)
                    #expect(few.results == all.results && few.gaveUp == all.gaveUp, "\(name): \(moment.name)")
                }
            }
        }
    }

    /// What He Carries: the thing he set down is a side of its own, written `down`, and `rests:down` asks the figure
    /// the engine draws for it. In the fixture's `set-down` the box stands on the floor by his stand from the question
    /// on, and over nothing with the floor lowered. A theme with an item called `down` could not tell the two apart,
    /// so the lint refuses the side there.
    @Test func downIsASideOfItsOwn() throws {
        #expect(SightAtom("rests:down") == .rests(.down, on: nil))
        #expect(SightAtom("rests:down:floor") == .rests(.down, on: .item("floor")))
        #expect(SightAtom("clear:man:down") == .clear(.man, .down))
        #expect(SightAtom("over:man:down") == .over(.man, .down))
        #expect(SightAtom("rests:down:down") == nil)
        #expect(try holds("rests:down", moment: "set-down", values: [:]))
        #expect(try holds("rests:down:floor", moment: "set-down", values: [:]))
        #expect(try !holds("rests:down", moment: "set-down", values: ["floor.drop": "3"]))

        var doc = try Shot.doc(contact.file)
        let body = #""at": "2026-10-26T13:00", "expect": [{"by": 3, "holds": ["rests:down"]}]"#
        #expect(Moments.problems(try recipe(body), doc: doc).isEmpty)
        doc.layers[doc.layers.firstIndex { $0.name == "land" }!].items.append(
            LayerItem(id: "down", plate: "mug", anchor: Anchor(x: 270, y: 65)))
        #expect(Moments.problems(try recipe(body), doc: doc)
            == ["\"rests:down\" names the thing he set down, and the theme has an item called down too"])
    }

    @Test func onlyPlainNamesMakeASightAtom() {
        #expect(SightAtom("meets:mug:@tabletop") == .meets(.item("mug"), .place("tabletop")))
        #expect(SightAtom("shown:") == nil)
        #expect(SightAtom("over:@a:man") == nil)
        #expect(SightAtom("rests:@a") == nil)
        #expect(SightAtom("rests:mug:table") == .rests(.item("mug"), on: .item("table")))
        #expect(SightAtom("rests:mug:@tabletop") == nil)
        #expect(SightAtom("rests:mug:mug") == nil)
        #expect(SightAtom("meets:a b:c") == nil)
        #expect(SightAtom("meets:a:b:c") == nil)
        #expect(SightAtom("by:tea") == nil)
    }
}
