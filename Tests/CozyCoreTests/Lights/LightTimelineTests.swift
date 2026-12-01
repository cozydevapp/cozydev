import Foundation
import Testing
@testable import CozyCore

@Suite struct LightTimelineTests {
    static let s = Date(timeIntervalSinceReferenceDate: 0)

    static func cue(_ kind: LightCue.Kind = .swarm, still: Bool = false) -> LightCue {
        LightCue(tab: UUID(), kind: kind, start: s, light: .asking, still: still)
    }

    static func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
    static func near(_ a: Double?, _ b: Double) -> Bool { a.map { near($0, b) } ?? false }
    static func near(_ a: Date, _ b: Date) -> Bool { near(a.timeIntervalSince(b), 0) }

    /// The gesture's progress, or nil in another phase.
    static func gesture(_ p: LightPhase) -> Double? { if case .gesture(let g) = p { g } else { nil } }
    /// The seconds into the flight, or nil in another phase.
    static func flight(_ p: LightPhase) -> TimeInterval? { if case .flight(let f) = p { f } else { nil } }

    @Test func colours() {
        #expect(LightColors.colors(.asking) == [0xffcf6b, 0xff8fa3, 0xc79bff])
        #expect(LightColors.colors(.done) == [0x5dffb0, 0x3fd6c9, 0xa87bff])
        #expect(LightColors.colors(.urgent) == [0xf9824b, 0xf96267, 0xdd6895])
        #expect(LightColors.colors(.off).isEmpty)
    }

    @Test func hueMixesTheThreeColoursAndWraps() {
        let c: [UInt32] = [0x000000, 0xfefefe, 0x000000]
        #expect(LightColors.hue(c, 0) == 0x000000)
        #expect(LightColors.hue(c, 0.5) == 0xfefefe)
        #expect(LightColors.hue(c, 0.25) == 0x7f7f7f)
        #expect(LightColors.hue(c, 1.5) == 0xfefefe)
        #expect(LightColors.mix(0x000000, 0xff0000, 0.5) == 0x800000)
    }

    @Test func swarmPhases() {
        let c = Self.cue()
        let g0 = LightTimeline.gestureStart(c), g = LightTimeline.gestureSeconds, f = LightTimeline.flightSeconds
        let a = LightTimeline.answerSeconds
        #expect(Self.near(Self.gesture(LightTimeline.phase(c, at: g0.addingTimeInterval(g / 2))), 0.5))
        #expect(Self.near(Self.flight(LightTimeline.phase(c, at: g0.addingTimeInterval(g + 1))), 1))
        #expect(LightTimeline.phase(c, at: g0.addingTimeInterval(g + f + 2)) == .answer(2))
        #expect(LightTimeline.phase(c, at: g0.addingTimeInterval(g + f + a)) == .faint)
        #expect(Self.near(LightTimeline.end(c), g0.addingTimeInterval(g + f + a)))
        #expect(Self.near(LightTimeline.answerStart(c), g0.addingTimeInterval(g + f)))
    }

    /// A moving swarm waits out the lead before the gesture, and all that follows the gesture waits with it.
    @Test func theLeadComesBeforeTheGestureAndMovesAllThatFollows() {
        let s = Date(timeIntervalSinceReferenceDate: 1000)
        let cue = LightCue(tab: UUID(), kind: .swarm, start: s, light: .done, still: false)
        let lead = LightTimeline.leadSeconds, g = LightTimeline.gestureSeconds, f = LightTimeline.flightSeconds
        #expect(lead > 0)
        #expect(Self.near(LightTimeline.gestureStart(cue), s.addingTimeInterval(lead)))
        #expect(Self.gesture(LightTimeline.phase(cue, at: s.addingTimeInterval(lead / 2))) == 0)
        #expect(Self.near(Self.gesture(LightTimeline.phase(cue, at: s.addingTimeInterval(lead + g / 2))), 0.5))
        #expect(Self.near(Self.flight(LightTimeline.phase(cue, at: s.addingTimeInterval(lead + g + 1))), 1))
        #expect(Self.near(LightTimeline.answerStart(cue), s.addingTimeInterval(lead + g + f)))
        #expect(Self.near(LightTimeline.motionEnd(cue)!, s.addingTimeInterval(lead + g + f + LightTimeline.tailSeconds)))
        // A still event has no flight and no lead: its answer is at its start.
        let still = LightCue(tab: UUID(), kind: .swarm, start: s, light: .done, still: true)
        #expect(LightTimeline.gestureStart(still) == s && LightTimeline.answerStart(still) == s)
    }

    @Test func answerOnlyAndStillPhases() {
        for c in [Self.cue(.answerOnly), Self.cue(.swarm, still: true)] {
            #expect(LightTimeline.phase(c, at: Self.s) == .answer(0))
            #expect(LightTimeline.phase(c, at: Self.s.addingTimeInterval(5)) == .faint)
            #expect(LightTimeline.answerStart(c) == Self.s)
        }
    }

    /// The scene moves for a swarm through its gesture, flight and tail only, and not at all for a cue with no
    /// swarm: the answer is the tabs' own animation.
    @Test func motionEnd() {
        let c = Self.cue()
        #expect(LightTimeline.motionEnd(c) == LightTimeline.answerStart(c).addingTimeInterval(LightTimeline.tailSeconds))
        #expect(LightTimeline.motionEnd(Self.cue(.answerOnly)) == nil)
        #expect(LightTimeline.motionEnd(Self.cue(.swarm, still: true)) == nil)
    }

    @Test func heartbeat() {
        #expect(Self.near(LightTimeline.heartbeat(0.09), 0.06))
        #expect(Self.near(LightTimeline.heartbeat(0.39), 0.036))
        #expect(LightTimeline.heartbeat(0.25) == 0)
        #expect(Self.near(LightTimeline.heartbeat(1.69), 0.027))
        #expect(Self.near(LightTimeline.heartbeat(3.29), 0.018))
        #expect(LightTimeline.heartbeat(4.89) == 0)
        #expect(LightTimeline.heartbeat(5.0) == 0)
        #expect(LightTimeline.heartbeat(-1) == 0)
    }

    @Test func arc() {
        #expect(Self.near(LightTimeline.arcTurns(1.5), 1.0))
        #expect(LightTimeline.arcTurns(7) == LightTimeline.arcTurns(5))
    }

    @Test func strength() {
        #expect(LightTimeline.strength(0) == 0)
        #expect(LightTimeline.strength(0.35) == 1)
        #expect(LightTimeline.strength(3.2) == 1)
        let f = LightTimeline.faintStrength
        #expect(Self.near(LightTimeline.strength(4.1), 1 - (1 - f) * 0.5))
        #expect(Self.near(LightTimeline.strength(4.1, faint: 0.5), 0.75))
        #expect(LightTimeline.strength(5, faint: 0.5) == 0.5)
        #expect(LightTimeline.strength(5) == f)
        #expect(LightTimeline.strength(60) == f)
    }
}
