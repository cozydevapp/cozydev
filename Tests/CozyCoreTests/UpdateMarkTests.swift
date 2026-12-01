import Testing
@testable import CozyCore

@Suite struct UpdateMarkTests {
    @Test func aVersionThatWaitsLightsTheMarkAndThePersonsChoicePutsItOut() {
        let lit = UpdateMark.none.after(.waiting(version: "1.0.1", downloaded: false))
        #expect(lit == .available(version: "1.0.1"))
        #expect(lit.after(.finished) == .none)
    }
    @Test func aFetchedVersionSaysItGoesInAtQuit() {
        #expect(UpdateMark.none.after(.waiting(version: "1.0.1", downloaded: true)) == .ready(version: "1.0.1"))
        #expect(UpdateMark.available(version: "1.0.1").after(.installsOnQuit(version: "1.0.1")) == .ready(version: "1.0.1"))
    }
    @Test func anAppThatCannotBeUpdatedKeepsSayingMove() {
        #expect(UpdateMark.move.after(.waiting(version: "1.0.1", downloaded: false)) == .move)
        #expect(UpdateMark.move.after(.finished) == .move)
    }
    @Test func aDismissedMarkStaysOutUntilACheckFindsAVersionWaiting() {
        let lit = UpdateMark.available(version: "1.0.1")
        #expect(lit.after(.dismissed) == .none)
        #expect(UpdateMark.ready(version: "1.0.1").after(.dismissed) == .none)
        // The next daily check, or the next start, may find the same version and light the mark again.
        #expect(UpdateMark.none.after(.dismissed).after(.waiting(version: "1.0.1", downloaded: false))
            == .available(version: "1.0.1"))
        #expect(UpdateMark.move.after(.dismissed) == .move)
    }
    @Test func theMarksWordReadsBackAsTheSameMark() {
        for mark in [UpdateMark.available(version: "1.0.1"), .ready(version: "2.0.0-rc.1"), .move] {
            #expect(UpdateMark(word: mark.word!) == mark)
        }
        #expect(UpdateMark(word: "available 1.0;rm") == nil)
        #expect(UpdateMark(word: "available") == nil)
    }
    @Test func aBundleWithoutAFeedHasNoUpdater() {
        #expect(UpdateFeed(info: ["CFBundleName": "cozydev"]) == nil)
        #expect(UpdateFeed(info: ["SUFeedURL": ""]) == nil)
        #expect(UpdateFeed(info: ["SUFeedURL": "https://updates.cozydev.io/appcast.xml"])?.url
            == "https://updates.cozydev.io/appcast.xml")
    }
    @Test func aRowThatStartsFollowingLaterIsToldTheMarkAtOnceAndAtEveryChange() {
        let board = UpdateMarkBoard()
        board.apply(.waiting(version: "1.0.1", downloaded: false))
        var seen: [UpdateMark] = []
        let kept = board.follow { seen.append($0) }
        #expect(seen == [.available(version: "1.0.1")])
        board.apply(.finished)
        #expect(seen == [.available(version: "1.0.1"), .none])
        _ = kept
    }
    @Test func aRowWhoseWindowIsGoneIsNoLongerTold() {
        let board = UpdateMarkBoard()
        var seen = 0
        var kept: AnyObject? = board.follow { _ in seen += 1 }
        #expect(seen == 1)
        kept = nil
        board.set(.move)
        #expect(seen == 1)
        _ = kept
    }
    @Test func theQuitQuestionSaysWhenItIsForAnUpdate() {
        #expect(QuitQuestion.informative(for: .update).contains("update"))
        #expect(QuitQuestion.informative(for: .update) != QuitQuestion.informative(for: .quit))
        #expect(QuitQuestion.informative(for: .update).contains("still running"))
    }
    @Test func theQuitQuestionSaysWhenItIsForAMove() {
        let move = QuitQuestion.informative(for: .move)
        #expect(move.contains("Applications") && move.contains("still running"))
        #expect(move != QuitQuestion.informative(for: .quit) && move != QuitQuestion.informative(for: .update))
        #expect(QuitQuestion.message(for: .move) != QuitQuestion.message(for: .quit))
    }
}
