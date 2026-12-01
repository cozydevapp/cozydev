import Foundation
import ImageIO

/// The page's markup: the stylesheet, the layout and the two switches' script of the follow-up's last page generator
/// (`.superpowers/sdd/2026-11-11-follow-up/plank/page4.py`), filled from what `Page.make` ran. Every text that comes
/// from the spec or from a theme goes through `escape`; the fixed text is Swedish.
public enum PageHTML {
    /// The text with `&`, `<`, `>`, `"` and `'` written as entities, so that it reads as text in an element and in a
    /// quoted attribute.
    public static func escape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for character in text {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default: out.append(character)
            }
        }
        return out
    }

    // MARK: What the page shows

    /// One cell: its label, the picture shown by day and, for a row with a night, by night.
    struct Cell {
        var label: String
        var day: Picture
        var night: Picture?
        /// Close views beside the whole frame the cell shows.
        var views: [Picture] = []
        /// The pixels of the shown picture that differ from the first column's of the same row, white on transparent;
        /// nil for the first column and for a picture that is not a still.
        var mask: Picture?
    }

    /// One row: what it is called, its note, what the moment should read as and what it forces, and its cells.
    struct Row {
        var heading: String
        var moment: String
        var night: String?
        var note: String?
        /// Why the row's moment waits for the task that rewrites it, when it does.
        var waits: String? = nil
        var staged: Bool
        var reads: [String]
        var forced: [String]
        var nightForced: [String]?
        var cells: [Cell]
        var question: String?
        /// The row's options, its columns' by default.
        var options: [PageSpec.Row.Option] = []
        var proposal: String?
        /// Whether the options are listed: when the row asks, has its own, or has a proposal.
        var showOptions = false
    }

    /// One column's gates, as lines of a word and what it is.
    struct Gates {
        var title: String
        var lines: [(String, String)]
    }

    /// One column's cell in the difference row: the reference column's, or another's pictures against it, each with its
    /// line; none when no pixel differs.
    struct Difference {
        var letter: String
        var title: String
        var reference: Bool
        var pictures: [(picture: Picture, text: String)]
        /// The tick that differs most, of the `compared` ticks over the watch; nil for a one-tick comparison.
        var tick: Int?
        var compared = 1
    }

    /// A clip's mp4 and what stands in its place in the copy with every picture inside: its first sheet, and its file's
    /// name from the page's folder.
    struct Movie {
        var sheet: Picture
        var name: String
    }

    struct Model {
        var spec: PageSpec
        /// Each column's whole frame of the first row's moment.
        var wholes: [Picture]
        var firstMoment: String
        var rows: [Row]
        var gates: [Gates]
        /// Empty for a page of one column.
        var differences: [Difference]
        /// Written into the page as JSON for its script.
        var key: PageAnswerKey?
        /// The things of each whole frame's tick by the picture's path, for the page's clicks.
        var stills: [String: StillThings] = [:]
        /// Each mp4 by its path.
        var movies: [String: Movie] = [:]
    }

    // MARK: The page

    /// The page with each picture's `src` as `source` gives it: a path beside the page, or a data URI. With `movies`,
    /// an mp4 is played in place; without, its first sheet stands there and a line names its file.
    static func page(_ model: Model, movies: Bool = true, source: (Picture) throws -> String) throws -> String {
        let spec = model.spec
        let e = escape
        // Each frame's things are written once, in a JSON block beside its first picture; a picture of the same frame
        // names the same block.
        var blocks: [String: StillThings] = [:]
        func image(_ picture: Picture, alt: String, full: Bool = false, flip: Int? = nil, mask: Picture? = nil, borrowed: Bool = false) throws -> String {
            if picture.path.hasSuffix(".mp4") {
                guard movies else {
                    guard let movie = model.movies[picture.path] else {
                        throw StudioError("the movie \(picture.path) has no sheet to stand in its place")
                    }
                    return try image(movie.sheet, alt: alt)
                        + #"<p class="note">Klippet är en film och spelas bara på sidan bredvid bilderna: "#
                        + #"<code>\#(e(movie.name))</code> i sidans mapp. Här står dess första ark.</p>"#
                }
                // Shown as large as the moving PNG at a pixel a point would be; the file is magnified, so that at 2×
                // on a Retina screen a pixel of it is a pixel of the screen.
                let size = picture.rect.map {
                    #" width="\#($0.w)" height="\#($0.h)" style="width: calc(\#($0.w)px * var(--zoom, 1))""#
                } ?? ""
                return #"<video src="\#(try source(picture))"\#(size) autoplay loop muted playsinline"#
                    + #" aria-label="\#(e(alt))" title="\#(e(picture.line))"></video>"#
            }
            // A clip whose moving picture could not be made shows its first sheet, and says why.
            let unmade = picture.kind == "sheet"
                ? picture.note.map { #"<p class="note">Ingen rörlig bild: \#(e($0))</p>"# } ?? "" : ""
            let size = pixelSize(picture.path)
            let width = size.map { #" width="\#($0.width)" height="\#($0.height)""# } ?? ""
            // A cell is shown a picture pixel a CSS pixel at 1×, as page4 showed its cuts; the switch doubles it.
            let style = full ? "" : size.map { #" style="width: calc(\#($0.width)px * var(--zoom, 1))""# } ?? ""
            // A whole frame says where he is, in its pixels, so that the page can ring him.
            let man = picture.kind == "whole" ? picture.rect.map { #" data-man="\#($0.x),\#($0.y),\#($0.w),\#($0.h)""# } ?? "" : ""
            var things = ""
            var block = ""
            if picture.kind == "whole" || picture.kind == "zoom", let still = model.stills[picture.path] {
                // The same frame's things are written once, whichever of its pictures come first.
                let id = blocks.first { $0.value == still }?.key ?? "things-\(blocks.count + 1)"
                if blocks[id] == nil {
                    blocks[id] = still
                    block = Self.jsonBlock(still, id: id)
                }
                things = #" data-things="\#(id)""#
                // A zoom says where its region begins, its scale and its ruler's band, so a click maps back to the frame.
                if picture.kind == "zoom", let rect = picture.rect {
                    things += #" data-zoom="\#(rect.x),\#(rect.y),\#(picture.scale),\#(Pictures.rulerBand)""#
                }
            }
            // A still that flips says which column it stands in, and a stacked one which mask goes with it.
            var flips = flip.map { #" data-flip="\#($0)""# } ?? ""
            if let mask { flips += #" data-mask="\#(try source(mask))""# }
            // A borrowed picture has no source of its own: the page's script takes its grid picture's, so that a
            // standalone page holds the file once.
            let src = borrowed ? "" : #" src="\#(try source(picture))""#
            return #"<img\#(src)\#(width)\#(style)\#(man)\#(things)\#(flips) alt="\#(e(alt))" title="\#(e(picture.line))">"#
                + block + unmade
        }

        var differences = ""
        if !model.differences.isEmpty {
            let first = model.differences[0]
            differences += "<h3>Skillnad mot \(e(first.letter))</h3>"
            differences += #"<p class="note"><code>\#(e(model.firstMoment))</code> vid samma tick som hela bilderna. "#
                + "Varje variant mot \(e(first.title)): inramat där pixlarna skiljer, och det största området förstorat.</p>"
            differences += #"<div class="grid">"#
            for cell in model.differences {
                differences += #"<figure id="skillnad-\#(e(cell.letter))"><figcaption>\#(e(cell.title))</figcaption>"#
                if cell.reference {
                    differences += #"<p class="note">Det de andra jämförs med.</p>"#
                } else if cell.pictures.isEmpty {
                    differences += #"<p class="note">ingen synlig skillnad</p>"#
                } else {
                    if let tick = cell.tick {
                        differences += #"<p class="note">Störst skillnad vid tick \#(tick) (\#(Check.seconds(Double(tick) / StudioRun.perSecond)) s), av \#(cell.compared) jämförda.</p>"#
                    }
                    for (picture, text) in cell.pictures {
                        differences += (try image(picture, alt: cell.letter + " mot " + first.letter))
                            + #"<p class="note">\#(e(text))</p>"#
                    }
                }
                differences += "</figure>"
            }
            differences += "</div>\n"
        }

        var full = ""
        for (column, whole) in zip(spec.columns, model.wholes) {
            let text = column.text.map { " · " + e($0) } ?? ""
            full += #"<figure class="full"><figcaption><b>\#(e(column.title))</b>\#(text)</figcaption>"#
                + (try image(whole, alt: column.title + ", hela bilden", full: true)) + "</figure>\n"
        }

        var head = ""
        for column in spec.columns {
            let tag = column.tag.map { #" <span class="tag">\#(e($0))</span>"# } ?? ""
            head += #"<div class="col"><h2>\#(e(column.title))\#(tag)</h2>"#
            if let text = column.text { head += "<p>\(e(text))</p>" }
            if let values = column.values, !values.isEmpty {
                head += #"<dl class="values">"# + values.sorted { $0.key < $1.key }.map {
                    "<dt>\(e(ThemeValue.printed($0.key)))</dt><dd>\(e($0.value.shown))</dd>"
                }.joined() + "</dl>"
            }
            let facts = (column.facts ?? []).filter { !$0.isEmpty }
            if !facts.isEmpty {
                head += "<dl>" + facts.map { "<dt>\(e($0[0]))</dt><dd>\(e($0.dropFirst().joined(separator: " ")))</dd>" }.joined() + "</dl>"
            }
            head += "</div>"
        }

        var body = ""
        var anyStack = false
        for (r, row) in model.rows.enumerated() {
            body += #"<section data-row="\#(r + 1)">"#
            let staged = row.staged ? #" <span class="tag">Uppställd</span>"# : ""
            body += "<h3>\(e(row.heading))\(staged)</h3>"
            if let note = row.note { body += #"<p class="note">\#(e(note))</p>"# }
            let night = row.night.map { " · natt: <code>\(e($0))</code>" } ?? ""
            body += #"<p class="note"><code>\#(e(row.moment))</code>\#(night)</p><dl>"#
            if let waits = row.waits { body += "<dt>Väntar</dt><dd>" + e(waits) + "</dd>" }
            if !row.reads.isEmpty { body += "<dt>Läs som</dt><dd>" + row.reads.map(e).joined(separator: "<br>") + "</dd>" }
            body += "<dt>Tvingat</dt><dd>" + row.forced.map(e).joined(separator: " · ") + "</dd>"
            if let forced = row.nightForced {
                body += "<dt>Tvingat om natten</dt><dd>" + forced.map(e).joined(separator: " · ") + "</dd>"
            }
            body += "</dl>"
            if let question = row.question { body += #"<p class="question"><b>\#(e(question))</b></p>"# }
            func radio(_ option: PageSpec.Row.Option) -> String {
                #"<input type="radio" name="pick-\#(r + 1)" value="\#(e(option.id))" data-pick="\#(r + 1)"> <b>\#(e(option.id))</b> "#
                    + e(option.text)
                    + (option.id == row.proposal ? #" <span class="tag">Förslag</span>"# : "")
            }
            if row.showOptions {
                body += #"<ul class="options">"#
                for option in row.options {
                    body += #"<li data-option="\#(e(option.id))"><label>\#(radio(option))</label></li>"#
                }
                body += "</ul>"
            } else {
                body += #"<p class="pick">"# + row.options.map { "<label>\(radio($0))</label>" }.joined(separator: " ") + "</p>"
            }
            // A row of stills in two or more columns can be flipped in place: its stack holds each column's picture.
            let stacked = row.cells.count > 1 && row.cells.allSatisfy { $0.day.kind == "whole" || $0.day.kind == "zoom" }
            anyStack = anyStack || stacked
            body += #"<div class="grid">"#
            for (c, cell) in row.cells.enumerated() {
                body += "<figure><figcaption>\(e(cell.label))</figcaption>"
                // The still a flip works on sits in a frame that holds the mask and the ring over it.
                func shown(_ picture: Picture, alt: String) throws -> String {
                    guard stacked else { return try image(picture, alt: alt) }
                    return #"<span class="still">"# + (try image(picture, alt: alt, flip: c))
                        + #"<img class="maskimg" alt="" hidden><span class="ring" hidden></span></span>"#
                }
                if let night = cell.night {
                    body += #"<span class="day">\#(try shown(cell.day, alt: cell.label + ", dag"))</span>"#
                        + #"<span class="night">\#(try image(night, alt: cell.label + ", natt"))</span>"#
                } else {
                    body += try shown(cell.day, alt: cell.label)
                }
                for (k, view) in cell.views.enumerated() {
                    body += try image(view, alt: cell.label + ", närbild \(k + 1)")
                }
                body += "</figure>"
            }
            body += "</div>\n"
            if stacked {
                body += #"<div class="stack" data-stack="\#(r + 1)" hidden>"#
                for cell in row.cells { body += try image(cell.day, alt: cell.label, mask: cell.mask, borrowed: true) }
                body += "</div>"
            }
            body += #"<textarea data-note="\#(r + 1)" rows="2" placeholder="Anteckning till rad \#(r + 1)" aria-label="Anteckning till rad \#(r + 1)"></textarea></section>"#
        }

        var gates = ""
        for column in model.gates {
            gates += #"<div class="col"><h2>\#(e(column.title))</h2><dl>"#
            gates += column.lines.map { "<dt>\(e($0.0))</dt><dd>\(e($0.1))</dd>" }.joined()
            gates += "</dl></div>"
        }

        let hasNight = model.rows.contains { $0.night != nil }
        let dayNight = hasNight
            ? #"<span><button data-t="day" aria-pressed="true">Dag</button><button data-t="night" aria-pressed="false">Natt</button></span>"#
            : ""
        let intro = (spec.intro ?? []).map { "<p>\(e($0))</p>" }.joined(separator: "\n")
        let closing = spec.closing.map { lines in
            "<h3>Vad jag såg och vad jag är osäker på</h3>\n<ul>\n" + lines.map { "<li>\(e($0))</li>" }.joined(separator: "\n")
                + "\n</ul>"
        } ?? ""

        let flipHint = """
            <p class="note">Klicka på en stillbild för att välja den. <b>f</b> byter till samma rad i nästa kolumn, på samma ställe. \
            <b>d</b> lägger det som skiljer mot första kolumnen över bilden som mask. <b>m</b> ringar in honom i hela bilder. \
            <b>Esc</b> släpper. Växlingen visar vad som ändrats, inte vilken som är bäst.</p>
            """
        let pageScript = try Self.pageScript()
        return """
            <!doctype html>
            <html lang="sv"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
            <title>\(e(spec.title))</title>
            <style>
            \(stylesheet)
            </style></head><body class="z2"><main style="--n: \(spec.columns.count)">
            <h1>\(e(spec.title))</h1>
            \(intro)
            <p class="note">Allt på sidan är riktiga bilder ur motorn, körda tick för tick som appen ritar. Hela bilderna är en pixel en scenpixel, visade 960 px breda. Utsnitten är förstorade med ett helt tal och visas en bildpunkt en CSS-punkt i 1× (2 px per punkt på en Retina-skärm), eller dubbelt i 2×.</p>
            \(differences)
            <h3>Hela bilden</h3>
            <p class="note">Titta här först: <code>\(e(model.firstMoment))</code> i varje variant.</p>
            \(full)
            <div class="bar">
            \(dayNight)
            <span><button data-z="1" aria-pressed="false">1×</button><button data-z="2" aria-pressed="true">2×</button></span>
            </div>
            \(anyStack ? flipHint : "")
            <div class="cols">\(head)</div>
            \(body)
            <h3>Ditt svar</h3>
            <p class="note">Frågor ställer du i chatten; här samlas valen. Ett klick i en hel bild lägger en hänvisning i radens anteckning, ett klick till på samma punkt går en sak bakåt.</p>
            <textarea id="answer-free" rows="3" placeholder="Fritt" aria-label="Fritt"></textarea>
            <div class="bar answer"><button id="take-proposals">Ta dina förslag</button><button id="copy-answer">Kopiera svaret</button></div>
            <textarea id="answer-text" rows="8" readonly aria-label="Svaret"></textarea>
            <h3>Grindarna</h3>
            <div class="cols">\(gates)</div>
            \(closing)
            </main>\(keyScript(model.key))
            <script>
            \(script)
            \(pageScript)
            </script></body></html>

            """
    }

    /// A still's things as a JSON block the page's script reads, written as the key is.
    static func jsonBlock(_ still: StillThings, id: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(still) else { return "" }
        let json = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "<", with: "\\u003c")
        return #"<script type="application/json" id="\#(id)">"# + json + "</script>"
    }

    /// `page.js`, from ThemeKit's resources: the answer, the hit and the page's wiring.
    static func pageScript() throws -> String {
        guard let url = Bundle.module.url(forResource: "page", withExtension: "js"),
            let source = try? String(contentsOf: url, encoding: .utf8)
        else { throw StudioError("ThemeKit's page.js is missing from its resources") }
        return source
    }

    /// The answer key as a JSON block the page's script reads; `<` is written \u003c, so that no text in it can end the
    /// block.
    static func keyScript(_ key: PageAnswerKey?) -> String {
        guard let key else { return "" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(key) else { return "" }
        let json = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "<", with: "\\u003c")
        return #"<script type="application/json" id="answer-key">"# + json + "</script>"
    }

    /// page4's stylesheet: its `:root` colours for light and dark and its rules, the grids taking as many columns as
    /// the page has (`--n`) where page4 had four.
    static let stylesheet = """
        :root { --bg: #f4f1ea; --fg: #1c1d2e; --dim: #5d5f76; --line: #d8d3c6; --card: #fffdf8; --accent: #2e3192; }
        @media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) { --bg: #12142a; --fg: #ece9e0; --dim: #a3a5bd; --line: #2b2e52; --card: #1a1d3a; --accent: #9fa4ff; } }
        :root[data-theme="dark"] { --bg: #12142a; --fg: #ece9e0; --dim: #a3a5bd; --line: #2b2e52; --card: #1a1d3a; --accent: #9fa4ff; }
        * { box-sizing: border-box; }
        body { margin: 0; padding: 20px 16px 60px; background: var(--bg); color: var(--fg); font: 15px/1.5 -apple-system, system-ui, sans-serif; }
        main { max-width: 1240px; margin: 0 auto; }
        h1 { font-size: 24px; margin: 0 0 6px; } h2 { font-size: 16px; margin: 0 0 6px; } h3 { font-size: 15px; margin: 28px 0 2px; }
        p, li { margin: 0 0 8px; max-width: 75ch; } ul { padding-left: 20px; margin: 0 0 8px; } .note, .where, dt { color: var(--dim); font-size: 13px; }
        .tag { font-weight: 500; font-size: 12px; color: var(--accent); border: 1px solid var(--accent); border-radius: 9px; padding: 0 7px; white-space: nowrap; }
        .bar { position: sticky; top: 0; z-index: 2; background: var(--bg); padding: 8px 0; margin: 10px 0; border-bottom: 1px solid var(--line); display: flex; gap: 18px; flex-wrap: wrap; }
        .bar span { display: inline-flex; gap: 4px; align-items: center; }
        button { font: inherit; color: var(--fg); background: var(--card); border: 1px solid var(--line); border-radius: 6px; padding: 4px 12px; cursor: pointer; }
        button[aria-pressed="true"] { background: var(--accent); color: var(--bg); border-color: var(--accent); }
        .grid, .cols { display: grid; grid-template-columns: repeat(var(--n, 4), minmax(0, 1fr)); gap: 12px; margin-bottom: 10px; }
        .col { background: var(--card); border: 1px solid var(--line); border-radius: 8px; padding: 12px; }
        dl { display: grid; grid-template-columns: auto 1fr; gap: 0 10px; margin: 0 0 6px; font-size: 13px; } dd { margin: 0; }
        figure { margin: 0; overflow: hidden; } figcaption { font-size: 12px; color: var(--dim); margin-bottom: 3px; }
        img, video { display: block; width: calc(150px * var(--zoom, 1)); max-width: 100%; height: auto; image-rendering: pixelated; border-radius: 3px; }
        .full { margin: 0 0 18px; } .full img { width: 960px; } .full figcaption { font-size: 14px; color: var(--fg); }
        body.z2 { --zoom: 2; }
        textarea { display: block; width: 100%; max-width: 75ch; font: 13px/1.4 ui-monospace, monospace; color: var(--fg); background: var(--card); border: 1px solid var(--line); border-radius: 6px; padding: 6px 8px; margin: 4px 0 8px; }
        .answer { position: static; border: 0; padding: 0; margin: 4px 0 8px; } .pick label, .options label { cursor: pointer; margin-right: 10px; } img[data-things] { cursor: crosshair; }
        [hidden] { display: none !important; }
        .still { position: relative; display: block; width: fit-content; max-width: 100%; } .still.sel { outline: 2px solid var(--accent); outline-offset: 2px; }
        .still .maskimg { position: absolute; left: 0; top: 0; width: 100%; height: 100%; max-width: none; border-radius: 0; pointer-events: none; }
        .still .ring { position: absolute; border: 2px solid var(--accent); border-radius: 50%; pointer-events: none; box-shadow: 0 0 0 1px var(--bg); }
        body:not(.isnight) .night, body.isnight .day { display: none; }
        @media (max-width: 900px) { .grid, .cols { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
        """

    /// page4's script for the two switches, Dag/Natt and 1×/2×.
    static let script = """
        for (const b of document.querySelectorAll(".bar:not(.answer) button")) b.onclick = () => {
          if (b.dataset.t) document.body.classList.toggle("isnight", b.dataset.t === "night");
          if (b.dataset.z) document.body.classList.toggle("z2", b.dataset.z === "2");
          for (const o of b.parentNode.children) o.setAttribute("aria-pressed", o === b);
        };
        """

    /// A picture file's width and height in pixels, its first frame's for a moving one.
    static func pixelSize(_ path: String) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return (width, height)
    }
}
