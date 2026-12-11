import Foundation
import Testing
@testable import CozyCore

@Suite struct GlyphPlayerTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let theme = rig()

    private static func layer(
        _ name: String, _ kind: GlyphLayer.Kind, frames: Int, every: Int = 1, when: [String] = [],
        enter: String? = nil, exit: String? = nil, on: String? = nil, count: String? = nil
    ) -> GlyphEntry {
        .layer(GlyphLayer(
            name: name, kind: kind, every: every,
            frames: Array(repeating: GlyphFrame(first: 0, shades: 0, puts: 0), count: frames), cells: Data(),
            when: when, enter: enter, exit: exit, on: on, count: count))
    }

    /// Two loops of different lengths, a question with a clip in and a clip out, a clip on a commit, parts counted
    /// by the commits, and urgency.
    private static func rig() -> GlyphTheme {
        GlyphTheme(
            name: "rig", title: "Rig", author: "Someone", license: "MIT", version: "1.0.0",
            canvas: GlyphCanvas(columns: 8, rows: 8, anchor: .bottom),
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 6, alpha: 1)],
            inks: GlyphInks(stops: [.init(elevation: -6, side: .both, colours: [RGB(r: 0, g: 0, b: 0)])]),
            stack: [
                layer("fish", .loop, frames: 5),
                layer("reeds", .loop, frames: 3, every: 2),
                layer("opens", .clip, frames: 4),
                layer("lit", .still, frames: 1, when: ["asking"], enter: "opens", exit: "closes"),
                layer("closes", .clip, frames: 2),
                layer("splash", .clip, frames: 3, on: "commit"),
                layer("flowers", .parts, frames: 4, count: "commits"),
                layer("alarm", .still, frames: 1, when: ["urgent"]),
            ])
    }

    private static func world() -> WorldSnapshot {
        WorldSnapshot(
            date: now, sun: SkyPosition(elevation: 30, azimuth: 180), arc: nil,
            moon: MoonState(position: SkyPosition(elevation: -10, azimuth: 0), illumination: 0.3, isWaxing: true),
            nightness: 0, sky: .clear, greyness: 0, cover: 0.3, temperature: 10, wind: 0,
            precipitation: 0, storm: false, stormAmount: 0, aurora: 0, events: [], skyDays: [],
            occasion: nil, activity: .work, rainbow: false, comet: nil, iss: nil, fullMoon: false)
    }

    private func conditions(_ signals: SceneSignals) -> GlyphConditions {
        GlyphConditions(world: Self.world(), signals: signals, at: Self.now)
    }

    private var calm: GlyphConditions { conditions(SceneSignals()) }

    private var asking: GlyphConditions {
        var signals = SceneSignals()
        signals.waiting = .asking
        signals.waitingSince = Self.now
        return conditions(signals)
    }

    private func committed(at date: Date?, commits: Int = 0) -> GlyphConditions {
        var signals = SceneSignals()
        signals.commitAt = date
        signals.commits = commits
        return conditions(signals)
    }

    private func range(_ name: String, _ draws: [GlyphDraw]) -> Range<Int>? {
        draws.first { Self.theme.stack[$0.entry].name == name }?.frames
    }

    private func frame(_ name: String, _ draws: [GlyphDraw]) -> Int? { range(name, draws)?.lowerBound }

    @Test func aLoopComesRoundToItsFirstFrameWithoutSkippingOrRepeating() {
        var p = GlyphPlayer(theme: Self.theme)
        let seen = (0..<11).map { frame("fish", p.step(tick: $0, conditions: calm, still: false)) }
        #expect(seen == [0, 1, 2, 3, 4, 0, 1, 2, 3, 4, 0])
    }

    @Test func twoLoopsOfDifferentLengthsAreNotForcedIntoStep() {
        // fish is 5 ticks round, reeds 6: both are at the first tick of their first frame again only on tick 30
        var p = GlyphPlayer(theme: Self.theme)
        var together: [Int] = []
        for t in 0...30 {
            let d = p.step(tick: t, conditions: calm, still: false)
            if frame("fish", d) == 0 && frame("reeds", d) == 0 && t % 2 == 0 { together.append(t) }
        }
        #expect(together == [0, 30])
    }

    @Test func theQuestionPlaysItsClipOnceAndThenItsStateShows() {
        // calm on ticks 0...9, asking from tick 10: opens shows frames 0...3 on ticks 10...13, lit shows from tick 14,
        // opens never again
        var p = GlyphPlayer(theme: Self.theme)
        var opens: [Int?] = []
        var lit: [Int?] = []
        for t in 0...20 {
            let d = p.step(tick: t, conditions: t < 10 ? calm : asking, still: false)
            opens.append(frame("opens", d))
            lit.append(frame("lit", d))
        }
        #expect(opens == Array(repeating: nil, count: 10) + [0, 1, 2, 3] + Array(repeating: nil, count: 7))
        #expect(lit == Array(repeating: nil, count: 14) + Array(repeating: 0, count: 7))
    }

    @Test func aQuestionAnsweredWhileItsClipPlaysLeavesNothingBehind() {
        // asking on ticks 10 and 11, gone on 12: opens stops, closes plays on 12 and 13, lit never shows
        var p = GlyphPlayer(theme: Self.theme)
        var opens: [Int?] = []
        var closes: [Int?] = []
        var lit: [Int?] = []
        for t in 0...18 {
            let d = p.step(tick: t, conditions: t == 10 || t == 11 ? asking : calm, still: false)
            opens.append(frame("opens", d))
            closes.append(frame("closes", d))
            lit.append(frame("lit", d))
        }
        #expect(opens == Array(repeating: nil, count: 10) + [0, 1] + Array(repeating: nil, count: 7))
        #expect(closes == Array(repeating: nil, count: 12) + [0, 1] + Array(repeating: nil, count: 5))
        #expect(lit.allSatisfy { $0 == nil })
    }

    @Test func aSceneThatOpensIntoAQuestionShowsItWithoutTheClip() {
        // asking on the first step, tick 0: lit shows, opens does not
        var p = GlyphPlayer(theme: Self.theme)
        for t in 0...6 {
            let d = p.step(tick: t, conditions: asking, still: false)
            #expect(frame("lit", d) == 0)
            #expect(frame("opens", d) == nil)
        }
    }

    @Test func theQuestionShowsAtOnceInAStillScene() {
        // still: true, asking from tick 10: lit shows on tick 10, no clip plays
        var p = GlyphPlayer(theme: Self.theme)
        for t in 0...9 { _ = p.step(tick: t, conditions: calm, still: true) }
        let d = p.step(tick: 10, conditions: asking, still: true)
        #expect(frame("lit", d) == 0)
        #expect(frame("opens", d) == nil)
        #expect(p.playing.isEmpty)
        // And it goes at once too, without its clip out.
        let after = p.step(tick: 11, conditions: calm, still: true)
        #expect(frame("lit", after) == nil)
        #expect(frame("closes", after) == nil)
    }

    @Test func askingTwiceForATickChangesNothing() {
        // step(tick: 12) twice during opens: equal draws, and tick 13 shows frame 3
        var p = GlyphPlayer(theme: Self.theme)
        for t in 0...11 { _ = p.step(tick: t, conditions: t < 10 ? calm : asking, still: false) }
        let first = p.step(tick: 12, conditions: asking, still: false)
        let revision = p.revision
        let second = p.step(tick: 12, conditions: asking, still: false)
        #expect(first == second)
        #expect(p.revision == revision)
        #expect(frame("opens", first) == 2)
        #expect(frame("opens", p.step(tick: 13, conditions: asking, still: false)) == 3)
    }

    @Test func aClipKeepsItsPlaceWhenTicksAreSkipped() {
        // asking from 10; step only 10, 12, 14: opens frames 0, 2, then lit
        var p = GlyphPlayer(theme: Self.theme)
        _ = p.step(tick: 0, conditions: calm, still: false)
        let at10 = p.step(tick: 10, conditions: asking, still: false)
        let at12 = p.step(tick: 12, conditions: asking, still: false)
        let at14 = p.step(tick: 14, conditions: asking, still: false)
        #expect(frame("opens", at10) == 0)
        #expect(frame("opens", at12) == 2)
        #expect(frame("opens", at14) == nil)
        #expect(frame("lit", at14) == 0)
    }

    @Test func aClockSetBackStartsThePlayerAgain() {
        // asking from 10, step to 12, then step tick 3 still asking: lit shows, no clip
        var p = GlyphPlayer(theme: Self.theme)
        for t in 0...12 { _ = p.step(tick: t, conditions: t < 10 ? calm : asking, still: false) }
        let back = p.step(tick: 3, conditions: asking, still: false)
        #expect(frame("lit", back) == 0)
        #expect(frame("opens", back) == nil)
        #expect(p.playing.isEmpty)
    }

    @Test func aCommitPlaysItsClipAndASecondOneStartsItAgain() {
        // commitAt changes on tick 5 and again on tick 6: splash frames 0, 0, 1, 2 on ticks 5...8
        let one = Self.now
        let two = Self.now.addingTimeInterval(1)
        var p = GlyphPlayer(theme: Self.theme)
        var splash: [Int?] = []
        for t in 0...9 {
            let stamp: Date? = t < 5 ? nil : t == 5 ? one : two
            splash.append(frame("splash", p.step(tick: t, conditions: committed(at: stamp), still: false)))
        }
        #expect(splash == [nil, nil, nil, nil, nil, 0, 0, 1, 2, nil])
    }

    @Test func aCommitFromBeforeTheSceneBeganIsNotPlayed() {
        // commitAt set on the first step: splash never shows
        var p = GlyphPlayer(theme: Self.theme)
        for t in 0...6 {
            #expect(frame("splash", p.step(tick: t, conditions: committed(at: Self.now), still: false)) == nil)
        }
        // A commit made while the scene runs still plays.
        let later = committed(at: Self.now.addingTimeInterval(1))
        #expect(frame("splash", p.step(tick: 7, conditions: later, still: false)) == 0)
    }

    @Test func theRevisionMovesWhenAStateChangesAndNotWhenALoopGoesRound() {
        // equal over calm ticks, differs after asking
        var p = GlyphPlayer(theme: Self.theme)
        var revisions: Set<Int> = []
        for t in 0...20 {
            _ = p.step(tick: t, conditions: calm, still: false)
            revisions.insert(p.revision)
        }
        #expect(revisions.count == 1)
        _ = p.step(tick: 21, conditions: asking, still: false)
        #expect(!revisions.contains(p.revision))
    }

    @Test func aCountShowsThatManyParts() {
        // commits 2 → flowers frames 0..<2; commits 9 → 0..<4
        var p = GlyphPlayer(theme: Self.theme)
        #expect(range("flowers", p.step(tick: 0, conditions: committed(at: nil, commits: 2), still: false)) == 0..<2)
        #expect(range("flowers", p.step(tick: 1, conditions: committed(at: nil, commits: 9), still: false)) == 0..<4)
    }
}
