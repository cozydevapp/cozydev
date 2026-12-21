import CoreGraphics
import CozyCore
import Foundation
import ImageIO
import SceneEngine
import Testing
@testable import ThemeKit

/// The tiny fixture copied to a fresh temp folder and baked there once, so a shot never writes into the source tree.
final class BakedTiny {
    static let shared = Result { try BakedTiny() }

    let folder: URL
    let file: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("shot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/tiny")
        for name in ["manifest.json", "theme.js"] {
            try FileManager.default.copyItem(
                at: fixture.appendingPathComponent(name), to: folder.appendingPathComponent(name))
        }
        file = URL(fileURLWithPath: try Bake.bake(folder: folder).outputPath)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }
}

/// A PNG's pixels as RGBA, the top row first.
private struct Decoded {
    var width: Int
    var height: Int
    var pixels: [UInt8]

    init(_ data: Data) throws {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        width = image.width
        height = image.height
        pixels = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    func pixel(_ x: Int, _ y: Int) -> [UInt8] {
        let i = (y * width + x) * 4
        return Array(pixels[i..<i + 4])
    }

    /// Whether every aligned `size` × `size` block is one colour.
    func blocksAreWhole(_ size: Int) -> Bool {
        for by in stride(from: 0, to: height, by: size) {
            for bx in stride(from: 0, to: width, by: size) {
                let first = pixel(bx, by)
                for y in by..<min(by + size, height) {
                    for x in bx..<min(bx + size, width) where pixel(x, y) != first { return false }
                }
            }
        }
        return true
    }
}

@Suite struct ShotTests {
    let tiny: BakedTiny

    init() throws {
        tiny = try BakedTiny.shared.get()
    }

    @Test func optionsParse() throws {
        let given = try ShotOptions.parse([
            "--at", "2026-10-24T22:00", "--tz", "Europe/Stockholm", "--place", "67.86,20.23", "--weather", "61,8,4,90",
            "--kp", "7", "--signals", "asking,fish=6", "--event", "kite,plane", "--event-age", "0.25", "--time", "45",
            "--size", "480x300", "--still", "--coarse", "--light", "--text", "--iss", "--rained", "20",
        ])
        #expect(given.rainedMinutes == 20)
        let zone = try #require(TimeZone(identifier: "Europe/Stockholm"))
        // 22:00 in Stockholm on 24 October 2026 is summer time, 20:00 UTC.
        #expect(given.at == Date(timeIntervalSince1970: 1_792_872_000))
        #expect(given.timeZone == zone)
        #expect(given.place == Place(name: "67.86,20.23", latitude: 67.86, longitude: 20.23))
        #expect(given.weather == Weather(temperature: 8, code: 61, cloudCover: 90, wind: 4))
        #expect(given.kp == 7)
        #expect(given.signals == "asking,fish=6")
        #expect(given.event == "kite,plane")
        #expect(given.eventAge == 0.25)
        #expect(given.seconds == 45)
        #expect(given.width == 480 && given.height == 300)
        #expect(given.still && given.coarse && given.light && given.text && given.iss)

        let plain = try ShotOptions.parse([])
        #expect(plain.at == ShotOptions.date("2026-10-26T13:00", in: zone))
        #expect(plain.place == Astro.stockholm)
        #expect(plain.weather == nil && plain.kp == nil && plain.event == nil && plain.signals == "")
        #expect(plain.eventAge == 0.5 && plain.seconds == 20 && plain.width == 960 && plain.height == 600)
        #expect(!plain.still && !plain.coarse && !plain.light && !plain.text && !plain.iss)

        let full = try ShotOptions.parse(["--size", "full"])
        #expect(full.width == 1512 && full.height == 982)
        // --at is read in --tz, wherever the two stand.
        let utc = try ShotOptions.parse(["--at", "2026-10-24T20:00", "--tz", "UTC"])
        #expect(utc.at == given.at)
        #expect(try ShotOptions.parse(["--at", "2026-10-24T22:00:30"]).at == given.at.addingTimeInterval(30))

        func refused(_ arguments: [String], naming word: String) {
            do {
                _ = try ShotOptions.parse(arguments)
                Issue.record("\(arguments) was taken")
            } catch let error as ShotOptionsError {
                #expect(error.message.contains(word), "\(error.message)")
            } catch {
                Issue.record("\(error)")
            }
        }
        refused(["--frobnicate"], naming: "--frobnicate")
        refused(["--time", "20", "--zoom", "2"], naming: "--zoom")
        refused(["--at"], naming: "--at")
        refused(["--at", "yesterday"], naming: "--at")
        refused(["--tz", "Mars/Olympus"], naming: "--tz")
        refused(["--place", "200,18"], naming: "--place")
        refused(["--weather", "61,8,4"], naming: "--weather")
        refused(["--kp", "12"], naming: "--kp")
        refused(["--signals", "asking,dancing"], naming: "dancing")
        refused(["--event", "kite,"], naming: "--event")
        refused(["--event", "kite;plane"], naming: "--event")
        #expect(try ShotOptions.parse(["--event", "gust-20,shark"]).event == "gust-20,shark")
        refused(["--event-age", "1.5"], naming: "--event-age")
        refused(["--event-age", "1"], naming: "--event-age")
        refused(["--weather", "61,8,4,150"], naming: "cloud cover")
        refused(["--weather", "61,8,200,90"], naming: "wind")
        refused(["--weather", "61,400,4,90"], naming: "temperature")
        refused(["--weather", "61,8,nan,90"], naming: "--weather")
        refused(["--rained", "-1"], naming: "--rained")
        refused(["--time", "-1"], naming: "--time")
        refused(["--time", "nan"], naming: "--time")
        refused(["--size", "960"], naming: "--size")
        refused(["--size", "0x600"], naming: "--size")
    }

    /// A theme is tried in the shapes of the scenes outside the terminal, said by name, and with no text at all, as
    /// those scenes have it: a surface's shape takes the text away, and full, the terminal's, keeps it.
    @Test func aThemeIsTriedInTheShapesOfTheSurfacesWithNoText() throws {
        // Each shape named by its word gives that shape's size; only full keeps the text.
        for shape in ShotOptions.shapes {
            let named = try ShotOptions.parse(["--size", shape.name])
            #expect((named.width, named.height) == (shape.width, shape.height), "\(shape.name)")
            #expect(named.noText == (shape.name != "full"), "\(shape.name)")
        }
        #expect(Set(ShotOptions.shapes.map(\.name)).isSuperset(of: ["corner", "half", "panel"]))
        let corner = try ShotOptions.parse(["--size", "corner", "--text-right", "none"])
        #expect(corner.noText)
        let full = try ShotOptions.parse(["--size", "full"]), half = try ShotOptions.parse(["--size", "half"])
        #expect((half.width, half.height) == (full.width / 2, full.height))
        #expect { try ShotOptions.parse(["--size", "attic"]) } throws: { "\($0)".contains("corner, half, panel") }
        // With no text the window is drawn as a surface's view is, with no edge; an edge at 0 is still an edge.
        #expect(GlyphShot.window(corner, forms: [.strip]).options.textRight == nil)
        #expect(try ShotOptions.parse(["--size", "corner", "--text-right", "0"]).textRight == 0)
    }

    /// --text-right is the text's right edge in points, carried into every frame the run makes.
    @Test func textRightIsParsed() throws {
        let options = try ShotOptions.parse(["--text-right", "720"])
        #expect(options.textRight == 720)
        #expect(try ShotOptions.parse([]).textRight == nil)
        #expect(try ShotOptions.parse(["--text-right", "0"]).textRight == 0)
        for value in ["x", "-1", "nan", "inf"] {
            do {
                _ = try ShotOptions.parse(["--text-right", value])
                Issue.record("--text-right \(value) was taken")
            } catch let error as ShotOptionsError {
                #expect(error.message.contains("--text-right"), "\(error.message)")
            }
        }
        try Shot.withRenderer { renderer in
            let run = try ShotRun(file: tiny.file, options: options, renderer: renderer)
            #expect(run.frame(at: 0).textRight == 720)
            #expect(run.frame(at: options.seconds, still: true).textRight == 720)
            let plain = try ShotRun(file: tiny.file, options: ShotOptions.parse([]), renderer: renderer)
            #expect(plain.frame(at: 0).textRight == nil)
        }
    }

    /// --everyday puts the run's frames in everyday motion, unless the shot stands still.
    @Test func everydayIsAFlag() throws {
        func frames(_ arguments: [String]) throws -> [Bool] {
            let options = try ShotOptions.parse(arguments)
            return try Shot.withRenderer { renderer in
                let run = try ShotRun(file: tiny.file, options: options, renderer: renderer)
                return [run.frame(at: 0).everyday, run.frame(at: options.seconds, still: options.still).everyday]
            }
        }
        #expect(try ShotOptions.parse(["--everyday"]).everyday)
        #expect(try !ShotOptions.parse([]).everyday)
        #expect(try frames(["--everyday"]) == [true, true])
        #expect(try frames(["--everyday", "--still"]) == [false, false])
        #expect(try frames([]) == [false, false])
    }

    /// An atomic write makes no folder: a shot into a folder that was not there yet failed after the drawing.
    @Test func aShotMakesTheFolderItsFileLiesIn() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("shot-out-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let picture = out.appendingPathComponent("a/b/day.png")
        let run = try runTool(["shot", tiny.file.path, "--out", picture.path])
        #expect(run.status == 0, "\(run.stderr)")
        #expect(FileManager.default.fileExists(atPath: picture.path))
    }

    @Test func shotIsTwoPixelsAPoint() throws {
        let options = try ShotOptions.parse(["--size", "480x300"])
        let png = try Decoded(try Shot.png(scene: tiny.file, options: options))
        #expect(png.width == 960 && png.height == 600)
        // Each scene pixel is a 2 × 2 block, magnified nearest.
        #expect(png.blocksAreWhole(2))
        #expect(!png.blocksAreWhole(4), "the scene's own 1-pt pixels show")

        // The man alone over the ink: each of his pixels is a block of 2 × SceneGrid.manScale PNG pixels on that
        // grid, and he is there.
        let block = 2 * SceneGrid.manScale
        let man = try #require(try Shot.layer(.man, of: tiny.file))
        let alone = try Decoded(try Shot.png(scene: tiny.file, options: options, layers: [man]))
        let ink: [UInt8] = [0x0e, 0x14, 0x30, 0xff]
        #expect(alone.blocksAreWhole(block))
        let his = (0..<alone.height).flatMap { y in (0..<alone.width).map { x in (x, y) } }
            .filter { alone.pixel($0.0, $0.1) != ink }
        #expect(his.count >= 16 * 40, "the man covers \(his.count) PNG pixels")
        // And no coarser: somewhere two of his blocks side by side, and two one above the other, differ, so one of
        // his pixels is `block` PNG pixels across and down, not twice that.
        func neighbours(dx: Int, dy: Int) -> Bool {
            for y in stride(from: 0, to: alone.height - dy, by: block) {
                for x in stride(from: 0, to: alone.width - dx, by: block) {
                    let a = alone.pixel(x, y), b = alone.pixel(x + dx, y + dy)
                    if a != ink, b != ink, a != b { return true }
                }
            }
            return false
        }
        #expect(neighbours(dx: block, dy: 0))
        #expect(neighbours(dx: 0, dy: block))
    }

    /// A still frame stands at the moment: the beam keeps its standing turn whatever the clock says, where a
    /// moving one sweeps on.
    @Test func stillStandsAtTheMoment() throws {
        let beam = try #require(try Shot.layer(.beam, of: tiny.file))
        func shot(_ seconds: String, still: Bool) throws -> Data {
            let options = try ShotOptions.parse(
                ["--at", "2026-10-24T22:00", "--signals", "asking", "--size", "480x300", "--time", seconds]
                    + (still ? ["--still"] : []))
            return try Shot.png(scene: tiny.file, options: options, layers: [beam])
        }
        let still = try shot("20", still: true)
        #expect(try shot("21.3", still: true) == still)
        // At 20 s the sweeping beam is at 12 rad, the very turn a beam stands at (solar-clawd's at that moment), so
        // the moving frames are taken a few seconds on.
        let moving = try shot("25", still: false)
        #expect(try shot("26.3", still: false) != moving)
        #expect(moving != still)
    }

    /// A few of the fixed scenes as they parse.
    @Test func fixedScenesParse() throws {
        func options(_ name: String) throws -> ShotOptions {
            let scene = try #require(ContactSheet.fixed.first { $0.name == name })
            return try ShotOptions.parse(scene.options)
        }
        let zone = ShotOptions.stockholmZone
        let dusk = try options("05-asking-dusk")
        #expect(dusk.at == ShotOptions.date("2026-10-26T16:30", in: zone) && dusk.signals == "asking")
        #expect(dusk.seconds == 20 && dusk.width == 960 && dusk.height == 600 && dusk.place == Astro.stockholm)
        let urgent = try options("06-asking-urgent")
        #expect(urgent.at == ContactSheet.nightDate && urgent.signals == "urgent")
        let iss = try options("09-iss")
        #expect(iss.iss && iss.at == ShotOptions.date(ContactSheet.issPass, in: zone))
        let stars = try options("36-stars")
        #expect(stars.at == ShotOptions.date(ContactSheet.moonlessNight, in: zone))
        #expect(stars.weather == Weather(temperature: 5, code: 0, cloudCover: 0, wind: 2))
        let rainbow = try options("20-rainbow")
        #expect(rainbow.rainedMinutes == 20 && rainbow.event == nil && rainbow.weather == nil)
    }

    /// The pinned moments still meet the rules they were found by, and scene 20's rain makes a rainbow.
    @Test func pinnedMomentsHold() throws {
        let zone = ShotOptions.stockholmZone
        let place = Astro.stockholm
        let iss = try #require(ShotOptions.date(ContactSheet.issPass, in: zone))
        #expect(ISSOrbit.pass(ShotOptions.issElements, at: iss, place: place) != nil)
        let comet = try #require(ShotOptions.date(ContactSheet.cometNight, in: zone))
        let context = EventContext(
            sunElevation: Astro.sun(at: comet, place: place).elevation, sky: .clear, greyness: 0, wind: 2, month: 10)
        #expect(SkyEvents.active(SkyEvents.engine.filter { $0.kind == "comet" }, at: comet, context: context).count == 1)
        let moonless = try #require(ShotOptions.date(ContactSheet.moonlessNight, in: zone))
        #expect(Astro.moon(at: moonless, place: place).position.elevation < -2)
        #expect(Astro.moon(at: ContactSheet.nightDate, place: place).position.elevation > 0, "why 36 moved")
        for date in [comet, moonless] {
            #expect(Calendar.current.dateComponents(in: zone, from: date).hour == 22)
        }
        let day = try #require(ShotOptions.date("2026-10-26T13:00", in: zone))
        let sun = Astro.sun(at: day, place: place).elevation
        #expect(SkyEvents.rainbow(
            lastRainAt: day.addingTimeInterval(-20 * 60), at: day,
            context: EventContext(sunElevation: sun, sky: .clear, greyness: 0, wind: 3, month: 10)))
    }

    /// The sheet's embers are a grill's: lit at the run's start and out within its embers at the shot, so the man has
    /// walked to the grill and lit it before it goes out.
    @Test func theSheetsEmbersFollowAGrill() throws {
        let doc = try Shot.doc(tiny.file)
        let frame = try #require(try ContactSheet.frames(of: doc).first { $0.name == "17-embers" })
        let signals = try TimedSignals(options: frame.options, doc: doc).all
        let since = try #require(signals.compactingSince), done = try #require(signals.compactedAt)
        #expect(since < done)
        #expect(frame.options.at.timeIntervalSince(done) < Shot.emberSeconds)
        #expect(done.timeIntervalSince(since) > 10)
    }

    /// contact.png had no names, and 71 pictures could not be read one by one: each cell has its frame's name in a
    /// band under it, a band a row more than the cells alone take, and the band under every cell holds its text.
    @Test func theSheetNamesItsPictures() throws {
        let names = (1...7).map { "0\($0)-frame" }
        let picture = Raster(width: 96, height: 60, fill: SIMD3(90, 120, 160)).cgImage()
        let sheet = try ContactSheet.canvas(count: names.count)
        for (i, name) in names.enumerated() { ContactSheet.lay(picture, name: name, at: i, on: sheet) }
        let contact = try Raster(try #require(sheet.makeImage()))
        let (cell, padding, band, rows) = (ContactSheet.cell, ContactSheet.padding, ContactSheet.labelBand, 2)
        #expect(contact.height == rows * cell.height + (rows + 1) * padding + rows * band)
        for i in names.indices {
            let x = padding + (i % 6) * (cell.width + padding)
            let top = padding + (i / 6) * (cell.height + band + padding)
            let under = contact.cropped(PixelRect(x: x, y: top + cell.height, w: cell.width, h: band))
            #expect(under != Raster(width: cell.width, height: band), "the band under cell \(i) is all ground")
        }
    }

    /// A theme's kind may hold any characters the reader takes: the sheet forces it as it is and names its frames
    /// with the kind made safe for a file name.
    @Test func sheetTakesAnyKind() throws {
        var doc = try Shot.doc(tiny.file)
        doc.schedules.append(SlotSchedule(
            kind: "../up/and away", salt: 50, slotSeconds: 3600, chance: 1, seconds: 40, when: EventCondition()))
        let frames = try ContactSheet.frames(of: doc)
        #expect(frames.count == 38 + 3 * 11)
        let odd = frames.suffix(3)
        for frame in odd {
            #expect(!frame.name.contains("/") && !frame.name.contains(".."), "\(frame.name)")
            #expect(frame.options.events == ["../up/and away"])
            let forced = Forcing(options: frame.options, doc: doc)
            #expect(forced.events.first?.length == 40)
        }
        #expect(odd.map(\.name) == ["69-___up_and_away-25", "70-___up_and_away-50", "71-___up_and_away-90"])
        #expect(odd.map(\.options.eventAge) == [0.25, 0.5, 0.9])
        // A share of 1 set directly is held just inside the event, so it still shows.
        var whole = try ShotOptions.parse(["--event", "kite"])
        whole.eventAge = 1
        let kite = try #require(Forcing(options: whole, doc: doc).events.first)
        #expect(kite.age < kite.length && kite.age > kite.length - 1e-6)
    }

    /// The sheet forces a theme's schedule with weather its `when` takes: a storm-only gust in a storm in its own wind
    /// band, a dry one with nothing falling; a schedule that asks no wind keeps the frame's own weather.
    @Test func theSheetGivesASchedulesWeather() throws {
        var doc = try Shot.doc(tiny.file)
        doc.schedules += [
            SlotSchedule(kind: "gust-14", salt: 50, slotSeconds: 25, chance: 1, seconds: 9.5,
                when: EventCondition(windBelow: 20, windAtLeast: 14)),
            SlotSchedule(kind: "fin", salt: 51, slotSeconds: 120, chance: 1, seconds: 16,
                when: EventCondition(windAtLeast: 9, dry: true)),
            SlotSchedule(kind: "leap", salt: 52, slotSeconds: 1800, chance: 1, seconds: 60,
                when: EventCondition(sun: .day, windBelow: 12, dry: true)),
        ]
        let frames = try ContactSheet.frames(of: doc)
        func weather(_ kind: String) -> Weather? { frames.first { $0.options.events == [kind] }?.options.weather }
        let gust = try #require(weather("gust-14"))
        #expect(gust.wind >= 14 && gust.wind < 20 && WeatherRules.precipitation(WeatherRules.sky(code: gust.code)) > 0)
        let fin = try #require(weather("fin"))
        #expect(fin.wind >= 9 && WeatherRules.precipitation(WeatherRules.sky(code: fin.code)) == 0)
        #expect(weather("leap") == nil)
    }

    @Test func samePromptSamePicture() throws {
        let options = try ShotOptions.parse([
            "--at", "2026-10-24T22:00", "--signals", "asking,fish=6", "--event", "kite", "--time", "7.3",
            "--size", "480x300", "--weather", "61,8,4,90",
        ])
        let first = try Shot.png(scene: tiny.file, options: options)
        let second = try Shot.png(scene: tiny.file, options: options)
        #expect(first == second)
        // A shot from the theme's folder bakes it first and draws the same.
        #expect(try Shot.png(scene: tiny.folder, options: options) == first)
        var later = options
        later.seconds = 8.3
        #expect(try Shot.png(scene: tiny.file, options: later) != first)
    }

    /// The world's clock runs with the scene's, so the shot's moment is --at at --time: a forced event ages on it,
    /// is not up before it began, and a forced comet has its place.
    @Test func forcedEventsAgeOnTheShotsClock() throws {
        let options = try ShotOptions.parse([
            "--at", "2026-10-24T22:00", "--event", "kite,comet,rainbow,surf", "--event-age", "0.5", "--time", "20",
        ])
        let doc = try Shot.doc(tiny.file)
        let forced = Forcing(options: options, doc: doc)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = options.timeZone
        func world(_ secondsBefore: TimeInterval) -> WorldSnapshot {
            var tracker = WorldTracker()
            var world = tracker.snapshot(
                WorldInputs(), at: options.at.addingTimeInterval(-secondsBefore), calendar: calendar, themeSchedules: [])
            forced.apply(&world, place: Astro.stockholm)
            return world
        }
        let now = world(0)
        let kite = try #require(now.events.first { $0.kind == "kite" })
        #expect(kite.length == 300 && kite.age == 150)
        #expect(now.events.filter { $0.kind == "kite" }.count == 1)
        #expect(now.events.contains { $0.kind == "comet" && $0.age == 1.5 * 86_400 })
        #expect(now.comet != nil && now.rainbow)
        // An event neither the engine nor the theme knows is forced for a minute.
        #expect(now.events.contains { $0.kind == "surf" && $0.length == 60 && $0.age == 30 })
        #expect(world(5).events.first { $0.kind == "kite" }?.age == 145)
        #expect(world(31).events.contains { $0.kind == "surf" } == false)
        // The same kind is forced with the same seed.
        #expect(Forcing(options: options, doc: doc).events.map(\.seed) == forced.events.map(\.seed))
    }

    /// The lasting signals began at the clock's start, so the man has had the run to answer them; the moments are
    /// halfway through at the shot; none is seen before its time.
    @Test func signalsKeepTheShotsClock() throws {
        let options = try ShotOptions.parse([
            "--at", "2026-10-24T22:00", "--signals", "asking,fish=7,catch,milestone", "--time", "20",
        ])
        let signals = try TimedSignals(options: options, doc: try Shot.doc(tiny.file))
        let start = options.at.addingTimeInterval(-20)
        #expect(signals.all.waitingSince == start)
        #expect(signals.all.lastTenthAt == options.at.addingTimeInterval(-1.25))
        #expect(signals.all.milestoneAt == options.at.addingTimeInterval(-10))
        let early = signals.seen(at: start)
        #expect(early.waiting == .asking && early.lastTenthAt == nil && early.milestoneAt == nil)
        #expect(early.contextTenths == 7)
        #expect(signals.seen(at: options.at) == signals.all)
        // The subagents are there from the clock's start and done at their own moment in the run: the scene is
        // told only the count, as the app's windows tell it.
        let brood = try TimedSignals(
            options: try ShotOptions.parse(["--at", "2026-10-24T22:00", "--signals", "agents=7,home=6", "--time", "20"]),
            doc: try Shot.doc(tiny.file))
        #expect(brood.seen(at: start).agents == 7 && brood.seen(at: start.addingTimeInterval(5.9)).agents == 7)
        #expect(brood.seen(at: start.addingTimeInterval(6)).agents == 0 && brood.seen(at: options.at).agents == 0)
        #expect(brood.seen(at: start).agentsHomeAt == nil && brood.seen(at: options.at).agentsHomeAt == nil)
        let urgentOptions = try ShotOptions.parse(["--signals", "urgent", "--time", "20"])
        let urgent = try TimedSignals(options: urgentOptions, doc: try Shot.doc(tiny.file))
        #expect(urgent.all.isUrgent(at: urgentOptions.at.addingTimeInterval(-20)))
    }

    /// The beam lights for a question by the shot, and an urgent one sweeps another way at the same moment.
    @Test func signalsLightTheLantern() throws {
        let base = ["--at", "2026-10-24T22:00", "--size", "480x300"]
        let plain = try Shot.png(scene: tiny.file, options: try ShotOptions.parse(base))
        let asking = try Shot.png(scene: tiny.file, options: try ShotOptions.parse(base + ["--signals", "asking"]))
        let urgent = try Shot.png(scene: tiny.file, options: try ShotOptions.parse(base + ["--signals", "urgent"]))
        #expect(asking != plain)
        #expect(urgent != asking)
    }

    @Test func textOverlayDrawsProse() throws {
        var options = try ShotOptions.parse(["--size", "480x300"])
        let plain = try Decoded(try Shot.png(scene: tiny.file, options: options))
        options.text = true
        let text = try Decoded(try Shot.png(scene: tiny.file, options: options))
        #expect(text.width == plain.width && text.height == plain.height)
        // The prose's first rows, in PNG pixels: each one has glyphs across it.
        for row in 0..<4 {
            let top = Int(2 * (TextOverlay.firstRowTop + Double(row) * TextOverlay.rowHeight))
            let rows = top..<top + Int(2 * TextOverlay.rowHeight)
            let changed = rows.reduce(0) { sum, y in
                sum + (0..<text.width).filter { text.pixel($0, y) != plain.pixel($0, y) }.count
            }
            #expect(changed > 1000, "row \(row) changed \(changed) pixels")
        }
        // Below the frame's middle, the prose stops above the caption.
        #expect(TextOverlay.caption(rim: 0.62).contains("approximate rim"))
        #expect(TextOverlay.caption(rim: 0.62).contains("0.62"))
        let captionRows = (text.height - 2 * Int(TextOverlay.captionHeight))..<text.height
        let captionChanged = captionRows.reduce(0) { sum, y in
            sum + (0..<text.width).filter { text.pixel($0, y) != plain.pixel($0, y) }.count
        }
        #expect(captionChanged > 500)
    }

    @Test func sheetHasEveryFrame() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("sheet-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let names = try ContactSheet.make(scene: tiny.file, into: out)
        let doc = try Shot.doc(tiny.file)
        let events = ContactSheet.events(of: doc)
        #expect(ContactSheet.fixed.count == 38)
        #expect(events.count == 10, "the engine's eight schedules, the shooting star and the satellite")
        #expect(names.count == 38 + 3 * events.count)
        #expect(Set(names).count == names.count)
        #expect(names.prefix(38) == ArraySlice(ContactSheet.fixed.map(\.name)))
        for name in names {
            #expect(FileManager.default.fileExists(atPath: out.appendingPathComponent("\(name).png").path), "\(name)")
        }
        let first = try Decoded(try Data(contentsOf: out.appendingPathComponent("\(names[0]).png")))
        #expect(first.width == 1920 && first.height == 1200)

        let contact = try Decoded(try Data(contentsOf: out.appendingPathComponent("contact.png")))
        let cell = ContactSheet.cell
        let rows = (names.count + 5) / 6
        #expect(contact.width == 6 * cell.width + 7 * ContactSheet.padding)
        #expect(contact.height == rows * (cell.height + ContactSheet.labelBand) + (rows + 1) * ContactSheet.padding)
        // Six frames across the first row, each with the scene in it, and black between them.
        for column in 0..<6 {
            let x = ContactSheet.padding + column * (cell.width + ContactSheet.padding) + cell.width / 2
            #expect(contact.pixel(x, ContactSheet.padding + cell.height / 2) != [0, 0, 0, 255], "column \(column)")
        }
        #expect(contact.pixel(ContactSheet.padding / 2, contact.height / 2) == [0, 0, 0, 255])
    }

    /// A shot draws single pictures: a light whose condition came a second before the shot is whole in it, though
    /// the run asked it by day two seconds before.
    @Test func aShotDrawsALightAsIfItsConditionHadHeldLong() throws {
        let options = try ShotOptions.parse(["--at", "2026-10-24T13:00", "--size", "480x300", "--time", "20"])
        let darkAt = options.at.addingTimeInterval(-1)
        let image = try Shot.withRenderer { renderer in
            let run = try ShotRun(file: tiny.file, options: options, renderer: renderer, change: withAGlow)
            let forced = run.scene.adjustWorld
            run.scene.adjustWorld = { world in
                forced?(&world)
                world.nightness = world.date >= darkAt ? 1 : 0
            }
            let lights = try #require(run.scene.doc.layers.firstIndex { $0.kind == .lights })
            let before = run.render(at: 18, still: false, layers: [lights])
            #expect(Array(before.pixels[(130 * 480 + 200) * 4..<(130 * 480 + 200) * 4 + 3]) == [0, 0, 0])
            return run.render(at: 20, still: false, layers: [lights])
        }
        // The horizon row is 300 − 120 = 180, so the glow is at (200, 130).
        let i = (130 * image.width + 200) * 4
        for c in 0..<3 { #expect(abs(Int(image.pixels[i + c]) - 128) <= 2, "\(image.pixels[i..<i + 4])") }
    }

    /// A lapse of 1 is the wall clock's own pace, which a run without a lapse keeps: given by a person, as a flag, a
    /// moment's field, a job's moment or `app start`'s, it is refused with the line that says to leave it out, and
    /// `app start` refuses it before it makes the app's folder. A moment without a lapse still runs.
    @Test func aLapseOfOneIsRefusedWhereverALapseIsTaken() throws {
        let said = "lapse: 1 is the wall clock's pace; leave the lapse out (an --at alone pins the day)"
        let flag = #expect(throws: ShotOptionsError.self) { try ShotOptions.parse(["--lapse", "1"]) }
        #expect(flag?.message.contains(said) == true, "\(String(describing: flag))")

        let glyphs = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/glyphs/tiny")
        let theme = try GlyphBake.theme(folder: glyphs, loopTicks: 0...0)
        let paced = Moment(name: "paced", at: "2026-12-21T13:00", lapse: 1)
        #expect(GlyphMoments.problems(paced, theme: theme).contains(said), "\(GlyphMoments.problems(paced, theme: theme))")

        let out = FileManager.default.temporaryDirectory.appendingPathComponent("lapse-one-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let job = #expect(throws: StudioError.self) {
            try GlyphJobs.run(
                folder: glyphs, jobs: [GlyphJob(name: "a", moment: .inline(paced), draw: .still(ticks: [0]))],
                moments: nil, values: [:], out: out.appendingPathComponent("jobs"))
        }
        #expect(job?.message.contains(said) == true, "\(String(describing: job))")

        let apps = out.appendingPathComponent("apps", isDirectory: true)
        let app = #expect(throws: StudioError.self) {
            try AppCommands.start(
                theme: glyphs, name: "paced", values: [:], size: (960, 600), saving: "full",
                home: .bundle(out.appendingPathComponent("X.app")), root: apps, lapse: 1)
        }
        #expect(app?.message.contains(said) == true, "\(String(describing: app))")
        #expect(!FileManager.default.fileExists(atPath: apps.path), "app start made the app's folder before refusing")

        var unpaced = paced
        unpaced.lapse = nil
        #expect(GlyphMoments.problems(unpaced, theme: theme).isEmpty, "\(GlyphMoments.problems(unpaced, theme: theme))")
        let run = try GlyphMomentRun(moment: unpaced, theme: theme, forms: [.strip])
        try run.advance(to: 1)
        #expect(run.samples.last?.seconds == 1)
    }

    /// A lights layer shot alone adds to the ink: the picture shows the light where its pixels carry alpha 0.
    @Test func aShotOfTheLightsLayerAloneShowsTheLight() throws {
        var doc = try Shot.doc(tiny.file)
        withAGlow(&doc)
        let file = tiny.folder.appendingPathComponent("glow-\(UUID().uuidString).scene.json")
        try JSONEncoder().encode(doc).write(to: file)
        let lights = try #require(doc.layers.firstIndex { $0.kind == .lights })
        let options = try ShotOptions.parse(["--at", "2026-10-24T22:00", "--size", "480x300", "--time", "20"])
        let shot = try Decoded(try Shot.png(scene: file, options: options, layers: [lights]))
        // The glow is at scene (200, 130), so at (400, 260) in the 2 × picture.
        let pixel = shot.pixel(400, 260)
        let ink = [0x0e, 0x14, 0x30]
        for c in 0..<3 { #expect(Int(pixel[c]) - ink[c] > 100, "\(pixel)") }
    }
}
