import Darwin
import Foundation
import Testing
@testable import CozyCore

@Suite struct ProcessAncestryTests {
    func table(_ t: [pid_t: pid_t]) -> (pid_t) -> pid_t? { { t[$0] } }

    @Test func ancestry() {
        let parents = table([40: 30, 30: 20, 20: 1])
        #expect(ProcessAncestry.descends(40, from: 20, parent: parents))
        #expect(ProcessAncestry.descends(40, from: 30, parent: parents))
        #expect(!ProcessAncestry.descends(40, from: 50, parent: parents))
        #expect(!ProcessAncestry.descends(20, from: 40, parent: parents))
        // An unknown parent ends the walk.
        #expect(!ProcessAncestry.descends(99, from: 20, parent: parents))
    }

    @Test func aCycleEndsFalse() {
        #expect(!ProcessAncestry.descends(5, from: 7, parent: table([5: 6, 6: 5])))
    }

    @Test func theWalkStopsAtLaunchd() {
        // Nothing descends from launchd or from no process at all, as far as the tabs are concerned.
        let parents = table([40: 30, 30: 1, 1: 0])
        #expect(!ProcessAncestry.descends(40, from: 1, parent: parents))
        #expect(!ProcessAncestry.descends(40, from: 0, parent: parents))
        #expect(!ProcessAncestry.descends(40, from: -1, parent: parents))
    }

    @Test func theWalkStopsAfterSixtyFourSteps() {
        var t: [pid_t: pid_t] = [:]
        for pid in pid_t(2)...200 { t[pid + 1] = pid }
        // 66 is 64 steps above 130, 67 is 65.
        #expect(ProcessAncestry.descends(130, from: 66, parent: table(t)))
        #expect(!ProcessAncestry.descends(130, from: 65, parent: table(t)))
    }

    @Test func chainIsASnapshotOfTheWalk() {
        let parents = table([40: 30, 30: 20, 20: 1])
        #expect(ProcessAncestry.chain(from: 40, parent: parents) == [40, 30, 20, 1])
        #expect(ProcessAncestry.chain(from: 5, parent: table([5: 6, 6: 5])).count <= 65)
    }

    @Test func thisProcessDescendsFromItsParent() throws {
        let me = getpid()
        let parent = try #require(ProcessAncestry.parent(of: me))
        #expect(parent == getppid())
        #expect(ProcessAncestry.descends(me, from: parent, parent: ProcessAncestry.parent(of:)))
        #expect(ProcessAncestry.parent(of: 1) == 0)
        #expect(ProcessAncestry.parent(of: 999_999) == nil)
    }
}

@Suite struct ProcessSnapshotTests {
    @Test func theSnapshotNamesEachParentAndWhenItStarted() throws {
        // The app takes this on accept, while the helper still waits: after it has gone, the names tell the agent
        // from a shell and the start times tell it from a process that took its pid since.
        let me = getpid()
        let peer = ProcessAncestry.snapshot(of: me)
        #expect(peer.ancestry == ProcessAncestry.chain(from: me, parent: ProcessAncestry.parent(of:)))
        #expect(peer.commands.count == peer.ancestry.count)
        #expect(peer.started.count == peer.ancestry.count)
        let name = try #require(peer.commands.first)
        #expect(!name.isEmpty && ProcessInfo.processInfo.processName.hasPrefix(name))
        #expect(peer.started.allSatisfy { $0 > 0 })
        #expect(AgentProcess.isStill(me, in: peer, startOf: ProcessAncestry.startTime(of:)))
        #expect(ProcessAncestry.startTime(of: 999_999) == nil)
    }
}
