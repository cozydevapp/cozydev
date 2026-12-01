import CozyCore
import Foundation

/// A stranger's text as the tool prints it: line by line, so that every printed line begins as the tool's own
/// lines of that kind do and none of it holds a control character.
enum SaidLines {
    static let longestLine = 400
    static let mostLines = 40

    /// `text` split at every line break, each line `cleaned` and cut at 400 scalars, beginning with `prefix`; at
    /// most 40 lines, the last of them saying how many more there were when the text had more.
    static func of(_ text: String, each prefix: String) -> [String] {
        var lines: [String] = []
        var current = String.UnicodeScalarView()
        func finish() {
            let line = ThemeCatalog.cleaned(String(current))
            current = String.UnicodeScalarView()
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            lines.append(prefix + String(String.UnicodeScalarView(line.unicodeScalars.prefix(longestLine))))
        }
        var previousWasReturn = false
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0A where previousWasReturn: previousWasReturn = false
            case 0x0A, 0x0D, 0x2028, 0x2029:
                finish()
                previousWasReturn = scalar.value == 0x0D
            default:
                previousWasReturn = false
                current.append(scalar)
            }
        }
        finish()
        if lines.isEmpty { return [prefix + "(no text)"] }
        guard lines.count > mostLines else { return lines }
        let more = lines.count - (mostLines - 1)
        return Array(lines.prefix(mostLines - 1)) + [prefix + "... and \(more) more line\(more == 1 ? "" : "s")"]
    }
}
