import CozyCore
import Foundation
import Testing
@testable import ThemeKit

// Helpers the studio's suites share.

/// The repository's root, from this file's own path.
let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()

/// A fresh temp folder with tiny's `manifest.json` and `theme.js` and a `moments.json` of the text.
func themed(_ momentsJSON: String) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("moments-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/tiny")
    for name in ["manifest.json", "theme.js"] {
        try FileManager.default.copyItem(at: fixture.appendingPathComponent(name), to: folder.appendingPathComponent(name))
    }
    try Data(momentsJSON.utf8).write(to: folder.appendingPathComponent(Moments.fileName))
    return folder
}

/// The moment `{"name": "t", <body>}`.
func recipe(_ body: String) throws -> Moment {
    try JSONDecoder().decode(Moment.self, from: Data(#"{"name": "t", \#(body)}"#.utf8))
}

/// A copy of a theme folder in a fresh temp directory, removed when the test ends, so a bake never
/// writes into the source tree.
final class TempTheme {
    let url: URL

    init(files: [String: String]) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("cozy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for (name, text) in files {
            try text.write(to: url.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
    }

    /// The tiny fixture.
    convenience init() throws {
        let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/tiny")
        let names = ["manifest.json", "theme.js"]
        try self.init(files: Dictionary(uniqueKeysWithValues: try names.map {
            ($0, try String(contentsOf: fixture.appendingPathComponent($0), encoding: .utf8))
        }))
    }

    convenience init(theme: String) throws {
        try self.init(files: ["manifest.json": #"{"name": "tiny", "sources": ["theme.js"]}"#, "theme.js": theme])
    }

    /// Bakes the folder and reads what it wrote.
    func bake() throws -> (data: Data, doc: SceneDoc) {
        let report = try Bake.bake(folder: url)
        let data = try Data(contentsOf: URL(fileURLWithPath: report.outputPath))
        switch SceneDocReader.read(data) {
        case .success(let doc): return (data, doc)
        case .failure(let errors): throw errors
        }
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

/// The planted fixture copied to a fresh temp folder and baked there once, as `BakedTiny` bakes tiny.
final class BakedPlanted {
    static let shared = Result { try BakedPlanted() }

    let folder: URL
    let file: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("planted-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/planted")
        for name in ["manifest.json", "theme.js"] {
            try FileManager.default.copyItem(
                at: fixture.appendingPathComponent(name), to: folder.appendingPathComponent(name))
        }
        file = URL(fileURLWithPath: try Bake.bake(folder: folder).outputPath)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }
}

/// A fixture of `Fixtures/` copied to a fresh temp folder and baked there once a test run, by its name: the shared
/// copy for the suites that only read it.
final class BakedFixture {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var baked: [String: Result<BakedFixture, any Error>] = [:]

    static func shared(_ name: String) -> Result<BakedFixture, any Error> {
        lock.lock()
        defer { lock.unlock() }
        if let known = baked[name] { return known }
        let made = Result { try BakedFixture(name) }
        baked[name] = made
        return made
    }

    let folder: URL
    let file: URL

    init(_ name: String) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/\(name)")
        for file in try FileManager.default.contentsOfDirectory(atPath: fixture.path) {
            try FileManager.default.copyItem(at: fixture.appendingPathComponent(file), to: folder.appendingPathComponent(file))
        }
        file = URL(fileURLWithPath: try Bake.bake(folder: folder).outputPath)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }
}

enum Baked {
    /// The fixture `name` baked once a run: its folder and its scene file. A test that changes a folder copies it
    /// first, with `copy(_:to:)`.
    static func fixture(_ name: String) throws -> (folder: URL, file: URL) {
        let baked = try BakedFixture.shared(name).get()
        return (baked.folder, baked.file)
    }

    /// A copy of a theme folder that other tests may be baking at the same time: every command given a folder bakes
    /// it in place, and a bake writes its scene file and map through a file beside them that is renamed into place,
    /// so a plain copy of the folder can list that file and find it gone. Each entry is copied on its own, and one
    /// gone from the folder by then is left out; the scene file and map are whole, since a bake of the same sources
    /// writes the same. Any other failure, a subfolder half copied among them, is thrown.
    static func copy(_ folder: URL, to copy: URL) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: copy, withIntermediateDirectories: false)
        for name in try manager.contentsOfDirectory(atPath: folder.path) {
            let source = folder.appendingPathComponent(name)
            do {
                try manager.copyItem(at: source, to: copy.appendingPathComponent(name))
            } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
                guard !manager.fileExists(atPath: source.path) else { throw error }
                try? manager.removeItem(at: copy.appendingPathComponent(name))
            }
        }
    }
}

/// A theme folder whose scene file is not the bake of its sources as they are.
struct StaleBake: Error, CustomStringConvertible {
    var description: String
}

/// Whether the folder's scene file is the bake of its sources as they are: the folder is copied to a temporary one
/// and baked there, and `Origin.baking` compares the bytes before and after, as every command's bake is told. Throws
/// `StaleBake` naming the file when they differ.
func bakedAsShipped(folder: URL) throws {
    let file = try Bake.sceneFile(in: folder)
    let copy = FileManager.default.temporaryDirectory.appendingPathComponent("shipped-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: copy) }
    try Baked.copy(folder, to: copy)
    let made = try Origin.baking(copy.appendingPathComponent(file.lastPathComponent)) {
        URL(fileURLWithPath: try Bake.bake(folder: copy).outputPath)
    }
    guard made.scene.bake == .kept else {
        let shown = [folder.deletingLastPathComponent().lastPathComponent, folder.lastPathComponent, file.lastPathComponent]
        throw StaleBake(description: shown.joined(separator: "/") + " is not a bake of its sources: bake")
    }
}

/// The shipped theme `Themes/<theme>`, its folder and its committed scene file, once it is known to be the bake of its
/// sources as they are (`bakedAsShipped`), checked once a test run a name. A theme's suites call it in their setup, so
/// a theme group run alone fails on a scene file left stale.
func shipped(_ theme: String) throws -> (folder: URL, file: URL) {
    try ShippedThemes.checked(theme).get()
}

/// One cell a theme: the global lock is held only to find or make a theme's cell, and each cell bakes under its own
/// lock, so different themes bake at the same time and only the tests of one theme wait for its bake.
private enum ShippedThemes {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cells: [String: Cell] = [:]

    final class Cell: @unchecked Sendable {
        private let lock = NSLock()
        private var result: Result<(folder: URL, file: URL), any Error>?
        let theme: String

        init(_ theme: String) { self.theme = theme }

        func checked() -> Result<(folder: URL, file: URL), any Error> {
            lock.lock()
            defer { lock.unlock() }
            if let result { return result }
            let made = Result { () throws -> (folder: URL, file: URL) in
                let folder = repo.appendingPathComponent("Themes/\(theme)")
                try bakedAsShipped(folder: folder)
                return (folder, try Bake.sceneFile(in: folder))
            }
            result = made
            return made
        }
    }

    static func checked(_ theme: String) -> Result<(folder: URL, file: URL), any Error> {
        let cell: Cell = {
            lock.lock()
            defer { lock.unlock() }
            if let found = cells[theme] { return found }
            let made = Cell(theme)
            cells[theme] = made
            return made
        }()
        return cell.checked()
    }
}

/// A planted fault by its case's name in the eye chart (`EyeChart.cases`): a change of the planted scene's doc after
/// it is read, so the reader's caps do not meet it.
func plant(_ name: String) -> (inout SceneDoc) -> Void {
    guard let found = EyeChart.cases.first(where: { $0.name == name }) else {
        preconditionFailure("the eye chart has no case \(name)")
    }
    return found.plant
}

/// A scene file as JSON objects, changed by `change` and written to a fresh file beside it.
func variant(of file: URL, _ change: (inout [String: Any]) -> Void) throws -> URL {
    var doc = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    change(&doc)
    let out = file.deletingLastPathComponent().appendingPathComponent("variant-\(UUID().uuidString).scene.json")
    try JSONSerialization.data(withJSONObject: doc, options: [.sortedKeys]).write(to: out)
    return out
}

/// Tiny with a lights layer over everything: one white light of strength 0.5 and radius 20 that wants the dark, at
/// `glow`, 200 scene pixels from the left and 50 above the horizon, fading over 4 s.
func withAGlow(_ doc: inout SceneDoc) {
    doc.places["glow"] = Anchor(x: 200, y: 50)
    let spot = LightSpot(
        at: "glow", color: "#ffffff", radius: 20, strength: 0.5, breath: nil, when: StateCondition(all: ["dark"]))
    doc.layers.append(
        LayerDoc(name: "lights", kind: .lights, cadence: 1, params: .lights(LightsParams(lights: [spot], fade: 4))))
}
