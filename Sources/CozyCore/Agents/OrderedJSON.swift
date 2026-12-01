import Foundation

/// A JSON value that keeps the order of an object's keys and the source text of its numbers, so a file
/// that is read and written back changes only where it was edited.
public indirect enum OrderedJSON: Equatable {
    case object([(String, OrderedJSON)])
    case array([OrderedJSON])
    case string(String)
    case number(String)
    case bool(Bool)
    case null

    /// The deepest nesting of arrays and objects that `parse` accepts.
    public static let maxDepth = 512

    /// Why a text is not JSON that `parse` accepts, in plain words.
    public struct ParseError: Error, CustomStringConvertible, Equatable {
        public let reason: String
        public var description: String { reason }
    }

    public static func == (a: OrderedJSON, b: OrderedJSON) -> Bool {
        switch (a, b) {
        case (.object(let x), .object(let y)):
            return x.count == y.count && zip(x, y).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        case (.array(let x), .array(let y)): return x == y
        case (.string(let x), .string(let y)): return x == y
        case (.number(let x), .number(let y)): return x == y
        case (.bool(let x), .bool(let y)): return x == y
        case (.null, .null): return true
        default: return false
        }
    }

    /// Strict JSON: no comments, no trailing commas, one value and nothing after it.
    public static func parse(_ text: String) throws -> OrderedJSON {
        var parser = Parser(bytes: Array(text.utf8))
        parser.skipSpace()
        let value = try parser.value()
        parser.skipSpace()
        if parser.i < parser.bytes.count { throw parser.fail("unexpected text after the end of the value") }
        return value
    }

    /// Two-space indent, `": "` after keys, empty containers as `{}` and `[]`, and a trailing newline.
    public func pretty() -> String {
        // An explicit work list instead of recursion, so the deepest allowed nesting cannot overflow a small stack.
        enum Work { case value(OrderedJSON, Int), bytes([UInt8]) }
        var out = [UInt8]()
        var work: [Work] = [.value(self, 0)]
        func pad(_ n: Int) -> [UInt8] { Array(repeating: 0x20, count: n * 2) }
        while let w = work.popLast() {
            switch w {
            case .bytes(let b): out.append(contentsOf: b)
            case .value(let v, let indent):
                switch v {
                case .null: out.append(contentsOf: Array("null".utf8))
                case .bool(let b): out.append(contentsOf: Array((b ? "true" : "false").utf8))
                case .number(let n): out.append(contentsOf: Array(n.utf8))
                case .string(let s): OrderedJSON.writeString(s, into: &out)
                case .array(let items):
                    if items.isEmpty { out.append(contentsOf: Array("[]".utf8)); continue }
                    out.append(0x5B)
                    work.append(.bytes([0x0A] + pad(indent) + [0x5D]))
                    for (k, item) in items.enumerated().reversed() {
                        work.append(.value(item, indent + 1))
                        work.append(.bytes((k == 0 ? [0x0A] : [0x2C, 0x0A]) + pad(indent + 1)))
                    }
                case .object(let members):
                    if members.isEmpty { out.append(contentsOf: Array("{}".utf8)); continue }
                    out.append(0x7B)
                    work.append(.bytes([0x0A] + pad(indent) + [0x7D]))
                    for (k, member) in members.enumerated().reversed() {
                        work.append(.value(member.1, indent + 1))
                        var key = (k == 0 ? [0x0A] : [0x2C, 0x0A]) + pad(indent + 1)
                        OrderedJSON.writeString(member.0, into: &key)
                        key.append(contentsOf: [0x3A, 0x20])
                        work.append(.bytes(key))
                    }
                }
            }
        }
        out.append(0x0A)
        return String(decoding: out, as: UTF8.self)
    }

    /// Escapes only what JSON requires; everything else, non-ASCII included, stays as UTF-8.
    private static func writeString(_ s: String, into out: inout [UInt8]) {
        let hex = Array("0123456789abcdef".utf8)
        out.append(0x22)
        for b in s.utf8 {
            switch b {
            case 0x22: out.append(contentsOf: [0x5C, 0x22])
            case 0x5C: out.append(contentsOf: [0x5C, 0x5C])
            case 0x0A: out.append(contentsOf: [0x5C, 0x6E])
            case 0x0D: out.append(contentsOf: [0x5C, 0x72])
            case 0x09: out.append(contentsOf: [0x5C, 0x74])
            case 0x08: out.append(contentsOf: [0x5C, 0x62])
            case 0x0C: out.append(contentsOf: [0x5C, 0x66])
            case 0..<0x20: out.append(contentsOf: [0x5C, 0x75, 0x30, 0x30, hex[Int(b >> 4)], hex[Int(b & 15)]])
            default: out.append(b)
            }
        }
        out.append(0x22)
    }

    private struct Parser {
        let bytes: [UInt8]
        var i = 0

        init(bytes: [UInt8]) { self.bytes = bytes }

        func fail(_ reason: String) -> ParseError {
            ParseError(reason: "\(reason) (at byte \(i))")
        }

        mutating func skipSpace() {
            while i < bytes.count, bytes[i] == 0x20 || bytes[i] == 0x0A || bytes[i] == 0x0D || bytes[i] == 0x09 { i += 1 }
        }

        /// One array or object being filled; `key` is the key whose value is being read.
        struct Frame {
            var isObject: Bool
            var items: [OrderedJSON] = []
            var members: [(String, OrderedJSON)] = []
            var key = ""
            var seen = Set<String>()
        }

        /// Reads one value without recursion, so a deep text costs memory, not stack.
        mutating func value() throws -> OrderedJSON {
            var stack = [Frame]()
            while true {
                skipSpace()
                guard i < bytes.count else { throw fail("the text ends before a value") }
                var v: OrderedJSON
                switch bytes[i] {
                case 0x5B, 0x7B:
                    let isObject = bytes[i] == 0x7B
                    if stack.count + 1 > OrderedJSON.maxDepth { throw fail("nested deeper than \(OrderedJSON.maxDepth) levels") }
                    i += 1
                    skipSpace()
                    if i < bytes.count, bytes[i] == (isObject ? 0x7D : 0x5D) {
                        i += 1
                        v = isObject ? .object([]) : .array([])
                    } else {
                        var frame = Frame(isObject: isObject)
                        if isObject { frame.key = try objectKey() }
                        stack.append(frame)
                        continue
                    }
                case 0x22: v = .string(try string())
                case 0x74: try literal("true"); v = .bool(true)
                case 0x66: try literal("false"); v = .bool(false)
                case 0x6E: try literal("null"); v = .null
                case 0x2D, 0x30...0x39: v = try number()
                case 0x2F: throw fail("comments are not allowed in JSON")
                default: throw fail("unexpected character")
                }
                // Hand the finished value to the container that holds it, closing containers as they end.
                while true {
                    guard !stack.isEmpty else { return v }
                    let top = stack.count - 1
                    skipSpace()
                    guard i < bytes.count else { throw fail("an array or object is not closed") }
                    let isObject = stack[top].isObject
                    if isObject {
                        let key = stack[top].key
                        if !stack[top].seen.insert(key).inserted {
                            throw fail("the key \"\(key)\" appears twice in one object, and which one counts is not clear")
                        }
                        stack[top].members.append((key, v))
                    } else { stack[top].items.append(v) }
                    if bytes[i] == 0x2C {
                        i += 1
                        if isObject { stack[top].key = try objectKey() }
                        break
                    }
                    guard bytes[i] == (isObject ? 0x7D : 0x5D) else {
                        throw fail(isObject ? "an object needs a comma or a closing brace"
                                            : "an array needs a comma or a closing bracket")
                    }
                    i += 1
                    let done = stack.removeLast()
                    v = isObject ? .object(done.members) : .array(done.items)
                }
            }
        }

        /// A quoted key and the colon after it.
        mutating func objectKey() throws -> String {
            skipSpace()
            guard i < bytes.count, bytes[i] == 0x22 else { throw fail("an object needs a quoted key") }
            let key = try string()
            skipSpace()
            guard i < bytes.count, bytes[i] == 0x3A else { throw fail("an object needs a colon after a key") }
            i += 1
            return key
        }

        mutating func literal(_ word: String) throws {
            let w = Array(word.utf8)
            guard i + w.count <= bytes.count, Array(bytes[i..<i + w.count]) == w else { throw fail("unexpected word") }
            i += w.count
        }

        mutating func number() throws -> OrderedJSON {
            let start = i
            func digits() -> Int {
                let s = i
                while i < bytes.count, (0x30...0x39).contains(bytes[i]) { i += 1 }
                return i - s
            }
            if bytes[i] == 0x2D { i += 1 }
            guard i < bytes.count, (0x30...0x39).contains(bytes[i]) else { throw fail("a number needs digits") }
            if bytes[i] == 0x30 { i += 1 } else { _ = digits() }
            if i < bytes.count, bytes[i] == 0x2E {
                i += 1
                if digits() == 0 { throw fail("a number needs digits after the point") }
            }
            if i < bytes.count, bytes[i] == 0x65 || bytes[i] == 0x45 {
                i += 1
                if i < bytes.count, bytes[i] == 0x2B || bytes[i] == 0x2D { i += 1 }
                if digits() == 0 { throw fail("a number needs digits in its exponent") }
            }
            if i < bytes.count, (0x30...0x39).contains(bytes[i]) { throw fail("a number may not start with 0") }
            return .number(String(decoding: bytes[start..<i], as: UTF8.self))
        }

        mutating func hex4() throws -> UInt32 {
            guard i + 4 <= bytes.count else { throw fail("a \\u escape is cut short") }
            var v: UInt32 = 0
            for _ in 0..<4 {
                let c = bytes[i]
                let d: UInt32
                switch c {
                case 0x30...0x39: d = UInt32(c - 0x30)
                case 0x61...0x66: d = UInt32(c - 0x61 + 10)
                case 0x41...0x46: d = UInt32(c - 0x41 + 10)
                default: throw fail("a \\u escape needs four hex digits")
                }
                v = v * 16 + d
                i += 1
            }
            return v
        }

        mutating func string() throws -> String {
            i += 1
            var out = [UInt8]()
            while true {
                guard i < bytes.count else { throw fail("a string is not closed") }
                let c = bytes[i]
                switch c {
                case 0x22:
                    i += 1
                    return String(decoding: out, as: UTF8.self)
                case 0..<0x20: throw fail("a string holds a raw control character")
                case 0x5C:
                    i += 1
                    guard i < bytes.count else { throw fail("a string is not closed") }
                    let e = bytes[i]
                    i += 1
                    switch e {
                    case 0x22, 0x5C, 0x2F: out.append(e)
                    case 0x62: out.append(0x08)
                    case 0x66: out.append(0x0C)
                    case 0x6E: out.append(0x0A)
                    case 0x72: out.append(0x0D)
                    case 0x74: out.append(0x09)
                    case 0x75:
                        var u = try hex4()
                        if (0xD800..<0xDC00).contains(u) {
                            guard i + 1 < bytes.count, bytes[i] == 0x5C, bytes[i + 1] == 0x75 else {
                                throw fail("a string holds half of a surrogate pair")
                            }
                            i += 2
                            let low = try hex4()
                            guard (0xDC00..<0xE000).contains(low) else { throw fail("a string holds half of a surrogate pair") }
                            u = 0x10000 + ((u - 0xD800) << 10) + (low - 0xDC00)
                        } else if (0xDC00..<0xE000).contains(u) {
                            throw fail("a string holds half of a surrogate pair")
                        }
                        out.append(contentsOf: Array(String(Character(Unicode.Scalar(u)!)).utf8))
                    default: throw fail("a string has an unknown escape")
                    }
                default:
                    out.append(c)
                    i += 1
                }
            }
        }
    }
}
