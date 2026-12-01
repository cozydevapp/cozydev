import CozyCore
import Foundation
import ImageIO
import Testing
@testable import ThemeKit

/// The compare's map of mechanisms, its regions and verdicts, and one whole run on a small window.
struct CompareRunTests {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let lighthouse = repo.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")

    static func layout(_ width: Int = 1512, _ height: Int = 982, scale: Int = 2) throws -> CompareLayout {
        let doc = try Shot.doc(lighthouse)
        var layout = CompareLayout(width: width, height: height, scale: scale, doc: doc)
        layout.setPalettes(doc, elevation: 15)
        layout.sun = SIMD2(1200, 200)
        layout.solarSun = SIMD2(1200, 200)
        return layout
    }

    /// Every reference in a string, each as its file and its last line: `path:line`, `path:a-b`, a bare path, and
    /// a bare `:line` after them, which means the file named before it ("clouds.ts:133 body mix, :134-137 plates").
    static func references(_ text: String) -> [(path: String, line: Int?)] {
        let pattern = #"([A-Za-z][\w/+.-]*\.(?:ts|swift|metal|js|h))(?::(\d+)(?:-(\d+))?)?|(?<![\w.]):(\d+)(?:-(\d+))?"#
        let regex = try! NSRegularExpression(pattern: pattern)
        let ns = text as NSString
        var out: [(String, Int?)] = []
        var last: String?
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            func group(_ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : ns.substring(with: m.range(at: i)) }
            if let path = group(1) {
                last = path
                out.append((path, (group(3) ?? group(2)).flatMap { Int($0) }))
            } else if let path = last, let line = (group(5) ?? group(4)).flatMap({ Int($0) }) {
                out.append((path, line))
            }
        }
        return out
    }

    @Test func referencesAreAllRead() {
        let refs = Self.references("hooks/glsl/clouds.ts:133 body mix, :134-137 two plates")
        #expect(refs.map(\.path) == ["hooks/glsl/clouds.ts", "hooks/glsl/clouds.ts"])
        #expect(refs.map(\.line) == [133, 137])
        let two = Self.references("Themes/lighthouse/routine.js horizon 0.38, Themes/lighthouse/sea.js (cadence 1)")
        #expect(two.map(\.path) == ["Themes/lighthouse/routine.js", "Themes/lighthouse/sea.js"])
        #expect(two.allSatisfy { $0.line == nil })
    }

    @Test func everyNamedPartHasItsTwoMechanisms() throws {
        let layout = try Self.layout()
        let solar = SolarPreview.defaultSource
        let hasSolar = FileManager.default.fileExists(atPath: solar.appendingPathComponent("hooks").path)
        for part in ComparePart.allCases {
            let m = Mechanisms.of(part, layout, moment: CompareMoment())
            #expect(m.part == part)
            #expect(!m.solar.code.isEmpty && !m.solar.parameters.isEmpty, "\(part): solar-clawd's side is empty")
            #expect(!m.cozydev.code.isEmpty && !m.cozydev.parameters.isEmpty, "\(part): cozydev's side is empty")
            #expect(!m.difference.isEmpty)
            // The colours each side uses for the part at the moment, on both sides.
            #expect(m.solar.parameters.contains { $0.contains("#") }, "\(part): no colours on solar-clawd's side")
            #expect(m.cozydev.parameters.contains { $0.contains("#") || $0.contains("palette") }, "\(part): no colours on cozydev's side")
            // Each reference names a file that is there, and a line it has.
            for (root, refs, check) in [(Self.repo, m.cozydev.code, true), (solar, m.solar.code, hasSolar)] where check {
                for ref in refs {
                    let found = Self.references(ref)
                    #expect(!found.isEmpty, "\(part): \(ref) names no file")
                    for (path, line) in found {
                    let file = root.appendingPathComponent(path)
                    let text = try? String(contentsOf: file, encoding: .utf8)
                    #expect(text != nil, "\(part): \(ref): no \(file.path)")
                    if let text, let line {
                        #expect(text.split(separator: "\n", omittingEmptySubsequences: false).count >= line, "\(part): \(ref): past the file's end")
                    }
                    }
                }
            }
        }
    }

    @Test func regionsHoldBothSidesParts() throws {
        let l = try Self.layout()
        func holds(_ r: PointRect?, _ p: SIMD2<Double>) -> Bool {
            guard let r else { return false }
            return p.x >= r.x && p.x <= r.maxX && p.y >= r.y && p.y <= r.maxY
        }
        let top = ComparePart.lighthouseTop.region(l, cloud: nil)
        #expect(holds(top, SIMD2(l.solarX, l.solarDeck - 0.35 * l.solarS)))
        #expect(holds(top, try #require(l.places["lens"])))
        #expect(holds(ComparePart.island.region(l, cloud: nil), SIMD2(l.solarX - 2 * l.solarS, l.solarFoot)))
        #expect(holds(ComparePart.man.region(l, cloud: nil), SIMD2(l.solarX - 1.6 * l.solarS, l.solarFoot - 2)))
        #expect(holds(ComparePart.man.region(l, cloud: nil), try #require(l.places["fish"])))
        #expect(holds(ComparePart.sun.region(l, cloud: nil), SIMD2(1200 + 1.9 * l.unit, 200)))
        #expect(ComparePart.moon.region(l, cloud: nil) == nil)
        #expect(ComparePart.cloud.region(l, cloud: nil) == nil)
        // solar-clawd's layout follows the window, Lighthouse's tower does not.
        #expect(abs(l.solarS - 32.175) < 0.001)
        #expect(try Self.layout(960, 600).solarS == 19.5)
        #expect(try Self.layout(960, 600).s == 32)
    }

    @Test func verdictsAndTrends() {
        var row = MeasureRow("sun", "disc radius", "pt", cozydev: 30.4, solar: 31.35, tolerance: 1)
        #expect(!row.differs)
        #expect(row.verdict.hasPrefix("within"))
        row.cozydev = 17.1
        #expect(row.differs)
        #expect(row.verdict.contains("less"))
        row.before = 17.1
        row.cozydev = 30.4
        #expect(row.trend == "closer")
        row.before = 31.3
        #expect(row.trend == "further")
        let colour = MeasureRow("sea", "colour", "ΔE", cozydev: 5, solar: nil, tolerance: 3, isDeltaE: true)
        #expect(colour.differs && colour.verdict.hasPrefix("DIFFERS"))
        #expect(MeasureRow("x", "y", "pt", cozydev: nil, solar: 3, tolerance: 1).verdict.contains("cozydev"))
    }

    @Test func animatedPNGsHoldEveryFrame() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("apng-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let frames = (0..<5).map { Raster(width: 8, height: 6, fill: SIMD3(Double($0) * 50, 0, 0)) }
        try CompareImages.apng(frames, fps: 24, to: url)
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        #expect(CGImageSourceGetCount(source) == 5)
    }

    static let missing = SolarPreview.missing()
    /// The whole run is asked for, never on by default: it takes about 2.5 min in debug, starts a headless Chrome
    /// and runs `npx -y esbuild`, which may reach the network on a cold cache. `COZYDEV_WHOLE_RUN=1 swift test
    /// --filter aWholeRunMakesEveryOutput` runs it. It carries the tag `wholeRun` as well.
    static let wholeRun = ProcessInfo.processInfo.environment["COZYDEV_WHOLE_RUN"] == "1"

    /// One run on a small window that makes every output but the app's (which needs a person's screen), then a
    /// second against it as a baseline. Only with `COZYDEV_WHOLE_RUN=1`, and skipped, saying why, where node,
    /// Chrome or solar-clawd is missing.
    @Test(.tags(.wholeRun), .enabled(if: wholeRun, "the whole run is asked for with COZYDEV_WHOLE_RUN=1"),
          .enabled(if: missing == nil, "solar-clawd's renderer is not here: \(missing ?? "")"), .timeLimit(.minutes(10)))
    func aWholeRunMakesEveryOutput() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("compare-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let first = out.appendingPathComponent("first"), second = out.appendingPathComponent("second")
        var options = try CompareOptions.parse([
            Self.lighthouse.path, "--out", first.path, "--size", "480x300", "--scale", "1", "--at", "2026-10-26T16:30", "--signals", "asking",
            "--crop", "300,100,60,40", "--frames", "3", "--day", "--day-step", "480", "--twilight-step", "30", "--cost",
            "--cost-seconds", "1",
        ])
        options.appBundle = out.appendingPathComponent("none.app")
        let report = try Compare.run(options, log: { _ in })
        let fm = FileManager.default
        for name in [
            "cozydev.png", "solar.png", "solar-terminal.png", "side-by-side.png", "diff.png", "flicker.png", "motion.png",
            "measurements.json", "measurements.md", "moment.txt", "index.html", "day/day.png", "day/dusk.png",
            "motion/cozydev-002.png", "motion/solar-002.png",
        ] {
            #expect(fm.fileExists(atPath: first.appendingPathComponent(name).path), "no \(name)")
        }
        for name in report.regions.keys {
            for suffix in ["", "-cozydev", "-solar", "-diff", "-flicker"] {
                #expect(fm.fileExists(atPath: first.appendingPathComponent("crops/\(name)\(suffix).png").path), "no crops/\(name)\(suffix).png")
            }
        }
        #expect(report.regions["crop-1"] != nil)
        #expect(report.regions["beam"] != nil && report.regions["island"] != nil)
        #expect(report.rows.contains { $0.part == "beam" && $0.solar != nil })
        #expect(report.rows.contains { $0.part == "frame" })
        #expect(report.cost?.isEmpty == false)
        let source = try #require(CGImageSourceCreateWithURL(first.appendingPathComponent("motion.png") as CFURL, nil))
        #expect(CGImageSourceGetCount(source) == 3)
        let page = try String(contentsOf: first.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(!page.contains("http://") && !page.contains("https://"), "the page reaches for the network")
        #expect(page.contains("crops/island.png"))
        let moment = try String(contentsOf: first.appendingPathComponent("moment.txt"), encoding: .utf8)
        #expect(moment.contains("cozydev-theme shot") && moment.contains("node .preview/shader.bundle.mjs"))
        #expect(moment.contains("--waiting asking"))

        let again = try CompareOptions.parse([
            Self.lighthouse.path, "--out", second.path, "--size", "480x300", "--scale", "1", "--at", "2026-10-26T16:30", "--signals", "asking",
            "--baseline", first.path,
        ])
        let later = try Compare.run(again, log: { _ in })
        #expect(later.rows.contains { $0.before != nil && $0.trend != nil })
        let md = try String(contentsOf: second.appendingPathComponent("measurements.md"), encoding: .utf8)
        #expect(md.contains("| before |"))
    }
}

extension Tag {
    /// A test that renders solar-clawd's frames end to end.
    @Tag static var wholeRun: Self
}
