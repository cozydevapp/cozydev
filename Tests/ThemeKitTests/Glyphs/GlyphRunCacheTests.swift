import Foundation
import Testing
@testable import ThemeKit

/// The cache that keeps glyph themes' sandbox runs by their whole input. Every test has a folder of its own and an
/// engine string of its own; none reads or writes `~/Library/Caches`.
@Suite struct GlyphRunCacheTests {
    /// A fresh folder under the system's temporary directory, removed when `body` returns.
    static func inFolder<T>(_ body: (URL) throws -> T) throws -> T {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("glyph-run-cache-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try body(folder)
    }

    static func cache(_ folder: URL, cap: Int = 1 << 30, wait: Bool = true, fresh: Bool = false) -> GlyphRunCache {
        GlyphRunCache(folder: folder, engine: "test-engine", cap: cap, wait: wait, fresh: fresh)
    }

    static func output(_ seed: Int = 0) -> GlyphRunCache.Output {
        GlyphRunCache.Output(
            json: #"{"layers":[{"name":"water","seed":\#(seed)}]}"#, ticks: 1234 + seed, heapPeak: 5_000_000,
            also: "[[\"main.js\", 12]]",
            bytes: [Data((0..<4096).map { UInt8(truncatingIfNeeded: $0 * 7 + seed) }), Data([1, 2, 3, 0, 255])])
    }

    static let scripts: [(name: String, source: String)] = [
        (name: "cozy.js", source: "var a = 1;"), (name: "main.js", source: "function generate() { return 2; }"),
    ]

    @Test func aStoredRunIsFetchedWhole() throws {
        try Self.inFolder { folder in
            let cache = Self.cache(folder)
            let key = cache.key(scripts: Self.scripts, call: "generate", argument: "{}", also: nil, budget: JSBudget())
            try cache.store(key, .run(Self.output()))
            #expect(cache.fetch(key) == .run(Self.output()))
        }
    }

    @Test func anAskIsFetchedAsAnAsk() throws {
        try Self.inFolder { folder in
            let cache = Self.cache(folder)
            let ask = #"COZY_WANTS_CHARS {"layers":["water"],"chars":"~≈"}"#
            try cache.store("ab12", .ask(ask))
            #expect(cache.fetch("ab12") == .ask(ask))
        }
    }

    @Test func aDamagedEntryIsRunAgain() throws {
        try Self.inFolder { folder in
            let cache = Self.cache(folder)
            try cache.store("cd34", .run(Self.output()))
            let file = cache.entry("cd34")
            try #require(FileManager.default.fileExists(atPath: file.path))
            let whole = try Data(contentsOf: file)
            try whole.prefix(whole.count / 2).write(to: file)
            #expect(cache.fetch("cd34") == nil)
            #expect(!FileManager.default.fileExists(atPath: file.path))

            try cache.store("cd34", .run(Self.output()))
            var flipped = try Data(contentsOf: file)
            flipped[flipped.count - 10] ^= 0x01
            try flipped.write(to: file)
            #expect(cache.fetch("cd34") == nil)
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test func keysDifferForEachPartOfTheInput() throws {
        try Self.inFolder { folder in
            let cache = Self.cache(folder)
            func key(
                _ scripts: [(name: String, source: String)] = Self.scripts, call: String = "generate",
                argument: String = #"{"seed": 1}"#, also: String? = "cozy.rows", budget: JSBudget = JSBudget(),
                in cache: GlyphRunCache = cache
            ) -> String {
                cache.key(scripts: scripts, call: call, argument: argument, also: also, budget: budget)
            }
            var bytesChanged = Self.scripts
            bytesChanged[1].source += " "
            var nameChanged = Self.scripts
            nameChanged[1].name = "main2.js"
            let keys = [
                key(),
                key(bytesChanged),
                key(nameChanged),
                key(Self.scripts.reversed()),
                key(call: "other"),
                key(argument: #"{"seed": 2}"#),
                key(also: "cozy.other"),
                key(also: nil),
                key(also: ""),
                key(budget: JSBudget(interruptTicks: 20_001)),
                key(budget: JSBudget(heapBytes: (256 << 20) + 1)),
                key(budget: JSBudget(stackBytes: (1 << 20) + 1)),
                key(budget: JSBudget(seconds: 30.5)),
                key(budget: JSBudget(bytes: JSSandbox.bytesCap + 1)),
                key(in: GlyphRunCache(folder: folder, engine: "another-engine", cap: 1 << 30)),
            ]
            #expect(Set(keys).count == keys.count)
            #expect(keys.allSatisfy { $0.count == 64 })
        }
    }

    @Test func aNewMacOSBuildMisses() throws {
        try Self.inFolder { folder in
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let executable = folder.appendingPathComponent("cozydev-theme")
            try Data("an executable".utf8).write(to: executable)
            let before = try GlyphRunCache.engine(executable: executable, os: "25A100", machine: "arm64")
            let after = try GlyphRunCache.engine(executable: executable, os: "25A101", machine: "arm64")
            #expect(before != after)
            let one = GlyphRunCache(folder: folder, engine: before, cap: 1 << 30)
            let two = GlyphRunCache(folder: folder, engine: after, cap: 1 << 30)
            let a = one.key(scripts: Self.scripts, call: "generate", argument: "{}", also: nil, budget: JSBudget())
            let b = two.key(scripts: Self.scripts, call: "generate", argument: "{}", also: nil, budget: JSBudget())
            try one.store(a, .run(Self.output()))
            #expect(a != b)
            #expect(two.fetch(b) == nil)
        }
    }

    @Test func aSecondHolderWaitsForTheFirst() throws {
        try Self.inFolder { folder in
            let cache = Self.cache(folder)
            let entered = DispatchSemaphore(value: 0), finished = DispatchSemaphore(value: 0)
            let thread = Thread {
                _ = try? cache.locked("ef56") {
                    entered.signal()
                    Thread.sleep(forTimeInterval: 0.3)
                    try? cache.store("ef56", .run(Self.output()))
                }
                finished.signal()
            }
            thread.start()
            entered.wait()
            let seen = try cache.locked("ef56") { cache.fetch("ef56") }
            finished.wait()
            #expect(seen == .run(Self.output()))
        }
    }

    @Test func aCallThatWillNotWaitIsToldWhoBakes() throws {
        try Self.inFolder { folder in
            let cache = Self.cache(folder)
            let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
            let finished = DispatchSemaphore(value: 0)
            let thread = Thread {
                _ = try? cache.locked("0a0b", label: "screen 1.5") {
                    entered.signal()
                    release.wait()
                }
                finished.signal()
            }
            thread.start()
            entered.wait()
            defer {
                release.signal()
                finished.wait()
            }
            let impatient = Self.cache(folder, wait: false)
            var busy: GlyphRunCache.Busy?
            do {
                _ = try impatient.locked("0a0b") { 1 }
            } catch let error as GlyphRunCache.Busy {
                busy = error
            }
            #expect(busy?.pid == getpid())
            #expect(
                busy?.description
                    == "being baked by process \(getpid()) (screen 1.5); try again when it is done")
        }
    }

    /// A holder that waits is told once, before it waits, who holds the run, so the command line can say whom it
    /// waits for; one that takes the lock at once is told nothing.
    @Test func aWaitingHolderIsToldOnceWhoBakes() throws {
        try Self.inFolder { folder in
            let told = RexProgressTests.Written()
            let waiting = GlyphRunCache(
                folder: folder, engine: "test-engine", cap: 1 << 30,
                waiting: { busy in told.add("\(busy.pid) \(busy.label ?? "-")") })
            let entered = DispatchSemaphore(value: 0), finished = DispatchSemaphore(value: 0)
            let thread = Thread {
                _ = try? Self.cache(folder).locked("1c1d", label: "strip 2") {
                    entered.signal()
                    Thread.sleep(forTimeInterval: 0.3)
                }
                finished.signal()
            }
            thread.start()
            entered.wait()
            try waiting.locked("1c1d") {}
            finished.wait()
            #expect(told.lines == ["\(getpid()) strip 2"])
            try waiting.locked("1c1d") {}
            #expect(told.lines.count == 1)
        }
    }

    /// The line a waiting command line writes names the holder and its run, or says "another process" when the lock
    /// file gave no pid.
    @Test func theWaitingLineNamesWhoBakes() {
        #expect(GlyphRunCache.Busy(pid: 412, label: "screen 2").waitingLine
            == "waiting for process 412 (screen 2), which bakes this run")
        #expect(GlyphRunCache.Busy(pid: 412, label: nil).waitingLine == "waiting for process 412, which bakes this run")
        #expect(
            GlyphRunCache.Busy(pid: 0, label: nil).waitingLine == "waiting for another process, which bakes this run")
    }

    @Test func theLeastRecentlyReadGoFirstOverTheCap() throws {
        try Self.inFolder { folder in
            let roomy = Self.cache(folder)
            for (index, key) in ["11", "22", "33"].enumerated() {
                try roomy.store(key, .run(Self.output(index)))
            }
            let three = try roomy.size()
            #expect(three.entries == 3)
            let cache = Self.cache(folder, cap: three.bytes)
            #expect(cache.fetch("11") != nil)
            try cache.store("44", .run(Self.output(3)))
            #expect(cache.fetch("22") == nil)
            #expect(cache.fetch("11") != nil)
            #expect(cache.fetch("44") != nil)
            #expect(try cache.size().bytes <= three.bytes)
        }
    }

    @Test func aFreshCacheRunsAnewAndStillKeeps() throws {
        try Self.inFolder { folder in
            let fresh = Self.cache(folder, fresh: true)
            try fresh.store("55", .run(Self.output()))
            #expect(fresh.fetch("55") == nil)
            #expect(Self.cache(folder).fetch("55") == .run(Self.output()))
        }
    }

    @Test func locksAreNeitherCountedNorEvicted() throws {
        try Self.inFolder { folder in
            let cache = Self.cache(folder)
            try cache.locked("66") { try cache.store("66", .run(Self.output())) }
            let one = try cache.size()
            try #require(one.entries == 1)
            #expect(one.bytes == (try Data(contentsOf: cache.entry("66"))).count)
            let tight = Self.cache(folder, cap: 0)
            try tight.store("77", .ask("COZY_WANTS_CHARS {}"))
            #expect(try tight.size().entries == 0)
            let lock = cache.entry("66").deletingLastPathComponent().appendingPathComponent("66.lock")
            #expect(FileManager.default.fileExists(atPath: lock.path))
        }
    }

    /// The cache is a saving: a folder that cannot be written (here a file stands where it would be) still bakes,
    /// unlocked and unkept, rather than failing every bake.
    @Test func aCacheThatCannotBeWrittenStillRuns() throws {
        try Self.inFolder { folder in
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let blocked = folder.appendingPathComponent("blocked")
            try Data("not a folder".utf8).write(to: blocked)
            let cache = Self.cache(blocked)
            var ran = 0
            let answer = try cache.locked("ab12") { ran += 1; return 7 }
            #expect(answer == 7 && ran == 1)
        }
    }

    /// Clearing a cache whose folder a person named removes the cache's own places and nothing else of theirs.
    @Test func clearingLeavesWhatIsNotTheCaches() throws {
        try Self.inFolder { folder in
            let cache = Self.cache(folder)
            try cache.locked("ab12") { try cache.store("ab12", .run(Self.output())) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let theirs = folder.appendingPathComponent("notes.txt")
            try Data("mine".utf8).write(to: theirs)
            let alsoTheirs = folder.appendingPathComponent("photos")
            try FileManager.default.createDirectory(at: alsoTheirs, withIntermediateDirectories: true)
            try cache.clear()
            #expect(try cache.size().entries == 0)
            #expect(cache.fetch("ab12") == nil)
            #expect(FileManager.default.fileExists(atPath: theirs.path))
            #expect(FileManager.default.fileExists(atPath: alsoTheirs.path))
        }
    }
}
