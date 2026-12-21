import Foundation
import Testing
@testable import CozyCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)

@Test func signalsParse() throws {
    let s = try SceneSignals.parse("asking,fish=6,grill", now: now)
    #expect(s.waiting == .asking)
    #expect(s.contextTenths == 6)
    #expect(s.compactingSince == now)
    #expect(try SceneSignals.parse(" tool=edit , agents=3 ", now: now).agents == 3)
    #expect(try SceneSignals.parse("", now: now) == SceneSignals())
}

@Test func urgentAfterTwoMinutes() {
    var s = SceneSignals()
    s.waiting = .asking
    s.waitingSince = now.addingTimeInterval(-119)
    #expect(!s.isUrgent(at: now))
    s.waitingSince = now.addingTimeInterval(-120)
    #expect(s.isUrgent(at: now))
    s.waiting = .done
    s.waitingSince = now.addingTimeInterval(-300)
    #expect(!s.isUrgent(at: now))
}

@Test func unknownSignalWordThrows() {
    #expect(throws: SceneSignalsError(word: "askin")) { try SceneSignals.parse("asking,askin", now: now) }
    #expect(throws: SceneSignalsError(word: "fish=11")) { try SceneSignals.parse("fish=11", now: now) }
    #expect(throws: SceneSignalsError(word: "tool=x")) { try SceneSignals.parse("tool=x", now: now) }
}

@Test func commitsAndSproutWords() throws {
    let garden = try SceneSignals.parse("commits=5,sprout", now: now)
    #expect(garden.commits == 5)
    #expect(garden.commitAt == now)
    // A garden that only stands there: a count and no moment.
    let grown = try SceneSignals.parse("commits=24", now: now)
    #expect(grown.commits == 24)
    #expect(grown.commitAt == nil)
    #expect(try SceneSignals.parse("commits=0", now: now) == SceneSignals())
    #expect(SceneSignals().commits == 0 && SceneSignals().commitAt == nil)
    for word in ["commits=25", "commits=-1", "commits=x", "commits=", "commits", "sprout=1"] {
        #expect(throws: SceneSignalsError(word: word), "\(word)") { try SceneSignals.parse(word, now: now) }
    }
}

@Test func workWordSaysHowLongTheAgentHasWorked() throws {
    #expect(try SceneSignals.parse("work=4", now: now).workingSince == now.addingTimeInterval(-240))
    #expect(try SceneSignals.parse("work=2.5,commits=3", now: now).workingSince == now.addingTimeInterval(-150))
    #expect(try SceneSignals.parse("work=0", now: now).workingSince == now)
    #expect(SceneSignals().workingSince == nil)
    for word in ["work=-1", "work=x", "work=", "work", "work=1441", "work=nan", "work=inf"] {
        #expect(throws: SceneSignalsError(word: word), "\(word)") { try SceneSignals.parse(word, now: now) }
    }
}

/// The three the man does of his own accord that a word can ask for, each a moment, `now`.
@Test func typedWelcomeAndYawnWords() throws {
    let s = try SceneSignals.parse("typed,welcome,yawn", now: now)
    #expect(s.typedAt == now && s.welcomeAt == now && s.yawnAt == now)
    #expect(try SceneSignals.parse("welcome", now: now).typedAt == nil)
    #expect(try SceneSignals.parse("yawn", now: now).welcomeAt == nil)
    #expect(SceneSignals().typedAt == nil && SceneSignals().welcomeAt == nil && SceneSignals().yawnAt == nil)
    // A compaction's end at its own moment after `now`, for a run that walks past it.
    let packed = try SceneSignals.parse("grill,compacted=25", now: now)
    #expect(packed.compactingSince == now && packed.compactedAt == now.addingTimeInterval(25))
    for word in ["typed=1", "welcome=now", "yawn=2", "yawns", "compacted", "compacted=0", "compacted=-1", "compacted=3601", "compacted=x"] {
        #expect(throws: SceneSignalsError(word: word), "\(word)") { try SceneSignals.parse(word, now: now) }
    }
}

/// The subagents' count, and for a run that walks the scene the moment they are done, after `now`.
@Test func agentsAndTheirWayHome() throws {
    let out = try SceneSignals.parse("agents=7", now: now)
    #expect(out.agents == 7 && out.agentsHomeAt == nil && out.selected == nil)
    let back = try SceneSignals.parse("agents=3,home=4.5", now: now)
    #expect(back.agents == 3 && back.agentsHomeAt == now.addingTimeInterval(4.5))
    for word in ["agents=8", "agents=-1", "agents=x", "home", "home=0", "home=-1", "home=3601", "home=x"] {
        #expect(throws: SceneSignalsError(word: word), "\(word)") { try SceneSignals.parse(word, now: now) }
    }
}

/// The windows are told of a key only when it is a minute newer than the one they know of.
@Test func aKeyIsToldOnceAMinute() {
    #expect(SceneSignals.tellsTyped(at: now, after: nil))
    #expect(!SceneSignals.tellsTyped(at: now.addingTimeInterval(0.2), after: now))
    #expect(!SceneSignals.tellsTyped(at: now.addingTimeInterval(59.9), after: now))
    #expect(SceneSignals.tellsTyped(at: now.addingTimeInterval(60), after: now))
    // A clock set back: the next key is told, so the scene never waits for the old time to come round again.
    #expect(SceneSignals.tellsTyped(at: now.addingTimeInterval(-5), after: now))
}

@Test func urgentWordBacksdatesWaiting() throws {
    let s = try SceneSignals.parse("urgent", now: now)
    #expect(s.isUrgent(at: now))
}

@Test func swarmWord() throws {
    for text in ["beckon=300,swarm", "swarm,beckon=300"] {
        let cue = try #require(try SceneSignals.parse(text, now: now).beckon?.cue)
        #expect(cue.kind == .swarm)
        #expect(cue.start == now)
        #expect(cue.tab == UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)))
        #expect(!cue.still)
    }
    #expect(try SceneSignals.parse("beckon=300", now: now).beckon?.cue == nil)
    #expect(throws: SceneSignalsError(word: "swarm")) { try SceneSignals.parse("swarm", now: now) }
}

/// How many of the commits stood before the run, for a shot of the conjuring: the rest wait for him.
@Test func upIsRead() throws {
    let waiting = try SceneSignals.parse("commits=12,up=0,sprout", now: now)
    #expect(waiting.commits == 12 && waiting.gardenUp == 0 && waiting.commitAt == now)
    // Wherever it stands among the words, and as many as the commits at most.
    #expect(try SceneSignals.parse("up=5,commits=5", now: now).gardenUp == 5)
    #expect(try SceneSignals.parse("up=0", now: now).gardenUp == 0)
    #expect(try SceneSignals.parse("commits=24,up=24", now: now).gardenUp == 24)
    // Nobody says unless the word does: the app never does.
    #expect(SceneSignals().gardenUp == nil && SceneSignals().conjureAskedAt == nil)
    #expect(try SceneSignals.parse("commits=3,sprout", now: now).gardenUp == nil)
    for word in ["up=25", "up=-1", "up=x", "up=", "up", "up=1.5", "up=9999999999999999999999"] {
        #expect(throws: SceneSignalsError(word: word), "\(word)") { try SceneSignals.parse(word, now: now) }
    }
}

@Test func upAboveTheCommitsIsAnError() {
    #expect(throws: SceneSignalsError(word: "up=5")) { try SceneSignals.parse("commits=4,up=5", now: now) }
    #expect(throws: SceneSignalsError(word: "up=5")) { try SceneSignals.parse("up=5,commits=4,sprout", now: now) }
    #expect(throws: SceneSignalsError(word: "up=1")) { try SceneSignals.parse("up=1", now: now) }
}

@Test func aTenthFromBeforeTheTabWasSelectedIsNotSeen() {
    let at = Date(timeIntervalSince1970: 100)
    #expect(SceneSignals.tenthSeen(at, selectedSince: at.addingTimeInterval(1)) == nil)
    #expect(SceneSignals.tenthSeen(at, selectedSince: at) == at)
    #expect(SceneSignals.tenthSeen(at, selectedSince: nil) == at)
    #expect(SceneSignals.tenthSeen(nil, selectedSince: at) == nil)
}

@Test func theStudiosWordsPinNumbersAndFireEvents() throws {
    let s = try SceneSignals.parse("waited=12,worked=3.5,on=meteor", now: now)
    #expect(s.numbers == ["waited": 12, "worked": 3.5])
    #expect(s.fired == ["meteor": now])
    #expect(throws: SceneSignalsError(word: "waited=soon")) { try SceneSignals.parse("waited=soon", now: now) }
    #expect(throws: SceneSignalsError(word: "on=")) { try SceneSignals.parse("on=", now: now) }
    // Only the studio's eight numbers are pinned by name: any other is refused as any unknown word is.
    #expect(throws: SceneSignalsError(word: "wind=3")) { try SceneSignals.parse("wind=3", now: now) }
}

/// Every hook event moves the wait's, the activity's and the work day's stamps; a window whose scene reads no number
/// is not asked again for those alone, and is for anything else that changes with them.
@Test func aChangeOfTheNumbersStampsAloneIsToldApart() {
    var before = SceneSignals()
    before.agents = 1
    var after = before
    after.waitedSince = now
    after.activityAt = now
    after.tabsWorking = true
    after.worked = 1_800
    after.workedSince = now
    #expect(after != before)
    #expect(after.differsOnlyInNumbers(from: before))
    after.tool = .edit
    #expect(!after.differsOnlyInNumbers(from: before))
    var day = before
    day.newDayAt = now
    #expect(!day.differsOnlyInNumbers(from: before))
}

/// The studio's words set each new signal: a failed turn (a wait that is done), the limit with its reset ahead or
/// unknown, a plan, the sessions' counts, and the three new numbers pinned by name.
@Test func theStudiosWordsSetEachNewSignal() throws {
    let failed = try SceneSignals.parse("failed", now: now)
    #expect(failed.failed && failed.waiting == .done && failed.waitingSince == now)
    let limited = try SceneSignals.parse("limited=45", now: now)
    #expect(limited.limitedSince == now && limited.limitResetAt == now.addingTimeInterval(45 * 60))
    let unknown = try SceneSignals.parse("limited", now: now)
    #expect(unknown.limitedSince == now && unknown.limitResetAt == nil)
    let plan = try SceneSignals.parse("steps=5,stepsDone=2", now: now)
    #expect(plan.steps == 5 && plan.stepsDone == 2)
    let sessions = try SceneSignals.parse(
        "sessions=4,sessionsWorking=1,sessionsAsking=2,sessionsDone=1,sessionsFailed=1,background=3", now: now)
    #expect(sessions.sessions.all == 4 && sessions.sessions.working == 1 && sessions.sessions.asking == 2)
    #expect(sessions.sessions.done == 1 && sessions.sessions.failed == 1 && sessions.sessions.background == 3)
    #expect(try SceneSignals.parse("quiet=12,progress=0.5,reset=30", now: now).numbers
        == ["quiet": 12, "progress": 0.5, "reset": 30])
    for word in ["sessionsAsking=8", "steps=100", "limited=soon", "limited=-1", "background=-1"] {
        #expect(throws: SceneSignalsError(word: word)) { try SceneSignals.parse(word, now: now) }
    }
}

/// The world's new numbers are pinned by their names, and `kpKnown` by its bare word; a word nobody knows still throws.
@Test func theNewNumbersAndAtomsArePinnedByTheirWords() {
    let s = try? SceneSignals.parse("sunLongitude=12.5,kpKnown,kp=4", now: now)
    #expect(s?.numbers == ["sunLongitude": 12.5, "kp": 4])
    #expect(s?.heldAtoms == ["kpKnown"])
    let all = [
        "sunLatitude", "sunLongitude", "sunBearing", "sunElevation", "moonLatitude", "moonLongitude", "starsLongitude",
        "season", "placeLatitude", "placeLongitude", "kp",
    ]
    let pinned = try? SceneSignals.parse(all.map { $0 + "=1" }.joined(separator: ","), now: now)
    #expect(pinned?.numbers.count == all.count)
    #expect(throws: SceneSignalsError(word: "kpKnow")) { try SceneSignals.parse("kpKnow", now: now) }
    #expect(throws: SceneSignalsError(word: "kpKnown=1")) { try SceneSignals.parse("kpKnown=1", now: now) }
}

/// More steps done than the plan has is no plan, wherever the two words stand.
@Test func moreStepsDoneThanStepsIsRefused() {
    #expect(throws: SceneSignalsError(word: "stepsDone=6")) { try SceneSignals.parse("steps=5,stepsDone=6", now: now) }
    #expect(throws: SceneSignalsError(word: "stepsDone=6")) { try SceneSignals.parse("stepsDone=6,steps=5", now: now) }
}

/// The quiet's stamp moves on every event of a session that works; a window whose scene reads no number is not asked
/// again for it alone, and is for a stall's other signals.
@Test func aQuietThatMovesAloneAsksNoSceneThatReadsNoNumber() {
    var before = SceneSignals()
    before.quietSince = now.addingTimeInterval(-60)
    var after = before
    after.quietSince = now
    #expect(after != before)
    #expect(after.differsOnlyInNumbers(from: before))
    after.limitedSince = now
    #expect(!after.differsOnlyInNumbers(from: before))
}
