import CozyCore
import Foundation
import ThemeKit

// The studio's commands: each reads its arguments, calls Studio's function, prints its text (or its JSON with
// --json) and exits with its code.

/// The output printed as asked, its origin first (with what its glyph runs did), then the exit.
func finish(_ output: StudioOutput, json: Bool) -> Never {
    let shown = withRuns(output).printout(json: json)
    if output.exit == 0 { progressDone() } else { progressFailed() }
    if !shown.isEmpty { print(shown) }
    exit(output.exit)
}

/// A `--value name=value` (or `--value-a`, `--value-b`) added to `values`; a name given twice or one that is no value's
/// name is refused.
func addValue(_ argument: String, to values: inout [String: String], _ flag: String, _ command: String) {
    do {
        let (name, raw) = try ThemeValue.parse(argument)
        guard values[name] == nil else { fail("\(command): \(flag) \(name) is given twice", code: 2) }
        values[name] = raw
    } catch {
        fail("\(command): \(flag): \(error)", code: 2)
    }
}

/// `cozydev-theme measure <theme folder or scene file> --moment <name> [--size …] [--pops] [--pixels <layer>]…
/// [--drift] [--sizes] [--contact] [--from <s> --to <s>] [--value <name>=<value>]… [--json]`.
func runMeasure(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let scene = rest.first, !scene.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var moment: String?, size: String?, json = false, findingsOnly = false
    var options = MeasureOptions()
    var values: [String: String] = [:]
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("measure: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch flag {
        case "--moment": moment = value()
        case "--size": size = value()
        case "--pixels": options.pixels.append(value())
        case "--pops": options.pops = true
        case "--drift": options.drift = true
        case "--sizes": options.sizes = true
        case "--contact": options.contact = true
        case "--from": options.from = number(value(), flag, "measure")
        case "--to": options.to = number(value(), flag, "measure")
        case "--value": addValue(value(), to: &values, flag, "measure")
        case "--findings": findingsOnly = true
        case "--json": json = true
        default:
            fail("measure: takes --moment, --size, --value, --pops, --pixels, --drift, --sizes, --contact, --from, --to, --findings and --json, not \(flag)", code: 2)
        }
    }
    guard let moment else { fail("measure: --moment <name> is missing", code: 2) }
    do {
        finish(
            try Studio.measure(scene: URL(fileURLWithPath: scene), moment: moment, size: size, options: options, values: values, findingsOnly: findingsOnly),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("measure: \(error)", code: 1)
    }
}

/// `cozydev-theme moments <theme folder> [--lint] [--json]`.
func runMoments(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let theme = rest.first, !theme.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var lint = false, json = false
    var values: [String: String] = [:]
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--lint": lint = true
        case "--json": json = true
        case "--value":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("moments: --value takes a value", code: 2) }
            rest.removeFirst()
            addValue(value, to: &values, flag, "moments")
        default: fail("moments: takes --lint, --value and --json, not \(flag)", code: 2)
        }
    }
    if GlyphBake.isGlyphs(folder: URL(fileURLWithPath: theme)) {
        do {
            finish(
                try GlyphStudio.moments(folder: URL(fileURLWithPath: theme, isDirectory: true), lint: lint, values: values),
                json: json)
        } catch let error as BakeError {
            failBake(error, budget: .glyphs)
        } catch {
            failRun(error, "moments")
        }
    }
    do {
        finish(try Studio.moments(theme: URL(fileURLWithPath: theme), lint: lint, values: values), json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("moments: \(error)", code: 1)
    }
}

/// `cozydev-theme events <theme folder or scene file> --at <2026-10-26T13:00> [--days <n>] [--value <name>=<value>]…
/// [--json]`; a glyph theme takes `--hours` for `--days` and `--form strip|screen`.
func runEvents(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let theme = rest.first, !theme.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var at: String?, days = 1, hours: Double?, json = false, form: GlyphForm?
    var values: [String: String] = [:]
    let glyphs = GlyphBake.isGlyphs(folder: URL(fileURLWithPath: theme))
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("events: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch flag {
        case "--at": at = value()
        case "--hours" where glyphs: hours = number(value(), flag, "events")
        case "--days" where glyphs: fail("events: a glyph theme's span is --hours, not --days", code: 2)
        case "--days": days = number(value(), flag, "events")
        case "--form" where glyphs:
            let word = value()
            guard let named = GlyphForm(rawValue: word) else { fail("events: --form is strip or screen, not \(word)", code: 2) }
            form = named
        case "--form": fail("events: --form is for a glyph theme", code: 2)
        case "--value": addValue(value(), to: &values, flag, "events")
        case "--json": json = true
        default:
            fail("events: takes --at, --days (--hours and --form for a glyph theme), --value and --json, not \(flag)", code: 2)
        }
    }
    if glyphs {
        do {
            finish(
                try GlyphStudio.events(
                    folder: URL(fileURLWithPath: theme, isDirectory: true), at: at, hours: hours ?? 24, values: values,
                    form: form),
                json: json)
        } catch let error as BakeError {
            failBake(error, budget: .glyphs)
        } catch {
            failRun(error, "events")
        }
    }
    guard let at else { fail("events: --at <2026-10-26T13:00> is missing", code: 2) }
    do {
        finish(try Studio.events(theme: URL(fileURLWithPath: theme), at: at, days: days, values: values), json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("events: \(error)", code: 1)
    }
}

/// A number given to a flag, or the usage and exit 2.
func number<T: LosslessStringConvertible>(_ text: String, _ flag: String, _ command: String) -> T {
    guard let value = T(text) else { fail("\(command): \(flag) takes a number, not \(text)", code: 2) }
    return value
}

/// `--zoom <x>,<y>,<w>,<h>@<scale>`, in scene pixels of the frame.
func zoomRect(_ text: String) -> (rect: PixelRect, scale: Int) {
    guard let zoom = Studio.zoom(text) else {
        fail("look: --zoom is <x>,<y>,<w>,<h>@<scale> in scene pixels, not \(text)", code: 2)
    }
    return zoom
}

/// `--region` or `--inside`: `man|item:<id>|place:<name>:<margin>|right:<n>,up:<n>,<w>x<h>|<x>,<y>,<w>,<h>`.
func region(_ text: String, _ flag: String = "--region", _ command: String = "clip") -> Moment.Region {
    guard let region = Studio.region(text) else {
        fail(
            "\(command): \(flag) is man, item:<id>, place:<name>:<margin>, right:<n>,up:<n>,<w>x<h> or a box "
                + "<x>,<y>,<w>,<h> in the window's pixels, not \(text)", code: 2)
    }
    return region
}

/// `cozydev-theme diff <a> <b> --moment <name> [--size …] [--time <s> | --tick <n>]
/// [--inside <region>] [--moments <file>] [--value-a <name>=<value>]… [--value-b <name>=<value>]…
/// --out <folder> [--json]`.
func runDiff(_ arguments: [String]) -> Never {
    var rest = arguments
    guard rest.count >= 2, !rest[0].hasPrefix("--"), !rest[1].hasPrefix("--") else { failMissing() }
    let a = rest.removeFirst(), b = rest.removeFirst()
    var moment: String?, size: String?, out: String?, time: Double?, tick: Int?, moments: String?, json = false
    var inside: Moment.Region?
    var valuesA: [String: String] = [:], valuesB: [String: String] = [:]
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("diff: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch flag {
        case "--moment": moment = value()
        case "--size": size = value()
        case "--time": time = number(value(), flag, "diff")
        case "--tick": tick = number(value(), flag, "diff")
        case "--inside": inside = region(value(), flag, "diff")
        case "--moments": moments = value()
        case "--value-a": addValue(value(), to: &valuesA, flag, "diff")
        case "--value-b": addValue(value(), to: &valuesB, flag, "diff")
        case "--out": out = value()
        case "--json": json = true
        default: fail("diff: takes --moment, --size, --time, --tick, --inside, --moments, --value-a, --value-b, --out and --json, not \(flag)", code: 2)
        }
    }
    guard let moment else { fail("diff: --moment <name> is missing", code: 2) }
    guard let out else { fail("diff: --out <folder> is missing", code: 2) }
    do {
        finish(
            try Studio.diff(
                a: URL(fileURLWithPath: a), b: URL(fileURLWithPath: b), moment: moment, size: size, time: time,
                tick: tick, inside: inside, out: URL(fileURLWithPath: out), valuesA: valuesA, valuesB: valuesB,
                moments: moments.map { URL(fileURLWithPath: $0) }),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("diff: \(error)", code: 1)
    }
}

/// `cozydev-theme page <spec.json> --out <folder> [--size <size>] [--no-cost] [--no-open] [--json]`.
func runPage(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let spec = rest.first, !spec.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var out: String?, size: String?, cost = true, open = true, json = false
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--out":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("page: --out takes a folder", code: 2) }
            rest.removeFirst()
            out = value
        case "--size":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("page: --size takes a size", code: 2) }
            rest.removeFirst()
            size = value
        case "--no-cost": cost = false
        case "--no-open": open = false
        case "--json": json = true
        default: fail("page: takes --out, --size, --no-cost, --no-open and --json, not \(flag)", code: 2)
        }
    }
    guard let out else { fail("page: --out <folder> is missing", code: 2) }
    do {
        finish(
            try Studio.page(spec: URL(fileURLWithPath: spec), out: URL(fileURLWithPath: out), cost: cost, open: open, size: size),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("page: \(error)", code: 1)
    }
}

/// `cozydev-theme review <theme> [--moments <name>,…|--set <set>] [--against <theme or scene file>]
/// [--size <size>] [--value <name>=<value>]… [--runs] --out <folder> [--json]`.
func runReview(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let theme = rest.first, !theme.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var moments: [String] = [], set: String?, against: String?, size: String?, out: String?, json = false, runs = false
    var values: [String: String] = [:]
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("review: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch flag {
        case "--moments":
            moments = value().split(separator: ",", omittingEmptySubsequences: true).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
        case "--set": set = value()
        case "--against": against = value()
        case "--size": size = value()
        case "--value": addValue(value(), to: &values, flag, "review")
        case "--out": out = value()
        case "--runs": runs = true
        case "--json": json = true
        default: fail("review: takes --moments, --set, --against, --size, --value, --runs, --out and --json, not \(flag)", code: 2)
        }
    }
    guard moments.isEmpty || set == nil else { fail("review: --moments or --set, not both", code: 2) }
    guard let out else { fail("review: --out <folder> is missing", code: 2) }
    do {
        finish(
            try Studio.review(
                theme: URL(fileURLWithPath: theme), moments: moments, set: set,
                against: against.map { URL(fileURLWithPath: $0) }, size: size, out: URL(fileURLWithPath: out),
                values: values, runs: runs),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("review: \(error)", code: 1)
    }
}

/// `cozydev-theme eyechart <scene file> --out <folder> [--json]`: the build's own tool, left out of the usage.
func runEyechart(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let scene = rest.first, !scene.hasPrefix("--") else { fail("eyechart: <scene file> --out <folder>", code: 2) }
    rest.removeFirst()
    var out: String?, json = false
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--out":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("eyechart: --out takes a folder", code: 2) }
            rest.removeFirst()
            out = value
        case "--json": json = true
        default: fail("eyechart: takes --out and --json, not \(flag)", code: 2)
        }
    }
    guard let out else { fail("eyechart: --out <folder> is missing", code: 2) }
    do {
        finish(try Studio.eyechart(scene: URL(fileURLWithPath: scene), out: URL(fileURLWithPath: out)), json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("eyechart: \(error)", code: 1)
    }
}

/// `cozydev-theme look <theme or scene file> --moment <name> [--size …] [--time <s> | --tick <n>]
/// [--zoom <x>,<y>,<w>,<h>@<scale>] [--map] [--value <name>=<value>]… --out <folder> [--json]`.
func runLook(_ arguments: [String]) -> Never {
    if let folder = arguments.first, GlyphBake.isGlyphs(folder: URL(fileURLWithPath: folder)) { runGlyphs("look", arguments) }
    var rest = arguments
    guard let scene = rest.first, !scene.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var moment: String?, size: String?, out: String?, time: Double?, tick: Int?, json = false, map = false
    var zoom: (rect: PixelRect, scale: Int)?
    var values: [String: String] = [:]
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("look: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch flag {
        case "--moment": moment = value()
        case "--size": size = value()
        case "--time": time = number(value(), flag, "look")
        case "--tick": tick = number(value(), flag, "look")
        case "--zoom": zoom = zoomRect(value())
        case "--map": map = true
        case "--value": addValue(value(), to: &values, flag, "look")
        case "--out": out = value()
        case "--json": json = true
        default: fail("look: takes --moment, --size, --time, --tick, --zoom, --map, --value, --out and --json, not \(flag)", code: 2)
        }
    }
    guard let moment else { fail("look: --moment <name> is missing", code: 2) }
    guard let out else { fail("look: --out <folder> is missing", code: 2) }
    do {
        finish(
            try Studio.look(
                scene: URL(fileURLWithPath: scene), moment: moment, size: size, time: time, tick: tick, zoom: zoom,
                map: map, out: URL(fileURLWithPath: out), values: values),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("look: \(error)", code: 1)
    }
}

/// `cozydev-theme clip <theme or scene file> --moment <name> [--size …] [--from <s>] [--to <s>] [--every <ticks>]
/// [--region man|item:<id>|place:<name>:<margin>|right:<n>,up:<n>,<w>x<h>|<x>,<y>,<w>,<h>] [--around <tick>] [--sheets <n>] [--value <name>=<value>]…
/// --out <folder> [--json]`.
func runClip(_ arguments: [String]) -> Never {
    if let folder = arguments.first, GlyphBake.isGlyphs(folder: URL(fileURLWithPath: folder)) { runGlyphs("clip", arguments) }
    var rest = arguments
    guard let scene = rest.first, !scene.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var moment: String?, size: String?, out: String?, json = false
    var from: Double?, to: Double?, every: Int?, around: Int?, sheets: Int?
    var picked: Moment.Region?
    var values: [String: String] = [:]
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("clip: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch flag {
        case "--moment": moment = value()
        case "--size": size = value()
        case "--from": from = number(value(), flag, "clip")
        case "--to": to = number(value(), flag, "clip")
        case "--every": every = number(value(), flag, "clip")
        case "--region": picked = region(value())
        case "--around": around = number(value(), flag, "clip")
        case "--sheets": sheets = number(value(), flag, "clip")
        case "--value": addValue(value(), to: &values, flag, "clip")
        case "--out": out = value()
        case "--json": json = true
        default:
            fail(
                "clip: takes --moment, --size, --from, --to, --every, --region, --around, --sheets, --value, --out and --json, not \(flag)",
                code: 2)
        }
    }
    guard let moment else { fail("clip: --moment <name> is missing", code: 2) }
    guard let out else { fail("clip: --out <folder> is missing", code: 2) }
    do {
        finish(
            try Studio.clip(
                scene: URL(fileURLWithPath: scene), moment: moment, size: size, from: from, to: to, every: every,
                region: picked, around: around, sheets: sheets, out: URL(fileURLWithPath: out), values: values),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("clip: \(error)", code: 1)
    }
}

/// `cozydev-theme look <glyph theme folder> [--region <region>] [--signals-at <s>] [--out <folder>] [--json] [the shot's
/// flags]` and `cozydev-theme clip <glyph theme folder> --from <s> --to <s> [--every <ticks>] [--sheets <n>] [--region
/// <region>] [--signals-at <s>] [--out <folder>] [--json] [the shot's flags]`: the moment is the shot's flags. Or one of
/// the theme's moments: `look <folder> --moment <name> [--time <s> | --tick <n>]` and `clip <folder> <name>` (or
/// `--moment <name>`) `[--from <s>] [--to <s>]`, by default its watch, with the same `--region`, `--every`, `--sheets`,
/// `--out` and `--json` and no shot's flags but `--size`, `--text-right <n>|none` and `--form strip|screen`. Either way
/// `--value <name>=<value>`, once a name, bakes the theme with it. Without --out the pictures go into a fresh folder of
/// the system's temporary directory.
func runGlyphs(_ command: String, _ arguments: [String]) -> Never {
    var rest = Array(arguments.dropFirst())
    let folder = URL(fileURLWithPath: arguments[0], isDirectory: true)
    var shotFlags: [String] = []
    var region: String?, out: URL?, json = false, signalsAt: Double?
    var values: [String: String] = [:]
    var from: Double?, to: Double?, every: Int?, sheets: Int?, moment: String?, time: Double?, tick: Int?
    var momentsFile: URL?
    // A moment's window and zoom: a shot's own --size stays among the shot's flags when no moment is named.
    var size: String?, zoom: String?, map = false
    let clip = command == "clip"
    // A clip's moment may be named as its second argument.
    if clip, let first = rest.first, !first.hasPrefix("--") { moment = rest.removeFirst() }
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("\(command): \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch (flag, clip) {
        case ("--region", _): region = value()
        case ("--out", _): out = URL(fileURLWithPath: value(), isDirectory: true)
        case ("--json", _): json = true
        case ("--value", _): addValue(value(), to: &values, flag, command)
        case ("--moment", _):
            guard moment == nil else { fail("\(command): the moment is named twice", code: 2) }
            moment = value()
        case ("--moments", _): momentsFile = URL(fileURLWithPath: value())
        case ("--size", _): size = value()
        case ("--zoom", false): zoom = value()
        case ("--map", false): map = true
        case ("--signals-at", _):
            let seconds: Double = number(value(), flag, command)
            guard seconds.isFinite, seconds >= 0 else { fail("\(command): --signals-at takes seconds from 0", code: 2) }
            signalsAt = seconds
        case ("--from", true): from = number(value(), flag, command)
        case ("--to", true): to = number(value(), flag, command)
        case ("--every", true): every = number(value(), flag, command)
        case ("--sheets", true): sheets = number(value(), flag, command)
        case ("--time", true): fail("clip: a clip runs from --from to --to, and takes no --time", code: 2)
        case ("--tick", false): tick = number(value(), flag, command)
        // The studio's regions are laid in a Retina screen's pixels: another screen is a shot's alone.
        case ("--pixels", _): fail("\(command): takes no --pixels; a shot does (cozydev-theme shot --pixels 1)", code: 2)
        case ("--time", false):
            // A shot's flag without a moment, the moment's second with one.
            let text = value()
            time = number(text, flag, command)
            shotFlags += [flag, text]
        default:
            // The shot's own flags, with their values, as `ShotOptions.parse` takes them.
            shotFlags.append(flag)
            if let next = rest.first, !next.hasPrefix("--") { shotFlags.append(rest.removeFirst()) }
        }
    }
    let place = out ?? GlyphStudio.freshFolder(command)
    if momentsFile != nil, moment == nil { fail("\(command): --moments goes with --moment", code: 2) }
    if moment == nil {
        // A shot's flags as before: --size is its window, and a zoom is a moment's alone.
        if let size { shotFlags += ["--size", size] }
        if zoom != nil { fail("look: --zoom goes with --moment", code: 2) }
    }
    if let moment {
        // The moment gives the world, the signals and the window: a shot's flags would contradict it. A look's --time
        // is the moment's second, as for any theme; the window's text and the form drawn may be given.
        if time != nil, let i = shotFlags.firstIndex(of: "--time") { shotFlags.removeSubrange(i...(i + 1)) }
        var textRight: Moment.TextRight?, form: GlyphForm?
        if let i = shotFlags.firstIndex(of: "--text-right"), i + 1 < shotFlags.count {
            textRight = glyphTextRight(shotFlags[i + 1], command)
            shotFlags.removeSubrange(i...(i + 1))
        }
        if let i = shotFlags.firstIndex(of: "--form"), i + 1 < shotFlags.count {
            form = glyphForm(shotFlags[i + 1], command)
            shotFlags.removeSubrange(i...(i + 1))
        }
        // A lapse given stands over the moment's, read and refused as a shot's is.
        var lapse: Double?
        if let i = shotFlags.firstIndex(of: "--lapse"), i + 1 < shotFlags.count {
            do {
                lapse = try ShotOptions.parse(["--lapse", shotFlags[i + 1]]).lapse
            } catch {
                fail("\(command): \(error)", code: 2)
            }
            shotFlags.removeSubrange(i...(i + 1))
        }
        guard shotFlags.isEmpty, signalsAt == nil else {
            fail(
                "\(command): a moment gives the world, the signals and the window; give no shot's flags with it "
                    + "(\((shotFlags + (signalsAt == nil ? [] : ["--signals-at"])).filter { $0.hasPrefix("--") }.joined(separator: ", ")))",
                code: 2)
        }
        guard time == nil || tick == nil else { fail("look: give --time or --tick, not both", code: 2) }
        do {
            if clip {
                finish(
                    try GlyphStudio.clip(
                        folder: folder, moment: moment, moments: momentsFile, from: from, to: to, every: every, size: size,
                        textRight: textRight, form: form, region: region, sheets: sheets, values: values, lapse: lapse,
                        out: place),
                    json: json)
            }
            finish(
                try GlyphStudio.look(
                    folder: folder, moment: moment, moments: momentsFile, tick: tick, time: time, size: size,
                    textRight: textRight, form: form, zoom: zoom, region: region, values: values, map: map, lapse: lapse,
                    out: place),
                json: json)
        } catch let error as BakeError {
            failBake(error, budget: .glyphs)
        } catch {
            failRun(error, command)
        }
    }
    if tick != nil { fail("look: --tick goes with --moment; a shot's moment is --time", code: 2) }
    let options: ShotOptions
    do {
        options = try ShotOptions.parse(shotFlags)
    } catch let error as ShotOptionsError {
        fail("\(command): \(error.message)", code: 2)
    } catch {
        fail("\(command): \(error)", code: 2)
    }
    do {
        if clip {
            guard let from, let to else { fail("clip: a glyph theme's clip needs --from <s> and --to <s>, or a moment", code: 2) }
            finish(
                try GlyphStudio.clip(
                    folder: folder, options: options, signalsAt: signalsAt ?? 0, from: from, to: to, every: every,
                    region: region, sheets: sheets, values: values, out: place),
                json: json)
        }
        finish(
            try GlyphStudio.look(
                folder: folder, options: options, signalsAt: signalsAt ?? 0, region: region, values: values, map: map,
                out: place),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: .glyphs)
    } catch {
        failRun(error, command)
    }
}

/// A moment's `--text-right`: points from 0, or none.
func glyphTextRight(_ text: String, _ command: String) -> Moment.TextRight {
    if text == "none" { return .none }
    guard let points = Double(text), points.isFinite, points >= 0 else {
        fail("\(command): --text-right: \(text) is not points from 0 up, or none", code: 2)
    }
    return .at(points)
}

/// A `--form`: strip or screen.
func glyphForm(_ text: String, _ command: String) -> GlyphForm {
    guard let form = GlyphForm(rawValue: text) else {
        fail("\(command): --form: \(text) is not strip or screen, the forms a glyph theme may have", code: 2)
    }
    return form
}

/// `cozydev-theme jobs <glyph theme folder> <jobs.json> [--moments <file>] [--value <name>=<value>]… [--out <folder>] [--json]`.
func runJobs(_ arguments: [String]) -> Never {
    var rest = arguments
    guard rest.count >= 2, !rest[0].hasPrefix("--"), !rest[1].hasPrefix("--") else { failMissing() }
    let folder = URL(fileURLWithPath: rest.removeFirst(), isDirectory: true), file = URL(fileURLWithPath: rest.removeFirst())
    var momentsFile: URL?, out: URL?, json = false
    var values: [String: String] = [:]
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("jobs: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch flag {
        case "--moments": momentsFile = URL(fileURLWithPath: value())
        case "--value": addValue(value(), to: &values, flag, "jobs")
        case "--out": out = URL(fileURLWithPath: value(), isDirectory: true)
        case "--json": json = true
        default: fail("jobs: takes --moments, --value, --out and --json, not \(flag)", code: 2)
        }
    }
    do {
        finish(
            try GlyphJobs.command(
                folder: folder, jobs: file, moments: momentsFile, values: values, out: out ?? GlyphStudio.freshFolder("jobs")),
            json: json)
    } catch let error as StudioError {
        fail("jobs: \(error.message)", code: 2)
    } catch let error as BakeError {
        failBake(error, budget: .glyphs)
    } catch {
        failRun(error, "jobs")
    }
}

/// `cozydev-theme stage <theme folder or scene file> <moment> [--window <n>|terminal|window|panel|background] [--app <name>] [--value <name>=<value>] [--compare] [--end] [--anyway] [--json]`.
func runStage(_ arguments: [String]) -> Never {
    var rest = arguments
    guard rest.count >= 2, !rest[0].hasPrefix("--"), !rest[1].hasPrefix("--") else { failMissing() }
    let theme = rest.removeFirst(), moment = rest.removeFirst()
    var window: ViewPick?, compare = false, end = false, json = false, anyway = false, app: String?, out: String?
    var values: [String: String] = [:]
    var shots: [Double] = []
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--value":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("stage: --value takes name=value", code: 2) }
            rest.removeFirst()
            addValue(value, to: &values, flag, "stage")
        case "--window":
            guard let value = rest.first, !value.hasPrefix("--") else {
                fail("stage: --window takes a window's number or a kind (terminal, window, panel, background)", code: 2)
            }
            rest.removeFirst()
            guard let pick = ViewPick.parse(value) else {
                fail("stage: --window \(value) is not a window's number or a kind (terminal, window, panel, background)", code: 2)
            }
            window = pick
        case "--app":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("stage: --app takes a name", code: 2) }
            rest.removeFirst()
            app = value
        case "--shots":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("stage: --shots takes seconds like 2,6.5", code: 2) }
            rest.removeFirst()
            shots = value.split(separator: ",", omittingEmptySubsequences: false).map { number(String($0), flag, "stage") }
        case "--out":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("stage: --out takes a folder", code: 2) }
            rest.removeFirst()
            out = value
        case "--compare": compare = true
        case "--end": end = true
        case "--anyway": anyway = true
        case "--json": json = true
        default: fail("stage: takes --window, --app, --value, --shots, --out, --compare, --end, --anyway and --json, not \(flag)", code: 2)
        }
    }
    if GlyphBake.isGlyphs(folder: URL(fileURLWithPath: theme)) {
        // A glyph theme's play is judged on the app's state; its shots are set beside the tool's. Nothing to compare as
        // a route (it has no man), no value yet.
        if compare || !values.isEmpty {
            fail("stage: a glyph theme takes --window, --app, --end, --anyway, --shots, --out and --json, not --compare or --value", code: 2)
        }
        if out != nil, shots.isEmpty { fail("stage: --out is for the pictures of --shots", code: 2) }
        do {
            let target = try Studio.remoteTarget(app: app)
            // An app that does not show the folder's theme as it is now is refused before anything is sent.
            if let named = target.app,
                let refusal = try GlyphStudio.stageRefusal(folder: URL(fileURLWithPath: theme, isDirectory: true), app: named)
            {
                fail("stage: \(refusal)", code: 2)
            }
            finish(
                try GlyphStudio.stage(
                    folder: URL(fileURLWithPath: theme, isDirectory: true), moment: moment, socket: target.socket,
                    app: target.app, window: window, end: end, anyway: anyway, shots: shots,
                    out: out.map { URL(fileURLWithPath: $0, isDirectory: true) }),
                json: json)
        } catch let error as BakeError {
            failBake(error, budget: .glyphs)
        } catch {
            failRun(error, "stage")
        }
    }
    do {
        let target = try Studio.remoteTarget(app: app)
        finish(
            try Studio.stage(
                theme: URL(fileURLWithPath: theme), moment: moment, socket: target.socket, window: window,
                compare: compare, end: end, values: values, app: target.app, shots: shots,
                out: out.map { URL(fileURLWithPath: $0, isDirectory: true) }, anyway: anyway),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("stage: \(error)", code: 1)
    }
}

/// `cozydev-theme frames <folder> [--app <name>] --out <folder>`: a capture of the app's composed into pictures.
func runFrames(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let folder = rest.first, !folder.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var app: String?, out: String?, json = false
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--app", "--out":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("frames: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            if flag == "--app" { app = value } else { out = value }
        case "--json": json = true
        default: fail("frames: takes --app, --out and --json, not \(flag)", code: 2)
        }
    }
    guard let out else { fail("frames: --out is missing", code: 2) }
    do {
        finish(
            try Studio.frames(
                folder: URL(fileURLWithPath: folder, isDirectory: true), app: app,
                out: URL(fileURLWithPath: out, isDirectory: true)),
            json: json)
    } catch {
        fail("frames: \(error)", code: 1)
    }
}

/// `cozydev-theme mcp`: the MCP face (`MCPServer`) on stdin and stdout until stdin ends. Its root is the project's,
/// `CLAUDE_PROJECT_DIR` as Claude Code sets it for a server it starts, else the folder it runs in. The responses go to
/// the stdout it was started with, and anything else printed to stdout from then on goes to stderr, so no stray line
/// ever reaches the client as a message.
func runMCP(_ arguments: [String]) -> Never {
    guard arguments.isEmpty else { fail("mcp: takes nothing, not \(arguments.joined(separator: " "))", code: 2) }
    let environment = ProcessInfo.processInfo.environment
    let root = URL(fileURLWithPath: environment["CLAUDE_PROJECT_DIR"].flatMap { $0.isEmpty ? nil : $0 }
        ?? FileManager.default.currentDirectoryPath)
    let messages = dup(STDOUT_FILENO)
    guard messages >= 0, dup2(STDERR_FILENO, STDOUT_FILENO) >= 0 else { fail("mcp: stdout could not be set aside", code: 1) }
    MCPServer(root: root).run(output: FileHandle(fileDescriptor: messages, closeOnDealloc: true))
    exit(0)
}

/// `cozydev-theme moment save <theme folder or scene file> <name> [--window <n>] [--json]`.
func runMoment(_ arguments: [String]) -> Never {
    var rest = arguments
    guard rest.count >= 3, rest[0] == "save", !rest[1].hasPrefix("--"), !rest[2].hasPrefix("--") else {
        failMissing()
    }
    rest.removeFirst()
    let theme = rest.removeFirst(), name = rest.removeFirst()
    var window: Int?, json = false, app: String?
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--window":
            guard let value = rest.first, !value.hasPrefix("--") else {
                fail("moment save: --window takes a number", code: 2)
            }
            rest.removeFirst()
            window = number(value, flag, "moment save")
        case "--app":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("moment save: --app takes a name", code: 2) }
            rest.removeFirst()
            app = value
        case "--json": json = true
        default: fail("moment save: takes --window, --app and --json, not \(flag)", code: 2)
        }
    }
    do {
        finish(
            try Studio.saveMoment(theme: URL(fileURLWithPath: theme), name: name, socket: try Studio.remoteTarget(app: app).socket, window: window),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("moment save: \(error)", code: 1)
    }
}

/// `cozydev-theme values <theme folder> [--json]`.
func runValues(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let theme = rest.first, !theme.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var json = false
    for flag in rest {
        guard flag == "--json" else { fail("values: takes --json, not \(flag)", code: 2) }
        json = true
    }
    do {
        finish(try Studio.values(theme: URL(fileURLWithPath: theme)), json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("values: \(error)", code: 1)
    }
}

/// `cozydev-theme value keep <theme folder> <name>=<value> [--json]`.
func runValue(_ arguments: [String]) -> Never {
    var rest = arguments
    guard rest.count >= 3, rest[0] == "keep", !rest[1].hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    let theme = rest.removeFirst(), argument = rest.removeFirst()
    var json = false
    for flag in rest {
        guard flag == "--json" else { fail("value keep: takes --json, not \(flag)", code: 2) }
        json = true
    }
    do {
        finish(try Studio.keepValue(theme: URL(fileURLWithPath: theme), argument: argument), json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("value keep: \(error)", code: 1)
    }
}

/// `cozydev-theme what <theme or scene file> --moment <name> [--size …] [--time <s> | --tick <n>]
/// (--at <x>,<y> | --row <file>:<line> | --rests man|item:<id> | --pixels man|item:<id>|carried)
/// [--moments <file>] [--value <name>=<value>]… [--out <folder>] [--json]`.
func runWhat(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let scene = rest.first, !scene.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var moment: String?, size: String?, out: String?, time: Double?, tick: Int?, moments: String?, json = false
    var textRight: String?, form: String?
    var at: (x: Int, y: Int)?, row: (file: String, line: Int)?, rests: String?, pixels: String?
    var values: [String: String] = [:]
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("what: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch flag {
        case "--moment": moment = value()
        case "--size": size = value()
        case "--text-right": textRight = value()
        case "--form": form = value()
        case "--time": time = number(value(), flag, "what")
        case "--tick": tick = number(value(), flag, "what")
        case "--at":
            let text = value()
            let parts = text.split(separator: ",", omittingEmptySubsequences: false).compactMap { Int($0) }
            guard parts.count == 2, text.split(separator: ",", omittingEmptySubsequences: false).count == 2 else {
                fail("what: --at is <x>,<y> in scene pixels, not \(text)", code: 2)
            }
            at = (parts[0], parts[1])
        case "--row":
            let text = value()
            // The line follows the last colon, so a file name may hold one.
            guard let colon = text.lastIndex(of: ":"), colon != text.startIndex, let line = Int(text[text.index(after: colon)...]) else {
                fail("what: --row is <file>:<line>, not \(text)", code: 2)
            }
            row = (String(text[..<colon]), line)
        case "--rests": rests = value()
        case "--pixels": pixels = value()
        case "--moments": moments = value()
        case "--value": addValue(value(), to: &values, flag, "what")
        case "--out": out = value()
        case "--json": json = true
        default:
            fail(
                "what: takes --moment, --size, --text-right, --form, --time, --tick, --at, --row, --rests, --pixels, --moments, "
                    + "--value, --out and --json, not \(flag)", code: 2)
        }
    }
    guard let moment else { fail("what: --moment <name> is missing", code: 2) }
    if (textRight != nil || form != nil), !GlyphBake.isGlyphs(folder: URL(fileURLWithPath: scene)) {
        fail("what: --text-right and --form are a glyph theme's", code: 2)
    }
    guard [at != nil, row != nil, rests != nil, pixels != nil].filter({ $0 }).count == 1 else {
        fail("what: give exactly one of --at, --row, --rests and --pixels", code: 2)
    }
    if GlyphBake.isGlyphs(folder: URL(fileURLWithPath: scene)) {
        if row != nil {
            fail(
                "what: --row is not for a glyph theme: --at names each layer at a point with the source row that made it",
                code: 2)
        }
        if rests != nil {
            fail("what: --rests is not for a glyph theme: it has no man or items; --at names the layers at a point", code: 2)
        }
        let edge = textRight.map { glyphTextRight($0, "what") }, named = form.map { glyphForm($0, "what") }
        do {
            finish(
                try GlyphStudio.what(
                    folder: URL(fileURLWithPath: scene, isDirectory: true), moment: moment,
                    moments: moments.map { URL(fileURLWithPath: $0) }, tick: tick, time: time, size: size,
                    textRight: edge, form: named, at: at, pixels: pixels, values: values,
                    out: out.map { URL(fileURLWithPath: $0, isDirectory: true) }),
                json: json)
        } catch let error as BakeError {
            failBake(error, budget: .glyphs)
        } catch {
            failRun(error, "what")
        }
    }
    do {
        finish(
            try Studio.what(
                scene: URL(fileURLWithPath: scene), moment: moment, size: size, time: time, tick: tick, at: at, row: row,
                rests: rests, pixels: pixels, values: values, out: out.map { URL(fileURLWithPath: $0) },
                moments: moments.map { URL(fileURLWithPath: $0) }),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("what: \(error)", code: 1)
    }
}

/// `cozydev-theme pixels <png> (--at <x>,<y> [--at <x>,<y>]… | --box <x>,<y>,<w>,<h> [--grid | --stats] |
/// --count <#rrggbb> | --stats) [--json]`
/// and `pixels --diff <a.png> <b.png> [--box <x>,<y>,<w>,<h>] [--out <file>] [--json]`.
func runPixels(_ arguments: [String]) -> Never {
    var rest = arguments
    var pngs: [String] = []
    if rest.first == "--diff" {
        rest.removeFirst()
        guard rest.count >= 2, !rest[0].hasPrefix("--"), !rest[1].hasPrefix("--") else {
            fail("pixels: --diff takes two pictures, <a.png> <b.png>", code: 2)
        }
        pngs = [rest.removeFirst(), rest.removeFirst()]
    } else {
        guard let png = rest.first, !png.hasPrefix("--") else { failMissing() }
        pngs = [png]
        rest.removeFirst()
    }
    let diffing = pngs.count == 2
    var at: [(x: Int, y: Int)] = [], box: PixelRect?, count: String?, out: String?, json = false, grid = false
    var stats = false
    func integers(_ text: String, _ flag: String, _ n: Int) -> [Int] {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false).compactMap { Int($0) }
        guard parts.count == n, text.split(separator: ",", omittingEmptySubsequences: false).count == n else {
            fail("pixels: \(flag) is \(n == 2 ? "<x>,<y>" : "<x>,<y>,<w>,<h>") in pixels, not \(text)", code: 2)
        }
        return parts
    }
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func value() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("pixels: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch (flag, diffing) {
        case ("--at", false):
            let p = integers(value(), flag, 2)
            at.append((p[0], p[1]))
        case ("--box", _):
            let p = integers(value(), flag, 4)
            box = PixelRect(x: p[0], y: p[1], w: p[2], h: p[3])
        case ("--count", false): count = value()
        case ("--grid", false): grid = true
        case ("--stats", false): stats = true
        case ("--out", true): out = value()
        case ("--json", _): json = true
        case (_, true): fail("pixels --diff: takes --box, --out and --json, not \(flag)", code: 2)
        default: fail("pixels: takes --at, --box, --count, --grid, --stats and --json, or --diff, not \(flag)", code: 2)
        }
    }
    if diffing {
        do {
            finish(
                try Studio.pixelsDiff(
                    a: URL(fileURLWithPath: pngs[0]), b: URL(fileURLWithPath: pngs[1]), box: box,
                    out: out.map { URL(fileURLWithPath: $0) }),
                json: json)
        } catch {
            fail("pixels: \(error)", code: 1)
        }
    }
    if grid || stats {
        guard !(grid && stats), at.isEmpty, count == nil, !grid || box != nil else {
            fail(
                "pixels: give one of --grid and --stats: --grid with a --box, --stats with a --box or alone, neither "
                    + "with --at or --count", code: 2)
        }
    } else if [!at.isEmpty, box != nil, count != nil].filter({ $0 }).count != 1 {
        fail("pixels: give exactly one of --at, --box and --count", code: 2)
    }
    do {
        finish(
            try Studio.pixels(png: URL(fileURLWithPath: pngs[0]), at: at, box: box, count: count, grid: grid, stats: stats),
            json: json)
    } catch {
        fail("pixels: \(error)", code: 1)
    }
}

/// `cozydev-theme app preview <baked glyph file>|off [--state <folder>] [--json]`: the stored preview of the user's
/// state folder, or of the one `--state` names, kept or taken away.
func runAppPreview(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let what = rest.first, !what.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var state: URL?, json = false
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--json": json = true
        case "--state":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("app preview: --state takes a folder", code: 2) }
            rest.removeFirst()
            state = URL(fileURLWithPath: value, isDirectory: true)
        default: fail("app preview: takes --state and --json, not \(flag)", code: 2)
        }
    }
    do {
        finish(try AppCommands.preview(what == "off" ? nil : URL(fileURLWithPath: what), state: state), json: json)
    } catch {
        fail("app preview: \(error)", code: 1)
    }
}

/// `app windows` and `app shot`: where the app's views stand among the windows, and one view's window captured alone.
func runAppLooks(_ verb: String, _ arguments: [String]) -> Never {
    var rest = arguments
    var name = AppFolder.defaultName, json = false, window: ViewPick?, out: String?
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func argument() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("app \(verb): \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch (flag, verb) {
        case ("--app", _): name = argument()
        case ("--json", _): json = true
        case ("--window", "shot"):
            let value = argument()
            guard let pick = ViewPick.parse(value) else {
                fail("app shot: --window \(value) is not a window's number or a kind (terminal, window, panel, background)", code: 2)
            }
            window = pick
        case ("--out", "shot"): out = argument()
        default:
            fail("app \(verb): takes \(verb == "shot" ? "--app, --window, --out and --json" : "--app and --json"), not \(flag)", code: 2)
        }
    }
    do {
        if verb == "windows" { finish(try AppCommands.windows(name: name), json: json) }
        guard let out else { fail("app shot: --out <png> is missing", code: 2) }
        guard out.hasSuffix(".png") else { fail("app shot: --out names a .png file", code: 2) }
        finish(try AppCommands.shot(name: name, window: window, out: URL(fileURLWithPath: out)), json: json)
    } catch {
        fail("app \(verb): \(error)", code: 1)
    }
}

/// `cozydev-theme app start <theme folder> [--app <name>] [--value <name>=<value>]… [--size WxH] [--saving full|saver]
/// [--densities <list>|all] [--surface "<the remote's words after surface>"] [--at <ISO 8601>] [--lapse <n>]
/// [--satellites] [--json]`, `app windows [--app <name>] [--json]`,
/// `app shot [--app <name>] [--window <n>|<kind>] --out <png> [--json]`, `app start --bundled [--cut] [--app <name>] [--size WxH] [--saving full|saver] [--json]`, which starts the
/// app on the bundle's own themes with its theme menu on, `app stop [--app <name>] [--json]`, and
/// `app preview <baked glyph file>|off [--state <folder>] [--json]`.
func runApp(_ arguments: [String]) -> Never {
    var rest = arguments
    guard let verb = rest.first, ["start", "stop", "preview", "windows", "shot"].contains(verb) else { failMissing() }
    rest.removeFirst()
    if verb == "preview" { runAppPreview(rest) }
    if verb == "windows" || verb == "shot" { runAppLooks(verb, rest) }
    var theme: String?
    if verb == "start", let first = rest.first, !first.hasPrefix("--") {
        theme = first
        rest.removeFirst()
    }
    var name = AppFolder.defaultName, values: [String: String] = [:], size = (960, 600), saving = "full", json = false
    var bundled = false, cut = false, densities: [Double]? = [], allDensities = false, surface: String?
    var at: String?, lapse: Double?, satellites = false
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        func argument() -> String {
            guard let value = rest.first, !value.hasPrefix("--") else { fail("app \(verb): \(flag) takes a value", code: 2) }
            rest.removeFirst()
            return value
        }
        switch (flag, verb) {
        case ("--app", _): name = argument()
        case ("--json", _): json = true
        case ("--bundled", "start"): bundled = true
        case ("--cut", "start"): cut = true
        case ("--densities", "start"):
            do {
                densities = try GlyphBake.densities(argument())
                allDensities = densities == nil
            } catch {
                fail("app start: --densities is all or a list of densities split by commas, like 1,1.5", code: 2)
            }
        case ("--value", "start"): addValue(argument(), to: &values, flag, "app start")
        case ("--surface", "start"): surface = argument()
        case ("--at", "start"): at = argument()
        case ("--satellites", "start"): satellites = true
        case ("--lapse", "start"):
            let text = argument()
            guard let value = Double(text) else { fail("app start: --lapse \(text) is not a number over 1 and up to 86400", code: 2) }
            lapse = value
        case ("--saving", "start"):
            saving = argument()
            guard ["full", "saver"].contains(saving) else { fail("app start: --saving is full or saver", code: 2) }
        case ("--size", "start"):
            let parts = argument().split(separator: "x").compactMap { Int($0) }
            guard parts.count == 2, parts.allSatisfy({ (100...4000).contains($0) }) else {
                fail("app start: --size is WxH in points, each 100 to 4000", code: 2)
            }
            size = (parts[0], parts[1])
        default:
            fail(
                "app \(verb): takes \(verb == "start" ? "--app, --value, --bundled, --cut, --size, --saving, --densities, --surface, --at, --lapse, --satellites and --json" : "--app and --json"), not \(flag)",
                code: 2)
        }
    }
    if verb == "start" {
        if bundled, theme != nil || !values.isEmpty {
            fail("app start: --bundled starts the bundle's own themes and takes no theme folder and no --value", code: 2)
        }
        if cut, !bundled { fail("app start: --cut goes with --bundled", code: 2) }
        if bundled, allDensities || densities?.isEmpty == false {
            fail("app start: --densities goes with a theme folder", code: 2)
        }
        if !bundled, theme == nil { fail("app start: takes a theme folder, or --bundled", code: 2) }
    }
    do {
        if verb == "start" {
            let folder = theme.map { URL(fileURLWithPath: $0) }
            let command = progressCommand(
                allDensities ? "app start --densities all" : "app start", forms: nil, densities: densities)
            let started = try withProgress(folder: folder, command: command) {
                Result {
                    try AppCommands.start(
                        theme: folder, name: name, values: values, size: size, saving: saving, home: ToolHome.current,
                        cut: cut, densities: densities, surface: surface, at: at, lapse: lapse,
                        satellites: satellites)
                }
            }.get()
            finish(started, json: json)
        }
        finish(try AppCommands.stop(name: name), json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        failRun(error, "app \(verb)")
    }
}
