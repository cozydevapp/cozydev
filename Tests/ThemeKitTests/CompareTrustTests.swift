import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// What the compare refuses to touch, and what it refuses to pass off as a finding: the scratch copy's folder,
/// rows with a side missing, colour samples it could not take on both sides, sizes no detection gives, samples of
/// different things, and layout figures.
struct CompareTrustTests {
    static func folder(_ name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("trust-\(UUID().uuidString)/\(name)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: The scratch copy

    @Test func aCopyInsideSolarClawdIsRefused() throws {
        let solar = try Self.folder("solar-clawd")
        let error = #expect(throws: CompareError.self) {
            try SolarPreview.checkCopy(source: solar, copy: solar.appendingPathComponent("copy"))
        }
        #expect(error?.message.contains("inside") == true)
        #expect(throws: CompareError.self) { try SolarPreview.checkCopy(source: solar, copy: solar) }
    }

    @Test func aNewFolderUnderALinkIntoSolarClawdOrInAnotherCaseIsRefused() throws {
        let solar = try Self.folder("solar-clawd")
        let link = solar.deletingLastPathComponent().appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: solar)
        let error = #expect(throws: CompareError.self) {
            try SolarPreview.checkCopy(source: solar, copy: link.appendingPathComponent("newdir"))
        }
        #expect(error?.message.contains("inside") == true)
        let otherCase = solar.deletingLastPathComponent().appendingPathComponent("SOLAR-CLAWD/copy")
        #expect(throws: CompareError.self) { try SolarPreview.checkCopy(source: solar, copy: otherCase) }
    }

    @Test func aCopyHoldingSolarClawdIsRefused() throws {
        let solar = try Self.folder("home/solar-clawd")
        let home = solar.deletingLastPathComponent()
        let error = #expect(throws: CompareError.self) { try SolarPreview.checkCopy(source: solar, copy: home) }
        #expect(error?.message.contains("holds solar-clawd") == true)
        #expect(throws: CompareError.self) { try SolarPreview.checkCopy(source: solar, copy: URL(fileURLWithPath: "/")) }
    }

    @Test func aFolderWithFilesAndNoMarkerIsRefused() throws {
        let solar = try Self.folder("solar-clawd")
        let other = try Self.folder("someones-work")
        try Data("keep me".utf8).write(to: other.appendingPathComponent("notes.txt"))
        let error = #expect(throws: CompareError.self) { try SolarPreview.checkCopy(source: solar, copy: other) }
        #expect(error?.message.contains("did not put there") == true)
    }

    @Test func aMarkedCopyAnEmptyOneANewOneAndTheDefaultAreTaken() throws {
        let solar = try Self.folder("solar-clawd")
        let marked = try Self.folder("marked")
        try Data("x".utf8).write(to: marked.appendingPathComponent("anything"))
        try Data().write(to: marked.appendingPathComponent(SolarPreview.marker))
        try SolarPreview.checkCopy(source: solar, copy: marked)
        try SolarPreview.checkCopy(source: solar, copy: try Self.folder("empty"))
        try SolarPreview.checkCopy(source: solar, copy: solar.deletingLastPathComponent().appendingPathComponent("not-yet"))
        try SolarPreview.checkCopy(source: SolarPreview.defaultSource, copy: SolarPreview.defaultCopy)
    }

    // MARK: Rows

    @Test func aRowWithASideMissingIsNotMeasuredAndListedSo() {
        var row = MeasureRow("sea", "horizon y", "pt", cozydev: nil, solar: 372, tolerance: 1)
        #expect(row.notMeasured)
        #expect(!row.differs)
        #expect(row.verdict.hasPrefix("NOT MEASURED"))
        row.settle()
        #expect(row.status == "not measured")
        var colour = MeasureRow("sea", "colour", "ΔE", cozydev: nil, solar: nil, tolerance: 3, isDeltaE: true)
        colour.note = "the water was not found in cozydev's frame"
        #expect(colour.verdict == "NOT MEASURED: the water was not found in cozydev's frame")
    }

    @Test func theSummaryCountsTheUnmeasured() throws {
        let doc = try Shot.doc(CompareRunTests.lighthouse)
        var report = CompareReport(
            moment: CompareMoment(), layout: CompareLayout(width: 480, height: 300, scale: 1, doc: doc), solarCommit: "x",
            solarCopy: "x", renderer: "x",
            rows: [
                MeasureRow("sea", "horizon y", "pt", cozydev: nil, solar: 372, tolerance: 1),
                MeasureRow("sun", "disc radius", "pt", cozydev: 31, solar: 19, tolerance: 1),
                MeasureRow("tower", "body height (5 s)", "pt", cozydev: 160, solar: 97.5, tolerance: 1).marked(.layout, "layout"),
            ],
            mechanisms: [], regions: [:], commands: [], notes: [], maskedPixels: 0, appDiff: nil, cost: nil, motion: nil, day: [],
            baseline: nil)
        report.settle()
        #expect(report.summary?.notMeasured == ["sea: horizon y"])
        #expect(report.summary?.differing == ["sun: disc radius", "tower: body height (5 s)"])
        #expect(report.summary?.flagged == ["tower: body height (5 s)"])
        let md = report.markdown()
        #expect(md.contains("## Not measured (1 of 3)"))
        #expect(md.contains("FROM THE LAYOUTS, NOT THE FRAMES"))
        let page = ComparePage.html(report)
        #expect(page.contains("Not measured (1 of 3)"))
        #expect(page.contains("Unlike, implausible or layout (1 of 3)"))
    }

    /// A measurer over two small plain frames of Lighthouse's layout.
    static func measurer(width: Int = 480, height: Int = 300) throws -> PartMeasurer {
        let a = Raster(width: width, height: height, fill: SIMD3(60, 110, 220))
        let b = Raster(width: width, height: height, fill: SIMD3(70, 120, 210))
        return PartMeasurer(cozydev: a, solar: b, cozydevLab: LabImage(a), solarLab: LabImage(b),
                            mask: PixelMask(width: width, height: height), layout: try CompareRunTests.layout(width, height, scale: 1))
    }

    @Test func aColourIsNeverTakenFromTheOtherSidesRegion() throws {
        let m = try Self.measurer()
        let only = PixelRect(x: 10, y: 10, w: 20, h: 20)
        for (a, b) in [(only, nil), (nil, only), (nil, nil)] as [(PixelRect?, PixelRect?)] {
            let row = m.colourRow("sea", "full water colour", a, b, what: "water")
            #expect(row.notMeasured)
            #expect(row.cozydev == nil && row.detail == nil)
            #expect(row.verdict.contains("not found") || row.verdict.contains("neither"))
        }
        let both = m.colourRow("sea", "full water colour", only, only)
        #expect(!both.notMeasured)
    }

    @Test func implausibleSizesAreMarked() {
        // The night rocks at 960 × 600: 50 pt against 5.5, where Lighthouse's s over solar-clawd's is 32 / 19.5.
        #expect(PartMeasurer.plausibility(50, 5.5, expected: 32 / 19.5) != nil)
        #expect(PartMeasurer.plausibility(50, 44, expected: 32 / 32.175) == nil)
        #expect(PartMeasurer.plausibility(0.3, 12, expected: 1) != nil)
        #expect(PartMeasurer.plausibility(nil, 12, expected: 1) == nil)
        let row = PartMeasurer.checked(MeasureRow("island", "rocks' width at the waterline", "pt", cozydev: 50, solar: 5.5, tolerance: 1), expected: 32 / 19.5)
        #expect(row.reliability == .implausible)
        #expect(row.verdict.hasPrefix("IMPLAUSIBLE"))
    }

    @Test func menApartOrNotFishingAreUnlike() {
        #expect(PartMeasurer.manSamplesUnlike(cozydevSpot: SIMD2(782, 372), solarSpot: SIMD2(809, 372), fishing: true) != nil)
        #expect(PartMeasurer.manSamplesUnlike(cozydevSpot: SIMD2(1334, 609), solarSpot: SIMD2(1340.5, 609), fishing: true) == nil)
        #expect(PartMeasurer.manSamplesUnlike(cozydevSpot: SIMD2(1334, 609), solarSpot: SIMD2(1334, 609), fishing: false) != nil)
    }

    @Test func layoutFiguresAndTheTopsColourAreMarked() throws {
        let rows = try Self.measurer().lighthouse()
        for name in ["body height (5 s)", "middle from the right edge"] {
            let row = try #require(rows.first { $0.name == name })
            #expect(row.reliability == .layout, "\(name)")
            #expect(row.verdict.hasPrefix("FROM THE LAYOUTS, NOT THE FRAMES"), "\(name)")
        }
        #expect(rows.first { $0.name == "top's colour" }?.reliability == .unlike)
    }

    // MARK: Motion

    @Test func aMissedFrameIsAGapNotADoubleStep() throws {
        let positions: [Double?] = [10, 10.5, nil, 11.5, 12, 12.5]
        let motion = try #require(Measure.motion(positions))
        #expect(motion.steps == [0.5, 0.5, 0.5])
        #expect(motion.unevenness < 1e-9)
        #expect(Measure.motion([10, nil, 11] as [Double?]) == nil)
    }
}
