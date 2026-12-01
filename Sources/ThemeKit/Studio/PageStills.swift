import CozyCore
import Foundation

/// What the page's script needs to name the thing under a click in one whole frame: the things of its tick, front to
/// back, each with the reference it is named by and its own pixels. Written into the page as JSON; `page.js`'s
/// `pageHit` is its only reader.
struct StillThings: Codable, Equatable {
    var tick: Int
    var theme: String
    var things: [Entry]

    struct Entry: Codable, Equatable {
        /// "theme.js:31 item:mug", or "man pose:walk", or "item 3" for a name that is not plain.
        var ref: String
        /// The whole chain of the plate's or flipbook's rows, innermost first; nil when the map has none.
        var chain: String?
        /// x, y, width, height in the frame's pixels.
        var rect: [Int]
        /// Run lengths over the rect, row by row, the first of pixels it left empty, then drawn, then empty again.
        var mask: [Int]
    }

    /// The things the run drew at its last tick, front to back. `map` is nil when the scene has no readable source map:
    /// a thing is then named without a row.
    static func read(run: StudioRun, tick: Int, map: SourceMap?) -> StillThings {
        let back = Sight.things(run: run)
        var entries: [Entry] = []
        let pose = run.ticks.last?.scene.man?.pose
        for (n, thing) in back.enumerated() {
            guard let mask = try? Sight.mask(of: thing, run: run) else { continue }
            var row: String?
            var chain: String?
            if thing.kind == "item", let source = thing.source, let map {
                let kind = run.doc.plates[source] != nil ? "plate" : "flipbook"
                let rows = map.chain(kind: kind, name: source)
                if let first = rows.first { row = map.shown(chain: [first]) }
                if !rows.isEmpty { chain = map.shown(chain: rows) }
            }
            let ref: String
            if thing.kind == "item" {
                let named = plain(thing.name) ? "item:\(thing.name)" : "item \(n + 1)"
                ref = [row, named].compactMap { $0 }.joined(separator: " ")
            } else if thing.kind == "man" {
                ref = pose.flatMap { plain($0) ? "man pose:\($0)" : nil } ?? "man"
            } else {
                ref = plain(thing.kind) ? thing.kind : "figure \(n + 1)"
            }
            let rect = thing.rect
            entries.append(Entry(ref: ref, chain: chain, rect: [rect.x, rect.y, rect.w, rect.h], mask: runs(mask.alpha)))
        }
        return StillThings(tick: tick, theme: plain(run.doc.name) ? run.doc.name : "theme", things: entries.reversed())
    }

    /// Whether a name is printed as it is: `Printable.name`'s rule.
    static func plain(_ name: String) -> Bool { Printable.name(name) == name }

    /// A mask's alpha as run lengths of pixels it did not draw and did, alternating, from not drawn.
    static func runs(_ alpha: [UInt8]) -> [Int] {
        var runs: [Int] = []
        var drawn = false
        var length = 0
        for value in alpha {
            if Sight.covers(value) != drawn {
                runs.append(length)
                drawn.toggle()
                length = 0
            }
            length += 1
        }
        runs.append(length)
        return runs
    }
}
