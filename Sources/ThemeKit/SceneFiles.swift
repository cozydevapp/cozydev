import CryptoKit
import CozyCore
import Foundation
import SceneEngine

/// Scene files' documents, each decoded once for its content: looked up by the SHA-256 of the file's bytes, so a
/// file that changed is decoded again. The tool's and the tests' only; the app reads through `DocScene.load`.
final class SceneFiles: @unchecked Sendable {
    /// The process's own, which `Shot.doc` and `ShotRun` read through.
    static let shared = SceneFiles()

    private let most: Int
    private let lock = NSLock()
    private var kept: [SHA256.Digest: SceneDoc] = [:]
    /// The digests kept, the one asked for longest ago first.
    private var order: [SHA256.Digest] = []
    private var decoded = 0

    /// `most`: how many documents are kept; the one asked for longest ago goes first, so `watch` does not grow
    /// with every bake.
    init(most: Int = 8) { self.most = max(1, most) }

    /// The file's document. The bytes are read through `DocScene.read`, so the size cap and the regular-file
    /// check hold; a refused file throws the same `DocSceneError` each time it is asked for, and is never kept.
    func doc(_ file: URL) throws -> SceneDoc {
        let data = try DocScene.read(file)
        let key = SHA256.hash(data: data)
        if let found = lock.withLock({ touch(key) }) { return found }
        // Decoded outside the lock, so a slow decode holds no other file up; two threads asking for the same new
        // content at once may each decode it once, and the second's result simply replaces the first's.
        let result = SceneDocReader.read(data)
        lock.withLock { decoded += 1 }
        switch result {
        case .failure(let refused):
            throw DocSceneError(file: file, errors: refused.errors)
        case .success(let doc):
            lock.withLock {
                if kept[key] == nil { order.append(key) }
                kept[key] = doc
                while order.count > most { kept[order.removeFirst()] = nil }
            }
            return doc
        }
    }

    /// How many times this one has decoded a file's bytes.
    var decodes: Int { lock.withLock { decoded } }

    /// The kept document for `key`, now the newest asked for. Called with the lock held.
    private func touch(_ key: SHA256.Digest) -> SceneDoc? {
        guard let doc = kept[key] else { return nil }
        order.removeAll { $0 == key }
        order.append(key)
        return doc
    }
}
