import CozyCore
import Foundation
import Metal
import Testing
@testable import ThemeKit

/// A glyph bake under a run cache: a run made before with the same input is fetched, and the file and map it writes
/// are the bytes a cold bake writes; any part of the input changed is a miss. Each test gives its own cache in a
/// temporary folder; none reads or writes the user's caches.
@Suite struct GlyphBakeCacheTests {
    /// A cache in a fresh temporary folder, kept for the test's life.
    final class Cache {
        let folder: ThemeFolder
        let cache: GlyphRunCache

        init(engine: String = "test", fresh: Bool = false) throws {
            folder = try ThemeFolder(manifest: "{}", files: [:])
            cache = GlyphRunCache(
                folder: folder.url.appendingPathComponent("runs"), engine: engine, cap: 1 << 30, fresh: fresh)
        }

        /// The same folder under another engine.
        func other(engine: String) -> GlyphRunCache {
            GlyphRunCache(folder: cache.folder, engine: engine, cap: cache.cap)
        }
    }

    /// Both forms, densities 1 and 1.5 in each, a value `col` and a still that reads it.
    static func twoForms(body: String = "") throws -> ThemeFolder {
        try GlyphFormBakeTests.folder(
            forms: #"canvas: {columns: 20, rows: 20, anchor: "top", densities: [1, 1.5]}, "#
                + #"screen: {columns: 576, rows: 376, focus: [0.5, 0.45], densities: [1, 1.5]}"#,
            body: #"const col = cozy.value("col", 2); g.still("dot", (f) => f.put(col, 3, {mark: "dot", ink: white}));"#
                + body)
    }

    /// A bake of `folder` into a fresh folder: the report and the file's and map's bytes.
    static func baked(
        _ folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], densities: [Double]? = nil,
        forms: [GlyphForm]? = nil, draw: ((String, GlyphCellSize) throws -> Data)? = nil
    ) throws -> (report: BakeReport, file: Data, map: Data) {
        let out = try ThemeFolder(manifest: "{}", files: [:])
        let file = out.url.appendingPathComponent("t.scene.bin")
        let report = try GlyphBake.bake(
            folder: folder, budget: budget, values: values, out: file, densities: densities, forms: forms,
            shown: nil, draw: draw ?? GlyphCharDraw.images)
        return (
            report, try Data(contentsOf: file), try Data(contentsOf: SourceMap.url(forScene: file))
        )
    }

    static func made(_ runs: [RunUse]) -> [RunUse] { runs.filter { !$0.fetched } }

    /// The forms a baked folder declares come from the bake's own first run, fetched, and nothing is told; with a
    /// cache that lacks it the run is made, and told once before it.
    @Test func theFormsOfABakedFolderAreFetchedAndAMissIsToldOnce() throws {
        let theme = try Self.twoForms()
        let warm = try Cache(), cold = try Cache()
        var told = 0
        let fetched = try GlyphRunCache.$current.withValue(warm.cache) {
            _ = try Self.baked(theme.url)
            return try GlyphBake.declaredForms(folder: theme.url) { told += 1 }
        }
        #expect(fetched == ["strip", "screen"])
        #expect(told == 0)
        let made = try GlyphRunCache.$current.withValue(cold.cache) {
            try GlyphBake.declaredForms(folder: theme.url) { told += 1 }
        }
        #expect(made == ["strip", "screen"])
        #expect(told == 1)
    }

    @Test func aWarmBakeWritesTheColdBakesBytes() throws {
        let theme = try Self.twoForms()
        let cache = try Cache()
        try GlyphRunCache.$current.withValue(cache.cache) {
            let cold = try Self.baked(theme.url)
            let warm = try Self.baked(theme.url)
            // Two forms at two densities each: four runs, none fetched cold, all fetched warm.
            #expect(cold.report.runs.count == 4, "\(cold.report.runs)")
            #expect(cold.report.runs.allSatisfy { !$0.fetched }, "\(cold.report.runs)")
            #expect(warm.report.runs.count == 4 && warm.report.runs.allSatisfy(\.fetched), "\(warm.report.runs)")
            #expect(warm.file == cold.file)
            #expect(warm.map == cold.map)
        }
    }

    @Test func eachPartOfTheInputMisses() throws {
        let theme = try Self.twoForms()
        let cache = try Cache()
        try GlyphRunCache.$current.withValue(cache.cache) {
            let first = try Self.baked(theme.url, densities: [1], forms: [.strip])
            #expect(first.report.runs.count == 1 && Self.made(first.report.runs).count == 1, "\(first.report.runs)")
            let again = try Self.baked(theme.url, densities: [1], forms: [.strip])
            #expect(again.report.runs.count == 1 && again.report.runs.allSatisfy(\.fetched), "\(again.report.runs)")

            // A value given.
            let valued = try Self.baked(theme.url, values: ["col": "5"], densities: [1], forms: [.strip])
            #expect(!Self.made(valued.report.runs).isEmpty, "value: \(valued.report.runs)")
            // The screen form.
            let screen = try Self.baked(theme.url, densities: [1], forms: [.screen])
            #expect(!Self.made(screen.report.runs).isEmpty, "screen: \(screen.report.runs)")
            // A further density: its run is made, density 1's fetched.
            let denser = try Self.baked(theme.url, densities: [1, 1.5], forms: [.strip])
            #expect(
                Self.made(denser.report.runs).map(\.density) == [1.5] && denser.report.runs.count == 2,
                "density: \(denser.report.runs)")
            // Another budget.
            var budget = JSBudget.glyphs
            budget.interruptTicks += 1
            let budgeted = try Self.baked(theme.url, budget: budget, densities: [1], forms: [.strip])
            #expect(!Self.made(budgeted.report.runs).isEmpty, "budget: \(budgeted.report.runs)")

            // A source edited: its run is made and its file is not the cached bake's.
            let source = theme.url.appendingPathComponent("t.js")
            let text = try String(contentsOf: source, encoding: .utf8)
            try text.replacingOccurrences(of: #"cozy.value("col", 2)"#, with: #"cozy.value("col", 4)"#)
                .write(to: source, atomically: true, encoding: .utf8)
            let edited = try Self.baked(theme.url, densities: [1], forms: [.strip])
            #expect(!Self.made(edited.report.runs).isEmpty, "edited: \(edited.report.runs)")
            #expect(edited.file != first.file)
            try text.write(to: source, atomically: true, encoding: .utf8)
        }
        // Another engine, the same folder.
        try GlyphRunCache.$current.withValue(cache.other(engine: "other")) {
            let other = try Self.baked(theme.url, densities: [1], forms: [.strip])
            #expect(!Self.made(other.report.runs).isEmpty, "engine: \(other.report.runs)")
        }
        // A picture's run for some ticks of a loop is not the run for others.
        try GlyphRunCache.$current.withValue(cache.cache) {
            let tally = RunTally()
            try GlyphBake.$tally.withValue(tally) {
                _ = try GlyphBake.theme(folder: theme.url, loopTicks: 0...0)
                _ = try GlyphBake.theme(folder: theme.url, loopTicks: 24...24)
            }
            #expect(tally.uses.count == 2 && tally.uses[1].fetched == false, "\(tally.uses)")
        }
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func aDrawFunctionThatRemembersFailsPureWithAWarmCache() throws {
        let folder = try GlyphCheckTests.edited([
            (GlyphCheckTests.fish, "let calls = 0;\n" + GlyphCheckTests.fish.replacingOccurrences(of: "c = k - 2; c <= k", with: "c = calls - 2; c <= calls")),
            ("f.put(c, r, {mark: \"dot\", size: 0.5, ink: fishInk, ground: 0.25});\n    }\n", "f.put(c, r, {mark: \"dot\", size: 0.5, ink: fishInk, ground: 0.25});\n    }\n    calls++;\n"),
        ])
        let cache = try Cache()
        try GlyphRunCache.$current.withValue(cache.cache) {
            let whole = try Self.baked(folder.url)
            #expect(!whole.report.runs.isEmpty)
            let findings = try GlyphCheck.run(folder: folder.url, only: ["pure"])
            #expect(GlyphCheckTests.names(findings).contains("pure"), "\(findings)")
        }
    }

    @Test func aThemeThatAsksForCharactersRunsNothingWarm() throws {
        let cache = try Cache()
        try GlyphRunCache.$current.withValue(cache.cache) {
            let cold = try Self.baked(GlyphCharBakeTests.letters, draw: GlyphCharBakeTests.full)
            let warm = try Self.baked(GlyphCharBakeTests.letters, draw: GlyphCharBakeTests.full)
            // The ask, then densities 1 and 1.5 with the characters.
            #expect(cold.report.runs.count == 3 && cold.report.runs.allSatisfy { !$0.fetched }, "\(cold.report.runs)")
            #expect(warm.report.runs.count == 3 && warm.report.runs.allSatisfy(\.fetched), "\(warm.report.runs)")
            #expect(warm.file == cold.file)
            #expect(warm.map == cold.map)
        }
    }

    @Test func aRunThatThrowsIsNotKept() throws {
        // A loop long enough to spend more than one tick of the interrupt handler.
        let theme = try Self.twoForms(body: " let spent = 0; for (let i = 0; i < 1e6; i++) spent += i;")
        let cache = try Cache()
        try GlyphRunCache.$current.withValue(cache.cache) {
            #expect(throws: BakeError.self) {
                _ = try Self.baked(theme.url, budget: JSBudget(interruptTicks: 1), densities: [1], forms: [.strip])
            }
        }
        #expect(try cache.cache.size().entries == 0)
    }

    @Test func aBakeWithoutACacheKeepsNothing() throws {
        let theme = try Self.twoForms()
        #expect(GlyphRunCache.current == nil)
        _ = try Self.baked(theme.url, densities: [1], forms: [.strip])
        let second = try Self.baked(theme.url, densities: [1], forms: [.strip])
        #expect(second.report.runs.count == 1, "\(second.report.runs)")
        #expect(second.report.runs.allSatisfy { !$0.fetched }, "\(second.report.runs)")
    }

    @Test func aRefusedFormIsNoRunAndIsNotKept() throws {
        // A theme of the screen alone: the bake asks for the strip first, which cozy.glyphs refuses at once.
        let theme = try GlyphFormBakeTests.folder(forms: GlyphFormBakeTests.screen, body: "")
        let cache = try Cache()
        try GlyphRunCache.$current.withValue(cache.cache) {
            let baked = try Self.baked(theme.url)
            #expect(!baked.report.runs.isEmpty && baked.report.runs.allSatisfy { $0.form == .screen }, "\(baked.report.runs)")
            #expect(try cache.cache.size().entries == baked.report.runs.count)
        }
    }

    @Test func twoBakesAtOnceRunOnce() throws {
        let theme = try Self.twoForms()
        let cache = try Cache()
        let reports = Reports()
        DispatchQueue.concurrentPerform(iterations: 2) { _ in
            GlyphRunCache.$current.withValue(cache.cache) {
                reports.add(Result { try Self.baked(theme.url).report })
            }
        }
        let runs = try reports.all.map { try $0.get().runs }
        #expect(runs.count == 2 && runs.allSatisfy { $0.count == 4 }, "\(runs)")
        // Each run is made by one bake and fetched by the other.
        #expect(runs.flatMap(Self.made).count == 4, "\(runs)")
    }

    final class Reports: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: [Result<BakeReport, Error>] = []
        func add(_ result: Result<BakeReport, Error>) { lock.withLock { kept.append(result) } }
        var all: [Result<BakeReport, Error>] { lock.withLock { kept } }
    }
}
