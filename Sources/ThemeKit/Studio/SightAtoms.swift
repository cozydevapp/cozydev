import CozyCore
import Foundation

/// An atom of a moment's `expect` that the tool sees with its masks (`Sight`) and the app cannot: a thing shown, two
/// things that cover one another, keep clear of one another, meet, or one that rests on another. It is written as
/// the state's atoms are, with `not-` in front of it for the opposite, which is the caller's to read.
public enum SightAtom: Equatable {
    /// A side of an atom: written `man`, `down` for the thing he set down, an item's id, or `@` and a place's name.
    public enum Side: Equatable {
        case man, down, item(String), place(String)

        init?(_ text: String) {
            if text == "man" {
                self = .man
            } else if text == "down" {
                self = .down
            } else if text.hasPrefix("@") {
                let name = String(text.dropFirst())
                guard SightAtom.plain(name) else { return nil }
                self = .place(name)
            } else {
                guard SightAtom.plain(text) else { return nil }
                self = .item(text)
            }
        }

        var text: String {
            switch self {
            case .man: "man"
            case .down: "down"
            case .item(let id): id
            case .place(let name): "@" + name
            }
        }

        var isPlace: Bool {
            if case .place = self { true } else { false }
        }
    }

    /// `shown:<item>`: the item has a pixel in what its layer drew.
    case shown(String)
    /// `over:<front>:<behind>`: they share a pixel, and at every pixel they share the first is drawn in front.
    case over(Side, Side)
    /// `clear:<a>:<b>`: both are drawn and they share no pixel.
    case clear(Side, Side)
    /// `meets:<a>:<b>`: a pixel of one lies within one pixel of a pixel of the other; a place is its point.
    case meets(Side, Side)
    /// `rests:<a>`: the row under a's lowest pixels has a pixel of another item. `rests:<a>:<b>`: in that row, under
    /// one of those pixels, b is the thing drawn in front, so a thing drawn behind what a stands on does not count.
    case rests(Side, on: Side?)

    /// Letters, digits, `-` and `_`: what `Printable.name` prints as it is, so that no atom needs a quote.
    fileprivate static func plain(_ name: String) -> Bool { !name.isEmpty && Printable.name(name) == name }

    /// An atom of the five, without a `not-`; nil for anything else.
    public init?(_ atom: String) {
        let parts = atom.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard let word = parts.first else { return nil }
        switch (word, parts.count) {
        case ("shown", 2):
            guard Self.plain(parts[1]) else { return nil }
            self = .shown(parts[1])
        case ("over", 3), ("clear", 3), ("meets", 3):
            guard let a = Side(parts[1]), let b = Side(parts[2]) else { return nil }
            // A place has no place in the draw order, and two points cannot cover or meet anything.
            guard !(a.isPlace && b.isPlace), word != "over" || !(a.isPlace || b.isPlace) else { return nil }
            self = word == "over" ? .over(a, b) : word == "clear" ? .clear(a, b) : .meets(a, b)
        case ("rests", 2):
            guard let a = Side(parts[1]), !a.isPlace else { return nil }
            self = .rests(a, on: nil)
        case ("rests", 3):
            // A point has no pixels to rest on, and nothing rests on itself.
            guard let a = Side(parts[1]), let b = Side(parts[2]), !a.isPlace, !b.isPlace, a != b else { return nil }
            self = .rests(a, on: b)
        default:
            return nil
        }
    }

    /// An atom with its `not-` if it has one: the atom and whether it is turned round.
    public static func parse(_ text: String) -> (atom: SightAtom, negated: Bool)? {
        let negated = text.hasPrefix("not-")
        guard let atom = SightAtom(negated ? String(text.dropFirst(4)) : text) else { return nil }
        return (atom, negated)
    }

    /// The atom as it is written.
    public var text: String {
        switch self {
        case .shown(let id): "shown:\(id)"
        case .over(let a, let b): "over:\(a.text):\(b.text)"
        case .clear(let a, let b): "clear:\(a.text):\(b.text)"
        case .meets(let a, let b): "meets:\(a.text):\(b.text)"
        case .rests(let a, let b): "rests:\(a.text)" + (b.map { ":\($0.text)" } ?? "")
        }
    }

    /// The items and the places the atom names, for a lint to find in the doc.
    public var items: [String] {
        sides.compactMap { if case .item(let id) = $0 { id } else { nil } }
    }

    public var places: [String] {
        sides.compactMap { if case .place(let name) = $0 { name } else { nil } }
    }

    /// Whether a side is the thing he set down, which a theme's item called `down` would be mistaken for.
    public var namesDown: Bool { sides.contains(.down) }

    private var sides: [Side] {
        switch self {
        case .shown(let id): [.item(id)]
        case .over(let a, let b), .clear(let a, let b), .meets(let a, let b): [a, b]
        case .rests(let a, let b): [a] + (b.map { [$0] } ?? [])
        }
    }

    /// Whether the atom holds at the run's last tick. The run must have been made with draws.
    public func holds(run: StudioRun) throws -> Bool {
        try holds(SightView(run: run))
    }

    func holds(_ view: SightView) throws -> Bool {
        switch self {
        case .shown(let id):
            return try !view.region(.item(id)).isEmpty
        case .over(let front, let behind):
            let (a, b) = (try view.region(front), try view.region(behind))
            var shared = false
            for x in a.masks {
                for y in b.masks where x.thing.order != y.thing.order && Self.overlap(x, y) {
                    shared = true
                    if x.thing.order < y.thing.order { return false }
                }
            }
            return shared
        case .clear(let first, let second):
            let (a, b) = (try view.region(first), try view.region(second))
            // A thing that is not drawn keeps clear of nothing: a hidden flag would otherwise clear every post.
            guard !a.isEmpty, !b.isEmpty else { return false }
            return !Self.touch(a, b, reach: 0)
        case .meets(let first, let second):
            return Self.touch(try view.region(first), try view.region(second), reach: 1)
        case .rests(let side, nil):
            return try rests(view.region(side), view)
        case .rests(let side, let base?):
            return try rests(view.region(side), on: base, view)
        }
    }

    // MARK: Reading

    private static func overlap(_ a: ThingMask, _ b: ThingMask) -> Bool {
        near(a, b, reach: 0)
    }

    /// Whether a pixel of one lies within `reach` pixels of a pixel of the other, on either axis.
    private static func touch(_ a: SightView.Region, _ b: SightView.Region, reach: Int) -> Bool {
        for x in a.masks {
            for y in b.masks where x.thing.order != y.thing.order && near(x, y, reach: reach) { return true }
            for point in b.points where near(x, point: point, reach: reach) { return true }
        }
        for x in b.masks {
            for point in a.points where near(x, point: point, reach: reach) { return true }
        }
        return false
    }

    private static func near(_ a: ThingMask, _ b: ThingMask, reach: Int) -> Bool {
        let rect = a.thing.rect, other = b.thing.rect.grown(reach)
        let x0 = max(rect.x, other.x), x1 = min(rect.maxX, other.maxX)
        let y0 = max(rect.y, other.y), y1 = min(rect.maxY, other.maxY)
        guard x0 < x1, y0 < y1 else { return false }
        for y in y0..<y1 {
            for x in x0..<x1 where a.covers(x: x, y: y) && near(b, x: x, y: y, reach: reach) { return true }
        }
        return false
    }

    private static func near(_ a: ThingMask, point: (x: Int, y: Int), reach: Int) -> Bool {
        near(a, x: point.x, y: point.y, reach: reach)
    }

    private static func near(_ mask: ThingMask, x: Int, y: Int, reach: Int) -> Bool {
        for dy in -reach...reach {
            for dx in -reach...reach where mask.covers(x: x + dx, y: y + dy) { return true }
        }
        return false
    }

    /// The row of a region's lowest pixels and the columns, left to right and each once, where it draws one in that
    /// row; nil for a region that draws nothing.
    static func lowest(_ region: SightView.Region) -> (row: Int, columns: [Int])? {
        var lowest = -1
        var columns: [Int] = []
        for mask in region.masks {
            let rect = mask.thing.rect
            for y in stride(from: rect.maxY - 1, through: max(rect.y, lowest), by: -1) {
                let hit = (rect.x..<rect.maxX).filter { mask.covers(x: $0, y: y) }
                guard !hit.isEmpty else { continue }
                if y > lowest { (lowest, columns) = (y, hit) } else { columns += hit }
                break
            }
        }
        guard lowest >= 0 else { return nil }
        return (lowest, Array(Set(columns)).sorted())
    }

    /// Whether the row under the side's lowest pixels has a pixel of another item.
    private func rests(_ region: SightView.Region, _ view: SightView) throws -> Bool {
        guard let (lowest, columns) = Self.lowest(region) else { return false }
        let own = Set(region.masks.map(\.thing.order))
        let under = lowest + 1
        for thing in view.things where thing.kind == "item" && !own.contains(thing.order) {
            let rect = thing.rect
            guard under >= rect.y, under < rect.maxY, columns.contains(where: { $0 >= rect.x && $0 < rect.maxX }) else {
                continue
            }
            let mask = try view.mask(thing)
            if columns.contains(where: { mask.covers(x: $0, y: under) }) { return true }
        }
        return false
    }

    /// Whether, in the row under the side's lowest pixels, the base is the thing drawn in front under one of them:
    /// the front-most of every other item and figure with a pixel there, so what is drawn behind it does not count.
    private func rests(_ region: SightView.Region, on base: Side, _ view: SightView) throws -> Bool {
        guard let (lowest, columns) = Self.lowest(region) else { return false }
        let own = Set(region.masks.map(\.thing.order))
        let under = lowest + 1
        let candidates = view.things.filter { !own.contains($0.order) && under >= $0.rect.y && under < $0.rect.maxY }
            .sorted { $0.order > $1.order }
        for x in columns {
            for thing in candidates where x >= thing.rect.x && x < thing.rect.maxX {
                guard try view.mask(thing).covers(x: x, y: under) else { continue }
                if SightView.names(thing, base) { return true }
                break
            }
        }
        return false
    }
}

/// A run's last tick as the sight atoms read it: its things listed once and each mask made once, however many atoms
/// ask.
final class SightView {
    /// What a side of an atom is: the masks of the things it names, or a place's point.
    struct Region {
        var masks: [ThingMask] = []
        var points: [(x: Int, y: Int)] = []
        var isEmpty: Bool { masks.isEmpty && points.isEmpty }
    }

    let run: StudioRun
    let things: [Thing]
    private var masks: [Int: ThingMask] = [:]

    init(run: StudioRun) {
        self.run = run
        things = Sight.things(run: run)
    }

    func mask(_ thing: Thing) throws -> ThingMask {
        if let known = masks[thing.order] { return known }
        let made = try Sight.mask(of: thing, run: run)
        masks[thing.order] = made
        return made
    }

    /// The side as the tick drew it: a thing with no pixel at all is left out, so it counts as not drawn.
    func region(_ side: SightAtom.Side) throws -> Region {
        switch side {
        case .place(let name):
            guard let spot = run.placeSpots[name] else {
                throw StudioRunError("the scene has no place called \(Printable.name(name))")
            }
            return Region(points: [(spot.x, spot.feetRow)])
        case .man, .down, .item:
            var region = Region()
            for thing in things where Self.names(thing, side) {
                let made = try mask(thing)
                if made.alpha.contains(where: Sight.covers) { region.masks.append(made) }
            }
            return region
        }
    }

    static func names(_ thing: Thing, _ side: SightAtom.Side) -> Bool {
        switch side {
        case .man: thing.kind == "man"
        case .down: thing.kind == "down"
        case .item(let id): thing.kind == "item" && thing.name == id
        case .place: false
        }
    }
}

extension StudioRun {
    /// The sight atoms of the moment's expectations and of its steps' `when`s, each once, without a `not-`. A run of a
    /// moment that has any is a run that draws.
    static func sightAtoms(_ moment: Moment) -> [SightAtom] {
        var seen: [SightAtom] = []
        for text in (moment.expect ?? []).flatMap(\.holds) + (moment.steps ?? []).flatMap({ $0.when ?? [] }) {
            if let (atom, _) = SightAtom.parse(text), !seen.contains(atom) { seen.append(atom) }
        }
        return seen
    }
}
