import CozyCore
import Foundation

/// A flag `ShotOptions.parse` did not take, with what it would have taken.
public struct ShotOptionsError: Error, Equatable, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// What a shot shows: the moment, the place, the weather and the signals, the scene's own clock and the window.
/// Everything left unset is the world as it would be at that moment.
public struct ShotOptions: Equatable {
    /// --at 2026-10-26T13:00 (or with seconds), read in --tz; 2026-10-26T13:00 when not given.
    public var at: Date
    /// --tz Europe/Stockholm: the zone --at is read in and the calendar the scene's days and hours are counted in.
    public var timeZone: TimeZone
    /// --place 59.33,18.07
    public var place: Place = Astro.stockholm
    /// --weather code,°C,wind,cover, as COZYDEV_WEATHER takes it.
    public var weather: Weather?
    /// --kp
    public var kp: Double?
    /// --signals asking,fish=6, the words of `SceneSignals.parse`.
    public var signals: String = ""
    /// --event kite or kite,plane: forced at --event-age, a share of its length from 0 up to but not 1, whatever
    /// its condition says. `rainbow` forces the rainbow, which has no length.
    public var event: String?
    public var eventAge = 0.5
    /// --rained 20: the last rain that many minutes before the shot, so the rainbow comes as the world's rule says
    /// (rain within 30 minutes, dry now, the sun between 0 and 42 degrees).
    public var rainedMinutes: Double?
    /// Kinds forced as given, in place of `event`'s comma-separated list: the sheet's path for a theme's kinds,
    /// which the reader takes with any characters.
    var forcedKinds: [String]?
    /// --iss: the station from `ShotOptions.issElements`, wherever its orbit puts a visible pass; in a glyph theme all
    /// three satellites from `ShotOptions.satelliteElements`.
    public var iss = false
    /// --time: the scene's clock at the shot, which places the man and the tracks. The man is walked there tick by
    /// tick from the clock's start, so it is at most `longest`.
    public var seconds: Double = 20
    /// --size 960x600, in points, which are scene pixels on the 1-pt grid; --size full is 1512x982, the built-in
    /// display's full screen [mitt], and corner, half and panel are the shapes of the scenes outside the terminal
    /// (`shapes`), each a window without text unless --text-right gives one. 960 × 600 when not given; a glyph theme
    /// is then drawn where it is shown instead (`GlyphShot.window`).
    public var width = 960, height = 600
    /// Whether the window's size is given: false only for flags `parse` read without --size, as the studio's commands
    /// take them, when a glyph theme is drawn where it is shown, as the background or in the panel
    /// (`GlyphShot.window`). Options made in code keep the size they hold.
    public var sized = true
    /// The shape's name --size gave (`shapes`), as "full" or "panel"; nil for points or no size. A glyph theme's full
    /// has no text unless --text-right gives one, where a format-1 scene's keeps the terminal's.
    public var shape: String?
    public var still = false, coarse = false, light = false
    /// --text: the prose test over the frame.
    public var text = false
    /// --text-right 720: the text's right edge in points from the window's left edge, which the run's frames carry;
    /// nil without the flag, when nobody said where the text ends.
    public var textRight: Double?
    /// --text-right none: the window has no text at all, as a scene outside the terminal has it, and the run's frames
    /// carry no text edge (where a shot without the flag is given the app's edge for its size).
    public var noText = false
    /// --everyday: the run's frames are in everyday motion, as the app's are while the scene moves with Reduce
    /// Motion off, so the man's moments, his own scripts and the cap's effects show. A --still shot has none.
    public var everyday = false
    /// `cost --spans-only`: the live run without the timer, so each frame has its span alone and the frame line is
    /// judged on the spans, as before the own passes were timed.
    public var spansOnly = false
    /// --pixels 1: a glyph theme's shot drawn as a screen of that many pixels a point shows it, 1 or 2 (a Retina
    /// screen's, 2 when not given).
    public var pixels = 2
    /// --form strip|screen: the form of a glyph theme drawn; nil when not given, the form the window shows (a
    /// window with text and the panel the strip's, any other the screen's, each when the theme has it).
    public var form: GlyphForm?
    /// --lapse 4320: the world's seconds a scene second, so the world's clock runs that much faster than the scene's
    /// (a day in twenty seconds is 4 320, a month in a minute 43 200). A frame at scene second s is seen at the world's
    /// `at` + (s − `seconds`) × `lapse`; the scene's own clock, its loops, clips and inertias, keeps its pace. 1, no
    /// lapse, when not given.
    public var lapse: Double = 1

    public static let longest: Double = 3600
    /// What a lapse of 1 given by a person is refused with, as a flag, a moment's field, a job's or `app start`'s: 1
    /// is the pace a run without a lapse keeps, so giving it says nothing but looks like a lapse.
    public static let wallClockLapse = "lapse: 1 is the wall clock's pace; leave the lapse out (an --at alone pins the day)"

    /// The lapses a shot, a moment and the developer's app take: from none to a day a second (R18).
    public static let lapses: ClosedRange<Double> = 1...86400
    public static let stockholmZone = TimeZone(identifier: "Europe/Stockholm")!
    public static let fullSize = (width: 1512, height: 982)
    /// The sizes a shot takes by name: the full screen, and the shapes a scene outside the terminal stands in, a
    /// window in a corner, a window on half the screen and a panel beside another app's window. Full keeps the
    /// terminal's text in a format-1 scene, as it always has, and is the background without text in a glyph theme
    /// (`GlyphShot.window`); a surface's shape is a window without text (`surfaces`), unless --text-right gives one.
    public static let shapes: [(name: String, width: Int, height: Int)] = [
        ("full", fullSize.width, fullSize.height),
        ("corner", 420, 280),
        ("half", fullSize.width / 2, fullSize.height),
        ("panel", 320, 876),
    ]
    /// The shapes that are a scene outside the terminal, which has no text; to a glyph theme full is one too.
    public static let surfaces: Set<String> = ["corner", "half", "panel"]
    /// The largest window a shot takes, a 4K display's pixels as points, so the widest crop (3440 × 1440) fits.
    public static let largest = (width: 3840, height: 2160)

    /// CelesTrak's elements for the ISS on 2026-10-24, the ones solar-clawd's sky.test.tsx pins (ISS_OMM) and
    /// CozyCore's ISSOrbitTests use.
    public static let issElements = OrbitElements(
        epoch: Date(timeIntervalSince1970: 1_792_818_071.149), meanMotion: 15.49030149, eccentricity: 0.00068845,
        inclination: 51.6335, raOfAscNode: 21.6229, argOfPericenter: 302.9098, meanAnomaly: 57.1228,
        meanMotionDot: 7.8e-5)

    /// The studio's elements for the three satellites a glyph theme follows: the station's own set, and for Hubble and
    /// Tiangong orbits of their real shape (Hubble at 28.5° and about 500 km, Tiangong at 41.5° and about 390 km) at
    /// the station's epoch, whose node and anomaly are chosen, not fetched: the three stand apart over the globe.
    public static let satelliteElements: [Satellite: OrbitElements] = [
        .iss: issElements,
        .hubble: OrbitElements(
            epoch: issElements.epoch, meanMotion: 15.22, eccentricity: 0.00025, inclination: 28.47, raOfAscNode: 120,
            argOfPericenter: 80, meanAnomaly: 280, meanMotionDot: 1.5e-5),
        .tiangong: OrbitElements(
            epoch: issElements.epoch, meanMotion: 15.6, eccentricity: 0.0006, inclination: 41.47, raOfAscNode: 250,
            argOfPericenter: 300, meanAnomaly: 60, meanMotionDot: 1.2e-4),
    ]

    public init(at: Date? = nil, timeZone: TimeZone = ShotOptions.stockholmZone) {
        self.timeZone = timeZone
        self.at = at ?? Self.date("2026-10-26T13:00", in: timeZone)!
    }

    /// A local date and time, 2026-10-26T13:00 or 2026-10-26T13:00:30, in the zone.
    public static func date(_ text: String, in zone: TimeZone) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = zone
        formatter.isLenient = false
        for format in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    /// The flags as cozydev-theme takes them after `shot <scene>`. A flag it does not know, one without its
    /// value or a value it cannot read throws an error naming the flag.
    public static func parse(_ arguments: [String]) throws -> ShotOptions {
        var given: [String: String] = [:]
        var switches = Set<String>()
        let valued: Set<String> = [
            "--at", "--tz", "--place", "--weather", "--kp", "--signals", "--event", "--event-age", "--rained", "--time",
            "--size", "--text-right", "--pixels", "--form", "--lapse",
        ]
        let bare: Set<String> = ["--still", "--coarse", "--light", "--text", "--iss", "--everyday"]
        var i = 0
        while i < arguments.count {
            let flag = arguments[i]
            if bare.contains(flag) {
                switches.insert(flag)
                i += 1
            } else if valued.contains(flag) {
                guard i + 1 < arguments.count else { throw ShotOptionsError("\(flag) needs a value") }
                given[flag] = arguments[i + 1]
                i += 2
            } else {
                throw ShotOptionsError("unknown flag \(flag)")
            }
        }

        var zone = stockholmZone
        if let name = given["--tz"] {
            guard let found = TimeZone(identifier: name) else { throw ShotOptionsError("--tz: no time zone called \(name)") }
            zone = found
        }
        var options = ShotOptions(timeZone: zone)
        if let text = given["--at"] {
            guard let date = date(text, in: zone) else {
                throw ShotOptionsError("--at: \(text) is not a time like 2026-10-26T13:00")
            }
            options.at = date
        }
        if let text = given["--place"] {
            let parts = text.split(separator: ",", omittingEmptySubsequences: false).map {
                Double($0.trimmingCharacters(in: .whitespaces))
            }
            guard parts.count == 2, let latitude = parts[0], let longitude = parts[1],
                (-90...90).contains(latitude), (-180...180).contains(longitude)
            else { throw ShotOptionsError("--place: \(text) is not latitude,longitude like 59.33,18.07") }
            options.place = Place(name: text, latitude: latitude, longitude: longitude)
        }
        if let text = given["--weather"] {
            guard let weather = WorldFeedParsing.weatherOverride(text) else {
                throw ShotOptionsError("--weather: \(text) is not code,°C,wind,cover like 61,8,4,90")
            }
            guard (-90...60).contains(weather.temperature) else {
                throw ShotOptionsError("--weather: \(text): the temperature should be -90 to 60 °C")
            }
            guard (0...60).contains(weather.wind) else {
                throw ShotOptionsError("--weather: \(text): the wind should be 0 to 60 m/s")
            }
            guard (0...100).contains(weather.cloudCover) else {
                throw ShotOptionsError("--weather: \(text): the cloud cover should be 0 to 100 percent")
            }
            options.weather = weather
        }
        if let text = given["--kp"] {
            guard let kp = Double(text), (0...9).contains(kp) else { throw ShotOptionsError("--kp: \(text) is not 0 to 9") }
            options.kp = kp
        }
        if let text = given["--signals"] {
            do {
                _ = try SceneSignals.parse(text, now: options.at)
            } catch let error as SceneSignalsError {
                throw ShotOptionsError("--signals: no signal called \(error.word)")
            }
            options.signals = text
        }
        if let text = given["--event"] {
            let kinds = text.split(separator: ",", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            // A theme's own kinds may have a hyphen or an underscore, as Lighthouse's gust-9.
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
            guard kinds.allSatisfy({ !$0.isEmpty && $0.unicodeScalars.allSatisfy(allowed.contains) }) else {
                throw ShotOptionsError("--event: \(text) is not kinds like kite or balloon,plane")
            }
            options.event = kinds.joined(separator: ",")
        }
        if let text = given["--event-age"] {
            // At 1 the event has ended and nothing would show.
            guard let age = Double(text), (0..<1).contains(age) else {
                throw ShotOptionsError("--event-age: \(text) is not a share from 0 up to but not 1")
            }
            options.eventAge = age
        }
        if let text = given["--rained"] {
            guard let minutes = Double(text), (0...1440).contains(minutes) else {
                throw ShotOptionsError("--rained: \(text) is not minutes from 0 to 1440")
            }
            options.rainedMinutes = minutes
        }
        if let text = given["--time"] {
            guard let seconds = Double(text), (0...longest).contains(seconds) else {
                throw ShotOptionsError("--time: \(text) is not seconds from 0 to \(Int(longest))")
            }
            options.seconds = seconds
        }
        options.sized = given["--size"] != nil
        if let text = given["--size"] {
            if let shape = shapes.first(where: { $0.name == text }) {
                (options.width, options.height) = (shape.width, shape.height)
                options.shape = shape.name
                // A surface has no text; a --text-right given still sets an edge, or says none.
                if surfaces.contains(shape.name), given["--text-right"] == nil { options.noText = true }
            } else {
                let parts = text.split(separator: "x", omittingEmptySubsequences: false).map { Int($0) }
                guard parts.count == 2, let width = parts[0], let height = parts[1],
                    (1...largest.width).contains(width), (1...largest.height).contains(height)
                else {
                    throw ShotOptionsError(
                        "--size: \(text) is not \(shapes.map(\.name).joined(separator: ", ")) or points like 960x600, "
                            + "at most \(largest.width)x\(largest.height)")
                }
                (options.width, options.height) = (width, height)
            }
        }
        if let text = given["--text-right"] {
            if text == "none" {
                options.noText = true
            } else {
                guard let points = Double(text), points.isFinite, points >= 0 else {
                    throw ShotOptionsError("--text-right: \(text) is not points from 0 up, or none")
                }
                options.textRight = points
            }
        }
        if let text = given["--pixels"] {
            guard let pixels = Int(text), pixels == 1 || pixels == 2 else {
                throw ShotOptionsError("--pixels: \(text) is not 1 or 2, the pixels a point of the screen the shot shows")
            }
            options.pixels = pixels
        }
        if let text = given["--form"] {
            guard let form = GlyphForm(rawValue: text) else {
                throw ShotOptionsError("--form: \(text) is not strip or screen, the forms a glyph theme may have")
            }
            options.form = form
        }
        if let text = given["--lapse"] {
            guard let lapse = Double(text), lapses.contains(lapse) else {
                throw ShotOptionsError(
                    "--lapse: \(text) is not the world's seconds a scene second, over 1 and up to \(Int(lapses.upperBound))")
            }
            if lapse == 1 { throw ShotOptionsError("--" + wallClockLapse) }
            options.lapse = lapse
        }
        options.everyday = switches.contains("--everyday")
        options.still = switches.contains("--still")
        options.coarse = switches.contains("--coarse")
        options.light = switches.contains("--light")
        options.text = switches.contains("--text")
        options.iss = switches.contains("--iss")
        return options
    }

    /// The forced kinds, in the order given.
    var events: [String] {
        forcedKinds ?? event.map { $0.split(separator: ",").map(String.init) } ?? []
    }
}
