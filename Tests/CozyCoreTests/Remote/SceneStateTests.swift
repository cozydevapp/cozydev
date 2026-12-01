import Foundation
import Testing
@testable import CozyCore

/// A state with him standing at a place, by day, built by the memberwise inits.
private func state(place: String?, pose: String = "stand", hidden: Bool = false, leaving: Bool = false,
                   own: String? = nil, flags: [String] = ["day"]) -> SceneState {
    let man = ManState(x: 700, feetRow: 250, pose: pose, frame: 0, facingRight: true, hidden: hidden, leaving: leaving,
                       place: place, moment: nil, lift: 0, routine: nil, script: nil, own: own, light: "off",
                       shown: [], smalls: 0, gardenUp: 0)
    return SceneState(date: Date(timeIntervalSince1970: 1_800_000_000), flags: flags, events: [], wind: 3, man: man,
                      klump: nil, signals: SignalsState(waiting: "none", waited: nil, tenths: nil, commits: 0,
                      worked: nil, agents: 0, compacting: false, tool: "none"), weather: nil, place: Astro.stockholm)
}

/// A state with him standing in sight, carrying the theme's thing called `carries`, or nothing.
private func state(carries: String?) -> SceneState {
    var scene = state(place: "fill", pose: "hold")
    scene.man?.carries = carries
    return scene
}

/// What the scene's state says, and the atoms it answers.
@Suite struct SceneStateTests {
    /// An app built before ways says nothing of them, and the studio still reads its man: off a way, not inside.
    @Test func aManWithoutTheWaysFieldsReadsAsOffAWay() throws {
        let old = state(place: "rod").man
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        for key in ["onWay", "wayPlace", "inside", "door"] { json[key] = nil }
        let man = try JSONDecoder().decode(ManState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(man == old)
        #expect(!man.onWay && man.wayPlace == nil && !man.inside && man.door == nil)
    }

    /// `aloft:<n>` counts the things an alarm's script let go, of every item together, as the director says them; a
    /// state from an app built before the count holds neither `aloft:0` nor any other.
    @Test func theStateCountsWhatIsAloft() throws {
        typealias Script = DirectorAlarmScriptTests
        var rig = DirectorTests.Rig(Script.doc())
        _ = rig.at(5)
        rig.ask(.asking)
        let t0 = Script.arrive(&rig)
        let one = rig.at(t0 + 8.5)
        let two = rig.at(t0 + 18.5)
        #expect(two.aloft["risen"]?.count == 2)
        func scene(_ output: DirectorOutput) -> SceneState {
            var scene = state(place: nil)
            scene.man = ManState(output)
            return scene
        }
        let aloft = scene(two)
        #expect(aloft.holds(["aloft:2"]) == true)
        #expect(aloft.holds(["aloft:1"]) == false)
        #expect(aloft.holds(["not-aloft:1", "aloft:02"]) == true)
        #expect(aloft.holds(["aloft:100", "aloft:-1", "aloft:x", "aloft:"]) == nil)
        #expect(scene(one).holds(["aloft:1", "not-aloft:2"]) == true)

        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(aloft.man)) as! [String: Any]
        json["aloft"] = nil
        var old = aloft
        old.man = try JSONDecoder().decode(ManState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.man?.aloft == nil)
        #expect(old.holds(["aloft:0"]) == false && old.holds(["aloft:2"]) == false)
    }

    /// Lagoon's Task 4: a carried thing had no field in his state, so a handover's test found its tick by the pose.
    @Test func hisStateSaysWhatHeCarriesAndReadsItBack() throws {
        var man = try #require(state(place: "fill", pose: "hold").man)
        man.carries = "bucket"
        let made = ManState(
            x: man.x, feetRow: man.feetRow, pose: man.pose, frame: man.frame, facingRight: man.facingRight,
            hidden: man.hidden, leaving: man.leaving, place: man.place, moment: man.moment, lift: man.lift,
            routine: man.routine, script: man.script, own: man.own, light: man.light, shown: man.shown, smalls: man.smalls,
            gardenUp: man.gardenUp, carries: "bucket")
        #expect(made == man)
        let read = try JSONDecoder().decode(ManState.self, from: JSONEncoder().encode(man))
        #expect(read == man && read.carries == "bucket")
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(man)) as! [String: Any]
        json["carries"] = nil
        let old = try JSONDecoder().decode(ManState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.carries == nil)
    }

    /// `carries:<name>` holds while the director lays that thing in his hands, and `not-carries:` while he holds
    /// nothing or another; before his first frame he carries nothing.
    @Test func carriesHoldsWhileHeCarriesItAndNotAfter() throws {
        #expect(state(carries: "bucket").holds(["carries:bucket"]) == true)
        #expect(state(carries: "bucket").holds(["carries:net"]) == false)
        #expect(state(carries: "bucket").holds(["not-carries:net"]) == true)
        #expect(state(carries: nil).holds(["not-carries:bucket"]) == true)
        #expect(state(carries: nil).holds(["carries:bucket"]) == false)
        var empty = state(carries: nil)
        empty.man = nil
        #expect(empty.holds(["carries:bucket"]) == false)
        #expect(!SceneState.readable("carries:"))
    }

    /// What He Carries: the thing the alarm found in his hands stands on the ground, and `down:<thing>` holds there
    /// while `carries:` does not; in his hands before the question and again once he has fetched it, the reverse. The
    /// state says the thing and where it stands, and a state from an app built before it says nothing is down.
    @Test func aThingSetDownHoldsItsAtomUntilHeHasItAgain() throws {
        typealias SetDown = DirectorSetDownTests
        var r = try SetDown.askedMidWalk(SetDown.doc())
        let setDown = SetDown.run(&r, to: r.t + 20) { $0.down != nil }
        let down = try #require(setDown.last)
        let spot = try #require(down.down)
        r.ask(.none)
        let fetched = SetDown.run(&r, to: r.t + 60) { $0.carried?.id == "box" }
        let again = try #require(fetched.last)
        func scene(_ output: DirectorOutput) -> SceneState {
            var scene = state(place: nil)
            scene.man = ManState(output)
            return scene
        }
        #expect(scene(down).holds(["down:box", "not-carries:box"]) == true)
        #expect(scene(down).holds(["down:net"]) == false)
        #expect(scene(down).man?.down == ManState.Down(thing: "box", x: spot.x, feetRow: spot.feetRow))
        #expect(scene(again).holds(["carries:box", "not-down:box"]) == true)
        #expect(scene(again).man?.down == nil)
        #expect(!SceneState.readable("down:"))

        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(scene(down).man)) as! [String: Any]
        json["down"] = nil
        json["between"] = nil
        var old = scene(down)
        old.man = try JSONDecoder().decode(ManState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.man?.down == nil && old.man?.between == nil)
        #expect(old.holds(["down:box"]) == false)
    }

    @Test func theAtomsReadTheState() {
        let stands = state(place: "rod")
        #expect(stands.holds(["at:rod"]) == true)
        #expect(stands.holds(["at:rod", "pose:stand", "day"]) == true)
        #expect(stands.holds(["not-at:lamp", "not-lit", "not-hidden"]) == true)
        #expect(stands.holds(["at:lamp"]) == false)
        #expect(stands.holds(["script:catch"]) == false)
        #expect(stands.holds(["nonsense"]) == nil)
        let inside = state(place: "door", hidden: true)
        #expect(inside.holds(["at:door"]) == false)
        #expect(inside.holds(["by:door", "hidden"]) == true)
    }

    @Test func atHisTeaHeIsByThePlaceNotAtIt() {
        let sits = state(place: "tea", pose: "sit", leaving: true, own: "tea")
        #expect(sits.holds(["at:tea"]) == false)
        #expect(sits.holds(["by:tea", "pose:sit", "own:tea"]) == true)
    }

    /// "pouring" follows his frame as `ManPose.holdsThePot` does, only while he is in sight, whatever the flags say.
    @Test func pouringIsTheFramesWithThePotInHisHand() {
        for frame in 0..<4 {
            var pours = state(place: "tea", pose: "pour", own: "tea")
            pours.man?.frame = frame
            let holds = ManPose.pour.holdsThePot(frame: frame)
            #expect(pours.holds(["pouring"]) == holds, "frame \(frame)")
            #expect(pours.holds(["not-pouring"]) == !holds, "frame \(frame)")
            pours.man?.hidden = true
            #expect(pours.holds(["pouring"]) == false, "hidden, frame \(frame)")
        }
        #expect(ManPose.pour.holdsThePot(frame: 1) && !ManPose.pour.holdsThePot(frame: 0))
        var sips = state(place: "tea", pose: "sip", own: "tea")
        sips.man?.frame = 1
        #expect(sips.holds(["pouring"]) == false)
        #expect(state(place: "tea", flags: ["day", "pouring"]).holds(["pouring"]) == false)
        var empty = state(place: nil)
        empty.man = nil
        #expect(empty.holds(["pouring"]) == false)
    }

    @Test func beforeTheFirstFrameNothingHoldsAboutHim() {
        var empty = state(place: nil)
        empty.man = nil
        #expect(empty.holds(["at:tea"]) == false)
        #expect(empty.holds(["not-at:tea", "day"]) == true)
        #expect(empty.holds(["pose:sit"]) == false)
    }

    @Test func theAtomsNameTheirPlaces() {
        #expect(SceneState.places(in: ["at:tea", "not-by:lamp", "lit", "pose:sit"]) == ["tea", "lamp"])
        #expect(SceneState.readable("windAtLeast:9") && SceneState.readable("not-own:tea") && !SceneState.readable("at:"))
    }

    @Test func anEventThatIsUpIsAnAtom() {
        var gusty = state(place: "rod")
        gusty.events = ["gust-14"]
        #expect(gusty.holds(["event:gust-14"]) == true)
        #expect(gusty.holds(["event:kite"]) == false && gusty.holds(["not-event:kite"]) == true)
        #expect(SceneState.readable("event:gust-14") && !SceneState.readable("event:"))
    }

    @Test func theStateOfTheAppIsOneLineAndReadsBack() throws {
        let app = AppState(seconds: 12.5, day: Date(timeIntervalSince1970: 1_800_000_000), level: "1pt", guards: "1pt",
                           caption: "staged: tea", doc: "bundled", reloads: 0,
                           windows: [AppState.WindowState(number: 1, width: 960, height: 600, textRight: 720, motion: "moving",
                                                 scene: state(place: "rod"))])
        let line = try app.line()
        #expect(!line.contains("\n"))
        #expect(try AppState.read(line) == app)
    }

    /// `state` says which catalogue theme is shown, and a line from a build that does not say reads as none.
    @Test func theStateSaysWhichThemeIsShown() throws {
        var app = AppState(seconds: 1, day: Date(timeIntervalSince1970: 1_800_000_000), level: "1pt", guards: "1pt",
                           caption: nil, doc: "bundled", reloads: 0, windows: [])
        app.theme = "lagoon"
        let line = try app.line()
        #expect(try AppState.read(line).theme == "lagoon")
        let older = line.replacingOccurrences(of: #","theme":"lagoon""#, with: "")
        #expect(older != line)
        #expect(try AppState.read(older).theme == nil)
    }

    /// `state` says when the theme shown is the user's own, and a line from a build that does not say reads as
    /// not saying.
    @Test func theStateSaysWhenTheThemeIsTheUsersOwn() throws {
        var app = AppState(seconds: 1, day: Date(timeIntervalSince1970: 1_800_000_000), level: "1pt", guards: "1pt",
                           caption: nil, doc: "bundled", reloads: 0, windows: [])
        app.theme = "skogen"
        app.own = true
        let line = try app.line()
        let read = try AppState.read(line)
        #expect(read.theme == "skogen")
        #expect(read.own == true)
        let older = line.replacingOccurrences(of: #","own":true"#, with: "")
        #expect(older != line)
        #expect(try AppState.read(older).own == nil)
    }

    /// A wind that is not a number (a feed's or a doc's) is written as a word JSON can hold, and read back.
    @Test func aNonFiniteWindIsWrittenAndReadBack() throws {
        var scene = state(place: "rod")
        scene.wind = .infinity
        scene.weather = WeatherState(code: 95, wind: -.infinity, cloudiness: 95, kp: .nan)
        let app = AppState(seconds: 1, day: Date(timeIntervalSince1970: 1_800_000_000), level: "1pt", guards: "1pt",
                           caption: nil, doc: "bundled", reloads: 0,
                           windows: [AppState.WindowState(number: 1, width: 960, height: 600, textRight: nil,
                                                          motion: "moving", scene: scene)])
        let line = try app.line()
        #expect(line.contains("\"wind\":\"inf\"") && line.contains("\"wind\":\"-inf\"") && line.contains("\"kp\":\"nan\""))
        let read = try AppState.read(line)
        let back = try #require(read.windows.first?.scene)
        #expect(back.wind == .infinity)
        #expect(back.weather?.wind == -.infinity)
        #expect(back.weather?.kp?.isNaN == true)
    }

    @Test func aNameIsPrintedRawOnlyWhenItIsPlain() {
        #expect(Printable.name("plankFoot") == "plankFoot")
        #expect(Printable.name("gust-9") == "gust-9")
        #expect(Printable.name("a b") == "\"a\\u{20}b\"")
        #expect(Printable.name(String(repeating: "a", count: 65)).hasPrefix("\""))
        #expect(Printable.quoted("say \"hi\"\n") == "\"say \\u{22}hi\\u{22}\\u{a}\"")
    }
}
