import Foundation
import Testing
@testable import CozyCore

private let stockholm: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
    return calendar
}()

/// The wall clock at the first command, and the world's own day, which here is the wall clock.
private let real = Date(timeIntervalSince1970: 1_800_000_000)

private func moment(after seconds: TimeInterval = 0, live: Date? = nil) -> RemoteMoment {
    let at = real.addingTimeInterval(seconds)
    return RemoteMoment(real: at, live: live ?? at, engine: 100 + seconds)
}

private func apply(_ lines: [String], to overrides: inout SceneOverrides, at m: RemoteMoment = moment()) throws {
    for line in lines { overrides.apply(try RemoteCommand.parse(line, calendar: stockholm), at: m, calendar: stockholm) }
}

private func feedInputs() -> WorldInputs {
    var inputs = WorldInputs()
    inputs.weather = Weather(temperature: 4, code: 3, cloudCover: 80, wind: 7)
    inputs.weatherAt = real.addingTimeInterval(-600)
    inputs.kp = 2
    return inputs
}

private func feedSignals() -> SceneSignals {
    var signals = SceneSignals()
    signals.waiting = .done
    signals.waitingSince = real.addingTimeInterval(-30)
    signals.contextTenths = 4
    signals.tool = .read
    signals.agents = 2
    return signals
}

@Test func leftAloneTheOverridesChangeNothing() {
    let overrides = SceneOverrides()
    #expect(overrides.clock.date(real: real) == nil)
    #expect(overrides.clock.time(engine: 42) == 42)
    #expect(overrides.signals(over: feedSignals()) == feedSignals())
    #expect(overrides.inputs(over: feedInputs(), day: real) == feedInputs())
    #expect(overrides.motion == nil && overrides.guardLevel == nil && !overrides.hud)
}

@Test func atMovesTheDayAndItRunsOnFromThere() throws {
    var overrides = SceneOverrides()
    try apply(["at 2026-12-13T07:30"], to: &overrides)
    let target = Date(timeIntervalSince1970: 1_797_143_400)
    #expect(overrides.clock.date(real: real) == target)
    #expect(overrides.clock.date(real: real.addingTimeInterval(10)) == target.addingTimeInterval(10))
    // A time of day is on the day the scene shows.
    try apply(["at 22:15"], to: &overrides)
    #expect(overrides.clock.date(real: real) == stockholm.startOfDay(for: target).addingTimeInterval(22.25 * 3600))
    // The scene's seconds are not the day's: they keep the engine's pace.
    #expect(overrides.clock.time(engine: 150) == 150)
}

@Test func nowGivesTheDayBackToTheWorld() throws {
    var overrides = SceneOverrides()
    try apply(["at 2026-12-13T07:30", "now"], to: &overrides)
    #expect(overrides.clock.date(real: real) == nil)
    // At another speed it runs on from the world's now.
    let pinned = Date(timeIntervalSince1970: 1_797_000_000)
    try apply(["speed 60", "at 03:00"], to: &overrides)
    overrides.apply(.now, at: moment(live: pinned), calendar: stockholm)
    #expect(overrides.clock.date(real: real.addingTimeInterval(2)) == pinned.addingTimeInterval(120))
}

@Test func speedCompressesTheDayFromItsMoment() throws {
    var overrides = SceneOverrides()
    try apply(["speed 1800"], to: &overrides)
    #expect(overrides.clock.date(real: real) == real)
    // A day in 48 s, as solar-clawd's demo.
    #expect(overrides.clock.date(real: real.addingTimeInterval(48)) == real.addingTimeInterval(86400))
    try apply(["at 2026-12-13T07:30"], to: &overrides, at: moment(after: 48))
    #expect(overrides.clock.date(real: real.addingTimeInterval(49))
        == Date(timeIntervalSince1970: 1_797_143_400 + 1800))
}

@Test func pauseHoldsBothClocksAndStepMovesThemOneTick() throws {
    var overrides = SceneOverrides()
    try apply(["speed 24", "pause"], to: &overrides)
    #expect(overrides.clock.isPaused)
    #expect(overrides.clock.date(real: real.addingTimeInterval(30)) == real)
    #expect(overrides.clock.time(engine: 200) == 100)
    overrides.apply(.step, at: moment(after: 5), calendar: stockholm)
    // One tick of the scene's seconds, and a tick times the speed of the day.
    #expect(overrides.clock.time(engine: 300) == 100 + 1.0 / 24)
    #expect(overrides.clock.date(real: real.addingTimeInterval(60)) == real.addingTimeInterval(1))
    // Play runs on from where they stood, without a jump.
    overrides.apply(.play, at: moment(after: 10), calendar: stockholm)
    #expect(!overrides.clock.isPaused)
    #expect(abs(overrides.clock.time(engine: 110) - (100 + 1.0 / 24)) < 1e-9)
    #expect(overrides.clock.date(real: real.addingTimeInterval(11)) == real.addingTimeInterval(1 + 24))
    // Step from running pauses first.
    overrides.apply(.step, at: moment(after: 20), calendar: stockholm)
    #expect(overrides.clock.isPaused)
}

@Test func aSignalThatHasWaitedBeganThatLongBeforeTheScenesDay() throws {
    var overrides = SceneOverrides()
    try apply(["signal asking 20"], to: &overrides)
    var signals = overrides.signals(over: feedSignals())
    #expect(signals.waiting == .asking)
    #expect(signals.waitingSince == real.addingTimeInterval(-20))
    try apply(["signal done 90"], to: &overrides)
    signals = overrides.signals(over: feedSignals())
    #expect(signals.waiting == .done && signals.waitingSince == real.addingTimeInterval(-90))
    try apply(["signal asking"], to: &overrides)
    #expect(overrides.signals(over: feedSignals()).waitingSince == real)
}

@Test func signalsOverrideTheirOwnFieldsOnly() throws {
    var overrides = SceneOverrides()
    try apply(["signal asking", "fish 7", "tool edit"], to: &overrides)
    let signals = overrides.signals(over: feedSignals())
    #expect(signals.waiting == .asking)
    #expect(signals.waitingSince == real)
    #expect(!signals.isUrgent(at: real))
    #expect(signals.contextTenths == 7)
    #expect(signals.lastTenthAt == real)
    #expect(signals.tool == .edit)
    #expect(signals.agents == 2)

    try apply(["signal urgent"], to: &overrides)
    #expect(overrides.signals(over: feedSignals()).isUrgent(at: real))
    try apply(["signal done"], to: &overrides)
    #expect(overrides.signals(over: feedSignals()).waiting == .done)
    try apply(["signal off"], to: &overrides)
    let off = overrides.signals(over: feedSignals())
    #expect(off.waiting == .none && off.waitingSince == nil)
}

@Test func commitsOverrideTheGardenAndSproutWhenTheCountRises() throws {
    var feed = feedSignals()
    feed.commits = 9
    feed.commitAt = real.addingTimeInterval(-500)
    var overrides = SceneOverrides()
    #expect(overrides.signals(over: feed).commits == 9)

    // The first count is a garden whose newest mushroom sprouts at the command's moment.
    try apply(["commits 3"], to: &overrides)
    var signals = overrides.signals(over: feed)
    #expect(signals.commits == 3)
    #expect(signals.commitAt == real)
    #expect(signals.agents == 2 && signals.contextTenths == 4)

    // The same count again is no new commit.
    try apply(["commits 3"], to: &overrides, at: moment(after: 10))
    #expect(overrides.signals(over: feed).commitAt == real)

    // A higher one is, at its own moment.
    try apply(["commits 4"], to: &overrides, at: moment(after: 20))
    signals = overrides.signals(over: feed)
    #expect(signals.commits == 4)
    #expect(signals.commitAt == real.addingTimeInterval(20))

    // A lower one, or none, is a garden that only stands there.
    try apply(["commits 2"], to: &overrides, at: moment(after: 30))
    signals = overrides.signals(over: feed)
    #expect(signals.commits == 2)
    #expect(signals.commitAt == nil)
    try apply(["commits 0"], to: &overrides, at: moment(after: 40))
    signals = overrides.signals(over: feed)
    #expect(signals.commits == 0)
    #expect(signals.commitAt == nil)

    // The full garden, risen to from an empty one.
    try apply(["commits 24"], to: &overrides, at: moment(after: 50))
    signals = overrides.signals(over: feed)
    #expect(signals.commits == 24)
    #expect(signals.commitAt == real.addingTimeInterval(50))

    // The sprout's moment is on the scene's day and moves with it.
    try apply(["at 2026-12-13T07:30"], to: &overrides, at: moment(after: 60))
    let day = overrides.clock.date(real: real.addingTimeInterval(60))!
    #expect(day.timeIntervalSince(overrides.signals(over: feed).commitAt!) == 10)

    try apply(["reset"], to: &overrides)
    #expect(overrides.signals(over: feed) == feed)
}

@Test func workOverridesSinceWhenTheAgentHasWorked() throws {
    var feed = feedSignals()
    feed.workingSince = real.addingTimeInterval(-900)
    var overrides = SceneOverrides()
    #expect(overrides.signals(over: feed).workingSince == real.addingTimeInterval(-900))
    #expect(overrides.status(at: moment(), calendar: stockholm).contains(" work=- "))

    // Three minutes of work, as of the command's moment.
    try apply(["work 3"], to: &overrides)
    #expect(overrides.signals(over: feed).workingSince == real.addingTimeInterval(-180))
    #expect(overrides.signals(over: feed).agents == 2)
    #expect(overrides.status(at: moment(), calendar: stockholm).contains(" work=3 "))
    // The work goes on: a minute and a half later it has lasted four whole minutes.
    #expect(overrides.status(at: moment(after: 90), calendar: stockholm).contains(" work=4 "))

    // Its start is on the scene's day and moves with it.
    try apply(["at 2026-12-13T07:30"], to: &overrides, at: moment(after: 60))
    let day = overrides.clock.date(real: real.addingTimeInterval(60))!
    #expect(day.timeIntervalSince(overrides.signals(over: feed).workingSince!) == 240)

    // `off` is an agent not at work, whatever the feed says.
    try apply(["work off"], to: &overrides, at: moment(after: 70))
    #expect(overrides.signals(over: feed).workingSince == nil)
    #expect(overrides.status(at: moment(after: 70), calendar: stockholm).contains(" work=off "))

    try apply(["reset"], to: &overrides)
    #expect(overrides.signals(over: feed) == feed)
}

/// The subagents of the selected tab, in place of the feed's count, until reset: each is a small klump.
@Test func agentsOverridesTheSubagents() throws {
    let feed = feedSignals()
    var overrides = SceneOverrides()
    #expect(overrides.signals(over: feed).agents == 2)
    #expect(overrides.status(at: moment(), calendar: stockholm).contains(" agents=- "))
    try apply(["agents 7"], to: &overrides)
    #expect(overrides.signals(over: feed).agents == 7)
    #expect(overrides.status(at: moment(), calendar: stockholm).contains(" agents=7 "))
    try apply(["agents 0"], to: &overrides)
    #expect(overrides.signals(over: feed).agents == 0)
    // The tab is the feed's: the remote changes the count in the tab you are in, so its trips show.
    var other = feed
    other.selected = UUID()
    #expect(overrides.signals(over: other).selected == other.selected)
    try apply(["reset"], to: &overrides)
    #expect(overrides.signals(over: feed) == feed)
}

/// A key, a welcome and a yawn are moments on the scene's day, in place of the feed's.
@Test func typedWelcomeAndYawnAreMomentsOnTheScenesDay() throws {
    var feed = feedSignals()
    feed.typedAt = real.addingTimeInterval(-400)
    feed.welcomeAt = real.addingTimeInterval(-900)
    var overrides = SceneOverrides()
    #expect(overrides.signals(over: feed) == feed)

    try apply(["typed", "welcome"], to: &overrides, at: moment(after: 5))
    var signals = overrides.signals(over: feed)
    #expect(signals.typedAt == real.addingTimeInterval(5) && signals.welcomeAt == real.addingTimeInterval(5))
    #expect(signals.yawnAt == nil)
    try apply(["yawn"], to: &overrides, at: moment(after: 8))
    #expect(overrides.signals(over: feed).yawnAt == real.addingTimeInterval(8))
    // Asked again, it is a new moment.
    try apply(["welcome"], to: &overrides, at: moment(after: 20))
    #expect(overrides.signals(over: feed).welcomeAt == real.addingTimeInterval(20))

    // They move with the day: the key is still 55 s old at the new moment.
    try apply(["at 2026-12-13T00:30"], to: &overrides, at: moment(after: 60))
    let day = overrides.clock.date(real: real.addingTimeInterval(60))!
    signals = overrides.signals(over: feed)
    #expect(day.timeIntervalSince(signals.typedAt!) == 55)
    #expect(day.timeIntervalSince(signals.welcomeAt!) == 40 && day.timeIntervalSince(signals.yawnAt!) == 52)

    try apply(["reset"], to: &overrides)
    #expect(overrides.signals(over: feed) == feed)
}

/// `compact on` is a compaction from that moment, `compact off` its end at that moment.
@Test func compactOverridesTheCompaction() throws {
    var feed = feedSignals()
    feed.compactingSince = real.addingTimeInterval(-50)
    var overrides = SceneOverrides()
    #expect(overrides.status(at: moment(), calendar: stockholm).contains(" compact=- "))

    try apply(["compact on"], to: &overrides, at: moment(after: 10))
    var signals = overrides.signals(over: feed)
    #expect(signals.compactingSince == real.addingTimeInterval(10) && signals.compactedAt == nil)
    #expect(Director.isCompacting(signals))
    #expect(overrides.status(at: moment(after: 10), calendar: stockholm).contains(" compact=on "))

    try apply(["compact off"], to: &overrides, at: moment(after: 40))
    signals = overrides.signals(over: feed)
    #expect(signals.compactingSince == real.addingTimeInterval(10) && signals.compactedAt == real.addingTimeInterval(40))
    #expect(!Director.isCompacting(signals))
    #expect(overrides.status(at: moment(after: 40), calendar: stockholm).contains(" compact=off "))

    // Its times move with the day.
    try apply(["at 2026-12-13T07:30"], to: &overrides, at: moment(after: 45))
    let day = overrides.clock.date(real: real.addingTimeInterval(45))!
    signals = overrides.signals(over: feed)
    #expect(day.timeIntervalSince(signals.compactedAt!) == 5 && day.timeIntervalSince(signals.compactingSince!) == 35)

    // `off` alone is the end of a compaction nobody saw begin: the embers.
    var embers = SceneOverrides()
    try apply(["compact off"], to: &embers)
    signals = embers.signals(over: feed)
    #expect(signals.compactingSince == nil && signals.compactedAt == real)

    try apply(["reset"], to: &overrides)
    #expect(overrides.signals(over: feed) == feed)
}

@Test func theSignalsTimesMoveWithTheDay() throws {
    var overrides = SceneOverrides()
    try apply(["signal asking"], to: &overrides)
    // A minute later the scene jumps to December: the question is still a minute old there.
    try apply(["at 2026-12-13T07:30"], to: &overrides, at: moment(after: 60))
    let day = overrides.clock.date(real: real.addingTimeInterval(60))!
    let since = overrides.signals(over: SceneSignals()).waitingSince!
    #expect(day.timeIntervalSince(since) == 60)
}

@Test func weatherOverridesWhatItGivesAndKeepsTheRest() throws {
    var overrides = SceneOverrides()
    try apply(["weather 61"], to: &overrides)
    let day = Date(timeIntervalSince1970: 1_797_143_400)
    var inputs = overrides.inputs(over: feedInputs(), day: day)
    #expect(inputs.weather == Weather(temperature: 4, code: 61, cloudCover: 80, wind: 7))
    // Fresh at the scene's day, however far that is from the wall clock.
    #expect(inputs.weatherAt == day)
    #expect(inputs.kp == 2)

    try apply(["weather 95 14 100 7"], to: &overrides)
    inputs = overrides.inputs(over: feedInputs(), day: day)
    #expect(inputs.weather == Weather(temperature: 4, code: 95, cloudCover: 100, wind: 14))
    #expect(inputs.kp == 7)

    // With no weather from the feed, the world's own defaults fill in.
    inputs = overrides.inputs(over: WorldInputs(), day: day)
    #expect(inputs.weather == Weather(temperature: 10, code: 95, cloudCover: 100, wind: 14))
    try apply(["weather 2"], to: &overrides)
    #expect(overrides.inputs(over: WorldInputs(), day: day).weather == Weather(temperature: 10, code: 2, cloudCover: 30, wind: 3))
}

/// The authoring sequence `weather 95 14` then `at 07:00` earlier on the scene's day shows the storm's wind at once,
/// not the feed's from before the weather changed.
@Test func weatherThenAnEarlierAtShowsTheNewWindAtOnce() throws {
    var overrides = SceneOverrides()
    var tracker = WorldTracker()
    func world(after seconds: TimeInterval) -> WorldSnapshot {
        let real = real.addingTimeInterval(seconds)
        let day = overrides.clock.date(real: real, live: real)
        return tracker.snapshot(
            overrides.inputs(over: feedInputs(), day: day), at: day, calendar: stockholm, themeSchedules: [])
    }
    try apply(["at 2026-12-13T16:00"], to: &overrides)
    #expect(world(after: 0).wind == 7)
    try apply(["weather 95 14"], to: &overrides, at: moment(after: 1))
    #expect(world(after: 1).wind == 7)
    try apply(["at 07:00"], to: &overrides, at: moment(after: 2))
    let morning = world(after: 2)
    #expect(morning.wind == 14)
    #expect(morning.storm && morning.stormAmount == 1)
}

private func snapshot(at date: Date) -> WorldSnapshot {
    var tracker = WorldTracker()
    return tracker.snapshot(WorldInputs(), at: date, calendar: stockholm, themeSchedules: [])
}

private let emptyDoc: SceneDoc = {
    let url = Bundle.module.url(forResource: "minimal.scene", withExtension: "json")!
    guard case .success(let doc) = SceneDocReader.read(try! Data(contentsOf: url)) else { fatalError("minimal.scene.json") }
    return doc
}()

@Test func eventForcesItsKindRoundItsLengthOrNoneAtAll() throws {
    var overrides = SceneOverrides()
    try apply(["event kite"], to: &overrides)
    let length = SkyEvents.forcedLength(of: "kite", doc: emptyDoc)
    var world = snapshot(at: real.addingTimeInterval(10))
    overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
    let kites = world.events.filter { $0.kind == "kite" }
    #expect(kites == [ActiveEvent(kind: "kite", seed: SkyEvents.forcedSeed("kite"), age: 10, length: length)])
    // It starts again when it ends, until reset.
    world = snapshot(at: real.addingTimeInterval(length + 5))
    overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
    #expect(abs((world.events.first { $0.kind == "kite" }?.age ?? -1) - 5) < 1e-6)

    try apply(["event rainbow"], to: &overrides)
    world = snapshot(at: real)
    overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
    #expect(world.rainbow)

    try apply(["event comet"], to: &overrides)
    world = snapshot(at: real)
    overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
    #expect(world.comet != nil)

    try apply(["event off"], to: &overrides)
    world = snapshot(at: real)
    world.events = [ActiveEvent(kind: "plane", seed: 1, age: 1, length: 30)]
    world.rainbow = true
    overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
    #expect(world.events.isEmpty && !world.rainbow && world.comet == nil)
}

/// `event <kind> once`: the kind shows once from its forcing, and when its length has passed the world has no event
/// at all, as after `event off`, so a `never` after the visit means what it says, until `reset` or another `event`.
@Test func anEventForcedOnceShowsOnceAndThenNone() throws {
    var overrides = SceneOverrides()
    try apply(["event kite once"], to: &overrides)
    let length = SkyEvents.forcedLength(of: "kite", doc: emptyDoc)
    let plane = ActiveEvent(kind: "plane", seed: 1, age: 1, length: 30)

    var world = snapshot(at: real.addingTimeInterval(length / 2))
    world.events = [plane]
    overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
    let kites = world.events.filter { $0.kind == "kite" }
    #expect(kites.count == 1)
    #expect(abs((kites.first?.age ?? -1) - length / 2) < 1e-6)

    for after in [length + 1, 2 * length + length / 2] {
        world = snapshot(at: real.addingTimeInterval(after))
        world.events = [plane]
        world.rainbow = true
        overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
        #expect(world.events.isEmpty && !world.rainbow && world.comet == nil, "\(after) s after the forcing")
    }

    // Another forcing begins again; a reset gives the schedules back.
    try apply(["event kite"], to: &overrides, at: moment(after: 3 * length))
    world = snapshot(at: real.addingTimeInterval(3 * length + 1))
    overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
    #expect(world.events.contains { $0.kind == "kite" })
    try apply(["event kite once", "reset"], to: &overrides)
    world = snapshot(at: real.addingTimeInterval(length + 1))
    world.events = [plane]
    overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
    #expect(world.events == [plane])
}

/// The reply to `weather` repeats the four values as they were taken, `-` for what is left to the feed, so a
/// staging's word that read a value wrong is seen in its reply.
@Test func theWeathersReplySaysWhatWasTaken() throws {
    var overrides = SceneOverrides()
    let said = overrides.apply(try RemoteCommand.parse("weather 1 15 20", calendar: stockholm), at: moment(), calendar: stockholm)
    #expect(said == "weather 1 wind 15 cloudiness 20 kp -")
    #expect(overrides.weatherReply() == said)
    try apply(["weather 95 14.5 100 7"], to: &overrides)
    #expect(overrides.weatherReply() == "weather 95 wind 14.5 cloudiness 100 kp 7")
}

/// Each forcing is a new event with the next slot's number, so scripts that share its schedule take turns over them.
@Test func eachForcingCountsItsSlot() throws {
    var overrides = SceneOverrides()
    var slots: [Int?] = []
    for (command, kind) in [("event kite", "kite"), ("event kite", "kite"), ("reset", nil), ("event plane", "plane")] {
        try apply([command], to: &overrides)
        guard let kind else { continue }
        var world = snapshot(at: real.addingTimeInterval(1))
        overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
        slots.append(world.events.first { $0.kind == kind }?.slot)
    }
    #expect(slots == [0, 1, 2])
}

@Test func motionGuardAndHUDAreHeldAsGiven() throws {
    var overrides = SceneOverrides()
    try apply(["motion light", "guard 2pt", "hud on"], to: &overrides)
    #expect(overrides.motion == .moving(light: true))
    #expect(overrides.guardLevel == .coarse)
    #expect(overrides.hud)
    try apply(["guard auto"], to: &overrides)
    #expect(overrides.guardLevel == nil)
}

@Test func resetGivesBackTheFeedsAndKeepsTheHUD() throws {
    var overrides = SceneOverrides()
    try apply(
        ["at 2026-12-13T07:30", "speed 60", "pause", "signal urgent", "fish 3", "commits 5", "tool web",
         "weather 71 2 90 5", "event plane", "motion still", "guard 1pt", "hud on", "reset"], to: &overrides)
    #expect(overrides.clock == SceneClock())
    #expect(overrides.clock.date(real: real) == nil)
    #expect(overrides.signals(over: feedSignals()) == feedSignals())
    #expect(overrides.inputs(over: feedInputs(), day: real) == feedInputs())
    var world = snapshot(at: real)
    let before = world
    overrides.adjust(&world, doc: emptyDoc, place: Astro.stockholm)
    #expect(world == before)
    #expect(overrides.motion == nil && overrides.guardLevel == nil)
    #expect(overrides.hud)
}

@Test func statusSaysEveryOverride() throws {
    var overrides = SceneOverrides()
    #expect(overrides.status(at: moment(), calendar: stockholm)
        == "at=- speed=1 paused=no signal=- swarm=- fish=- commits=- work=- agents=- compact=- tool=- weather=- event=- motion=- guard=auto hud=off place=-")
    try apply(
        ["at 2026-12-13T07:30", "speed 1800", "pause", "signal asking", "fish 3", "commits 13", "agents 4", "tool web",
         "weather 71 2", "event plane", "motion light", "guard 2pt", "hud on"], to: &overrides)
    #expect(overrides.status(at: moment(after: 5), calendar: stockholm)
        == "at=2026-12-13T07:30:00+01:00 speed=1800 paused=yes signal=asking swarm=- fish=3 commits=13 work=- agents=4 compact=- tool=web weather=71,2,-,- "
            + "event=plane motion=light guard=2pt hud=on place=-")
}

/// The remote's `conjure` is a moment on the scene's day, which the man's ten minutes are forgotten at.
@Test func conjureIsAMoment() throws {
    let feed = feedSignals()
    var overrides = SceneOverrides()
    #expect(overrides.signals(over: feed).conjureAskedAt == nil)
    try apply(["conjure"], to: &overrides, at: moment(after: 5))
    #expect(overrides.signals(over: feed).conjureAskedAt == real.addingTimeInterval(5))
    // Asked again, it is a new moment.
    try apply(["conjure"], to: &overrides, at: moment(after: 20))
    #expect(overrides.signals(over: feed).conjureAskedAt == real.addingTimeInterval(20))
    // A jump of the day leaves it where it is: he is told by the moment changing, so a moment that moved with the
    // day would be a new asking at every jump.
    try apply(["at 2026-12-13T00:30"], to: &overrides, at: moment(after: 60))
    #expect(overrides.signals(over: feed).conjureAskedAt == real.addingTimeInterval(20))
    try apply(["reset"], to: &overrides)
    #expect(overrides.signals(over: feed) == feed)
}

@Test func aRestartZeroesTheSecondsAndTheForcings() throws {
    var overrides = SceneOverrides()
    try apply(["event kite", "event kite"], to: &overrides)
    #expect(overrides.forcings == 2)
    overrides.apply(.restart, at: moment(after: 30))          // the engine's seconds are 130 there
    #expect(overrides.forcings == 0)
    #expect(overrides.clock.time(engine: 130) == 0)
    #expect(overrides.clock.time(engine: 142.5) == 12.5)
}

/// The restarted scene begins with no forced event, so a recipe's own forcings after it are its only ones; `event
/// off`, which forces nothing, stays.
@Test func aRestartForgetsTheForcedEvent() throws {
    var overrides = SceneOverrides()
    try apply(["event gust-14"], to: &overrides)
    overrides.apply(.restart, at: moment(after: 30))
    #expect(overrides.event == nil)
    try apply(["event off"], to: &overrides)
    overrides.apply(.restart, at: moment(after: 40))
    #expect(overrides.event == .nothing)
}

@Test func aResetStillKeepsTheForcings() throws {
    var overrides = SceneOverrides()
    try apply(["event kite", "reset"], to: &overrides)
    #expect(overrides.forcings == 1)
}

@Test func thePlaceIsThePinnedOneWithOrWithoutAWeather() throws {
    var overrides = SceneOverrides()
    try apply(["place 57.7,11.97"], to: &overrides)
    var inputs = overrides.inputs(over: feedInputs(), day: real)
    #expect(inputs.place.latitude == 57.7 && inputs.place.longitude == 11.97)
    #expect(inputs.weather == feedInputs().weather)
    try apply(["weather 95 14"], to: &overrides)
    inputs = overrides.inputs(over: feedInputs(), day: real)
    #expect(inputs.place.latitude == 57.7 && inputs.weather?.code == 95)
    #expect(overrides.status(at: moment()).hasSuffix(" place=57.7,11.97"))
    try apply(["reset"], to: &overrides)
    #expect(overrides.inputs(over: feedInputs(), day: real).place == feedInputs().place)
    #expect(overrides.status(at: moment()).hasSuffix(" place=-"))
}

@Test func theCaptionIsKeptUntilAReset() throws {
    var overrides = SceneOverrides()
    try apply(["caption staged: tea"], to: &overrides)
    #expect(overrides.caption == "staged: tea")
    try apply(["reset"], to: &overrides)
    #expect(overrides.caption == nil)
}

@Test func aSwarmGoesBeforeALighterWaitAndGivesWayToAHeavierOrAnOlderOne() throws {
    var o = SceneOverrides(); let m = moment()
    o.apply(.swarm(x: 300, light: .done), at: m)
    var s = o.signals(over: SceneSignals())
    #expect(s.beckon?.cue?.kind == .swarm && s.beckon?.light == .done && s.waiting == .none)
    o.apply(try RemoteCommand.parse("signal asking"), at: m)                // heavier than done
    s = o.signals(over: SceneSignals())
    #expect(s.beckon == nil && s.waiting == .asking)
    o.apply(try RemoteCommand.parse("signal off"), at: m)
    o.apply(.swarm(x: 300, light: .asking), at: m)
    o.apply(try RemoteCommand.parse("signal asking 30"), at: m)             // equal weight, and older
    #expect(o.signals(over: SceneSignals()).beckon == nil)
    o.apply(try RemoteCommand.parse("signal asking"), at: m)                // equal weight, and newer
    #expect(o.signals(over: SceneSignals()).beckon != nil)
    o.apply(.swarmOff, at: m)
    #expect(o.signals(over: SceneSignals()).beckon == nil)
}

@Test func movingTheScenesHourDoesNotMoveASwarmsStart() throws {
    var o = SceneOverrides(); let m = moment()
    o.apply(.swarm(x: 300, light: .done), at: m)
    let start = o.signals(over: SceneSignals()).beckon!.cue!.start
    #expect(start == m.real)
    o.apply(try RemoteCommand.parse("at 23:00"), at: m)
    #expect(o.signals(over: SceneSignals()).beckon!.cue!.start == start)
}

@Test func anUrgentWordWeighsMoreThanAnAskingSwarmAtOnceAndStatusNamesTheSwarm() throws {
    var o = SceneOverrides(); let m = moment()
    o.apply(.swarm(x: 300, light: .asking), at: m)
    o.apply(try RemoteCommand.parse("signal urgent"), at: m)
    #expect(o.signals(over: SceneSignals()).beckon == nil)
    #expect(o.status(at: m, calendar: stockholm).contains("swarm=asking@300"))
    o.apply(.reset, at: m)
    #expect(o.signals(over: SceneSignals()).beckon == nil)
    #expect(o.status(at: m, calendar: stockholm).contains("swarm=-"))
}

@Test func aWaitStagedAsOldAsAnAlarmWeighsUrgentAgainstAnUrgentSwarm() throws {
    var o = SceneOverrides(); let m = moment()
    o.apply(.swarm(x: 300, light: .urgent), at: m)
    o.apply(try RemoteCommand.parse("signal asking 300"), at: m)            // urgent by its age, and older
    let s = o.signals(over: SceneSignals())
    #expect(s.beckon == nil && s.waiting == .asking)
}

/// A pinned number and a fired event are laid into the signals a feed's scene is drawn with, the event at the moment
/// on the scene's day it was fired; `reset` takes both away.
@Test func aPinnedNumberAndAFiredEventReachTheSignalsUntilReset() throws {
    var overrides = SceneOverrides()
    try apply(["at 2026-12-13T07:30", "number waited 12", "fire meteor"], to: &overrides)
    let signals = overrides.signals(over: feedSignals())
    #expect(signals.numbers == ["waited": 12])
    let day = overrides.clock.date(real: real, live: real)
    #expect(signals.fired == ["meteor": day])
    try apply(["number waited off"], to: &overrides)
    #expect(overrides.signals(over: feedSignals()).numbers.isEmpty)
    try apply(["number waited 12", "reset"], to: &overrides)
    #expect(overrides.signals(over: feedSignals()) == feedSignals())
}

/// A failed turn, the limit and a pinned count are laid into the signals a feed's scene is drawn with: the failure a
/// wait that is done, the limit from the moment it was given on the scene's day with its reset ahead or unknown, and the
/// count over the feed's own; each word's `off` gives the feed's back, and `reset` takes all away.
@Test func aFailureTheLimitAndACountReachTheSignals() throws {
    var overrides = SceneOverrides()
    try apply(["at 2026-12-13T07:30", "signal failed 30", "limit 45", "count steps 5", "count sessionsAsking 2"],
        to: &overrides)
    let day = overrides.clock.date(real: real, live: real)
    var signals = overrides.signals(over: feedSignals())
    #expect(signals.failed && signals.waiting == .done && signals.waitingSince == day.addingTimeInterval(-30))
    #expect(signals.limitedSince == day && signals.limitResetAt == day.addingTimeInterval(45 * 60))
    #expect(signals.counts == ["steps": 5, "sessionsAsking": 2])
    #expect(overrides.status(at: moment(), calendar: stockholm).contains(" signal=failed "))
    try apply(["limit unknown", "count steps off", "signal done"], to: &overrides)
    signals = overrides.signals(over: feedSignals())
    #expect(signals.limitedSince == day && signals.limitResetAt == nil)
    #expect(signals.counts == ["sessionsAsking": 2])
    #expect(!signals.failed)
    // The limit's moment moves with the scene's day, as a wait's does.
    try apply(["limit 45", "at 2026-12-13T08:30"], to: &overrides)
    let later = overrides.clock.date(real: real, live: real)
    signals = overrides.signals(over: feedSignals())
    #expect(signals.limitedSince == later && signals.limitResetAt == later.addingTimeInterval(45 * 60))
    var limitedFeed = feedSignals()
    limitedFeed.limitedSince = real
    try apply(["limit off"], to: &overrides)
    #expect(overrides.signals(over: limitedFeed).limitedSince == nil)
    try apply(["reset"], to: &overrides)
    #expect(overrides.signals(over: limitedFeed) == limitedFeed)
}

/// A rate is held until `rate auto` or `reset` gives the scene back its cadences.
@Test func aRateIsHeldUntilAutoOrReset() throws {
    var overrides = SceneOverrides()
    try apply(["rate 6"], to: &overrides)
    #expect(overrides.rate == 6)
    try apply(["rate auto"], to: &overrides)
    #expect(overrides.rate == nil)
    try apply(["rate 12", "reset"], to: &overrides)
    #expect(overrides.rate == nil)
}
