import CozyCore
import Foundation
import Metal
import Testing
@testable import ThemeKit

/// Many pictures of a glyph theme from a list of jobs, on one bake a group (`GlyphJobs`).
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphJobsTests {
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
            GlyphJob(name: "far", moment: .named("ask"), draw: .zoom(tick: 24, zoom: "9223372036854775807,0,10,10@2")),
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

    /// The PNG's width in pixels.
    static func width(_ path: String) throws -> Int {
        try GlyphShotTests.size(of: Data(contentsOf: URL(fileURLWithPath: path))).width
    }

    @Test func aWholeWindowRegionInFullScreenIsDrawnAtHalf() throws {
        // dense at full screen: the window is over 2000 px across at two a point, so zoom-1 cannot be a pixel a pixel.
        let folder = try Self.dense()
        let out = Self.out("half")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url, jobs: [Self.still("whole-window", ticks: [24], size: "full", region: "window")], moments: nil,
            values: [:], out: out)
        let result = report.jobs[0]
        #expect(result.error == nil, "\(result.error ?? "")")
        let zoom = try #require(result.pictures.first { $0.kind == "zoom" }, "\(result)")
        #expect(zoom.line.contains("half"), "\(zoom.line)")
        #expect(try Self.width(zoom.path) <= Pictures.longestSide)
    }

    @Test func aGroupABakeDrewNoJobOfGivesEveryJobOfItItsErrorInsteadOfLooping() throws {
        // A bake whose theme shows a density none of the group's windows asks for (a seam: the real bake always shows
        // the one asked for).
        let folder = try Self.dense()
        let out = Self.out("none")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url, jobs: [Self.still("a", ticks: [24]), Self.still("b", ticks: [48])], moments: nil, values: [:],
            out: out
        ) { folder, values, ticks, wanted, screenWanted, order in
            var theme = try GlyphBake.theme(
                folder: folder, values: values, loopTicks: ticks, wanted: wanted, screenWanted: screenWanted, order: order)
            theme.density = 7
            return theme
        }
        #expect(report.jobs.allSatisfy { $0.error?.contains("density") == true }, "\(report.jobs)")
    }

    @Test func aJobsInitCannotMakeWhatTheDecoderRefuses() throws {
        let folder = try Self.dense()
        let out = Self.out("init")
        defer { try? FileManager.default.removeItem(at: out) }
        let bad: [GlyphJob.Draw] = [
            .still(ticks: []), .sheet(from: -1, to: 2, every: nil, sheets: nil),
            .film(from: 0, to: .infinity, every: nil), .film(from: .nan, to: 1, every: nil),
        ]
        for draw in bad {
            let job = GlyphJob(name: "bad", moment: .named("ask"), draw: draw)
            let error = #expect(throws: StudioError.self) {
                try GlyphJobs.run(folder: folder.url, jobs: [job], moments: nil, values: [:], out: out)
            }
            #expect(error?.message.contains("job bad") == true, "\(draw): \(error?.message ?? "")")
        }
    }

    @Test func twoJobNamesThatDifferOnlyInCaseAreRefusedBeforeAnyBake() throws {
        let folder = try Self.dense()
        let out = Self.out("case")
        defer { try? FileManager.default.removeItem(at: out) }
        let error = #expect(throws: StudioError.self) {
            try GlyphJobs.run(
                folder: folder.url, jobs: [Self.still("Noon", ticks: [24]), Self.still("noon", ticks: [48])], moments: nil,
                values: [:], out: out)
        }
        #expect(error?.message.contains("two jobs") == true, "\(error?.message ?? "")")
        #expect(!FileManager.default.fileExists(atPath: out.path))
    }

    @Test func aJobWhoseExpectationDoesNotHoldIsAFailedExpectationNotAnError() throws {
        let folder = try Self.dense()
        let out = Self.out("expect")
        defer { try? FileManager.default.removeItem(at: out) }
        // dense's still `stone` always shows, so a moment that expects it never to show fails.
        let moment = Moment(
            name: "never", at: "2026-12-21T22:00", expect: [Moment.Expectation(never: true, holds: ["shows:stone"])])
        let job = GlyphJob(name: "never", moment: .inline(moment), draw: .still(ticks: [24]))
        let report = try GlyphJobs.run(folder: folder.url, jobs: [job], moments: nil, values: [:], out: out)
        let result = report.jobs[0]
        #expect(result.error == nil, "\(result.error ?? "")")
        #expect(result.expectations.contains { !$0.holds }, "\(result.expectations)")
        #expect(report.failed == 1)
    }

    /// A jobs file written beside a run's pictures.
    static func file(_ text: String, in out: URL) throws -> URL {
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let file = out.appendingPathComponent("jobs.json")
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    @Test func theJobsCommandWritesEachPictureAndSaysTheBakes() throws {
        // dense: two stills in one window, so one bake; a picture a line, then the counts.
        let folder = try Self.dense()
        let out = Self.out("command")
        defer { try? FileManager.default.removeItem(at: out) }
        let file = try Self.file(
            #"[{"name": "one", "moment": "ask", "draw": "still", "ticks": [24]}, {"name": "two", "moment": "ask", "draw": "still", "ticks": [48]}]"#,
            in: out)
        let run = try runTool(["jobs", folder.url.path, file.path, "--out", out.appendingPathComponent("pictures").path], limit: .seconds(60))
        #expect(run.status == 0, "\(run.stderr)\(run.stdout)")
        let lines = run.stdout.split(separator: "\n").map(String.init)
        let pictureLines = lines.filter { $0.hasPrefix("/") }
        #expect(lines.last == "jobs: \(pictureLines.count) pictures, 0 failed, 1 bake", "\(lines)")
        #expect(!pictureLines.isEmpty && pictureLines.allSatisfy { line in
            FileManager.default.fileExists(atPath: String(line.split(separator: " ").first!)) && line.contains("landed: tick")
        }, "\(lines)")
    }

    @Test func jobsRefusesASceneFolder() throws {
        let scene = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/tiny")
        let out = Self.out("scene")
        defer { try? FileManager.default.removeItem(at: out) }
        let file = try Self.file("[]", in: out)
        let run = try runTool(["jobs", scene.path, file.path, "--out", out.appendingPathComponent("pictures").path])
        #expect(run.status == 2 && run.stderr.contains("jobs is a glyph theme's"), "\(run.status) \(run.stderr)")
        #expect(!FileManager.default.fileExists(atPath: out.appendingPathComponent("pictures").path))
    }

    @Test func aJobsCommandWhoseExpectationDoesNotHoldExitsOneWithoutAnError() throws {
        let folder = try Self.dense()
        let out = Self.out("expect-exit")
        defer { try? FileManager.default.removeItem(at: out) }
        let file = try Self.file(
            #"[{"name": "never", "draw": "still", "ticks": [24], "moment": {"name": "never", "at": "2026-12-21T22:00", "expect": [{"never": true, "holds": ["shows:stone"]}]}}]"#,
            in: out)
        let run = try runTool(["jobs", folder.url.path, file.path, "--out", out.appendingPathComponent("p").path, "--json"], limit: .seconds(60))
        #expect(run.status == 1, "\(run.status) \(run.stderr)")
        let json = try #require(JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any])
        let job = try #require((json["jobs"] as? [[String: Any]])?.first)
        #expect(job["error"] == nil && (job["expectations"] as? [[String: Any]])?.contains { $0["holds"] as? Bool == false } == true, "\(job)")
    }

    @Test func aJobWithSecondsBeyondTheLongestRunIsRefusedByName() throws {
        // Seconds are turned into ticks as the job is read and planned: a huge one must be refused first, not overflow.
        let file = Self.out("huge").appendingPathExtension("json")
        defer { try? FileManager.default.removeItem(at: file) }
        let texts = [
            #"{"name": "t", "moment": "ask", "draw": "still", "times": [1e300]}"#,
            #"{"name": "t", "moment": "ask", "draw": "zoom", "time": 1e300, "zoom": "0,0,10,10@2"}"#,
            #"{"name": "t", "moment": "ask", "draw": "sheet", "from": 0, "to": 1e30}"#,
            #"{"name": "t", "moment": "ask", "draw": "film", "from": 1e30, "to": 1e31}"#,
        ]
        for text in texts {
            try "[\(text)]".write(to: file, atomically: true, encoding: .utf8)
            let error = #expect(throws: StudioError.self) { try GlyphJobs.load(file) }
            #expect(error?.message.contains("job t:") == true, "\(text): \(error?.message ?? "")")
        }
        let folder = try Self.dense()
        let out = Self.out("huge-plan")
        defer { try? FileManager.default.removeItem(at: out) }
        for draw in [GlyphJob.Draw.sheet(from: 0, to: 1e30, every: nil, sheets: nil), .film(from: 1e30, to: 1e31, every: nil)] {
            let error = #expect(throws: StudioError.self) {
                try GlyphJobs.run(folder: folder.url, jobs: [GlyphJob(name: "t", moment: .named("ask"), draw: draw)], moments: nil, values: [:], out: out)
            }
            #expect(error?.message.contains("job t:") == true, "\(draw): \(error?.message ?? "")")
        }
    }

    @Test func aJobsInlineMomentWithAnUnknownFieldIsRefused() throws {
        let file = Self.out("inline").appendingPathExtension("json")
        defer { try? FileManager.default.removeItem(at: file) }
        try #"[{"name": "a", "moment": {"name": "x", "at": "2026-12-21T22:00", "size": "full"}, "draw": "still", "ticks": [1]}]"#
            .write(to: file, atomically: true, encoding: .utf8)
        let error = #expect(throws: StudioError.self) { try GlyphJobs.load(file) }
        #expect(error?.message.contains("the moment x has no field \"size\"") == true, "\(error?.message ?? "")")
    }

    /// A job with no size of a two-form theme is drawn over the whole screen, as look draws it: its forms are found by
    /// running the screen form first, so a strip that fails does not send it to the panel (Neon and Codex, 2026-12-21).
    @Test func anUnsizedJobOfATwoFormThemeIsDrawnOnTheScreenEvenWhenItsStripFails() throws {
        let folder = try GlyphFormCheckTests.bench([("  // One small disc once round", """
              if (g.form === "strip") throw new Error("the strip is broken");
              // One small disc once round
            """)])
        let out = Self.out("screen-first")
        defer { try? FileManager.default.removeItem(at: out) }
        let job = GlyphJob(
            name: "noon", moment: .inline(Moment(name: "noon", at: "2026-06-21T13:00", steps: [])), draw: .still(ticks: [0]))
        let report = try GlyphJobs.run(folder: folder.url, jobs: [job], moments: nil, values: [:], out: out)
        let result = try #require(report.jobs.first)
        #expect(result.error == nil, "\(result.error ?? "")")
        let path = try #require(result.pictures.first { $0.kind == "whole" }?.path, "\(result)")
        #expect(try Self.width(path) == ShotOptions.fullSize.width)
    }

    @Test func aJobWhoseThemeThrowsSaysTheSandboxsLineNotTheErrorsDump() throws {
        // A bake that throws in the theme's script: every job of its group says what `bake` would, not a Swift dump.
        let folder = try ThemeFolder(
            manifest: #"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#,
            files: ["t.js": "throw new Error('the canvas is not ready');"])
        let out = Self.out("throws")
        defer { try? FileManager.default.removeItem(at: out) }
        let job = GlyphJob(
            name: "noon", moment: .inline(Moment(name: "noon", at: "2026-12-21T12:00", steps: [])), draw: .still(ticks: [0]))
        let report = try GlyphJobs.run(folder: folder.url, jobs: [job], moments: nil, values: [:], out: out)
        let error = try #require(report.jobs.first?.error)
        #expect(error.contains("the canvas is not ready"), "\(error)")
        #expect(!error.contains("script(") && !error.contains("JSSandboxError"), "\(error)")
    }

    @Test func aGlyphLooksZoomOutsideTheFrameIsRefusedNamingTheFrame() throws {
        // A zoom box past the frame's edge would be cropped while its rulers still count from the box's corner.
        let folder = try Self.dense()
        let out = Self.out("zoom")
        defer { try? FileManager.default.removeItem(at: out) }
        for box in ["-20,-20,100,100@2", "5000,5000,10,10@2", "9223372036854775807,0,10,10@2"] {
            #expect {
                _ = try GlyphStudio.look(folder: folder.url, moment: "ask", tick: 24, zoom: box, out: out)
            } throws: { "\($0)".contains("is not inside the frame") }
        }
        _ = try GlyphStudio.look(folder: folder.url, moment: "ask", tick: 24, zoom: "0,0,100,100@2", out: out)
    }

    @Test func numbersNearTheirEndsAreRefusedNotTrapped() throws {
        // A second, a box or a scale near Int's or Double's end once trapped in the conversion or the sum.
        let folder = try Self.dense()
        let out = Self.out("ends")
        defer { try? FileManager.default.removeItem(at: out) }
        #expect(throws: StudioError.self) {
            try GlyphStudio.look(folder: folder.url, moment: "ask", time: 1e30, out: out)
        }
        #expect(throws: (any Error).self) {
            try GlyphStudio.look(folder: folder.url, moment: "ask", tick: 24, region: "9223372036854775807,0,1,1", out: out)
        }
        #expect(throws: (any Error).self) {
            try GlyphStudio.look(folder: folder.url, moment: "ask", tick: 24, zoom: "0,0,2,2@9223372036854775807", out: out)
        }
        let job = GlyphJob(name: "huge", moment: .named("ask"), draw: .zoom(tick: 24, zoom: "0,0,2,2@9223372036854775807"))
        #expect(throws: StudioError.self) {
            try GlyphJobs.run(folder: folder.url, jobs: [job], moments: nil, values: [:], out: out)
        }
    }

    @Test func aJobSaysWhichUnitItsRegionWasReadIn() throws {
        // A glyph region is in the window's pixels, two a point, never in points: each landed line that read one says so.
        let folder = try Self.dense()
        let out = Self.out("unit")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url,
            jobs: [Self.still("still", ticks: [24], region: "canvas"),
                   GlyphJob(name: "sheet", moment: .named("ask"), draw: .sheet(from: 0, to: 0.5, every: 6, sheets: 1), region: "canvas"),
                   GlyphJob(name: "film", moment: .named("ask"), draw: .film(from: 0, to: 0.1, every: nil), region: "canvas"),
                   GlyphJob(name: "plain", moment: .named("ask"), draw: .film(from: 0, to: 0.1, every: nil))],
            moments: nil, values: [:], out: out)
        for name in ["still", "sheet", "film"] {
            let result = try #require(report.jobs.first { $0.name == name })
            #expect(result.error == nil, "\(name): \(result.error ?? "")")
            #expect(!result.landed.isEmpty)
            for line in result.landed {
                #expect(line.hasSuffix("region canvas in window pixels (two a point)"), "\(name): \(line)")
            }
        }
        // A film without a region read none, and says none.
        let plain = try #require(report.jobs.first { $0.name == "plain" })
        #expect(plain.landed.allSatisfy { !$0.contains("region") }, "\(plain.landed)")
    }

    @Test func aFilmWithARegionWritesTheRegionBesideTheWholeFrame() throws {
        // A swimmer that moves a column a tick, and a stone apart from it: the film cut to the swimmer is one box for
        // the whole span, the union of its boxes, so it moves within the frame rather than being held at its corner.
        let body = """
            g.loop("a", {seconds: 3 / 24, every: 1}, (f, k) => { for (let r = 12; r <= 14; r++) f.put(2 + 3 * k, r, {mark: "dot", ink: white}); });
              g.still("b", (f) => { for (let r = 3; r <= 5; r++) f.put(16, r, {mark: "dot", ink: white}); });
            """
        let folder = try GlyphDensityBakeTests.folder(canvas: GlyphToneBakeTests.canvas, body: body)
        let moment = Moment(name: "noon", at: "2026-12-21T12:00", steps: [])
        let out = Self.out("film-region")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url,
            jobs: [
                GlyphJob(
                    name: "cut", moment: .inline(moment), draw: .film(from: 0, to: 0.1, every: nil), size: "960x600",
                    region: "layer:a")
            ],
            moments: nil, values: [:], out: out)
        let result = report.jobs[0]
        #expect(result.error == nil, "\(result.error ?? "")")
        let theme = try GlyphBake.theme(folder: folder.url, loopTicks: 0...2)
        let options = try GlyphMomentRun(moment: moment, theme: theme, size: "960x600", textRight: nil, forms: [.strip])
            .options
        let boxes = try (0...2).map {
            try GlyphShot.rect("layer:a", theme: theme, options: options, tick: $0, scale: GlyphShot.scale)
        }
        // The swimmer's box moves, so a box a tick would differ from the union.
        #expect(Set(boxes.map(\.x)).count > 1, "\(boxes)")
        let union = boxes.dropFirst().reduce(boxes[0]) { u, b in
            let x = min(u.x, b.x), y = min(u.y, b.y)
            return PixelRect(x: x, y: y, w: max(u.x + u.w, b.x + b.w) - x, h: max(u.y + u.h, b.y + b.h) - y)
        }
        let folderOut = out.appendingPathComponent("cut")
        for tick in 0...2 {
            let whole = try Reference.load(folderOut.appendingPathComponent("tick-\(tick).png"))
            #expect(union.w < whole.width && union.h < whole.height, "\(union)")
            let cutFile = folderOut.appendingPathComponent("region/tick-\(tick).png")
            #expect(FileManager.default.fileExists(atPath: cutFile.path), "tick \(tick): \(result.pictures.map(\.path))")
            guard FileManager.default.fileExists(atPath: cutFile.path) else { continue }
            let cut = try Reference.load(cutFile)
            #expect(cut.width == union.w && cut.height == union.h, "tick \(tick): \(cut.width) × \(cut.height), union \(union)")
            #expect(cut.rgb == whole.cropped(union).rgb, "tick \(tick)")
            let picture = try #require(result.pictures.first { $0.path == cutFile.path })
            #expect(picture.kind == "film-region" && picture.rect == union, "\(picture)")
        }
        // The whole frames stay the film's own kind, one a tick.
        #expect(result.pictures.filter { $0.kind == "film" }.count == 3)
    }

    /// A film job plays its moment's lapse: from midnight at Greenwich at 4 320, the sun stands over Greenwich at
    /// second 10, as the moment expects.
    @Test func aFilmJobTakesItsMomentsLapse() throws {
        let moment = Moment(
            name: "day", at: "2026-12-21T01:00", lapse: 4320,
            expect: [Moment.Expectation(at: 10, holds: ["in:sunLongitude:-5:5"])])
        let folder = try Self.dense()
        let out = Self.out("film-lapse")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url,
            jobs: [GlyphJob(name: "day", moment: .inline(moment), draw: .film(from: 0, to: 0.1, every: nil))],
            moments: nil, values: [:], out: out)
        let result = report.jobs[0]
        #expect(result.error == nil, "\(result.error ?? "")")
        #expect(result.expectations.count == 1 && result.expectations.allSatisfy(\.holds), "\(result.expectations)")
    }

    /// A layer blank on some of a film's ticks (a fish out of the window, a clip not yet playing) still gives the film:
    /// its whole frames, and crops to the box of the ticks where it shows.
    @Test func aFilmWhoseRegionIsBlankOnSomeTicksIsStillMade() throws {
        let body = """
            g.loop("a", {seconds: 3 / 24, every: 1}, (f, k) => { if (k === 1) for (let r = 12; r <= 14; r++) f.put(5, r, {mark: "dot", ink: white}); });
              g.still("b", (f) => { for (let r = 3; r <= 5; r++) f.put(16, r, {mark: "dot", ink: white}); });
            """
        let folder = try GlyphDensityBakeTests.folder(canvas: GlyphToneBakeTests.canvas, body: body)
        let moment = Moment(name: "noon", at: "2026-12-21T12:00", steps: [])
        let out = Self.out("film-blank")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url,
            jobs: [GlyphJob(name: "cut", moment: .inline(moment), draw: .film(from: 0, to: 0.1, every: nil), region: "layer:a")],
            moments: nil, values: [:], out: out)
        let result = report.jobs[0]
        #expect(result.error == nil, "\(result.error ?? "")")
        #expect(result.pictures.filter { $0.kind == "film" }.count == 3)
        #expect(result.pictures.filter { $0.kind == "film-region" }.count == 3)
    }

    /// A film's region with a box on no tick (a misspelt layer) is refused, not written as a film without its crops.
    @Test func aFilmWhoseRegionNeverShowsIsRefused() throws {
        let body = """
            g.still("b", (f) => { for (let r = 3; r <= 5; r++) f.put(16, r, {mark: "dot", ink: white}); });
            """
        let folder = try GlyphDensityBakeTests.folder(canvas: GlyphToneBakeTests.canvas, body: body)
        let moment = Moment(name: "noon", at: "2026-12-21T12:00", steps: [])
        let out = Self.out("film-misspelt")
        defer { try? FileManager.default.removeItem(at: out) }
        let report = try GlyphJobs.run(
            folder: folder.url,
            jobs: [GlyphJob(name: "cut", moment: .inline(moment), draw: .film(from: 0, to: 0.1, every: nil), region: "layer:bb")],
            moments: nil, values: [:], out: out)
        #expect(report.jobs[0].error != nil)
    }
}
