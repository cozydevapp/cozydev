import Foundation

// How a scene file is decoded: strictly, with every list and map checked against its cap before
// anything is built from it, and with the errors that need not stop decoding (an unknown key, a
// pose the man does not have, a list past its cap) collected instead of thrown, so one read reports
// them all with their paths.

/// A key in a scene file, any string; never an index.
struct DocKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init(_ string: String) { stringValue = string }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

/// The errors one read collects while it decodes.
final class DocErrorSink: @unchecked Sendable {
    var errors: [SceneDocError] = []
}

extension CodingUserInfoKey {
    static let sceneDocErrors = CodingUserInfoKey(rawValue: "cozydev.sceneDocErrors")!
}

/// A coding path as the reader writes it: keys joined by dots, indices in brackets
/// ("layers[3].items[0].plate"); the whole document is "".
func docPath(_ codingPath: [CodingKey]) -> String {
    var path = ""
    for key in codingPath {
        if let index = key.intValue {
            path += "[\(index)]"
        } else {
            path += path.isEmpty ? key.stringValue : "." + key.stringValue
        }
    }
    return path
}

/// Records an error at a coding path, or throws it when nothing collects errors (a decode outside
/// the reader), so a lone decode still refuses what the reader would.
func reportDocError(_ decoder: Decoder, at codingPath: [CodingKey], _ message: String) throws {
    if let sink = decoder.userInfo[.sceneDocErrors] as? DocErrorSink {
        sink.errors.append(SceneDocError(path: docPath(codingPath), message: message))
    } else {
        throw DecodingError.dataCorrupted(.init(codingPath: codingPath, debugDescription: message))
    }
}

/// One JSON object of a scene file, read field by field.
struct DocFields {
    let decoder: Decoder
    let container: KeyedDecodingContainer<DocKey>

    /// The object at the decoder; with `keys`, every other key is recorded as an unknown key.
    init(_ decoder: Decoder, keys: [String]? = nil) throws {
        self.decoder = decoder
        container = try decoder.container(keyedBy: DocKey.self)
        if let keys { try refuseKeys(besides: keys) }
    }

    func refuseKeys(besides keys: [String]) throws {
        let allowed = Set(keys)
        let unknown = container.allKeys.map(\.stringValue).filter { !allowed.contains($0) }.sorted()
        for key in unknown {
            try reportDocError(decoder, at: container.codingPath + [DocKey(key)], "unknown key \"\(key)\"")
        }
    }

    func has(_ key: String) -> Bool { container.contains(DocKey(key)) }

    func report(_ key: String, _ message: String) throws {
        try reportDocError(decoder, at: container.codingPath + [DocKey(key)], message)
    }

    func required<T: Decodable>(_ key: String) throws -> T {
        try container.decode(T.self, forKey: DocKey(key))
    }

    func optional<T: Decodable>(_ key: String) throws -> T? {
        try container.decodeIfPresent(T.self, forKey: DocKey(key))
    }

    func value<T: Decodable>(_ key: String, default value: T) throws -> T {
        try container.decodeIfPresent(T.self, forKey: DocKey(key)) ?? value
    }

    /// A name from a fixed set. Another name is recorded, naming the set (or the part of it `offered`), and
    /// `placeholder` stands in for it so decoding goes on; the read fails for the recorded error.
    func choice<T: RawRepresentable & CaseIterable>(
        _ key: String, placeholder: T, what: String, offered: [T]? = nil
    ) throws -> T
    where T.RawValue == String {
        let name: String = try required(key)
        if let value = T(rawValue: name) { return value }
        let names = (offered ?? Array(T.allCases)).map(\.rawValue).joined(separator: ", ")
        try report(key, "\"\(name)\" is not \(what): \(names)")
        return placeholder
    }

    func optionalChoice<T: RawRepresentable & CaseIterable>(_ key: String, placeholder: T, what: String) throws
        -> T?
    where T.RawValue == String {
        has(key) ? try choice(key, placeholder: placeholder, what: what) : nil
    }

    /// One of the man's poses.
    func pose(_ key: String) throws -> ManPose? {
        has(key) ? try requiredPose(key) : nil
    }

    func requiredPose(_ key: String) throws -> ManPose {
        try choice(key, placeholder: ManPose.stand, what: "one of the man's poses")
    }

    /// A list of at most `cap` elements. A longer list is recorded and read as empty, so nothing is
    /// built from it. Without a default the key is required.
    func list<T>(
        _ key: String, cap: Int, default value: [T]? = nil,
        element: (inout UnkeyedDecodingContainer) throws -> T
    ) throws -> [T] {
        if !has(key), let value { return value }
        var items = try container.nestedUnkeyedContainer(forKey: DocKey(key))
        return try cappedList(&items, decoder: decoder, cap: cap, element: element)
    }

    func list<T: Decodable>(_ key: String, cap: Int, default value: [T]? = nil) throws -> [T] {
        try list(key, cap: cap, default: value) { try $0.decode(T.self) }
    }

    /// A map of at most `cap` entries, read in the order of their names. A larger map is recorded
    /// and read as empty.
    func map<T: Decodable>(_ key: String, cap: Int, default value: [String: T]? = nil) throws -> [String: T] {
        if !has(key), let value { return value }
        let entries = try container.nestedContainer(keyedBy: DocKey.self, forKey: DocKey(key))
        let keys = entries.allKeys
        if keys.count > cap {
            try report(key, "holds \(keys.count), at most \(cap)")
            return [:]
        }
        var result: [String: T] = [:]
        for name in keys.sorted(by: { $0.stringValue < $1.stringValue }) {
            result[name.stringValue] = try entries.decode(T.self, forKey: name)
        }
        return result
    }
}

/// The elements of an unkeyed container, if it holds at most `cap`; else the count is recorded and
/// nothing is read.
func cappedList<T>(
    _ items: inout UnkeyedDecodingContainer, decoder: Decoder, cap: Int,
    element: (inout UnkeyedDecodingContainer) throws -> T
) throws -> [T] {
    let count = items.count ?? 0
    if count > cap {
        try reportDocError(decoder, at: items.codingPath, "holds \(count), at most \(cap)")
        return []
    }
    var result: [T] = []
    result.reserveCapacity(count)
    while !items.isAtEnd { result.append(try element(&items)) }
    return result
}

/// Looks through a scene file's text before it is decoded, for what Foundation would refuse
/// without saying where: a number no Double holds (past ±1.8e308, or so small it would round to
/// zero), and nesting deeper than any scene needs, which a decoder would otherwise follow down.
/// Each is named by its path. Text that is not JSON ends the look; the decoder reports it then.
enum DocTextCheck {
    private enum Level {
        case object(key: String?, awaitingKey: Bool)
        case array(index: Int)
    }

    static func errors(_ data: Data, maxDepth: Int) -> [SceneDocError] {
        let bytes = [UInt8](data)
        var levels: [Level] = []
        var errors: [SceneDocError] = []
        var i = 0

        func path() -> String {
            var path = ""
            for level in levels {
                switch level {
                case .object(let key, let awaitingKey):
                    if let key, !awaitingKey { path += path.isEmpty ? key : "." + key }
                case .array(let index):
                    path += "[\(index)]"
                }
            }
            return path
        }

        while i < bytes.count {
            let byte = bytes[i]
            switch byte {
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                if levels.count == maxDepth {
                    return [SceneDocError(path: path(), message: "nested deeper than \(maxDepth)")]
                }
                levels.append(byte == UInt8(ascii: "{") ? .object(key: nil, awaitingKey: true) : .array(index: 0))
                i += 1
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                _ = levels.popLast()
                i += 1
            case UInt8(ascii: ","):
                switch levels.last {
                case .object(let key, _): levels[levels.count - 1] = .object(key: key, awaitingKey: true)
                case .array(let index): levels[levels.count - 1] = .array(index: index + 1)
                case nil: break
                }
                i += 1
            case UInt8(ascii: ":"):
                if case .object(let key, _) = levels.last {
                    levels[levels.count - 1] = .object(key: key, awaitingKey: false)
                }
                i += 1
            case UInt8(ascii: "\""):
                guard let (text, end) = string(bytes, from: i + 1) else { return errors }
                if case .object(_, true) = levels.last {
                    levels[levels.count - 1] = .object(key: text, awaitingKey: true)
                }
                i = end
            case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"):
                var end = i
                while end < bytes.count, isNumberByte(bytes[end]) { end += 1 }
                let literal = String(decoding: bytes[i..<end], as: UTF8.self)
                if !isRepresentable(literal) {
                    errors.append(SceneDocError(path: path(), message: "\(literal) is not a finite number"))
                }
                i = end
            default:
                i += 1
            }
        }
        return errors
    }

    /// The string starting at `start` (just past its quote), with simple escapes undone, and the
    /// index past its closing quote; nil when the text ends first.
    private static func string(_ bytes: [UInt8], from start: Int) -> (String, Int)? {
        var text: [UInt8] = []
        var i = start
        while i < bytes.count {
            let byte = bytes[i]
            if byte == UInt8(ascii: "\"") { return (String(decoding: text, as: UTF8.self), i + 1) }
            if byte == UInt8(ascii: "\\") {
                guard i + 1 < bytes.count else { return nil }
                let escaped = bytes[i + 1]
                switch escaped {
                case UInt8(ascii: "n"): text.append(0x0a)
                case UInt8(ascii: "t"): text.append(0x09)
                case UInt8(ascii: "r"): text.append(0x0d)
                case UInt8(ascii: "u"): text.append(contentsOf: [UInt8(ascii: "\\"), escaped])
                default: text.append(escaped)
                }
                i += 2
            } else {
                text.append(byte)
                i += 1
            }
        }
        return nil
    }

    private static func isNumberByte(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "-"), UInt8(ascii: "+"), UInt8(ascii: "."),
            UInt8(ascii: "e"), UInt8(ascii: "E"):
            return true
        default:
            return false
        }
    }

    /// Whether Foundation reads the literal as a number: not when it overflows, and not when it
    /// underflows to zero although its digits are not all zero.
    private static func isRepresentable(_ literal: String) -> Bool {
        guard let value = Double(literal) else { return true }  // not a number at all: the decoder's to say
        if !value.isFinite { return false }
        if value == 0 {
            let mantissa = literal.prefix { $0 != "e" && $0 != "E" }
            return !mantissa.contains { $0 >= "1" && $0 <= "9" }
        }
        return true
    }
}
