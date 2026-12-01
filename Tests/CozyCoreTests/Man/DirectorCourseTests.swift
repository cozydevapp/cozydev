import Foundation
import Testing
@testable import CozyCore

/// A thing that runs its course (`LayerItem.runsItsCourse`) reads its condition once, as the step that shows it begins,
/// and is then shown to its end, whatever its condition says later and however the script that showed it ends:
/// Mountain Hut's snowballs vanished mid-slope when the compaction ended while they rolled.
@Suite struct DirectorCourseTests {
    typealias Rig = DirectorTests.Rig

    /// How long `roll` takes, the course of what rolls on it.
    static let course = 12.0

    /// A grill of a look of 1 s and then 2 s that shows the ball and the pebble, its last step held while the
    /// compaction lasts.
    static let grill = SceneScript(steps: [
        ScriptStep(seconds: 1, pose: .stand), ScriptStep(seconds: 2, pose: .grill, show: ["ball", "pebble"]),
    ])

    /// The waits suite's doc with `scripts`, and a layer of the ball, which runs its course on `roll` while any of the
    /// context is left, and the pebble, which does so only from four tenths.
    static func doc(keyed: String? = nil, scripts: [String: SceneScript]) -> SceneDoc {
        var d = DirectorWaitsTests.doc(keyed: keyed, scripts: scripts)
        d.tracks["roll"] = Track(loop: 600, keys: [TrackKey(t: 0, place: "pier"), TrackKey(t: course, place: "bench")])
        d.layers = [
            LayerDoc(name: "things", kind: .sprites, cadence: 1, items: [
                LayerItem(id: "ball", sprite: "ball", track: "roll", when: DirectorTests.cond("not-tenths:0"),
                    hidden: true, runsItsCourse: true),
                LayerItem(id: "pebble", sprite: "pebble", track: "roll",
                    when: DirectorTests.cond("not-tenths:0", "not-tenths:1", "not-tenths:2", "not-tenths:3"),
                    hidden: true, runsItsCourse: true),
            ])
        ]
        return d
    }

    static func compacted(_ r: inout Rig, from since: Double, to until: Double) -> DirectorOutput {
        DirectorWaitsTests.compacted(&r, from: since, to: until)
    }

    /// Ticks until the ball is first shown, and returns since when.
    static func untilTheBall(_ r: inout Rig, from since: Double, to until: Double) throws -> Double {
        var o = compacted(&r, from: since, to: until)
        while !o.shown.contains("ball"), r.t < 30 { o = compacted(&r, from: since, to: until) }
        return try #require(o.shownSince["ball"], "the ball is never shown")
    }

    @Test func aThingOnItsCourseOutlivesItsCondition() throws {
        var r = Rig(Self.doc(scripts: ["grill": Self.grill]))
        r.signals.contextTenths = 3
        let since = try Self.untilTheBall(&r, from: 0.5, to: 60)
        r.signals.contextTenths = 0
        var o = Self.compacted(&r, from: 0.5, to: 60)
        while r.t < since + Self.course - 1.0 / 24 {
            #expect(o.shown.contains("ball") && o.onCourse.contains("ball"), "on its way at \(r.t)")
            #expect(o.shownSince["ball"] == since, "from the step that showed it, at \(r.t)")
            o = Self.compacted(&r, from: 0.5, to: 60)
        }
        while r.t < since + Self.course + 1.0 / 24 { o = Self.compacted(&r, from: 0.5, to: 60) }
        #expect(!o.shown.contains("ball") && !o.onCourse.contains("ball"), "gone at its end, though the grill holds on")
    }

    @Test func aThingOnItsCourseOutlivesTheGrill() throws {
        var r = Rig(Self.doc(scripts: ["grill": Self.grill]))
        r.signals.contextTenths = 3
        let since = try Self.untilTheBall(&r, from: 0.5, to: 2)
        var o = Self.compacted(&r, from: 0.5, to: 2)
        var letGo: Double?
        while r.t < since + Self.course - 1.0 / 24 {
            if r.t >= 2 { r.signals.contextTenths = 0 }
            if letGo == nil, o.script != "grill" { letGo = r.t }
            #expect(o.shown.contains("ball"), "on its way at \(r.t)")
            o = Self.compacted(&r, from: 0.5, to: 2)
        }
        let went = try #require(letGo, "the grill was never let go")
        #expect(went < since + Self.course - 1, "the grill went at \(went), before the ball's end")
        while r.t < since + Self.course + 1.0 / 24 { o = Self.compacted(&r, from: 0.5, to: 2) }
        #expect(!o.shown.contains("ball"), "gone at its end")
    }

    @Test func aThingOnItsCourseOutlivesAScriptTheAlarmLetsGo() throws {
        let reel = SceneScript(steps: [
            ScriptStep(seconds: 2, place: "bench", pose: .stand, show: ["ball"]), ScriptStep(seconds: 10, pose: .stand),
        ])
        var r = Rig(Self.doc(keyed: "reel", scripts: ["reel": reel]))
        r.signals.contextTenths = 3
        var o = DirectorWaitsTests.next(&r)
        while o.script != "reel", r.t < 5 { o = DirectorWaitsTests.next(&r) }
        let started = r.t
        while !o.shown.contains("ball"), r.t < 30 { o = DirectorWaitsTests.next(&r) }
        let since = try #require(o.shownSince["ball"])
        #expect(since > started + 0.5, "the step began as he got to the bench, \(since), not as the reel began, \(started)")
        while r.t < since + 1 { o = DirectorWaitsTests.next(&r) }
        r.ask(.asking)
        while r.t < since + Self.course - 1.0 / 24 {
            o = DirectorWaitsTests.next(&r)
            #expect(o.shown.contains("ball"), "on its way at \(r.t)")
        }
        #expect(o.routine == "alarm" && o.script == nil, "the alarm let the reel go: \(o.routine ?? "nil")")
        while r.t < since + Self.course + 1.0 / 24 { o = DirectorWaitsTests.next(&r) }
        #expect(!o.shown.contains("ball"), "gone at its end")
    }

    @Test func aThingWhoseConditionFailsAsTheStepBeginsIsNotShown() throws {
        var r = Rig(Self.doc(scripts: ["grill": Self.grill]))
        r.signals.contextTenths = 3
        let since = try Self.untilTheBall(&r, from: 0.5, to: 60)
        var o = Self.compacted(&r, from: 0.5, to: 60)
        while r.t < since + 1 {
            #expect(!o.shown.contains("pebble"), "three tenths do not set the pebble going: \(r.t)")
            o = Self.compacted(&r, from: 0.5, to: 60)
        }
        r.signals.contextTenths = 5
        while r.t < since + 6 {
            o = Self.compacted(&r, from: 0.5, to: 60)
            #expect(!o.shown.contains("pebble"), "nor do five, read after its step began: \(r.t)")
            #expect(o.shown.contains("ball"), "the ball rolls: \(r.t)")
        }
    }

    @Test func aShowingPastItsCoursesEndIsNotShown() {
        var r = Rig(Self.doc(scripts: ["grill": Self.grill]))
        r.signals.contextTenths = 3
        // A compaction begun 60 s before: the grill starts past its steps, all of them begun in one update.
        var grilled = false
        while r.t < 10 {
            let o = Self.compacted(&r, from: -60, to: 60)
            if o.script == "grill" { grilled = true }
            #expect(!o.shown.contains("ball"), "a showing past its end is not shown: \(r.t)")
        }
        #expect(grilled, "the grill ran")
    }

    @Test func aNewShowingDoesNotStartACourseOver() throws {
        var r = Rig(Self.doc(scripts: ["grill": Self.grill]))
        r.signals.contextTenths = 3
        func step(_ r: inout Rig) -> DirectorOutput {
            r.t + 1.0 / 24 < 5 ? Self.compacted(&r, from: 0.5, to: 1) : Self.compacted(&r, from: 5, to: 60)
        }
        var o = step(&r)
        while !o.shown.contains("ball"), r.t < 30 { o = step(&r) }
        let since = try #require(o.shownSince["ball"])
        var again = false
        while r.t < since + Self.course - 1.0 / 24 {
            o = step(&r)
            if r.t > 6.5, o.script == "grill" { again = true }
            #expect(o.shownSince["ball"] == since, "the course goes on from \(since) at \(r.t)")
        }
        #expect(again, "a second grill showed it while it ran")
        while r.t < since + Self.course + 6 {
            o = step(&r)
            #expect(!o.shown.contains("ball"), "not shown again for the showing used up while it ran: \(r.t)")
        }
    }

    @Test func aLaterStepThatHidesItEndsItsCourse() throws {
        let grill = SceneScript(steps: [
            ScriptStep(seconds: 1, pose: .stand), ScriptStep(seconds: 2, pose: .grill, show: ["ball"]),
            ScriptStep(seconds: 2, pose: .grill, hide: ["ball"]),
        ])
        var r = Rig(Self.doc(scripts: ["grill": grill]))
        r.signals.contextTenths = 3
        let since = try Self.untilTheBall(&r, from: 0.5, to: 60)
        var o = Self.compacted(&r, from: 0.5, to: 60)
        while r.t < since + 2 - 1.0 / 24 {
            #expect(o.shown.contains("ball"), "on its way at \(r.t)")
            o = Self.compacted(&r, from: 0.5, to: 60)
        }
        while r.t < since + 2 + 1.0 / 24 { o = Self.compacted(&r, from: 0.5, to: 60) }
        #expect(!o.shown.contains("ball"), "the step that hides it ended its course")
    }

    /// `/code-review high`: a step back smaller than the clock's slack (a still frame timed a little behind the last
    /// moving one) just as the push showed the ball ended its course but kept its showing judged, so the ball was
    /// never drawn for the rest of that toppling.
    @Test func aSmallStepBackDoesNotUseUpAShowing() throws {
        var r = Rig(Self.doc(scripts: ["grill": Self.grill]))
        r.signals.contextTenths = 3
        let since = try Self.untilTheBall(&r, from: 0.5, to: 60)
        func update(_ r: inout Rig, at t: Double) -> DirectorOutput {
            r.director.update(world: DirectorTests.world(t), signals: r.signals, at: t)
        }
        _ = update(&r, at: since - 0.05)
        var o = update(&r, at: since + 0.5)
        #expect(o.shown.contains("ball") && o.shownSince["ball"] == since, "the ball rolls from \(since) after the step back")
        o = update(&r, at: since + 3)
        #expect(o.shown.contains("ball"), "and on")
    }

    @Test func aCourseEndsWhenTheClockGoesBack() throws {
        var r = Rig(Self.doc(scripts: ["grill": Self.grill]))
        r.signals.contextTenths = 3
        let since = try Self.untilTheBall(&r, from: 0.5, to: 60)
        while r.t < since + 3 { _ = Self.compacted(&r, from: 0.5, to: 60) }
        func update(_ r: inout Rig, at t: Double) -> DirectorOutput {
            r.director.update(world: DirectorTests.world(t), signals: r.signals, at: t)
        }
        let back = update(&r, at: since - 0.5)
        #expect(!back.shown.contains("ball"), "not shown before its course began")
        var t = since - 0.5
        var o = back
        while t < since + 1 {
            t += 1.0 / 24
            o = update(&r, at: t)
        }
        #expect(o.shown.contains("ball") && o.shownSince["ball"] == since, "it runs its course again from \(since)")
    }
}
