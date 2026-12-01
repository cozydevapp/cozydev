import CozyCore
import Foundation
import GhosttyKit

/// Process-wide libghostty setup.
public enum GhosttyRuntime {
    nonisolated(unsafe) private static var prepared = false
    private static let lock = NSLock()

    /// Runs `ghostty_init` once per process. The app must call this with its
    /// bundle's resources directory before it creates any config, because
    /// libghostty reads `GHOSTTY_RESOURCES_DIR` during init. A second call is
    /// a no-op, so the directory of the first call wins.
    ///
    /// libghostty only learns the arguments given here, not later ones, so
    /// the process arguments are not passed on: callers hand them to
    /// `GhosttyConfig` as `cliArgs` instead.
    public static func prepare(resourcesDirectory: URL?) {
        lock.lock()
        defer { lock.unlock() }
        guard !prepared else { return }
        prepared = true
        if let dir = resourcesDirectory {
            setenv("GHOSTTY_RESOURCES_DIR", dir.path, 1)
        }
        var name = Array("cozydev".utf8CString)
        name.withUnsafeMutableBufferPointer { buf in
            var argv: [UnsafeMutablePointer<CChar>?] = [buf.baseAddress, nil]
            _ = ghostty_init(1, &argv)
        }
    }
}

/// A finalized Ghostty config, assembled in cozydev's fixed order.
public final class GhosttyConfig {
    let raw: ghostty_config_t
    public let diagnostics: [String]

    /// Load order: defaults, the look's theme, the window's values, the user file, `cliArgs`,
    /// the includes the user's files name, the window's family, then the
    /// locked keys, then finalize. Diagnostics
    /// are collected and never fatal.
    public init(plan: ConfigPlan, cliArgs: [String]) {
        GhosttyRuntime.prepare(resourcesDirectory: nil)
        let config = ghostty_config_new()!
        raw = config

        Self.loadText(plan.defaults, into: config)
        // Ghostty reads a theme's file at finalize and lays it under every line loaded, so the file is kept until
        // then.
        let look = Self.writeLook(plan.look)
        defer { if let look { try? FileManager.default.removeItem(at: look) } }
        if let look { Self.loadText("theme = \(look.path)\n", into: config) }
        Self.loadText(plan.window, into: config)
        if let user = plan.userFile {
            ghostty_config_load_file(config, user.path)
        }
        // libghostty reads command-line arguments from what ghostty_init was
        // given, so they go in as lines of a file instead.
        let cliLines = cliArgs.map { $0.hasPrefix("--") ? String($0.dropFirst(2)) : $0 }
        Self.loadText(cliLines.map { $0 + "\n" }.joined(), into: config)
        ghostty_config_load_recursive_files(config)
        // font-family is a list that each line appends to (Config.zig:164),
        // so loading the window's family last leaves the person's first.
        Self.loadText(plan.windowFamily, into: config)
        Self.loadText(plan.locked, into: config)
        ghostty_config_finalize(config)

        var found: [String] = []
        for i in 0..<ghostty_config_diagnostics_count(config) {
            if let message = ghostty_config_get_diagnostic(config, i).message {
                found.append(String(cString: message))
            }
        }
        diagnostics = found
    }

    deinit { ghostty_config_free(raw) }

    /// Keys that Ghostty stores as f32. The C API copies the value out at the
    /// size the caller asks for and cannot check it, so the width has to be
    /// right. Every other numeric key cozydev reads is an f64.
    private static let float32Keys: Set<String> = ["font-size"]

    public func double(_ key: String) -> Double? {
        if Self.float32Keys.contains(key) {
            var value: Float = 0
            return get(key, &value) ? Double(value) : nil
        }
        var value: Double = 0
        return get(key, &value) ? value : nil
    }

    public func bool(_ key: String) -> Bool? {
        var value = false
        return get(key, &value) ? value : nil
    }

    /// What the person's side decides among the keys the window offers. The
    /// config is built twice with different window values under the person's
    /// side; a key that answers the same in both is the person's, even when
    /// it equals the window's own value. `font-family` cannot be read back
    /// (`ghostty_config_get` answers false), so its mark is the first family
    /// of the main file's text and the `--font-family` arguments after it:
    /// the face the text is drawn in. An include that sets a family shows no
    /// mark, and the family still wins by the order.
    public static func fileWins(plan: ConfigPlan, cliArgs: [String]) -> FileWins {
        var low = plan, high = plan
        low.window = "font-size = 7\nfont-thicken = false\n"
        high.window = "font-size = 8\nfont-thicken = true\n"
        low.windowFamily = ""
        high.windowFamily = ""
        let a = GhosttyConfig(plan: low, cliArgs: cliArgs)
        let b = GhosttyConfig(plan: high, cliArgs: cliArgs)
        func same<T: Equatable>(_ x: T?, _ y: T?) -> T? { x == y ? x : nil }

        // The arguments are loaded as lines after the file (see init), so the
        // two texts in that order give the list as Ghostty builds it.
        var text = plan.userFile.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        if !text.isEmpty, !text.hasSuffix("\n") { text += "\n" }
        text += cliArgs.map { ($0.hasPrefix("--") ? String($0.dropFirst(2)) : $0) + "\n" }.joined()
        return FileWins(
            fontFamily: ConfigFileText.firstListValue(of: "font-family", in: text),
            fontSize: same(a.double("font-size"), b.double("font-size")),
            fontThicken: same(a.bool("font-thicken"), b.bool("font-thicken"))
        )
    }

    /// A colour key's value, `foreground` or `background`.
    public func color(_ key: String) -> RGB? {
        var value = ghostty_config_color_s()
        return get(key, &value) ? RGB(r: value.r, g: value.g, b: value.b) : nil
    }

    /// Colour `index` of the 256 in the palette.
    public func paletteColor(_ index: Int) -> RGB? {
        guard (0..<256).contains(index) else { return nil }
        var value = ghostty_config_palette_s()
        guard get("palette", &value) else { return nil }
        return withUnsafeBytes(of: &value.colors) { raw in
            let c = raw.bindMemory(to: ghostty_config_color_s.self)[index]
            return RGB(r: c.r, g: c.g, b: c.b)
        }
    }

    /// The whole palette, 256 colours.
    private func palette() -> [RGB]? {
        var value = ghostty_config_palette_s()
        guard get("palette", &value) else { return nil }
        return withUnsafeBytes(of: &value.colors) { raw in
            raw.bindMemory(to: ghostty_config_color_s.self).map { RGB(r: $0.r, g: $0.g, b: $0.b) }
        }
    }

    /// What the person's side decides of the colours. The config is built twice with two look themes that differ
    /// in every colour; a colour that answers the same in both is the person's (a line of the file, a launch
    /// argument, or a theme the file names), even when it equals cozydev's own, as `fileWins` does for the font.
    public static func fileColors(plan: ConfigPlan, cliArgs: [String]) -> FileColors {
        func theme(_ hex: String) -> String {
            "background = \(hex)\nforeground = \(hex)\n" + (0..<256).map { "palette = \($0)=\(hex)\n" }.joined()
        }
        var dark = plan, light = plan
        dark.look = theme("#000000")
        light.look = theme("#ffffff")
        let a = GhosttyConfig(plan: dark, cliArgs: cliArgs)
        let b = GhosttyConfig(plan: light, cliArgs: cliArgs)
        func same(_ x: RGB?, _ y: RGB?) -> RGB? { x == y ? x : nil }
        var palette: [Int: RGB] = [:]
        if let pa = a.palette(), let pb = b.palette() {
            for i in 0..<256 where pa[i] == pb[i] { palette[i] = pa[i] }
        }
        return FileColors(
            foreground: same(a.color("foreground"), b.color("foreground")),
            background: same(a.color("background"), b.color("background")),
            palette: palette)
    }

    /// The folder the look's theme file goes in: the temporary folder, or `/private/tmp` when its path holds a
    /// `,`, `:` or `=`, which Ghostty would read in a `theme` line as a light and dark pair.
    public static func lookThemeFolder(temporary: String) -> String {
        temporary.contains(where: { ",:=".contains($0) }) ? "/private/tmp" : temporary
    }

    private func get(_ key: String, _ out: UnsafeMutableRawPointer) -> Bool {
        ghostty_config_get(raw, out, key, UInt(key.utf8.count))
    }

    /// The look's theme written to a file of its own, or nil when there is none.
    private static func writeLook(_ text: String) -> URL? {
        guard !text.isEmpty else { return nil }
        let folder = lookThemeFolder(temporary: FileManager.default.temporaryDirectory.path)
        let url = URL(fileURLWithPath: folder).appendingPathComponent("cozydev-look-\(UUID().uuidString)")
        return (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil ? url : nil
    }

    private static func loadText(_ text: String, into config: ghostty_config_t) {
        guard !text.isEmpty else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-config-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }
        guard (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil else { return }
        ghostty_config_load_file(config, url.path)
    }
}
