import Foundation
import Testing
@testable import CozyCore

@MainActor @Suite struct OwnThemesTests {
    struct Rig {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("own-\(UUID().uuidString)")
        let folder: ThemeFolder
        let queue = DispatchQueue(label: "own-themes-test")
        let own: OwnThemes
        let logged = Box<[String]>([])
        let changes = Box(0)
        let reads = Box<[ThemeFolder.Listing]>([])
        /// The ids `entries` held each time a reading was said to have ended.
        let held = Box<[[String]]>([])

        init() {
            folder = ThemeFolder(stateDirectory: url)
            let logged = self.logged
            own = OwnThemes(folder: folder, bundled: ["lighthouse"], queue: queue, log: { logged.value.append($0) })
            let (changes, reads) = (self.changes, self.reads)
            own.onChange = { changes.value += 1 }
            let (own, held) = (self.own, self.held)
            own.onRead = { listing, _ in reads.value.append(listing); held.value.append(own.entries.map(\.id)) }
        }

        func lay(_ id: String, title: String = "Title") throws {
            try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
            let minimal = try Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("minimal.scene.json"))
            let text = String(decoding: minimal, as: UTF8.self)
                .replacingOccurrences(of: "\"title\": \"Minimal\"", with: "\"title\": \"\(title)\"")
            try Data(text.utf8).write(to: folder.file(id)!)
        }

        func drain() {
            let deadline = Date().addingTimeInterval(5)
            repeat {
                queue.sync {}
                RunLoop.main.run(until: Date().addingTimeInterval(0.005))
            } while own.isReading && Date() < deadline
        }
    }

    final class Box<T> { var value: T; init(_ value: T) { self.value = value } }

    @Test func theFolderIsReadOffTheCallersThread() throws {
        let rig = try Rig()
        try rig.lay("a")
        try rig.lay("b")
        rig.queue.suspend()
        rig.own.refresh()
        #expect(rig.own.isReading && rig.own.entries.isEmpty)
        // The main thread goes on while the queue holds the reading: nothing has come of it.
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        #expect(rig.own.isReading && rig.own.entries.isEmpty && rig.reads.value.isEmpty)
        rig.queue.resume()
        rig.drain()
        #expect(rig.own.entries.map(\.id) == ["a", "b"])
        #expect(rig.changes.value == 1)
        #expect(rig.reads.value.map(\.read) == [2])
    }

    @Test func aThemeLaidInTheFolderIsThereAtTheNextReading() throws {
        let rig = try Rig()
        try rig.lay("a")
        rig.own.refresh()
        rig.drain()
        try rig.lay("b")
        rig.own.refresh()
        rig.drain()
        #expect(rig.own.entries.map(\.id) == ["a", "b"])
        #expect(rig.reads.value.map(\.read) == [1, 1])
    }

    @Test func aThemeTakenAwayIsGoneAtTheNextReading() throws {
        let rig = try Rig()
        try rig.lay("a")
        try rig.lay("b")
        rig.own.refresh()
        rig.drain()
        try FileManager.default.removeItem(at: rig.folder.file("a")!)
        rig.own.refresh()
        rig.drain()
        #expect(rig.own.entries.map(\.id) == ["b"])
        #expect(rig.reads.value.map(\.read) == [2, 0])
    }

    @Test func aChangeMadeDuringAReadingIsNotMissed() throws {
        let rig = try Rig()
        rig.own.refresh()
        rig.queue.sync {}
        try rig.lay("a")
        rig.own.refresh()
        rig.drain()
        #expect(rig.own.entries.map(\.id) == ["a"])
    }

    @Test func aThemeAddedDuringAReadingStaysInTheList() throws {
        let rig = try Rig()
        rig.own.refresh()
        rig.queue.sync {}
        try rig.lay("a")
        let entry = try #require(rig.folder.entry("a", title: "Title"))
        rig.own.took(entry)
        #expect(rig.own.entries == [entry])
        rig.drain()
        #expect(rig.own.entries == [entry])
        #expect(rig.held.value.allSatisfy { $0 == ["a"] } && !rig.held.value.isEmpty)
    }

    @Test func aThemeWrittenOverIsReadAnewEvenWhenItsStampIsTheSame() throws {
        let rig = try Rig()
        try rig.lay("a", title: "One")
        rig.own.refresh()
        rig.drain()
        let stamp = try #require(rig.reads.value.last?.stamps["a"])
        // Written over with the same size and the old modification time: only the stamp's absence forces a read.
        try rig.lay("a", title: "Two")
        var times = [timespec(tv_sec: Int(stamp.modified), tv_nsec: Int((stamp.modified.truncatingRemainder(dividingBy: 1)) * 1e9)),
                     timespec(tv_sec: Int(stamp.modified), tv_nsec: Int((stamp.modified.truncatingRemainder(dividingBy: 1)) * 1e9))]
        #expect(utimensat(AT_FDCWD, rig.folder.file("a")!.path, &times, 0) == 0)
        rig.own.took(try #require(rig.folder.entry("a", title: "One")))
        rig.own.refresh()
        rig.drain()
        #expect(rig.own.entries.map(\.title) == ["Two"])
    }

    @Test func aFileNotShownIsSaidOnce() throws {
        let rig = try Rig()
        try FileManager.default.createDirectory(at: rig.folder.url, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: rig.folder.file("bad")!)
        rig.own.refresh()
        rig.drain()
        rig.own.refresh()
        rig.drain()
        #expect(rig.logged.value.count == 1 && rig.logged.value[0].contains("bad.cozytheme"))
    }
}
