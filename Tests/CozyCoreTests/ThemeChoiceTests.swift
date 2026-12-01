import XCTest
@testable import CozyCore

final class ThemeChoiceTests: XCTestCase {
    private func freshDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-choice-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func testTheChoiceIsThereAfterARestart() throws {
        let dir = try freshDirectory()
        ThemeChoiceStore(directory: dir, remembers: true).choose("deepwood")
        XCTAssertEqual(ThemeChoiceStore(directory: dir, remembers: true).chosen, "deepwood")
    }

    func testAFreshStateFolderHasNoChoice() throws {
        XCTAssertNil(ThemeChoiceStore(directory: try freshDirectory(), remembers: true).chosen)
    }

    func testAChoiceFileThatIsNotAnIdIsNoChoice() throws {
        let dir = try freshDirectory()
        let store = ThemeChoiceStore(directory: dir, remembers: true)
        let bad: [Data] = [
            Data((0..<200).map { _ in UInt8.random(in: 0...255) }),
            Data("../../x".utf8),
            Data("lighthouse\ndeepwood".utf8),
            Data(String(repeating: "a", count: 5000).utf8),
        ]
        for data in bad {
            try data.write(to: store.fileURL)
            XCTAssertNil(store.chosen)
        }
        try Data("lagoon\n".utf8).write(to: store.fileURL)
        XCTAssertEqual(store.chosen, "lagoon")
    }

    func testAChoiceFileThatIsAPipeDoesNotHoldTheLaunch() throws {
        let dir = try freshDirectory()
        let store = ThemeChoiceStore(directory: dir, remembers: true)
        XCTAssertEqual(mkfifo(store.fileURL.path, 0o600), 0)
        XCTAssertNil(store.chosen)
    }

    func testARunThatDoesNotRememberNeitherReadsNorWritesTheChoice() throws {
        let dir = try freshDirectory()
        let file = dir.appendingPathComponent(ThemeChoiceStore.fileName)
        try Data("deepwood".utf8).write(to: file)
        let store = ThemeChoiceStore(directory: dir, remembers: false)
        XCTAssertNil(store.chosen)
        store.choose("lagoon")
        XCTAssertEqual(store.chosen, "lagoon")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "deepwood")
    }

    func testAScriptLaunchAgainstTheUsersFolderDoesNotRemember() {
        XCTAssertTrue(ThemeChoiceStore.remembers(arguments: ["cozydev"], environment: [:]))
        XCTAssertTrue(ThemeChoiceStore.remembers(
            arguments: ["cozydev", "--command=x"], environment: ["COZYDEV_STATE_DIR": "/tmp/x"]))
        XCTAssertFalse(ThemeChoiceStore.remembers(arguments: ["cozydev", "--command=x"], environment: [:]))
        XCTAssertFalse(ThemeChoiceStore.remembers(arguments: ["cozydev"], environment: ["COZYDEV_SHOT": "1"]))
        XCTAssertFalse(ThemeChoiceStore.remembers(arguments: ["cozydev"], environment: ["COZYDEV_OPEN_TABS": "2"]))
    }

    func testClearingTheChoiceTakesTheFileAway() throws {
        let dir = try freshDirectory()
        let store = ThemeChoiceStore(directory: dir, remembers: true)
        store.choose("lighthouse")
        store.clear()
        XCTAssertNil(ThemeChoiceStore(directory: dir, remembers: true).chosen)
    }
}
