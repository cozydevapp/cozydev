import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A theme's moments: the recipes in its `moments.json`, its references' and the contact sheet's by name.
@Suite struct MomentsTests {
    let tiny: BakedTiny

    init() throws {
        tiny = try BakedTiny.shared.get()
    }

    static let teaThenAsking = """
        {"moments": [{"name": "tea-then-asking", "about": "Tea on the balcony, then the agent asks",
          "at": "2026-10-26T13:00",
          "steps": [{"at": 0, "do": "work 4"}, {"when": ["by:tea", "pose:sit"], "within": 40, "do": "signal asking"}],
          "watch": {"from": 6, "to": 30, "regions": ["man", {"place": "tea", "margin": 40}]},
          "expect": [{"by": 30, "holds": ["by:tea", "pose:sit"]}, {"after": 1, "within": 14, "holds": ["at:lamp", "lit"]}],
          "reads": ["he goes straight to the lantern"], "sets": ["tour"]}]}
        """

    @Test func aRecipeReads() throws {
        let moment = try #require(try Moments.load(theme: themed(Self.teaThenAsking)).first)
        #expect(moment.name == "tea-then-asking" && moment.at == "2026-10-26T13:00")
        #expect(moment.steps?.count == 2 && moment.steps?[1].when == ["by:tea", "pose:sit"] && moment.steps?[1].within == 40)
        #expect(moment.watch?.regions == [.man, .place("tea", margin: 40)])
        #expect(moment.expect?[1].after == 1 && moment.expect?[1].within == 14)
        #expect(Moments.header(moment) == ["at 2026-10-26T13:00", "weather 0 3 30", "place 59.3293,18.0686"])
        #expect(Moments.forced(moment) == ["at 2026-10-26T13:00", "weather 0 3 30", "place 59.3293,18.0686", "work 4", "signal asking"])
    }

    @Test func aThemeWithoutTheFileHasNoMoments() throws {
        #expect(try Moments.load(theme: tiny.folder).isEmpty)
    }

    @Test func theFilesCapsHold() throws {
        func many(_ count: Int) -> String {
            #"{"moments": [\#((0..<count).map { #"{"name": "m\#($0)", "at": "2026-10-26T13:00"}"# }.joined(separator: ","))]}"#
        }
        #expect(try Moments.load(theme: themed(many(Moments.mostMoments))).count == Moments.mostMoments)
        #expect(throws: MomentsError.self) { try Moments.load(theme: themed(many(Moments.mostMoments + 1))) }
        let twice = #"{"moments": [{"name": "a", "at": "2026-10-26T13:00"}, {"name": "a", "at": "2026-10-26T13:00"}]}"#
        #expect(throws: MomentsError.self) { try Moments.load(theme: themed(twice)) }
        #expect(throws: MomentsError.self) { try Moments.load(theme: themed(#"{"moments": [{"name": "Tea Time", "at": "2026-10-26T13:00"}]}"#)) }
        let big = #"{"moments": [{"name": "a", "at": "2026-10-26T13:00", "about": "\#(String(repeating: "x", count: Moments.fileBytes + 1))"}]}"#
        #expect(throws: MomentsError.self) { try Moments.load(theme: themed(big)) }
    }

    @Test func whatIsWrongIsNamed() throws {
        let doc = try Shot.doc(tiny.file)                       // tiny's places are rocks and lamp
        func problems(_ body: String) throws -> [String] { Moments.problems(try recipe(body), doc: doc) }
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 2, "do": "signal asking"}], "expect": [{"by": 20, "holds": ["at:rocks", "lit"]}]"#).isEmpty)
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "fly away"}]"#).contains { $0.contains("no command called fly") })
        for word in ["pause", "step", "reset", "status", "state", "hud on", "guard 2pt", "restart", "caption x", "front", "size 960x600"] {
            let found = try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "\#(word)"}]"#)
            #expect(found.contains { $0.contains("is for the remote by hand, not for a recipe") }, "\(word)")
        }
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "event gust-9"}]"#) == ["the theme has no event called gust-9"])
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "event kite"}]"#).isEmpty)       // an engine kind
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "event gust-9 once"}]"#) == ["the theme has no event called gust-9"])
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "event kite once"}]"#).isEmpty)
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "now"}]"#) == ["now would unpin the recipe's world"])
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "place off"}]"#) == ["place off would unpin the recipe's world"])
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"when": ["at:nowhere"], "do": "signal done"}]"#).contains { $0.contains("nowhere") })
        #expect(try problems(#""at": "2026-10-26T22:00", "start": {"place": "rocks", "pose": "juggle"}"#).contains { $0.contains("juggle") })
        #expect(try problems(#""at": "22:00""#).contains { $0.contains("a whole date") })
        #expect(try problems(#""about": "no date""#).count == 1)
        #expect(try problems(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "when": ["lit"], "do": "signal done"}]"#).count == 1)
        #expect(try problems(#""at": "2026-10-26T22:00", "expect": [{"after": 3, "within": 5, "holds": ["lit"]}]"#).count == 1)
        #expect(try problems(#""at": "2026-10-26T22:00", "watch": {"from": 5, "to": 601}"#).count == 1)
        #expect(try problems(#""at": "2026-10-26T22:00", "watch": {"from": 0, "to": 5, "regions": [{"item": "ghost"}]}"#).contains { $0.contains("ghost") })
        #expect(Moments.problems(try recipe(#""at": "2026-10-26T22:00""#), doc: doc, taken: ["t"]) == ["t is also a reference's or the sheet's name"])
    }

    @Test func theReferencesAndTheSheetAreThereByName() throws {
        let lighthouse = repo.appendingPathComponent("Themes/lighthouse")
        let doc = try Shot.doc(lighthouse.appendingPathComponent("lighthouse.scene.json"))
        let storm = try Moments.resolve("14-storm", theme: lighthouse, doc: doc)
        #expect(storm.origin == .sheet && storm.shot != nil)
        let dusk = try Moments.resolve("dusk-asking", theme: lighthouse, doc: doc)
        #expect(dusk.origin == .reference && dusk.shot?.signals.contains("asking") == true)
        #expect(Moments.eventKinds(doc: doc).isSuperset(of: ["gust-9", "gust-14", "gust-20", "abduction-night", "kite"]))
        #expect(throws: MomentsError.self) { try Moments.resolve("no-such-moment", theme: lighthouse, doc: doc) }
    }

    /// A recipe lint refuses is refused by every command that runs one: a step that would unpin the world never
    /// draws a picture as if it held.
    @Test func aRecipeLintRefusesIsNotRun() throws {
        let theme = try themed(#"{"moments": [{"name": "loose", "at": "2026-10-26T13:00", "steps": [{"at": 1, "do": "now"}]}, {"name": "fine", "at": "2026-10-26T13:00"}]}"#)
        let doc = try Shot.doc(try Shot.sceneFile(theme))
        #expect(throws: MomentsError.self) { try Moments.resolve("loose", theme: theme, doc: doc) }
        #expect(throws: StudioError.self) {
            try Studio.look(scene: theme, moment: "loose", size: nil, time: 1, zoom: nil, map: false,
                            out: FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)"))
        }
        #expect(try Moments.resolve("fine", theme: theme, doc: doc).moment.name == "fine")
    }

    /// A step that gave up is said by `measure`, not passed over with an ok.
    @Test func aStepThatGaveUpIsSaid() throws {
        let theme = try themed(#"{"moments": [{"name": "waits", "at": "2026-10-26T13:00", "steps": [{"when": ["pose:conjure"], "within": 2, "do": "signal done"}], "watch": {"from": 0, "to": 4}}]}"#)
        let output = try Studio.measure(scene: theme, moment: "waits", size: nil, options: MeasureOptions())
        #expect(output.text.contains("note gave-up step:0"))         // numbered from 0, as check numbers it
    }

    @Test func aThemeWithoutReferencesStillHasTheSheet() throws {
        let doc = try Shot.doc(tiny.file)                       // tiny has no reference folder and no moments of its own
        let all = try Moments.all(theme: tiny.folder, doc: doc)
        #expect(all.first?.moment.name == "01-day-20" && all.allSatisfy { $0.origin == .sheet })
        #expect(try Moments.resolve("14-storm", theme: tiny.folder, doc: doc).shot != nil)
    }

    /// A sight atom of an item or place the scene lacks is a typo.
    @Test func aSightAtomForAThingTheSceneLacksIsALintProblem() throws {
        let doc = try Shot.doc(try Baked.fixture("contact").file)
        func problems(_ body: String) throws -> [String] { Moments.problems(try recipe(body), doc: doc) }
        let at = #""at": "2026-10-26T13:00", "#
        #expect(try problems(at + #""expect": [{"by": 1, "holds": ["meets:mug:table", "rests:man", "not-over:post:man", "meets:mug:@tabletop"]}]"#).isEmpty)
        #expect(try problems(at + #""expect": [{"by": 1, "holds": ["meets:mug:tabel"]}]"#).contains { $0.contains("tabel") })
        #expect(try problems(at + #""expect": [{"by": 1, "holds": ["meets:mug:@nowhere"]}]"#).contains { $0.contains("nowhere") })
    }

    /// A step's `when` may wait on what is seen, in the tool's run (stage refuses such a moment); a sight atom there
    /// that names an item no layer has is still a typo.
    @Test func aStepMayWaitOnWhatIsSeen() throws {
        let doc = try Shot.doc(try Baked.fixture("contact").file)
        func problems(_ body: String) throws -> [String] { Moments.problems(try recipe(body), doc: doc) }
        let at = #""at": "2026-10-26T13:00", "#
        #expect(try problems(at + #""steps": [{"when": ["shown:flag"], "do": "mark up"}]"#).isEmpty)
        #expect(try problems(at + #""steps": [{"when": ["at:a-stand", "not-meets:man:post"], "do": "mark up"}]"#).isEmpty)
        #expect(try problems(at + #""steps": [{"when": ["shown:flg"], "do": "mark up"}]"#) == ["no layer has an item called flg"])
    }

    /// `carries:<name>` names one of the theme's carried things; a name the theme does not carry is a typo, said
    /// with the name.
    @Test func anExpectationCanNameWhatHeCarries() throws {
        let doc = try Shot.doc(repo.appendingPathComponent("Themes/lagoon/lagoon.scene.json"))
        func problems(_ body: String) throws -> [String] { Moments.problems(try recipe(body), doc: doc) }
        let at = #""at": "2026-10-26T13:00", "#
        #expect(try problems(at + #""expect": [{"by": 5, "holds": ["carries:bundle", "not-carries:bucketFull"]}]"#).isEmpty)
        #expect(try problems(at + #""expect": [{"by": 5, "holds": ["carries:nope"]}]"#) == ["the theme carries no thing called nope"])
        #expect(try problems(at + #""steps": [{"when": ["not-carries:nope"], "do": "mark up"}]"#) == ["the theme carries no thing called nope"])
    }

    /// `down:<name>` names one of the theme's carried things, as `carries:` does; a name it does not carry is a typo.
    @Test func aDownAtomForAThingTheThemeDoesNotCarryIsALintProblem() throws {
        let doc = try Shot.doc(repo.appendingPathComponent("Themes/lagoon/lagoon.scene.json"))
        func problems(_ body: String) throws -> [String] { Moments.problems(try recipe(body), doc: doc) }
        let at = #""at": "2026-10-26T13:00", "#
        #expect(try problems(at + #""expect": [{"by": 5, "holds": ["down:bundle", "not-down:bucketFull"]}]"#).isEmpty)
        #expect(try problems(at + #""expect": [{"by": 5, "holds": ["down:nope"]}]"#) == ["the theme carries no thing called nope"])
        #expect(try problems(at + #""steps": [{"when": ["not-down:nope"], "do": "mark up"}]"#) == ["the theme carries no thing called nope"])
    }

    /// A start with a thing in his hands stands him in the pose the thing is held in, and the thing is one the theme
    /// carries: in any other pose the staged step would draw nothing in his hands.
    @Test func aStartThatCarriesInAnotherPoseIsALintProblem() throws {
        let doc = try Shot.doc(try Baked.fixture("contact").file)
        func problems(_ start: String) throws -> [String] {
            Moments.problems(try recipe(#""at": "2026-10-26T13:00", "start": \#(start)"#), doc: doc)
        }
        #expect(try problems(#"{"place": "a-stand", "pose": "hold", "carry": "box"}"#).isEmpty)
        #expect(try problems(#"{"place": "a-stand", "pose": "stand", "carry": "box"}"#)
            == ["start: box is held in his arms, in pose hold, not stand"])
        #expect(try problems(#"{"place": "a-stand", "pose": "hold", "carry": "nope"}"#)
            == ["start: the theme carries no thing called nope"])
    }

    @Test func watchesThatOverlapOrComeWithAWatchAreLintProblems() throws {
        let doc = try Shot.doc(tiny.file)
        func problems(_ body: String, own: Set<String> = ["t", "other"]) throws -> [String] {
            Moments.problems(try recipe(#""at": "2026-10-26T13:00", "# + body), doc: doc, own: own)
        }
        #expect(try problems(#""watches": [{"from": 0, "to": 2}, {"from": 3, "to": 5}], "siblings": ["other"]"#).isEmpty)
        #expect(try problems(#""watches": [{"from": 0, "to": 3}, {"from": 2, "to": 5}]"#).contains { $0.contains("watches[1]") })
        #expect(try problems(#""watch": {"from": 0, "to": 1}, "watches": [{"from": 2, "to": 3}]"#).contains { $0.contains("both") })
        let seven = (0..<7).map { #"{"from": \#($0), "to": \#(Double($0) + 0.5)}"# }.joined(separator: ",")
        #expect(try problems(#""watches": [\#(seven)]"#).contains { $0.contains("at most 6") })
        #expect(try problems(#""watches": [{"from": 0, "to": 2}, {"from": 3, "to": 2}]"#).contains { $0.contains("watches[1]: to") })
        #expect(try problems(#""siblings": ["ghost"]"#).contains { $0.contains("ghost") })
        #expect(try problems(#""siblings": ["t"]"#).contains { $0.contains("the moment itself") })
    }

    @Test func everyReaderOfAWatchTakesTheLastOfSeveral() throws {
        let moment = try recipe(#""at": "2026-10-26T13:00", "watches": [{"from": 0, "to": 2}, {"from": 5, "to": 9}]"#)
        #expect(Expectations.seconds(moment) == 10)
        #expect(Pictures.seconds(of: ResolvedMoment(moment), time: nil) == 9)
    }

    // MARK: Agents' moments

    private func problems(_ moment: Moment) throws -> [String] { Moments.problems(moment, doc: try Shot.doc(tiny.file)) }

    /// An agent moment as `agent` steps with the wall clock's day left out; `steps` are the remote's words at 0 s.
    private func agentMoment(
        at: String? = nil, steps: [String] = [], hours: String? = nil, watch: Moment.Watch? = nil,
        agent: [Moment.AgentStep] = [.init(at: 1, hook: "SessionStart")]
    ) -> Moment {
        Moment(
            name: "t", at: at, steps: steps.isEmpty ? nil : steps.map { Moment.Step(at: 0, do: $0) }, watch: watch,
            agent: agent, hours: hours)
    }

    private func plainMoment(hours: String? = nil, watch: Moment.Watch? = nil) -> Moment {
        Moment(name: "t", at: "2026-10-26T13:00", watch: watch, hours: hours)
    }

    @Test func anAgentsMomentThatPinsTheDayIsRefused() throws {
        #expect(try problems(agentMoment(at: "2026-10-26T13:00")).contains { $0.contains("at") })
        #expect(try problems(agentMoment(steps: ["speed 60"])).contains { $0.contains("speed") })
        #expect(try problems(plainMoment(hours: "08-22")).contains { $0.contains("hours") })
        #expect(try problems(agentMoment(hours: "08-22")).isEmpty)
        #expect(try problems(agentMoment(hours: "22-08")).isEmpty)           // across midnight
        for bad in ["8-22", "08-08", "08-25", "24-02", "08/22", "ab-cd"] {
            #expect(try problems(agentMoment(hours: bad)).contains { $0.contains("hours") }, "\(bad)")
        }
        let started = Moment(name: "t", start: .init(place: "rocks", pose: "sit"), agent: [.init(at: 1, hook: "Stop")])
        #expect(try problems(started).contains { $0.contains("start") })
        let after = Moment(
            name: "t", expect: [.init(after: 0, within: 5, holds: ["lit"])], agent: [.init(at: 1, hook: "Stop")])
        #expect(try problems(after).contains { $0.contains("expect[0]") && $0.contains("after") })
        let sight = Moment(name: "t", expect: [.init(by: 5, holds: ["rests:man"])], agent: [.init(at: 1, hook: "Stop")])
        #expect(try problems(sight).contains { $0.contains("expect[0]") })
    }

    @Test func aStepThatCouldEscapeTheTabIsRefused() throws {
        #expect(try problems(agentMoment(agent: [.init(at: 1, report: "\u{1B}]52;c;aGk=\u{07}")])).contains { $0.contains("step 0") })
        #expect(try problems(agentMoment(agent: [.init(at: 1, report: "a\nb")])).contains { $0.contains("step 0") })
        #expect(try problems(agentMoment(agent: [.init(at: 1, report: "a\u{7F}b")])).contains { $0.contains("step 0") })
        #expect(try problems(agentMoment(agent: [.init(at: 1, report: "a\u{9B}2Jb")])).contains { $0.contains("step 0") })
        #expect(try problems(agentMoment(agent: [.init(at: 1, report: "caf\u{E9}")])).contains { $0.contains("step 0") })
        #expect(try problems(agentMoment(agent: [.init(at: 1, report: String(repeating: "x", count: 201))])).contains { $0.contains("step 0") })
        #expect(try problems(agentMoment(agent: [.init(at: 1, hook: "PreToolUse", tool: "Bash\u{1B}[2J")])).contains { $0.contains("step 0") })
        #expect(try problems(agentMoment(agent: [.init(at: 1, report: "state=idle:app=claude-code")])).isEmpty)
        #expect(try problems(agentMoment(agent: [.init(at: 1, report: String(repeating: "x", count: 200))])).isEmpty)
        // The refusal never prints the text it refuses.
        let shown = try problems(agentMoment(agent: [.init(at: 1, report: "\u{1B}]52;c;aGk=\u{07}")])).joined()
        #expect(!shown.contains("\u{1B}") && !shown.contains("aGk="))
    }

    @Test func anAgentStepHasOneKindAndStaysInItsPlace() throws {
        func one(_ steps: [Moment.AgentStep]) throws -> [String] { try problems(agentMoment(agent: steps)) }
        #expect(try one([.init(at: 1)]).contains { $0.contains("step 0") })
        #expect(try one([.init(at: 1, hook: "Stop", context: 50)]).contains { $0.contains("step 0") })
        #expect(try one([.init(at: 1, hook: "Nonsense")]).contains { $0.contains("step 0") })
        #expect(try one([.init(at: 1, hook: "Stop", tool: "Bash")]).contains { $0.contains("step 0") })
        #expect(try one([.init(at: 1, context: 0)]).contains { $0.contains("step 0") })
        #expect(try one([.init(at: 1, context: 101)]).contains { $0.contains("step 0") })
        #expect(try one([.init(at: 901, hook: "Stop")]).contains { $0.contains("step 0") })
        #expect(try one([.init(at: 5, hook: "Stop"), .init(at: 4, hook: "Stop")]).contains { $0.contains("step 1") })
        // Two steps may share a second.
        #expect(try one([.init(at: 1, report: "state=idle"), .init(at: 1, hook: "PostToolUse", tool: "Bash"), .init(at: 2, context: 100)]).isEmpty)
    }

    @Test func anAgentsMomentMayRunPastTheToolsLongestRun() throws {
        let long = agentMoment(watch: .init(from: 600, to: 700))
        #expect(try problems(long).isEmpty && Expectations.seconds(long) > Moments.longestRun)
        #expect(!(try problems(plainMoment(watch: .init(from: 600, to: 700)))).isEmpty)
        #expect(Expectations.seconds(agentMoment(watch: .init(from: 0, to: 2000))) == Moments.longestAgentRun)
        #expect(!(try problems(agentMoment(watch: .init(from: 0, to: 901)))).isEmpty)
    }

    @Test func theToolRefusesToDrawAnAgentsMoment() throws {
        let theme = try themed(#"""
            {"moments": [{"name": "agentic", "agent": [{"at": 1, "hook": "SessionStart"}], "watch": {"from": 0, "to": 5}},
                         {"name": "fine", "at": "2026-10-26T13:00", "watch": {"from": 0, "to": 2}}]}
            """#)
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("agents-\(UUID().uuidString)")
        let refusal = "agentic is played as an agent: it is staged in the app only"
        func refused(_ body: () throws -> Any) {
            do { _ = try body(); Issue.record("not refused") } catch let error as StudioError {
                #expect(error.message == refusal)
            } catch { Issue.record("\(error)") }
        }
        refused { try Studio.look(scene: theme, moment: "agentic", size: nil, time: nil, zoom: nil, map: false, out: out) }
        refused { try Studio.clip(scene: theme, moment: "agentic", size: nil, from: nil, to: nil, every: nil, region: nil, around: nil, out: out) }
        refused { try Studio.measure(scene: theme, moment: "agentic", size: nil, options: MeasureOptions()) }
        refused { try Studio.review(theme: theme, moments: ["agentic"], set: nil, against: nil, out: out) }
        // An agent moment named as a plain moment's sibling is refused too.
        let sibling = try themed(#"""
            {"moments": [{"name": "plain", "at": "2026-10-26T13:00", "siblings": ["agentic"], "watch": {"from": 0, "to": 2}},
                         {"name": "agentic", "agent": [{"at": 1, "hook": "SessionStart"}]}]}
            """#)
        refused { try Studio.review(theme: sibling, moments: ["plain"], set: nil, against: nil, out: out) }
        // Without names, a review takes the moments the tool can draw.
        let all = try Studio.review(theme: theme, moments: [], set: nil, against: nil, out: out)
        #expect(all.text.contains("1 moments"))

        let report = try Check.run(scene: theme)
        #expect(!Self.fails(report).contains { $0.rule == "moments" })
        #expect(report.contains { $0.rule == "moments" && $0.severity == .info && $0.detail.hasSuffix("1 left to the app") })
        // Its lint still counts: a refused agent step fails the check.
        let bad = try themed(#"{"moments": [{"name": "agentic", "agent": [{"at": 1, "report": "a\nb"}]}]}"#)
        #expect(try Check.run(scene: bad).contains { $0.rule == "moments" && $0.severity == .fail && $0.detail.contains("step 0") })
    }

    /// An expectation is held by one second, at one second, after a step or never: one that says two is refused,
    /// naming both.
    @Test func anExpectationOfTwoFormsIsRefused() throws {
        let doc = try Shot.doc(tiny.file)
        let found = Moments.problems(
            try recipe(#""at": "2026-10-26T13:00", "expect": [{"at": 5, "by": 9, "holds": ["day"]}]"#), doc: doc)
        #expect(found.contains { $0.hasPrefix("expect[0]") && $0.contains("at and by") })
        #expect(Moments.problems(try recipe(#""at": "2026-10-26T13:00", "expect": [{"at": 5, "holds": ["day"]}]"#), doc: doc).isEmpty)
    }

    /// A `by` that held on the run's first frame passes whatever its second, so the check says it: a note, not a fail.
    @Test func aByThatHeldFromTheFirstFrameIsSaid() throws {
        let theme = try themed(#"{"moments": [{"name": "noon", "at": "2026-10-26T13:00", "expect": [{"by": 20, "holds": ["day"]}]}]}"#)
        let report = try Check.run(scene: theme).filter { $0.rule == "moments" }
        #expect(Self.fails(report).isEmpty)
        let said = report.filter { $0.detail.contains("held from the first frame") }
        #expect(said.count == 1 && said[0].severity == .info && said[0].detail.contains("noon[0]"))
    }

    /// A moment marked as waiting for the task that rewrites it is listed apart by the whole check and the lint, not run
    /// and not counted red; asked for by name it is run as any other, and its lines say that it waits.
    @Test func aMomentThatWaitsIsNotRunAndNotCountedRed() throws {
        let theme = try themed(
            #"{"moments": [{"name": "falls", "pending": "task 9 rewrites it", "at": "2026-10-26T22:00", "#
                + #""expect": [{"by": 5, "holds": ["lit"]}]}]}"#)
        let whole = try Check.run(scene: theme).filter { $0.rule == "moments" }
        #expect(Self.fails(whole).isEmpty, "\(whole)")
        let waits = whole.filter { $0.detail.hasPrefix("waits: ") }
        #expect(waits.count == 1 && waits[0].severity == .info && waits[0].detail == "waits: falls: task 9 rewrites it")

        let asked = try Check.run(scene: theme, only: ["falls"])
        let fell = Self.fails(asked)
        #expect(!fell.isEmpty && fell.allSatisfy { $0.detail.hasPrefix("falls, which waits: ") }, "\(asked)")

        let lint = try Studio.moments(theme: theme, lint: true)
        #expect(lint.exit == 0 && lint.text.contains("waits: falls: task 9 rewrites it"), "\(lint.text)")
    }

    /// A wait says why in a line of printable text: an empty one, or one that would move the printed line, is refused.
    @Test func aWaitThatSaysNothingIsRefused() throws {
        let doc = try Shot.doc(tiny.file)
        for pending in [#""""#, #""a\nb""#, "\"\(String(repeating: "x", count: 201))\""] {
            let found = Moments.problems(try recipe(#""at": "2026-10-26T13:00", "pending": \#(pending)"#), doc: doc)
            #expect(found.contains { $0.hasPrefix("pending: ") }, "\(pending)")
        }
        #expect(Moments.problems(try recipe(#""at": "2026-10-26T13:00", "pending": "task 12 väntar""#), doc: doc).isEmpty)
    }

    /// A step's wait counts from when its atoms held, so a step with an `at` has nothing to count it from; and it is a
    /// while, over 0 and at most a minute.
    @Test func aWaitWithoutAWhenIsRefused() throws {
        let doc = try Shot.doc(tiny.file)
        func problems(_ step: String) throws -> [String] {
            Moments.problems(try recipe(#""at": "2026-10-26T13:00", "steps": [\#(step)]"#), doc: doc)
        }
        #expect(try problems(#"{"at": 1, "wait": 2, "do": "signal asking"}"#) == ["steps[0]: wait goes only with when"])
        for wait in ["0", "61"] {
            #expect(
                try problems(#"{"when": ["day"], "wait": \#(wait), "do": "signal asking"}"#)
                    == ["steps[0]: wait \(wait) is not over 0 and at most 60 s"])
        }
        #expect(try problems(#"{"when": ["day"], "wait": 2, "do": "signal asking"}"#).isEmpty)
    }

    /// A start's tenths are the context's, 0 to 10, as `shot --signals fish=` takes them.
    @Test func aStartsTenthsOutsideTheContextAreRefused() throws {
        let doc = try Shot.doc(tiny.file)
        func problems(_ tenths: Int) throws -> [String] {
            Moments.problems(
                try recipe(#""at": "2026-10-26T13:00", "start": {"place": "rocks", "pose": "stand", "tenths": \#(tenths)}"#),
                doc: doc)
        }
        #expect(try problems(11) == ["start: tenths 11 is not from 0 to 10"])
        #expect(try problems(-1) == ["start: tenths -1 is not from 0 to 10"])
        #expect(try problems(10).isEmpty)
    }

    /// A start yields to atoms of the format's conditions, as a routine entry's `when` has them, and to at most four:
    /// one the conditions do not read, or a place the scene does not have, is named.
    @Test func aStartThatYieldsToAnUnknownAtomIsALintProblem() throws {
        let doc = try Shot.doc(tiny.file)
        func problems(_ yields: String) throws -> [String] {
            Moments.problems(
                try recipe(#""at": "2026-10-26T13:00", "start": {"place": "rocks", "pose": "stand", "yields": [\#(yields)]}"#),
                doc: doc)
        }
        #expect(try problems(#""wet", "not-day", "windAtLeast:9", "by:rocks""#).isEmpty)
        #expect(try problems(#""damp""#).count == 1)
        #expect(try problems(#""damp""#).allSatisfy { $0.contains("damp") && $0.contains("no atom of the format's conditions") })
        #expect(try problems(#""at:nowhere""#).contains { $0.contains("no place called") && $0.contains("nowhere") })
        #expect(try problems(#""wet", "dark", "storm", "asleep", "aurora""#) == ["start: yields 5 atoms, at most 4"])
    }

    /// A moment had no way to say its window has no text strip, as a `shot` without `--text-right` has none: at
    /// 960 × 600 it always got 720, and the rain kept right of it. `"none"` runs with no edge, as the shot does, so the
    /// rain falls over the whole frame, while a moment that says nothing keeps 720; a word that is neither is refused.
    @Test func aMomentCanSayItHasNoTextEdge() throws {
        let rain = #""at": "2026-10-26T13:00", "weather": "63 4 100""#
        let theme = try themed(#"{"moments": [{"name": "none", \#(rain), "textRight": "none"}, {"name": "plain", \#(rain)}]}"#)
        defer { try? FileManager.default.removeItem(at: theme) }
        // Tiny with the format's weather layer, whose rain keeps right of the text's edge.
        let script = theme.appendingPathComponent("theme.js")
        let source = try String(contentsOf: script, encoding: .utf8)
        try source.replacingOccurrences(
            of: #"  t.layer({name: "man""#,
            with: #"  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});"# + "\n"
                + #"  t.layer({name: "man""#
        ).write(to: script, atomically: true, encoding: .utf8)
        func whole(_ name: String) throws -> Raster {
            let out = FileManager.default.temporaryDirectory.appendingPathComponent("edge-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: out) }
            _ = try Studio.look(scene: theme, moment: name, size: nil, time: 2, zoom: nil, map: false, out: out)
            return try Raster.load(out.appendingPathComponent("whole.png"))
        }
        let noEdge = try whole("none"), edge = try whole("plain")
        let file = try Shot.sceneFile(theme), doc = try Shot.doc(file)
        let none = try Moments.resolve("none", theme: theme, doc: doc)
        let plain = try Moments.resolve("plain", theme: theme, doc: doc)
        try Shot.withRenderer { renderer in
            #expect(try StudioRun(file: file, source: none.source, renderer: renderer).textRight == nil)
            #expect(try StudioRun(file: file, source: plain.source, renderer: renderer).textRight == 720)
            var shot = try ShotOptions.parse(["--at", "2026-10-26T13:00"])
            shot.textRight = nil
            #expect(try StudioRun(file: file, source: .shot(shot), renderer: renderer).textRight == nil)
        }
        #expect(try Moments.costOptions(none).options.textRight == nil)
        #expect(try Moments.costOptions(plain).options.textRight == 720)
        // Left of 720 the rain falls only where there is no edge.
        let left = PixelRect(x: 0, y: 0, w: 700, h: 600)
        #expect(noEdge.cropped(left) != edge.cropped(left))
        #expect(throws: (any Error).self) { try recipe(#""textRight": "wide""#) }
        #expect(try recipe(#""textRight": 640"#).textRight == .at(640))
    }

    private static func fails(_ findings: [Finding]) -> [Finding] { findings.filter { $0.severity == .fail } }

    /// The globe probe's typo: `size` for `sizes` passed `moments --lint` and was never read.
    @Test func aMomentWithAFieldTheReaderDoesNotKnowIsRefusedNamingIt() throws {
        let top = #"{"moments": [{"name": "m", "at": "2026-10-26T13:00", "size": "full"}]}"#
        let error = #expect(throws: MomentsError.self) { try Moments.load(theme: themed(top)) }
        let said = error?.message ?? ""
        #expect(said.hasPrefix("moments.json: the moment m has no field \"size\""), "\(said)")
        #expect(said.contains("sizes"), "its fields are listed: \(said)")
        let inStep = #"{"moments": [{"name": "m", "at": "2026-10-26T13:00", "steps": [{"at": 1, "do": "signal done", "when2": 3}]}]}"#
        let nested = #expect(throws: MomentsError.self) { try Moments.load(theme: themed(inStep)) }
        #expect(nested?.message.contains("\"when2\" in steps[0]") == true, "\(nested?.message ?? "")")
        let inRegion = #"{"moments": [{"name": "m", "at": "2026-10-26T13:00", "watch": {"from": 0, "to": 2, "regions": [{"item": "x", "marginn": 3}]}}]}"#
        #expect(throws: MomentsError.self) { try Moments.load(theme: themed(inRegion)) }
    }

    /// A guard: a file that no longer reads would be found here, not by the person who opens the theme.
    @Test func everyMomentsFileInThemesAndSamplesStillReads() throws {
        var read = 0
        for top in ["Themes", "Samples"] {
            let folder = repo.appendingPathComponent(top)
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() {
                let file = folder.appendingPathComponent(name).appendingPathComponent(Moments.fileName)
                guard FileManager.default.fileExists(atPath: file.path) else { continue }
                do { _ = try Moments.load(file: file) } catch { Issue.record("\(top)/\(name): \(error)") }
                read += 1
            }
        }
        #expect(read > 0)
    }

    @Test func aStrangersFileReadLenientlyGivesTheUnknownFieldAsANote() throws {
        let top = #"{"moments": [{"name": "m", "at": "2026-10-26T13:00", "size": "full"}]}"#
        let file = try themed(top).appendingPathComponent(Moments.fileName)
        let read = try Moments.leniently { try Moments.read(file: file) }
        #expect(read.moments.map(\.name) == ["m"])
        #expect(read.notes.count == 1 && read.notes[0].contains("has no field \"size\""), "\(read.notes)")
    }

    /// The man's themes have no satellites to put in a moment's world: a format-1 moment that asks for the station is
    /// refused by name, not run without it.
    @Test func aFormatOneMomentWithTheStationIsRefused() throws {
        let doc = try Shot.doc(tiny.file)
        let found = Moments.problems(try recipe(#""at": "2026-10-26T22:00", "iss": true"#), doc: doc)
        #expect(found.contains { $0.hasPrefix("iss: ") }, "\(found)")
    }

    @Test func aScenesMomentWithANumberOrFireStepIsRefused() throws {
        let tinyDoc = try TempTheme().bake().doc
        // The man's themes read no sessions, plan or limit either.
        for word in ["number waited 30", "fire meteor", "count steps 5", "limit 45"] {
            let moment = try recipe(#""at": "2026-10-26T13:00", "steps": [{"at": 1, "do": "\#(word)"}]"#)
            let problems = Moments.problems(moment, doc: tinyDoc)
            #expect(problems.contains { $0.contains("glyph theme's word") }, "\(word): \(problems)")
        }
    }
}
