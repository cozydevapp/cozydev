import CozyCore
import CryptoKit
import Foundation

/// A scene file that is not a JSON object, where the mutator needs one to work on.
public struct SceneMutatorError: Error, CustomStringConvertible {
    public var message: String
    public var description: String { message }
}

/// A base scene parsed once, and the cases made of it.
///
/// Every choice walks the tree in an order that is the same in every process: a dictionary's keys sorted, a list's
/// elements in their order. A Swift `Dictionary` or `Set` is never iterated to pick something, so the parent of a
/// felled child can make the child's case again from its seed and index and get the same bytes.
public struct SceneMutator {
    public enum Kind: String, Codable { case fine, coarse }

    public struct Case {
        public let data: Data
        public let kind: Kind
        /// How many things were changed: 1...3 fine, 1 coarse.
        public let changes: Int
        /// Each change on a line: the path and what it became.
        public let note: String
        /// The first 16 hex digits of the data's sha256.
        public var digest: String

        init(data: Data, kind: Kind, changes: Int, note: String) {
            self.data = data
            self.kind = kind
            self.changes = changes
            self.note = note
            digest = SceneMutator.digest(data)
        }
    }

    /// One step of a path into the tree: a key of an object or an index of a list.
    enum Step: Equatable {
        case key(String)
        case index(Int)
    }
    typealias Path = [Step]

    /// The dictionaries of the doc whose keys other parts of it name.
    static let namedDictionaries = ["sprites", "plates", "places", "palettes", "tracks", "scripts"]

    /// Placeholders a coarse case writes into the tree and then replaces in the text.
    static let twiceMark = "~~cozy-hostile-twice~~"
    static let numberMark = "~~cozy-hostile-number~~"

    private let base: Data
    private let tree: [String: Any]
    /// The base written back with sorted keys: what a text-cutting case cuts.
    private let text: Data
    private let numbers: [Path]
    private let lists: [Path]
    /// Lists of at least two elements.
    private let pairs: [Path]
    /// Strings that are a key of one of `namedDictionaries` that has another key: the string's path and the
    /// dictionary's keys, sorted.
    private let names: [(path: Path, keys: [String])]
    private let strings: [Path]
    /// Every member of every object, as the object's path with the key last.
    private let members: [Path]

    /// Throws when the base is not a JSON object.
    public init(base: Data) throws {
        guard let tree = (try? JSONSerialization.jsonObject(with: base)) as? [String: Any] else {
            throw SceneMutatorError(message: "the base is not a JSON object")
        }
        self.base = base
        self.tree = tree
        text = Self.write(tree)
        var keysOf: [String: [String]] = [:]
        for name in Self.namedDictionaries {
            if let dictionary = tree[name] as? [String: Any], dictionary.count > 1 {
                keysOf[name] = dictionary.keys.sorted()
            }
        }
        var numbers: [Path] = [], lists: [Path] = [], pairs: [Path] = [], strings: [Path] = [], members: [Path] = []
        var names: [(path: Path, keys: [String])] = []
        func walk(_ node: Any, _ path: Path) {
            if let object = node as? [String: Any] {
                for key in object.keys.sorted() {
                    members.append(path + [.key(key)])
                    walk(object[key]!, path + [.key(key)])
                }
            } else if let list = node as? [Any] {
                lists.append(path)
                if list.count > 1 { pairs.append(path) }
                for (index, element) in list.enumerated() { walk(element, path + [.index(index)]) }
            } else if let string = node as? String {
                strings.append(path)
                if let name = Self.namedDictionaries.first(where: { keysOf[$0]?.contains(string) == true }) {
                    names.append((path, keysOf[name]!))
                }
            } else if let number = node as? NSNumber, !Self.isBool(number) {
                numbers.append(path)
            }
        }
        walk(tree, [])
        self.numbers = numbers
        self.lists = lists
        self.pairs = pairs
        self.names = names
        self.strings = strings
        self.members = members
    }

    /// The case at `index` of a seed's run: the same base, seed and index give the same bytes in every process.
    /// Two cases of three are fine and the third coarse.
    public func make(seed: UInt64, index: Int) -> Case {
        var random = SplitMix(seed: seed ^ (0xD1B5_4A32_D192_ED03 &* UInt64(truncatingIfNeeded: index + 1)))
        _ = random.next()
        return index % 3 == 0 ? coarse(&random) : fine(&random)
    }

    // MARK: Fine

    /// One to three changes, each a number moved, a list's end repeated or dropped, two elements swapped or a name
    /// set to another of its dictionary's.
    private func fine(_ random: inout SplitMix) -> Case {
        let wanted = 1 + random.below(3)
        var tree: Any = self.tree
        var lines: [String] = []
        var tries = 0
        while lines.count < wanted && tries < 8 * wanted {
            tries += 1
            if let line = fineChange(&tree, &random) { lines.append(line) }
        }
        return Case(data: Self.write(tree), kind: .fine, changes: lines.count, note: lines.joined(separator: "\n"))
    }

    /// One fine change, or nil when the path it drew is gone after an earlier change.
    private func fineChange(_ tree: inout Any, _ random: inout SplitMix) -> String? {
        var kinds: [Int] = []
        if !numbers.isEmpty { kinds.append(0) }
        if !lists.isEmpty { kinds.append(1) }
        if !pairs.isEmpty { kinds.append(2) }
        if !names.isEmpty { kinds.append(3) }
        guard !kinds.isEmpty else { return nil }
        switch kinds[random.below(kinds.count)] {
        case 0:
            let path = numbers[random.below(numbers.count)]
            let way = random.below(9)
            var made: Double?
            let done = Self.edit(&tree, path[...]) { node in
                guard let number = node as? NSNumber else { return false }
                let value = number.doubleValue
                var next: Double
                switch way {
                case 0: next = 0
                case 1: next = -1
                case 2: next = value + 1
                case 3: next = value - 1
                case 4: next = value * 2
                case 5: next = value / 2
                case 6:
                    // A half only where a whole number stood; elsewhere the change is drawn again.
                    guard value.rounded() == value else { return false }
                    next = value + 0.5
                case 7: next = 1e9
                default: next = 1e-9
                }
                if !next.isFinite { next = 1e9 }
                node = NSNumber(value: next)
                made = next
                return true
            }
            return done ? "\(Self.text(path)) = \(made!)" : nil
        case 1:
            let path = lists[random.below(lists.count)]
            let repeats = random.below(2) == 0
            var line = ""
            let done = Self.edit(&tree, path[...]) { node in
                guard var list = node as? [Any], let last = list.last else { return false }
                if repeats { list.append(last) } else { list.removeLast() }
                line = "\(Self.text(path)): its last element \(repeats ? "repeated" : "dropped"), \(list.count) long"
                node = list
                return true
            }
            return done ? line : nil
        case 2:
            let path = pairs[random.below(pairs.count)]
            let a = random.next(), b = random.next()
            var line = ""
            let done = Self.edit(&tree, path[...]) { node in
                guard var list = node as? [Any], list.count > 1 else { return false }
                let i = Int(a % UInt64(list.count))
                var j = Int(b % UInt64(list.count - 1))
                if j >= i { j += 1 }
                list.swapAt(i, j)
                line = "\(Self.text(path)): elements \(i) and \(j) swapped"
                node = list
                return true
            }
            return done ? line : nil
        default:
            let (path, keys) = names[random.below(names.count)]
            let pick = random.below(keys.count - 1)
            var made = ""
            let done = Self.edit(&tree, path[...]) { node in
                guard let current = node as? String else { return false }
                let others = keys.filter { $0 != current }
                guard !others.isEmpty else { return false }
                made = others[pick % others.count]
                node = made
                return true
            }
            return done ? "\(Self.text(path)) = \"\(made)\"" : nil
        }
    }

    // MARK: Coarse

    /// One change: a key removed or renamed, a value's type changed, a list doubled, a name pointing nowhere, the
    /// text cut, a key written twice, a number no Double holds, or a thousand brackets in front.
    private func coarse(_ random: inout SplitMix) -> Case {
        var tree: Any = self.tree
        func made(_ data: Data, _ note: String) -> Case { Case(data: data, kind: .coarse, changes: 1, note: note) }
        var ways: [Int] = [5, 8]
        if !members.isEmpty { ways += [0, 1, 2, 6] }
        if !lists.isEmpty { ways.append(3) }
        if !strings.isEmpty { ways.append(4) }
        if !numbers.isEmpty { ways.append(7) }
        ways.sort()
        switch ways[random.below(ways.count)] {
        case 0:
            let member = members[random.below(members.count)]
            guard case .key(let key) = member.last! else { break }
            _ = Self.edit(&tree, member.dropLast()) { node in
                guard var object = node as? [String: Any] else { return false }
                object[key] = nil
                node = object
                return true
            }
            return made(Self.write(tree), "\(Self.text(member)) removed")
        case 1:
            let member = members[random.below(members.count)]
            guard case .key(let key) = member.last! else { break }
            let renamed = key + "Renamed"
            _ = Self.edit(&tree, member.dropLast()) { node in
                guard var object = node as? [String: Any] else { return false }
                object[renamed] = object[key]
                object[key] = nil
                node = object
                return true
            }
            return made(Self.write(tree), "\(Self.text(member)) renamed \(renamed)")
        case 2:
            let member = members[random.below(members.count)]
            let pick = random.below(2)
            var line = ""
            _ = Self.edit(&tree, member[...]) { node in
                if pick == 0, let number = node as? NSNumber, !Self.isBool(number) {
                    node = number.stringValue
                    line = "a string, \"\(number.stringValue)\""
                } else if pick == 0, let object = node as? [String: Any] {
                    node = object.keys.sorted().map { object[$0]! }
                    line = "a list of its \(object.count) values"
                } else {
                    node = NSNull()
                    line = "null"
                }
                return true
            }
            return made(Self.write(tree), "\(Self.text(member)) = \(line)")
        case 3:
            let path = lists[random.below(lists.count)]
            var count = 0
            _ = Self.edit(&tree, path[...]) { node in
                guard let list = node as? [Any] else { return false }
                node = list + list
                count = 2 * list.count
                return true
            }
            return made(Self.write(tree), "\(Self.text(path)): repeated to \(count) long")
        case 4:
            let path = names.isEmpty ? strings[random.below(strings.count)] : names[random.below(names.count)].path
            let nowhere = "nowhere\(random.below(1000))"
            _ = Self.edit(&tree, path[...]) { node in
                node = nowhere
                return true
            }
            return made(Self.write(tree), "\(Self.text(path)) = \"\(nowhere)\"")
        case 5:
            let at = 1 + random.below(max(1, text.count - 1))
            return made(text.prefix(at), "the text cut at byte \(at) of \(text.count)")
        case 6:
            let member = members[random.below(members.count)]
            guard case .key(let key) = member.last! else { break }
            _ = Self.edit(&tree, member.dropLast()) { node in
                guard var object = node as? [String: Any] else { return false }
                object[Self.twiceMark] = object[key]
                node = object
                return true
            }
            let quoted = String(decoding: Self.write(key), as: UTF8.self)
            let written = String(decoding: Self.write(tree), as: UTF8.self)
                .replacingOccurrences(of: "\"\(Self.twiceMark)\"", with: quoted)
            return made(Data(written.utf8), "\(Self.text(member)) written twice")
        case 7:
            let path = numbers[random.below(numbers.count)]
            _ = Self.edit(&tree, path[...]) { node in
                node = Self.numberMark
                return true
            }
            let written = String(decoding: Self.write(tree), as: UTF8.self)
                .replacingOccurrences(of: "\"\(Self.numberMark)\"", with: "1e999")
            return made(Data(written.utf8), "\(Self.text(path)) = 1e999")
        default:
            break
        }
        return made(Data(repeating: UInt8(ascii: "["), count: 1000) + text, "a thousand [ in front")
    }

    // MARK: The fullest file

    /// The base grown as far as the reader takes it, then padded with spaces to the file's cap: the base's
    /// flipbooks and plates repeated by turns under new names, each with an item that shows it, until one more of
    /// either would pass a cap. `stoppedAt` is that cap's name as `CapUses` gives it.
    public func fullest() -> (data: Data, stoppedAt: String) {
        guard case .success(let doc) = SceneDocReader.read(base) else { return (Self.padded(text), "") }
        let layers = tree["layers"] as? [Any] ?? []
        // What a repeat copies: each flipbook or plate an item shows, in sorted order, with the first item that
        // shows it and that item's layer.
        func sources(_ field: String, _ names: [String]) -> [Source] {
            names.compactMap { name in
                for (layer, node) in layers.enumerated() {
                    let items = (node as? [String: Any])?["items"] as? [Any] ?? []
                    let shows = items.lazy.compactMap { $0 as? [String: Any] }.first { $0[field] as? String == name }
                    if let item = shows {
                        let book = doc.sprites[name], plate = doc.plates[name]
                        let frames = field == "sprite" ? book?.frames.count ?? 0 : 0
                        let shapes = field == "sprite"
                            ? book?.frames.reduce(0) { $0 + $1.count } ?? 0 : plate?.shapes.count ?? 0
                        return Source(name: name, isBook: field == "sprite", layer: layer, item: item, frames: frames, shapes: shapes)
                    }
                }
                return nil
            }
        }
        var books = sources("sprite", ((tree["sprites"] as? [String: Any]) ?? [:]).keys.sorted())
        var boards = sources("plate", ((tree["plates"] as? [String: Any]) ?? [:]).keys.sorted())

        // An item's copy the reader will not take (one that plays out a script that names the item it copies, say)
        // is left out: one copy of each is tried together, and those whose items the reader names go.
        func taken(_ grown: Grown) -> Bool {
            if case .success = SceneDocReader.read(grown.data) { return true }
            return false
        }
        for _ in 0..<8 {
            let trial = grow(doc, books, boards, onceEach: true)
            guard case .failure(let refused) = SceneDocReader.read(trial.data) else { break }
            let blamed = Set(refused.errors.compactMap { error -> String? in
                guard let at = Self.itemAt(error.path) else { return nil }
                return trial.added.first { $0.layer == at.layer && $0.index == at.index }?.source
            })
            if blamed.isEmpty {
                // A rule over the whole doc: each kept only when a copy of it alone is taken.
                books = books.filter { taken(grow(doc, [$0], [], onceEach: true)) }
                boards = boards.filter { taken(grow(doc, [], [$0], onceEach: true)) }
                break
            }
            books.removeAll { blamed.contains($0.key) }
            boards.removeAll { blamed.contains($0.key) }
        }
        let grown = grow(doc, books, boards, onceEach: false)
        return (Self.padded(grown.data), grown.stoppedAt)
    }

    /// A flipbook or plate the fullest file repeats, with the item that shows it.
    private struct Source {
        var name: String
        var isBook: Bool
        var layer: Int
        var item: [String: Any]
        var frames: Int
        var shapes: Int
        /// "sprite:wave", "plate:hill"
        var key: String { (isBook ? "sprite:" : "plate:") + name }
    }

    /// The base grown, the cap that stopped it, and where each item it added stands.
    private struct Grown {
        var data: Data
        var stoppedAt: String
        var added: [(layer: Int, index: Int, source: String)]
    }

    /// The base with the books and boards repeated by turns until one more would pass a cap, or with each once.
    private func grow(_ doc: SceneDoc, _ books: [Source], _ boards: [Source], onceEach: Bool) -> Grown {
        typealias Caps = SceneDocReader.Caps
        var tree = self.tree
        var sprites = tree["sprites"] as? [String: Any] ?? [:]
        var plates = tree["plates"] as? [String: Any] ?? [:]
        var layers = tree["layers"] as? [Any] ?? []
        let uses = CapUses.of(doc, fileBytes: text.count)
        func used(_ name: String) -> Int { uses.first { $0.name == name }?.used ?? 0 }
        var bookCount = doc.sprites.count, plateCount = doc.plates.count
        var frames = used("frames"), shapes = used("shapes"), items = used("items")
        var inLayer = doc.layers.map(\.items.count)
        var bytes = text.count
        var ids = Set(doc.layers.flatMap { $0.items.map(\.id) })
        var added: [(layer: Int, index: Int, source: String)] = []
        var stoppedAt = ""
        var turn = 0

        /// A name `taken` does not hold yet: the name with "-copy" and a number.
        func fresh(_ name: String, _ taken: (String) -> Bool) -> String {
            var n = turn
            while taken("\(name)-copy\(n)") { n += 1 }
            return "\(name)-copy\(n)"
        }
        func size(_ value: Any) -> Int { Self.write(value).count }

        while true {
            let source: Source
            if onceEach {
                guard turn < books.count + boards.count else { break }
                source = turn < books.count ? books[turn] : boards[turn - books.count]
            } else if books.isEmpty || boards.isEmpty {
                let pool = books.isEmpty ? boards : books
                guard !pool.isEmpty else { break }
                source = pool[turn % pool.count]
            } else {
                source = turn % 2 == 0 ? books[(turn / 2) % books.count] : boards[(turn / 2) % boards.count]
            }
            let isBook = source.isBook
            let dictionary = isBook ? sprites : plates
            let name = fresh(source.name) { dictionary[$0] != nil }
            let id = fresh(source.item["id"] as? String ?? source.name) { ids.contains($0) }
            var item = source.item
            item["id"] = id
            item[isBook ? "sprite" : "plate"] = name
            let value = dictionary[source.name]!
            // Each addition is a member of an object and an element of a list, written compactly: a comma each.
            let grows = size(name) + 1 + size(value) + 1 + size(item) + 1
            let next: [(String, Int, Int)] = [
                ("file bytes", bytes + grows, Caps.fileBytes),
                (isBook ? "flipbooks" : "plates", (isBook ? bookCount : plateCount) + 1, isBook ? Caps.sprites : Caps.plates),
                ("shapes", shapes + source.shapes, Caps.shapes),
                ("frames", frames + source.frames, Caps.frames),
                ("items in a layer", inLayer[source.layer] + 1, Caps.itemsPerLayer),
                ("items", items + 1, Caps.items),
            ]
            if let passed = next.first(where: { $0.1 > $0.2 }) {
                stoppedAt = passed.0
                break
            }
            if isBook {
                sprites[name] = value
                bookCount += 1
                frames += source.frames
            } else {
                plates[name] = value
                plateCount += 1
            }
            var layer = layers[source.layer] as! [String: Any]
            layer["items"] = (layer["items"] as? [Any] ?? []) + [item]
            layers[source.layer] = layer
            added.append((source.layer, inLayer[source.layer], source.key))
            ids.insert(id)
            shapes += source.shapes
            items += 1
            inLayer[source.layer] += 1
            bytes += grows
            turn += 1
        }
        // Only a dictionary the base had or that grew is written back: a new empty one would be bytes not counted.
        if tree["sprites"] != nil || !sprites.isEmpty { tree["sprites"] = sprites }
        if tree["plates"] != nil || !plates.isEmpty { tree["plates"] = plates }
        tree["layers"] = layers
        return Grown(data: Self.write(tree), stoppedAt: stoppedAt, added: added)
    }

    /// The layer and item of a reader's error path, "layers[11].items[25].playsOut".
    static func itemAt(_ path: String) -> (layer: Int, index: Int)? {
        let scanner = Scanner(string: path)
        guard scanner.scanString("layers[") != nil, let layer = scanner.scanInt(), scanner.scanString("].items[") != nil,
            let index = scanner.scanInt()
        else { return nil }
        return (layer, index)
    }

    // MARK: The tree

    /// The tree written with sorted keys and slashes as they are.
    static func write(_ value: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]))
            ?? Data()
    }

    /// The data with spaces after it up to the file's cap.
    static func padded(_ data: Data) -> Data {
        data + Data(repeating: UInt8(ascii: " "), count: max(0, SceneDocReader.Caps.fileBytes - data.count))
    }

    /// The first 16 hex digits of the data's sha256.
    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    static func isBool(_ number: NSNumber) -> Bool {
        CFGetTypeID(number as CFTypeRef) == CFBooleanGetTypeID()
    }

    /// "/sprites/wave/frames/1"
    static func text(_ path: Path) -> String {
        path.isEmpty ? "/" : path.map {
            switch $0 {
            case .key(let key): "/" + key
            case .index(let index): "/\(index)"
            }
        }.joined()
    }

    /// The node at `path` given to `body`, which changes it in place and says whether it could; false, and nothing
    /// changed, when the path is not in the tree.
    static func edit(_ node: inout Any, _ path: ArraySlice<Step>, _ body: (inout Any) -> Bool) -> Bool {
        guard let step = path.first else { return body(&node) }
        switch step {
        case .key(let key):
            guard var object = node as? [String: Any], var child = object[key] else { return false }
            object[key] = nil
            let done = edit(&child, path.dropFirst(), body)
            object[key] = child
            node = object
            return done
        case .index(let index):
            guard var list = node as? [Any], list.indices.contains(index) else { return false }
            var child = list[index]
            list[index] = NSNull()
            let done = edit(&child, path.dropFirst(), body)
            list[index] = child
            node = list
            return done
        }
    }
}
