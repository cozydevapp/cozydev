import Foundation

/// solar-clawd's own preview renderer (`tools/preview/shader.mjs`: the sky shader in WebGL in headless Chrome),
/// run from a scratch copy of solar-clawd and never in its own tree.
///
/// The copy is made the way `.superpowers/look/solar-ref/INDEX.md`'s reference set was: the tree without `.git`,
/// `.preview`, `.worktrees` and `node_modules`, here by `rsync`, which brings an existing copy up to date. The
/// preview is bundled once a run by esbuild 0.24.0 through npx, as `tools/preview/run.sh` does, and then run with
/// node for each frame, as `tools/preview/sheet.sh` does, with `SOLAR_ROOT` at the copy, so everything it writes
/// lands in the copy's `.preview/`. Nothing here writes into solar-clawd's tree; the only commands run against it
/// are `rsync` reading it and `git --no-optional-locks rev-parse`/`status` reading which commit it is at, which
/// leave its index alone.
///
/// Since the copy is brought up to date with `rsync --delete`, the folder it goes into is checked first
/// (`checkCopy`): never solar-clawd itself, a folder inside it or a folder holding it, and never a folder with
/// something in it unless the tool made it, which a marker file says. One run holds the copy at a time, by a lock
/// file in it; a second run on the same copy is refused rather than let the two overwrite each other's frames.
public final class SolarPreview {
    public let source: URL
    public let copy: URL
    /// The Mac's own GPU through ANGLE's Metal backend, as Ghostty on a Mac draws on Metal; false for SwiftShader,
    /// the CPU renderer the reference set used, 10 to 20 times slower at a Retina size.
    public let gpu: Bool
    public let commit: String
    public let isDirty: Bool
    let node: URL
    var bundle: URL { copy.appendingPathComponent(".preview/shader.bundle.mjs") }

    public static let chrome = URL(fileURLWithPath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
    public static let defaultSource = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("solar-clawd")
    public static let defaultCopy = FileManager.default.temporaryDirectory.appendingPathComponent("cozydev-compare/solar-clawd")
    /// The file the tool writes into a copy it made, without which it will not `rsync --delete` into a folder that
    /// has anything in it.
    public static let marker = ".cozydev-compare-copy"
    static let lockName = ".cozydev-compare-lock"
    /// The lock file's descriptor while this run holds the copy.
    private var lock: Int32 = -1

    /// A folder's real path, with symlinks resolved even when the folder does not exist yet: the deepest part of
    /// the path that exists is resolved and the rest appended, so a new folder under a link into solar-clawd is
    /// still seen as inside it.
    static func real(_ url: URL) -> String {
        var head = url.standardizedFileURL
        var rest: [String] = []
        while !FileManager.default.fileExists(atPath: head.path), head.path != "/" {
            rest.insert(head.lastPathComponent, at: 0)
            head = head.deletingLastPathComponent()
        }
        var path = head.resolvingSymlinksInPath().path
        for part in rest { path = (path as NSString).appendingPathComponent(part) }
        return path
    }

    /// Whether a folder may take the copy: not solar-clawd, not inside it, not holding it, and either missing,
    /// empty, marked by an earlier run, or the default copy's own folder (made by the tool before the marker was).
    public static func checkCopy(source: URL, copy: URL) throws {
        // Compared without case, because the Mac's disk ignores it.
        let path = real(copy)
        let from = real(source).lowercased(), to = path.lowercased()
        if to == from { throw CompareError("--solar-copy \(copy.path) is solar-clawd itself; give a scratch folder of its own") }
        if to.hasPrefix(from + "/") { throw CompareError("--solar-copy \(copy.path) lies inside solar-clawd's own tree; give a scratch folder outside it") }
        if from.hasPrefix(to + "/") || to == "/" {
            throw CompareError("--solar-copy \(copy.path) holds solar-clawd, and copying into it would delete solar-clawd's files; give a scratch folder of its own")
        }
        let fm = FileManager.default
        var isFolder: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isFolder) else { return }
        guard isFolder.boolValue else { throw CompareError("--solar-copy \(copy.path) is a file, not a folder") }
        if fm.fileExists(atPath: (path as NSString).appendingPathComponent(marker)) { return }
        if to == real(defaultCopy).lowercased() { return }
        let contents = (try? fm.contentsOfDirectory(atPath: path)) ?? []
        if !contents.isEmpty {
            throw CompareError("--solar-copy \(copy.path) already holds files the tool did not put there (no \(marker)), and copying into it would delete them; give an empty or new folder")
        }
    }

    deinit {
        if lock >= 0 {
            flock(lock, LOCK_UN)
            close(lock)
        }
    }

    /// What is missing for solar-clawd's renderer, or nil when node, npx, Chrome and solar-clawd's preview are all
    /// there: the reason a compare cannot run, said plainly.
    public static func missing(source: URL = defaultSource) -> String? {
        if which("node") == nil { return "node is not on the PATH, and solar-clawd's preview runs on node" }
        if which("npx") == nil { return "npx is not on the PATH, and solar-clawd's preview is bundled by esbuild through npx" }
        if !FileManager.default.isExecutableFile(atPath: chrome.path) {
            return "Google Chrome is not at \(chrome.path), and solar-clawd's preview draws in headless Chrome"
        }
        if !FileManager.default.fileExists(atPath: source.appendingPathComponent("tools/preview/shader.mjs").path) {
            return "no solar-clawd at \(source.path) (tools/preview/shader.mjs is missing)"
        }
        return nil
    }

    static func which(_ name: String) -> URL? {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin"
        for dir in path.split(separator: ":").map(String.init) + ["/usr/local/bin", "/opt/homebrew/bin"] {
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    /// The copy brought up to date and the preview bundled in it.
    public init(source: URL = defaultSource, copy: URL = defaultCopy, gpu: Bool = true) throws {
        if let missing = Self.missing(source: source) { throw CompareError(missing) }
        try Self.checkCopy(source: source, copy: copy)
        let from = Self.real(source)
        self.source = source
        self.copy = copy
        self.gpu = gpu
        node = Self.which("node")!
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
        let to = Self.real(copy)
        try Data("made by cozydev-theme compare as a scratch copy of \(from); rsync --delete keeps it in step\n".utf8)
            .write(to: copy.appendingPathComponent(Self.marker), options: .atomic)
        // One run at a time on a copy.
        lock = open(copy.appendingPathComponent(Self.lockName).path, O_CREAT | O_RDWR, 0o644)
        guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else {
            throw CompareError("another compare is using the scratch copy \(copy.path); wait for it, or give this one its own --solar-copy")
        }
        // Trailing slashes: the tree's contents into the copy. Excluded paths are neither copied nor deleted.
        try Self.run(
            URL(fileURLWithPath: "/usr/bin/rsync"),
            ["-a", "--delete", "--exclude=.git", "--exclude=.preview", "--exclude=.worktrees", "--exclude=node_modules",
             "--exclude=/\(Self.marker)", "--exclude=/\(Self.lockName)", from + "/", to + "/"])
        // Frames an earlier run left are gone before this one draws, so a frame that fails cannot pass as drawn.
        let frames = copy.appendingPathComponent(".preview/compare")
        try? FileManager.default.removeItem(at: frames)
        try FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
        try Self.run(
            Self.which("npx")!,
            ["-y", "esbuild@0.24.0", "tools/preview/shader.mjs", "--bundle", "--platform=node", "--format=esm",
             "--log-level=warning", "--outfile=.preview/shader.bundle.mjs"],
            in: copy)
        // --no-optional-locks: git status would otherwise refresh solar-clawd's index, a write into its tree.
        let git = URL(fileURLWithPath: "/usr/bin/git")
        commit = (try? Self.run(git, ["--no-optional-locks", "-C", from, "rev-parse", "HEAD"], environment: ["GIT_OPTIONAL_LOCKS": "0"]))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "unknown"
        let status = (try? Self.run(git, ["--no-optional-locks", "-C", from, "status", "--porcelain"], environment: ["GIT_OPTIONAL_LOCKS": "0"])) ?? ""
        isDirty = !status.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// What the preview printed and where its PNG is.
    public struct Render {
        public var png: URL
        public var output: String
        /// The sun's place on its arc as the preview prints it (`scene {"elevation":…,"progress":…,"isDay":…}`).
        public var progress: Double?
        public var isDay: Bool?
    }

    /// One frame: shader.mjs with the moment's flags, its PNG named `name` in the copy's `.preview/compare/`.
    /// Tried three times, as sheet.sh's render() does, when headless Chrome gives up on a busy machine.
    public func render(_ arguments: [String], name: String) throws -> Render {
        let args = [bundle.path] + flags(arguments, name: name)
        try? FileManager.default.removeItem(at: copy.appendingPathComponent(".preview/compare/\(name).png"))
        var lastError: Error?
        for attempt in 0..<3 {
            do {
                let output = try Self.run(node, args, in: copy, environment: ["SOLAR_ROOT": copy.path])
                let png = copy.appendingPathComponent(".preview/compare/\(name).png")
                guard FileManager.default.fileExists(atPath: png.path) else {
                    throw CompareError("solar-clawd's preview wrote no \(png.path)")
                }
                var render = Render(png: png, output: output)
                if let line = output.split(separator: "\n").last(where: { $0.contains(" chars, scene ") }),
                    let json = line.range(of: "{").map({ line[$0.lowerBound...] }),
                    let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
                {
                    render.progress = object["progress"] as? Double
                    render.isDay = object["isDay"] as? Bool
                }
                return render
            } catch {
                lastError = error
                if attempt < 2 { Thread.sleep(forTimeInterval: 2) }
            }
        }
        throw lastError!
    }

    func flags(_ arguments: [String], name: String) -> [String] {
        arguments + ["--out", "compare/\(name)"] + (gpu ? ["--gpu"] : [])
    }

    /// The command line a person would type for this frame, from the copy.
    public func commandLine(_ arguments: [String], name: String) -> String {
        "cd \(copy.path) && SOLAR_ROOT=\(copy.path) node .preview/shader.bundle.mjs "
            + flags(arguments, name: name).map(Self.quoted).joined(separator: " ")
    }

    static func quoted(_ word: String) -> String {
        word.allSatisfy({ $0.isLetter || $0.isNumber || "-_.,:/=+@".contains($0) })
            ? word : "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Runs a program and returns what it printed; a non-zero exit throws with its error output.
    @discardableResult
    static func run(_ program: URL, _ arguments: [String], in directory: URL? = nil, environment: [String: String] = [:]) throws -> String {
        let process = Process()
        process.executableURL = program
        process.arguments = arguments
        if let directory { process.currentDirectoryURL = directory }
        var env = ProcessInfo.processInfo.environment
        for (k, v) in environment { env[k] = v }
        process.environment = env
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        // Read both pipes while it runs, so a long output cannot fill one and stall it.
        var outData = Data(), errData = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            outData = out.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        group.enter()
        DispatchQueue.global().async {
            errData = err.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        process.waitUntilExit()
        group.wait()
        let text = String(decoding: outData, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            let message = String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw CompareError("\(program.lastPathComponent) \(arguments.prefix(3).joined(separator: " ")) failed (\(process.terminationStatus)): \(message.suffix(1500))")
        }
        return text
    }
}
