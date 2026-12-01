import Foundation
import Testing
@testable import CozyCore

@Suite struct NotificationTextTests {
    @Test func shortTextIsKept() {
        #expect(NotificationText.title("Build done") == "Build done")
        #expect(NotificationText.body("all 12 tests passed") == "all 12 tests passed")
    }

    @Test func longTitleIsCutWithAnEllipsis() {
        let title = NotificationText.title(String(repeating: "a", count: 500))
        #expect(title.count == NotificationText.maxTitle)
        #expect(title.hasSuffix("…"))
    }

    @Test func longBodyIsCutWithAnEllipsis() {
        let body = NotificationText.body(String(repeating: "b", count: 5000))
        #expect(body.count == NotificationText.maxBody)
        #expect(body.hasSuffix("…"))
    }

    @Test func textAtTheLimitIsKept() {
        let exact = String(repeating: "c", count: NotificationText.maxTitle)
        #expect(NotificationText.title(exact) == exact)
    }

    // A title is one line: line breaks and other controls become spaces, and
    // the ends are trimmed.
    @Test func titleIsOneLine() {
        #expect(NotificationText.title("  one\ntwo\r\tthree\u{1B} ") == "one two  three")
    }

    // The body keeps its line breaks but loses the other controls.
    @Test func bodyKeepsLinesButNotControls() {
        #expect(NotificationText.body("one\ntwo\u{07}\u{9B}") == "one\ntwo")
    }

    // Cutting never splits a character a reader sees as one.
    @Test func cutKeepsWholeCharacters() {
        let flags = String(repeating: "🇸🇪", count: 200)
        let title = NotificationText.title(flags)
        #expect(title.count == NotificationText.maxTitle)
        #expect(title.dropLast().allSatisfy { $0 == "🇸🇪" })
    }
}

@Suite struct NotificationRuleTests {
    @Test func activeAppIsQuietWhateverTheTab() {
        #expect(!NotificationRule.shouldPost(appIsActive: true))
    }

    @Test func inactiveAppPosts() {
        #expect(NotificationRule.shouldPost(appIsActive: false))
    }

    @Test func oscSuppressedWithAgent() {
        #expect(!NotificationRule.shouldPostProgramNotification(appIsActive: false, tabHasAgent: true))
        #expect(NotificationRule.shouldPostProgramNotification(appIsActive: false, tabHasAgent: false))
        #expect(!NotificationRule.shouldPostProgramNotification(appIsActive: true, tabHasAgent: false))
    }
}

@Suite struct AgentNotificationRuleTests {
    let t = Date(timeIntervalSince1970: 1_000_000)

    @Test func postsAskingWhenInactive() {
        #expect(AgentNotificationRule.shouldPost(appIsActive: false, windowIsVisible: true, wait: .asking, since: t, lastPosted: nil, now: t))
    }

    // The spec's "inte det främsta fönstret": a tab whose window cannot be
    // seen (minimised, on another Space, covered) posts while the app is
    // active, since neither its man nor its dots are in sight.
    @Test func postsWhenItsWindowCannotBeSeen() {
        #expect(AgentNotificationRule.shouldPost(
            appIsActive: true, windowIsVisible: false, wait: .asking, since: t, lastPosted: nil, now: t))
        #expect(AgentNotificationRule.shouldPost(
            appIsActive: false, windowIsVisible: false, wait: .done, since: t, lastPosted: nil, now: t))
        // The cooldown and the once-per-wait rule hold the same.
        let last = (AgentWait.asking, t, t)
        #expect(!AgentNotificationRule.shouldPost(
            appIsActive: true, windowIsVisible: false, wait: .asking, since: t, lastPosted: last,
            now: t.addingTimeInterval(60)))
        #expect(!AgentNotificationRule.shouldPost(
            appIsActive: true, windowIsVisible: false, wait: .done, since: t.addingTimeInterval(5), lastPosted: last,
            now: t.addingTimeInterval(5)))
        #expect(AgentNotificationRule.shouldPost(
            appIsActive: true, windowIsVisible: false, wait: .done, since: t.addingTimeInterval(11), lastPosted: last,
            now: t.addingTimeInterval(11)))
    }

    @Test func notWhenActive() {
        #expect(!AgentNotificationRule.shouldPost(appIsActive: true, windowIsVisible: true, wait: .asking, since: t, lastPosted: nil, now: t))
    }

    @Test func samePostOnce() {
        let last = (AgentWait.asking, t, t)
        #expect(!AgentNotificationRule.shouldPost(
            appIsActive: false, windowIsVisible: true, wait: .asking, since: t, lastPosted: last, now: t.addingTimeInterval(60)))
    }

    @Test func cooldown() {
        let last = (AgentWait.asking, t, t)
        #expect(!AgentNotificationRule.shouldPost(
            appIsActive: false, windowIsVisible: true, wait: .done, since: t.addingTimeInterval(5), lastPosted: last, now: t.addingTimeInterval(5)))
        #expect(AgentNotificationRule.shouldPost(
            appIsActive: false, windowIsVisible: true, wait: .done, since: t.addingTimeInterval(11), lastPosted: last, now: t.addingTimeInterval(11)))
    }

    // Asking posted at t; done at t + 5 was dropped and is marked seen
    // (done, t + 5) with the post time still t.
    @Test func droppedWaitIsNotPostedLater() {
        let seen = (AgentWait.done, t.addingTimeInterval(5), t)
        let later = t.addingTimeInterval(20)
        #expect(!AgentNotificationRule.shouldPost(
            appIsActive: false, windowIsVisible: true, wait: .done, since: t.addingTimeInterval(5), lastPosted: seen, now: later))
        #expect(AgentNotificationRule.shouldPost(
            appIsActive: false, windowIsVisible: true, wait: .asking, since: later, lastPosted: seen, now: later))
    }

    @Test func noneNeverPosts() {
        #expect(!AgentNotificationRule.shouldPost(appIsActive: false, windowIsVisible: true, wait: .none, since: t, lastPosted: nil, now: t))
    }

    @Test func msgIsCleaned() {
        let text = "ap\u{202E}prove\u{200D} Write\u{2066}!\u{2069}"
        #expect(NotificationText.body(text) == "approve Write!")
        #expect(NotificationText.title(text) == "approve Write!")
    }

    @Test func bodyIsMsgOrPlainLine() {
        #expect(AgentNotificationRule.body(wait: .asking, msg: "approve Write: /a") == "approve Write: /a")
        #expect(AgentNotificationRule.body(wait: .asking, msg: nil) == "Waiting for you")
        #expect(AgentNotificationRule.body(wait: .done, msg: "") == "Done")
        #expect(AgentNotificationRule.body(wait: .failed, msg: nil) == "Failed")
    }
}
