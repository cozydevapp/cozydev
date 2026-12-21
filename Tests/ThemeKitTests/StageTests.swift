import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// An app in a script: the scene's seconds move with `wait`, and `scene(seconds, lines)` says what the judged
/// window's scene is, given what has been sent.
final class FakeApp: StageTransport {
    var seconds = 0.0
    var sent: [String] = []
    var windows = 1
    /// What carries each window, by its place in `windows`; nil says nothing, as an older build does.
    var kinds: [String]? = nil
    var motion = "moving"
    /// The windows' size in points.
    var width = 960, height = 600
    /// The saving mode the state names; nil for a build that does not say.
    var saving: String?
    var knowsState = true
    var reloads = 0
    /// The scene file's sha-256 as the app names it in `state`; nil for an older build.
    var digest: String? = "aa"
    /// Set by `pause` and cleared by `play`: the scene's seconds stand still while it is.
    var paused = false
    /// False for a window that has drawn no frame, so its state has no scene.
    var drawn = true
    /// Called after each wait, to change the app in the middle of a play.
    var afterWait: ((FakeApp) -> Void)?
    var scene: (Double, [String]) -> SceneState
    /// The scene's second each word was sent at, in order.
    var sentAt: [(word: String, seconds: Double)] = []
    /// The reply to a word other than state; nil answers "ok".
    var reply: ((String) -> String?)?
    /// Called as each word other than state arrives, before it is answered.
    var onWord: ((String) -> Void)?
    init(scene: @escaping (Double, [String]) -> SceneState) { self.scene = scene }

    func secondsWhenSent(_ word: String) -> [Double] { sentAt.filter { $0.word == word }.map(\.seconds) }
    func wait(_ s: Double) {
        if !paused { seconds += s }
        afterWait?(self)
    }

    /// `windows` windows of `width` × `height` with the motion, each showing `scene(seconds, sent)`.
    func appState() throws -> AppState {
        let shown = scene(seconds, sent)
        return AppState(
            seconds: seconds, day: shown.date, level: "1pt", guards: "1pt", caption: nil, doc: "bundled", reloads: reloads,
            windows: (0..<windows).map {
                AppState.WindowState(
                    number: $0 + 1, width: width, height: height,
                    textRight: (kinds?[$0] ?? "terminal") == "terminal" ? 720 : nil, motion: motion,
                    scene: drawn ? shown : nil, kind: kinds?[$0])
            }, digest: digest, saving: saving)
    }

    func send(_ line: String) throws -> String {
        if line == "state" { return knowsState ? "ok " + (try appState().line()) : "error: no command called state" }
        onWord?(line)
        sent.append(line)
        sentAt.append((line, seconds))
        if line == "restart" { seconds = 0 }
        if line == "pause" { paused = true }
        if line == "play" { paused = false }
        // A word that changes the scene is answered with the second it was taken at, as the app answers it.
        return reply?(line) ?? (["reset", "restart", "pause", "play"].contains(line) ? "ok" : RemoteReply.taken("ok", at: seconds, afterTick: Int(seconds * 24)))
    }
}

extension StageOptions {
    /// The options of a play on a Mac someone touched a moment ago, so no test hangs on how long this Mac has been
    /// left alone.
    static var touched: StageOptions {
        var options = StageOptions()
        options.idle = { 1 }
        return options
    }
}

/// `Stage`: the app staged in a moment through a transport, judged on its states, and what it shows saved as a recipe.
@Suite struct StageTests {
    static func tea() throws -> Moment {
        try #require(try Moments.load(theme: themed(MomentsTests.teaThenAsking)).first)
    }

    static let spots: (Int, Int) -> [String: ManSpot] = { _, _ in
        ["tea": ManSpot(x: 700, feetRow: 200), "lamp": ManSpot(x: 720, feetRow: 120)]
    }

    /// 2026-10-26T13:00 in Stockholm, the recipe's day at its second 0.
    static let noon = ShotOptions.date("2026-10-26T13:00", in: ShotOptions.stockholmZone)!

    /// He sits at the tea from 12 s (at its spot, leaving, in his own script), and stands lit at the lamp from
    /// 9 s after he is asked.
    static func sitsThenRuns(_ seconds: Double, _ sent: [String]) -> SceneState {
        let asked = sent.contains("signal asking")
        var man = ManState(
            x: 400, feetRow: 210, pose: "walk", frame: 0, facingRight: true, hidden: false, leaving: false, place: nil,
            moment: nil, lift: 0, routine: "day", script: nil, own: nil, light: "off", shown: [], smalls: 0, gardenUp: 0)
        var flags = ["day"]
        // He is asked as he sits down, at 12 s, so he stands at the lamp from 21 s.
        if asked && seconds >= 21 {
            (man.x, man.feetRow, man.place, man.pose, man.light) = (720, 120, "lamp", "stand", "asking")
            flags.append("lit")
        } else if seconds >= 12 {
            (man.x, man.feetRow, man.place, man.pose, man.leaving, man.own) = (700, 200, "tea", "sit", true, "tea")
            man.routine = nil
        }
        let signals = SignalsState(
            waiting: asked ? "asking" : "none", waited: nil, tenths: nil, commits: 0, worked: nil, agents: 0,
            compacting: false, tool: "none")
        return SceneState(
            date: noon.addingTimeInterval(seconds), flags: flags.sorted(), events: [], wind: 3, man: man,
            klump: nil, signals: signals, weather: WeatherState(code: 0, wind: 3, cloudiness: 30, kp: nil),
            place: Place(name: "", latitude: 59.3293, longitude: 18.0686))
    }

    @Test func aMomentIsSentInItsOrder() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        #expect(Array(app.sent.prefix(7)) == [
            "reset", "at 2026-10-26T13:00:00+01:00", "weather 0 3 30", "place 59.3293,18.0686", "restart",
            "caption staged: tea-then-asking · forced: work 4 · signal asking", "work 4",
        ])
        #expect(app.sent.last == "signal asking")
        let first = try #require(record.applied[0]), asked = try #require(record.applied[1])
        #expect(first > 0 && first <= 0.2)                  // after the first state with seconds over 0
        #expect(asked >= 12 && asked < 12.2)
        #expect(record.gaveUp.isEmpty && record.expectations.map(\.holds) == [true, true])
        #expect(record.window == "window 1: 960 × 600 pt, the moment's 960 × 600" && record.size == [960, 600])
        #expect(record.notes.isEmpty && !record.guiding)
        #expect(record.route.map(\.place) == ["tea", "lamp"])
    }

    @Test func aStepThatNeverComesGivesUpAndThePlayEnds() throws {
        let app = FakeApp { _, _ in Self.sitsThenRuns(0, []) }          // he never sits
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        #expect(record.gaveUp == [1] && record.applied[1] == nil)
        #expect(record.expectations.map(\.holds) == [false, false])
        #expect(!app.sent.contains("signal asking"))
        #expect(app.seconds <= Expectations.seconds(try Self.tea()) + 1)
    }

    /// The app is polled, not ticked: an `at` is judged on the first poll at or after its second. He sits from 12 s,
    /// so an `at` just past it holds on the next poll, and one just before it is judged on the poll before he sat.
    @Test func anAtIsJudgedOnTheAppsFirstSampleAfterIt() throws {
        var moment = try Self.tea()
        moment.expect = [Moment.Expectation(at: 12.05, holds: ["by:tea"]), Moment.Expectation(at: 11.85, holds: ["by:tea"])]
        let record = try Stage.play(moment, transport: FakeApp(scene: Self.sitsThenRuns), options: StageOptions.touched, spots: Self.spots)
        #expect(record.expectations.map(\.holds) == [true, false])
        let held = try #require(record.expectations[0].seconds)
        #expect(held >= 12.05 && held < 12.05 + StageOptions.touched.poll)
        #expect(record.expectations[1].detail.contains("he was on his way"))
    }

    /// A `when` watches the scene react to the step before it: the state sampled on the poll that sent that step is
    /// from before it, so the `when` is not judged on it. Here he sits at the tea only until `work 4` is sent.
    @Test func aWhenIsNotJudgedOnTheStateItsPredecessorWasSentOn() throws {
        let app = FakeApp { _, sent in
            sent.contains("work 4") ? Self.sitsThenRuns(0, []) : Self.sitsThenRuns(12, [])
        }
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        #expect(record.applied[0] != nil && record.applied[1] == nil && record.gaveUp == [1])
        #expect(!app.sent.contains("signal asking"))
    }

    @Test func anAppThatCannotBeStagedIsToldApartAndNothingIsSent() throws {
        func refused(_ change: (FakeApp) -> Void) throws -> (String?, [String]) {
            let app = FakeApp(scene: Self.sitsThenRuns)
            change(app)
            let error = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots) }
            return (error?.message, app.sent)
        }
        // A hidden window is asked to the front once; one that stays hidden is refused before the play's first word.
        let hidden = try refused { $0.motion = "hidden" }
        #expect(hidden.0 == "window 1 draws nothing (hidden, or the screen is locked): bring it to the front and unlock" && hidden.1 == ["front"])
        let none = try refused { $0.windows = 0 }
        #expect(none.0 == "cozydev has no window" && none.1.isEmpty)
        let old = try refused { $0.knowsState = false }
        #expect(old.0 == "this cozydev does not answer state: it is an older build" && old.1.isEmpty)
    }

    /// The tool's run of a staging is given each step at the second the app was sent it, so what it draws at a tick
    /// is what the app was given by then; a step never sent is left out.
    @Test func theToolRunsWhatTheAppWasSentWhenItWasSent() throws {
        var moment = Moment(name: "m", at: "2026-10-26T13:00")
        moment.steps = [Moment.Step(when: ["by:tea"], within: 20, do: "work 4"), Moment.Step(at: 3, do: "signal asking")]
        let aligned = Stage.aligned(moment, applied: [4.2, nil])
        #expect(aligned.steps == [Moment.Step(at: 101 / 24, do: "work 4")])      // the first frame after 4.2 s
        #expect(aligned.at == moment.at && aligned.name == moment.name)
    }

    /// The app makes each frame about a link period before its second, so a word it takes is first seen by the
    /// frame after the one it had already made. In tea-then-asking `signal asking` was taken at 14.74 s with tick 354
    /// already made: the tool put it on 354, the app's man acted on 355, and three shots of four were out.
    @Test func aStepLandsOnTheTickAfterTheFrameTheAppHadMade() throws {
        let moment = Moment(name: "m", steps: [Moment.Step(at: 0, do: "signal asking")])
        #expect(Stage.aligned(moment, applied: [14.74], afterTicks: [354]).steps?.first?.at == 355.0 / 24)
        // An older app names no tick: the first tick after the second it took the word at.
        #expect(Stage.aligned(moment, applied: [14.74], afterTicks: [nil]).steps?.first?.at == 354.0 / 24)
    }

    /// The tool aligns to the second the app says it took the word at, not to the state read before it.
    @Test func theAppliedSecondIsTheOneTheAppTookTheWordAt() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        app.reply = { word in
            word == "work 4" ? RemoteReply.taken("ok work 4", at: app.seconds + 0.045, afterTick: 7) : nil
        }
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        let sentAt = try #require(app.secondsWhenSent("work 4").first)
        #expect(abs(try #require(record.applied[0]) - (sentAt + 0.045)) < 0.0001)
        #expect(record.afterTicks[0] == 7)
        // An older app's reply has no second: the state's is kept, and it is said.
        let old = FakeApp(scene: Self.sitsThenRuns)
        old.reply = { _ in "ok" }
        let kept = try Stage.play(try Self.tea(), transport: old, options: StageOptions.touched, spots: Self.spots)
        #expect(kept.applied[0] == old.secondsWhenSent("work 4").first)
        #expect(kept.notes.contains { $0.contains("does not say when it took") } && kept.afterTicks[0] == nil)
    }

    @Test func aShotIsAskedOnceAtItsSecond() throws {
        var options = StageOptions.touched; options.shots = [2, 6]
        let app = FakeApp(scene: Self.sitsThenRuns)
        var captures = 0
        app.reply = { word in
            guard word == "frames 3" else { return nil }
            captures += 1
            return "ok frames 3 into /s/frames/\(captures)"
        }
        let record = try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots)
        #expect(app.sent.filter { $0 == "frames 3" }.count == 2 && record.shots.map(\.asked) == [2, 6])
        #expect(record.shots.map(\.folder) == ["/s/frames/1", "/s/frames/2"])
        let when = app.secondsWhenSent("frames 3")
        #expect(when[0] >= 2 && when[0] < 2.2 && when[1] >= 6 && when[1] < 6.2)
    }

    /// `reset` ends a running capture in the app, so a play asked to end with a shot near its close lets the capture
    /// finish first (found in the branch's review: a shot on the play's last poll came back empty).
    @Test func aPlayEndedWithResetLetsItsLastShotFinishFirst() throws {
        let folder = try Self.appFolder()
        let capture = folder.url.appendingPathComponent("frames/1")
        try FileManager.default.createDirectory(at: capture, withIntermediateDirectories: true)
        var options = StageOptions.touched; options.shots = [6]; options.end = true; options.app = folder
        let app = FakeApp(scene: Self.sitsThenRuns)
        app.reply = { word in word == "frames 3" ? "ok frames 3 into \(capture.path)" : nil }
        // The capture ends only once the play has ended: on a wait with no word, `state` included, since the last
        // one, as while the play runs it looks at the app after every wait.
        let counted = Counted(app)
        var wordsAtLastWait = -1, ended = false
        app.afterWait = { _ in
            if !ended, counted.words == wordsAtLastWait {
                FileManager.default.createFile(atPath: capture.appendingPathComponent("done").path, contents: nil)
                ended = true
            }
            wordsAtLastWait = counted.words
        }
        _ = try Stage.play(try Self.tea(), transport: counted, options: options, spots: Self.spots)
        #expect(app.sent.last == "reset" && counted.endedBeforeReset == true)
    }

    /// Shots the app cannot keep or the tool cannot name apart are refused before a word is sent.
    @Test func shotsTheAppCannotKeepAreRefusedBeforeAWord() throws {
        func refusal(_ change: (inout StageOptions, FakeApp) -> Void) throws -> String? {
            var options = StageOptions.touched
            let app = FakeApp(scene: Self.sitsThenRuns)
            change(&options, app)
            let error = #expect(throws: StageError.self) {
                try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots)
            }
            #expect(app.sent.allSatisfy { $0 == "state" })
            return error?.message
        }
        #expect(try refusal { o, _ in o.shots = [4, 4] }?.contains("twice") == true)
        #expect(try refusal { o, _ in o.shots = (1...(CapturedFrame.kept + 1)).map(Double.init) }?.contains("keeps") == true)
    }

    /// A play judged on a surface (a scene outside the terminal) keeps its shots of that surface, by its number, and
    /// neither raises nor sizes it: `front` and `size` act on the terminal's windows, and the surface keeps its shape.
    @Test func aPlayOnASurfaceKeepsThatSurfacesFramesAndLeavesItsSize() throws {
        var options = StageOptions.touched
        options.window = .kind(.panel)
        options.shots = [4]
        let app = FakeApp(scene: Self.sitsThenRuns)
        (app.windows, app.kinds, app.width, app.height) = (2, ["terminal", "panel"], 320, 876)
        app.reply = { $0.hasPrefix("frames") ? "ok frames 3 into /s/frames/1" : nil }
        let record = try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots)
        #expect(app.sent.contains("frames \(Stage.shotFrames) 2"))
        #expect(!app.sent.contains { $0.hasPrefix("size") || $0 == "front" })
        #expect(record.isSurface && record.window.contains("panel"))
        let missing = #expect(throws: StageError.self) {
            var none = options
            none.window = .kind(.background)
            _ = try Stage.play(try Self.tea(), transport: FakeApp(scene: Self.sitsThenRuns), options: none, spots: Self.spots)
        }
        #expect(missing?.message.contains("no background") == true)
    }

    /// A shot that cannot be compared (seen on the desktop background, whose tool picture the app was not baked for and
    /// whose differing region was too large to pair) is that shot's line saying what failed, and the play fails; the
    /// expectations already judged stay in the answer.
    @Test func aShotThatCannotBeComparedDoesNotDropTheExpectationsAlreadyJudged() throws {
        let record = StageRecord(
            sent: ["reset"], applied: [2], gaveUp: [], unsent: [],
            expectations: [ExpectationResult(index: 0, holds: true, seconds: 2.5, detail: "\"asking\" within 1 s")],
            window: "window 2 (background)", size: [1512, 982], notes: [], route: [], doc: "bundled", held: [],
            textRight: nil, afterTicks: [48], shots: [StageShot(asked: 2, folder: "/s/frames/1")])
        let output = try GlyphStudio.staged(
            record: record, moment: try Self.tea(), lines: ["expect[0] holds: \"asking\" within 1 s"], notes: [],
            shots: [2], end: true
        ) { _ in throw StudioError("two 1351 × 1964 regions fit 2000 px neither side by side nor one above the other") }
        #expect(output.text.contains("expect[0] holds"))
        let shotLine = output.text.split(separator: "\n").first { $0.hasPrefix("shot 2 s:") }.map(String.init) ?? ""
        #expect(shotLine.contains("could not be compared") && shotLine.contains("neither side by side"))
        #expect(output.exit == 1)
    }

    @Test func aShotThatWasNeverComparedFailsThePlayItsExpectationsHeld() throws {
        // The app's picture and the tool's came out at two sizes: nothing was judged, so the play cannot pass.
        let record = StageRecord(
            sent: ["reset"], applied: [2], gaveUp: [], unsent: [],
            expectations: [ExpectationResult(index: 0, holds: true, seconds: 2.5, detail: "\"asking\" within 1 s")],
            window: "window 2 (panel)", size: [320, 876], notes: [], route: [], doc: "bundled", held: [],
            textRight: nil, afterTicks: [48], shots: [StageShot(asked: 2, folder: "/s/frames/1")])
        let output = try GlyphStudio.staged(
            record: record, moment: try Self.tea(), lines: ["expect[0] holds: \"asking\" within 1 s"], notes: [],
            shots: [2], end: true
        ) { shot in
            let line = "shot 2 s: the app's picture is 640 × 1752 px and the tool's 480 × 1314: not compared"
            return (Studio.ShotVerdict(asked: shot.asked, folder: shot.folder, nothingNew: false, line: line), [])
        }
        #expect(output.text.contains("not compared"))
        #expect(output.exit == 1)
    }

    /// In a window drawn seldom (the alarm, a still window) three frames can take longer than the gap to the next
    /// shot: the app refuses a capture while one runs, and the shot is asked again on the next poll. Seen in Lighthouse's
    /// alarm, where the play stopped at its second shot.
    @Test func aShotAskedWhileACaptureRunsIsAskedAgain() throws {
        var options = StageOptions.touched; options.shots = [2, 3]
        let app = FakeApp(scene: Self.sitsThenRuns)
        var captures = 0, busyUntil = 0.0
        app.reply = { word in
            guard word == "frames 3" else { return nil }
            if app.seconds < busyUntil { return "error: a capture is running: 1 of 3 taken" }
            captures += 1
            busyUntil = app.seconds + 1.5
            return "ok frames 3 into /s/frames/\(captures)"
        }
        let record = try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots)
        #expect(record.shots.map(\.asked) == [2, 3] && record.shots.map(\.folder) == ["/s/frames/1", "/s/frames/2"])
        #expect(app.secondsWhenSent("frames 3").last! >= 3.5)
    }

    /// A reload of the scene file puts a fresh scene in under the steps: it is said, never judged.
    @Test func aReloadStopsThePlay() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        app.afterWait = { if $0.seconds >= 5 { $0.reloads = 1 } }
        let error = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots) }
        #expect(error?.message.hasPrefix("cozydev reloaded its scene file 5") == true)
        #expect(error?.message.hasSuffix("stage it again") == true)
    }

    @Test func aSceneTheAppDoesNotShowIsRefusedBeforeAWordIsSent() throws {
        var options = StageOptions.touched; options.digest = "bb"
        let app = FakeApp(scene: Self.sitsThenRuns); app.digest = "aa"
        let error = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots) }
        #expect(error?.message.contains("app start") == true && app.sent.allSatisfy { $0 == "state" })
        app.digest = nil
        let old = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots) }
        #expect(old?.message.contains("older build") == true)
    }

    /// A Mac nobody has touched for longer than the app's limit holds the scene still, and the play would judge a
    /// frozen scene (Sea Railway's end stop): it is refused before a word is sent, unless the recipe sets a motion of
    /// its own or `anyway` plays it as guiding.
    @Test func aMacLeftAloneIsRefusedBeforeAWordIsSent() throws {
        let away = MotionPolicy.awayInFull + 100
        var options = StageOptions.touched; options.idle = { away }
        let app = FakeApp(scene: Self.sitsThenRuns)
        let error = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots) }
        #expect(error?.message.contains("untouched for \(Int(away / 60)) min") == true)
        #expect(app.sent.isEmpty)
        var full = try Self.tea(); full.motion = "full"
        let held = try Stage.play(full, transport: FakeApp(scene: Self.sitsThenRuns), options: options, spots: Self.spots)
        #expect(held.expectations.map(\.holds) == [true, true] && !held.guiding)
        options.anyway = true
        let guided = try Stage.play(try Self.tea(), transport: FakeApp(scene: Self.sitsThenRuns), options: options, spots: Self.spots)
        #expect(guided.guiding && guided.notes.contains { $0.contains("untouched for \(Int(away / 60)) min") })
    }

    /// A play that starts before the limit but would end after it freezes midway and is judged on a still scene: it is
    /// refused too, with how far in the scene would stop. One that ends in time is played.
    @Test func aPlayThatWouldOutlastTheMacsIdleLimitIsRefused() throws {
        let moment = try Self.tea()
        let length = Expectations.seconds(moment)
        var options = StageOptions.touched; options.idle = { MotionPolicy.awayInFull - length / 2 }
        let app = FakeApp(scene: Self.sitsThenRuns)
        let error = #expect(throws: StageError.self) { try Stage.play(moment, transport: app, options: options, spots: Self.spots) }
        #expect(error?.message.contains("would stand still") == true && app.sent.isEmpty)
        options.idle = { MotionPolicy.awayInFull - length * 2 }
        let played = try Stage.play(moment, transport: FakeApp(scene: Self.sitsThenRuns), options: options, spots: Self.spots)
        #expect(played.expectations.map(\.holds) == [true, true] && !played.guiding)
        // A play longer than the limit itself (a long moment in the saving mode) cannot be helped by a touch before
        // it: on a Mac just touched it is played, not refused.
        var long = moment
        long.watch = Moment.Watch(from: 0, to: MotionPolicy.awayInSaver + 10, regions: nil)
        let saver = FakeApp(scene: Self.sitsThenRuns); saver.saving = "saver"
        let record = try Stage.play(long, transport: saver, options: StageOptions.touched, spots: Self.spots)
        #expect(!record.guiding && record.notes.contains { $0.contains("touch the Mac during it") })
    }

    /// The saving mode stills the scene sooner than full does, and the app's state says which it is in.
    @Test func aSavingAppIsHeldToItsOwnLimit() throws {
        var options = StageOptions.touched; options.idle = { MotionPolicy.awayInSaver + 100 }
        let saver = FakeApp(scene: Self.sitsThenRuns); saver.saving = "saver"
        let error = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: saver, options: options, spots: Self.spots) }
        #expect(error?.message.contains("untouched for") == true && saver.sent.isEmpty)
        let full = FakeApp(scene: Self.sitsThenRuns); full.saving = "full"
        #expect(try Stage.play(try Self.tea(), transport: full, options: options, spots: Self.spots).expectations.map(\.holds) == [true, true])
    }

    /// The friction list's window: hidden behind another app at 757 × 913 while the moment is 960 × 600. The play
    /// brings it front and sizes it before its first word, and says the size it then has.
    @Test func aHiddenWindowOfAnotherSizeIsBroughtFrontAndSizedBeforeThePlay() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        (app.motion, app.width, app.height) = ("hidden", 757, 913)
        app.onWord = { word in
            if word == "front" { app.motion = "moving" }
            if word == "size 960x600" { (app.width, app.height) = (960, 600) }
        }
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        let reset = try #require(app.sent.firstIndex(of: "reset"))
        #expect(Array(app.sent[..<reset]) == ["front", "size 960x600"])
        #expect(record.window == "window 1: 960 × 600 pt, the moment's 960 × 600")
        #expect(record.size == [960, 600] && record.expectations.map(\.holds) == [true, true])
    }

    /// A moment sized for a surface (the panel, a corner, half the screen) is not the terminal's size: the terminal is
    /// left alone, as for full, and staging in the panel is `stage --window panel`.
    @Test func aStagedMomentSizedForASurfaceSendsNoSizeWord() throws {
        for shape in ["panel", "corner", "half"] {
            let app = FakeApp(scene: Self.sitsThenRuns)
            let moment = Moment(name: "m", sizes: [shape])
            let arranged = try Stage.arrange(moment, transport: app, judged: 1, first: try app.appState(), poll: 0.1, glyphs: true)
            #expect(!arranged.words.contains { $0.hasPrefix("size") }, "\(shape): \(arranged.words)")
            #expect(!app.sent.contains { $0.hasPrefix("size") }, "\(shape): \(app.sent)")
        }
    }

    /// A format-1 moment of a surface's shape sizes the terminal to that shape as it did before the panel: the glyph
    /// rule above does not reach the man's themes (Codex, 2026-12-21).
    @Test func aFormatOneMomentOfAShapeStillSizesTheTerminal() throws {
        for shape in ["corner", "half"] {
            let app = FakeApp(scene: Self.sitsThenRuns)
            let moment = Moment(name: "m", sizes: [shape])
            let arranged = try Stage.arrange(moment, transport: app, judged: 1, first: try app.appState(), poll: 0.1)
            #expect(arranged.words.contains { $0.hasPrefix("size ") }, "\(shape): \(arranged.words)")
        }
    }

    /// The remote's `front` activates the app and raises its lowest-numbered window. A judged window of another
    /// number that is still hidden after it is refused, and the refusal says what `front` could not do.
    @Test func aHiddenWindowFrontCannotRaiseIsRefusedWithThatSaid() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        (app.windows, app.motion) = (2, "hidden")
        var options = StageOptions.touched; options.window = .number(2)
        let error = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots) }
        #expect(error?.message.contains("raises only the lowest-numbered window") == true && app.sent == ["front"])
    }

    /// In `saver` only the key window moves, and `front` makes the lowest-numbered one key: for a still window of
    /// another number it would change the screen and help nothing, so it is not sent.
    @Test func frontIsNotSentForAStillSaverWindowItCannotMakeKey() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        (app.windows, app.saving, app.motion) = (2, "saver", "still")
        var options = StageOptions.touched; options.window = .number(2)
        _ = try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots)
        #expect(!app.sent.contains("front"))
    }

    /// In `saver` a window behind another app is held still, not hidden: the play sends `front` for it too, so it is
    /// not judged on a scene held still from the start. A window still held still after it is played with the note,
    /// and a recipe that asks for a still window is not brought front.
    @Test func aSaverWindowHeldStillBehindAnotherAppIsBroughtFront() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        (app.saving, app.motion) = ("saver", "still")
        app.onWord = { if $0 == "front" { app.motion = "moving" } }
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        #expect(app.sent.first == "front" && record.notes.isEmpty && record.expectations.map(\.holds) == [true, true])
        let stays = FakeApp(scene: Self.sitsThenRuns)
        (stays.saving, stays.motion) = ("saver", "still")
        let held = try Stage.play(try Self.tea(), transport: stays, options: StageOptions.touched, spots: Self.spots)
        #expect(stays.sent.first == "front" && held.notes.contains { $0.hasPrefix("window 1 is held still") })
        var still = try Self.tea(); still.motion = "still"
        let asked = FakeApp(scene: Self.sitsThenRuns)
        (asked.saving, asked.motion) = ("saver", "still")
        _ = try Stage.play(still, transport: asked, options: StageOptions.touched, spots: Self.spots)
        #expect(!asked.sent.contains("front"))
    }

    /// Review Focus 5: a window the app cannot size (full screen) is played with the difference said, never as if it
    /// had been sized; a window `front` could not show is refused as before.
    @Test func aWindowThatCannotBeSizedIsSaidAndPlayed() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        (app.width, app.height) = (1512, 945)
        app.reply = { $0.hasPrefix("size ") ? "error: size: the window is full screen" : nil }
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        #expect(app.sent.first == "size 960x600" && app.sent.contains("reset"))
        #expect(record.window.contains("1512 × 945 pt") && record.window.contains("the moment's 960 × 600"))
        #expect(record.window.contains("full screen") && record.size == [1512, 945])
        // Still hidden after `front` (a locked screen answers front with an error, and the same refusal stands).
        for reply in ["ok front (window 1)", "error: front: the screen is locked"] {
            let hidden = FakeApp(scene: Self.sitsThenRuns)
            hidden.motion = "hidden"
            hidden.reply = { $0 == "front" ? reply : nil }
            let error = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: hidden, options: StageOptions.touched, spots: Self.spots) }
            #expect(error?.message.hasPrefix("window 1 draws nothing") == true && hidden.sent == ["front"])
        }
    }

    @Test func aWindowThatStopsDrawingIsHeldAndThePlayGoesOn() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)      // hidden from 5 s for 20 polls, then drawing again
        var hiddenPolls = 0
        app.afterWait = { if $0.seconds >= 5, hiddenPolls < 20 { $0.motion = "hidden"; hiddenPolls += 1 } else { $0.motion = "full" } }
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        let words = record.sent
        let paused = try #require(words.firstIndex(of: "pause")), resumed = try #require(words.firstIndex(of: "play"))
        #expect(paused < resumed)
        #expect(record.held.count == 1 && record.notes.contains { $0.hasPrefix("window 1 stopped drawing at 5") })
        #expect(record.expectations.map(\.holds) == [true, true])
    }

    @Test func aWindowHiddenPastTheLimitEndsThePlay() throws {
        var options = StageOptions.touched; options.holdLimit = 1
        let app = FakeApp(scene: Self.sitsThenRuns); app.afterWait = { if $0.seconds >= 5 { $0.motion = "hidden" } }
        let error = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots) }
        #expect(error?.message.contains("stayed hidden") == true)
    }

    @Test func aFailedPlayIsResetWhenAskedTo() throws {
        var options = StageOptions.touched; options.end = true
        let app = FakeApp(scene: Self.sitsThenRuns); app.afterWait = { if $0.seconds >= 5 { $0.reloads = 1 } }
        let error = #expect(throws: StageError.self) { try Stage.play(try Self.tea(), transport: app, options: options, spots: Self.spots) }
        #expect(app.sent.last == "reset" && error?.message.hasSuffix("the remote is reset") == true)
    }

    /// A step the play ends before is said, never dropped: here the window never draws, so nothing is sent.
    @Test func aStepThePlayEndsBeforeIsSaid() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        app.drawn = false
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        #expect(record.unsent == [0, 1] && record.gaveUp.isEmpty && record.applied == [nil, nil])
        #expect(!app.sent.contains("work 4"))
    }

    /// A step with a `wait` is sent that long after the poll its atoms first held on: he sits at the tea from 12 s,
    /// so `signal asking` goes at 12 s without its wait and 3 s later with one.
    @Test func theAppIsSentAWaitingStepsWordAfterItsWait() throws {
        let poll = StageOptions.touched.poll
        func asked(wait: Double?) throws -> Double {
            var moment = try Self.tea()
            moment.steps?[1].wait = wait
            let app = FakeApp(scene: Self.sitsThenRuns)
            let record = try Stage.play(moment, transport: app, options: StageOptions.touched, spots: Self.spots)
            #expect(record.gaveUp.isEmpty && record.applied[1] != nil)
            return try #require(app.secondsWhenSent("signal asking").first)
        }
        let now = try asked(wait: nil), waited = try asked(wait: 3)
        #expect(now >= 12 && now < 12 + poll)
        #expect(waited >= now + 3 && waited < now + 3 + poll)
    }

    @Test func aStillWindowIsSaidOnce() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        app.motion = "still"
        let record = try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots)
        #expect(record.notes.count == 1 && record.notes[0].hasPrefix("window 1 is held still"))
        #expect(record.doc == "bundled")
    }

    @Test func twoWindowsAreStagedAndOneIsJudged() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        app.windows = 2
        #expect(try Stage.play(try Self.tea(), transport: app, options: StageOptions.touched, spots: Self.spots).notes == ["2 windows: staged in all, judged in window 1"])
    }

    @Test func whatTheAppCannotDoIsRefusedWithTheReason() throws {
        var moment = try Self.tea()
        #expect(Stage.refusal(ResolvedMoment(moment: moment, origin: .theme, shot: nil)) == nil)
        moment.start = .init(place: "tea", pose: "sit", facingRight: nil)
        #expect(Stage.refusal(ResolvedMoment(moment: moment, origin: .theme, shot: nil)) == "tea-then-asking stands him at tea, which the app cannot do")
        // Tenths laid from the first frame are a start's too: the app has no word for them.
        moment.start = .init(place: "tea", pose: "sit", tenths: 10)
        #expect(Stage.refusal(ResolvedMoment(moment: moment, origin: .theme, shot: nil)) == "tea-then-asking stands him at tea, which the app cannot do")
        let shot = ResolvedMoment(moment: Moment(name: "14-storm"), origin: .sheet, shot: try ShotOptions.parse(["--at", "2026-10-26T13:00"]))
        #expect(Stage.refusal(shot)?.hasSuffix("it cannot be staged in the app") == true)
    }

    /// The app does not read its own frames, so a step that waits on what is seen could never be sent: the moment is
    /// refused with the step and the atom before a word reaches the app, as the command refuses it.
    @Test func stageRefusesAMomentWhoseStepWaitsOnWhatIsSeen() throws {
        var moment = try Self.tea()
        #expect(!moment.needsTheToolsSight)
        moment.steps?.append(Moment.Step(when: ["by:tea", "not-shown:flag"], do: "mark seen"))
        #expect(moment.needsTheToolsSight)
        let said = "tea-then-asking: step 2 waits on not-shown:flag, which only the tool's run can see; stage cannot play it"
        let app = FakeApp(scene: Self.sitsThenRuns)
        let error = #expect(throws: StageError.self) {
            try Stage.play(moment, transport: app, options: StageOptions.touched, spots: Self.spots)
        }
        #expect(error?.message == said)
        #expect(app.sent.isEmpty)
        #expect(Stage.refusal(ResolvedMoment(moment)) == said)
    }

    /// The app plays its own clock, so a moment with a lapse is refused before a word is sent, whether it is a
    /// glyph theme's or a scene's, and the refusal says where a lapse is seen.
    @Test func stagingAMomentWithALapseIsRefused() throws {
        let said = "stage plays the app's own clock; film a lapse with clip or shot --film, or show it with app start --lapse"
        let glyphs = GlyphApp()
        let moment = Moment(name: "day", at: "2026-12-21T01:00", lapse: 4320)
        let glyphError = #expect(throws: StageError.self) {
            try GlyphMoments.play(moment, transport: glyphs, options: StageOptions.touched)
        }
        #expect(glyphError?.message.hasSuffix(said) == true, "\(String(describing: glyphError))")
        #expect(glyphs.sent.isEmpty, "\(glyphs.sent)")
        var tea = try Self.tea()
        tea.lapse = 4320
        let app = FakeApp(scene: Self.sitsThenRuns)
        let error = #expect(throws: StageError.self) {
            try Stage.play(tea, transport: app, options: StageOptions.touched, spots: Self.spots)
        }
        #expect(error?.message.hasSuffix(said) == true, "\(String(describing: error))")
        #expect(app.sent.isEmpty)
        #expect(Stage.refusal(ResolvedMoment(tea))?.hasSuffix(said) == true)
        // A lapse of 1 is none, and is played.
        tea.lapse = 1
        #expect(Stage.refusal(ResolvedMoment(tea)) == nil)
    }

    @Test func whatTheAppShowsIsSavedAsARecipeForTheTool() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        app.seconds = 13
        app.sent = ["signal asking"]
        let saved = try Stage.saved(name: "now", from: try app.appState())
        #expect(saved.name == "now" && saved.about == "saved from the app")
        #expect(saved.start?.place == "tea" && saved.start?.pose == "sit")
        #expect(saved.steps?.map(\.do).contains("signal asking") == true)
        #expect(Stage.refusal(ResolvedMoment(moment: saved, origin: .theme, shot: nil)) != nil)
    }

    /// A saved moment takes the place of one of its name, or goes last, and the file's other moments stay as they
    /// were. A file with a field the tool does not read is not written into: it is refused, as every reader refuses it.
    @Test func aSavedMomentIsWrittenInPlaceOrLast() throws {
        let folder = try themed(#"{"moments": [{"name": "a", "at": "2026-10-26T13:00", "about": "old"}, {"name": "b", "at": "2026-10-26T14:00"}]}"#)
        #expect(try Studio.write(Moment(name: "a", about: "saved from the app", at: "2026-10-26T15:00"), into: folder)?.name == "a")
        #expect(try Studio.write(Moment(name: "c", about: "saved from the app", at: "2026-10-26T16:00"), into: folder) == nil)
        let moments = try Moments.load(theme: folder)
        #expect(moments.map(\.name) == ["a", "b", "c"])
        #expect(moments[0].at == "2026-10-26T15:00" && moments[1].at == "2026-10-26T14:00")
        let text = try String(contentsOf: folder.appendingPathComponent(Moments.fileName), encoding: .utf8)
        #expect(!text.contains("\"old\""))                  // the replaced one is the saved one, whole
        let unknown = try themed(#"{"moments": [{"name": "a", "at": "2026-10-26T13:00", "later": 1}]}"#)
        let error = #expect(throws: StudioError.self) { try Studio.write(Moment(name: "c"), into: unknown) }
        #expect(error?.message.contains("has no field \"later\"") == true, "\(error?.message ?? "")")
    }

    /// The whole command against an app on a real socket, in real time: a short moment of tiny's staged, compared
    /// with the tool's run and reset at the end.
    @Test func theCommandStagesAnAppOnItsSocket() throws {
        let folder = try themed(#"{"moments": [{"name": "lit-soon", "at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "signal asking"}], "expect": [{"by": 2, "holds": ["lit"]}]}]}"#)
        let state = URL(fileURLWithPath: "/tmp/cozy-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: state) }
        let socket = state.appendingPathComponent("remote.sock").path
        let digest = try AppCommands.digest(of: try Studio.theme(folder).file)
        var heard: [String] = [], restartedAt = Date()
        let server = try RemoteServer(path: socket, queue: DispatchQueue(label: "stage-test")) { line in
            guard line == "state" else {
                heard.append(line)
                if line == "restart" { restartedAt = Date() }
                return "ok"
            }
            var scene = Self.sitsThenRuns(0, [])
            if heard.contains("signal asking") { scene.flags = ["day", "lit"] }
            let app = AppState(
                seconds: Date().timeIntervalSince(restartedAt), day: scene.date, level: "1pt", guards: "1pt",
                caption: nil, doc: "bundled", reloads: 0,
                windows: [AppState.WindowState(number: 1, width: 960, height: 600, textRight: 720, motion: "moving", scene: scene)],
                digest: digest)
            return "ok " + ((try? app.line()) ?? "")
        }
        defer { server.stop() }
        let output = try Studio.stage(theme: folder, moment: "lit-soon", socket: socket, window: nil, compare: true, end: true, idle: { 1 })
        let lines = output.text.split(separator: "\n").map(String.init)
        #expect(output.exit == 0)
        #expect(lines.contains(#"sent "signal asking""#) && lines.contains { $0.hasPrefix("expect[0] holds") })
        #expect(lines.contains { $0.hasPrefix("compare: what the app's feed knows") })
        #expect(lines.last == "stage: the remote is reset" && heard.last == "reset")
    }

    /// With shots the command sets the app's picture beside the tool's at the frame's tick: a capture that shows
    /// what the tool draws is within the tolerance, and one with a square painted in is not, its region outlined.
    @Test func aShotSetsTheAppsPictureBesideTheTools() throws {
        let folder = try themed(#"{"moments": [{"name": "still", "at": "2026-10-26T22:00", "watch": {"from": 0, "to": 2}}]}"#)
        let state = URL(fileURLWithPath: "/tmp/cozy-\(UUID().uuidString.prefix(8))", isDirectory: true)
        let out = state.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: state) }
        let socket = state.appendingPathComponent("remote.sock").path
        let file = try Studio.theme(folder).file
        let digest = try AppCommands.digest(of: file)
        // The tool's own frame at tick 24, as the app would have kept it, and the same with a white square in it.
        let moment = try #require(try Moments.load(theme: folder).first)
        let drawn = try Shot.withRenderer { renderer -> Raster in
            let run = try StudioRun(file: file, source: .recipe(moment), size: (960, 600), renderer: renderer)
            try run.advance(to: 1)
            return try run.frame()
        }
        var painted = drawn
        for y in 100..<120 { for x in 100..<120 { painted[x, y] = SIMD3(255, 255, 255) } }
        var captures: [String] = []
        for picture in [drawn, painted] {
            let capture = state.appendingPathComponent("frames/\(captures.count + 1)")
            try FileManager.default.createDirectory(at: capture, withIntermediateDirectories: true)
            try picture.write(capture.appendingPathComponent("scene-0.png"))
            let row = CapturedFrame(
                index: 0, seconds: 1, tick: 24, day: Self.noon, motion: "full", looked: [], redrawn: [],
                scene: "scene-0.png", figures: [], width: 960, height: 600, presented: 1, note: CapturedFrame.drawnAtOnce)
            try Data((try row.line() + "\n").utf8).write(to: capture.appendingPathComponent("rows.jsonl"))
            try Data().write(to: capture.appendingPathComponent("done"))
            captures.append(capture.path)
        }
        var restartedAt = Date(), asked = 0
        let server = try RemoteServer(path: socket, queue: DispatchQueue(label: "stage-test-shots")) { line in
            if line == "frames 3" {
                asked += 1
                return "ok frames 3 into \(captures[min(asked, 2) - 1])"
            }
            guard line == "state" else {
                if line == "restart" { restartedAt = Date() }
                return "ok"
            }
            let scene = Self.sitsThenRuns(0, [])
            let app = AppState(
                seconds: Date().timeIntervalSince(restartedAt), day: scene.date, level: "1pt", guards: "1pt",
                caption: nil, doc: "bundled", reloads: 0,
                windows: [AppState.WindowState(number: 1, width: 960, height: 600, textRight: 720, motion: "full", scene: scene)],
                digest: digest)
            return "ok " + ((try? app.line()) ?? "")
        }
        defer { server.stop() }
        let output = try Studio.stage(
            theme: folder, moment: "still", socket: socket, window: nil, compare: false, end: true, shots: [0.5, 1.5], out: out, idle: { 1 })
        let lines = output.text.split(separator: "\n").map(String.init)
        let same = try #require(lines.first { $0.hasPrefix("shot 0.5 s:") })
        let differs = try #require(lines.first { $0.hasPrefix("shot 1.5 s:") })
        #expect(same.contains("tick 24") && same.contains("within the reference's tolerance"))
        #expect(!differs.contains("within") && differs.contains("mean ΔE") && differs.contains("1 region differ"))
        #expect(lines.contains("shots: " + AppFrames.lacks))
        for name in ["app-0.5.png", "tool-0.5.png", "outline-1.5.png", "pair-1.5-1.png"] {
            #expect(FileManager.default.fileExists(atPath: out.appendingPathComponent(name).path), "\(name)")
        }
    }

    /// A shot past the play's end could never be asked: it is refused before a word is sent.
    @Test func aShotOutsideThePlayIsRefused() throws {
        let folder = try themed(#"{"moments": [{"name": "still", "at": "2026-10-26T22:00", "watch": {"from": 0, "to": 2}}]}"#)
        let error = #expect(throws: StudioError.self) {
            try Studio.stage(theme: folder, moment: "still", socket: "/nowhere.sock", window: nil, compare: false, end: false, shots: [9])
        }
        #expect(error?.message.contains("outside the play") == true)
    }

    /// What only the tool's run can see is said by the app and never counted: a play whose one expectation is a
    /// sight atom exits 0, with the line saying it was not judged.
    @Test func aPlayWhoseOnlyUnmetExpectationIsNotJudgedExitsZero() throws {
        let folder = try themed(#"{"moments": [{"name": "stands", "at": "2026-10-26T22:00", "expect": [{"by": 1, "holds": ["rests:man"]}]}]}"#)
        let state = URL(fileURLWithPath: "/tmp/cozy-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: state) }
        let socket = state.appendingPathComponent("remote.sock").path
        let digest = try AppCommands.digest(of: try Studio.theme(folder).file)
        var restartedAt = Date()
        let server = try RemoteServer(path: socket, queue: DispatchQueue(label: "stage-test-sight")) { line in
            guard line == "state" else {
                if line == "restart" { restartedAt = Date() }
                return "ok"
            }
            let scene = Self.sitsThenRuns(0, [])
            let app = AppState(
                seconds: Date().timeIntervalSince(restartedAt), day: scene.date, level: "1pt", guards: "1pt",
                caption: nil, doc: "bundled", reloads: 0,
                windows: [AppState.WindowState(number: 1, width: 960, height: 600, textRight: 720, motion: "moving", scene: scene)],
                digest: digest)
            return "ok " + ((try? app.line()) ?? "")
        }
        defer { server.stop() }
        let output = try Studio.stage(theme: folder, moment: "stands", socket: socket, window: nil, compare: false, end: true, idle: { 1 })
        #expect(output.exit == 0)
        #expect(output.text.contains("expect[0] is not judged: not judged in the app"))
    }

    // MARK: An agent's moment

    /// An agent moment of the tool's sight-free kind: a tool started at 1 s and ended at 2 s, judged by 3 s.
    static func agentMoment(hours: String? = nil) -> Moment {
        Moment(
            name: "agent", expect: [.init(by: 3, holds: ["day"])],
            agent: [.init(at: 1, hook: "PreToolUse", tool: "Bash"), .init(at: 2, hook: "PostToolUse", tool: "Bash")],
            hours: hours)
    }

    /// A fresh app folder under a root of its own.
    static func appFolder() throws -> AppFolder {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("stage-\(UUID().uuidString.prefix(8))")
        return try AppFolder(name: "main", root: root)
    }

    static func stockholm(_ text: String) -> Date { ShotOptions.date(text, in: ShotOptions.stockholmZone)! }

    /// He sleeps at night: a moment staged outside its hours is refused before a word is sent or a play written.
    @Test func anAgentsMomentOutsideItsHoursIsRefusedWithTheReason() throws {
        let folder = try Self.appFolder(), app = FakeApp(scene: Self.sitsThenRuns)
        var options = StageOptions.touched; options.app = folder; options.now = { Self.stockholm("2026-11-17T23:30") }
        let error = #expect(throws: StageError.self) { try Stage.play(Self.agentMoment(hours: "08-22"), transport: app, options: options, spots: Self.spots) }
        #expect(error?.message.contains("08") == true && app.sent.allSatisfy { $0 == "state" })
        #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent(Player.playFile).path))
        // Hours across midnight hold at 23:30.
        options.now = { Self.stockholm("2026-11-17T23:30") }
        #expect(throws: Never.self) { try Stage.play(Self.agentMoment(hours: "22-08"), transport: FakeApp(scene: Self.sitsThenRuns), options: options, spots: Self.spots) }
    }

    @Test func anAgentsMomentWithoutAnAppIsRefused() throws {
        let app = FakeApp(scene: Self.sitsThenRuns)
        let error = #expect(throws: StageError.self) { try Stage.play(Self.agentMoment(), transport: app, options: StageOptions.touched, spots: Self.spots) }
        #expect(error?.message == "an agent's moment needs an app started with app start" && app.sent.isEmpty)
    }

    /// The player counts its steps from the restart's reply, so play.json must not be there before the restart: a
    /// player that took it early would run the steps against the scene before it.
    @Test func anAgentsMomentWritesItsPlayAfterTheSceneRestarts() throws {
        let folder = try Self.appFolder(), app = FakeApp(scene: Self.sitsThenRuns)
        let playFile = folder.url.appendingPathComponent(Player.playFile)
        var existed: [(String, Bool)] = []
        app.onWord = { existed.append(($0, FileManager.default.fileExists(atPath: playFile.path))) }
        // The player's part: take the play and say each step played at its second.
        var taken: Play?
        app.afterWait = { app in
            if taken == nil, let play = try? Player.take(folder: folder.url)?.get() { taken = play }
            guard let play = taken else { return }
            for (index, step) in play.steps.enumerated() where step.at <= app.seconds {
                Player.played(index: index, at: step.at, session: play.session, folder: folder.url)
                taken!.steps[index].at = .infinity
            }
        }
        var options = StageOptions.touched; options.app = folder
        let moment = Self.agentMoment()
        let record = try Stage.play(moment, transport: app, options: options, spots: Self.spots)
        let restart = try #require(existed.firstIndex { $0.0 == "restart" })
        #expect(existed[...restart].allSatisfy { !$0.1 })
        let play = try #require(taken)
        #expect(UUID(uuidString: play.session) != nil)
        #expect(record.agentSent == [1, 2])
        #expect(record.expectations.map(\.holds) == [true])
    }

    /// The player runs on the wall clock, so a window that hides cannot be held as a remote's play is.
    @Test func anAgentsMomentFailsWhenItsWindowHides() throws {
        let folder = try Self.appFolder(), app = FakeApp(scene: Self.sitsThenRuns)
        app.afterWait = { if $0.seconds > 1 { $0.motion = "hidden" } }
        var options = StageOptions.touched; options.app = folder
        let error = #expect(throws: StageError.self) { try Stage.play(Self.agentMoment(), transport: app, options: options, spots: Self.spots) }
        #expect(error?.message.contains("wall clock") == true && !app.sent.contains("pause"))
    }

    /// played.jsonl is never cut: a refusal the player wrote for an earlier play must not be said of a later one.
    @Test func aRefusalOfAnEarlierPlayIsNotSaidOfTheNext() throws {
        let folder = try Self.appFolder()
        var options = StageOptions.touched; options.app = folder
        let first = FakeApp(scene: Self.sitsThenRuns)
        var once = false
        first.afterWait = { _ in
            if !once { Player.refused(PlayRefusal("step 0: bad"), folder: folder.url); once = true }
        }
        let refusedNote = { (notes: [String]) in notes.contains { $0.hasPrefix("the player refused a play") } }
        #expect(refusedNote(try Stage.play(Self.agentMoment(), transport: first, options: options, spots: Self.spots).notes))
        let second = try Stage.play(Self.agentMoment(), transport: FakeApp(scene: Self.sitsThenRuns), options: options, spots: Self.spots)
        #expect(!refusedNote(second.notes))
    }

    /// The tool's run has no agent, so there is nothing to compare an agent's moment with.
    @Test func anAgentsMomentIsNotCompared() throws {
        let folder = try themed(#"{"moments": [{"name": "agent", "agent": [{"at": 0.2, "hook": "Stop"}], "expect": [{"by": 1, "holds": ["dark"]}]}]}"#)
        let error = #expect(throws: StudioError.self) {
            try Studio.stage(theme: folder, moment: "agent", socket: "/nowhere.sock", window: nil, compare: true, end: false)
        }
        #expect(error?.message.contains("--compare") == true)
    }

    /// A shot of an agent's moment is the app's picture alone: a tool's picture would lack the agent and differ
    /// for that alone.
    @Test func aShotOfAnAgentsMomentIsTheAppsPictureOnly() throws {
        let folder = try themed(#"{"moments": [{"name": "agent", "agent": [{"at": 0.2, "hook": "Stop"}], "expect": [{"by": 1, "holds": ["dark"]}]}]}"#)
        let state = URL(fileURLWithPath: "/tmp/cozy-\(UUID().uuidString.prefix(8))", isDirectory: true)
        let out = state.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: state) }
        // An app started by app start, as its record says, under a name of this test's own.
        let name = "t" + UUID().uuidString.prefix(8).lowercased()
        let appFolder = try AppFolder(name: name)
        defer { try? FileManager.default.removeItem(at: appFolder.url) }
        try AppCommands.write(
            AppRecord(pid: 0, binary: "/nowhere", checkout: "/nowhere", theme: "t", values: [:], digest: "", started: Date()),
            to: appFolder)
        let socket = state.appendingPathComponent("remote.sock").path
        let file = try Studio.theme(folder).file
        let digest = try AppCommands.digest(of: file)
        let capture = state.appendingPathComponent("frames/1")
        try FileManager.default.createDirectory(at: capture, withIntermediateDirectories: true)
        try Raster(width: 960, height: 600).write(capture.appendingPathComponent("scene-0.png"))
        let row = CapturedFrame(
            index: 0, seconds: 0.5, tick: 12, day: Self.noon, motion: "full", looked: [], redrawn: [],
            scene: "scene-0.png", figures: [], width: 960, height: 600, presented: 1, note: CapturedFrame.drawnAtOnce)
        try Data((try row.line() + "\n").utf8).write(to: capture.appendingPathComponent("rows.jsonl"))
        try Data().write(to: capture.appendingPathComponent("done"))
        var restartedAt = Date()
        let server = try RemoteServer(path: socket, queue: DispatchQueue(label: "stage-test-agent-shots")) { line in
            if line == "frames 3" { return "ok frames 3 into \(capture.path)" }
            guard line == "state" else {
                if line == "restart" { restartedAt = Date() }
                return "ok"
            }
            let scene = Self.sitsThenRuns(0, [])
            let app = AppState(
                seconds: Date().timeIntervalSince(restartedAt), day: scene.date, level: "1pt", guards: "1pt",
                caption: nil, doc: "bundled", reloads: 0,
                windows: [AppState.WindowState(number: 1, width: 960, height: 600, textRight: 720, motion: "full", scene: scene)],
                digest: digest)
            return "ok " + ((try? app.line()) ?? "")
        }
        defer { server.stop() }
        let output = try Studio.stage(
            theme: folder, moment: "agent", socket: socket, window: nil, compare: false, end: true, app: name, shots: [0.5], out: out, idle: { 1 })
        let lines = output.text.split(separator: "\n").map(String.init)
        #expect(lines.filter { $0 == "shots: " + Studio.agentShots }.count == 1)
        let shot = try #require(lines.first { $0.hasPrefix("shot 0.5 s:") })
        #expect(shot.contains("tick 12") && shot.contains("full") && shot.hasSuffix("the app's picture only"))
        #expect(FileManager.default.fileExists(atPath: out.appendingPathComponent("app-0.5.png").path))
        let made = try FileManager.default.contentsOfDirectory(atPath: out.path)
        #expect(made == ["app-0.5.png"])
    }
}

/// A transport that counts every word sent, `state` too, and says whether the capture had ended when `reset` went.
final class Counted: StageTransport {
    let app: FakeApp
    var words = 0
    var endedBeforeReset: Bool?
    var capture: URL?
    init(_ app: FakeApp) { self.app = app }
    func send(_ line: String) throws -> String {
        words += 1
        if line == "reset", let capture { endedBeforeReset = FileManager.default.fileExists(atPath: capture.appendingPathComponent("done").path) }
        let reply = try app.send(line)
        if line == "frames 3", let folder = reply.split(separator: " ").last { capture = URL(fileURLWithPath: String(folder)) }
        return reply
    }
    func wait(_ seconds: Double) { app.wait(seconds) }
}
