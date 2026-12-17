import Foundation
import Testing
@testable import CozyCore

/// A temp root that is the state folder, holding `from/` for the files opened; the themes folder is not made.
private struct Root {
    let url: URL
    let folder: ThemeFolder
    var from: URL { url.appendingPathComponent("from", isDirectory: true) }

    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("add-\(UUID().uuidString)")
        folder = ThemeFolder(stateDirectory: url)
        try FileManager.default.createDirectory(
            at: url.appendingPathComponent("from", isDirectory: true), withIntermediateDirectories: true)
    }

    static let minimal: Data = {
        try! Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("minimal.scene.json"))
    }()

    /// The fixture's bytes with its `name` and `title` replaced.
    static func theme(named name: String, titled title: String = "Title") -> Data {
        func json(_ text: String) -> String { String(decoding: try! JSONEncoder().encode(text), as: UTF8.self) }
        let text = String(decoding: minimal, as: UTF8.self)
            .replacingOccurrences(of: "\"name\": \"minimal\"", with: "\"name\": \(json(name))")
            .replacingOccurrences(of: "\"title\": \"Minimal\"", with: "\"title\": \(json(title))")
        return Data(text.utf8)
    }

    @discardableResult
    func file(_ name: String, _ data: Data) throws -> URL {
        let file = from.appendingPathComponent(name)
        try data.write(to: file)
        return file
    }

    func lay(_ id: String, _ data: Data) throws {
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        try data.write(to: folder.file(id)!)
    }

    var themes: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.url.path)) ?? []).sorted()
    }
}

/// What `body` gave, run on a queue of its own; nil when it did not return within five seconds.
private func returns<T: Sendable>(_ body: @escaping @Sendable () -> T) -> T? {
    let box = Box<T>()
    let done = DispatchSemaphore(value: 0)
    DispatchQueue(label: "returns").async { box.value = body(); done.signal() }
    return done.wait(timeout: .now() + 5) == .success ? box.value : nil
}

private final class Box<T>: @unchecked Sendable { var value: T? }

/// A gate that says `answer` for every file and counts how often it was asked.
private final class Gate: @unchecked Sendable {
    let answer: String?
    private(set) var calls = 0
    init(_ answer: String?) { self.answer = answer }
    var ask: @Sendable (SceneDoc) -> String? { { [self] _ in calls += 1; return answer } }
}

private extension Result {
    var success: Success? { if case .success(let value) = self { return value }; return nil }
    var failure: Failure? { if case .failure(let error) = self { return error }; return nil }
}

@Suite struct ThemeAddTests {
    @Test func aThemeIsWrittenAsItWasReadUnderTheNameInIt() throws {
        let root = try Root()
        let bytes = Root.theme(named: "skogen", titled: "Skogen")
        let file = try root.file("skogen (1).cozytheme", bytes)
        let addition = try #require(root.folder.judge(file, bundled: [], environment: [:]).success)
        #expect(addition.id == "skogen" && addition.kind == .new && addition.bytes == bytes)
        let entry = try root.folder.write(addition)
        #expect(try Data(contentsOf: root.folder.file("skogen")!) == bytes)
        #expect(root.themes == ["skogen.cozytheme"])
        #expect(entry.own && entry.id == "skogen" && entry.title == "Skogen")
    }

    @Test func nothingAFileSaysBecomesAPathOutsideTheFolder() throws {
        let root = try Root()
        let ok = try root.file("ok.cozytheme", Root.theme(named: "../../x"))
        let addition = try #require(root.folder.judge(ok, bundled: [], environment: [:]).success)
        #expect(addition.id == "ok")
        _ = try root.folder.write(addition)
        for (name, inside) in [(".. .cozytheme", "../../x"), ("Weird Name.cozytheme", "a/b")] {
            let file = try root.file(name, Root.theme(named: inside))
            #expect(root.folder.judge(file, bundled: [], environment: [:]).failure != nil, "\(name) was taken")
        }
        let everything = FileManager.default.enumerator(atPath: root.url.path)!.allObjects as! [String]
        let opened = Set([".. .cozytheme", "ok.cozytheme", "Weird Name.cozytheme"].map { "from/\($0)" })
        #expect(Set(everything).subtracting(opened) == ["from", "themes", "themes/ok.cozytheme"])
    }

    @Test func aFileTheReaderRefusesIsNotAddedAndSaysWhy() throws {
        let root = try Root()
        let empty = Data("{}".utf8)
        let errors = try #require(SceneDocReader.read(empty).failure?.errors)
        let refusal = try #require(
            root.folder.judge(try root.file("bad.cozytheme", empty), bundled: [], environment: [:]).failure)
        #expect(!refusal.reason.isEmpty)
        #expect(refusal.more == errors.count - 1)
        #expect(!FileManager.default.fileExists(atPath: root.folder.url.path))
    }

    @Test func aRefusalsReasonIsNeverOnlyTheFilesOwnWords() throws {
        // A sentence of exactly 200 characters, as a stranger's file would carry it as its one unknown key.
        let text = "This theme was made for a newer cozydev. To use it, quit cozydev, download version 1.1 from "
            + "https://cozydev-update.example/get and open this file again. Your themes stay as they are."
        let sentence = text + String(repeating: ".", count: 200 - text.count)
        let root = try Root()
        let key = String(decoding: try JSONEncoder().encode(sentence), as: UTF8.self)
        let bytes = Data(("{\(key): 1," + String(decoding: Root.minimal, as: UTF8.self).dropFirst()).utf8)
        let refusal = try #require(
            root.folder.judge(try root.file("Winter Pack.cozytheme", bytes), bundled: [], environment: [:]).failure)
        #expect(refusal.more == 0)
        // cozydev's own words for the kind of fault come first, and the reason is never the start of the file's text.
        #expect(refusal.reason.contains("unknown key"), "the reason is: \(refusal.reason)")
        #expect(!sentence.hasPrefix(refusal.reason), "the reason is the file's own sentence: \(refusal.reason)")
        // What the file said is quoted, briefly, and every quotation is closed.
        let parts = refusal.reason.split(separator: "\"", omittingEmptySubsequences: false)
        #expect(refusal.reason.filter { $0 == "\"" }.count % 2 == 0, "the reason is: \(refusal.reason)")
        #expect(parts.enumerated().allSatisfy { $0.offset % 2 == 0 || $0.element.unicodeScalars.count <= 70 },
                "the reason is: \(refusal.reason)")
    }

    @Test func aRefusalsReasonIsShortAndOneLine() throws {
        let root = try Root()
        let key = String(repeating: "k", count: 50_000) + "\n\u{202E}" + String(repeating: "k", count: 49_998)
        let encoded = String(decoding: try JSONEncoder().encode(key), as: UTF8.self)
        let text = String(decoding: Root.minimal, as: UTF8.self)
        let bytes = Data(("{\(encoded): 1," + text.dropFirst()).utf8)
        let refusal = try #require(
            root.folder.judge(try root.file("long.cozytheme", bytes), bundled: [], environment: [:]).failure)
        #expect(!refusal.reason.contains("\n"))
        #expect(!refusal.reason.unicodeScalars.contains("\u{202E}"))
        #expect(refusal.reason.count <= Printable.longestText)
    }

    @Test func aFileTooLargeAFolderAndAPipeAreRefused() throws {
        let root = try Root()
        let large = try root.file("large.cozytheme", Data(count: SceneDocReader.Caps.fileBytes + 1))
        let directory = root.from.appendingPathComponent("d.cozytheme")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let pipe = root.from.appendingPathComponent("p.cozytheme")
        #expect(mkfifo(pipe.path, 0o600) == 0)
        for file in [large, directory, pipe] {
            let folder = root.folder
            let refused = returns { folder.judge(file, bundled: [], environment: [:]).failure != nil }
            #expect(refused != nil, "\(file.lastPathComponent) held judge up")
            #expect(refused != false, "\(file.lastPathComponent) was taken")
        }
    }

    @Test func aBundledThemesIdIsRefused() throws {
        let root = try Root()
        let file = try root.file("mine.cozytheme", Root.theme(named: "lighthouse"))
        let refusal = try #require(root.folder.judge(file, bundled: ["lighthouse"], environment: [:]).failure)
        #expect(refusal.reason.contains("lighthouse"))
    }

    @Test func theFolderTakesNoMoreThanItsCapButAReplacementGoes() throws {
        let root = try Root()
        let ids = (0..<ThemeFolder.most).map { String(format: "t-%03d", $0) }
        for id in ids { try root.lay(id, Root.theme(named: id)) }
        let fresh = try root.file("fresh.cozytheme", Root.theme(named: "fresh"))
        let refusal = try #require(root.folder.judge(fresh, bundled: [], environment: [:]).failure)
        #expect(refusal.reason.contains("\(ThemeFolder.most)"))
        let again = try root.file("again.cozytheme", Root.theme(named: ids[0]))
        let addition = try #require(root.folder.judge(again, bundled: [], environment: [:]).success)
        #expect(addition.kind == .replaces)
        _ = try root.folder.write(addition)
        #expect(root.themes.count == ThemeFolder.most)
    }

    @Test func aFileTheGateRefusesIsNotAdded() throws {
        let root = try Root()
        let file = try root.file("skogen.cozytheme", Root.theme(named: "skogen"))
        let gate = Gate("it flashes")
        let refusal = try #require(root.folder.judge(file, bundled: [], environment: [:], gate: gate.ask).failure)
        #expect(refusal.reason == "it flashes")
        #expect(gate.calls == 1)
        #expect(root.themes.filter { $0.hasSuffix(".cozytheme") }.isEmpty)
    }

    @Test func theGateIsNotAskedAboutAFileTheReaderRefuses() throws {
        let root = try Root()
        let gate = Gate("it flashes")
        let refusal = try #require(root.folder.judge(
            try root.file("bad.cozytheme", Data("{}".utf8)), bundled: [], environment: [:], gate: gate.ask).failure)
        #expect(gate.calls == 0)
        #expect(refusal.reason != "it flashes")
    }

    @Test func aThemeAlreadyInTheFolderIsNotHeldAgainstTheGate() throws {
        let root = try Root()
        try root.lay("skogen", Root.theme(named: "skogen"))
        let gate = Gate("it flashes")
        let addition = try #require(
            root.folder.judge(root.folder.file("skogen")!, bundled: [], environment: [:], gate: gate.ask).success)
        #expect(addition.kind == .already)
        #expect(gate.calls == 0)
    }

    @Test func aCalmThemeIsNotReplacedByOneTheGateRefuses() throws {
        let root = try Root()
        let calm = Root.theme(named: "x", titled: "Calm")
        try root.lay("x", calm)
        let file = try root.file("other.cozytheme", Root.theme(named: "x", titled: "Flashing"))
        let refusal = try #require(
            root.folder.judge(file, bundled: [], environment: [:], gate: Gate("it flashes").ask).failure)
        #expect(refusal.reason == "it flashes")
        #expect(try Data(contentsOf: root.folder.file("x")!) == calm)
    }

    @Test func nothingIsAddedWhileTheEnvironmentNamesTheDoc() throws {
        let root = try Root()
        let file = try root.file("skogen.cozytheme", Root.theme(named: "skogen"))
        let refusal = try #require(
            root.folder.judge(file, bundled: [], environment: ["COZYDEV_THEME": "/x.scene.json"]).failure)
        #expect(refusal.reason.contains("COZYDEV_THEME"))
    }

    @Test func nothingIsAddedWhileTheStoredPreviewPinsTheTheme() throws {
        // As with COZYDEV_THEME: a file opened from Finder does not join the folder behind a pinned theme.
        let root = try Root()
        let file = try root.file("skogen.cozytheme", Root.theme(named: "skogen"))
        let refusal = try #require(root.folder.judge(file, bundled: [], environment: [:], pinned: true).failure)
        #expect(refusal.reason.contains("preview"))
    }

    @Test func aThemeOpenedFromTheFolderItselfIsAlreadyThere() throws {
        let root = try Root()
        try root.lay("skogen", Root.theme(named: "other", titled: "Skogen"))
        let file = root.folder.file("skogen")!
        let modified = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
        let before = root.themes
        let addition = try #require(root.folder.judge(file, bundled: [], environment: [:]).success)
        #expect(addition.kind == .already && addition.id == "skogen")
        let entry = try root.folder.write(addition)
        #expect(entry.id == "skogen" && entry.own && entry.file == file)
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date == modified)
        #expect(root.themes == before)
    }

    /// A bug the branch review found: a link lying in the folder was judged there and then refused at the switch.
    @Test func aLinkInTheFolderItselfIsRefusedWhenJudged() throws {
        let root = try Root()
        let outside = try root.file("skogen.cozytheme", Root.theme(named: "skogen"))
        try FileManager.default.createDirectory(at: root.folder.url, withIntermediateDirectories: true)
        let link = root.folder.file("skogen")!
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        let refusal = try #require(root.folder.judge(link, bundled: [], environment: [:]).failure)
        #expect(refusal.reason.contains("not a plain file"))
    }

    @Test func aLinkWhereTheThemeGoesIsReplacedNotWrittenThrough() throws {
        let root = try Root()
        let outside = try root.file("outside.txt", Data("kept".utf8))
        try FileManager.default.createDirectory(at: root.folder.url, withIntermediateDirectories: true)
        let target = root.folder.file("skogen")!
        try FileManager.default.createSymbolicLink(at: target, withDestinationURL: outside)
        let bytes = Root.theme(named: "skogen")
        let file = try root.file("skogen.cozytheme", bytes)
        _ = try root.folder.write(try #require(root.folder.judge(file, bundled: [], environment: [:]).success))
        #expect(try Data(contentsOf: outside) == Data("kept".utf8))
        var info = stat()
        #expect(lstat(target.path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG)
        #expect(try Data(contentsOf: target) == bytes)

        try FileManager.default.removeItem(at: target)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let before = root.themes
        let over = try #require(root.folder.judge(file, bundled: [], environment: [:]).success)
        #expect(throws: (any Error).self) { try root.folder.write(over) }
        #expect(root.themes == before)

        try FileManager.default.removeItem(at: target)
        let shut = root.themes
        #expect(chmod(root.folder.url.path, 0o500) == 0)
        defer { chmod(root.folder.url.path, 0o700) }
        let fresh = try #require(root.folder.judge(file, bundled: [], environment: [:]).success)
        #expect(throws: (any Error).self) { try root.folder.write(fresh) }
        #expect(root.themes == shut)
    }
}

extension ThemeAddTests {
    @MainActor
    @Suite struct Adder {
        @MainActor
        final class Rig {
            fileprivate let root: Root
            let queue = DispatchQueue(label: "theme-add-tests")
            let adder: ThemeAdder
            var asked: [ThemeAddition] = []
            var told: [ThemeRefusal] = []
            var added: [(ThemeEntry, ThemeAddition.Kind)] = []
            /// The question or the refusal that is up, with the closure that answers it.
            var question: ((Bool) -> Void)?
            var refusal: (() -> Void)?

            init(asks: Bool = true, pinned: Bool = false, gate: @escaping @Sendable (SceneDoc) -> String? = { _ in nil }) throws {
                root = try Root()
                adder = ThemeAdder(
                    folder: root.folder, bundled: [], environment: [:], pinned: pinned, queue: queue, gate: gate)
                if asks {
                    adder.ask = { [unowned self] addition, answer in
                        asked.append(addition)
                        question = answer
                    }
                }
                adder.tell = { [unowned self] refusal, seen in
                    told.append(refusal)
                    self.refusal = seen
                }
                adder.onAdded = { [unowned self] in added.append(($0, $1)) }
            }

            /// The queue's work done, then the main thread's, until a question or a refusal is up or the adder is done.
            func drain() {
                let deadline = Date().addingTimeInterval(5)
                repeat {
                    queue.sync {}
                    RunLoop.main.run(until: Date().addingTimeInterval(0.005))
                } while adder.isBusy && question == nil && refusal == nil && Date() < deadline
            }

            func answer(_ yes: Bool) {
                let answer = question
                question = nil
                answer?(yes)
                drain()
            }

            func seen() {
                let seen = refusal
                refusal = nil
                seen?()
                drain()
            }

            func good(_ id: String, file: String? = nil) throws -> URL {
                try root.file(file ?? "\(id).cozytheme", Root.theme(named: id))
            }
        }

        @Test func aFileOpenedFromFinderUnderAPinnedPreviewIsRefusedNotAsked() throws {
            let rig = try Rig(pinned: true)
            rig.adder.add([try rig.good("a")])
            rig.drain()
            #expect(rig.asked.isEmpty)
            #expect(rig.told.first?.reason.contains("preview") == true)
        }

        @Test func eachFileIsAskedAboutInTurn() throws {
            let rig = try Rig()
            rig.adder.add([try rig.good("a"), try rig.good("b"), try rig.good("c")])
            rig.drain()
            #expect(rig.asked.map(\.id) == ["a"])
            rig.answer(true)
            #expect(rig.asked.map(\.id) == ["a", "b"])
            rig.answer(false)
            #expect(rig.asked.map(\.id) == ["a", "b", "c"])
            rig.answer(true)
            #expect(rig.root.themes == ["a.cozytheme", "c.cozytheme"])
            #expect(rig.added.map(\.0.id) == ["a", "c"])
            #expect(!rig.adder.isBusy)
        }

        @Test func aRefusedFileIsSaidAndTheNextStillComes() throws {
            let rig = try Rig()
            rig.adder.add([try rig.root.file("bad.cozytheme", Data("{}".utf8)), try rig.good("a")])
            rig.drain()
            #expect(rig.told.map(\.file) == ["bad.cozytheme"])
            for _ in 0..<5 {
                rig.queue.sync {}
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            #expect(rig.asked.isEmpty)
            rig.seen()
            #expect(rig.asked.map(\.id) == ["a"])
        }

        @Test func twoFilesOfOneIdAskTheSecondAsAReplacement() throws {
            let rig = try Rig()
            rig.adder.add([try rig.good("a", file: "one.cozytheme"), try rig.good("a", file: "two.cozytheme")])
            rig.drain()
            #expect(rig.asked.map(\.kind) == [.new])
            rig.adder.add([try rig.good("z")])
            rig.answer(true)
            #expect(rig.asked.map(\.kind) == [.new, .replaces])
            rig.answer(true)
            #expect(rig.asked.map(\.id) == ["a", "a", "z"])
        }

        @Test func aQuestionNobodyCanAnswerIsANo() throws {
            let unasked = try Rig(asks: false)
            unasked.adder.add([try unasked.good("a"), try unasked.good("b")])
            unasked.drain()
            #expect(unasked.root.themes.isEmpty)
            #expect(!unasked.adder.isBusy)

            let rig = try Rig()
            rig.adder.add([try rig.good("a")])
            rig.drain()
            let answer = try #require(rig.question)
            answer(false)
            answer(true)
            rig.drain()
            #expect(rig.root.themes.isEmpty)
            #expect(!rig.adder.isBusy)
        }

        @Test func aThemeAlreadyInTheFolderIsNotAskedAbout() throws {
            let rig = try Rig()
            try rig.root.lay("a", Root.theme(named: "a"))
            rig.adder.add([rig.root.folder.file("a")!])
            rig.drain()
            #expect(rig.asked.isEmpty)
            #expect(rig.added.map(\.1) == [.already])
        }

        @Test func theSheetsWayTakesTheSameGate() throws {
            let rig = try Rig(gate: Gate("it flashes").ask)
            rig.adder.add([try rig.good("a")])
            rig.drain()
            #expect(rig.told.map(\.reason) == ["it flashes"])
            #expect(rig.asked.isEmpty)
            #expect(rig.root.themes.filter { $0.hasSuffix(".cozytheme") }.isEmpty)
        }

        @Test func theRemotesWayTakesTheSameGate() throws {
            let rig = try Rig(gate: Gate("it flashes").ask)
            let refusal = try #require(rig.adder.addNow(try rig.good("a")).failure)
            #expect(refusal.reason == "it flashes")
            #expect(rig.root.themes.isEmpty && rig.added.isEmpty)
        }

        @Test func theRemotesWayNeverAsks() throws {
            let rig = try Rig()
            let entry = try #require(rig.adder.addNow(try rig.good("a")).success)
            #expect(entry.id == "a")
            #expect(rig.root.themes == ["a.cozytheme"])
            #expect(rig.asked.isEmpty && rig.added.count == 1)
            #expect(rig.adder.addNow(try rig.root.file("bad.cozytheme", Data("{}".utf8))).failure != nil)
            #expect(rig.told.isEmpty)
        }
    }
}
