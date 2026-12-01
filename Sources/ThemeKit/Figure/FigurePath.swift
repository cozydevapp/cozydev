import CoreGraphics
import Foundation

/// Reads the small subset of SVG path data the figure rigs use: absolute M, L, C, Q and Z.
public enum FigurePath {
    public struct ParseError: Error, Equatable {
        public let message: String
    }

    public static func parse(_ d: String) throws -> CGPath {
        var tokens: [String] = []
        var number = ""
        func flush() {
            if !number.isEmpty { tokens.append(number); number = "" }
        }
        for ch in d {
            if ch.isLetter {
                flush()
                tokens.append(String(ch))
            } else if ch == " " || ch == "," || ch == "\n" || ch == "\t" {
                flush()
            } else if ch == "-" {
                flush()
                number = "-"
            } else {
                number.append(ch)
            }
        }
        flush()

        let path = CGMutablePath()
        var i = 0
        var open = false

        func take(_ n: Int) throws -> [Double] {
            var out: [Double] = []
            for _ in 0..<n {
                guard i < tokens.count, let v = Double(tokens[i]) else {
                    throw ParseError(message: "expected a number at token \(i)")
                }
                out.append(v)
                i += 1
            }
            return out
        }

        while i < tokens.count {
            let cmd = tokens[i]
            i += 1
            switch cmd {
            case "M":
                let v = try take(2)
                path.move(to: CGPoint(x: v[0], y: v[1]))
                open = true
            case "L":
                guard open else { throw ParseError(message: "L before M") }
                let v = try take(2)
                path.addLine(to: CGPoint(x: v[0], y: v[1]))
            case "C":
                guard open else { throw ParseError(message: "C before M") }
                let v = try take(6)
                path.addCurve(
                    to: CGPoint(x: v[4], y: v[5]),
                    control1: CGPoint(x: v[0], y: v[1]),
                    control2: CGPoint(x: v[2], y: v[3]))
            case "Q":
                guard open else { throw ParseError(message: "Q before M") }
                let v = try take(4)
                path.addQuadCurve(to: CGPoint(x: v[2], y: v[3]), control: CGPoint(x: v[0], y: v[1]))
            case "Z":
                path.closeSubpath()
            default:
                throw ParseError(message: "unsupported command \(cmd)")
            }
        }
        return path
    }
}
