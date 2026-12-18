import Foundation
import Testing
@testable import CozyCore

private let stockholm: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
    return calendar
}()

private func parse(_ line: String) throws -> RemoteCommand {
    try RemoteCommand.parse(line, calendar: stockholm)
}

@Test func remoteParsesEveryCommand() throws {
    #expect(try parse("at 2026-12-13T07:30") == .at(.date(Date(timeIntervalSince1970: 1_797_143_400))))
    #expect(try parse("at 2026-12-13T07:30:00+01:00") == .at(.date(Date(timeIntervalSince1970: 1_797_143_400))))
    #expect(try parse("at 2026-12-13T06:30:00Z") == .at(.date(Date(timeIntervalSince1970: 1_797_143_400))))
    #expect(try parse("at 07:30") == .at(.timeOfDay(7.5 * 3600)))
    #expect(try parse("at 23:59:30") == .at(.timeOfDay(86370)))
    #expect(try parse("now") == .now)
    #expect(try parse("speed 1800") == .speed(1800))
    #expect(try parse("speed 0.5") == .speed(0.5))
    #expect(try parse("pause") == .pause)
    #expect(try parse("play") == .play)
    #expect(try parse("step") == .step)
    #expect(try parse("signal asking") == .signal(.asking, urgent: false))
    #expect(try parse("signal urgent") == .signal(.asking, urgent: true))
    #expect(try parse("signal done") == .signal(.done, urgent: false))
    #expect(try parse("signal off") == .signal(.none, urgent: false))
    #expect(try parse("fish 0") == .fish(0))
    #expect(try parse("fish 9") == .fish(9))
    #expect(try parse("commits 0") == .commits(0))
    #expect(try parse("commits 24") == .commits(24))
    #expect(try parse("work 3") == .work(3))
    #expect(try parse("work 12.5") == .work(12.5))
    #expect(try parse("work 0") == .work(0))
    #expect(try parse("work off") == .work(nil))
    #expect(try parse("typed") == .typed)
    #expect(try parse("welcome") == .welcome)
    #expect(try parse("yawn") == .yawn)
    #expect(try parse("conjure") == .conjure)
    #expect(try parse("agents 0") == .agents(0))
    #expect(try parse("agents 7") == .agents(7))
    #expect(try parse("compact on") == .compact(true))
    #expect(try parse("compact off") == .compact(false))
    #expect(try parse("tool edit") == .tool(.edit))
    #expect(try parse("tool none") == .tool(.none))
    #expect(try parse("weather 61") == .weather(code: 61, wind: nil, cloudiness: nil, kp: nil))
    #expect(try parse("weather 95 14 100 7") == .weather(code: 95, wind: 14, cloudiness: 100, kp: 7))
    #expect(try parse("event kite") == .event("kite"))
    #expect(try parse("event off") == .event(nil))
    #expect(try parse("event train once") == .eventOnce("train"))
    #expect(try parse("front") == .front)
    #expect(try parse("size 960x600") == .size(width: 960, height: 600, window: nil))
    #expect(try parse("size 800x500 2") == .size(width: 800, height: 500, window: 2))
    #expect(try parse("motion full") == .motion(.moving(light: false)))
    #expect(try parse("motion light") == .motion(.moving(light: true)))
    #expect(try parse("motion still") == .motion(.still))
    #expect(try parse("guard 1pt") == .guardLevel(.full))
    #expect(try parse("guard 2pt") == .guardLevel(.coarse))
    #expect(try parse("guard auto") == .guardLevel(nil))
    #expect(try parse("rate 12") == .rate(12))
    #expect(try parse("rate auto") == .rate(nil))
    #expect(try parse("hud on") == .hud(true))
    #expect(try parse("hud off") == .hud(false))
    #expect(try parse("reset") == .reset)
    #expect(try parse("  status  ") == .status)
}

/// A wait can be staged as already old: `asking` and `done` take the seconds it began ago, 0 to 3600.
@Test func aSignalCanHaveWaited() throws {
    #expect(try parse("signal asking 20") == .signal(.asking, urgent: false, ago: 20))
    #expect(try parse("signal done 3600") == .signal(.done, urgent: false, ago: 3600))
    #expect(try parse("signal asking 0") == .signal(.asking, urgent: false, ago: 0))
    for (line, says) in [("signal asking -1", "0 to 3600"), ("signal asking 4000", "0 to 3600"), ("signal asking nan", "0 to 3600")] {
        do {
            _ = try parse(line)
            Issue.record("\(line) was taken")
        } catch let error as RemoteCommandError {
            #expect(error.message.contains(says), "\(line): \(error.message)")
        }
    }
    for line in ["signal off 5", "signal urgent 5", "signal asking 1 2"] {
        #expect(throws: RemoteCommandError.self) { try parse(line) }
    }
}

@Test func remoteRefusesWhatItDoesNotTake() {
    for line in [
        "", "jump", "at", "at tomorrow", "at 25:00", "at 2026-13-01T00:00", "now please", "speed 0", "speed -2",
        "speed 100000", "speed fast", "pause 2", "signal maybe", "fish 11", "fish -1", "fish", "tool hammer",
        "commits 25", "commits x", "commits -1", "commits", "commits 3 4",
        "work", "work -1", "work long", "work 1441", "work nan", "work 3 4", "work on",
        "typed now", "welcome back", "yawn 2", "conjure 3", "conjure now", "compact", "compact maybe", "compact on off",
        "agents", "agents 8", "agents -1", "agents many", "agents 2 3",
        "weather", "weather rain", "weather 61 70", "weather 61 5 101", "weather 61 5 50 10", "weather 61 1 2 3 4",
        "event", "event kite!", "event kite plane", "event off once", "event kite once twice", "front now", "motion calm", "guard 4pt", "guard still", "hud", "hud maybe",
        "reset now", "status all",
    ] {
        #expect(throws: RemoteCommandError.self, "\(line)") { try parse(line) }
    }
}

@Test func remoteUsageNamesEveryCommand() {
    for word in [
        "at ", "now", "speed", "pause", "play", "step", "signal", "fish", "commits", "work", "typed", "welcome", "yawn", "conjure", "compact", "tool", "weather", "event", "motion", "guard",
        "hud", "reset", "status", "agents", "restart", "place", "caption", "state", "frames", "front", "size", "once", "update", "swarm <x>", "swarm off",
        "surface", "close", "close now", "rate",
    ] {
        #expect(RemoteCommand.usage.contains(word), "\(word)")
    }
}

@Test func theRemoteLightsAndPutsOutTheUpdateMark() throws {
    #expect(try RemoteCommand.parse("update available 1.0.1") == .update(.available(version: "1.0.1")))
    #expect(try RemoteCommand.parse("update ready 1.0.1") == .update(.ready(version: "1.0.1")))
    #expect(try RemoteCommand.parse("update move") == .update(.move))
    #expect(try RemoteCommand.parse("update off") == .update(.none))
}

@Test func theRemoteRefusesAnUpdateItCannotRead() {
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("update maybe") }
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("update available") }
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("update available 1.0.1 now") }
}

/// `dialog <name>` puts up one of the app's alerts for the stop; a name it has no alert for is refused, and the
/// refusal says which names it has.
@Test func aDialogThatDoesNotExistIsRefusedAndTheOnesThatDoAreNamed() throws {
    #expect(!RemoteCommand.dialogs.isEmpty)
    for name in RemoteCommand.dialogs {
        #expect(try RemoteCommand.parse("dialog \(name)") == .dialog(name))
    }
    do {
        _ = try RemoteCommand.parse("dialog nonsense")
        Issue.record("dialog nonsense was taken")
    } catch let error as RemoteCommandError {
        for name in RemoteCommand.dialogs { #expect(error.message.contains(name), "\(error.message)") }
    }
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("dialog") }
    #expect(RemoteCommand.usage.contains("dialog"))
}

/// A moment's recipe cannot put up an alert: an alert would stand over every frame after it, as `update` would light
/// the mark.
@Test func aDialogIsNoWordForARecipe() throws {
    for name in RemoteCommand.dialogs {
        #expect(!RemoteCommand.dialog(name).isForRecipes, "\(name)")
    }
}

@Test func anEventTakesAThemesOwnKind() throws {
    #expect(try RemoteCommand.parse("event gust-9") == .event("gust-9"))
    #expect(try RemoteCommand.parse("event some_kind") == .event("some_kind"))
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("event gust;9") }
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("event " + String(repeating: "a", count: 65)) }
}

/// A recipe can stage a given round of scripts that take turns on one schedule: `event <kind> <n>` forces the event
/// in slot n, while `event <kind>` still counts its slot by its forcings.
@Test func aForcedEventMayNameItsSlot() throws {
    let at = Date(timeIntervalSince1970: 1_800_000_000)
    let doc: SceneDoc = {
        let url = Bundle.module.url(forResource: "minimal.scene", withExtension: "json")!
        guard case .success(let doc) = SceneDocReader.read(try! Data(contentsOf: url)) else { fatalError("minimal.scene.json") }
        return doc
    }()
    func slots(_ lines: [String]) throws -> [Int?] {
        var overrides = SceneOverrides()
        var found: [Int?] = []
        for line in lines {
            overrides.apply(try parse(line), at: RemoteMoment(real: at, live: at, engine: 100), calendar: stockholm)
            var tracker = WorldTracker()
            var world = tracker.snapshot(WorldInputs(), at: at.addingTimeInterval(1), calendar: stockholm, themeSchedules: [])
            overrides.adjust(&world, doc: doc, place: Astro.stockholm)
            found.append(world.events.first { $0.kind == "ski" }?.slot)
        }
        return found
    }
    let staged = try parse("event ski 5")
    #expect(staged.isForRecipes)
    #expect(try slots(["event ski 5"]) == [5])
    #expect(try slots(["event ski", "event ski", "event ski"]) == [0, 1, 2])
    #expect(throws: RemoteCommandError.self) { try parse("event ski -1") }
    #expect(throws: RemoteCommandError.self) { try parse("event off 5") }
}

@Test func theStudiosWordsParse() throws {
    #expect(try RemoteCommand.parse("restart") == .restart)
    #expect(try RemoteCommand.parse("state") == .state)
    #expect(try RemoteCommand.parse("place 59.33,18.07") == .place(Place(name: "", latitude: 59.33, longitude: 18.07)))
    #expect(try RemoteCommand.parse("place off") == .place(nil))
    #expect(try RemoteCommand.parse("caption staged: tea  forced: work 4") == .caption("staged: tea forced: work 4"))
    #expect(try RemoteCommand.parse("caption off") == .caption(nil))
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("place 91,0") }
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("place 59.33") }
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("caption " + String(repeating: "x", count: 201)) }
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("restart now") }
}

/// A caption is drawn over the scene, so text that would move, hide or break it is refused, never drawn: an escape,
/// a direction override, a line or paragraph separator, a newline inside it. Spaces at its ends are not part of it.
@Test func aCaptionWithAControlOrFormatCharacterIsRefused() throws {
    for line in ["caption a\u{1B}[31mred", "caption \u{202E}evil", "caption one\ntwo", "caption one\u{2028}two",
                 "caption zero\u{200B}width", "caption a\tb"] {
        #expect(throws: RemoteCommandError.self, "\(line.debugDescription)") { try RemoteCommand.parse(line) }
    }
    #expect(try RemoteCommand.parse("caption staged: tea \r") == .caption("staged: tea"))
    #expect(try RemoteCommand.parse("caption kaffe på bryggan ☕") == .caption("kaffe på bryggan ☕"))
}

@Test func onlySomeWordsAreForRecipes() throws {
    for line in ["at 07:30", "now", "speed 60", "signal asking", "fish 3", "commits 12", "work 4", "typed", "welcome",
                 "yawn", "conjure", "agents 3", "compact on", "tool edit", "weather 95 14 95", "event kite",
                 "motion still", "place off", "event kite once"] {
        #expect(try RemoteCommand.parse(line).isForRecipes, "\(line)")
    }
    for line in ["pause", "play", "step", "hud on", "guard 2pt", "reset", "status", "state", "restart", "caption off",
                 "front", "size 960x600"] {
        #expect(try !RemoteCommand.parse(line).isForRecipes, "\(line)")
    }
}

/// `mark <name>` is a step for an expectation's `after` to count from: it takes one plain name, is a word for recipes,
/// and leaves every override as it was.
@Test func markIsAWordThatChangesNothing() throws {
    #expect(try parse("mark crest") == .mark("crest"))
    #expect(try parse("mark " + String(repeating: "a", count: 32)) == .mark(String(repeating: "a", count: 32)))
    #expect(try parse("mark crest").isForRecipes)
    for bad in ["mark", "mark a b", "mark crest!", "mark " + String(repeating: "a", count: 33)] {
        do {
            _ = try parse(bad)
            Issue.record("\(bad) was taken")
        } catch let error as RemoteCommandError {
            #expect(error.message.contains("a name of 1 to 32 letters, digits, - and _"), "\(bad): \(error)")
        }
    }
    var overrides = SceneOverrides()
    let at = RemoteMoment(real: Date(timeIntervalSince1970: 1_800_000_000), live: Date(timeIntervalSince1970: 1_800_000_000), engine: 5)
    overrides.apply(try parse("signal asking"), at: at, calendar: stockholm)
    let before = overrides
    #expect(overrides.apply(try parse("mark crest"), at: at, calendar: stockholm) == "mark crest")
    #expect(overrides == before)
    #expect(RemoteCommand.usage.contains("mark <name>"))
}

/// `frames` asks the app to keep its next frames: it takes a count and at most which view, so no word says where
/// the pictures go, and no recipe can hold it.
@Test func aCaptureIsAskedForByItsCountAlone() throws {
    #expect(try RemoteCommand.parse("frames 24") == .frames(24, view: nil))
    for bad in ["frames", "frames 0", "frames -3", "frames 1e3", "frames 24 /tmp/x", "frames \(CapturedFrame.most + 1)"] {
        #expect(throws: RemoteCommandError.self, "\(bad)") { try RemoteCommand.parse(bad) }
    }
    #expect(!RemoteCommand.frames(1, view: nil).isForRecipes)
}

/// `frames` keeps the frames of the view it names, by its kind or its number, so a staging on a surface takes that
/// surface's pictures and not the terminal's.
@Test func framesAreKeptOfTheViewThatIsNamed() throws {
    #expect(try RemoteCommand.parse("frames 48") == .frames(48, view: nil))
    #expect(try RemoteCommand.parse("frames 48 panel") == .frames(48, view: .kind(.panel)))
    #expect(try RemoteCommand.parse("frames 48 3") == .frames(48, view: .number(3)))
    #expect(throws: (any Error).self) { try RemoteCommand.parse("frames 48 attic") }
}

/// A word's reply says the scene second the app took it at, so a staging aligns the tool's run to the app's own
/// time and not to the state read before the word; an older app's reply has none, and none is made up.
@Test func aRepliesSecondIsReadBackAndAnOlderReplyHasNone() {
    let reply = RemoteReply.taken("ok work 4", at: 0.0538)
    #expect(reply.hasPrefix("ok work 4") && RemoteReply.seconds(in: reply) == 0.0538)
    #expect(RemoteReply.seconds(in: "ok work 4") == nil)
    #expect(RemoteReply.seconds(in: "ok at 2026-10-26T13:00:00+01:00") == nil)
    #expect(!reply.contains("/"))
}

/// The reply also names the director tick of the last frame the app had made when it took the word: the frame
/// made next is the first to see it. An older reply has none.
@Test func aRepliesTickAfterWhichTheWordCountsIsReadBack() {
    let reply = RemoteReply.taken("ok signal asking", at: 14.74, afterTick: 354)
    #expect(RemoteReply.seconds(in: reply) == 14.74 && RemoteReply.afterTick(in: reply) == 354)
    #expect(RemoteReply.afterTick(in: RemoteReply.taken("ok work 4", at: 0.0538)) == nil)
    #expect(RemoteReply.afterTick(in: "ok work 4") == nil)
}

/// A size the window cannot take (under its own minimum of 360 x 200, or over 4096 a side), or one that is not
/// <w>x<h>, is refused before the app is asked, and the refusal says the range.
@Test func aSizeNoWindowCanTakeIsRefused() throws {
    for bad in ["size 10x10", "size 960", "size 359x600", "size 960x199", "size 4097x600", "size 960x600x2", "size ax600"] {
        do {
            _ = try RemoteCommand.parse(bad)
            Issue.record("\(bad) was taken")
        } catch let error as RemoteCommandError {
            #expect(error.message.contains("360x200") && error.message.contains("4096"), "\(bad): \(error)")
        }
    }
    for bad in ["size", "size 960x600 0", "size 960x600 1 2"] {
        #expect(throws: RemoteCommandError.self, "\(bad)") { try RemoteCommand.parse(bad) }
    }
    #expect(try RemoteCommand.parse("size 360x200") == .size(width: 360, height: 200, window: nil))
    #expect(try RemoteCommand.parse("size 4096x4096") == .size(width: 4096, height: 4096, window: nil))
}

/// `move` shifts a window by points and keeps its size, as a drag by the title bar does, so a panel's following of a
/// move is measured apart from a resize; a shift off any screen, or one with nothing to shift, is refused.
@Test func moveShiftsAWindowByPointsWithinAScreensReach() throws {
    #expect(try RemoteCommand.parse("move 200,0") == .move(dx: 200, dy: 0, window: nil))
    #expect(try RemoteCommand.parse("move -200,30 2") == .move(dx: -200, dy: 30, window: 2))
    for bad in ["move", "move 200", "move 0,0", "move 200,0 0", "move 9000,0", "move a,b", "move 200,0 1 2"] {
        #expect(throws: RemoteCommandError.self, "\(bad)") { try RemoteCommand.parse(bad) }
    }
}

/// The remote takes the tenth fish, as `shot --signals fish=10` does: the scene shows up to ten.
@Test func theTenthFishIsTaken() throws {
    #expect(try RemoteCommand.parse("fish 10") == .fish(10))
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("fish 11") }
}

/// On a locked screen no app comes to the front, so `front` says so rather than answering `ok` for nothing.
@Test func aLockedScreenRefusesFront() {
    #expect(WindowRefusal.front(session: ["CGSSessionScreenIsLocked": true]) == "error: front: the screen is locked")
    #expect(WindowRefusal.front(session: ["CGSSessionScreenIsLocked": NSNumber(value: 1)]) == "error: front: the screen is locked")
    #expect(WindowRefusal.front(session: ["CGSSessionScreenIsLocked": false]) == nil)
    #expect(WindowRefusal.front(session: ["kCGSSessionOnConsoleKey": true]) == nil)
    #expect(WindowRefusal.front(session: nil) == nil)
}

/// `theme <id>` asks the app for a catalogue theme by its id: one plain id, which never becomes a path, and a word
/// only a person or a script sends, never a recipe, since a switch starts every window's scene over.
@Test func theRemoteTakesAThemesId() throws {
    #expect(try parse("theme deepwood") == .theme("deepwood"))
    for line in ["theme", "theme a b", "theme ../x"] {
        do {
            _ = try parse(line)
            Issue.record("\(line) was taken")
        } catch let error as RemoteCommandError {
            #expect(error.message.contains("theme"), "\(line): \(error.message)")
        }
    }
    #expect(RemoteCommand.theme("a").isForRecipes == false)
    #expect(RemoteCommand.usage.contains("theme <id>"))
}

/// `theme add <path>` takes a file into the themes folder with no question, for a staging: the rest of the line is
/// the path, spaces and all, and it must be absolute, since the app's own folder is no base a script can know.
/// `theme add` alone is still a pick of the id `add`. A recipe never holds it: it writes a file.
@Test func theRemoteTakesAFileToAdd() throws {
    #expect(try parse("theme add /tmp/a b/x.cozytheme") == .themeAdd("/tmp/a b/x.cozytheme"))
    #expect(try parse("theme add") == .theme("add"))
    do {
        _ = try parse("theme add x.cozytheme")
        Issue.record("a path that is not absolute was taken")
    } catch let error as RemoteCommandError {
        #expect(error.message.contains("absolute"), "\(error.message)")
    }
    #expect(RemoteCommand.themeAdd("/x").isForRecipes == false)
    #expect(RemoteCommand.usage.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("theme add") })
}

/// `theme make` sets up the work folder and opens a tab there, as the menu's Make Your Own Theme… does: a word with
/// nothing after it, so `theme make x` is a mistake that names the word, not a pick of a theme called `make`.
@Test func themeMakeTakesNoArgument() throws {
    #expect(try parse("theme make") == .themeMake)
    do {
        _ = try parse("theme make x")
        Issue.record("theme make took a word after it")
    } catch let error as RemoteCommandError {
        #expect(error.message.contains("theme make"), "\(error.message)")
    }
    #expect(RemoteCommand.themeMake.isForRecipes == false)
}

/// `theme share` opens the studio's tab for sharing a theme, as the menu's Share Your Theme… does: a word with
/// nothing after it, so `theme shared` is a pick of a theme by that id's rules and `theme share x` is a mistake that
/// names the word.
@Test func theRemoteTakesThemeShare() throws {
    #expect(try parse("theme share") == .themeShare)
    #expect(try parse("theme shared") == .theme("shared"))
    do {
        _ = try parse("theme share x")
        Issue.record("theme share took a word after it")
    } catch let error as RemoteCommandError {
        #expect(error.message.contains("theme share"), "\(error.message)")
    }
    #expect(RemoteCommand.themeShare.isForRecipes == false)
}

/// `config <key>=<value>` hands the terminal one line of Ghostty's config: the key is what comes before the first
/// `=`, so a palette's own `=` stays in the value. A word with no `=` or no key, or with a newline or another control
/// character in it, would write a different line or more than one, so it is refused; no recipe can hold the word.
@Test func aConfigWordIsOneLineOfGhosttysConfig() throws {
    #expect(try parse("config font-size=16") == .config(key: "font-size", value: "16"))
    #expect(try parse("config font-family=Menlo") == .config(key: "font-family", value: "Menlo"))
    #expect(try parse("config palette=1=#ff00ff") == .config(key: "palette", value: "1=#ff00ff"))
    #expect(try parse("config font-family=JetBrains Mono ") == .config(key: "font-family", value: "JetBrains Mono"))
    #expect(try !parse("config font-size=16").isForRecipes)
    for bad in ["config", "config font-size", "config font-size 16", "config =16", "config font-size=16\npalette=1=#000000",
                "config font-size=1\u{1B}6", "config font\tsize=16"] {
        #expect(throws: RemoteCommandError.self, "\(bad.debugDescription)") { try parse(bad) }
    }
    #expect(RemoteCommand.usage.contains("config <key>=<value>"))
}

/// `setting <key> <value>` writes one of the settings window's choices through the app's store, so only the window's own
/// keys are taken: a key the window has no control for, such as one of Ghostty's or a mistyped one, is refused, as is a
/// word with a key and no value. No recipe can hold the word.
@Test func aSettingWordTakesOnlyTheSettingsWindowsKeys() throws {
    #expect(try parse("setting tabLook clear") == .setting(key: "tabLook", value: "clear"))
    #expect(try parse("setting textColumns 80") == .setting(key: "textColumns", value: "80"))
    #expect(try parse("setting city New York") == .setting(key: "city", value: "New York"))
    // What the scene follows is a choice of the Scene pane's, so the remote can stage a scene that follows every agent.
    #expect(try parse("setting sceneFollows all") == .setting(key: "sceneFollows", value: "all"))
    #expect(try !parse("setting motion still").isForRecipes)
    for bad in ["setting", "setting tabLook", "setting fontSize 16", "setting tablook clear", "setting font-size=16",
                "setting tabLook cl\u{1B}ear"] {
        #expect(throws: RemoteCommandError.self, "\(bad.debugDescription)") { try parse(bad) }
    }
    #expect(RemoteCommand.usage.contains("setting <key> <value>"))
}

/// `settings <pane>` shows the settings window on that pane, so only a pane the window has is taken: a mistyped or
/// unknown name, a second word or none is refused. No recipe can hold the word.
@Test func aSettingsWordTakesOnlyThePanesOfTheWindow() throws {
    #expect(try parse("settings scene") == .settings(.scene))
    #expect(try parse("settings tabs") == .settings(.tabs))
    #expect(try parse("settings claude") == .settings(.claude))
    #expect(try !parse("settings text").isForRecipes)
    for bad in ["settings", "settings Scene", "settings scene tabs", "settings general"] {
        #expect(throws: RemoteCommandError.self, "\(bad.debugDescription)") { try parse(bad) }
    }
    #expect(RemoteCommand.usage.contains("settings <pane>"))
}

/// The Look pane is one of the window's, so it is shown over the remote too.
@Test func theLookPaneIsShownOverTheRemote() throws {
    #expect(try RemoteCommand.parse("settings look") == .settings(.look))
}

@Test func theLooksKeysAreSetOverTheRemoteEachAsWhatItHolds() throws {
    #expect(try RemoteCommand.parse("setting lookAccent #ff8800") == .setting(key: "lookAccent", value: "#ff8800"))
    #expect(RemoteCommand.settingValue(key: "lookAccent", "#ff8800") as? String == "#ff8800")
    #expect(RemoteCommand.settingValue(key: "lookSkyDay", "0.3") as? Double == 0.3)
    #expect(RemoteCommand.settingValue(key: "lookPart", "dusk") as? String == "dusk")
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("setting lookNope 1") }
}

@Test func theSwarmsWordsParse() throws {
    #expect(try RemoteCommand.parse("swarm 300 done") == .swarm(x: 300, light: .done))
    #expect(try RemoteCommand.parse("swarm 300 urgent") == .swarm(x: 300, light: .urgent))
    #expect(try RemoteCommand.parse("swarm off") == .swarmOff)
    #expect(throws: (any Error).self) { try RemoteCommand.parse("swarm done") }
    #expect(throws: (any Error).self) { try RemoteCommand.parse("swarm 300 off") }
    #expect(RemoteCommand.swarm(x: 300, light: .done).isForRecipes)
    #expect(RemoteCommand.swarmOff.isForRecipes)
}

/// `disk look` gathers and judges the mounted disks as a counting start would and asks nothing; it is the only word
/// of `disk`, so the word alone and an eject from the remote are refused, and the refusal names the word it has.
@Test func theRemoteLooksAtTheDisksAndDoesNothingElseWithThem() throws {
    #expect(try parse("disk look") == .diskLook)
    for line in ["disk", "disk eject", "disk look now"] {
        do {
            _ = try parse(line)
            Issue.record("\(line) was taken")
        } catch let error as RemoteCommandError {
            #expect(error.message.contains("disk look"), "\(line): \(error.message)")
        }
    }
    #expect(RemoteCommand.usage.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("disk look") })
}

/// A moment's recipe cannot look at the disks: what is mounted is the Mac's, not the scene's, and a recipe that
/// leaned on it would play differently on every Mac.
@Test func aDiskLookIsNoWordForARecipe() {
    #expect(!RemoteCommand.diskLook.isForRecipes)
}

/// `number` pins one of the numbers the studio may pin (R26) or gives it back, and `fire` fires an event by its name;
/// a name that is no number to pin, a value that is no number and a `fire` with nothing are refused with a line.
@Test func theRemotePinsANumberAndFiresAnEvent() throws {
    #expect(try parse("number waited 12") == .number("waited", 12))
    #expect(try parse("number waited off") == .number("waited", nil))
    #expect(try parse("fire meteor") == .fire("meteor"))
    #expect(RemoteCommand.number("waited", 12).isForRecipes && RemoteCommand.fire("meteor").isForRecipes)
    // `agents` and `commits` are numbers a glyph theme asks, but not ones the studio pins (F15).
    for (line, said) in [
        ("number hunger 3", "hunger"), ("number agents 3", "agents"), ("number waited soon", "soon"), ("fire", "fire takes"),
    ] {
        do {
            _ = try parse(line)
            Issue.record("\(line) was taken")
        } catch let error as RemoteCommandError {
            #expect(error.message.contains(said), "\(line): \(error.message)")
        }
    }
}

/// The words that set the signals from outside the terminal: a failed turn, the limit with its reset ahead, unknown or
/// off, a count pinned by name or given back, and the three new events through `fire`. Each may stand in a recipe.
@Test func theRemoteSetsAFailureTheLimitACountAndTheNewEvents() throws {
    #expect(try parse("signal failed") == .signal(.done, urgent: false, ago: 0, failed: true))
    #expect(try parse("signal failed 30") == .signal(.done, urgent: false, ago: 30, failed: true))
    #expect(try parse("limit 45") == .limit(.resetIn(minutes: 45)))
    #expect(try parse("limit unknown") == .limit(.unknown))
    #expect(try parse("limit off") == .limit(.off))
    #expect(try parse("count steps 5") == .count("steps", 5))
    #expect(try parse("count steps off") == .count("steps", nil))
    #expect(try parse("count sessionsAsking 2") == .count("sessionsAsking", 2))
    for event in ["interrupted", "stepDone", "resumed"] { #expect(try parse("fire \(event)") == .fire(event)) }
    for line in ["signal failed", "limit 45", "count steps 5"] { #expect(try parse(line).isForRecipes, "\(line)") }
    for word in ["limit <minutes>|unknown|off", "count <name> <n>|off", "signal asking|urgent|done|failed|off"] {
        #expect(RemoteCommand.usage.contains(word), "\(word)")
    }
}

/// A count nobody reads, a count past its span, a limit past a week and a failure older than a wait may be are refused
/// with a line, and the lines about a count name the counts.
@Test func aCountTheRemoteDoesNotTakeIsRefusedWithTheCountsNamed() {
    for (line, said) in [
        ("count widgets 3", "sessionsAsking"), ("count steps 100", "steps"), ("count sessions 8", "sessions"),
        ("count steps", "count takes"), ("count commits 3", "sessionsAsking"), ("limit 10081", "limit"),
        ("limit soon", "limit"), ("limit", "limit takes"), ("signal failed 4000", "failed"),
    ] {
        do {
            _ = try parse(line)
            Issue.record("\(line) was taken")
        } catch let error as RemoteCommandError {
            #expect(error.message.contains(said), "\(line): \(error.message)")
            if line.hasPrefix("count ") && line != "count steps" {
                #expect(error.message.contains("sessionsAsking") && error.message.contains("stepsDone"), "\(error.message)")
            }
        } catch {
            Issue.record("\(line): \(error)")
        }
    }
}

/// `surface` chooses the scene's place outside the terminal as the menu does; it is the app's word, not a recipe's.
@Test func theRemoteChoosesAPlaceForTheScene() throws {
    #expect(try RemoteCommand.parse("surface off") == .surface(.off))
    #expect(try RemoteCommand.parse("surface window corner") == .surface(.window(.corner)))
    #expect(try RemoteCommand.parse("surface window full") == .surface(.window(.full)))
    #expect(try !RemoteCommand.parse("surface off").isForRecipes)
}

@Test func theRemotePutsTheSceneBesideAnAppsWindow() throws {
    #expect(try RemoteCommand.parse("surface panel com.apple.Terminal") == .surface(.panel(.app("com.apple.Terminal"))))
    #expect(throws: (any Error).self) { try RemoteCommand.parse("surface panel") }
}

/// Every cozydev shares one bundle id, so another one is named by its process.
@Test func theRemoteNamesAnotherCozydevByItsProcess() throws {
    #expect(try RemoteCommand.parse("surface panel pid:4242") == .surface(.panel(.process(4242))))
    #expect(throws: (any Error).self) { try RemoteCommand.parse("surface panel pid:0") }
    #expect(throws: (any Error).self) { try RemoteCommand.parse("surface panel pid:x") }
}

/// Side by side moves another app's window, so the remote names it as the panel's app is named, and puts it back.
@Test func theRemotePutsAnAppAndTheSceneSideBySideAndBack() throws {
    #expect(try RemoteCommand.parse("surface side com.apple.Terminal") == .surface(.sideBySide(.app("com.apple.Terminal"))))
    #expect(try RemoteCommand.parse("surface side pid:4242") == .surface(.sideBySide(.process(4242))))
    #expect(try RemoteCommand.parse("surface back") == .surface(.putBack))
    #expect(throws: (any Error).self) { try RemoteCommand.parse("surface side") }
    #expect(throws: (any Error).self) { try RemoteCommand.parse("surface side pid:0") }
    #expect(throws: (any Error).self) { try RemoteCommand.parse("surface back now") }
}

/// Side by side's own switch is stored, and a run with its own state turns it on through the remote.
@Test func theRemoteTurnsSideBySideOnForARun() throws {
    #expect(try RemoteCommand.parse("setting sideBySide true") == .setting(key: "sideBySide", value: "true"))
    #expect(RemoteCommand.settingValue(key: "sideBySide", "true") as? Bool == true)
}

/// The background is laid on every screen or on one, counted from 1 as macOS lists the screens.
@Test func theRemoteLaysTheSceneOnTheDesktop() throws {
    #expect(try RemoteCommand.parse("surface background all") == .surface(.background(screen: nil)))
    #expect(try RemoteCommand.parse("surface background 2") == .surface(.background(screen: 2)))
    #expect(throws: (any Error).self) { try RemoteCommand.parse("surface background 0") }
    #expect(throws: (any Error).self) { try RemoteCommand.parse("surface background wide") }
}

@Test func aPlaceTheRemoteDoesNotKnowIsRefusedWithThePlacesItKnows() {
    #expect { try RemoteCommand.parse("surface window attic") } throws: { "\($0)".contains("corner, left, right or full") }
    #expect(throws: (any Error).self) { try RemoteCommand.parse("surface") }
}

/// `close` closes the terminal window in front as its close button does: how a staging reaches the app's life with no
/// terminal window. It takes nothing after it and is the app's word, not a recipe's.
@Test func theRemoteClosesTheTerminalWindowInFront() throws {
    #expect(try RemoteCommand.parse("close") == .close)
    #expect(try !RemoteCommand.parse("close").isForRecipes)
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("close 2") }
}

/// `close now` closes it without the close button's question, so a measured case keeps no terminal window whose tab
/// still runs a program; it too is the app's word, and nothing else may follow `close`.
@Test func theRemoteClosesTheTerminalWindowWithoutAsking() throws {
    #expect(try RemoteCommand.parse("close now") == .closeNow)
    #expect(try !RemoteCommand.parse("close now").isForRecipes)
    #expect(throws: RemoteCommandError.self) { try RemoteCommand.parse("close later") }
}

/// The scene's rate is held between one frame a second and the cadences' own 24: none, more or a word is refused.
@Test func aRateOutsideOneToTwentyFourIsRefused() {
    for word in ["rate 0", "rate 25", "rate fast", "rate", "rate 12 6"] {
        #expect(throws: RemoteCommandError.self) { try parse(word) }
    }
}
