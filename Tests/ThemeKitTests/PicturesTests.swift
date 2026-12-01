import AVFoundation
import CozyCore
import Foundation
import ImageIO
import Testing
@testable import ThemeKit

@Suite struct PicturesTests {
    let tiny: BakedTiny
    init() throws { tiny = try BakedTiny.shared.get() }

    /// A raster whose pixel at (x, y) is (x, y, 0), opaque.
    static func grid(_ width: Int, _ height: Int) -> Raster {
        var raster = Raster(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width { raster[x, y] = SIMD3(Double(x), Double(y), 0) }
        }
        return raster
    }

    /// A fresh folder under the system's temporary one.
    static func temp(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("pictures-\(name)-\(UUID().uuidString)")
    }

    @Test func aZoomMagnifiesByAWholeNumber() throws {
        let zoomed = try Pictures.zoom(Self.grid(4, 3), rect: PixelRect(x: 1, y: 1, w: 2, h: 1), scale: 3)
        #expect(zoomed.width == 6 && zoomed.height == 3)
        #expect(zoomed.cropped(PixelRect(x: 0, y: 0, w: 3, h: 3)) == Self.grid(4, 3).cropped(PixelRect(x: 1, y: 1, w: 1, h: 1)).magnified(3))
    }

    @Test func aPictureOverTheLimitIsRefusedWithItsNumbers() throws {
        let error = #expect(throws: PicturesError.self) {
            try Pictures.zoom(Self.grid(960, 600), rect: PixelRect(x: 0, y: 0, w: 960, h: 600), scale: 3)
        }
        #expect(error?.message.contains("2880 × 1800") == true && error?.message.contains("2000") == true)
    }

    @Test func theScaleIsTheLargestThatFits() throws {
        #expect(try Pictures.scale(for: PixelRect(x: 0, y: 0, w: 72, h: 60), columns: 4, rows: 3) == 6)     // 4 × 72 × 6 = 1728
        #expect(try Pictures.scale(for: PixelRect(x: 0, y: 0, w: 72, h: 60)) == 8)
        #expect(try Pictures.scale(for: PixelRect(x: 0, y: 0, w: 960, h: 600)) == 2)
        #expect(throws: PicturesError.self) { try Pictures.scale(for: PixelRect(x: 0, y: 0, w: 960, h: 600), columns: 4, rows: 3) }
    }

    @Test func theCellsOfAClipFitOneSheetUnlessMoreAreAsked() {
        #expect(Pictures.cellTicks(from: 0, to: 48, every: nil) == [0, 5, 10, 15, 20, 25, 30, 35, 40, 45])      // 49 ticks, every fifth
        #expect(Pictures.cellTicks(from: 144, to: 720, every: nil).count == 12)                                  // 577 ticks, every 49th
        #expect(Pictures.cellTicks(from: 0, to: 11, every: nil) == Array(0...11))
        #expect(Pictures.cellTicks(from: 0, to: 48, every: 2).count == 25)
    }

    @Test func aSheetHoldsAtMostTwelveCellsAndLeavesThemWhole() throws {
        let cell = Self.grid(40, 30)
        let sheets = try Pictures.sheets((0..<13).map { (tick: $0 * 2, picture: cell) })
        #expect(sheets.count == 2)
        #expect(sheets[0].width == 4 * 40 && sheets[0].height == 3 * (30 + Pictures.labelBand))
        #expect(sheets[1].width == 40 && sheets[1].height == 30 + Pictures.labelBand)
        #expect(sheets[0].cropped(PixelRect(x: 40, y: 30 + Pictures.labelBand, w: 40, h: 30)) == cell)   // the sixth cell
        #expect(throws: PicturesError.self) { try Pictures.sheets((0..<49).map { (tick: $0, picture: cell) }) }   // a fifth sheet
    }

    @Test func theRulersAreOutsideThePicture() {
        let picture = Self.grid(48, 36)
        let ruled = Pictures.ruled(picture, rect: PixelRect(x: 100, y: 50, w: 24, h: 18), scale: 2)
        #expect(ruled.width == 48 + Pictures.rulerBand && ruled.height == 36 + Pictures.rulerBand)
        #expect(ruled.cropped(PixelRect(x: Pictures.rulerBand, y: Pictures.rulerBand, w: 48, h: 36)) == picture)
    }

    /// The bug that happened: `--zoom` took the window's pixels while its rulers counted from the right edge and the
    /// horizon, two systems in one call. The ticks stand at every tenth window pixel, as `--zoom` counts them: across a
    /// zoom from row 53, at rows 60 and 70, where rows counted from a horizon at 372 would put them at 62 and 72.
    @Test func aZoomsRulersCountTheWindowsPixels() {
        let rect = PixelRect(x: 103, y: 53, w: 24, h: 24), scale = 2, band = Pictures.rulerBand
        let ruled = Pictures.ruled(Self.grid(48, 48), rect: rect, scale: scale)
        func leftMark(_ y: Int) -> Bool { ruled[band - 2, band + (y - rect.y) * scale] == Pictures.mark }
        func topMark(_ x: Int) -> Bool { ruled[band + (x - rect.x) * scale, band - 2] == Pictures.mark }
        #expect(leftMark(60) && leftMark(70))
        #expect(!leftMark(62) && !leftMark(72))
        #expect(topMark(110) && topMark(120) && !topMark(113))
    }

    /// `--tick` takes a frame outright, and `--time` lands on the first tick at or after it, ⌈24 t⌉, as an
    /// expectation's `at` is judged; either way the text says which tick it landed on.
    @Test func aTickIsLookedAtAsAsked() throws {
        let theme = try themed(#"{"moments": [{"name": "t", "at": "2026-10-26T13:00"}]}"#)
        defer { try? FileManager.default.removeItem(at: theme) }
        func look(time: Double? = nil, tick: Int? = nil) throws -> StudioOutput {
            try Studio.look(
                scene: theme, moment: "t", size: nil, time: time, tick: tick, zoom: nil, map: false, out: Self.temp("tick"))
        }
        let asked = try look(tick: 7)
        #expect(asked.text.contains("landed: tick 7 (0.29 s), as --tick 7 asked"))
        #expect(asked.pictures.first?.ticks == [7])
        let timed = try look(time: 0.25)
        #expect(timed.text.contains("landed: tick 6 (0.25 s), the first tick at or after 0.25 s"))
        #expect(timed.pictures.first?.ticks == [6])
        #expect(throws: StudioError.self) { try look(time: 1, tick: 7) }
        #expect(throws: StudioError.self) { try look(tick: -1) }
        // A tick past the longest run is refused before a tick is run, as a --time past it is.
        let past = Int(StudioRun.longest * StudioRun.perSecond) + 1
        let refused = #expect(throws: StudioError.self) { try look(tick: past) }
        #expect(refused?.message == "a run lasts at most 600 s, not tick \(past)")
    }

    @Test func aLookWritesTheWholeFrameAndTheMan() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00", "watch": {"from": 0, "to": 1, "regions": ["man"]}"#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer)
            try run.advance(to: 1)
            let pictures = try Pictures.look(run: run, moment: moment, zoom: nil, map: true, out: Self.temp("look"))
            #expect(pictures.map(\.kind) == ["whole", "zoom", "map"])
            let whole = try Raster.load(URL(fileURLWithPath: pictures[0].path))
            #expect(whole.width == 960 && whole.height == 600)
            for picture in pictures {
                let raster = try Raster.load(URL(fileURLWithPath: picture.path))
                #expect(max(raster.width, raster.height) <= Pictures.longestSide)
                #expect(picture.line.hasPrefix("t · tick 24 (1 s)"))
            }
            #expect(pictures[1].scale == 8 && pictures[1].line.hasSuffix("scale 8"))
        }
    }

    @Test func aSliceNumbersEveryRowOnlyWhenItsRowsAreTallEnough() {
        #expect(Pictures.labelStep(rowHeight: 8) == 1)
        #expect(Pictures.labelStep(rowHeight: 2) == 4)
        #expect(Pictures.labelStep(rowHeight: 3) == 3)
        #expect(Pictures.labelStep(rowHeight: 1) == 8)
    }

    @Test func aClipIsOneSheetASliceAndAMovingPicture() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "signal asking"}]"#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer)
            let pictures = try Pictures.clip(run: run, moment: moment, from: 0, to: 2, every: nil, region: .man, around: 10, out: Self.temp("clip"))
            #expect(pictures.map(\.kind) == ["sheet", "slice", "clip", "strip"])
            #expect(pictures[0].ticks == [0, 5, 10, 15, 20, 25, 30, 35, 40, 45])
            #expect(pictures[3].ticks == [8, 9, 10, 11, 12])
            #expect(pictures[1].line.hasSuffix("rows 8 px a tick"))
            for picture in pictures where picture.kind != "clip" {
                let raster = try Raster.load(URL(fileURLWithPath: picture.path))
                #expect(max(raster.width, raster.height) <= Pictures.longestSide)
            }
        }
    }

    @Test func whileHeIsOutOfSightTheCellsStayWhereHeWentIn() throws {
        try Shot.withRenderer { renderer in
            // From his tea at the railing he goes in behind the tower off the balcony (in sight on the way until
            // 18.79 s) and is out of sight on the stairs inside until 21.33 s.
            let lighthouse = repo.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")
            let moment = try #require(try Moments.load(theme: repo.appendingPathComponent("Themes/lighthouse")).first { $0.name == "tea-then-asking" })
            let run = try StudioRun(file: lighthouse, source: .recipe(moment), renderer: renderer)
            let pictures = try Pictures.clip(run: run, moment: moment, from: 16, to: 22, every: nil, region: .man, around: nil, out: Self.temp("hidden"))
            let sheet = try #require(pictures.first { $0.kind == "sheet" })
            #expect(!sheet.hiddenTicks.isEmpty && sheet.hiddenTicks.count < sheet.ticks.count)
            #expect(pictures.contains { $0.kind == "clip" })       // 6 s is within the moving picture's 30
        }
    }

    @Test func aClipOverTheLimitsIsRefused() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00""#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer)
            #expect(throws: StudioRunError.self) { try Pictures.clip(run: run, moment: moment, from: 0, to: 601, every: nil, region: .man, around: nil, out: Self.temp("long")) }
            let many = #expect(throws: PicturesError.self) { try Pictures.clip(run: run, moment: moment, from: 0, to: 10, every: 1, region: .man, around: nil, out: Self.temp("many")) }
            #expect(many?.message.contains("241 cells") == true && many?.message.contains("48") == true)
        }
    }

    // MARK: A clip that leaves the frame, and a longer one

    /// Mountain Hut's `run`, where he skis down past the frame's lower edge (960 × 600): ticks 642 to 987 (26.75 s to
    /// 41.1 s) have his box wholly under it. The director's place clamp does not hold him on a ride's track.
    private func skiClip(from: Double, to: Double) throws -> (pictures: [Picture], run: StudioRun) {
        try Shot.withRenderer { renderer in
            let folder = repo.appendingPathComponent("Themes/mountain-hut")
            let moment = try #require(try Moments.load(theme: folder).first { $0.name == "run" })
            let run = try StudioRun(
                file: folder.appendingPathComponent("mountain-hut.scene.json"), source: .recipe(moment), renderer: renderer)
            let pictures = try Pictures.clip(
                run: run, moment: moment, from: from, to: to, every: nil, region: .man, around: nil, out: Self.temp("ski"))
            return (pictures, run)
        }
    }

    private func meetsTheFrame(_ tick: Int, _ run: StudioRun) -> Bool {
        let man = run.placements[tick]
        guard !man.hidden else { return false }
        let box = run.manBox(at: ManSpot(x: man.x, feetRow: man.feetRow))
        let lifted = PixelRect(x: box.x, y: box.y - max(man.lift, 0), w: box.w, h: box.h)
        return !lifted.clipped(run.width, run.height).isEmpty
    }

    @Test func aClipLeavesOutTheTicksWhereHeIsOutsideTheFrame() throws {
        // From 20 s he is on the slope in the frame; from 26.75 s his box lies under the lower edge.
        let (pictures, run) = try skiClip(from: 20, to: 36)
        let sheets = pictures.filter { $0.kind == "sheet" }
        let hidden = Set(sheets.flatMap(\.hiddenTicks)), shown = Set(sheets.flatMap(\.ticks))
        #expect(!shown.isEmpty && !hidden.isEmpty)
        #expect(hidden.isDisjoint(with: shown))
        #expect(try #require(hidden.min()) > #require(shown.min()))
        #expect(shown.allSatisfy { meetsTheFrame($0, run) })
        #expect(hidden.allSatisfy { !meetsTheFrame($0, run) })
    }

    private func skiLook(at seconds: Double, regions: [Moment.Region]) throws -> [Picture] {
        try Shot.withRenderer { renderer in
            let folder = repo.appendingPathComponent("Themes/mountain-hut")
            var moment = try #require(try Moments.load(theme: folder).first { $0.name == "run" })
            moment.watch = Moment.Watch(from: 20, to: seconds, regions: regions)
            let run = try StudioRun(
                file: folder.appendingPathComponent("mountain-hut.scene.json"), source: .recipe(moment), renderer: renderer)
            try run.advance(to: seconds)
            return try Pictures.look(run: run, moment: moment, zoom: nil, map: false, out: Self.temp("skilook"))
        }
    }

    @Test func aLookWithHimOutsideTheFrameSaysSoAndShowsWhereHeWasLastInIt() throws {
        let zoom = try #require(try skiLook(at: 30, regions: [.man]).first { $0.kind == "zoom" })
        #expect(zoom.line.contains("he is outside the frame at tick 720"), "\(zoom.line)")
        #expect(zoom.line.contains("his last place in it, at tick"), "\(zoom.line)")
        #expect(!zoom.line.contains("hidden"))
        // While he is in the frame there is no such remark.
        let inside = try #require(try skiLook(at: 22, regions: [.man]).first { $0.kind == "zoom" })
        #expect(!inside.line.contains("outside the frame"))
    }

    /// The contact fixture's post stands at `rocks`, 400 from the left: in a window 200 wide it lies right of the frame.
    /// A place's spot is clamped into the frame like him (the director places him there), so the place is made to lie
    /// outside by a margin that takes its box away.
    @Test func anItemOrAPlaceOutsideTheFrameStillRefusesALook() throws {
        let contact = try Baked.fixture("contact")
        for region in [Moment.Region.item("post"), .place("rocks", margin: -1000)] {
            let error = #expect(throws: PicturesError.self) {
                try Shot.withRenderer { renderer in
                    let moment = try recipe(#""at": "2026-10-26T13:00""#)
                    let run = try StudioRun(
                        file: contact.file, source: .recipe(moment), size: (200, 200), renderer: renderer)
                    try run.advance(to: 1)
                    var watched = moment
                    watched.watch = Moment.Watch(from: 0, to: 1, regions: [region])
                    return try Pictures.look(run: run, moment: watched, zoom: nil, map: false, out: Self.temp("outside"))
                }
            }
            #expect(error?.message.contains("wholly outside the 200 × 200 frame") == true, "\(region): \(error?.message ?? "")")
        }
    }

    @Test func aClipInWhichHeIsNeverInTheFrameIsRefused() throws {
        let error = #expect(throws: PicturesError.self) { try skiClip(from: 30, to: 40) }
        #expect(error?.message.contains("960 × 600") == true)
    }

    @Test func aLongClipIsGivenAsManySheetsAsAsked() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00""#)
            // 96 cells: ticks 0 to 95 every tick.
            func clip(_ sheets: Int?) throws -> [Picture] {
                let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer)
                return try Pictures.clip(
                    run: run, moment: moment, from: 0, to: 95 / 24.0, every: 1, region: .man, around: nil, sheets: sheets,
                    out: Self.temp("long"))
            }
            #expect(try clip(8).filter { $0.kind == "sheet" }.count == 8)
            #expect(throws: PicturesError.self) { try clip(nil) }
            let over = #expect(throws: PicturesError.self) { try clip(Pictures.largestSheets + 1) }
            #expect(over?.message.contains("\(Pictures.largestSheets)") == true)
        }
    }

    // MARK: The moving picture, written a frame at a time

    /// What an mp4 holds, as AVFoundation reads it back: its frames counted one by one.
    private static func movie(_ url: URL) async throws -> (frames: Int, fps: Float, seconds: Double, width: Int, height: Int) {
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let (fps, size) = try await track.load(.nominalFrameRate, .naturalSize)
        let duration = try await asset.load(.duration)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        reader.startReading()
        var frames = 0
        while let sample = output.copyNextSampleBuffer() { frames += CMSampleBufferGetNumSamples(sample) }
        return (frames, fps, duration.seconds, Int(size.width), Int(size.height))
    }

    /// Frame `n` of an mp4 at 24 a second, decoded by AVFoundation, which reads the samples by the file's own index
    /// (`stco`, `stsz`) and decodes them with its `avcC`. The generator's `image(at:)` suspends rather than blocks,
    /// so the decode holds no thread of the cooperative pool while it waits (a blocking `AVAssetReader` decode hangs
    /// when the pool's other threads are blocked).
    private static func decoded(_ url: URL, frame n: Int) async throws -> Raster {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let (image, _) = try await generator.image(at: CMTime(value: CMTimeValue(n), timescale: 24))
        // The values as stored: the writer hands the encoder the pictures' sRGB bytes, and the image comes back in
        // Core Media's BT.709 space holding those same bytes; converting it would shift every colour.
        return try Raster(image)
    }

    /// The mean and the largest ΔE between two pictures of one size, over the pixels in `rect` (all of them by default).
    private static func difference(_ a: Raster, _ b: Raster, in rect: PixelRect? = nil) -> (mean: Double, most: Double) {
        let r = rect ?? PixelRect(x: 0, y: 0, w: a.width, h: a.height)
        var sum = 0.0, most = 0.0
        for y in r.y..<r.maxY {
            for x in r.x..<r.maxX {
                let e = Colour.deltaE(a[x, y], b[x, y])
                sum += e
                most = max(most, e)
            }
        }
        return (sum / Double(max(r.w * r.h, 1)), most)
    }

    /// A light picture with a red block of 4 × 4 at (20, 10): where the block lands says whether a frame was moved or
    /// squeezed, and the light ground stands far from the pictures' dark one.
    private static func marked(_ width: Int, _ height: Int) -> Raster {
        var raster = Raster(width: width, height: height, fill: SIMD3(220, 220, 210))
        for y in 10..<14 { for x in 20..<24 { raster[x, y] = SIMD3(220, 30, 30) } }
        return raster
    }

    /// A clip of the tiny scene from 0 to `to` with `limits`, its region `region`.
    private func clip(
        to: Double, region: Moment.Region = .man, limits: Pictures.ClipLimits, out: URL
    ) throws -> [Picture] {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00""#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer)
            return try Pictures.clip(
                run: run, moment: moment, from: 0, to: to, every: nil, region: region, around: nil, limits: limits, out: out)
        }
    }

    @Test func aClipPastTheMovingPNGsLengthIsAMovie() async throws {
        var limits = Pictures.ClipLimits.standard
        limits.movingPNGUpTo = 0.5
        let pictures = try clip(to: 1, limits: limits, out: Self.temp("mp4"))
        let movie = try #require(pictures.first { $0.kind == "clip" })
        #expect(movie.path.hasSuffix("/clip.mp4"))
        let read = try await Self.movie(URL(fileURLWithPath: movie.path))
        #expect(read.frames == 25)                                   // ticks 0 to 24
        #expect(read.fps == 24)
        #expect(abs(read.seconds - 25.0 / 24) <= 1.0 / 24)
        let rect = try #require(movie.rect)
        #expect(read.width == rect.w * movie.scale && read.height == rect.h * movie.scale)
        // The first frame decoded is the run's first frame of the region, magnified.
        let drawn = try Shot.withRenderer { renderer -> Raster in
            let moment = try recipe(#""at": "2026-10-26T13:00""#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer)
            try run.advance()
            return try run.frame(in: rect).magnified(movie.scale)
        }
        let first = try await Self.decoded(URL(fileURLWithPath: movie.path), frame: 0)
        let off = Self.difference(first, drawn)
        // H.264 loses a little everywhere; at a sharp edge between saturated colours the decoder's chroma bleeds a
        // pixel across, so only the mean is held: under 2 is under a just-noticeable step, where a frame read from
        // the wrong bytes or decoded with the wrong parameters is noise.
        #expect(off.mean < 2, "mean ΔE \(off.mean), largest \(off.most)")
    }

    /// A folder that held a movie from an earlier clip holds only the new clip's moving picture afterwards: the old
    /// one would be of another span, or an older bake.
    @Test func aNewClipLeavesNoOlderMovingPictureBesideIt() throws {
        let region = Moment.Region.rect(fromRight: 300, up: 120, width: 60, height: 40)
        let out = Self.temp("reused")
        _ = try clip(to: 1, region: region, limits: Pictures.ClipLimits(movingPNGUpTo: 0.5, longest: 300, mostBytes: 256 << 20), out: out)
        #expect(FileManager.default.fileExists(atPath: out.appendingPathComponent("clip.mp4").path))
        _ = try clip(to: 1, region: region, limits: .standard, out: out)
        let left = try FileManager.default.contentsOfDirectory(atPath: out.path).filter { $0.hasPrefix("clip.") }
        #expect(left == ["clip.png"])
    }

    @Test func aShortClipIsStillAMovingPNGOfEveryFrame() throws {
        let region = Moment.Region.rect(fromRight: 300, up: 120, width: 60, height: 40)
        let out = Self.temp("apng")
        let pictures = try clip(to: 1, region: region, limits: .standard, out: out)
        let movie = try #require(pictures.first { $0.kind == "clip" })
        #expect(movie.path.hasSuffix("/clip.png"))
        let source = try #require(CGImageSourceCreateWithURL(URL(fileURLWithPath: movie.path) as CFURL, nil))
        #expect(CGImageSourceGetCount(source) == 25)
        // The same frames drawn by a run of their own.
        let (first, last) = try Shot.withRenderer { renderer -> (Raster, Raster) in
            let moment = try recipe(#""at": "2026-10-26T13:00""#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer)
            let rect = try #require(movie.rect)
            try run.advance()
            let first = try run.frame(in: rect).magnified(movie.scale)
            while run.ticks.count <= 24 { try run.advance() }
            return (first, try run.frame(in: rect).magnified(movie.scale))
        }
        let count = CGImageSourceGetCount(source)
        #expect(try Raster(#require(CGImageSourceCreateImageAtIndex(source, 0, nil))) == first)
        #expect(try Raster(#require(CGImageSourceCreateImageAtIndex(source, count - 1, nil))) == last)
    }

    @Test func aClipPastTheLongestHasItsSheetsAndSaysWhatFits() throws {
        var limits = Pictures.ClipLimits.standard
        limits.longest = 1
        let pictures = try clip(to: 2, limits: limits, out: Self.temp("longest"))
        #expect(!pictures.contains { $0.kind == "clip" })
        #expect(pictures.contains { $0.kind == "slice" })
        let sheet = try #require(pictures.first { $0.kind == "sheet" })
        #expect(sheet.note?.contains("at most 1 s") == true, "\(sheet.note ?? "no note")")
        #expect(sheet.line.contains(try #require(sheet.note)))
    }

    @Test func aClipWhoseFileOutgrowsItsCapSaysWhatFit() throws {
        // A moving PNG and an mp4, each with a cap its first frames pass.
        for movingPNGUpTo in [30.0, 0.5] {
            let limits = Pictures.ClipLimits(movingPNGUpTo: movingPNGUpTo, longest: 300, mostBytes: 2_000)
            let out = Self.temp("bytes")
            let pictures = try clip(to: 1, limits: limits, out: out)
            #expect(!pictures.contains { $0.kind == "clip" })
            #expect(pictures.contains { $0.kind == "sheet" })
            let note = try #require(pictures.first { $0.kind == "sheet" }?.note)
            #expect(note.contains("passed 2000 bytes at ") && note.contains(" s (tick "), "\(note)")
            let left = try FileManager.default.contentsOfDirectory(atPath: out.path)
            #expect(!left.contains { $0.hasPrefix("clip.") }, "\(left)")
        }
    }

    @Test func aMovieOfAnOddSizedRegionIsWritten() async throws {
        var limits = Pictures.ClipLimits.standard
        limits.movingPNGUpTo = 0.5
        let region = Moment.Region.rect(fromRight: 300, up: 120, width: 51, height: 31)
        let pictures = try clip(to: 1, region: region, limits: limits, out: Self.temp("odd"))
        let movie = try #require(pictures.first { $0.kind == "clip" })
        let read = try await Self.movie(URL(fileURLWithPath: movie.path))
        #expect(read.width % 2 == 0 && read.height % 2 == 0)
        #expect(read.width >= 51 * movie.scale && read.height >= 31 * movie.scale)
        // At a scale that leaves the sides odd, the picture is padded to even ones.
        let url = Self.temp("odd-writer").appendingPathComponent("clip.mp4")
        let writer = try MP4Writer(url: url, width: 51, height: 31, fps: 24, scale: 1)
        try writer.add(Self.marked(51, 31))
        _ = try writer.finish()
        let padded = try await Self.movie(url)
        #expect(padded.width == 52 && padded.height == 32 && padded.frames == 1)
        let picture = try await Self.decoded(url, frame: 0)
        var expected = Raster(width: 52, height: 32, fill: Pictures.ground)
        expected.paste(Self.marked(51, 31), x: 0, y: 0)
        // The added column and row are the pictures' ground, not the picture stretched to cover them; their 2 × 2
        // chroma samples are shared with the picture's last column and row, so they take some of its colour.
        let column = Self.difference(picture, expected, in: PixelRect(x: 51, y: 0, w: 1, h: 31))
        let row = Self.difference(picture, expected, in: PixelRect(x: 0, y: 31, w: 51, h: 1))
        #expect(column.most < 12 && row.most < 12, "column \(column), row \(row)")
        // The block lies where it was drawn: its middle red, the light just left and right of it. ΔE 6 allows
        // H.264's loss inside a flat colour; red against the light is about 80.
        let middle = Self.difference(picture, expected, in: PixelRect(x: 21, y: 11, w: 2, h: 2))
        let left = Self.difference(picture, expected, in: PixelRect(x: 16, y: 10, w: 2, h: 4))
        let right = Self.difference(picture, expected, in: PixelRect(x: 26, y: 10, w: 2, h: 4))
        #expect(middle.most < 6 && left.most < 6 && right.most < 6, "middle \(middle), left \(left), right \(right)")
    }

    @Test func framesOfAnotherSizeAreLaidOnTheFirsts() async throws {
        let url = Self.temp("sizes").appendingPathComponent("clip.mp4")
        let writer = try MP4Writer(url: url, width: 40, height: 40, fps: 24, scale: 2)
        try writer.add(Self.marked(40, 40))
        // The same picture with four green columns more at its right: laid on the first's size they fall outside it.
        var wider = Raster(width: 44, height: 40, fill: SIMD3(0, 255, 0))
        wider.paste(Self.marked(40, 40), x: 0, y: 0)
        try writer.add(wider)
        #expect(try writer.finish() > 0)
        let read = try await Self.movie(url)
        #expect(read.frames == 2 && read.width == 80 && read.height == 80)
        let second = try await Self.decoded(url, frame: 1)
        let off = Self.difference(second, Self.marked(40, 40).magnified(2))
        // Laid on, the frame is the first's picture: on average under a just-noticeable step (the block's sharp edges
        // bleed chroma, so no largest is held there). Squeezed, the green would stand in the right edge (ΔE about 80
        // from the light) and the block would move left out of its place.
        #expect(off.mean < 2, "mean ΔE \(off.mean), largest \(off.most)")
        let expected = Self.marked(40, 40).magnified(2)
        let edge = Self.difference(second, expected, in: PixelRect(x: 72, y: 0, w: 8, h: 80))
        let block = Self.difference(second, expected, in: PixelRect(x: 42, y: 22, w: 4, h: 4))
        #expect(edge.most < 6 && block.most < 6, "right edge \(edge), block \(block)")
    }

    @Test func tooManyCellsNamesTheSheetsItNeeds() throws {
        let error = #expect(throws: PicturesError.self) {
            try Shot.withRenderer { renderer in
                let moment = try recipe(#""at": "2026-10-26T13:00""#)
                let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer)
                return try Pictures.clip(
                    run: run, moment: moment, from: 0, to: 2, every: 1, region: .man, around: nil, out: Self.temp("cells"))
            }
        }
        #expect(error?.message.contains("--sheets 5") == true, "\(error?.message ?? "")")      // 49 cells
    }

    @Test func aClipShorterThanItsSubjectsRoundSaysSo() throws {
        let folder = try PixelTextTests.plantedFolder()
        func text(to: Double) throws -> String {
            try Studio.clip(
                scene: folder, moment: "noon", size: nil, from: 0, to: to, every: nil, region: .item("drifter"),
                around: nil, out: Self.temp("round")).text
        }
        #expect(try text(to: 2).contains("drifter comes round every 20 s and the clip is 2 s: watch at least one round"))
        #expect(try !text(to: 20).contains("comes round"))
    }

    // MARK: A box of the window

    /// The tiny scene's frame at `tick` inside `rect`, from a run of its own.
    private func drawn(at tick: Int, in rect: PixelRect) throws -> Raster {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00""#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer)
            while run.ticks.count <= tick { try run.advance() }
            return try run.frame(in: rect)
        }
    }

    /// Lagoon's strip right of the text could not be clipped: `--region` took the man, an item or a place only.
    @Test func aRegionCanBeABoxOfTheWindow() throws {
        let box = PixelRect(x: 100, y: 50, w: 80, h: 60)
        let pictures = try clip(to: 1, region: .box(x: box.x, y: box.y, width: box.w, height: box.h), limits: .standard, out: Self.temp("box"))
        let sheet = try #require(pictures.first { $0.kind == "sheet" })
        #expect(sheet.rect == box)
        let laid = try Raster.load(URL(fileURLWithPath: sheet.path))
        let cell = laid.cropped(PixelRect(x: 0, y: 0, w: box.w * sheet.scale, h: box.h * sheet.scale))
        #expect(cell == (try drawn(at: sheet.ticks[0], in: box)).magnified(sheet.scale))

        let error = #expect(throws: PicturesError.self) {
            try clip(to: 1, region: .box(x: 900, y: 0, width: 100, height: 50), limits: .standard, out: Self.temp("out"))
        }
        #expect(error?.message.contains("960 × 600") == true, "\(error?.message ?? "")")

        #expect(Studio.region("710,0,250,600") == .box(x: 710, y: 0, width: 250, height: 600))
        #expect(Studio.region("right:300,up:120,200x100") == .rect(fromRight: 300, up: 120, width: 200, height: 100))
        #expect(Studio.region("710,0,0,600") == nil)
        // A watch, and a reference's moment, give it as JSON.
        let json = #"{"x": 710, "y": 0, "width": 250, "height": 600}"#
        let read = try JSONDecoder().decode(Moment.Region.self, from: Data(json.utf8))
        #expect(read == .box(x: 710, y: 0, width: 250, height: 600))
        #expect(try JSONDecoder().decode(Moment.Region.self, from: JSONEncoder().encode(read)) == read)
    }

    /// A region wider than four cells across the longest side was refused ("4 × 3 cells … do not fit").
    @Test func aWideRegionIsLaidInFewerColumns() throws {
        let box = PixelRect(x: 100, y: 100, w: 600, h: 100)
        let pictures = try clip(to: 2, region: .box(x: box.x, y: box.y, width: box.w, height: box.h), limits: .standard, out: Self.temp("wide"))
        let sheet = try #require(pictures.first { $0.kind == "sheet" })
        let laid = try Raster.load(URL(fileURLWithPath: sheet.path))
        #expect(max(laid.width, laid.height) <= Pictures.longestSide)
        let (w, h) = (box.w * sheet.scale, box.h * sheet.scale)
        #expect(laid.width % w == 0 && laid.width / w < 4)
        // The second cell stands whole beside the first.
        #expect(laid.cropped(PixelRect(x: w, y: 0, w: w, h: h)) == (try drawn(at: sheet.ticks[1], in: box)).magnified(sheet.scale))
    }
}
