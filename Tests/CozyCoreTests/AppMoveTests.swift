import Foundation
import Testing
@testable import CozyCore

@Suite struct AppMoveTests {
    let running = CodeIdentity(identifier: "app.cozydev", team: "TEAM123456", cdhash: "aa11", build: 11, version: "1.1")

    func ours(cdhash: String, build: Int) -> CodeIdentity {
        CodeIdentity(identifier: running.identifier, team: running.team, cdhash: cdhash, build: build, version: "x")
    }

    /// The decision for an app on its disk image, as the move makes it.
    func decide(_ found: AppMove.Found, runs: Bool = false) -> AppMove.Decision {
        AppMove.decision(translocated: false, readOnly: true, found: found, targetRuns: runs)
    }

    @Test func aCozydevAppThatIsNotOursIsNeverTouched() {
        var other = running; other.identifier = "com.example.other"; other.cdhash = "bb"
        var otherTeam = running; otherTeam.team = "OTHERTEAM0"; otherTeam.cdhash = "cc"
        var adHocTarget = running; adHocTarget.team = nil; adHocTarget.cdhash = "dd"; adHocTarget.build = 99
        var adHocRunning = running; adHocRunning.team = nil
        let cases: [(running: CodeIdentity, target: CodeIdentity?)] = [
            (running, other), (running, otherTeam), (running, adHocTarget),
            (adHocRunning, ours(cdhash: "ee", build: 10)), (adHocRunning, adHocRunning),
            (running, nil),
        ]
        for c in cases {
            let found = AppMove.found(running: c.running, target: c.target, exists: true)
            #expect(found == .notOurs, "\(String(describing: c.target))")
            #expect(decide(found, runs: false) == .refuse(.notOurs))
            #expect(decide(found, runs: true) == .refuse(.notOurs))
        }
    }

    @Test func theSameCodeInApplicationsIsOpenedAndNothingIsCopied() {
        let found = AppMove.found(running: running, target: running, exists: true)
        #expect(found == .same)
        #expect(decide(found) == .openExisting)
        #expect(decide(found, runs: true) == .openExisting)
    }

    @Test func aNewerCozydevIsNeverReplacedByAnOlder() {
        let found = AppMove.found(running: running, target: ours(cdhash: "ff", build: 12), exists: true)
        #expect(found == .newer)
        #expect(decide(found) == .openExisting)
    }

    @Test func anOlderCozydevIsReplacedOnlyAfterAsking() {
        let older = AppMove.found(running: running, target: ours(cdhash: "ff", build: 10), exists: true)
        let rebuilt = AppMove.found(running: running, target: ours(cdhash: "ff", build: 11), exists: true)
        #expect(older == .older)
        #expect(rebuilt == .older)
        #expect(decide(older) == .askReplace)
        #expect(decide(rebuilt) == .askReplace)
        #expect(AppMove.found(running: running, target: nil, exists: false) == .nothing)
        #expect(decide(.nothing) == .copy)
    }

    @Test func aCozydevRunningFromApplicationsIsNotReplacedUnderIt() {
        let found = AppMove.found(running: running, target: ours(cdhash: "ff", build: 10), exists: true)
        #expect(decide(found, runs: true) == .refuse(.targetRuns))
    }

    @Test func aTranslocatedAppIsNotMoved() {
        for found in [AppMove.Found.nothing, .older, .same] {
            #expect(AppMove.decision(translocated: true, readOnly: true, found: found, targetRuns: false) == .refuse(.translocated))
        }
    }

    @Test func anAppThatDoesNotStandOnAReadOnlyVolumeIsNotMoved() {
        #expect(AppMove.decision(translocated: false, readOnly: false, found: .nothing, targetRuns: false) == .refuse(.notOnADisk))
        #expect(AppMove.decision(translocated: false, readOnly: false, found: .older, targetRuns: false) == .refuse(.notOnADisk))
    }

    @Test func aBrokenBundleWithOurIdentifierAndTeamIsNotOurs() {
        let url = URL(fileURLWithPath: "/Applications/cozydev.app")
        let broken = ours(cdhash: "ff", build: 10)
        let read = AppMove.target(at: url, identity: { _ in broken }, isValid: { _, _ in false })
        #expect(read == nil)
        #expect(AppMove.found(running: running, target: read, exists: true) == .notOurs)
        let sound = AppMove.target(at: url, identity: { _ in broken }, isValid: { u, i in u == url && i == broken })
        #expect(sound == broken)
    }

    @Test func someoneWhoCannotWriteInApplicationsGetsTheirOwnFolder() {
        let home = URL(fileURLWithPath: "/Users/someone with space", isDirectory: true)
        #expect(AppMove.folder(applicationsWritable: false, home: home).path == "/Users/someone with space/Applications")
        #expect(AppMove.folder(applicationsWritable: true, home: home).path == "/Applications")
    }

    @Test func aPathWithSpacesAndQuotesReachesTheOpenerAsOneArgument() {
        let app = URL(fileURLWithPath: "/Users/o'neil \"x\"/Applications/cozydev.app")
        let w = AppMove.waiter(pid: 4321, opening: app)
        #expect(w.arguments.last == app.path)
        #expect(w.arguments.dropLast().allSatisfy { !$0.contains("neil") })
    }
}
