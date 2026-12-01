import Foundation
import Testing

@testable import CozyCore

@Suite struct SwarmPathTests {
    static let hat = SIMD2<Double>(900, 500)
    static let colors = LightColors.colors(.asking)

    static func path(
        hat: SIMD2<Double> = hat, textRight: Double? = 700, width: Double = 1200,
        end: SIMD2<Double>? = nil, seed: UInt64 = 7
    ) -> SwarmPath {
        let e = end ?? SwarmPath.end(tabMiddle: 300, tabBottom: 33, width: width)
        let corridor = SwarmPath.corridor(tabBottom: 33)
        let column = SwarmPath.column(hatX: hat.x, textRight: textRight, width: width)
        return SwarmPath(
            hat: hat, column: column, end: e, corridor: corridor, textRight: textRight,
            width: width, colors: colors, seed: seed)
    }

    static func finite(_ f: Fly) -> Bool { f.x.isFinite && f.y.isFinite && f.alpha.isFinite }

    @Test func startsAtTheCapEndsAtTheTab() {
        let p = Self.path()
        for f in p.flies(at: 0) {
            #expect(hypot(f.x - 900, f.y - 500) <= 30)
        }
        for f in p.flies(at: 4) {
            #expect(hypot(f.x - 300, f.y - 20) <= 2)
        }
        for f in p.flies(at: 4.6) { #expect(f.alpha == 0) }
    }

    @Test func columnRule() {
        #expect(SwarmPath.column(hatX: 900, textRight: 700, width: 1200) == 900)
        #expect(SwarmPath.column(hatX: 500, textRight: 700, width: 1200) == 716)
        #expect(SwarmPath.column(hatX: 500, textRight: 1190, width: 1200) == 500)
        #expect(SwarmPath.column(hatX: 500, textRight: nil, width: 1200) == 500)
    }

    @Test func climbsRightOfTheText() {
        let hat = SIMD2<Double>(500, 500)
        for seed in UInt64(0)..<40 {
            let p = Self.path(hat: hat, seed: seed)
            let corridor = SwarmPath.corridor(tabBottom: 33)
            for pt in p.points where pt.y < 460 && pt.y > corridor + 8 {
                #expect(pt.x >= 716 - 12, "seed \(seed): \(pt)")
            }
        }
    }

    @Test func climbsBehindTheTextWhenNoRoom() {
        let p = Self.path(textRight: 1190)
        let corridor = SwarmPath.corridor(tabBottom: 33)
        var seen = 0
        for i in 0...60 {
            let t = 0.5 + Double(i) * 0.05
            let flies = p.flies(at: t)
            for f in flies where f.x < 1190 - SwarmPath.behindTextRamp && f.y > corridor + SwarmPath.behindTextRamp {
                seen += 1
                #expect(f.alpha <= 0.5 + 1e-9)
            }
        }
        #expect(seen > 0)
    }

    @Test func behindTextRampsSmoothly() {
        let p = Self.path(textRight: 1190)
        var last = p.flies(at: 0)
        for i in 1...Int(4.6 * 60) {
            let now = p.flies(at: Double(i) / 60)
            for (a, b) in zip(last, now) { #expect(abs(a.alpha - b.alpha) <= 0.35) }
            last = now
        }
    }

    @Test func sixteenFliesThreeColours() {
        let p = Self.path()
        let flies = p.flies(at: 1)
        #expect(flies.count == 16)
        #expect(SwarmPath.count == 16)
        #expect(Set(flies.map(\.color)).count > 1)
        for f in flies { #expect(Self.colors.contains(f.color) || f.color != 0) }
    }

    @Test func sameSeedSameSwarm() {
        #expect(Self.path(seed: 3).flies(at: 1) == Self.path(seed: 3).flies(at: 1))
        #expect(Self.path(seed: 3).flies(at: 1) != Self.path(seed: 4).flies(at: 1))
    }

    @Test func movingTheTabMovesTheFliesALittle() {
        let base = Self.path().flies(at: 2)
        for d in [SIMD2<Double>(5, 0), SIMD2(-5, 0), SIMD2(0, 5), SIMD2(3, 4)] {
            let moved = Self.path(end: SIMD2(300, 20) + d).flies(at: 2)
            for (a, b) in zip(base, moved) { #expect(hypot(a.x - b.x, a.y - b.y) <= 5) }
        }
        for d in [SIMD2<Double>(40, 0), SIMD2(-40, 0)] {
            let moved = Self.path(end: SIMD2(300, 20) + d).flies(at: 2)
            for (a, b) in zip(base, moved) { #expect(hypot(a.x - b.x, a.y - b.y) <= 40) }
        }
    }

    @Test func aTabOutOfViewIsTheRowsEnd() {
        #expect(SwarmPath.end(tabMiddle: -40, tabBottom: 33, width: 1200).x == 0)
        #expect(SwarmPath.end(tabMiddle: 1240, tabBottom: 33, width: 1200).x == 1200)
        #expect(SwarmPath.end(tabMiddle: 300, tabBottom: 33, width: 1200) == SIMD2(300, 20))
        #expect(SwarmPath.corridor(tabBottom: 33) == 49)
    }

    @Test func degeneratePathsAreFinite() {
        let under = Self.path(hat: SIMD2(300, 500), textRight: nil)
        let above = Self.path(hat: SIMD2(900, 30))
        for p in [under, above] {
            for i in 0...46 {
                for f in p.flies(at: Double(i) / 10) { #expect(Self.finite(f)) }
            }
        }
    }
}
