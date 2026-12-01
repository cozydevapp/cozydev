import CozyCore
import Foundation

/// A compare that cannot run as asked: a flag one side cannot honour, a value neither reads, a renderer missing.
public struct CompareError: Error, Equatable, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// One moment of Lighthouse (solar-clawd's fyr) as both renderers are asked for it: cozydev's `shot` and solar-clawd's own preview
/// (`tools/preview/shader.mjs`). Every input is mapped both ways, and one that a side cannot honour is refused
/// rather than left to differ in silence.
///
/// The mapping, flag by flag:
/// - `--at` (local time in Stockholm) goes to both as it is: solar-clawd's preview reads a time without a zone as
///   Stockholm's (`tools/preview/lib.mjs` timeOf), cozydev's shot reads it in `--tz`, Stockholm by default.
/// - `--time` is the scene's clock in seconds on both (`iTime` there, the shot's scene time here).
/// - `--place` is Stockholm only, since solar-clawd's preview always draws Stockholm (`scene.mjs`, STOCKHOLM).
/// - `--weather code,°C,wind,cover` and `--kp` are the same words on both.
/// - `--signals` takes cozydev's words that solar-clawd's preview also has: `asking` and `done` (`--waiting`),
///   `urgent` (`--waiting asking --urgent`), `fish=N` (`--fish N`), `tool=K` (`--tool K`) and `agents=N`
///   (`--agents N`). A catch and the grill are scenes, given by `--scene`; the embers and a milestone are timed
///   differently on the two sides and are refused.
/// - `--scene catch@P` is a catch of one fish begun P seconds before `--time`: solar-clawd's `--scene catch:1@P`, and
///   the shot's `catch` at `--event-age` P over the length of the doc's catch script (`catchSeconds`); once P passes
///   that length the catch is over on both sides. solar-clawd's mark counts a scene's age from the quarter second it
///   began in (`hooks/timeline.ts:368-372`), so it draws the catch up to 0.25 s further on than P; the shot is given
///   that age (`solarSceneAge`), so both sides draw the same moment of it.
/// - `--scene grill` is a grill begun at the scene's start, so its age is `--time`: solar-clawd's
///   `--scene grill@<time>`, and the shot's `grill`, which begins at its clock's start. With `--frames` a scene's age
///   moves with the time (`advance`). Each side walks the man to the rod or the grill at its own pace, so a scene
///   that starts with a walk is timed alike only once he is there.
/// - `--light` is the lighter sky on both.
/// - `--size` is the window in points; `--scale` (2 by default, a Retina screen) is device pixels a point.
///   solar-clawd renders `width × scale` by `height × scale` pixels with fyr's stage strip, 240 pt
///   (`hooks/themes/theme.ts` STAGE_WIDTHS[0], what a Ghostty window gives fyr), in pixels, and the stand-in
///   terminal drawn at Retina scale when the scale is 2. cozydev's shot is always 2 px a point; at scale 1 the
///   tool takes one pixel of each 2 × 2 block, which is exact, as the shot magnifies nearest.
public struct CompareMoment: Equatable, Codable {
    public var at = "2026-10-26T13:00"
    public var time: Double = 20
    public var weather: String?
    public var kp: Double?
    /// The signal words as given, in cozydev's own spelling.
    public var signals: [String] = []
    /// `--scene`: "catch" or "grill", or nil.
    public var scene: String?
    /// A catch's age at `--time`, in seconds.
    public var sceneAge = 0.0
    /// The doc's catch script's length, which the shot's `--event-age` is a share of; `Compare.run` sets it.
    public var catchSeconds = 5.0
    public var light = false
    public var width = 960, height = 600
    public var scale = 2

    /// fyr's stage strip in solar-clawd, in points.
    public static let stagePt = 240
    /// The app's window at launch (TerminalWindowController), the only size `--app` can show.
    public static let appWindow = (width: 960, height: 600)

    public init() {}

    /// The moment's flags. Anything else is refused by name.
    public static func parse(_ arguments: [String]) throws -> CompareMoment {
        var moment = CompareMoment()
        var i = 0
        func value(_ flag: String) throws -> String {
            guard i + 1 < arguments.count else { throw CompareError("\(flag) needs a value") }
            i += 1
            return arguments[i]
        }
        var shot: [String] = []
        while i < arguments.count {
            let flag = arguments[i]
            switch flag {
            case "--at":
                moment.at = try value(flag)
                shot += [flag, moment.at]
            case "--time":
                let text = try value(flag)
                guard let seconds = Double(text) else { throw CompareError("--time: \(text) is not seconds") }
                moment.time = seconds
                shot += [flag, text]
            case "--weather":
                moment.weather = try value(flag)
                shot += [flag, moment.weather!]
            case "--kp":
                let text = try value(flag)
                guard let kp = Double(text) else { throw CompareError("--kp: \(text) is not 0 to 9") }
                moment.kp = kp
                shot += [flag, text]
            case "--signals":
                let text = try value(flag)
                moment.signals = try mappedSignals(text)
                shot += [flag, text]
            case "--light":
                moment.light = true
            case "--scene":
                let text = try value(flag)
                if text == "grill" {
                    moment.scene = "grill"
                } else if text.hasPrefix("grill@") {
                    throw CompareError("--scene: \(text): a grill begins at the scene's start on both sides, so its age is --time; write grill")
                } else if text.hasPrefix("catch@"), let age = Double(text.dropFirst(6)), age.isFinite, age >= 0 {
                    moment.scene = "catch"
                    moment.sceneAge = age
                } else {
                    throw CompareError("--scene: catch@<seconds> or grill, not \(text)")
                }
            case "--size":
                let text = try value(flag)
                shot += [flag, text]
                let options = try shotOptions(shot)
                (moment.width, moment.height) = (options.width, options.height)
            case "--scale":
                let text = try value(flag)
                guard let scale = Int(text), scale == 1 || scale == 2 else {
                    throw CompareError("--scale: \(text) is not 1 or 2 device pixels a point")
                }
                moment.scale = scale
            case "--place":
                let text = try value(flag).lowercased()
                let parts = text.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                let isStockholm = text == "stockholm"
                    || (parts.count == 2 && abs(parts[0] - Astro.stockholm.latitude) < 0.01
                        && abs(parts[1] - Astro.stockholm.longitude) < 0.01)
                guard isStockholm else {
                    throw CompareError("--place: solar-clawd's preview always draws Stockholm, so the compare does too")
                }
            case "--tz":
                let text = try value(flag)
                guard text == "Europe/Stockholm" else {
                    throw CompareError("--tz: solar-clawd's preview reads --at in Stockholm's time only")
                }
            case "--event", "--event-age":
                throw CompareError("\(flag): the two sides age a forced event differently, so the compare takes none")
            case "--rained":
                throw CompareError("--rained: solar-clawd's preview has only a rain 10 minutes before, so the compare takes none")
            case "--iss":
                throw CompareError("--iss: solar-clawd's preview pins the station where cozydev's orbit would not put it")
            case "--still", "--coarse":
                throw CompareError("\(flag): solar-clawd has no grid and no still frame to set beside it")
            case "--text":
                throw CompareError("--text: the two sides' stand-in terminals differ; solar-clawd's is masked out instead")
            default:
                throw CompareError("unknown flag \(flag)")
            }
            i += 1
        }
        // Every value goes through the shot's own reader, so a value cozydev would refuse is refused here.
        _ = try shotOptions(shot)
        return moment
    }

    /// The signal words solar-clawd's preview also has, checked by cozydev's reader.
    static func mappedSignals(_ text: String) throws -> [String] {
        let words = text.split(separator: ",", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        for word in words {
            let key = word.split(separator: "=").first.map(String.init) ?? word
            switch key {
            case "asking", "done", "urgent", "fish", "tool", "agents":
                break
            case "catch", "grill":
                throw CompareError("--signals: \(word): a catch and the grill are scenes; give --scene catch@<seconds> or --scene grill")
            case "embers", "milestone":
                throw CompareError(
                    "--signals: \(word): the two sides time it differently (cozydev at --event-age, solar-clawd by --scene), so the compare takes none")
            default:
                throw CompareError("--signals: no signal called \(word)")
            }
        }
        do {
            _ = try SceneSignals.parse(words.joined(separator: ","), now: Date())
        } catch let error as SceneSignalsError {
            throw CompareError("--signals: no signal called \(error.word)")
        }
        if words.contains("asking") && words.contains("done") {
            throw CompareError("--signals: asking and done at once is no moment either side has")
        }
        return words
    }

    static func shotOptions(_ arguments: [String]) throws -> ShotOptions {
        do {
            return try ShotOptions.parse(arguments)
        } catch let error as ShotOptionsError {
            throw CompareError(error.message)
        }
    }

    /// The catch's age as solar-clawd draws it: from the quarter second it began in, on a clock whose now is
    /// 10^9 ms + `--time` (tools/preview/scene.mjs), so its age is now less the quarter second of now - P.
    public var solarSceneAge: Double {
        let now = 1e9 + time * 1000
        let began = ((now - sceneAge * 1000) * 1e6).rounded() / 1e6
        return (now - (began / 250).rounded(.down) * 250) / 1000
    }

    /// Whether the catch of `--scene` is still playing at `--time`.
    var catchPlays: Bool { scene == "catch" && solarSceneAge < catchSeconds }

    /// The moment `seconds` later: the scene's clock and a catch's age move together.
    public mutating func advance(by seconds: Double) {
        time += seconds
        if scene == "catch" { sceneAge += seconds }
    }

    /// The flags of `cozydev-theme shot` for this moment, `--out` aside.
    public func cozydevArguments() -> [String] {
        var flags = ["--at", at, "--time", Self.number(time), "--size", "\(width)x\(height)"]
        if let weather { flags += ["--weather", weather] }
        if let kp { flags += ["--kp", Self.number(kp)] }
        let words = signals + (scene == "grill" ? ["grill"] : catchPlays ? ["catch"] : [])
        if !words.isEmpty { flags += ["--signals", words.joined(separator: ",")] }
        if light { flags.append("--light") }
        if catchPlays { flags += ["--event-age", Self.number(solarSceneAge / catchSeconds)] }
        return flags
    }

    /// The flags of solar-clawd's `tools/preview/shader.mjs` for this moment, `--out` aside.
    public func solarArguments() -> [String] {
        var flags = [
            "--at", at, "--time", Self.number(time), "--width", String(width * scale), "--height",
            String(height * scale), "--stage", String(Self.stagePt * scale),
        ]
        if scale == 2 { flags.append("--retina") }
        if let weather { flags += ["--weather", weather] }
        if let kp { flags += ["--kp", Self.number(kp)] }
        if signals.contains("urgent") {
            flags += ["--waiting", "asking", "--urgent"]
        } else if signals.contains("asking") {
            flags += ["--waiting", "asking"]
        } else if signals.contains("done") {
            flags += ["--waiting", "done"]
        }
        if catchPlays {
            flags += ["--scene", "catch:1@\(Self.number(sceneAge))"]
        } else if scene == "grill" {
            flags += ["--scene", "grill@\(Self.number(time))"]
        }
        for word in signals {
            let parts = word.split(separator: "=").map(String.init)
            guard parts.count == 2 else { continue }
            flags += ["--\(parts[0])", parts[1]]
        }
        if light { flags.append("--light") }
        return flags
    }

    /// The wind in m/s from `--weather`, 0 without it (the world's default has none).
    public var wind: Double {
        weather.flatMap { Double($0.split(separator: ",").dropFirst(2).first ?? "") } ?? 0
    }

    /// The shot's options for this moment.
    public func shotOptions() throws -> ShotOptions {
        try Self.shotOptions(cozydevArguments())
    }

    /// The same moment at another size, for the app's stage.
    func sized(_ width: Int, _ height: Int) -> CompareMoment {
        var moment = self
        (moment.width, moment.height) = (width, height)
        return moment
    }

    /// The environment that pins this moment in the bundled app (`Sources/cozydev/Debug.swift`): its date, the
    /// world offline with the weather and Kp given, and the signals. The app's window is its own 960 × 600, so
    /// another size is refused, and so is the lighter sky, which the app takes from the battery, not a switch.
    public func appEnvironment() throws -> [String: String] {
        guard width == Self.appWindow.width && height == Self.appWindow.height else {
            throw CompareError("--app: the app opens its window at 960 × 600 pt only; leave --size out")
        }
        guard !light else { throw CompareError("--app: the app's lighter sky follows the battery, not a flag") }
        guard scene == nil else { throw CompareError("--app: the app's scene cannot be started at a scene's age; leave --scene out") }
        let options = try shotOptions()
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        var env = ["COZYDEV_SCENE_DATE": formatter.string(from: options.at), "COZYDEV_WORLD": "offline"]
        if let weather { env["COZYDEV_WEATHER"] = weather }
        if let kp { env["COZYDEV_KP"] = Self.number(kp) }
        if !signals.isEmpty { env["COZYDEV_SCENE_SIGNALS"] = signals.joined(separator: ",") }
        return env
    }

    /// A number as a person writes it: 20, or 22.5.
    static func number(_ value: Double) -> String {
        value == value.rounded() && abs(value) < 1e15 ? String(Int(value)) : String(value)
    }
}
