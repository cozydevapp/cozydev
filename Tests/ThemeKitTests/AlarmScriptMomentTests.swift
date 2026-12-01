import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// A theme's alarm script held end to end: from the theme's JavaScript through the bake, the reader, the director and
/// the drawing to the studio's atoms, each moment stepped tick by tick with `StudioRun` over `AlarmScriptTheme`.
@Suite struct AlarmScriptMomentTests {
    /// The tick a second falls on.
    static func tick(_ seconds: Double) -> Int { Int((seconds * StudioRun.perSecond).rounded()) }

    /// Asked at 1 s and answered once the lantern is aloft: by 8 s he plays `launch` with the light on and the lantern
    /// in his hands; when he lets it go one thing is aloft and `risen` is drawn; within 3 s of the answer the script
    /// has let him go while the lantern still rises; and 26 s after the let-go, its 25 s track run out, nothing is
    /// aloft and nothing of it is drawn.
    @Test func anAlarmsScriptPlaysThroughTheStudio() throws {
        let file = try AlarmScriptTheme.baked().file
        let moment = Moment(name: "asked-lit-let-go-answered", steps: [
            Moment.Step(at: 1, do: "signal asking"),
            Moment.Step(when: ["aloft:1"], within: 30, do: "signal off"),
        ])
        let risen = SightAtom.shown("risen")
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: file, source: .recipe(moment), renderer: renderer, draws: true)
            var playing: Double?
            var letGo: Int?
            var risenAtLetGo: Bool?
            var freeWhileAloft: Double?
            var end: (aloft0: Bool, risenDrawn: Bool)?
            while end == nil, (run.ticks.last?.seconds ?? 0) < 60 {
                let tick = try run.advance()
                let state = tick.scene
                if playing == nil, state.holds(["script:launch", "lit", "pose:lantern"]) == true { playing = tick.seconds }
                if letGo == nil, state.holds(["aloft:1"]) == true {
                    letGo = tick.tick
                    risenAtLetGo = try risen.holds(run: run)
                }
                if freeWhileAloft == nil, let answered = run.appliedAt[1], tick.tick <= answered + Self.tick(3),
                    state.holds(["not-script:launch", "aloft:1"]) == true
                {
                    freeWhileAloft = Double(tick.tick - answered) / StudioRun.perSecond
                }
                if let letGo, tick.tick == letGo + Self.tick(26) {
                    end = (state.holds(["aloft:0"]) == true, try risen.holds(run: run))
                }
            }
            let lit = try #require(playing, "he never played launch lit with the lantern")
            #expect(lit <= 8, "he plays launch lit with the lantern first at \(lit) s")
            let released = try #require(letGo, "nothing is ever aloft")
            #expect(risenAtLetGo == true, "the lantern let go at tick \(released) is not drawn")
            let answered = try #require(run.appliedAt[1], "the answer was never sent")
            #expect(freeWhileAloft != nil, "within 3 s of the answer at tick \(answered) the script still has him, or nothing is aloft")
            let after = try #require(end, "the run never reached 26 s after the let-go")
            #expect(after.aloft0, "something is still aloft 26 s after the let-go")
            #expect(!after.risenDrawn, "the lantern is still drawn 26 s after the let-go")
        }
    }

    /// A question that has waited 20 s when it comes, with his routine 200 pt from the alarm's place: on the tick after
    /// it the light is on and the folded lantern stands there before him, who is not yet there; by 12 s he holds it in
    /// the lantern's pose, taken up where it stood, so the script's first steps are never played and he never goes
    /// back in the `back` step's pose.
    @Test func aQuestionThatHadWaitedShowsItsLightOnTheFirstFrame() throws {
        let file = try AlarmScriptTheme.baked(away: 200).file
        let moment = Moment(name: "asked-long-ago", steps: [Moment.Step(at: 1, do: "signal asking 20")])
        let prep = SightAtom.shown("prep")
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: file, source: .recipe(moment), renderer: renderer, draws: true)
            var first: (state: SceneState, prepDrawn: Bool)?
            var lantern: Double?
            var light: Double?
            while (run.ticks.last?.seconds ?? 0) < 12 {
                let tick = try run.advance()
                if let asked = run.appliedAt[0], tick.tick == asked + 1 {
                    first = (tick.scene, try prep.holds(run: run))
                }
                if lantern == nil, tick.scene.holds(["pose:lantern"]) == true { lantern = tick.seconds }
                if light == nil, tick.scene.holds(["pose:light"]) == true { light = tick.seconds }
            }
            let next = try #require(first, "the question was never asked")
            #expect(next.state.holds(["lit"]) == true, "the light is not on the tick after the question")
            #expect(next.prepDrawn, "the folded lantern is not drawn the tick after the question")
            #expect(next.state.holds(["not-at:home"]) == true, "he is already at the alarm's place the tick after the question")
            #expect(lantern != nil, "he never holds the lantern by 12 s")
            #expect(light == nil, "he is in the light pose at \(light ?? -1) s")
        }
    }
}
