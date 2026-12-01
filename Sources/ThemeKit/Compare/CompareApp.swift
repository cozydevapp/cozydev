import CoreGraphics
import CozyCore
import Foundation

/// The bundled app's window, its stage cut out.
struct AppWindowShot {
    var stage: Raster
    var stageWidth: Int
    var stageHeight: Int
    var commandLine: String
}

/// `--app`: the cozydev side taken from the bundled app (`build/cozydev.app`), pinned to the moment as
/// `scripts/smoke.sh` pins it (COZYDEV_SHOT after a delay, COZYDEV_WORLD=offline, the date, the weather, the Kp and
/// the signals in the environment, the doc by COZYDEV_THEME, a state folder of its own in a temporary folder), and
/// set beside the offline shot of the same moment: what is judged is the app.
enum CompareApp {
    /// Why the app cannot be shot now, or nil: the screen locked, or the Mac idle long enough for the scene to
    /// stand still (smoke.sh's 1170 s).
    static func screenProblem() -> String? {
        if let session = CGSessionCopyCurrentDictionary() as? [String: Any],
            (session["CGSSessionScreenIsLocked"] as? Bool) == true || (session["CGSSessionScreenIsLocked"] as? Int) == 1
        {
            return "the screen is locked, and the app's shot needs its window on a screen; unlock the Mac and run it again"
        }
        if let text = try? SolarPreview.run(URL(fileURLWithPath: "/usr/sbin/ioreg"), ["-c", "IOHIDSystem"]),
            let line = text.split(separator: "\n").first(where: { $0.contains("HIDIdleTime") }),
            let ns = line.split(separator: " ").last.flatMap({ Double($0) }), ns / 1e9 > 1170
        {
            return String(format: "the Mac has had no input for %.0f min, so the scene stands still; touch a key and run it again", ns / 6e10)
        }
        return nil
    }

    static func shoot(moment: CompareMoment, scene: URL, bundle: URL, into out: URL) -> Result<AppWindowShot, CompareError> {
        if let problem = screenProblem() { return .failure(CompareError(problem)) }
        let binary = bundle.appendingPathComponent("Contents/MacOS/cozydev")
        guard FileManager.default.isExecutableFile(atPath: binary.path) else {
            return .failure(CompareError("no app at \(bundle.path); build it with scripts/bundle.sh"))
        }
        do {
            var env = try moment.appEnvironment()
            let state = FileManager.default.temporaryDirectory.appendingPathComponent("cozydev-compare-state-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: state) }
            let shot = out.appendingPathComponent("app-window.png")
            try? FileManager.default.removeItem(at: shot)
            env["COZYDEV_THEME"] = scene.standardizedFileURL.path
            env["COZYDEV_SHOT"] = shot.path
            env["COZYDEV_SHOT_AFTER"] = CompareMoment.number(moment.time)
            env["COZYDEV_STATE_DIR"] = state.path
            let args = ["-motion", "full", "-saving", "full", "--command=/bin/sh -c 'sleep 600'"]
            let process = Process()
            process.executableURL = binary
            process.arguments = args
            var full = ProcessInfo.processInfo.environment
            for (k, v) in env { full[k] = v }
            process.environment = full
            let err = Pipe()
            process.standardError = err
            process.standardOutput = FileHandle.nullDevice
            // Its error output is read while it runs, so a talkative app cannot fill the pipe and stall.
            var errData = Data()
            let reading = DispatchGroup()
            reading.enter()
            DispatchQueue.global().async {
                errData = err.fileHandleForReading.readDataToEndOfFile()
                reading.leave()
            }
            try process.run()
            let deadline = Date().addingTimeInterval(moment.time + 40)
            while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
            if process.isRunning {
                process.terminate()
                process.waitUntilExit()
                return .failure(CompareError("the app did not take its shot within \(Int(moment.time + 40)) s"))
            }
            reading.wait()
            guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: shot.path) else {
                let text = String(decoding: errData, as: UTF8.self)
                return .failure(CompareError("the app's shot failed (exit \(process.terminationStatus)): \(text.suffix(600))"))
            }
            let window = try Raster.load(shot, toSRGB: true)
            let scale = max(1, Int((Double(window.width) / Double(CompareMoment.appWindow.width)).rounded()))
            guard scale == moment.scale else {
                return .failure(CompareError("the app's window is at \(scale) px a point and the compare at \(moment.scale); give --scale \(scale)"))
            }
            guard let top = stageTop(window, scale: scale) else {
                return .failure(CompareError("could not find where the app's stage begins below its tab bar"))
            }
            let stage = window.cropped(PixelRect(x: 0, y: top, w: window.width, h: window.height - top))
            let line = env.sorted { $0.key < $1.key }.map { "\($0.key)=\(SolarPreview.quoted($0.value))" }.joined(separator: " ")
                + " \(binary.path) " + args.map(SolarPreview.quoted).joined(separator: " ")
            return .success(AppWindowShot(stage: stage, stageWidth: stage.width / scale, stageHeight: stage.height / scale, commandLine: line))
        } catch let error as CompareError {
            return .failure(error)
        } catch {
            return .failure(CompareError("\(error)"))
        }
    }

    /// The first row of the stage: scanning up from 60 % of the window's height, the first row whose median
    /// colour over the left half (the terminal's corner left out) jumps from the row below it by over ΔE 10,
    /// which is the tab bar's lower edge; the sky changes by well under 1 a row. Kept on a whole point.
    static func stageTop(_ window: Raster, scale: Int) -> Int? {
        let lab = LabImage(window)
        let columns = Array((window.width / 20)..<(window.width * 55 / 100))
        let rows = 0..<(window.height * 6 / 10)
        let means = Measure.rowReference(lab, rows: rows, columns: columns, mask: nil)
        for y in stride(from: means.count - 2, through: 0, by: -1) where LabImage.distance(means[y], means[y + 1]) > 10 {
            let top = y + 1
            return (top + scale - 1) / scale * scale
        }
        return nil
    }

    static func differences(app: Raster, offline: Raster, layout: CompareLayout, cloud: PointRect?, out: URL) throws -> AppDiff {
        let a = LabImage(app), b = LabImage(offline)
        let (heat, mean, over) = CompareImages.heat(a, b, mask: nil)
        try heat.write(out.appendingPathComponent("app-diff.png"))
        var parts: [String: Double] = [:]
        for part in ComparePart.allCases {
            guard let r = part.region(layout, cloud: cloud) else { continue }
            let p = r.pixels(layout.scale)
            parts[part.rawValue] = Colour.deltaE(Measure.meanColour(app, area: p), Measure.meanColour(offline, area: p))
        }
        return AppDiff(meanDeltaE: mean, shareOver10: over, parts: parts)
    }
}
