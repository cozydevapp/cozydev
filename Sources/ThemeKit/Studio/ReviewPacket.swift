import CozyCore
import Foundation

/// A packet for a reviewer agent: for each moment what it should read as, what it forces, what its expectations and
/// the measures found and its pictures, in `review.json` and in `PACKET.md`, which starts with `instructions` and the
/// theme's checklist. With a scene to set it against, each moment's two whole frames side by side in both orders,
/// and one moment's first scene beside itself; only `review.json` says which that is.
public enum ReviewPacket {
    public static let instructions = """
        Describe each picture before you judge it: what is in it, where the man is and what he does.
        Then hold it against its reads-as lines and say for each line whether it holds.
        A fault the measures found is listed with its picture: say what you see there.
        Where two variants are shown, they are shown twice, left and right swapped. Judge each showing on its own.
        One pair shows the same variant twice. If you find a difference there, say so.
        Say "I cannot tell" where you cannot.
        """

    /// Where the checklist lies in a repository.
    static let checklistPath = ".claude/skills/cozydev-theme/checklist.md"

    struct Entry: Encodable {
        var name: String
        var origin: Moments.Origin
        var about: String?
        /// Why the moment waits for the task that rewrites it, when it does.
        var pending: String?
        var reads: [String]
        var forced: [String]
        var expectations: [ExpectationResult]
        /// The steps whose `when` did not hold within their wait.
        var gaveUp: [Int]
        var measures: MotionReport
        /// What a picture could not be made of, and why: a watch in which he was never in the frame.
        var notes: [String]
        var pictures: [Picture]
    }

    struct Pair: Encodable {
        var moment: String
        /// "theme" or "against": which scene is on the left, and which on the right.
        var left: String
        var right: String
        /// The first scene beside itself.
        var control: Bool
        var picture: Picture
    }

    struct Packet: Encodable {
        var theme: String
        var against: String?
        var moments: [Entry]
        var pairs: [Pair]
    }

    /// Writes review.json, PACKET.md and the pictures; `against` adds the pairs of a comparison. Takes the
    /// renderer's hold itself. The contact table draws each tick of the run (a long run is slow in a debug build);
    /// `contact: false` leaves it out, for a test that is about something else.
    public static func make(
        theme: URL, moments names: [String], against: URL?, size: String? = nil, out: URL, values: [String: String] = [:],
        contact: Bool = true, runs: Bool = false
    ) throws -> URL {
        var scenes: [Origin.Scene] = []
        return try make(
            theme: theme, moments: names, against: against, size: size, out: out, values: values, contact: contact,
            runs: runs, scenes: &scenes)
    }

    /// `make`, with what the bakes of the theme and of `against` did in `scenes`, for the command's origin.
    static func make(
        theme: URL, moments names: [String], against: URL?, size: String?, out: URL, values: [String: String],
        contact: Bool, runs: Bool, scenes: inout [Origin.Scene]
    ) throws -> URL {
        // A folder of anything but an earlier packet is refused before anything runs; an earlier packet's pictures
        // go as a whole.
        try Studio.prepare(out: out, subfolders: ["moments", "pairs"], command: "review")
        let (themeFolder, file, baked) = try Studio.theme(theme, values: values)
        scenes.append(baked)
        guard !names.isEmpty else { throw StudioError("a packet needs at least one moment") }
        let doc = try Shot.doc(file)
        let moments = try Moments.resolve(names, theme: themeFolder, doc: doc)
        for moment in moments { try Studio.refuseAgents(moment) }
        let againstFile = try against.map { url -> URL in
            let (_, file, baked) = try Studio.theme(url)
            scenes.append(baked)
            return file
        }
        let points = try Studio.window(size)

        var entries: [Entry] = []
        // Each moment's whole frame in both scenes, for the pairs.
        var frames: [(moment: ResolvedMoment, tick: Int, a: Raster, b: Raster)] = []
        for moment in moments {
            let folder = out.appendingPathComponent("moments").appendingPathComponent(moment.moment.name)
            let (expectations, gaveUp, measures) = try Shot.withRenderer { renderer -> ([ExpectationResult], [Int], MotionReport) in
                var checked: (results: [ExpectationResult], gaveUp: [Int]) = ([], [])
                if moment.origin == .theme, !(moment.moment.expect ?? []).isEmpty {
                    checked = try Expectations.check(moment.moment, file: file, size: points, renderer: renderer)
                }
                let report = try MotionMeasures.report(
                    moment: moment, file: file, size: points, options: MeasureOptions(contact: contact), renderer: renderer)
                return (checked.results, checked.gaveUp, report)
            }
            let seconds = Pictures.seconds(of: moment, time: nil)
            let (looked, frameA, tick) = try Shot.withRenderer { renderer -> ([Picture], Raster?, Int) in
                let run = try StudioRun(file: file, source: moment.source, size: points, renderer: renderer)
                try run.advance(to: seconds)
                let pictures = try Pictures.look(run: run, moment: moment.moment, zoom: nil, map: false, out: folder)
                return (pictures, againstFile == nil ? nil : try run.frame(), run.ticks.last?.tick ?? 0)
            }
            var pictures = looked
            var notes: [String] = []
            // A sheet over each watch, each from a run of its own (a clip refuses a run past its first tick); the
            // clip's other pictures are not the packet's. A watch in which he is never in the frame has no sheet.
            for (n, watch) in moment.moment.allWatches.enumerated() {
                let clips = folder.appendingPathComponent("watch-\(n + 1)")
                do {
                    let made = try Shot.withRenderer { renderer -> [Picture] in
                        let run = try StudioRun(file: file, source: moment.source, size: points, renderer: renderer)
                        return try Pictures.clip(
                            run: run, moment: moment.moment, from: watch.from, to: watch.to, every: nil,
                            region: watch.regions?.first ?? .man, around: nil,
                            // The packet keeps the sheets alone: no moving picture is encoded only to be removed
                            // at once. (The slice is still made and removed.)
                            limits: .sheetsOnly, out: clips)
                    }
                    for picture in made where picture.kind != "sheet" {
                        try? FileManager.default.removeItem(atPath: picture.path)
                    }
                    pictures += made.filter { $0.kind == "sheet" }
                } catch let error as PicturesError {
                    notes.append("watch \(n + 1) has no sheet: \(error.message)")
                }
            }
            // The man's drawings of each pose the run showed, the walk and his standing aside.
            var shown: [String] = []
            for stop in measures.poses where !["stand", "walk"].contains(stop.pose) && Printable.name(stop.pose) == stop.pose {
                if !shown.contains(stop.pose) { shown.append(stop.pose) }
            }
            for pose in shown {
                guard let sheet = try ManBoard.sheet(pose: pose) else { continue }
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let path = folder.appendingPathComponent("board-\(pose).png")
                try sheet.write(path)
                pictures.append(Picture(
                    path: path.path, kind: "board", moment: moment.moment.name, ticks: [], hiddenTicks: [], rect: nil,
                    scale: ManBoard.sheetScale, staged: false,
                    line: "\(Printable.name(pose)) · his drawings of it, in day colours · scale \(ManBoard.sheetScale)"))
            }
            // Each sibling's whole frame at the second this moment's watch ends.
            if !(moment.moment.siblings ?? []).isEmpty {
                for sibling in try Moments.resolve(moment.moment.siblings ?? [], theme: themeFolder, doc: doc) {
                    try Studio.refuseAgents(sibling)
                    let frame = try Shot.withRenderer { renderer -> (Raster, Int) in
                        let run = try StudioRun(file: file, source: sibling.source, size: points, renderer: renderer)
                        try run.advance(to: seconds)
                        return (try run.frame(), run.ticks.last?.tick ?? 0)
                    }
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let path = folder.appendingPathComponent("sibling-\(sibling.moment.name).png")
                    try frame.0.write(path)
                    let whole = PixelRect(x: 0, y: 0, w: frame.0.width, h: frame.0.height)
                    pictures.append(Picture(
                        path: path.path, kind: "sibling", moment: sibling.moment.name, ticks: [frame.1], hiddenTicks: [],
                        rect: nil, scale: 1, staged: sibling.moment.start != nil,
                        line: Pictures.line(sibling.moment, ticks: [frame.1], rect: whole, scale: 1)
                            + " · the whole frame of \(Printable.name(moment.moment.name))'s sibling"))
                }
            }
            if let againstFile, let frameA {
                let frameB = try Shot.withRenderer { renderer -> Raster in
                    let run = try StudioRun(file: againstFile, source: moment.source, size: points, renderer: renderer)
                    try run.advance(to: seconds)
                    return try run.frame()
                }
                frames.append((moment, tick, frameA, frameB))
            }
            entries.append(Entry(
                name: moment.moment.name, origin: moment.origin, about: moment.moment.about,
                pending: moment.origin == .theme ? Moments.waits(moment.moment) : nil,
                reads: moment.moment.reads ?? [], forced: Page.forced(moment), expectations: expectations,
                gaveUp: gaveUp, measures: measures, notes: notes, pictures: pictures))
        }

        // The pairs: each moment's in both orders and one moment's first scene twice, in an order that says nothing.
        var pairs: [Pair] = []
        if !frames.isEmpty {
            let pairsFolder = out.appendingPathComponent("pairs")
            try FileManager.default.createDirectory(at: pairsFolder, withIntermediateDirectories: true)
            var planned: [(k: Int, left: String, right: String)] = []
            for k in frames.indices { planned += [(k, "theme", "against"), (k, "against", "theme")] }
            planned.append((Int.random(in: frames.indices), "theme", "theme"))
            planned.shuffle()
            for (n, plan) in planned.enumerated() {
                let shown = frames[plan.k]
                let left = plan.left == "theme" ? shown.a : shown.b
                let right = plan.right == "theme" ? shown.a : shown.b
                let (picture, scale, across) = try sideBySide(left, right)
                let name = "pair-\(n + 1).png"
                let path = pairsFolder.appendingPathComponent(name)
                try picture.write(path)
                let whole = PixelRect(x: 0, y: 0, w: left.width, h: left.height)
                let line = Pictures.line(shown.moment.moment, ticks: [shown.tick], rect: whole, scale: scale)
                    + (across ? " · two whole frames, left and right" : " · two whole frames, above and below")
                pairs.append(Pair(
                    moment: shown.moment.moment.name, left: plan.left, right: plan.right,
                    control: plan.left == plan.right,
                    picture: Picture(
                        path: path.path, kind: "pair", moment: shown.moment.moment.name, ticks: [shown.tick],
                        hiddenTicks: [], rect: nil, scale: scale, staged: shown.moment.moment.start != nil, line: line)))
            }
        }

        let packet = Packet(theme: theme.path, against: against?.path, moments: entries, pairs: pairs)
        try Data(try Studio.json(packet).utf8).write(to: out.appendingPathComponent("review.json"), options: .atomic)
        try Data(markdown(packet, theme: themeFolder, out: out, runs: runs).utf8).write(
            to: out.appendingPathComponent("PACKET.md"), options: .atomic)
        return out
    }

    /// Two whole frames of one size as `SceneDiff.pair` lays them: side by side when they fit a picture's longest
    /// side, else one above the other.
    static func sideBySide(_ a: Raster, _ b: Raster) throws -> (picture: Raster, scale: Int, across: Bool) {
        try SceneDiff.pair(a, b, rect: PixelRect(x: 0, y: 0, w: a.width, h: a.height))
    }

    /// The most of the checklist a packet carries.
    static let mostChecklistBytes = 64 * 1024

    /// The checklist of the tool at `home`: a bundle's is its own skill's, which no theme can reach; a checkout's is
    /// found up from the running executable (below). Nil when there is none or it is over `mostChecklistBytes`.
    static func checklist(theme: URL, home: ToolHome = .current) -> String? {
        guard let skill = home.skill else {
            return checklist(theme: theme, start: Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0]))
        }
        guard let data = try? Data(contentsOf: skill.appendingPathComponent("checklist.md")) else { return nil }
        return data.count <= mostChecklistBytes ? String(decoding: data, as: UTF8.self) : nil
    }

    /// The tool's own checklist: the first folder up from the tool's executable (`start`) that holds one, never the
    /// theme's folder or one inside it. A theme is the thing reviewed, so text it carries must not reach the top of
    /// PACKET.md as the reviewer's instructions. Nil when none is found or it is over `mostChecklistBytes`.
    static func checklist(theme: URL, start: URL) -> String? {
        func components(_ url: URL) -> [String] { url.standardizedFileURL.resolvingSymlinksInPath().pathComponents }
        let themed = components(theme)
        // Up through the path's own components: past the root, a URL's parent is "/..", never the root again.
        var up = components(start.deletingLastPathComponent())
        while !up.isEmpty {
            defer { up.removeLast() }
            if up.count >= themed.count, Array(up.prefix(themed.count)) == themed { continue }
            let candidate = URL(fileURLWithPath: NSString.path(withComponents: up)).appendingPathComponent(checklistPath)
            guard let data = try? Data(contentsOf: candidate) else { continue }
            return data.count <= mostChecklistBytes ? String(decoding: data, as: UTF8.self) : nil
        }
        return nil
    }

    /// PACKET.md: the instructions, the checklist, a section a moment and the pairs, every path from the packet's
    /// folder. Free text from the theme is quoted.
    /// The runs table is in PACKET.md only when asked for: in the eye trial (studio pass 2) judges given it found none
    /// of three motion faults, and judges given the sheets two. review.json carries it either way.
    static func markdown(_ packet: Packet, theme: URL, out: URL, runs: Bool = false) -> String {
        func relative(_ path: String) -> String {
            path.hasPrefix(out.path + "/") ? String(path.dropFirst(out.path.count + 1)) : path
        }
        var lines = [instructions, ""]
        lines.append("## The checklist")
        lines.append("")
        if let text = checklist(theme: theme) {
            lines.append(text.trimmingCharacters(in: .whitespacesAndNewlines))
        } else {
            lines.append(
                "(The checklist, \(checklistPath), is not in the tool's repository or is over "
                    + "\(mostChecklistBytes / 1024) kB, so it is left out.)")
        }
        for entry in packet.moments {
            lines += ["", "## \(Printable.name(entry.name))", ""]
            if let about = entry.about { lines.append("About: \(Printable.quoted(about))") }
            if let pending = entry.pending { lines.append("Waits: \(Printable.quoted(pending))") }
            lines.append("Forced: " + entry.forced.map(Printable.quoted).joined(separator: ", "))
            lines.append("")
            lines.append("Reads as:")
            lines += entry.reads.isEmpty ? ["- (no lines)"] : entry.reads.map { "- \(Printable.quoted($0))" }
            if !entry.expectations.isEmpty {
                lines += ["", "Expectations:"]
                lines += entry.expectations.map { "- \($0.verdict): \($0.detail)" }
            }
            if !entry.gaveUp.isEmpty {
                lines.append("Steps that waited in vain: " + entry.gaveUp.map(String.init).joined(separator: ", "))
            }
            lines += ["", "What the measures found:"]
            if entry.measures.findings.isEmpty { lines.append("- nothing") }
            for finding in entry.measures.findings {
                let at = finding.seconds.map { " at \(Check.seconds($0)) s" } ?? ""
                let picture = picture(for: finding, in: entry.pictures).map { " (see \(relative($0.path)))" } ?? ""
                lines.append(
                    "- \(finding.severity) \(finding.kind) \(MotionMeasures.printable(subject: finding.subject))\(at): "
                        + "\(finding.detail)\(picture)")
            }
            if runs, !entry.measures.runs.isEmpty { lines += [""] + entry.measures.runLines() }
            if let contact = entry.measures.contact { lines += [""] + contact.lines() }
            lines += ["", "Pictures:"]
            lines += entry.notes.map { "- (\($0))" }
            lines += entry.pictures.map { picture in
                // A sheet's ticks where he was out of sight or outside the frame, so nobody reads a gap as a fault.
                let left = picture.kind == "sheet" && !picture.hiddenTicks.isEmpty
                    ? " · hidden or outside the frame, left out: ticks " + ticks(picture.hiddenTicks) : ""
                return "- \(relative(picture.path)): \(picture.line)\(left)"
            }
        }
        if !packet.pairs.isEmpty {
            lines += ["", "## Pairs", ""]
            lines += packet.pairs.map { "- \(relative($0.picture.path)): \($0.picture.line)" }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Ticks as runs: "642–700, 705".
    static func ticks(_ list: [Int]) -> String {
        var runs: [ClosedRange<Int>] = []
        for tick in list.sorted() {
            if let last = runs.last, tick <= last.upperBound + 1 {
                runs[runs.count - 1] = last.lowerBound...max(last.upperBound, tick)
            } else {
                runs.append(tick...tick)
            }
        }
        return runs.map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)–\($0.upperBound)" }.joined(separator: ", ")
    }

    /// The picture a finding is seen in: the sheet whose cells hold its tick, else the whole frame.
    static func picture(for finding: MotionFinding, in pictures: [Picture]) -> Picture? {
        if let tick = finding.tick, let sheet = pictures.first(where: { $0.kind == "sheet" && $0.ticks.contains(tick) }) {
            return sheet
        }
        return pictures.first { $0.kind == "whole" }
    }
}
