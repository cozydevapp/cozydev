import CozyCore
import Foundation

/// `cozydev-theme watch <folder>`: the theme baked again on every save. The folder is looked at ten times a second,
/// every file in it but dot files, the scene files and maps the bake writes and the theme files export writes; when one
/// is new, changed or gone, the bake waits until the folder has been quiet for `quiet`, so an editor's burst of writes
/// bakes once.
///
/// A bake that fails writes nothing (`Bake.bake` writes only a doc the reader takes), so the scene file stays the
/// last good one and a cozydev that watches it keeps showing that. The first look bakes at once, so the scene file
/// is the folder's own from the start.
public final class ThemeWatch {
    public enum Outcome {
        case baked(BakeReport, seconds: Double)
        case failed(Error)
    }

    public static let interval: TimeInterval = 0.1

    public let folder: URL
    private let quiet: TimeInterval
    private let budget: JSBudget
    /// What each file looked like at the last look; nil before the first.
    private var seen: [String: Signature]?
    /// When the last change was seen, while a bake waits for quiet.
    private var changedAt: TimeInterval?

    struct Signature: Equatable {
        var size: Int
        var modified: Date
    }

    public init(folder: URL, quiet: TimeInterval = 0.3, budget: JSBudget = JSBudget()) {
        self.folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        self.quiet = quiet
        self.budget = budget
    }

    /// One look at the folder at `now`, seconds on a clock that only moves on: the bake's outcome when it baked,
    /// nil when it did not.
    public func poll(now: TimeInterval) -> Outcome? {
        let files = Self.files(in: folder)
        let before = seen
        seen = files
        guard let before else { return bake() }
        if files != before { changedAt = now }
        guard let changedAt, now - changedAt >= quiet else { return nil }
        self.changedAt = nil
        return bake()
    }

    /// Looks for good: every outcome to `report`, until the process ends.
    public func run(report: (Outcome) -> Void) -> Never {
        let start = Date()
        while true {
            if let outcome = poll(now: Date().timeIntervalSince(start)) { report(outcome) }
            Thread.sleep(forTimeInterval: Self.interval)
        }
    }

    private func bake() -> Outcome {
        let start = Date()
        do {
            let report = try Bake.bake(folder: folder, budget: budget)
            return .baked(report, seconds: Date().timeIntervalSince(start))
        } catch {
            return .failed(error)
        }
    }

    /// Every file in the folder and under it, by its path inside, but dot files, what the bake writes, `*.scene.json`
    /// and `*.scene.map.json`, and what export writes beside the sources, `*.cozytheme`.
    static func files(in folder: URL) -> [String: Signature] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let walk = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return [:] }
        var files: [String: Signature] = [:]
        for case let url as URL in walk {
            let name = url.lastPathComponent
            guard !name.hasSuffix(".scene.json"), !name.hasSuffix(SourceMap.fileSuffix),
                !name.hasSuffix("." + ThemeFolder.fileExtension),
                let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true
            else { continue }
            let path = url.resolvingSymlinksInPath().path
            files[path] = Signature(size: values.fileSize ?? 0, modified: values.contentModificationDate ?? .distantPast)
        }
        return files
    }
}
