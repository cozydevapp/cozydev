import Foundation
import Testing
@testable import CozyCore

/// What an alarm's script lets go (`DirectorOutput.aloft`): each showing of a thing that runs its course starts a
/// course of its own, several are up at once as the rounds go on, and each keeps the light it had in his hands. What
/// he holds shows the alarm's light as it is now (`DirectorOutput.itemLights`), from the step that lights it.
@Suite struct DirectorAloftTests {
    typealias Rig = DirectorTests.Rig
    typealias Script = DirectorAlarmScriptTests

    static let tick = 1.0 / 24

    static func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-6 }

    /// The question asked at 5 s, and the time he stands at its place: the first let-go is 8 s later.
    static func asked(_ r: inout Rig) -> Double {
        _ = r.at(5)
        r.ask(.asking)
        return Script.arrive(&r)
    }

    @Test func aThingLetGoRisesOnItsOwnClock() {
        var r = Rig(Script.doc())
        let t0 = Self.asked(&r)
        _ = r.at(t0 + 8)
        var sawLater = false
        while r.t < t0 + 36 {
            let o = r.at(r.t + Self.tick)
            let first = (o.aloft["risen"] ?? []).first { Self.near($0.since, t0 + 8) }
            if r.t < t0 + 33 - 1e-6 {
                #expect(first?.number == 0, "the first let-go is up at \(r.t)")
                if (o.aloft["risen"] ?? []).count > 1 { sawLater = true }
            } else {
                #expect(first == nil, "its course is over at \(r.t)")
            }
        }
        #expect(sawLater, "the rounds that follow let go others while it is up")
    }

    @Test func aSecondIsLetGoWhileTheFirstIsUp() throws {
        var r = Rig(Script.doc())
        let t0 = Self.asked(&r)
        let o = r.at(t0 + 18.5)
        let up = try #require(o.aloft["risen"])
        #expect(up.count == 2)
        #expect(up.map(\.number) == [0, 1])
        #expect(Self.near(up[0].since, t0 + 8) && Self.near(up[1].since, t0 + 18), "\(up.map(\.since))")
        #expect(o.shown.contains("risen") && o.onCourse.contains("risen"))
        #expect(o.shownSince["risen"].map { Self.near($0, t0 + 18) } == true, "the newest's showing")
        #expect(r.at(t0 + 28.5).aloft["risen"]?.count == 3)
    }

    @Test func whatIsUpOutlivesTheAnswer() {
        var r = Rig(Script.doc())
        let t0 = Self.asked(&r)
        Script.answer(&r, at: t0 + 9)
        while r.t < t0 + 35 {
            let o = r.at(r.t + Self.tick)
            if Script.from(r, t0 + 10) { #expect(o.script == nil, "he is let go at \(r.t)") }
            let up = o.aloft["risen"] ?? []
            if r.t < t0 + 33 - 1e-6 {
                #expect(up.count == 1 && up.first.map { Self.near($0.since, t0 + 8) } == true, "up at \(r.t)")
                #expect(o.shown.contains("risen"), "and shown at \(r.t)")
            } else {
                #expect(up.isEmpty && !o.shown.contains("risen"), "its course is over at \(r.t)")
            }
        }
    }

    @Test func oneMoreThanTheCapEndsTheOldest() throws {
        // Validation refuses a 45 s course for a question's script; it stands in for asking and answering often (call 8).
        var r = Rig(Script.doc(course: 45))
        let t0 = Self.asked(&r)
        let up = try #require(r.at(t0 + 48.5).aloft["risen"])
        #expect(up.count == SceneDocReader.Caps.aloft)
        #expect(up.first?.number == 1, "the first let-go is ended: \(up.map(\.number))")
    }

    @Test func aThingKeepsTheLightItHadInHisHands() throws {
        var r = Rig(Script.doc())
        let t0 = Self.asked(&r)
        #expect(r.at(t0 + 15).shown.contains("full"), "in the second round's held step")
        r.signals.waitingSince = r.signals.waitingSince!.addingTimeInterval(-SceneSignals.urgentAfter)
        let o = r.at(r.t + Self.tick)
        #expect(o.itemLights["full"] == .urgent)
        let first = try #require(o.aloft["risen"]?.first)
        #expect(Self.near(first.since, t0 + 8) && first.light == .asking)
        let up = try #require(r.at(t0 + 18.5).aloft["risen"])
        #expect(up.map(\.light) == [.asking, .urgent])
    }

    @Test func whatHeHasNotLitShowsNoLight() {
        var r = Rig(Script.doc())
        let t0 = Self.asked(&r)
        let readying = r.at(t0 + 10.5)
        #expect(readying.light == .asking && readying.shown.contains("prep"))
        #expect(readying.itemLights["prep"] == nil)
        let lit = r.at(t0 + 13.5)
        #expect(lit.shown.contains("prep"))
        #expect(lit.itemLights["prep"] == .asking)
    }

    @Test func anEndKeepsTheLightItBeganIn() throws {
        var r = Rig(Script.doc())
        let t0 = Self.asked(&r)
        #expect(r.at(t0 + 4.5).itemLights["full"] == .asking)
        Script.answer(&r, at: t0 + 5, .done)
        let ending = r.at(t0 + 5)
        #expect(ending.light == .done, "the output's light is done's")
        let entry = try #require(ending.aloft["risen"]?.first)
        #expect(Self.near(entry.since, t0 + 5))
        #expect(entry.light == .asking, "let go in the light the end began in")
        let next = r.at(t0 + 10.5)
        #expect(next.script == "launch" && next.shown.contains("prep"), "done's run in its lit step")
        #expect(next.itemLights["prep"] == .done)
        #expect(next.aloft["risen"]?.first?.light == .asking)
    }

    @Test func theLightStandingBeforeHimShowsTheAlarmsLight() {
        var r = Rig(Script.doc())
        _ = r.at(5)
        r.signals.waiting = .asking
        r.signals.waitingSince = DirectorTests.date(5 - 20)
        var sawRun = false
        while r.t < 30 {
            let o = r.at(r.t + Self.tick)
            guard o.man.pose == .run else { continue }
            sawRun = true
            #expect(o.shown.contains("prep"))
            #expect(o.itemLights["prep"] == .asking, "the light stands before him at \(r.t)")
        }
        #expect(sawRun)
    }

    /// A round whose first step hides what the last round let go: what is in the air stays up, and is not hidden.
    @Test func aRoundThatHidesItKeepsWhatIsUp() throws {
        var doc = Script.doc()
        doc.scripts["launch"]!.steps[0].hide = ["risen"]
        var r = Rig(doc)
        let t0 = Self.asked(&r)
        let o = r.at(t0 + 10.5)
        #expect(o.man.pose == .light, "in the second round's first step")
        let up = try #require(o.aloft["risen"])
        #expect(up.count == 1 && Self.near(up[0].since, t0 + 8))
        #expect(o.shown.contains("risen"))
        #expect(!o.hiddenItems.contains("risen"))
    }

    /// Review Focus 2.
    @Test func aResizeKeepsWhatIsUp() throws {
        let doc = Script.doc()
        var r = Rig(doc)
        let t0 = Self.asked(&r)
        _ = r.at(t0 + 12)
        r.director.resize(DirectorTests.graph(doc, width: 700))
        let up = try #require(r.at(r.t + Self.tick).aloft["risen"])
        #expect(up.count == 1)
        #expect(up.first.map { Self.near($0.since, t0 + 8) && $0.number == 0 } == true)
    }

    // MARK: The alarm's tail

    static func near(_ a: Double?, _ b: Double) -> Bool { a.map { near($0, b) } ?? false }

    /// The question asked at 5 s, ticked until he stands at its place, with the tail nil on his way; that time.
    static func arrivesWithNoTail(_ r: inout Rig) -> Double {
        #expect(r.at(5).alarmTail == nil, "before the question")
        r.ask(.asking)
        func there(_ o: DirectorOutput) -> Bool {
            o.routine == "alarm" && !o.man.hidden && o.man.place == "pier" && ![.run, .walk, .turn].contains(o.man.pose)
        }
        var o = r.at(r.t + Self.tick)
        while !there(o), r.t < 60 {
            #expect(o.alarmTail == nil, "nothing to play while he runs, at \(r.t)")
            o = r.at(r.t + Self.tick)
        }
        return r.t
    }

    @Test func theTailIsWhatTheEndAndWhatIsUpWouldNeed() {
        var r = Rig(Script.doc())
        let t0 = Self.arrivesWithNoTail(&r)
        // In the held step: 2 s of letting go after it, and then the 25 s of what that lets go.
        #expect(Self.near(r.at(t0 + 4.5).alarmTail, 27), "\(String(describing: r.last?.alarmTail))")
        Script.answer(&r, at: t0 + 5)
        #expect(Self.near(r.last?.alarmTail, 27), "still held just before the answer")
        // The thing let go on the answer's update has its whole course left, more than the end's 2 s.
        let answered = r.at(t0 + 5)
        #expect(Self.near(answered.alarmTail, 25), "\(String(describing: answered.alarmTail))")
        #expect(!answered.alarmRests)
        #expect(Self.near(r.at(t0 + 20).alarmTail, 10), "\(String(describing: r.last?.alarmTail))")
        while r.t < t0 + 31 {
            let o = r.at(r.t + Self.tick)
            if Script.from(r, t0 + 30) { #expect(o.alarmTail == nil, "nothing left at \(r.t)") }
        }

        // Answered before the light: the way back over what has played of the steps before it.
        var early = Rig(Script.doc())
        let e0 = Self.arrivesWithNoTail(&early)
        Script.answer(&early, at: e0 + 1.5)
        let back = early.at(e0 + 1.5)
        #expect(Self.near(back.alarmTail, 0.5), "\(String(describing: back.alarmTail))")
        while early.t < e0 + 3 {
            let o = early.at(early.t + Self.tick)
            if Script.from(early, e0 + 2) { #expect(o.alarmTail == nil, "back in the basket at \(early.t)") }
        }
    }

    @Test func pastFiveMinutesHeRestsOnceHeHoldsTheLightAndNothingIsUp() throws {
        var r = Rig(Script.doc())
        _ = Script.asked(&r)
        let past = 5 + Director.sweep
        _ = r.at(past)
        var restsFrom: Double?
        while r.t < past + 60 {
            let o = r.at(r.t + Self.tick)
            #expect(o.routine == "alarm" && o.light != .off, "the question still waits at \(r.t)")
            if !o.aloft.isEmpty || !o.shown.contains("full") {
                #expect(!o.alarmRests, "a round runs or a thing is up at \(r.t)")
            }
            if o.alarmRests {
                if restsFrom == nil { restsFrom = r.t }
                #expect(Self.near(o.alarmTail, 27), "what an answer would play: \(String(describing: o.alarmTail))")
            } else {
                #expect(restsFrom == nil, "once he rests he rests while the question waits, at \(r.t)")
            }
        }
        let from = try #require(restsFrom, "he comes to rest")
        #expect(from <= past + 10 + 25, "within a round and a course: \(from)")
    }

    @Test func doneRestsOnceHeHoldsItsLight() {
        var r = Rig(Script.doc())
        let t0 = Script.asked(&r, .done)
        var held = false
        while r.t < t0 + 30 {
            let o = r.at(r.t + Self.tick)
            if o.shown.contains("full") { held = true }
            #expect(o.alarmRests == held, "rests from the update the lit lantern is held, at \(r.t)")
        }
        #expect(held)
    }

    @Test func aThemeWithoutAnAlarmsScriptHasNoTail() {
        var r = Rig(DirectorTests.standard())
        _ = r.at(5)
        r.ask(.asking)
        while r.t < 60 {
            let o = r.at(r.t + Self.tick)
            #expect(o.alarmTail == nil, "at \(r.t)")
            #expect(!o.alarmRests, "at \(r.t)")
            if Self.near(r.t, 30) { r.ask(.none) }
        }
    }

    /// The bug the branch's review found: after the clock went back, what was left up and what was let go next could
    /// share a copy (`number % Caps.aloft`), so two lanterns drew as one. Every thing up has a copy of its own.
    @Test func whatIsUpAfterTheClockWentBackHasACopyEach() {
        var r = Rig(Script.doc(course: 35))
        let t0 = Self.asked(&r)
        #expect(r.at(t0 + 38.5).aloft["risen"]?.count == 4, "four up")
        // Back to just after the second let-go: the third and fourth are gone.
        var t = t0 + 18.5
        _ = r.director.update(world: DirectorTests.world(t), signals: r.signals, at: t)
        var copies: [[Int]] = []
        while t < t0 + 48.5 {
            t += Self.tick
            let o = r.director.update(world: DirectorTests.world(t), signals: r.signals, at: t)
            let up = (o.aloft["risen"] ?? []).map { $0.number % SceneDocReader.Caps.aloft }
            if Set(up).count != up.count { copies.append(up) }
        }
        #expect(copies.isEmpty, "copies shared: \(copies.first ?? [])")
    }

    /// Review Focus 3.
    @Test func whatWasLetGoAfterTheNewTimeIsGoneWhenTheClockGoesBack() {
        var r = Rig(Script.doc())
        let t0 = Self.asked(&r)
        #expect(r.at(t0 + 12).aloft["risen"]?.count == 1)
        let o = r.director.update(world: DirectorTests.world(t0 + 6), signals: r.signals, at: t0 + 6)
        #expect(o.aloft["risen"] == nil)
        #expect(!o.shown.contains("risen"))
    }
}
