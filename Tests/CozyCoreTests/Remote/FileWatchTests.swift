import Foundation
import Testing
@testable import CozyCore

/// Waits up to `seconds` for the condition, which a watch's queue makes true.
private func wait(_ seconds: TimeInterval, until condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        if condition() { return true }
        Thread.sleep(forTimeInterval: 0.02)
    }
    return condition()
}

@Test func aFileWrittenAnewIsToldOnceAndAGoneOneNot() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("watch-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("tiny.scene.json")
    try Data("{}".utf8).write(to: file)

    let queue = DispatchQueue(label: "file watch tests")
    let told = NSLock()
    var count = 0
    // Quiet for longer than a look, so writes straddling one are still a burst.
    let watch = FileWatch(url: file, quiet: 0.3, queue: queue) {
        told.withLock { count += 1 }
    }
    defer { watch.stop() }
    func seen() -> Int { told.withLock { count } }

    Thread.sleep(forTimeInterval: 0.3)
    #expect(seen() == 0)
    // As a bake writes it: anew, renamed into place.
    try Data("{\"a\": 1}".utf8).write(to: file, options: .atomic)
    #expect(wait(2) { seen() == 1 })
    // A burst of writes is told once.
    for i in 0..<3 { try Data("{\"b\": \(i)}".utf8).write(to: file, options: .atomic) }
    #expect(wait(2) { seen() == 2 })
    Thread.sleep(forTimeInterval: 0.4)
    #expect(seen() == 2)
    try FileManager.default.removeItem(at: file)
    Thread.sleep(forTimeInterval: 0.5)
    #expect(seen() == 2)
}
