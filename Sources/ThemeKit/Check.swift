import CozyCore
import Foundation
import SceneEngine

/// How much a finding weighs: a fail keeps a theme out of review, a warn is for the reviewer's eye, an info is a note.
public enum Severity: String { case fail, warn, info }

/// One thing `cozydev-theme check` found: the rule, as the plan names it, and what it saw.
public struct Finding: Equatable {
    public var rule: String
    public var severity: Severity
    public var detail: String

    public init(rule: String, severity: Severity, detail: String) {
        self.rule = rule
        self.severity = severity
        self.detail = detail
    }
}

/// `cozydev-theme check`: the gate a theme passes before it is reviewed. The reader's errors (schema), the
/// motion rules (MotionChecks), the flash gate (FlashChecks), the alarm's (AlarmChecks), the readability rules (Contrast), the order of the
/// sky's layers (order), and a theme folder's own moments held to what they say (MomentChecks). The rules that read the doc alone run on any doc that decodes; the man's runs and the
/// renders only on a doc the reader takes whole, since the app would never draw any other. Renders are
/// `OffscreenRender`'s at 960 × 600 scene pixels [mitt], the default 960 × 600 pt window on the 1-pt grid, so the
/// rules see the window a person sees; the director runs on its own, without rendering, for M1 and A3.
public enum Check {
    /// DAY, as the contact sheet has it, and a date of it for the director's own runs.
    static let day = "2026-10-26T13:00"
    static let dayDate = ShotOptions.date(day, in: ShotOptions.stockholmZone)!

    /// The rules in the order they are told.
    static let order = ["schema", "budget", "moments", "lively", "M1", "M2", "M3", "M4", "M5", "M6", "M7", "M8", "F1", "A1", "A2", "A3", "L1", "R1", "R2", "R3"]

    /// Every finding for a scene file, or for a theme folder, which is baked first. Clean means no fail and no warn:
    /// A3 and R3 always add a note (info). A bake that fails throws its error, as `shot` does. With `values`, the
    /// folder's variant is baked and checked (`Studio.theme`). With `only`, the reader's errors and the rule `moments`
    /// alone, on those of the theme folder's own moments, and a note that the rest was passed over; a name that is not
    /// one of its own is refused before the bake. A scene file is judged as it lies, nothing baked and nothing written
    /// beside it; with `only` its moments are those of the folder it lies in, or of `moments`, a file as a theme's
    /// `moments.json` (as `diff --moments`), which a theme folder may be given too.
    public static func run(
        scene: URL, only: [String]? = nil, values: [String: String] = [:], moments: URL? = nil
    ) throws -> [Finding] {
        var origin: Origin?
        return try run(scene: scene, only: only, values: values, moments: moments, origin: &origin)
    }

    /// `run`, with whose engine checked and what the bake did in `origin`, set once the scene is baked.
    public static func run(
        scene: URL, only: [String]? = nil, values: [String: String] = [:], moments: URL? = nil, origin: inout Origin?
    ) throws -> [Finding] {
        // The one place a stranger's words leave a check: no rule words its own cleaning.
        try found(scene: scene, only: only, values: values, moments: moments, origin: &origin).map {
            Finding(rule: $0.rule, severity: $0.severity, detail: ThemeCatalog.cleaned($0.detail))
        }
    }

    private static func found(
        scene: URL, only: [String]?, values: [String: String], moments: URL?, origin: inout Origin?
    ) throws -> [Finding] {
        var others = 0
        var sceneIsFolder: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: scene.path, isDirectory: &sceneIsFolder)
        // The folder whose moments and references are meant: the theme's own, or a scene file's.
        let home = sceneIsFolder.boolValue ? scene : scene.deletingLastPathComponent()
        if let moments {
            guard only != nil else { throw StudioError("--moments goes with --moment: it says where the moments are read from") }
            try Studio.checkMomentsFile(moments)
        }
        if let only {
            let own = try (moments.map { try Moments.load(file: $0) } ?? Moments.load(theme: home)).map(\.name)
            let unknown = only.filter { !own.contains($0) }
            guard unknown.isEmpty else {
                throw StudioError(
                    "the theme has no moment of its own called \(unknown.map(Printable.name).joined(separator: ", "))"
                        + "; its own are \(own.isEmpty ? "none" : own.map(Printable.name).joined(separator: ", "))")
            }
            others = Set(own).subtracting(only).count
        }
        let (_, file, baked) = try Studio.theme(scene, values: values)
        origin = Origin(scenes: [baked])
        let data: Data
        do {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            data = try handle.read(upToCount: SceneDocReader.Caps.fileBytes + 1) ?? Data()
        } catch {
            return [Finding(rule: "schema", severity: .fail, detail: "the file cannot be read: \(error.localizedDescription)")]
        }
        let (decoded, errors) = SceneDocReader.readAll(data)
        var findings = errors.map { error in
            Finding(rule: "schema", severity: .fail, detail: "\(error.path.isEmpty ? "(the file)" : error.path): \(error.message)")
        }
        guard let doc = decoded else { return findings }
        if let only {
            guard errors.isEmpty else {
                findings.append(Finding(
                    rule: "schema", severity: .info, detail: "the reader refuses the doc, so no moment is run"))
                return sorted(findings)
            }
            findings += try Shot.withRenderer { renderer in
                try MomentChecks.findings(
                    theme: home, file: file, doc: doc, renderer: renderer, only: Set(only), moments: moments)
            }
            findings.append(Finding(
                rule: MomentChecks.rule, severity: .info,
                detail: "only \(only.map(Printable.name).joined(separator: ", ")) run: the check's other rules and "
                    + "\(others) other \(others == 1 ? "moment" : "moments") of the theme's were passed over"))
            return sorted(findings)
        }

        findings += MotionChecks.m1Teleports(doc: doc)
        findings += MotionChecks.m4(doc: doc)
        findings += MotionChecks.m5(doc: doc)
        // The doc-only rules loop over the doc's lists, which decoding holds to their caps; none loops over a
        // number of the doc's own except M8's sampled events, which wait for a doc the reader takes and are
        // capped even then.
        findings += MotionChecks.m7m8(doc: doc, sampled: errors.isEmpty)
        findings += skyOrder(doc: doc)
        findings += groundBehind(doc: doc)
        findings.append(liveliness(doc: doc))
        findings.append(budget(doc: doc, scene: data))
        if !errors.isEmpty {
            findings.append(Finding(
                rule: "schema", severity: .info,
                detail: "the reader refuses the doc, so the man is not run and nothing is drawn: M1's storm, M2, M3, M6, "
                    + "the flash gate (F1), the alarm's, the light's and the readability rules wait for a doc it takes"))
            return sorted(findings)
        }

        findings += MotionChecks.m1Storm(doc: doc)
        findings += FlashChecks.f1(doc: doc)
        findings += AlarmChecks.a3(doc: doc)
        findings += LightChecks.l1(doc: doc)
        // A theme folder's own moments, when it has them: run with the renderer the drawn rules hold.
        var isFolder: ObjCBool = false
        let hasMoments =
            FileManager.default.fileExists(atPath: scene.path, isDirectory: &isFolder) && isFolder.boolValue
            && FileManager.default.fileExists(atPath: scene.appendingPathComponent(Moments.fileName).path)
        findings += try Shot.withRenderer { renderer in
            var drawn = try MotionChecks.frames(file: file, doc: doc, renderer: renderer)
            drawn += try MotionChecks.m6(file: file, doc: doc, renderer: renderer)
            drawn += try AlarmChecks.a1(file: file, doc: doc, renderer: renderer)
            drawn += try AlarmChecks.a2(file: file, doc: doc, renderer: renderer)
            drawn += try Contrast.readability(file: file, doc: doc, renderer: renderer)
            drawn.append(try Contrast.starsByTheText(file: file, renderer: renderer))
            if hasMoments { drawn += try MomentChecks.findings(theme: scene, file: file, doc: doc, renderer: renderer) }
            return drawn
        }
        return sorted(findings)
    }

    /// Whether the findings keep a theme out of review: any fail. A warn is for the reviewer's eye.
    public static func fails(_ findings: [Finding]) -> Bool { findings.contains { $0.severity == .fail } }

    /// `check --json`: one object, the origin first as "origin" (as every command's JSON has it), then "findings", each
    /// with its rule, severity and detail in the order told.
    public static func json(_ findings: [Finding], origin: Origin) throws -> String {
        struct Line: Encodable { var rule: String, severity: String, detail: String }
        struct Answer: Encodable { var findings: [Line] }
        let lines = findings.map { Line(rule: $0.rule, severity: $0.severity.rawValue, detail: $0.detail) }
        return origin.merged(into: try Studio.json(Answer(findings: lines)))
    }

    /// By rule in `order`, the order found kept within a rule; rules outside it last.
    static func sorted(_ findings: [Finding]) -> [Finding] {
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($0.element, $0.offset) })
        return findings.enumerated().sorted { a, b in
            let ra = rank[a.element.rule] ?? order.count, rb = rank[b.element.rule] ?? order.count
            return ra != rb ? ra < rb : a.offset < b.offset
        }.map(\.element)
    }

    /// lively: the share of the time the theme's events are up and, beside it, the man's own activities' (schedules
    /// marked `activity`, ruling R47) and its quiet things' (schedules marked `quiet`), each against its own cap, and
    /// the three together, so a reviewer sees the whole of what comes and goes whatever the flags say. A storm's
    /// schedules are weather and in none. A note; the reader fails any share past its cap.
    static func liveliness(doc: SceneDoc) -> Finding {
        let calm = doc.schedules.filter {
            ($0.when.windAtLeast ?? 0) < SceneDocReader.Caps.stormWind || $0.activity || $0.quiet
        }
        let events = SkyEvents.liveliness(calm.filter { !$0.activity && !$0.quiet })
        let activities = SkyEvents.liveliness(calm.filter { $0.activity && !$0.quiet })
        let quiet = SkyEvents.liveliness(calm.filter(\.quiet))
        func percent(_ share: Double) -> String {
            String(format: "%.1f %%", locale: Locale(identifier: "en_US_POSIX"), share * 100)
        }
        return Finding(
            rule: "lively", severity: .info,
            detail: "events \(percent(events)) of \(Int((SceneDocReader.Caps.liveliness * 100).rounded())) %, the man's "
                + "activities \(percent(activities)) of \(Int((SceneDocReader.Caps.activities * 100).rounded())) %, "
                + "quiet things \(percent(quiet)) of \(Int((SceneDocReader.Caps.quiet * 100).rounded())) %, "
                + "\(percent(events + activities + quiet)) together")
    }

    /// budget: what the theme uses of each cap the reader counts, every one as "x of y" and, for a cap a container
    /// holds, whose it is, so a reviewer sees how near the edge it stands; then the three largest flipbooks' bytes in
    /// the file. A note. The shapes are the plates' and the frames' together, as the reader adds them up.
    static func budget(doc: SceneDoc, scene: Data) -> Finding {
        var parts = CapUses.of(doc, fileBytes: scene.count).map(\.text)
        let books = CapUses.largestBooks(in: scene)
        if !books.isEmpty {
            parts.append("largest flipbooks in the file: " + books.map { "\($0.name) \($0.bytes) bytes" }.joined(separator: ", "))
        }
        return Finding(rule: "budget", severity: .info, detail: parts.joined(separator: ", "))
    }

    /// order (Task 14): the sun, the moon and the stars mix over the aurora themselves (`beneath()`), so an aurora
    /// layer above one of them would be laid over it twice.
    static func skyOrder(doc: SceneDoc) -> [Finding] {
        var findings: [Finding] = []
        for (i, aurora) in doc.layers.enumerated() where aurora.kind == .aurora {
            for body in doc.layers[..<i] where [.sun, .moon, .stars].contains(body.kind) {
                findings.append(Finding(
                    rule: "order", severity: .warn,
                    detail: "the aurora layer \(aurora.name) lies above the \(body.kind.rawValue) layer \(body.name), "
                        + "which mixes over the aurora itself; put the aurora below it"))
            }
        }
        return findings
    }

    /// A ground place on an events layer behind the clouds is read and does nothing: the flag and the maypole are the
    /// front layer's (ruling R32). A note, so the theme moves it.
    static func groundBehind(doc: SceneDoc) -> [Finding] {
        doc.layers.compactMap { layer in
            guard layer.kind == .eventsBehind, case .events(let params)? = layer.params, let ground = params.ground else {
                return nil
            }
            return Finding(
                rule: "schema", severity: .info,
                detail: "layer \(layer.name) is behind the clouds, where no ground event is drawn; its ground "
                    + "\(ground) does nothing, the flag and the maypole stand at the eventsFront layer's")
        }
    }

    // MARK: Worlds for the director's own runs

    /// The world at a date with no weather given, as the app sees it with no feed, and no events.
    static func world(doc: SceneDoc, at date: Date) -> WorldSnapshot {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ShotOptions.stockholmZone
        var tracker = WorldTracker()
        var world = tracker.snapshot(WorldInputs(), at: date, calendar: calendar, themeSchedules: [])
        world.events = []
        world.iss = nil
        return world
    }

    /// A world in which the atoms hold, as far as the world decides them, from `base` with the wind given: day or
    /// night, dark, the storm, wet, asleep, the aurora, a full moon, and the wind's bands. "compacting" and
    /// "tenths:<n>" are the signals'; "laid:<n>", "lit", "at:<place>" and "by:<place>" are the director's: the lantern on, which M1's
    /// storm brings by asking; "at:" where he stands in sight, "by:" where he is, in sight or taken out of sight on a
    /// hidden step there. "always" always holds; "pouring" is the scene's, as "compacting" is the signals'.
    static func satisfying(_ atoms: [String], from base: WorldSnapshot, wind: Double) -> WorldSnapshot {
        var world = base
        world.wind = wind
        for text in atoms {
            guard let (atom, negated) = StateCondition.parse(text) else { continue }
            let yes = !negated
            switch atom {
            case .windAtLeast(let v): world.wind = yes ? v + 0.25 : max(0, v - 0.25)
            case .windBelow(let v): world.wind = yes ? max(0, v - 0.25) : v + 0.25
            case .at, .by: break  // where he stands is the director's, not the world's
            case .tenths: break  // the context is the signals', not the world's
            case .laid: break  // what is laid out is the director's
            case .flag(let flag):
                switch flag {
                case "day", "dark":
                    let isDay = (flag == "day") == yes
                    world.sun.elevation = isDay ? 30 : -20
                    world.arc = DayArc(isDay: isDay, progress: 0.5)
                    world.nightness = isDay ? 0 : 1
                case "storm":
                    world.storm = yes
                    world.stormAmount = yes ? 1 : 0
                case "wet": world.sky = yes ? .rain : .clear
                case "asleep": world.activity = yes ? .sleep : .work
                case "aurora": world.aurora = yes ? 0.8 : 0
                case "fullMoon": world.fullMoon = yes
                default: break  // compacting, lit and pouring are the signals', the director's and the scene's
                }
            }
        }
        return world
    }

    /// Seconds as a person writes them: 4, 20.5, or 2.4 to a tenth when longer, whatever the locale.
    static func seconds(_ s: Double) -> String {
        if s == s.rounded() && abs(s) < 1e9 { return String(Int(s)) }
        let tenths = (s * 10).rounded() / 10
        return tenths == s ? String(s) : String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), s)
    }
}
