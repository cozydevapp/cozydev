import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The tool ships inside cozydev.app for people without the repository: it knows which home it runs from, refuses
/// what needs the repository in a bundle, and in a bundle starts the bundle's own app.
@Suite struct ToolHomeTests {
    private func tempDir(_ prefix: String = "home") throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func make(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func write(_ text: String, to file: URL) throws {
        try make(file.deletingLastPathComponent())
        try Data(text.utf8).write(to: file)
    }

    @Test func aToolInAnAppsMacOSFolderIsAtHomeInThatBundle() throws {
        let root = try tempDir()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appendingPathComponent("X.app")
        let tool = app.appendingPathComponent("Contents/MacOS/cozydev-theme")
        // The working folder is a checkout, and still the tool's home is its bundle.
        let checkout = root.appendingPathComponent("repo")
        try write("", to: checkout.appendingPathComponent("Package.swift"))
        #expect(ToolHome.of(tool: tool, workingDirectory: checkout) == .bundle(app))
    }

    @Test func aToolAnywhereElseIsAtHomeInItsWorkingFoldersCheckout() throws {
        let root = try tempDir()
        defer { try? FileManager.default.removeItem(at: root) }
        let checkout = root.appendingPathComponent("repo")
        try write("", to: checkout.appendingPathComponent("Package.swift"))
        let working = checkout.appendingPathComponent("Themes/lighthouse")
        try make(working)
        let tool = root.appendingPathComponent(".build/release/cozydev-theme")
        #expect(ToolHome.of(tool: tool, workingDirectory: working) == .checkout(checkout))
    }

    @Test func aCommandThatNeedsTheRepositoryIsRefusedInABundleByName() throws {
        let root = try tempDir()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appendingPathComponent("X.app")
        let home = ToolHome.bundle(app)
        let error = #expect(throws: StudioError.self) { try home.checkout(for: "gates") }
        let message = error?.message ?? ""
        #expect(message.contains("gates"))
        #expect(message.contains(app.standardizedFileURL.path))
        // A checkout's home is the checkout itself.
        #expect(try ToolHome.checkout(root).checkout(for: "gates").path == root.path)
    }

    /// Review Focus 4: a cozydev tab whose folder is the repository runs the bundle's tool, whose engine may be older
    /// than the repository's sources; it refuses and names the repository's own script.
    @Test func theBundlesToolRefusesInsideCozydevsRepositoryAndNamesItsScript() throws {
        let manager = FileManager.default
        let root = try tempDir()
        defer { try? manager.removeItem(at: root) }
        let repository = root.appendingPathComponent("cozydev")
        try write("", to: repository.appendingPathComponent("Package.swift"))
        let script = repository.appendingPathComponent("scripts/theme")
        try write("#!/bin/sh\n", to: script)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try make(repository.appendingPathComponent("Sources/cozydev-theme"))
        let inside = repository.appendingPathComponent("Themes/lighthouse")
        try make(inside)
        let bundle = ToolHome.bundle(root.appendingPathComponent("cozydev.app"))

        let refusal = try #require(bundle.refusalInRepository(workingDirectory: inside))
        #expect(refusal.contains(script.standardizedFileURL.path))

        // Another Swift package is not cozydev's repository.
        let package = root.appendingPathComponent("other")
        try write("", to: package.appendingPathComponent("Package.swift"))
        #expect(bundle.refusalInRepository(workingDirectory: package) == nil)
        // A checkout's own tool runs there.
        #expect(ToolHome.checkout(repository).refusalInRepository(workingDirectory: inside) == nil)
    }

    @Test func aBundlesOriginNamesItsStampAndNotACommit() throws {
        let root = try tempDir()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appendingPathComponent("cozydev.app")
        try make(app)
        func line() -> String {
            let engine = Origin.engine(in: .bundle(app))
            return Origin(checkout: engine.checkout, commit: engine.commit, changed: engine.changed, scenes: []).line
        }
        #expect(line() == "engine cozydev (not in git)")
        let stamp = String(repeating: "0123456789abcdef", count: 4)
        try write(stamp + "\n", to: app.appendingPathComponent("Contents/Resources/studio/stamp"))
        #expect(line() == "engine cozydev @ bundle \(stamp.prefix(12))")
    }

    @Test func appStartFromABundleWithNoAppSaysWhichAppIsMissingAndBakesAndBuildsNothing() throws {
        let manager = FileManager.default
        let tiny = try BakedTiny.shared.get()
        let root = try tempDir("tb")
        defer { try? manager.removeItem(at: root) }
        let app = root.appendingPathComponent("X.app")
        try make(app)
        let apps = root.appendingPathComponent("r", isDirectory: true)
        let error = #expect(throws: StudioError.self) {
            try AppCommands.start(
                theme: tiny.folder, name: "t", values: [:], size: (960, 600), saving: "full", home: .bundle(app), root: apps)
        }
        let message = error?.message ?? ""
        #expect(message.contains(app.appendingPathComponent("Contents/MacOS/cozydev").standardizedFileURL.path))
        #expect(!message.contains("scripts/bundle.sh"))
        let left = manager.enumerator(atPath: root.path)?.compactMap { $0 as? String } ?? []
        #expect(!left.contains { $0.hasSuffix("theme.scene.json") })
    }
}
