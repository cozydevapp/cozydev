import CryptoKit
import Darwin
import Foundation

/// Glyph themes' sandbox runs kept by their whole input, so a bake whose sources have not changed fetches what the
/// run gave instead of running it again. A key is SHA-256 over every part of the run's input, each with its length
/// before it, and over the engine: the tool's own bytes, the macOS build and the machine. An entry is the run's
/// output (or the chars a run asked for) LZFSE-packed with the SHA-256 of the packed bytes; one that does not read
/// back whole is a miss and is removed. Entries live at `<folder>/<first two hex>/<key>`; the least recently read go
/// first when the folder is over its cap. ThemeKit makes none by default: only the cozydev-theme tool sets `current`.
public struct GlyphRunCache: Sendable {
    public let folder: URL, engine: String, cap: Int
    /// With `false`, `locked` throws `Busy` at once when another holder has the key, instead of waiting for it.
    public let wait: Bool
    /// With `true`, nothing is fetched (every run is made anew) and what is stored is still kept.
    public let fresh: Bool
    /// Told once, with the holder, when `locked` finds the key held and is about to wait for it.
    public let waiting: (@Sendable (Busy) -> Void)?

    public init(
        folder: URL, engine: String, cap: Int, wait: Bool = true, fresh: Bool = false,
        waiting: (@Sendable (Busy) -> Void)? = nil
    ) {
        self.folder = folder
        self.engine = engine
        self.cap = cap
        self.wait = wait
        self.fresh = fresh
        self.waiting = waiting
    }

    /// The cache bakes in this task use; none unless the tool binds one.
    @TaskLocal public static var current: GlyphRunCache?

    public static var defaultFolder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("cozydev-theme/runs", isDirectory: true)
    }

    /// 1 GiB for the tool inside an app bundle, 4 GiB for one built from the repository.
    public static func cap(executable: URL) -> Int {
        executable.path.contains(".app/Contents/") ? 1 << 30 : 4 << 30
    }

    /// The engine a run's output depends on beyond its input: SHA-256 of the executable's bytes, the macOS build
    /// (`kern.osversion`) and the machine (`hw.machine`), joined by `/`. `os` and `machine` are for tests.
    public static func engine(executable: URL, os: String? = nil, machine: String? = nil) throws -> String {
        let bytes = try Data(contentsOf: executable, options: .mappedIfSafe)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        return [digest, os ?? sysctl("kern.osversion"), machine ?? sysctl("hw.machine")].joined(separator: "/")
    }

    private static func sysctl(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "unknown" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "unknown" }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// What `JSSandbox.run` returns.
    struct Output: Equatable {
        var json: String
        var ticks: Int
        var heapPeak: Int
        var also: String?
        var bytes: [Data]
    }

    /// A run's output, or the message of the `COZY_WANTS_CHARS` exception a run threw to ask for chars.
    enum Stored: Equatable {
        case run(Output), ask(String)
    }

    /// Another process holds the key, and the caller would not wait.
    public struct Busy: Error, CustomStringConvertible {
        public var pid: Int32, label: String?
        public var description: String {
            "being baked by process \(pid)\(label.map { " (\($0))" } ?? ""); try again when it is done"
        }
        /// What a command line that waits for the holder says: "waiting for process <pid> (<label>), which bakes this
        /// run", without the parenthesis for no label, and "another process" for a pid the lock file did not give.
        public var waitingLine: String {
            (pid > 0 ? "waiting for process \(pid)" : "waiting for another process")
                + (label.map { " (\($0))" } ?? "") + ", which bakes this run"
        }
    }

    // MARK: The key

    func key(
        scripts: [(name: String, source: String)], call: String, argument: String, also: String?, budget: JSBudget
    ) -> String {
        var hasher = SHA256()
        func part(_ bytes: Data) {
            withUnsafeBytes(of: UInt64(bytes.count).littleEndian) { hasher.update(bufferPointer: $0) }
            hasher.update(data: bytes)
        }
        func part(_ text: String) { part(Data(text.utf8)) }
        func part(_ number: UInt64) { part(withUnsafeBytes(of: number.littleEndian) { Data($0) }) }
        func part(_ number: Int) { part(UInt64(bitPattern: Int64(number))) }

        part("scripts")
        part(scripts.count)
        for script in scripts {
            part(script.name)
            part(script.source)
        }
        part(call)
        part(argument)
        // A marker before the optional, so no `also` and an empty one are told apart.
        if let also {
            part(Data([1]))
            part(also)
        } else {
            part(Data([0]))
        }
        part(budget.interruptTicks)
        part(budget.heapBytes)
        part(budget.stackBytes)
        part(budget.seconds.bitPattern)
        part(budget.bytes)
        part(engine)
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Entries

    private static let format = Data("CZR1".utf8)
    /// The format word, SHA-256 of the packed body and the unpacked length (u64, little-endian).
    private static let headerBytes = 4 + 32 + 8

    func entry(_ key: String) -> URL {
        folder.appendingPathComponent(String(key.prefix(2)), isDirectory: true).appendingPathComponent(key)
    }

    /// The entry for `key` read back and checked, its modification time set to now (eviction sorts by it); nil
    /// when there is none, when the cache is fresh, or when it does not read back whole (it is then removed).
    func fetch(_ key: String) -> Stored? {
        guard !fresh else { return nil }
        let file = entry(key)
        guard let data = try? Data(contentsOf: file) else { return nil }
        guard let stored = Self.unpack(data) else {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return stored
    }

    /// Writes the entry beside its place and renames it in, then removes the least recently read over the cap.
    func store(_ key: String, _ stored: Stored) throws {
        let file = entry(key)
        let place = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let temporary = place.appendingPathComponent(".tmp-\(UUID().uuidString)")
        do {
            try Self.pack(stored).write(to: temporary)
            guard rename(temporary.path, file.path) == 0 else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: file.path])
            }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        try evict()
    }

    private static func pack(_ stored: Stored) throws -> Data {
        var body = Data()
        func number(_ value: UInt64) { withUnsafeBytes(of: value.littleEndian) { body.append(contentsOf: $0) } }
        func bytes(_ data: Data) {
            number(UInt64(data.count))
            body.append(data)
        }
        func text(_ value: String) { bytes(Data(value.utf8)) }
        switch stored {
        case .run(let output):
            body.append(0)
            text(output.json)
            number(UInt64(bitPattern: Int64(output.ticks)))
            number(UInt64(bitPattern: Int64(output.heapPeak)))
            if let also = output.also {
                body.append(1)
                text(also)
            } else {
                body.append(0)
            }
            number(UInt64(output.bytes.count))
            output.bytes.forEach(bytes)
        case .ask(let message):
            body.append(1)
            text(message)
        }
        let packed = try (body as NSData).compressed(using: .lzfse) as Data
        var data = format
        data.append(contentsOf: SHA256.hash(data: packed))
        withUnsafeBytes(of: UInt64(body.count).littleEndian) { data.append(contentsOf: $0) }
        data.append(packed)
        return data
    }

    private static func unpack(_ data: Data) -> Stored? {
        let data = Data(data)  // indices from 0
        guard data.count > headerBytes, data.prefix(4) == format else { return nil }
        let packed = data.suffix(from: headerBytes)
        guard Data(SHA256.hash(data: packed)) == data[4..<36] else { return nil }
        let length = data[36..<44].withUnsafeBytes { UInt64(littleEndian: $0.loadUnaligned(as: UInt64.self)) }
        guard let unpacked = try? (Data(packed) as NSData).decompressed(using: .lzfse) as Data,
            UInt64(unpacked.count) == length
        else { return nil }

        var reader = Reader(data: Data(unpacked))
        let stored: Stored
        switch reader.byte() {
        case 0:
            guard let json = reader.text(), let ticks = reader.number(), let heapPeak = reader.number() else {
                return nil
            }
            let also: String?
            switch reader.byte() {
            case 0: also = nil
            case 1:
                guard let text = reader.text() else { return nil }
                also = text
            default: return nil
            }
            guard let count = reader.number(), count >= 0, count <= unpacked.count else { return nil }
            var blobs: [Data] = []
            for _ in 0..<count {
                guard let blob = reader.bytes() else { return nil }
                blobs.append(blob)
            }
            stored = .run(Output(json: json, ticks: ticks, heapPeak: heapPeak, also: also, bytes: blobs))
        case 1:
            guard let message = reader.text() else { return nil }
            stored = .ask(message)
        default:
            return nil
        }
        return reader.offset == reader.data.count ? stored : nil
    }

    /// Reads the packed body's fields, nil past its end.
    private struct Reader {
        let data: Data
        var offset = 0

        mutating func byte() -> UInt8? {
            guard offset < data.count else { return nil }
            defer { offset += 1 }
            return data[offset]
        }

        mutating func number() -> Int? {
            guard data.count - offset >= 8 else { return nil }
            let value = data[offset..<(offset + 8)].withUnsafeBytes { UInt64(littleEndian: $0.loadUnaligned(as: UInt64.self)) }
            offset += 8
            return Int(Int64(bitPattern: value))
        }

        mutating func bytes() -> Data? {
            guard let count = number(), count >= 0, count <= data.count - offset else { return nil }
            defer { offset += count }
            return data.subdata(in: offset..<(offset + count))
        }

        mutating func text() -> String? {
            bytes().flatMap { String(data: $0, encoding: .utf8) }
        }
    }

    // MARK: The folder

    /// Every entry with its size and when it was last read; lock, progress and temporary files are not entries.
    private func entries() throws -> [(url: URL, bytes: Int, read: Date)] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        let places = try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        return try places.flatMap { place -> [(url: URL, bytes: Int, read: Date)] in
            guard (try? place.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return [] }
            return try FileManager.default.contentsOfDirectory(
                at: place, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
            ).compactMap { url in
                guard !url.lastPathComponent.contains(".") else { return nil }
                let values = try url.resourceValues(forKeys: Set(keys))
                guard values.isRegularFile == true else { return nil }
                return (url, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
            }
        }
    }

    private func evict() throws {
        var all = try entries()
        var total = all.reduce(0) { $0 + $1.bytes }
        guard total > cap else { return }
        all.sort { $0.read < $1.read }
        for entry in all where total > cap {
            try? FileManager.default.removeItem(at: entry.url)
            total -= entry.bytes
        }
    }

    public func size() throws -> (entries: Int, bytes: Int) {
        let all = try entries()
        return (all.count, all.reduce(0) { $0 + $1.bytes })
    }

    /// Removes the cache's own places, the folders named by a key's first two hex digits, with their entries, locks
    /// and temporaries; whatever else the folder holds is left, since a person may have named a folder of their own.
    public func clear() throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        let hex = Set("0123456789abcdef")
        for place in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            let name = place.lastPathComponent
            guard name.count == 2, name.allSatisfy(hex.contains),
                  (try? place.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            try FileManager.default.removeItem(at: place)
        }
    }

    // MARK: The lock

    /// Runs `body` holding `flock` on `<key>.lock`, into which the holder writes its pid and `label`. Another holder,
    /// in this process or another, waits, and is first told who holds it (`waiting`); with `wait: false` it is thrown
    /// `Busy` naming the holder instead. A lock that cannot be taken at all (a folder that cannot be written, a full
    /// disk, a file system without `flock`) runs `body` without it: the cache is a saving, never a reason a bake fails.
    func locked<T>(_ key: String, label: String? = nil, _ body: () throws -> T) throws -> T {
        let file = entry(key)
        guard (try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)) != nil else { return try body() }
        let path = file.path + ".lock"
        let descriptor = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { return try body() }
        defer { close(descriptor) }
        // Tried without waiting first, so a holder that waits can be told once whom it waits for.
        var told = false
        while flock(descriptor, wait && told ? LOCK_EX : LOCK_EX | LOCK_NB) != 0 {
            if errno == EINTR { continue }
            guard errno == EWOULDBLOCK else { return try body() }
            guard wait else { throw Self.holder(path) }
            waiting?(Self.holder(path))
            told = true
        }
        defer { flock(descriptor, LOCK_UN) }
        let line = Array("\(getpid())\n\(label ?? "")".utf8)
        ftruncate(descriptor, 0)
        _ = line.withUnsafeBytes { pwrite(descriptor, $0.baseAddress, $0.count, 0) }
        return try body()
    }

    /// The holder of a lock as its file names it.
    private static func holder(_ path: String) -> Busy {
        let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        let lines = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let pid = lines.first.flatMap { Int32($0) } ?? 0
        let label = lines.count > 1 && !lines[1].isEmpty ? String(lines[1]) : nil
        return Busy(pid: pid, label: label)
    }
}
