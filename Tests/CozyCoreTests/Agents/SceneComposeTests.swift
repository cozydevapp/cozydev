import Foundation
import Testing
@testable import CozyCore

@Suite struct SceneComposeTests {
    let t0 = Date(timeIntervalSince1970: 2_000_000)
    var t1: Date { t0.addingTimeInterval(60) }
    var t2: Date { t0.addingTimeInterval(120) }
    var t3: Date { t0.addingTimeInterval(180) }
    var now: Date { t0.addingTimeInterval(240) }

    /// A tab whose agent asks, and a session outside any tab that works, as `AgentSumTests` makes them.
    var views: [AgentView] {
        var asking = AgentView()
        asking.key = "tab"
        asking.wait = .asking
        asking.waitingSince = t1
        asking.waitedSince = t1
        asking.alarm = TabAgent.alarm(since: t1, at: now)
        var outside = AgentView()
        outside.key = "outside"
        outside.works = true
        outside.workingSince = t0
        outside.heardAt = t2
        outside.eventAt = t2
        outside.tool = .edit
        return [asking, outside]
    }

    /// A work day that began at t0 and is at work, as `WorkDayTests` moves one.
    var workDay: WorkDay {
        var day = WorkDay()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        day.update(working: true, started: true, at: t0, calendar: calendar)
        return day
    }

    var app: AppSignals {
        AppSignals(
            gardenCommits: 3, outsideCommits: 2, commitAt: t1, outsideCommitAt: t2,
            typedAt: t1, welcomeAt: t1, workDay: workDay)
    }

    @Test func aSurfaceReadsTheSumOfEverySessionAndTheAppsPart() {
        let surface = SceneCompose.surface(views, frontSince: t0, app: app, at: now)
        var sum = AgentSum.signals(views, frontSince: t0, at: now)
        SceneCompose.finish(&sum, everySession: true, app: app)
        sum.typedAt = nil
        #expect(surface == sum)
        #expect(surface.commits == 5)
        #expect(surface.commitAt == t2)
        #expect(surface.welcomeAt == t1)
    }

    @Test func aSurfaceNeverGetsABeckonASelectedTabOrTyping() {
        let surface = SceneCompose.surface(views, frontSince: t0, app: app, at: now)
        #expect(surface.beckon == nil)
        #expect(surface.selected == nil)
        #expect(surface.typedAt == nil)
    }

    @Test func theGardenGrowsByCommitsOutsideATabOnlyWhereEverySessionCounts() {
        var tabs = SceneSignals(); SceneCompose.finish(&tabs, everySession: false, app: app)
        #expect(tabs.commits == 3)
        #expect(tabs.commitAt == t1)
        var all = SceneSignals(); SceneCompose.finish(&all, everySession: true, app: app)
        #expect(all.commits == 5)
        #expect(all.commitAt == t2)
    }

    @Test func anEmptyGardenHasNoNewestCommit() {
        var empty = app; empty.gardenCommits = 0; empty.outsideCommits = 0
        var signals = SceneSignals(); SceneCompose.finish(&signals, everySession: true, app: empty)
        #expect(signals.commits == 0)
        #expect(signals.commitAt == nil)
    }

    @Test func theGardenNeverShowsMoreThanAFullOne() {
        var many = app; many.gardenCommits = GardenState.full; many.outsideCommits = 9
        var signals = SceneSignals(); SceneCompose.finish(&signals, everySession: true, app: many)
        #expect(signals.commits == GardenState.full)
    }

    @Test func whileAPlaceIsChosenTheDayAndTheGardenCountEverySession() {
        #expect(SceneCompose.countsEverySession(source: .tabs, placeChosen: true, glyphs: true))
        #expect(!SceneCompose.countsEverySession(source: .tabs, placeChosen: false, glyphs: true))
        #expect(SceneCompose.countsEverySession(source: .all, placeChosen: false, glyphs: true))
        // The man's themes follow the window's tabs, and so does the day under them.
        #expect(!SceneCompose.countsEverySession(source: .all, placeChosen: true, glyphs: false))
    }

    @Test func theFrontsSinceMovesOnlyWhenAnotherSessionComesToTheFront() {
        var track = FrontTrack()
        #expect(track.since(views[0], at: t0) == t0)
        #expect(track.since(views[0], at: t1) == t0)
        #expect(track.since(views[1], at: t2) == t2)
        #expect(track.since(nil, at: t3) == t3)
    }
}
