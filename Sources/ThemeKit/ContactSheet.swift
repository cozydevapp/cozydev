import CoreGraphics
import CoreText
import CozyCore
import Foundation

/// The contact sheet: cozydev's 38 fixed scenes [mitt], each event of the engine and the theme at 25, 50 and 90 %
/// of its length, every frame a PNG of its own, then all of them small in contact.png, six across, as solar-clawd's
/// `tools/preview/sheet.sh theme` lays them, each with its name under it.
public enum ContactSheet {
    static let day = ["--at", "2026-10-26T13:00"]
    static let night = ["--at", "2026-10-24T22:00"]
    static let afternoon = ["--at", "2026-10-24T15:35"]
    /// NIGHT as a date, in Stockholm.
    static let nightDate = ShotOptions.date("2026-10-24T22:00", in: ShotOptions.stockholmZone)!

    /// Three moments the brief asks to be found by the engine's own rules, found once and pinned here, so the sheet
    /// cannot move under a change elsewhere; ShotTests checks each still meets its rule.
    /// The ISS's visible pass nearest NIGHT, at its highest (to 10 s), by `ISSOrbit` with `ShotOptions.issElements`:
    /// the morning after, since there is none that evening.
    static let issPass = "2026-10-25T04:04:10"
    /// NIGHT's hour on the comet's night nearest NIGHT, by `SkyEvents` in a clear sky.
    static let cometNight = "2026-10-05T22:00"
    /// NIGHT's hour on the nearest night with the moon below the horizon then, by `Astro`: at NIGHT itself, two days
    /// before a full moon, it stands 37 degrees up.
    static let moonlessNight = "2026-10-17T22:00"

    /// The 38 scenes, 960 × 600 pt at Stockholm, `--time 20` unless said.
    public static let fixed: [(name: String, options: [String])] = [
        ("01-day-20", day),
        ("02-day-45", day + ["--time", "45"]),
        ("03-day-60", day + ["--time", "60"]),
        ("04-day-75", day + ["--time", "75"]),
        ("05-asking-dusk", ["--at", "2026-10-26T16:30", "--signals", "asking"]),
        ("06-asking-urgent", night + ["--signals", "urgent"]),
        ("07-done", day + ["--signals", "done"]),
        ("08-aurora", night + ["--kp", "7"]),
        ("09-iss", ["--at", issPass, "--iss"]),
        ("10-moon", ["--at", "2026-10-26T23:00", "--weather", "0,5,2,10"]),
        ("11-asleep-0400", ["--at", "2026-10-26T04:00"]),
        ("12-rain", day + ["--weather", "61,8,4,90"]),
        ("13-snow", ["--at", "2026-01-15T13:00", "--weather", "71,-2,3,90"]),
        ("14-storm", day + ["--weather", "95,12,12,95"]),
        ("15-fish-6", afternoon + ["--signals", "fish=6"]),
        ("16-fish-9-grill", afternoon + ["--signals", "fish=9,grill"]),
        // The embers of a grill he lit as the run began, as a compaction is followed by its embers: embers alone
        // come and go before he could walk to a grill he never lit.
        ("17-embers", afternoon + ["--signals", "fish=0,grill,embers"]),
        ("18-fish-7-catch", afternoon + ["--signals", "fish=7,catch"]),
        ("19-comet-constellation", ["--at", cometNight, "--weather", "0,5,2,10", "--event", "constellation"]),
        // Rain 20 minutes before, dry now: the world's rule and its sun window decide.
        ("20-rainbow", day + ["--rained", "20"]),
        ("21-balloon-plane-birds", ["--at", "2026-10-26T09:00", "--event", "balloon,plane,birds"]),
        ("22-christmas-eve", ["--at", "2026-12-24T16:00"]),
        ("23-flag-day", ["--at", "2026-06-06T12:00"]),
        ("24-new-year", ["--at", "2026-12-31T23:55"]),
        ("25-milestone", day + ["--signals", "milestone"]),
        ("26-still", day + ["--still"]),
        ("27-light", day + ["--light"]),
        ("28-coarse", day + ["--coarse"]),
        ("29-dawn", ["--at", "2026-10-26T07:15"]),
        ("30-summer-dusk", ["--at", "2026-06-21T22:30"]),
        ("31-fog", day + ["--weather", "45,6,1,100"]),
        ("32-thunder", night + ["--weather", "95,14,10,100"]),
        ("33-lucia", ["--at", "2026-12-13T06:00"]),
        ("34-midsummer-eve", ["--at", "2026-06-19T15:00"]),
        ("35-full-moon", ["--at", "2026-10-26T01:00", "--weather", "0,5,2,0"]),
        ("36-stars", ["--at", moonlessNight, "--weather", "0,5,2,0"]),
        // Lighthouse's two visits by solar-clawd's names for them (hooks/themes/fyr/manifest.ts:26-27); they draw nothing
        // until Lighthouse schedules them (Task 25).
        ("37-surf", day + ["--event", "surf"]),
        ("38-abduction", day + ["--event", "abduction"]),
    ]

    public static let eventMoments = [0.25, 0.5, 0.9]

    /// Each thumbnail, in contact.png's pixels: a fifth of a 960 × 600 frame's 1920 × 1200, and the black between.
    static let cell = (width: 384, height: 240)
    static let padding = 4

    /// The events the sheet shows at three moments: the engine's schedules, the shooting star and the satellite,
    /// then the theme's own schedules, each with whether it is shown at NIGHT rather than by day.
    static func events(of doc: SceneDoc) -> [(kind: String, night: Bool)] {
        var found: [(String, Bool)] = SkyEvents.engine.map { ($0.kind, $0.when.sun == .night) }
        found += [("shootingStar", true), ("satellite", true)]
        for schedule in doc.schedules where !found.contains(where: { $0.0 == schedule.kind }) {
            found.append((schedule.kind, schedule.when.sun == .night))
        }
        return found
    }

    /// Weather a theme's schedule asking wind takes, so the sheet forces a storm's events (Lighthouse's gusts and shark) in a
    /// storm: the wind a metre a second over the band's floor (or the middle of a narrow band), a thunderstorm's code,
    /// or overcast without rain when the schedule wants it dry. Nil for a schedule that asks no wind: the frame keeps
    /// its own weather.
    static func weather(meeting when: EventCondition) -> Weather? {
        guard let floor = when.windAtLeast else { return nil }
        var wind = floor + 1
        if let below = when.windBelow, wind >= below { wind = (floor + below) / 2 }
        if let most = when.windAtMost { wind = min(wind, most) }
        return Weather(temperature: 8, code: when.dry == true ? 3 : 95, cloudCover: 85, wind: min(wind, 60))
    }

    /// A kind as part of a file name: letters, digits, - and _ kept, anything else (a /, a dot, a space) as _.
    static func fileSafe(_ kind: String) -> String {
        let kept = kind.unicodeScalars.map { scalar -> Character in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_")
                ? Character(scalar) : "_"
        }
        return kept.isEmpty ? "_" : String(kept.prefix(64))
    }

    /// One frame of the sheet: its name and its options.
    typealias Frame = (name: String, options: ShotOptions)

    /// The frames in order: the fixed ones from their flags, the events with their kinds and shares set directly,
    /// since a theme's kind may hold characters the flags would refuse.
    static func frames(of doc: SceneDoc) throws -> [Frame] {
        var frames: [Frame] = try fixed.map { scene in
            do {
                return (scene.name, try ShotOptions.parse(scene.options))
            } catch let error as ShotOptionsError {
                throw ShotOptionsError("\(scene.name): \(error.message)")
            }
        }
        let dayOptions = try ShotOptions.parse(day), nightOptions = try ShotOptions.parse(night)
        var number = fixed.count + 1
        for event in events(of: doc) {
            let theme = doc.schedules.first { $0.kind == event.kind }
            for share in eventMoments {
                var options = event.night ? nightOptions : dayOptions
                if let weather = theme.flatMap({ weather(meeting: $0.when) }) { options.weather = weather }
                options.forcedKinds = [event.kind]
                options.eventAge = share
                let name = "\(String(format: "%02d", number))-\(fileSafe(event.kind))-\(Int((share * 100).rounded()))"
                frames.append((name, options))
                number += 1
            }
        }
        return frames
    }

    /// The band under each cell of contact.png that holds its frame's name, in contact.png's pixels.
    static let labelBand = 18

    /// Every fixed scene and every event of the engine and the theme at three moments, then contact.png six across,
    /// each picture's name under its cell. A theme folder is baked first. Returns the frames' names, each written as
    /// `<name>.png` in the folder.
    public static func make(scene: URL, into folder: URL) throws -> [String] {
        let file = try Shot.sceneFile(scene)
        let frames = try frames(of: try Shot.doc(file))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let sheet = try canvas(count: frames.count)
        for (i, frame) in frames.enumerated() {
            let picture = try Shot.picture(file: file, options: frame.options)
            try Shot.encode(picture).write(to: folder.appendingPathComponent("\(frame.name).png"), options: .atomic)
            lay(picture, name: frame.name, at: i, on: sheet)
        }
        guard let contact = sheet.makeImage() else { throw ShotError("the contact sheet made no image") }
        try Shot.encode(contact).write(to: folder.appendingPathComponent("contact.png"), options: .atomic)
        return frames.map(\.name)
    }

    /// contact.png's canvas for `count` frames, black: six across, each row a cell and a label band under it.
    static func canvas(count: Int) throws -> CGContext {
        let rows = (count + 5) / 6
        let width = 6 * cell.width + 7 * padding, height = rows * (cell.height + labelBand) + (rows + 1) * padding
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let sheet = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw ShotError("no \(width) × \(height) contact sheet") }
        sheet.setFillColor(CGColor(colorSpace: space, components: [0, 0, 0, 1])!)
        sheet.fill(CGRect(x: 0, y: 0, width: width, height: height))
        sheet.interpolationQuality = .high
        return sheet
    }

    /// The `i`th frame's picture laid small into its cell of the canvas, and its name in the band under it.
    static func lay(_ picture: CGImage, name: String, at i: Int, on sheet: CGContext) {
        let column = i % 6, row = i / 6
        let x = padding + column * (cell.width + padding)
        let top = padding + row * (cell.height + labelBand + padding)
        sheet.draw(picture, in: CGRect(x: x, y: sheet.height - top - cell.height, width: cell.width, height: cell.height))
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Menlo" as CFString, 12, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(
                colorSpace: space, components: [0.86, 0.87, 0.9, 1])!,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: name, attributes: attributes))
        // The baseline a few pixels above the band's foot, in the context's coordinates, which count from the bottom.
        sheet.textPosition = CGPoint(x: x + 2, y: sheet.height - top - cell.height - labelBand + 5)
        CTLineDraw(line, sheet)
    }
}
