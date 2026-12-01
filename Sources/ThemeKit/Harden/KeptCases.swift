import Foundation

/// A kept case that could not be read back.
public struct KeptCaseError: Error, CustomStringConvertible {
    public var message: String
    public var description: String { message }
}

/// The cases a long run kept: each scene packed with LZFSE beside a note of what was changed.
public enum KeptCases {
    static let suffix = ".scene.json.lzfse"

    /// `<name>.scene.json.lzfse` and `<name>.txt` (the note) in `folder`.
    public static func write(_ data: Data, name: String, note: String, to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let packed = try (data as NSData).compressed(using: .lzfse) as Data
        try packed.write(to: folder.appendingPathComponent(name + suffix), options: .atomic)
        try Data((note.hasSuffix("\n") ? note : note + "\n").utf8)
            .write(to: folder.appendingPathComponent(name + ".txt"), options: .atomic)
    }

    /// Every case of the folder, unpacked, by name; a file that cannot be unpacked throws, naming it.
    public static func load(_ folder: URL) throws -> [(name: String, data: Data)] {
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(suffix) }.sorted()
        return try files.map { file in
            let packed = try Data(contentsOf: folder.appendingPathComponent(file))
            guard let data = try? (packed as NSData).decompressed(using: .lzfse) as Data, !data.isEmpty else {
                throw KeptCaseError(message: "the kept case \(file) does not unpack")
            }
            return (String(file.dropLast(suffix.count)), data)
        }
    }
}
