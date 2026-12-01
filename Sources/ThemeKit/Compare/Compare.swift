import CozyCore
import Foundation
import SceneEngine

/// What `cozydev-theme compare` is asked to do, beyond the moment.
public struct CompareOptions {
    public var scene: URL
    public var out: URL
    public var moment = CompareMoment()
    /// --crop x,y,w,h in points, as many as given, named crop-1, crop-2…
    public var crops: [PointRect] = []
    /// --frames N --fps 24: N consecutive frames of both, from --time on.
    public var frames = 0
    public var fps = 24.0
    /// --motion cloud|full|<part>|x,y,w,h: what the motion shows; the cloud found by default.
    public var motion = "cloud"
    public var baseline: URL?
    public var app = false
    public var appBundle = URL(fileURLWithPath: "build/cozydev.app")
    public var day = false
    public var dayStep = 30.0
    public var twilightStep = 5.0
    public var cost = false
    public var costSeconds = 3.0
    public var solarSource = SolarPreview.defaultSource
    public var solarCopy = SolarPreview.defaultCopy
    public var gpu = true

    public init(scene: URL, out: URL) {
        self.scene = scene
        self.out = out
    }

    public static let usage = """
        cozydev-theme compare [<scene file or folder>] --out <folder> [the moment] [--crop x,y,w,h]...
               [--frames 48 [--fps 24] [--motion cloud|full|<part>|x,y,w,h]] [--baseline <earlier folder>]
               [--app [--app-bundle build/cozydev.app]] [--day [--day-step 30] [--twilight-step 5]]
               [--cost [--cost-seconds 3]] [--solar ~/solar-clawd] [--solar-copy <scratch folder>] [--swiftshader]
          the moment: [--at 2026-10-26T13:00] [--time 20] [--size 960x600|full] [--scale 2]
               [--weather code,°C,wind,cover] [--kp 7] [--signals asking|done|urgent,fish=6,tool=edit,agents=2] [--light]
               [--scene catch@<seconds>|grill] (a catch of one fish that many seconds in; a grill begun at the scene's start)
          Renders Lighthouse at one moment in cozydev (the shot, or with --app the bundled app) and in solar-clawd's own
          preview, run from a scratch copy of solar-clawd (never its own tree), and writes into the folder: both
          frames, the side by side, crops of the named parts at 4× (2× or 1× where 4× would pass 1600 px:
          \(ComparePart.allCases.map(\.rawValue).joined(separator: ", "))), ΔE heat maps, flicker PNGs, the motion,
          measurements.md/json with each part's two mechanisms, and index.html, one page with all of it (click or
          space switches the two sides). The scene is Themes/lighthouse/lighthouse.scene.json by default. solar-clawd's preview
          draws on the Mac's GPU, as Ghostty does; --swiftshader takes the reference set's CPU renderer, 10 to 20
          times slower. A moment's input one side cannot honour is refused. --app needs an unlocked screen.
        """

    /// The compare's flags; the moment's go to `CompareMoment.parse`.
    public static func parse(_ arguments: [String]) throws -> CompareOptions {
        var rest: [String] = []
        var scene: URL?
        var out: URL?
        var options = CompareOptions(scene: URL(fileURLWithPath: "Themes/lighthouse/lighthouse.scene.json"), out: URL(fileURLWithPath: "."))
        var i = 0
        func value(_ flag: String) throws -> String {
            guard i + 1 < arguments.count else { throw CompareError("\(flag) needs a value") }
            i += 1
            return arguments[i]
        }
        func number(_ flag: String, _ range: ClosedRange<Double>) throws -> Double {
            let text = try value(flag)
            guard let v = Double(text), range.contains(v) else {
                throw CompareError("\(flag): \(text) is not a number from \(range.lowerBound) to \(range.upperBound)")
            }
            return v
        }
        while i < arguments.count {
            let flag = arguments[i]
            switch flag {
            case "--out": out = URL(fileURLWithPath: try value(flag))
            case "--crop": options.crops.append(try rect(try value(flag), flag: flag))
            case "--frames": options.frames = Int(try number(flag, 2...480))
            case "--fps": options.fps = try number(flag, 1...120)
            case "--motion":
                options.motion = try value(flag)
                if options.motion != "cloud", options.motion != "full", ComparePart(rawValue: options.motion) == nil {
                    _ = try rect(options.motion, flag: flag)
                }
            case "--baseline": options.baseline = URL(fileURLWithPath: try value(flag))
            case "--app": options.app = true
            case "--app-bundle": options.appBundle = URL(fileURLWithPath: try value(flag))
            case "--day": options.day = true
            case "--day-step": options.dayStep = try number(flag, 5...720)
            case "--twilight-step": options.twilightStep = try number(flag, 1...60)
            case "--cost": options.cost = true
            case "--cost-seconds": options.costSeconds = try number(flag, 1...60)
            case "--solar": options.solarSource = URL(fileURLWithPath: (try value(flag) as NSString).expandingTildeInPath)
            case "--solar-copy": options.solarCopy = URL(fileURLWithPath: (try value(flag) as NSString).expandingTildeInPath)
            case "--swiftshader": options.gpu = false
            default:
                if flag.hasPrefix("--") {
                    rest.append(flag)
                    // A moment flag with a value takes it along; the moment's reader says what it does not know.
                    if !["--light"].contains(flag), i + 1 < arguments.count, !arguments[i + 1].hasPrefix("--") {
                        i += 1
                        rest.append(arguments[i])
                    }
                } else if scene == nil {
                    scene = URL(fileURLWithPath: flag)
                } else {
                    throw CompareError("one scene only, not \(flag) as well")
                }
            }
            i += 1
        }
        guard let out else { throw CompareError("--out is missing") }
        options.out = out
        if let scene { options.scene = scene }
        options.moment = try CompareMoment.parse(rest)
        if options.app {
            _ = try options.moment.appEnvironment()
            if options.frames > 0 { throw CompareError("--app with --frames: the app's own clock cannot be stepped frame by frame") }
        }
        return options
    }

    static func rect(_ text: String, flag: String) throws -> PointRect {
        let parts = text.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 4, let x = parts[0], let y = parts[1], let w = parts[2], let h = parts[3], w > 0, h > 0 else {
            throw CompareError("\(flag): \(text) is not x,y,w,h in points like 1300,560,120,90")
        }
        return PointRect(x: x, y: y, w: w, h: h)
    }
}

/// One side's frame at device pixels and in CIELAB.
struct Side {
    var raster: Raster
    var lab: LabImage
    init(_ raster: Raster) {
        self.raster = raster
        lab = LabImage(raster)
    }
}

/// `cozydev-theme compare`: one moment of Lighthouse in cozydev and of fyr in solar-clawd, side by side, cropped, differenced,
/// measured and put on one page.
public enum Compare {
    public typealias Log = (String) -> Void

    /// The whole run; returns the report it wrote.
    @discardableResult
    public static func run(_ options: CompareOptions, log: Log = { print($0) }) throws -> CompareReport {
        let out = options.out
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let file = try Shot.sceneFile(options.scene)
        let doc = try Shot.doc(file)
        log("compare: solar-clawd's preview from a scratch copy at \(options.solarCopy.path)")
        let solar = try SolarPreview(source: options.solarSource, copy: options.solarCopy, gpu: options.gpu)
        var moment = options.moment
        if let tenth = doc.tenthScript, let steps = doc.scripts[tenth]?.steps {
            let total = steps.reduce(0) { $0 + ($1.seconds.isFinite ? max(0, $1.seconds) : 0) }
            if total > 0 { moment.catchSeconds = total }
        }
        var notes: [String] = []
        var commands: [String] = []

        // With --app, the cozydev side is the app's stage, and both renderers draw at its size.
        var app: AppWindowShot?
        if options.app {
            if moment.time < 3 {
                notes.append("--app: the app is shot after 3 s at the least, so the scene time is 3 s, not \(CompareMoment.number(moment.time))")
                moment.time = 3
            }
            switch CompareApp.shoot(moment: moment, scene: file, bundle: options.appBundle, into: out) {
            case .success(let frame):
                app = frame
                moment = moment.sized(frame.stageWidth, frame.stageHeight)
                commands.append(frame.commandLine)
                notes.append("app: the window's stage is \(frame.stageWidth) × \(frame.stageHeight) pt; both renderers draw at that size")
                notes.append("app: the app's scene clock starts with its window, a fraction of a second after launch, so its clouds may stand a point or two short of the shot's")
            case .failure(let error):
                notes.append("app: skipped: \(error.message)")
                log("compare: --app skipped: \(error.message)")
            }
        }

        // The two stills.
        log("compare: cozydev's shot")
        let options0 = try moment.shotOptions()
        var cozydev = try cozydevFrame(file: file, moment: moment)
        commands.insert("cozydev-theme shot \(options.scene.path) --out cozydev.png " + moment.cozydevArguments().map(SolarPreview.quoted).joined(separator: " "), at: 0)
        var offline: Raster?
        if let app {
            offline = cozydev
            cozydev = app.stage
            try offline!.write(out.appendingPathComponent("cozydev-offline.png"))
        }
        try cozydev.write(out.appendingPathComponent("cozydev.png"))
        log("compare: solar-clawd's frame")
        let solarRender = try solar.render(moment.solarArguments(), name: "still")
        commands.append(solar.commandLine(moment.solarArguments(), name: "still"))
        let solarRaster = try Raster.load(solarRender.png)
        try solarRaster.write(out.appendingPathComponent("solar.png"))
        let terminal = try solar.render(moment.solarArguments() + ["--passthrough"], name: "terminal")
        let terminalRaster = try Raster.load(terminal.png)
        try terminalRaster.write(out.appendingPathComponent("solar-terminal.png"))
        guard solarRaster.width == cozydev.width, solarRaster.height == cozydev.height else {
            throw CompareError("the frames differ in size: cozydev \(cozydev.width) × \(cozydev.height), solar-clawd \(solarRaster.width) × \(solarRaster.height)")
        }
        let mask = standIn(terminalRaster)
        let renderer = solarRender.output.split(separator: "\n").first { $0.hasPrefix("renderer:") }
            .map { String($0.dropFirst("renderer:".count)).trimmingCharacters(in: .whitespaces) } ?? "unknown"

        // Where everything stands.
        var layout = CompareLayout(width: moment.width, height: moment.height, scale: moment.scale, doc: doc)
        layout.setPalettes(doc, elevation: Astro.sun(at: options0.at, place: options0.place).elevation)
        try placeBodies(&layout, file: file, options: options0, solarRender: solarRender)
        let cz = Side(cozydev), sol = Side(solarRaster)
        let pick = findCloud(cz, sol, layout: layout, mask: mask)
        let cloud = pick?.region
        if let pick, !pick.same {
            notes.append("cloud: the two frames hold different clouds here (each side's sky unit spreads them differently), so each side's largest single cloud is measured")
        }

        // Whole frames.
        try CompareImages.panels([("cozydev Lighthouse", cozydev), ("solar-clawd fyr", solarRaster)])
            .write(out.appendingPathComponent("side-by-side.png"))
        let whole = CompareImages.heat(cz.lab, sol.lab, mask: mask)
        try whole.0.write(out.appendingPathComponent("diff.png"))
        try CompareImages.apng([labelled("cozydev", cozydev), labelled("solar-clawd", solarRaster)], fps: 1.5,
                               to: out.appendingPathComponent("flicker.png"))

        // The parts.
        var regions: [String: PointRect] = [:]
        for part in ComparePart.allCases {
            if let r = part.region(layout, cloud: cloud) { regions[part.rawValue] = r }
        }
        for (n, crop) in options.crops.enumerated() { regions["crop-\(n + 1)"] = crop }
        let baseline = try options.baseline.map { try loadBaseline($0, moment: moment, notes: &notes) }
        for (name, region) in regions.sorted(by: { $0.key < $1.key }) {
            if let note = try writeCrop(name: name, region: region, cz: cz, sol: sol, mask: mask, scale: moment.scale, out: out, baseline: options.baseline) {
                notes.append(note)
            }
        }

        // Measurements.
        log("compare: measuring")
        var measurer = PartMeasurer(cozydev: cozydev, solar: solarRaster, cozydevLab: cz.lab, solarLab: sol.lab, mask: mask, layout: layout)
        // With the lantern lit, both sides again unlit, so the beam is what the light changed.
        measurer.time = moment.time
        if moment.signals.contains(where: { ["asking", "done", "urgent"].contains($0) }) {
            var dark = moment
            dark.signals.removeAll { ["asking", "done", "urgent"].contains($0) }
            if app == nil {
                let a = try cozydevFrame(file: file, moment: dark)
                let b = try Raster.load(try solar.render(dark.solarArguments(), name: "unlit").png)
                measurer.unlit = (a, b)
                commands.append("unlit, for the beam: the same with --signals \(dark.signals.joined(separator: ",")) and the preview's flags without --waiting")
            } else {
                notes.append("beam: not measured with --app, which has no unlit frame of its own")
            }
        }
        var rows = measurer.rows(clouds: pick)
        rows.append(MeasureRow("frame", "mean ΔE over the frame", "ΔE", cozydev: whole.mean, solar: nil, tolerance: 3, isDeltaE: true))
        rows.append(MeasureRow("frame", "share of pixels over ΔE 10", "%", cozydev: whole.over10 * 100, solar: 0, tolerance: 5))
        for (n, crop) in options.crops.enumerated() {
            let a = crop.pixels(moment.scale)
            rows.append(measurer.colourRow("crop-\(n + 1)", "colour", a, a))
            let pc = Measure.pitch(cz.lab, area: a, mask: mask), ps = Measure.pitch(sol.lab, area: a, mask: mask)
            rows.append(MeasureRow("crop-\(n + 1)", "screen pitch", "pt", cozydev: pc.map { $0.pixels / Double(moment.scale) },
                                   solar: ps.map { $0.pixels / Double(moment.scale) }, tolerance: 0.25))
        }

        // Motion.
        var motionFile: String?
        if options.frames > 0 {
            log("compare: \(options.frames) frames at \(CompareMoment.number(options.fps)) fps")
            let (file, motionRows) = try runMotion(options, moment: moment, sceneFile: file, solar: solar, layout: layout, pick: pick, mask: mask)
            motionFile = file
            rows += motionRows
            commands.append("frames: the same commands with --time \(CompareMoment.number(moment.time)) + k / \(CompareMoment.number(options.fps)), k = 0…\(options.frames - 1)"
                + (moment.scene == nil ? "" : ", the scene's age moving with it"))
        }

        // The app beside the offline shot.
        var appDiff: AppDiff?
        if let app, let offline {
            appDiff = try CompareApp.differences(app: app.stage, offline: offline, layout: layout, cloud: cloud, out: out)
        }

        // The day.
        var day: [String] = []
        if options.day {
            log("compare: the day, every \(CompareMoment.number(options.dayStep)) min, and the dusk every \(CompareMoment.number(options.twilightStep)) min")
            day = try CompareDay.run(moment: moment, sceneFile: file, solar: solar, dayStep: options.dayStep,
                                     twilightStep: options.twilightStep, out: out)
        }

        // The price.
        var cost: [String]?
        if options.cost {
            log("compare: cozydev's cost, \(CompareMoment.number(options.costSeconds)) s")
            let report = try Cost.measure(scene: file, options: options0, seconds: options.costSeconds)
            cost = costLines(report, seconds: options.costSeconds)
        }

        if let baseline {
            for i in rows.indices {
                rows[i].before = baseline.rows.first { $0.part == rows[i].part && $0.name == rows[i].name }?.cozydev
            }
        }
        var report = CompareReport(
            moment: moment, layout: layout, solarCommit: solar.commit + (solar.isDirty ? " (with uncommitted changes)" : ""),
            solarCopy: solar.copy.path, renderer: renderer, rows: rows,
            mechanisms: ComparePart.allCases.map { Mechanisms.of($0, layout, moment: moment) },
            regions: regions, commands: commands, notes: notes, maskedPixels: mask.count, appDiff: appDiff, cost: cost,
            motion: motionFile, day: day, baseline: options.baseline?.path)
        report.cloud = pick
        try report.write(to: out)
        log("compare: wrote \(out.appendingPathComponent("index.html").path)")
        return report
    }

    /// cozydev's frame at the moment, at the moment's scale.
    static func cozydevFrame(file: URL, moment: CompareMoment) throws -> Raster {
        let image = try Raster(try Shot.picture(file: file, options: try moment.shotOptions()))
        return moment.scale == 1 ? image.sampled(2) : image
    }

    /// solar-clawd's stand-in terminal, where it is not its background (#282c34), grown by 3 px for the shade the
    /// sky takes round text (main.ts:181-211, a radius of at most 1.75 px).
    static func standIn(_ terminal: Raster) -> PixelMask {
        var mask = PixelMask(width: terminal.width, height: terminal.height)
        let background = SIMD3<Double>(0x28, 0x2c, 0x34)
        for y in 0..<terminal.height {
            for x in 0..<terminal.width {
                let d = terminal[x, y] - background
                if max(abs(d.x), abs(d.y), abs(d.z)) > 6 { mask[x, y] = true }
            }
        }
        return mask.dilated(3)
    }

    static func labelled(_ title: String, _ image: Raster) -> Raster { CompareImages.panels([(title, image)]) }

    /// The sun's and the moon's places: cozydev's from its engine's layer boxes at the moment, solar-clawd's sun
    /// from the progress its preview printed.
    static func placeBodies(_ layout: inout CompareLayout, file: URL, options: ShotOptions, solarRender: SolarPreview.Render) throws {
        try Shot.withRenderer { renderer in
            let run = try ShotRun(file: file, options: options, renderer: renderer)
            let frame = run.frame(at: options.seconds)
            for (index, spec) in run.scene.doc.layers.enumerated() where spec.kind == .sun || spec.kind == .moon {
                guard let box = run.scene.box(layer: index, frame: frame) else { continue }
                let reach = Double(box.x1 - box.x0) / 2
                let centre = SIMD2(Double(box.x0 + box.x1) / 2, Double(box.y0) + reach)
                if spec.kind == .sun {
                    layout.sun = centre
                    layout.sunReach = reach
                } else {
                    layout.moon = centre
                    layout.moonReach = reach
                }
            }
        }
        if let progress = solarRender.progress, solarRender.isDay == true {
            let W = layout.width, H = layout.height
            layout.solarSun = SIMD2(W * (0.56 + 0.39 * progress), H * (0.62 - 0.5 * sin(progress * .pi)))
        }
    }

    /// The cloud to look at: in cozydev's frame the largest blob, not touching the window's edge, no wider than a single cloud gets (six base sizes:
    /// a cumulus of six puffs at the largest size is about 4.4 sizes, 5.7 base sizes), the sun's glow, the moon and
    /// the lighthouse left out; in solar-clawd's frame the single cloud that overlaps it most, or else its own
    /// largest. The region holds both.
    static func findCloud(_ cz: Side, _ sol: Side, layout: CompareLayout, mask: PixelMask) -> CloudPick? {
        let k = Double(layout.scale)
        var leftOut = mask
        func hide(_ r: PointRect) {
            let p = r.pixels(layout.scale).clipped(leftOut.width, leftOut.height)
            for y in p.y..<p.maxY { for x in p.x..<p.maxX { leftOut[x, y] = true } }
        }
        for (centre, reach) in [(layout.sun, layout.sunReach), (layout.solarSun, layout.sunReach), (layout.moon, layout.moonReach)] {
            if let c = centre {
                let r = (reach ?? 110) + 6
                hide(PointRect(x: c.x - r, y: c.y - r, w: 2 * r, h: 2 * r))
            }
        }
        if let top = ComparePart.lighthouseTop.region(layout, cloud: nil) { hide(top.grown(20)) }
        let area = PointRect(x0: 0, y0: 0, x1: layout.width, y1: min(layout.horizonY, layout.solarFoot) - 0.05 * layout.height)
            .pixels(layout.scale)
        func single(_ side: Side, unit: Double) -> [Measure.Blob] {
            let widest = 6 * 3.2 * unit * k, least = 1.2 * unit * k
            // A cloud cut by the window's edge would be measured as smaller than it is: only whole ones count.
            return Measure.blobs(side.lab, area: area, join: 2, mask: leftOut)
                .filter { Double($0.box.w) <= widest && Double($0.box.w) >= least && Double($0.box.h) >= least / 3 }
                .filter { $0.box.x > 0 && $0.box.y > 0 && $0.box.maxX < side.lab.width && $0.box.maxY < area.maxY }
        }
        let ours = single(cz, unit: layout.unit).first
        let theirsAll = single(sol, unit: layout.solarUnit)
        func overlap(_ a: PixelRect, _ b: PixelRect) -> Int {
            max(0, min(a.maxX, b.maxX) - max(a.x, b.x)) * max(0, min(a.maxY, b.maxY) - max(a.y, b.y))
        }
        var theirs: PixelRect?
        var same = false
        if let ours, let best = theirsAll.max(by: { overlap($0.box, ours.box) < overlap($1.box, ours.box) }), overlap(best.box, ours.box) > 0 {
            theirs = best.box
            same = true
        } else {
            theirs = theirsAll.first?.box
        }
        guard let box = same ? ours.map({ $0.box.union(theirs!) }) : (ours?.box ?? theirs) else { return nil }
        let region = PointRect(x: Double(box.x) / k, y: Double(box.y) / k, w: Double(box.w) / k, h: Double(box.h) / k)
        return CloudPick(region: region, cozydev: ours?.box, solar: theirs, same: same)
    }

    /// A part's crops at its zoom: cozydev, solar-clawd and their ΔE, each alone and side by side, a flicker
    /// between the two and, against a baseline, its before beside them.
    /// Returns a note when a baseline's crop could not be set beside this one.
    @discardableResult
    static func writeCrop(name: String, region: PointRect, cz: Side, sol: Side, mask: PixelMask, scale: Int, out: URL, baseline: URL?) throws -> String? {
        let p = region.pixels(scale).clipped(cz.raster.width, cz.raster.height)
        guard !p.isEmpty else { return nil }
        let zoom = ComparePart(rawValue: name)?.zoom(p) ?? max(1, min(4, 1600 / max(p.w, 1)))
        let dir = out.appendingPathComponent("crops")
        let a = cz.raster.cropped(p).magnified(zoom), b = sol.raster.cropped(p).magnified(zoom)
        let heat = CompareImages.heat(LabImage(cz.raster.cropped(p)), LabImage(sol.raster.cropped(p)), mask: mask.cropped(p))
            .0.magnified(zoom)
        try a.write(dir.appendingPathComponent("\(name)-cozydev.png"))
        try b.write(dir.appendingPathComponent("\(name)-solar.png"))
        try heat.write(dir.appendingPathComponent("\(name)-diff.png"))
        var panels = [("cozydev \(zoom)×", a), ("solar-clawd \(zoom)×", b), ("ΔE 0–20", heat)]
        var note: String?
        if let baseline {
            let before = try? Raster.load(baseline.appendingPathComponent("crops/\(name)-cozydev.png"))
            if let before, before.width == a.width, before.height == a.height {
                panels = [("before (baseline) \(zoom)×", before), ("after (cozydev) \(zoom)×", a), ("solar-clawd \(zoom)×", b)]
            } else {
                note = before == nil
                    ? "baseline: no crops/\(name)-cozydev.png there, so crops/\(name).png shows cozydev | solar-clawd | ΔE"
                    : "baseline: crops/\(name)-cozydev.png there is \(before!.width) × \(before!.height) px, this one \(a.width) × \(a.height), so crops/\(name).png shows cozydev | solar-clawd | ΔE"
            }
        }
        let vertical = a.width > 2 * a.height
        try CompareImages.panels(panels, vertical: vertical).write(dir.appendingPathComponent("\(name).png"))
        try CompareImages.apng([labelled("cozydev", a), labelled("solar-clawd", b)], fps: 1.5,
                               to: dir.appendingPathComponent("\(name)-flicker.png"))
        return note
    }

    static func loadBaseline(_ dir: URL, moment: CompareMoment, notes: inout [String]) throws -> CompareReport {
        let file = dir.appendingPathComponent("measurements.json")
        guard let data = try? Data(contentsOf: file) else { throw CompareError("--baseline: no \(file.path)") }
        let report = try JSONDecoder().decode(CompareReport.self, from: data)
        if report.moment != moment {
            notes.append("baseline: its moment differs from this one (\(report.moment.cozydevArguments().joined(separator: " "))), so before and after are not the same picture")
        }
        return report
    }

    static func costLines(_ report: CostReport, seconds: Double) -> [String] {
        var lines: [String] = []
        for run in [report.run] + (report.coarseRun.map { [$0] } ?? []) {
            let live = run.live
            lines.append(String(
                format: "%@: %.1f ms/s live with 0.45 ms a tick (%d frames in %.0f s), median frame %.3f ms, longest %.2f ms, worst second %.1f ms/s%@",
                run.coarse ? "2-pt grid" : "1-pt grid", live.msPerSecond, live.frames, live.seconds, live.medianFrameMs, live.maxFrameMs,
                live.worstSecondMs, run.firstStep.map { String(format: "; the guard would step after %.0f s", $0) } ?? "; the guard holds"))
            let top = run.layers.sorted { $0.msPerSecond > $1.msPerSecond }.prefix(5)
            lines.append("  dearest layers: " + top.map { String(format: "%@ %.3f ms × %.1f/s", $0.name, $0.msPerDraw, $0.draws) }.joined(separator: ", ")
                + String(format: "; compose %.3f ms × %.1f/s", run.compose.msPerDraw, run.compose.draws))
        }
        lines.append("one short run of \(CompareMoment.number(seconds)) s on this Mac (`cozydev-theme cost` measures longer); a look change shows here what it costs")
        return lines
    }
}
