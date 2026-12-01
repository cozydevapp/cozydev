import CozyCore
import Foundation
import SceneEngine

/// What `measure --contact` adds: who covers him and for how long, which items begin or stop being drawn, and the
/// rests the run promised nothing about but that stand on nothing.
public struct ContactReport: Codable, Equatable {
    /// A span in which one thing covers another, one of them him. Subjects are `man` and `item:<id>`.
    public struct Cover: Codable, Equatable {
        public var front: String, behind: String
        public var from: Double, to: Double
        /// Of his pixels, at the span's most.
        public var share: Double
    }

    public struct Showing: Codable, Equatable {
        public var item: String
        public var tick: Int
        public var seconds: Double
        /// True when the item begins to be drawn, false when it stops.
        public var shown: Bool
        /// The pixels it draws: its mask's on this tick when it begins, the tick before's when it stops.
        public var pixels: Int
        /// Not at the frame's edge and under things in front for less than half of it.
        public var open: Bool
        /// Of `pixels`, those not under things in front: the ones the frame can show changing.
        public var visible: Int
        /// Of its visible pixels, those whose colour in the finished frame differs from the tick before.
        public var changed: Int
        /// `changed` of `visible`; 0 for a thing with no visible pixel.
        public var share: Double
        /// The largest change in luma among the changed pixels, 0 to 1 (Rec. 709 weights on the encoded colour).
        public var lightStep: Double
        /// In the open, but the frame changed over it no more than `ContactMeasures.handoverFloor` allows: something
        /// else drew the same pixels on the tick before. A handover gives no note.
        public var handover: Bool
    }

    public struct Rest: Codable, Equatable {
        public var subject: String
        public var tick: Int
        public var seconds: Double
        /// False when it stands on nothing, and when it was not judged.
        public var rested: Bool
        /// False for him still at a place in a pose the measure does not judge, which is neither `stand` nor `sit`.
        public var judged: Bool
        /// His pose; nil for an item and a thing he set down.
        public var pose: String?
    }

    /// Spans in which an item covers him or he covers it.
    public var covers: [Cover]
    /// Every item that begins or stops being drawn during the run.
    public var showings: [Showing]
    /// Him at the first tick of standing or sitting still at a named place, and, not judged, at the first tick of
    /// each other pose he holds still at one; an item at the tick it is first shown; a thing he set down
    /// (`down:<thing>`) at the first tick it is drawn standing down.
    public var rests: [Rest]

    /// The table as text: of each kind at most the ten largest (covers by their share of his pixels, showings by the
    /// pixels they draw, rests those on nothing first), then how many more. The JSON keeps every one.
    func lines() -> [String] {
        func s(_ seconds: Double) -> String { String(format: "%.2f", seconds) }
        func capped<T>(_ all: [T], by rank: (T, T) -> Bool) -> (shown: [T], more: Int) {
            let kept = all.enumerated().sorted { rank($0.element, $1.element) || (!rank($1.element, $0.element) && $0.offset < $1.offset) }
                .prefix(MotionMeasures.contactCap)
            return (kept.map(\.element), all.count - kept.count)
        }
        var lines = ["contact"]
        let covered = capped(covers) { $0.share > $1.share }
        lines.append("  covers  (front  behind  from  to  share of his pixels)" + (covers.isEmpty ? "  none" : ""))
        for cover in covered.shown {
            lines.append(
                "    \(MotionMeasures.printable(subject: cover.front))  \(MotionMeasures.printable(subject: cover.behind))  "
                    + "\(s(cover.from))  \(s(cover.to))  \(String(format: "%.0f", cover.share * 100)) %")
        }
        if covered.more > 0 { lines.append("    and \(covered.more) more") }
        let shown = capped(showings) { $0.pixels > $1.pixels }
        lines.append(
            "  showings  (item  at  shown or hidden  in the open, or a handover  visible pixels the frame changed)"
                + (showings.isEmpty ? "  none" : ""))
        for showing in shown.shown {
            let open = showing.handover ? "handover" : showing.open ? "open" : "not open"
            lines.append(
                "    \(MotionMeasures.printable(subject: showing.item))  \(s(showing.seconds))  "
                    + "\(showing.shown ? "shown" : "hidden")  \(open)  \(showing.changed) of \(showing.visible) visible")
        }
        if shown.more > 0 { lines.append("    and \(shown.more) more") }
        func onNothing(_ rest: Rest) -> Bool { rest.judged && !rest.rested }
        let rested = capped(rests) { onNothing($0) && !onNothing($1) }
        lines.append("  rests  (who  at  rested)" + (rests.isEmpty ? "  none" : ""))
        for rest in rested.shown {
            let verdict = rest.rested ? "rested" : rest.judged ? "on nothing" : "not judged: pose \(Printable.name(rest.pose ?? ""))"
            lines.append("    \(MotionMeasures.printable(subject: rest.subject))  \(s(rest.seconds))  \(verdict)")
        }
        if rested.more > 0 { lines.append("    and \(rested.more) more") }
        return lines
    }
}

enum ContactMeasures {
    /// How many changed pixels, and what share of a thing's own, a showing in the open may have and still be a
    /// handover rather than a pop.
    struct Floor: Equatable {
        var pixels: Int
        var share: Double
    }

    /// Set on known cases, not guessed (studio fix pass 2, task 11 and its fix round; the table is
    /// `.superpowers/sdd/2026-11-22-studio-fix-pass-2/item-pop-floor.tsv`). The share is of the pixels not under things
    /// in front, which alone can change. Lagoon's 28 handovers in the open that its pixel tests hold (the lantern's
    /// books, the bucket and the castle under it, the crab's empty last drawing) changed at most 104 pixels and at most
    /// 0.524 of their visible ones, the share raised by his new pose over them; the 10 true showings (the contact
    /// fixture's flag and cup in open sky and a bar shown 47 % behind its post, Lagoon's crab coming up and cut off,
    /// its door and its hammock changing) changed at least 2 pixels and at least 0.853. Only the share separates them,
    /// and the floor stands at the middle of that gap, 0.69, rather than at its lower edge: the handovers' share is his
    /// pose over the thing, which a larger pose change can raise, and a true showing changes nearly every pixel it shows
    /// unless its colour meets what was there, so either side has room before it crosses. No count of pixels separates
    /// them (the crab's first drawing is two), so the floor has none.
    static let handoverFloor = Floor(pixels: 0, share: 0.69)

    /// Whether a showing in the open with `changed` of its pixels changed, `share` of its own, is a pop: over the
    /// floor on both counts. With the floor at (0, 0) any changed pixel is one.
    static func isPop(changed: Int, share: Double, floor: Floor = handoverFloor) -> Bool {
        changed > floor.pixels && share > floor.share
    }
}

extension MotionMeasures {
    /// How many of a kind of contact finding a report keeps; the rest are counted in a last line.
    static let contactCap = 10

    /// A run's contact, built tick by tick. Per tick it draws only him, the items whose boxes meet his and the items
    /// whose shown state changed since the tick before, and it reads the finished frame, so that a showing is judged
    /// on what the frame changed.
    struct ContactTracker {
        private struct Span {
            var front: String, behind: String
            var from: Int, last: Int
            var share: Double
        }

        /// A finding before it is written: the pixels its thing draws rank it.
        private struct Note {
            var kind: String, subject: String
            var tick: Int, seconds: Double
            var area: Int
            var rect: PixelRect
            var detail: String
        }

        private var spans: [Span] = []
        private var active: [String: Int] = [:]
        private var drawn: Set<String>?
        private var previous: [String: Thing] = [:]
        private var showings: [ContactReport.Showing] = []
        private var rests: [ContactReport.Rest] = []
        private var notes: [Note] = []
        private var still: (x: Int, feetRow: Int)?
        private var resting = false
        /// The pose he holds still at a place, when it is one the measure does not judge.
        private var unjudged: String?
        /// The thing he set down that has been judged where it stands, until it is no longer down.
        private var judgedDown: String?
        /// The tick before's finished frame, kept on the GPU and read only over a showing, and what each theme layer
        /// had last drawn then: the frame a showing is compared with, and the draws an item that stops is drawn again
        /// from.
        private var frameBefore: StudioRun.KeptFrame?
        private var drawsBefore: [Int: (items: [ItemState], frame: SceneFrame)] = [:]

        private static func key(_ thing: Thing) -> String {
            thing.copy > 0 ? "\(thing.name)#\(thing.copy)" : thing.name
        }

        mutating func add(run: StudioRun, tick: TickState) throws {
            let view = SightView(run: run)
            let frame = try run.keptFrame()
            defer {
                frameBefore = frame
                drawsBefore = [:]
                for layer in run.doc.layers.indices {
                    if let draw = run.lastDraw(layer: layer) { drawsBefore[layer] = draw }
                }
            }
            try covers(view, tick: tick.tick)
            try showings(view, tick: tick, frame: frame)
            try man(view, tick: tick)
            try down(view, tick: tick)
        }

        // MARK: Who covers him

        private mutating func covers(_ view: SightView, tick: Int) throws {
            var found: [(front: String, behind: String, share: Double)] = []
            let his = try view.region(.man)
            if let man = his.masks.first {
                let count = man.alpha.filter(Sight.covers).count
                for thing in view.things where thing.kind == "item" && Self.meets(thing.rect, man.thing.rect) {
                    let item = try view.mask(thing)
                    let shared = Self.shared(man, item)
                    guard shared > 0, count > 0 else { continue }
                    let subject = "item:\(Self.key(thing))"
                    let inFront = thing.order > man.thing.order
                    found.append((
                        inFront ? subject : "man", inFront ? "man" : subject, Double(shared) / Double(count)))
                }
            }
            var now: Set<String> = []
            for cover in found {
                let pair = "\(cover.front)|\(cover.behind)"
                now.insert(pair)
                if let at = active[pair], spans[at].last == tick - 1 {
                    spans[at].last = tick
                    spans[at].share = max(spans[at].share, cover.share)
                } else {
                    active[pair] = spans.count
                    spans.append(Span(front: cover.front, behind: cover.behind, from: tick, last: tick, share: cover.share))
                }
            }
        }

        private static func meets(_ a: PixelRect, _ b: PixelRect) -> Bool {
            a.x < b.maxX && b.x < a.maxX && a.y < b.maxY && b.y < a.maxY
        }

        /// The pixels both masks draw.
        private static func shared(_ a: ThingMask, _ b: ThingMask) -> Int {
            let (r, s) = (a.thing.rect, b.thing.rect)
            var count = 0
            for y in max(r.y, s.y)..<min(r.maxY, s.maxY) {
                for x in max(r.x, s.x)..<min(r.maxX, s.maxX) where a.covers(x: x, y: y) && b.covers(x: x, y: y) { count += 1 }
            }
            return count
        }

        // MARK: What begins and stops being drawn

        private mutating func showings(_ view: SightView, tick: TickState, frame: StudioRun.KeptFrame) throws {
            var now: [String: Thing] = [:]
            for thing in view.things where thing.kind == "item" { now[Self.key(thing)] = thing }
            defer { previous = now }
            // The first tick is what the scene starts with, not something shown. An item listed then with no pixel
            // (a lantern whose first frame is empty) is not yet drawn, so its later lighting is a showing like any.
            guard var drawn, let before = frameBefore else {
                var started = Set<String>()
                for (key, thing) in now where try view.mask(thing).alpha.contains(where: Sight.covers) {
                    started.insert(key)
                }
                drawn = started
                return
            }
            for key in now.keys.sorted() where !drawn.contains(key) {
                let thing = now[key]!
                let mask = try view.mask(thing)
                guard mask.alpha.contains(where: Sight.covers) else { continue }
                drawn.insert(key)
                let (open, covered, under) = try Self.open(thing, mask: mask, view: view)
                record(
                    thing, key: key, shown: true, open: open, covered: covered,
                    change: try Self.change(mask, under: under, now: frame, before: before, run: view.run), tick: tick)
                let pixels = mask.alpha.filter(Sight.covers).count
                let rested = try SightAtom.rests(.item(thing.name), on: nil).holds(view)
                rests.append(ContactReport.Rest(
                    subject: "item:\(key)", tick: tick.tick, seconds: tick.seconds, rested: rested, judged: true, pose: nil))
                if !rested {
                    notes.append(Note(
                        kind: "unsupported", subject: "item:\(key)", tick: tick.tick, seconds: tick.seconds,
                        area: pixels, rect: thing.rect,
                        detail: "\(MotionMeasures.printable(item: key)) is first drawn with nothing in the row under its lowest pixels"))
                }
            }
            for key in drawn.sorted() where now[key] == nil {
                drawn.remove(key)
                guard let thing = previous[key] else { continue }
                // It is judged on the pixels it had: drawn again from the tick before's draw of its layer.
                let mask = try maskBefore(thing, run: view.run)
                let (open, covered, under) = try Self.open(thing, mask: mask, view: view)
                record(
                    thing, key: key, shown: false, open: open, covered: covered,
                    change: try Self.change(mask, under: under, now: frame, before: before, run: view.run), tick: tick)
            }
            self.drawn = drawn
        }

        /// A thing's own pixels as the tick before drew it, from the draw its layer held then.
        private func maskBefore(_ thing: Thing, run: StudioRun) throws -> ThingMask {
            let rect = thing.rect
            guard let layer = run.layerNames.firstIndex(of: thing.layer), let draw = drawsBefore[layer],
                let state = draw.items.first(where: { $0.item == thing.name && $0.copy == thing.copy })
            else {
                throw StudioRunError("the tick before drew no item \(Printable.quoted(thing.name)) in \(Printable.name(thing.layer))")
            }
            let image = try run.itemPixels(layer: layer, state: state, frame: draw.frame, region: rect)
            var alpha = [UInt8](repeating: 0, count: rect.w * rect.h)
            for i in alpha.indices { alpha[i] = image.pixels[4 * i + 3] }
            return ThingMask(thing: thing, alpha: alpha)
        }

        /// What the frame changed over a thing's own pixels since the tick before: its pixels, those of them not
        /// `under` things in front, those of these whose colour differs, and the largest step in luma among them. A
        /// pixel under something in front cannot change in the frame, so it is left out of the visible ones. Only its
        /// box is read from the two frames.
        private static func change(
            _ mask: ThingMask, under: [Bool], now: StudioRun.KeptFrame, before: StudioRun.KeptFrame, run: StudioRun
        ) throws -> Change {
            let rect = mask.thing.rect
            let (a, b) = (try run.frame(now, in: rect), try run.frame(before, in: rect))
            var pixels = 0, visible = 0, changed = 0
            var step = 0.0
            func luma(_ raster: Raster, _ i: Int) -> Double {
                (0.2126 * Double(raster.rgb[i]) + 0.7152 * Double(raster.rgb[i + 1]) + 0.0722 * Double(raster.rgb[i + 2])) / 255
            }
            for y in rect.y..<rect.maxY {
                for x in rect.x..<rect.maxX where mask.covers(x: x, y: y) {
                    pixels += 1
                    let k = (y - rect.y) * rect.w + (x - rect.x)
                    guard !under[k] else { continue }
                    visible += 1
                    let i = 3 * k
                    guard a.rgb[i] != b.rgb[i] || a.rgb[i + 1] != b.rgb[i + 1] || a.rgb[i + 2] != b.rgb[i + 2] else { continue }
                    changed += 1
                    step = max(step, abs(luma(a, i) - luma(b, i)))
                }
            }
            return Change(pixels: pixels, visible: visible, changed: changed, lightStep: step)
        }

        private struct Change {
            var pixels: Int, visible: Int, changed: Int
            var lightStep: Double
        }

        private mutating func record(
            _ thing: Thing, key: String, shown: Bool, open: Bool, covered: Double,
            change: Change, tick: TickState
        ) {
            let share = change.visible == 0 ? 0 : Double(change.changed) / Double(change.visible)
            let pop = open && ContactMeasures.isPop(changed: change.changed, share: share)
            showings.append(ContactReport.Showing(
                item: "item:\(key)", tick: tick.tick, seconds: tick.seconds, shown: shown, pixels: change.pixels,
                open: open, visible: change.visible, changed: change.changed, share: share, lightStep: change.lightStep, handover: open && !pop))
            guard pop else { return }
            notes.append(Note(
                kind: "item-pop", subject: "item:\(key)", tick: tick.tick, seconds: tick.seconds,
                area: change.pixels, rect: thing.rect,
                detail: "\(MotionMeasures.printable(item: key)) \(shown ? "is first drawn" : "stops being drawn") in the open: clear of the "
                    + "frame's edge and \(String(format: "%.0f", covered * 100)) % under things in front; the frame changed "
                    + "\(change.changed) of the \(change.visible) of its \(change.pixels) pixels not under them "
                    + "(\(String(format: "%.0f", share * 100)) %), the largest "
                    + "light step \(String(format: "%.3f", change.lightStep))"))
        }

        /// Whether a showing is in the open: its mask (the tick before's when it is no longer drawn) does not touch
        /// the frame's edge, and less than half of it lies under things in front. And the share that does, and which of
        /// its pixels over its rect, row by row, do.
        private static func open(
            _ thing: Thing, mask: ThingMask, view: SightView
        ) throws -> (open: Bool, covered: Double, under: [Bool]) {
            let rect = thing.rect
            let (width, height) = (view.run.width, view.run.height)
            func drawn(_ x: Int, _ y: Int) -> Bool { mask.covers(x: x, y: y) }
            var edge = false
            for y in rect.y..<rect.maxY where !edge {
                for x in rect.x..<rect.maxX where x == 0 || y == 0 || x == width - 1 || y == height - 1 {
                    if drawn(x, y) {
                        edge = true
                        break
                    }
                }
            }
            var total = 0, under = 0
            var hidden = [Bool](repeating: false, count: rect.w * rect.h)
            var fronts: [ThingMask] = []
            for other in view.things where other.order >= thing.order && other.order != thing.order && meets(other.rect, rect) {
                fronts.append(try view.mask(other))
            }
            for y in rect.y..<rect.maxY {
                for x in rect.x..<rect.maxX where drawn(x, y) {
                    total += 1
                    if fronts.contains(where: { $0.covers(x: x, y: y) }) {
                        under += 1
                        hidden[(y - rect.y) * rect.w + (x - rect.x)] = true
                    }
                }
            }
            let covered = total == 0 ? 0 : Double(under) / Double(total)
            return (!edge && covered < 0.5, covered, hidden)
        }

        // MARK: Him at rest

        private mutating func man(_ view: SightView, tick: TickState) throws {
            guard let man = tick.scene.man, !man.hidden else {
                resting = false
                still = nil
                unjudged = nil
                return
            }
            let judges = man.pose == "stand" || man.pose == "sit"
            let standing = man.place != nil && judges
            let held = still.map { $0.x == man.x && $0.feetRow == man.feetRow } ?? true
            still = (man.x, man.feetRow)
            // Still at a place in another pose (a lantern held up, a rod cast) he is said to be not judged, once a
            // pose, so that the table never says no rest was there to see.
            let other = man.place != nil && held && !judges ? man.pose : nil
            if let other, other != unjudged {
                rests.append(ContactReport.Rest(
                    subject: "man", tick: tick.tick, seconds: tick.seconds, rested: false, judged: false, pose: other))
            }
            unjudged = other
            let now = standing && held
            defer { resting = now }
            guard now, !resting else { return }
            let region = try view.region(.man)
            guard let mask = region.masks.first else { return }
            let rested = try SightAtom.rests(.man, on: nil).holds(view)
            rests.append(ContactReport.Rest(
                subject: "man", tick: tick.tick, seconds: tick.seconds, rested: rested, judged: true, pose: man.pose))
            guard !rested else { return }
            let rect = mask.thing.rect
            notes.append(Note(
                kind: "unsupported", subject: "man", tick: tick.tick, seconds: tick.seconds,
                area: mask.alpha.filter(Sight.covers).count,
                rect: rect,
                detail: "he stands still at \(Printable.name(man.place ?? "")) with nothing in the row under his lowest pixels"))
        }

        // MARK: A thing he set down

        /// A thing set down is judged once, on the first tick it is drawn standing down, as an item is on the tick it is
        /// first shown: the row under its lowest pixels has a pixel of an item, or it stands on nothing and is noted.
        private mutating func down(_ view: SightView, tick: TickState) throws {
            guard let thing = tick.scene.man?.down?.thing else {
                judgedDown = nil
                return
            }
            guard thing != judgedDown else { return }
            let region = try view.region(.down)
            guard let mask = region.masks.first else { return }
            judgedDown = thing
            let subject = "down:\(thing)"
            let rested = try SightAtom.rests(.down, on: nil).holds(view)
            rests.append(ContactReport.Rest(
                subject: subject, tick: tick.tick, seconds: tick.seconds, rested: rested, judged: true, pose: nil))
            guard !rested else { return }
            notes.append(Note(
                kind: "unsupported", subject: subject, tick: tick.tick, seconds: tick.seconds,
                area: mask.alpha.filter(Sight.covers).count, rect: mask.thing.rect,
                detail: "\(Printable.name(thing)), set down, stands with nothing in the row under its lowest pixels"))
        }

        // MARK: The report

        /// The table, and the findings: of each kind at most the ten largest, then a line saying how many more.
        func report() -> (ContactReport, [MotionFinding]) {
            let covers = spans.map { span in
                ContactReport.Cover(
                    front: span.front, behind: span.behind, from: Double(span.from) / MotionMeasures.perSecond,
                    to: Double(span.last + 1) / MotionMeasures.perSecond, share: span.share)
            }
            var findings: [MotionFinding] = []
            for kind in ["item-pop", "unsupported"] {
                let all = notes.filter { $0.kind == kind }
                let kept = all.enumerated().sorted { a, b in
                    a.element.area != b.element.area ? a.element.area > b.element.area : a.offset < b.offset
                }.prefix(MotionMeasures.contactCap).sorted { $0.offset < $1.offset }.map(\.element)
                for note in kept {
                    findings.append(MotionFinding(
                        kind: kind, subject: note.subject, tick: note.tick, seconds: note.seconds, lasted: 1,
                        rect: note.rect, value: Double(note.area), floor: nil, severity: "note", detail: note.detail))
                }
                if all.count > kept.count {
                    findings.append(MotionFinding(
                        kind: kind, subject: "frame", tick: nil, seconds: nil, lasted: 1, rect: nil,
                        value: Double(all.count - kept.count), floor: nil, severity: "note",
                        detail: "and \(all.count - kept.count) more"))
                }
            }
            return (ContactReport(covers: covers, showings: showings, rests: rests), findings)
        }
    }
}
