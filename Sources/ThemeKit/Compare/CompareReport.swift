import Foundation

/// Where the app's stage and the offline shot of the same moment differ.
public struct AppDiff: Codable, Equatable {
    public var meanDeltaE: Double
    public var shareOver10: Double
    /// Each part's mean ΔE, app against shot.
    public var parts: [String: Double]
}

/// Everything one compare found, as measurements.json holds it; measurements.md, moment.txt and index.html are
/// written from it.
public struct CompareReport: Codable {
    public var moment: CompareMoment
    public var layout: CompareLayout
    public var solarCommit: String
    public var solarCopy: String
    public var renderer: String
    public var rows: [MeasureRow]
    public var mechanisms: [PartMechanisms]
    public var regions: [String: PointRect]
    public var commands: [String]
    public var notes: [String]
    public var maskedPixels: Int
    public var appDiff: AppDiff?
    public var cost: [String]?
    public var motion: String?
    public var day: [String]
    public var baseline: String?
    public var cloud: CloudPick?
    /// The rows sorted into what differs, what was not measured on a side, and what carries a reliability note,
    /// each as "part: measurement", as measurements.md and index.html list them (`settle`).
    public var summary: Summary?

    public struct Summary: Codable, Equatable {
        public var differing: [String]
        public var notMeasured: [String]
        public var flagged: [String]
    }

    /// The rows' statuses and verdicts filled in, and the summary made from them.
    mutating func settle() {
        for i in rows.indices { rows[i].settle() }
        func name(_ r: MeasureRow) -> String { "\(r.part): \(r.label)" }
        summary = Summary(
            differing: rows.filter(\.differs).map(name), notMeasured: rows.filter(\.notMeasured).map(name),
            flagged: rows.filter { $0.reliability != nil && !$0.notMeasured }.map(name))
    }

    func write(to out: URL) throws {
        var report = self
        report.settle()
        try report.writeSettled(to: out)
    }

    private func writeSettled(to out: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: out.appendingPathComponent("measurements.json"), options: .atomic)
        try Data(markdown().utf8).write(to: out.appendingPathComponent("measurements.md"), options: .atomic)
        try Data(momentText().utf8).write(to: out.appendingPathComponent("moment.txt"), options: .atomic)
        try Data(ComparePage.html(self).utf8).write(to: out.appendingPathComponent("index.html"), options: .atomic)
    }

    var momentLine: String {
        var parts = ["\(moment.at) in Stockholm", "scene time \(CompareMoment.number(moment.time)) s",
                     "window \(moment.width) × \(moment.height) pt at \(moment.scale) px a point"]
        parts.append(moment.weather.map { "weather \($0) (code,°C,wind,cover)" } ?? "no weather given (the world's default)")
        if let kp = moment.kp { parts.append("Kp \(CompareMoment.number(kp))") }
        if !moment.signals.isEmpty { parts.append("signals \(moment.signals.joined(separator: ","))") }
        if moment.light { parts.append("the lighter sky") }
        return parts.joined(separator: ", ")
    }

    func momentText() -> String {
        var lines = ["moment: \(momentLine)",
                     "solar-clawd: \(solarCommit), rendered from the scratch copy \(solarCopy) by \(renderer)",
                     "stand-in terminal masked out: \(maskedPixels) px (solar-terminal.png, grown by 3 px)", "", "commands:"]
        lines += commands.map { "  " + $0 }
        if !notes.isEmpty { lines += ["", "notes:"] + notes.map { "  " + $0 } }
        return lines.joined(separator: "\n") + "\n"
    }

    static func value(_ v: Double?) -> String { v.map { MeasureRow.f($0) } ?? "–" }

    /// The table, part by part, each with its two mechanisms beside it.
    func markdown() -> String {
        var lines = ["# Lighthouse compared: cozydev and solar-clawd", "", "- \(momentLine)", "- solar-clawd \(solarCommit), \(renderer)", ""]
        if !notes.isEmpty { lines += notes.map { "- \($0)" } + [""] }
        let differing = rows.filter(\.differs), unmeasured = rows.filter(\.notMeasured)
        let flagged = rows.filter { $0.reliability != nil && !$0.notMeasured }
        lines.append("## What differs (\(differing.count) of \(rows.count))")
        lines.append("")
        lines += differing.map { "- \($0.part), \($0.label): \($0.verdict)" + ($0.note.map { " (\($0))" } ?? "") }
        lines.append("")
        lines.append("## Not measured (\(unmeasured.count) of \(rows.count))")
        lines.append("")
        lines += unmeasured.isEmpty ? ["- none"] : unmeasured.map { "- \($0.part), \($0.label): \($0.verdict)" }
        lines.append("")
        lines.append("## Unlike, implausible or layout (\(flagged.count) of \(rows.count))")
        lines.append("")
        lines += flagged.isEmpty ? ["- none"] : flagged.map { "- \($0.part), \($0.label): \($0.reliability!.rawValue), \($0.note ?? "")" }
        lines.append("")
        let parts = rows.map(\.part).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let hasBefore = rows.contains { $0.before != nil }
        for part in parts {
            lines.append("## \(part)")
            lines.append("")
            if let r = regions[part] { lines.append("Region: \(r).") }
            if let m = mechanisms.first(where: { $0.part.rawValue == part }) {
                lines.append("")
                lines.append("- **solar-clawd:** " + m.solar.code.joined(separator: "; "))
                lines += m.solar.parameters.map { "  - \($0)" }
                lines.append("- **cozydev:** " + m.cozydev.code.joined(separator: "; "))
                lines += m.cozydev.parameters.map { "  - \($0)" }
                lines.append("- **the difference in the making:** \(m.difference)")
            }
            lines.append("")
            lines.append(hasBefore ? "| measurement | before | cozydev | solar-clawd | difference | verdict | note | change |"
                                   : "| measurement | cozydev | solar-clawd | difference | verdict | note |")
            lines.append(hasBefore ? "|---|---|---|---|---|---|---|---|" : "|---|---|---|---|---|---|")
            for row in rows where row.part == part {
                let unit = row.unit.isEmpty ? "" : " \(row.unit)"
                let c = row.isDeltaE ? "ΔE \(Self.value(row.cozydev))" : Self.value(row.cozydev) + unit
                let s = row.isDeltaE ? "" : Self.value(row.solar) + unit
                let d = row.isDeltaE ? "" : row.difference.map { abs($0) < 1 && $0 != 0 ? String(format: "%+.3f", $0) : String(format: "%+.2f", $0) } ?? "–"
                let note = row.notMeasured ? "" : row.note ?? ""
                if hasBefore {
                    lines.append("| \(row.label) | \(Self.value(row.before)) | \(c) | \(s) | \(d) | \(row.verdict) | \(note) | \(row.trend ?? "") |")
                } else {
                    lines.append("| \(row.label) | \(c) | \(s) | \(d) | \(row.verdict) | \(note) |")
                }
            }
            lines.append("")
        }
        for m in mechanisms where !parts.contains(m.part.rawValue) {
            lines.append("## \(m.part.rawValue) (not measured at this moment)")
            lines.append("")
            lines.append("- **solar-clawd:** " + m.solar.code.joined(separator: "; "))
            lines.append("- **cozydev:** " + m.cozydev.code.joined(separator: "; "))
            lines.append("- **the difference in the making:** \(m.difference)")
            lines.append("")
        }
        if let appDiff {
            lines.append("## The app beside the offline shot")
            lines.append("")
            lines.append(String(format: "Mean ΔE %.2f, %.1f %% of pixels over ΔE 10 (app-diff.png).", appDiff.meanDeltaE, appDiff.shareOver10 * 100))
            for (part, e) in appDiff.parts.sorted(by: { $0.key < $1.key }) {
                lines.append(String(format: "- %@: ΔE %.2f%@", part, e, e > 3 ? ", differs" : ""))
            }
            lines.append("")
        }
        if let cost {
            lines.append("## The price (cozydev, this moment)")
            lines.append("")
            lines += cost.map { "- \($0)" }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}

/// index.html: the moment, the frames, the crops, the motion and the tables on one local page, no network.
enum ComparePage {
    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    static func html(_ r: CompareReport) -> String {
        var body: [String] = []
        body.append("<h1>Lighthouse compared: cozydev and solar-clawd</h1>")
        body.append("<p class=moment>\(escape(r.momentLine))<br>solar-clawd \(escape(r.solarCommit)), \(escape(r.renderer))</p>")
        if !r.notes.isEmpty { body.append("<ul class=notes>" + r.notes.map { "<li>\(escape($0))</li>" }.joined() + "</ul>") }
        body.append("<details><summary>Command lines</summary><pre>\(escape(r.commands.joined(separator: "\n")))</pre></details>")

        let differing = r.rows.filter(\.differs), unmeasured = r.rows.filter(\.notMeasured)
        let flagged = r.rows.filter { $0.reliability != nil && !$0.notMeasured }
        func item(_ row: MeasureRow, _ text: String) -> String { "<li><b>\(escape(row.part))</b> \(escape(row.label)): \(escape(text))</li>" }
        body.append("<h2>What differs (\(differing.count) of \(r.rows.count))</h2>")
        body.append("<ul class=verdicts>" + differing.map { item($0, $0.verdict + ($0.note.map { " (\($0))" } ?? "")) }.joined() + "</ul>")
        body.append("<h2>Not measured (\(unmeasured.count) of \(r.rows.count))</h2>")
        body.append(unmeasured.isEmpty ? "<p class=hint>none</p>" : "<ul class=unmeasured>" + unmeasured.map { item($0, $0.verdict) }.joined() + "</ul>")
        body.append("<h2>Unlike, implausible or layout (\(flagged.count) of \(r.rows.count))</h2>")
        body.append(flagged.isEmpty ? "<p class=hint>none</p>" : "<ul class=flagged>" + flagged.map { item($0, "\($0.reliability!.rawValue): \($0.note ?? "")") }.joined() + "</ul>")

        body.append("<h2>The whole frame</h2>")
        body.append("""
            <div class=flick data-a="cozydev.png" data-b="solar.png"><img src="cozydev.png" alt="cozydev"><span class=tag>cozydev</span></div>
            <p class=hint>Click the frame, or press space, to switch between cozydev and solar-clawd; hold F to flicker.
            <a href="side-by-side.png">side by side</a> · <a href="diff.png">ΔE heat map</a> · <a href="flicker.png">flicker PNG</a>
            · <a href="solar-terminal.png">solar-clawd's stand-in terminal (masked)</a></p>
            <img class=wide src="diff.png" alt="ΔE">
            """)

        if let motion = r.motion {
            body.append("<h2>Motion</h2><img class=wide src=\"\(motion)\" alt=motion><p class=hint>Frames in motion/.</p>")
        }

        body.append("<h2>Parts</h2>")
        let names = r.regions.keys.sorted { a, b in
            let ia = ComparePart.allCases.firstIndex { $0.rawValue == a } ?? 99, ib = ComparePart.allCases.firstIndex { $0.rawValue == b } ?? 99
            return ia == ib ? a < b : ia < ib
        }
        for name in names {
            body.append("<section><h3>\(escape(name))</h3>")
            body.append("<p class=hint>\(escape(r.regions[name]!.description))</p>")
            body.append("<div class=flick data-a=\"crops/\(name)-cozydev.png\" data-b=\"crops/\(name)-solar.png\"><img src=\"crops/\(name)-cozydev.png\" alt=\"\(name)\"><span class=tag>cozydev</span></div>")
            body.append("<img class=wide src=\"crops/\(name).png\" alt=\"\(name) side by side\">")
            if let m = r.mechanisms.first(where: { $0.part.rawValue == name }) {
                body.append("<div class=mech><div><h4>solar-clawd</h4>\(list(m.solar))</div><div><h4>cozydev</h4>\(list(m.cozydev))</div></div>")
                body.append("<p><b>The difference in the making:</b> \(escape(m.difference))</p>")
            }
            body.append(table(r.rows.filter { $0.part == name }))
            body.append("</section>")
        }
        let shown = Set(names)
        let rest = r.rows.filter { !shown.contains($0.part) }
        if !rest.isEmpty {
            body.append("<h2>Other measurements</h2>")
            body.append(table(rest))
        }
        if let a = r.appDiff {
            body.append("<h2>The app beside the offline shot</h2>")
            body.append(String(format: "<p>Mean ΔE %.2f, %.1f %% of pixels over ΔE 10.</p>", a.meanDeltaE, a.shareOver10 * 100))
            body.append("<div class=flick data-a=\"cozydev.png\" data-b=\"cozydev-offline.png\"><img src=\"cozydev.png\" alt=app><span class=tag>app</span></div>")
            body.append("<img class=wide src=\"app-diff.png\" alt=\"app against shot\"><ul>")
            body.append(a.parts.sorted { $0.key < $1.key }.map { String(format: "<li>%@: ΔE %.2f</li>", escape($0.key), $0.value) }.joined())
            body.append("</ul>")
        }
        if !r.day.isEmpty {
            body.append("<h2>A day in one strip</h2>")
            body += r.day.map { "<img class=wide src=\"\($0)\" alt=day>" }
        }
        if let cost = r.cost {
            body.append("<h2>The price (cozydev)</h2><ul>" + cost.map { "<li>\(escape($0))</li>" }.joined() + "</ul>")
        }
        return """
            <!doctype html><html lang=en><head><meta charset=utf-8><meta name=viewport content="width=device-width, initial-scale=1">
            <title>Lighthouse compared</title><style>
            :root { color-scheme: dark; --bg: #16181d; --fg: #dcdee4; --dim: #8b90a0; --line: #2c3038; --bad: #ff8a7a; }
            body { background: var(--bg); color: var(--fg); font: 14px/1.45 -apple-system, system-ui, sans-serif; margin: 16px; }
            h1 { font-size: 20px; } h2 { margin-top: 32px; border-bottom: 1px solid var(--line); } h3 { margin-bottom: 4px; }
            .moment, .hint { color: var(--dim); } img.wide { max-width: 100%; display: block; margin: 8px 0; image-rendering: pixelated; }
            .flick { position: relative; display: inline-block; cursor: pointer; max-width: 100%; }
            .flick img { max-width: 100%; display: block; image-rendering: pixelated; }
            .tag { position: absolute; top: 6px; left: 6px; background: #000a; padding: 2px 6px; border-radius: 4px; font: 12px Menlo, monospace; }
            table { border-collapse: collapse; margin: 8px 0; font-variant-numeric: tabular-nums; }
            td, th { border: 1px solid var(--line); padding: 3px 8px; text-align: left; vertical-align: top; }
            td.differs, ul.verdicts { color: var(--bad); } td.unmeasured, ul.unmeasured { color: #f0c060; } td.flagged, ul.flagged { color: #b0a0ff; } .mech { display: flex; gap: 24px; flex-wrap: wrap; } .mech > div { flex: 1 1 320px; }
            .mech ul { margin: 4px 0; padding-left: 18px; } code { font: 12px Menlo, monospace; }
            section { margin-bottom: 28px; }
            </style></head><body>
            \(body.joined(separator: "\n"))
            <script>
            const flicks = [...document.querySelectorAll('.flick')]
            function swap(el) {
              const img = el.querySelector('img'), tag = el.querySelector('.tag')
              const showingA = img.getAttribute('src') === el.dataset.a
              img.setAttribute('src', showingA ? el.dataset.b : el.dataset.a)
              tag.textContent = showingA ? (el.dataset.b.includes('offline') ? 'offline shot' : 'solar-clawd') : (el.dataset.b.includes('offline') ? 'app' : 'cozydev')
            }
            flicks.forEach(el => el.addEventListener('click', () => swap(el)))
            let timer = null
            document.addEventListener('keydown', e => {
              if (e.code === 'Space') { e.preventDefault(); flicks.forEach(swap) }
              if (e.code === 'KeyF' && !timer) timer = setInterval(() => flicks.forEach(swap), 400)
            })
            document.addEventListener('keyup', e => { if (e.code === 'KeyF') { clearInterval(timer); timer = null } })
            </script></body></html>
            """
    }

    static func list(_ m: Mechanism) -> String {
        "<ul>" + m.code.map { "<li><code>\(escape($0))</code></li>" }.joined() + m.parameters.map { "<li>\(escape($0))</li>" }.joined() + "</ul>"
    }

    static func table(_ rows: [MeasureRow]) -> String {
        guard !rows.isEmpty else { return "" }
        let before = rows.contains { $0.before != nil }
        var out = "<table><tr><th>measurement</th>" + (before ? "<th>before</th>" : "") + "<th>cozydev</th><th>solar-clawd</th><th>difference</th><th>verdict</th><th>note</th>" + (before ? "<th>change</th>" : "") + "</tr>"
        for row in rows {
            let unit = row.unit.isEmpty ? "" : " " + row.unit
            let c = row.isDeltaE ? "ΔE " + CompareReport.value(row.cozydev) : CompareReport.value(row.cozydev) + unit
            let s = row.isDeltaE ? "" : CompareReport.value(row.solar) + unit
            let d = row.isDeltaE ? "" : row.difference.map { abs($0) < 1 && $0 != 0 ? String(format: "%+.3f", $0) : String(format: "%+.2f", $0) } ?? "–"
            out += "<tr><td>\(escape(row.part == "frame" || row.part.hasPrefix("crop") ? "\(row.part): \(row.label)" : row.label))</td>"
            if before { out += "<td>\(CompareReport.value(row.before))</td>" }
            let cls = row.notMeasured ? "unmeasured" : row.reliability != nil ? "flagged" : row.differs ? "differs" : ""
            out += "<td>\(escape(c))</td><td>\(escape(s))</td><td>\(d)</td><td class=\"\(cls)\">\(escape(row.verdict))</td><td>\(escape(row.notMeasured ? "" : row.note ?? ""))</td>"
            if before { out += "<td>\(row.trend ?? "")</td>" }
            out += "</tr>"
        }
        return out + "</table>"
    }
}
