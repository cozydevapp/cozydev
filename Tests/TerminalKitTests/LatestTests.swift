import Testing
@testable import TerminalKit

@Suite struct LatestTests {
    @Test func aFloodOfValuesAsksForOneDrain() async {
        let latest = Latest<Int>()
        let asked = await Task.detached { () -> Int in
            var n = 0
            for i in 0..<100_000 where latest.put(i) { n += 1 }
            return n
        }.value
        #expect(asked == 1)
        #expect(latest.take() == 99_999)
        #expect(latest.put(1))
    }

    @Test func theLastValuePutIsTheOneTaken() {
        let latest = Latest<String>()
        _ = latest.put("a")
        _ = latest.put("b")
        #expect(latest.take() == "b")
        #expect(latest.take() == nil)
    }
}
