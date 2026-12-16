import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// Many pictures of a glyph theme from a list of jobs, on one bake a group (`GlyphJobs`).
@Suite struct GlyphJobsTests {
    /// A fresh folder for a run's pictures, under the temporary directory.
    static func out(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("glyph-jobs-\(name)-\(UUID().uuidString)")
    }

    /// The fixture `dense` (densities 1 and 1.5, a loop, a `question` value) copied with a moments file of one moment,
    /// "ask": the question asked from second 1, by Stockholm's night.
    static func dense() throws -> ThemeFolder {
        let edited = try GlyphCheckTests.edited([], fixture: "dense")
        let source = try String(contentsOf: edited.url.appendingPathComponent("dense.js"), encoding: .utf8)
        return try ThemeFolder(
            manifest: #"{"name": "dense", "kind": "glyphs", "sources": ["dense.js"]}"#,
            files: [
                "dense.js": source,
                "moments.json": #"""
                    {"moments": [{"name": "ask", "at": "2026-12-21T22:00", "steps": [{"at": 1, "do": "signal asking"}]}]}
                    """#,
            ])
    }

    static func still(_ name: String, _ moment: String = "ask", ticks: [Int], size: String? = nil, region: String? = nil,
                      values: [String: String]? = nil) -> GlyphJob {
        GlyphJob(name: name, moment: .named(moment), draw: .still(ticks: ticks), size: size, region: region, values: values)
    }

    static func whole(_ report: GlyphJobs.Report, _ job: String) throws -> Data {
        let result = try #require(report.jobs.first { $0.name == job })
        #expect(result.error == nil, "\(result.error ?? "")")
        let path = try #require(result.pictures.first { $0.kind == "whole" }?.path, "\(result)")
        return try Data(contentsOf: URL(fileURLWithPath: path))
    }

    @Test func twoJobsWithDifferentPinnedNumbersShareOneBakeAndDiffer() throws {
        // A theme written here (GlyphToneBakeTests' canvas) whose parts pick a cell by `worked`; two moments written
        // in the jobs pin it apart.
        let body = """
            g.parts("bar", 8, (f, i) => f.put(i, 4, {mark: "dot", size: 1, ink: white}))
                .follows({what: "pick", of: "worked", line: [[0, 0], [24, 7]]});
            """
        let folder = try ThemeFolder(
            manifest: #"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#,
            files: ["t.js": GlyphDensityBakeTests.source(canvas: GlyphToneBakeTests.canvas, body: body)])
        func pinned(_ worked: Int) -> GlyphJob {
            GlyphJob(
                name: "worked-\(worked)",
                moment: .inline(Moment(
                    name: "worked", at: "2026-12-21T12:00", steps: [Moment.Step(at: 0, do: "number worked \(worked)")])),
                draw: .still(ticks: [24]), region: "window")
        }
        let out = Self.out("pinned")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(folder: folder.url, jobs: [pinned(0), pinned(24)], moments: nil, values: [:], out: out)
        #expect(report.bakes == 1)
        #expect(try Self.whole(report, "worked-0") != Self.whole(report, "worked-24"))
        #expect(report.jobs[1].landed.first?.contains("number:worked=24") == true, "\(report.jobs[1].landed)")
    }

    @Test func aJobOutsideTheOthersTicksDrawsWhatLookDrawsAlone() throws {
        // dense's fish loop draws only the frames a bake's ticks show: tick 40 is far from the other job's tick 2.
        let folder = try Self.dense()
        let out = Self.out("union")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url, jobs: [Self.still("early", ticks: [2]), Self.still("late", ticks: [40])], moments: nil,
            values: [:], out: out.appendingPathComponent("jobs"))
        #expect(report.bakes == 1)
        let alone = try GlyphStudio.look(folder: folder.url, moment: "ask", tick: 40, out: out.appendingPathComponent("look"))
        let looked = try Data(contentsOf: URL(fileURLWithPath: try #require(alone.pictures.first { $0.kind == "whole" }).path))
        #expect(try Self.whole(report, "late") == looked)
    }

    @Test func jobsInTwoWindowsAreBakedOncePerDensity() throws {
        let folder = try Self.dense()
        let out = Self.out("densities")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url, jobs: [Self.still("small", ticks: [24], size: "960x600"), Self.still("full", ticks: [24], size: "full")],
            moments: nil, values: [:], out: out.appendingPathComponent("two"))
        #expect(report.bakes == 2)
        #expect(report.jobs[0].landed.first?.contains("density 1,") == true, "\(report.jobs[0].landed)")
        #expect(report.jobs[1].landed.first?.contains("density 1.5,") == true, "\(report.jobs[1].landed)")
        // Two windows that show the same density are drawn on one bake.
        let same = try GlyphJobs.run(
            folder: folder.url, jobs: [Self.still("small", ticks: [24], size: "960x600"), Self.still("wider", ticks: [24], size: "1000x600")],
            moments: nil, values: [:], out: out.appendingPathComponent("same"))
        #expect(same.bakes == 1)
        #expect(same.jobs.allSatisfy { $0.error == nil && $0.landed.first?.contains("density 1,") == true }, "\(same.jobs)")
    }

    @Test func jobsWithDifferentValuesAreBakedApart() throws {
        // dense's `question` 0 draws the question as a band of cells rather than in points.
        let folder = try Self.dense()
        let out = Self.out("values")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url,
            jobs: [Self.still("as-is", ticks: [48], region: "canvas"),
                   Self.still("fixed", ticks: [48], size: "full", region: "canvas", values: ["question": "0"]),
                   Self.still("grown", ticks: [48], size: "full", region: "canvas")],
            moments: nil, values: [:], out: out)
        // The full-screen jobs share a density but not their values; the one at 960 × 600 has a density of its own.
        #expect(report.bakes == 3)
        #expect(try Self.whole(report, "fixed") != Self.whole(report, "grown"))
    }

    @Test func aBadJobIsRefusedByNameBeforeAnyBake() throws {
        let folder = try Self.dense()
        let bad: [GlyphJob] = [
            Self.still("lost", "no-such-moment", ticks: [24]),
            Self.still("too-late", ticks: [24 * 601]),
            GlyphJob(name: "astray", moment: .named("ask"), draw: .zoom(tick: 24, zoom: "1900,1100,200,200@2")),
        ]
        for job in bad {
            let out = Self.out("bad")
            defer { try? FileManager.default.removeItem(at: out) }
            let error = #expect(throws: StudioError.self) {
                try GlyphJobs.run(
                    folder: folder.url, jobs: [Self.still("good", ticks: [24]), job, Self.still("fine", ticks: [48])],
                    moments: nil, values: [:], out: out)
            }
            #expect(error?.message.contains("job \(Printable.name(job.name))") == true, "\(error?.message ?? "")")
            #expect(!FileManager.default.fileExists(atPath: out.path), "\(job.name) wrote into \(out.path)")
        }
    }

    @Test func aMomentWithTwoSizesAndNoJobSizeIsRefused() throws {
        let folder = try Self.dense()
        let out = Self.out("sizes")
        defer { try? FileManager.default.removeItem(at: out) }
        let twice = Moment(name: "twice", at: "2026-12-21T22:00", sizes: ["960x600", "full"])
        let error = #expect(throws: StudioError.self) {
            try GlyphJobs.run(
                folder: folder.url, jobs: [GlyphJob(name: "both", moment: .inline(twice), draw: .still(ticks: [24]))],
                moments: nil, values: [:], out: out)
        }
        let message = error?.message ?? ""
        #expect(message.contains("job both:") && message.contains("960x600") && message.contains("full"), "\(message)")
        // With a size the job is one window.
        let report = try GlyphJobs.run(
            folder: folder.url, jobs: [GlyphJob(name: "both", moment: .inline(twice), draw: .still(ticks: [24]), size: "full")],
            moments: nil, values: [:], out: out)
        #expect(report.jobs[0].error == nil, "\(report.jobs[0])")
    }

    @Test func anUnknownKeyInAJobIsRefusedNamingIt() throws {
        let file = Self.out("keys").appendingPathExtension("json")
        defer { try? FileManager.default.removeItem(at: file) }
        try #"[{"name": "a", "moment": "ask", "draw": "still", "ticks": [1]}, {"name": "b", "moment": "ask", "draw": "still", "ticks": [1], "sizes": "full"}]"#
            .write(to: file, atomically: true, encoding: .utf8)
        let error = #expect(throws: StudioError.self) { try GlyphJobs.load(file) }
        #expect(error?.message.contains("job b:") == true && error?.message.contains("\"sizes\"") == true, "\(error?.message ?? "")")
        // A key of another draw is refused as well, by name.
        try #"[{"name": "c", "moment": "ask", "draw": "still", "ticks": [1], "zoom": "0,0,10,10@2"}]"#
            .write(to: file, atomically: true, encoding: .utf8)
        let other = #expect(throws: StudioError.self) { try GlyphJobs.load(file) }
        #expect(other?.message.contains("job c:") == true && other?.message.contains("\"zoom\"") == true, "\(other?.message ?? "")")
    }

    @Test func aJobThatFailsWhileDrawingLeavesTheOthersDrawn() throws {
        // A layer's region is known only on the bake: one dense does not have fails as its job is drawn.
        let folder = try Self.dense()
        let out = Self.out("fails")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url,
            jobs: [Self.still("before", ticks: [24]), Self.still("astray", ticks: [24], region: "layer:no-such-layer"),
                   Self.still("after", ticks: [48])],
            moments: nil, values: [:], out: out)
        #expect(report.jobs[1].error?.contains("no-such-layer") == true, "\(report.jobs[1])")
        for name in ["before", "after"] {
            let result = try #require(report.jobs.first { $0.name == name })
            #expect(result.error == nil && !result.pictures.isEmpty, "\(result)")
            #expect(result.pictures.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        }
    }
}
