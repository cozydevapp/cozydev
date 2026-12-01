import Foundation
import Testing

/// The theme skill ships in the app's bundle and into a person's work folder, where there is no repository: every
/// path the general skill names must lead somewhere there. What holds only in the repository is in `in-the-repo.md`,
/// which the bundle leaves out, so it is the one file not read here.
@Suite struct SkillPointersTests {
    static let skill = repo.appendingPathComponent(".claude/skills/cozydev-theme")

    /// The words a line is read as: split at white space, with the quoting and punctuation around a path taken off.
    static func words(_ line: Substring) -> [String] {
        let leading = CharacterSet(charactersIn: "`(\"'[*<")
        let trailing = CharacterSet(charactersIn: "`)\"',;:.*]>")
        return line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map { word in
            var w = String(word)
            while let c = w.unicodeScalars.first, leading.contains(c) { w.removeFirst() }
            while let c = w.unicodeScalars.last, trailing.contains(c) { w.removeLast() }
            return w
        }
    }

    @Test func everyPointerInTheSkillLeadsSomewhereInTheBundle() throws {
        let files = FileManager.default
        let pages = try files.contentsOfDirectory(at: Self.skill, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "md" && $0.lastPathComponent != "in-the-repo.md" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        try #require(pages.count >= 9, "the skill's pages: \(pages.map(\.lastPathComponent))")

        let reading = try String(contentsOf: Self.skill.appendingPathComponent("reading.list"), encoding: .utf8)
            .split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        let bundledData = try Data(contentsOf: repo.appendingPathComponent("Themes/bundled.json"))
        // Only the rows without `community` have their sources in the bundle; a shared theme ships its scene file
        // alone, so a pointer into its folder leads nowhere there and is not among these.
        let bundled = Set(((try JSONSerialization.jsonObject(with: bundledData) as? [String: Any])?["themes"]
            as? [[String: Any]] ?? []).filter { $0["community"] as? Bool != true }.compactMap { $0["id"] as? String })
        try #require(!bundled.isEmpty)

        let outside = ["Sources/", "Tests/", "docs/", "scripts/", ".superpowers/", "lab/", "App/", "~/solar-clawd",
                       "CLAUDE.md"]
        var faults: [String] = []
        for page in pages {
            let text = try String(contentsOf: page, encoding: .utf8)
            for (n, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let at = "\(page.lastPathComponent):\(n + 1)"
                for word in Self.words(line) {
                    if let prefix = outside.first(where: { word.hasPrefix($0) }) {
                        faults.append("\(at): \(word) leads into the repository (\(prefix))")
                    }
                    // `reading/` alone names the folder; a pointer names a file in it.
                    if word.hasPrefix("reading/"), word.count > "reading/".count {
                        let name = String(word.dropFirst("reading/".count))
                        let lines = reading.filter { ($0 as NSString).lastPathComponent == name }
                        if lines.isEmpty {
                            faults.append("\(at): \(word) is on no line of reading.list")
                        } else if !lines.allSatisfy({ files.fileExists(atPath: repo.appendingPathComponent($0).path) }) {
                            faults.append("\(at): \(word) is on reading.list as \(lines), which is not in the repository")
                        }
                    }
                    let parts = word.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
                    if parts.count >= 3, parts[0] == "Themes", bundled.contains(parts[1]), !parts[2].isEmpty {
                        let id = parts[1]
                        let file = parts.dropFirst(2).joined(separator: "/")
                        let copied = file == "manifest.json" || file == "moments.json"
                            || (file.hasSuffix(".js") && !file.contains("/"))
                        let written = file == "\(id).scene.json" || file == "\(id).cost.json"
                        if !copied && !written {
                            faults.append("\(at): \(word) is no file the bundle copies or a bake or a cost run writes")
                        } else if copied && !files.fileExists(atPath: repo.appendingPathComponent(word).path) {
                            faults.append("\(at): \(word) is not in the repository's Themes/")
                        }
                    }
                }
            }
        }
        #expect(faults.isEmpty, "\(faults.count) pointers lead nowhere in the bundle:\n\(faults.joined(separator: "\n"))")
    }
}
