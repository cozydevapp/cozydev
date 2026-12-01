import CozyCore
import Foundation

/// A value a theme declares with `cozy.value(name, default)`: a number, a text or a flag. It is written as the JSON
/// number, string or boolean it is.
public enum ThemeValue: Codable, Equatable, Sendable {
    case number(Double), text(String), flag(Bool)

    public init(from decoder: Decoder) throws {
        let one = try decoder.singleValueContainer()
        if let flag = try? one.decode(Bool.self) {
            self = .flag(flag)
        } else if let number = try? one.decode(Double.self), number.isFinite {
            self = .number(number)
        } else if let text = try? one.decode(String.self) {
            self = .text(text)
        } else {
            throw DecodingError.dataCorruptedError(in: one, debugDescription: "a value is a number, a string or a boolean")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var one = encoder.singleValueContainer()
        switch self {
        case .number(let number): try one.encode(number)
        case .text(let text): try one.encode(text)
        case .flag(let flag): try one.encode(flag)
        }
    }

    /// The value as text: "3", "left", "true".
    public var raw: String {
        switch self {
        case .number(let number):
            return number == number.rounded() && abs(number) < 1e15 ? String(Int(number)) : "\(number)"
        case .text(let text): return text
        case .flag(let flag): return flag ? "true" : "false"
        }
    }

    /// The value as a JavaScript literal: 3, "left", true.
    public var javaScript: String {
        switch self {
        case .number, .flag: return raw
        case .text(let text):
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.withoutEscapingSlashes]
            return String(decoding: (try? encoder.encode(text)) ?? Data("\"\"".utf8), as: UTF8.self)
        }
    }

    /// The value as a person reads it in a line of output: a text in quotes, with control characters written out.
    public var shown: String {
        if case .text(let text) = self { return Printable.quoted(text) }
        return raw
    }

    /// "name=value" split at the first "="; the value's sort is read later, against the declared default.
    public static func parse(_ argument: String) throws -> (name: String, raw: String) {
        guard let equals = argument.firstIndex(of: "=") else {
            throw ThemeValueError("a value is name=value, not \(Printable.quoted(argument))")
        }
        let name = String(argument[..<equals])
        guard isName(name) else {
            throw ThemeValueError(
                "\(Printable.quoted(name)) is not a value's name: letters, digits, - _ and ., at most 64")
        }
        return (name, String(argument[argument.index(after: equals)...]))
    }

    /// The raw text as the sort of `like`: "3" is 3 for a number and "3" for a text; "true" or "false" for a flag.
    public static func read(_ raw: String, like declared: ThemeValue) throws -> ThemeValue {
        switch declared {
        case .text:
            return .text(raw)
        case .flag:
            guard raw == "true" || raw == "false" else {
                throw ThemeValueError("the value is true or false, not \(Printable.quoted(raw))")
            }
            return .flag(raw == "true")
        case .number:
            guard let number = Double(raw.trimmingCharacters(in: .whitespaces)), number.isFinite else {
                throw ThemeValueError("the value is a number, not \(Printable.quoted(raw))")
            }
            return .number(number)
        }
    }

    /// A name in a line of output: raw when it is a value's name, else quoted and escaped.
    static func printed(_ name: String) -> String {
        isName(name) ? name : Printable.name(name)
    }

    /// A value's name: letters, digits, "-", "_" and ".", at most 64.
    public static func isName(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 64
            && text.unicodeScalars.allSatisfy {
                $0.isASCII && (("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0)
                    || "-_.".unicodeScalars.contains($0))
            }
    }
}

/// Why a value was refused.
public struct ThemeValueError: Error, CustomStringConvertible {
    public var description: String

    init(_ description: String) {
        self.description = description
    }
}

/// Writing a chosen value back into the theme's source.
public enum ValueKeep {
    /// The one source in which `cozy.value("<name>", <literal>` was rewritten to the new literal, and its new text.
    /// Throws when the call is not found exactly once in all sources together, or its default is not a number, a
    /// string or a boolean literal of the sort of `value`.
    public static func rewrite(
        sources: [(name: String, text: String)], name: String, to value: ThemeValue
    ) throws -> (name: String, text: String) {
        var found: [(source: Int, start: Int, end: Int, old: ThemeValue)] = []
        var calls = 0
        for (index, source) in sources.enumerated() {
            let scalars = Array(source.text.unicodeScalars)
            for call in callsOf(name, in: scalars) {
                calls += 1
                if let literal = call { found.append((index, literal.start, literal.end, literal.value)) }
            }
        }
        guard calls == 1 else {
            throw ThemeValueError(
                calls == 0
                    ? "no cozy.value(\"\(name)\", …) call in the sources"
                    : "cozy.value(\"\(name)\", …) is called \(calls) times in the sources, and a value lives at one call")
        }
        guard let one = found.first else {
            throw ThemeValueError(
                "the default of cozy.value(\"\(name)\", …) is not a number, a string or true or false written out, so it is not rewritten")
        }
        switch (one.old, value) {
        case (.number, .number), (.text, .text), (.flag, .flag): break
        default: throw ThemeValueError("\(name) is declared as a different sort of value than \(value.raw)")
        }
        var scalars = Array(sources[one.source].text.unicodeScalars)
        var literal = String.UnicodeScalarView()
        literal.append(contentsOf: value.javaScript.unicodeScalars)
        scalars.replaceSubrange(one.start..<one.end, with: Array(literal))
        var text = String.UnicodeScalarView()
        text.append(contentsOf: scalars)
        return (sources[one.source].name, String(text))
    }

    private typealias Literal = (start: Int, end: Int, value: ThemeValue)

    /// Every `cozy.value(` call with `name` as its first argument, each with its default's span when that is a
    /// literal followed by `)`.
    private static func callsOf(_ name: String, in text: [Unicode.Scalar]) -> [Literal?] {
        let head = Array("cozy.value(".unicodeScalars)
        let wanted = Array(name.unicodeScalars)
        var found: [Literal?] = []
        var at = 0
        while at + head.count <= text.count {
            guard text[at..<(at + head.count)].elementsEqual(head) else {
                at += 1
                continue
            }
            var i = at + head.count
            at = i
            skipSpace(text, &i)
            guard i < text.count, text[i] == "\"" || text[i] == "'" else { continue }
            let quote = text[i]
            i += 1
            guard i + wanted.count < text.count, text[i..<(i + wanted.count)].elementsEqual(wanted),
                text[i + wanted.count] == quote
            else { continue }
            i += wanted.count + 1
            skipSpace(text, &i)
            guard i < text.count, text[i] == "," else {
                found.append(nil)
                continue
            }
            i += 1
            skipSpace(text, &i)
            let start = i
            guard let value = literal(text, &i) else {
                found.append(nil)
                continue
            }
            let end = i
            skipSpace(text, &i)
            if i < text.count, text[i] == ")" {
                found.append((start, end, value))
            } else {
                found.append(nil)
            }
        }
        return found
    }

    private static func skipSpace(_ text: [Unicode.Scalar], _ i: inout Int) {
        while i < text.count, text[i] == " " || text[i] == "\t" || text[i] == "\n" || text[i] == "\r" { i += 1 }
    }

    /// A number, a quoted string or true or false at `i`; `i` moves past it.
    private static func literal(_ text: [Unicode.Scalar], _ i: inout Int) -> ThemeValue? {
        guard i < text.count else { return nil }
        let start = i
        for (word, value) in [("true", true), ("false", false)] {
            let scalars = Array(word.unicodeScalars)
            guard start + scalars.count <= text.count, text[start..<(start + scalars.count)].elementsEqual(scalars) else { continue }
            let after = i + word.count
            if after < text.count, isWordScalar(text[after]) { return nil }
            i = after
            return .flag(value)
        }
        if text[i] == "\"" || text[i] == "'" {
            let quote = text[i]
            var j = i + 1
            var body = String.UnicodeScalarView()
            while j < text.count, text[j] != quote {
                if text[j] == "\\" || text[j] == "\n" { return nil }
                body.append(text[j])
                j += 1
            }
            guard j < text.count else { return nil }
            i = j + 1
            return .text(String(body))
        }
        var j = i
        if text[j] == "-" { j += 1 }
        let digits = j
        while j < text.count, ("0"..."9").contains(text[j]) { j += 1 }
        guard j > digits else { return nil }
        if j < text.count, text[j] == "." {
            j += 1
            let fraction = j
            while j < text.count, ("0"..."9").contains(text[j]) { j += 1 }
            guard j > fraction else { return nil }
        }
        if j < text.count, text[j] == "e" || text[j] == "E" {
            j += 1
            if j < text.count, text[j] == "+" || text[j] == "-" { j += 1 }
            let exponent = j
            while j < text.count, ("0"..."9").contains(text[j]) { j += 1 }
            guard j > exponent else { return nil }
        }
        var written = String.UnicodeScalarView()
        written.append(contentsOf: text[i..<j])
        guard let number = Double(String(written)), number.isFinite else { return nil }
        i = j
        return .number(number)
    }

    private static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        scalar.isASCII && (scalar.properties.isAlphabetic || ("0"..."9").contains(scalar) || scalar == "_" || scalar == "$")
    }
}
