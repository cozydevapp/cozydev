import Foundation

/// What cozydev does with a link the user ⌘-clicked in a terminal.
///
/// The text in a terminal is written by whatever program runs there, and an
/// OSC 8 link can point anywhere. So only links whose handling is well known
/// open at once: web pages and mail. A file on this Mac is shown in Finder
/// rather than opened, so a printed link cannot start an app or a script. A
/// file URL naming another host is refused outright: it is never opened, not
/// even after asking. Anything else could start any app registered for its
/// scheme, and the user is asked first, with the whole URL in view.
public enum LinkRule {
    public enum Action: Equatable {
        /// Open with the default app for the URL.
        case open
        /// Select the file in Finder.
        case reveal
        /// Show the URL and let the user choose.
        case ask
        /// Do nothing but tell the user it was not opened.
        case refuse
    }

    public static func action(for url: URL) -> Action {
        switch url.scheme?.lowercased() {
        case "http", "https":
            // "https:relative" has a scheme and no host, and handlers may
            // resolve it against different bases.
            guard let host = url.host, !host.isEmpty else { return .ask }
            return hidesPartOfItself(url) ? .ask : .open
        case "mailto":
            // A bare "mailto:" would only open an empty message.
            guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  !components.path.isEmpty else { return .ask }
            return hidesPartOfItself(url) ? .ask : .open
        case "file":
            // Only this machine's files; a file URL naming another host could
            // reach out over the network, or mount a share and run from it.
            if let host = url.host, !host.isEmpty, host.lowercased() != "localhost" { return .refuse }
            return .reveal
        default:
            return .ask
        }
    }

    /// Whether the address, once percent-decoding is undone, carries a mark
    /// that hides or reorders part of it. Text that cannot be decoded counts.
    /// A format character or a line or paragraph separator asks anywhere; a
    /// control asks only before the query or fragment, since a line break
    /// there is what a prefilled issue or message carries.
    private static func hidesPartOfItself(_ url: URL) -> Bool {
        let text = url.absoluteString
        guard let decoded = text.removingPercentEncoding else { return true }
        let beforeQuery = text.firstIndex(where: { $0 == "?" || $0 == "#" }).map { String(text[..<$0]) } ?? text
        guard let decodedBefore = beforeQuery.removingPercentEncoding else { return true }
        for scalar in decoded.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .format, .lineSeparator, .paragraphSeparator: return true
            default: break
            }
        }
        return decodedBefore.unicodeScalars.contains { $0.value <= 0x1F || (0x7F...0x9F).contains($0.value) }
    }

    /// The URL as the confirmation sheet shows it: whole, with every
    /// character that could hide or reorder part of it named as `<U+XXXX>`.
    public static func displayString(for url: URL) -> String {
        displayString(text: url.absoluteString)
    }

    static func displayString(text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            if isHiding(scalar) {
                result += "<U+" + String(scalar.value, radix: 16, uppercase: true).leftPadded(to: 4) + ">"
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    /// Controls, format characters (bidi overrides, zero-width spaces) and
    /// the line and paragraph separators.
    private static func isHiding(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x00...0x1F, 0x7F...0x9F, 0x2028, 0x2029: return true
        default: return scalar.properties.generalCategory == .format
        }
    }
}

private extension String {
    func leftPadded(to width: Int) -> String {
        count >= width ? self : String(repeating: "0", count: width - count) + self
    }
}
