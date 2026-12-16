import Foundation
import Testing
@testable import CozyCore

@Suite struct ClaudeSettingsTests {
    let helper = "/Applications/cozydev.app/Contents/MacOS/cozydev-hook"

    func parse(_ text: String) throws -> OrderedJSON { try OrderedJSON.parse(text) }

    func member(_ v: OrderedJSON, _ key: String) -> OrderedJSON? {
        guard case .object(let m) = v else { return nil }
        return m.first { $0.0 == key }?.1
    }

    func groups(_ text: String, _ event: String) throws -> [OrderedJSON] {
        guard let hooks = member(try parse(text), "hooks"), case .array(let g)? = member(hooks, event) else { return [] }
        return g
    }

    func jsonString(_ s: String) -> String { OrderedJSON.string(s).pretty().trimmingCharacters(in: .newlines) }

    let solarClawd = """
    {
      "model": "opus",
      "hooks": {
        "PostToolUse": [
          {
            "matcher": "Edit",
            "hooks": [
              {
                "type": "command",
                "command": "/Users/v/solar-clawd/hook.sh"
              }
            ]
          }
        ]
      },
      "env": {
        "A": "1.0"
      }
    }

    """

    @Test func installIntoNil() throws {
        let out = try ClaudeSettings.installing(into: nil, helper: helper)
        let v = try parse(out)
        guard case .object(let top) = v else { Issue.record("not object"); return }
        #expect(top.map(\.0) == ["hooks"])
        guard case .object(let hooks)? = member(v, "hooks") else { Issue.record("no hooks"); return }
        #expect(hooks.map(\.0) == ClaudeSettings.events)
        let g = try groups(out, "Stop")
        #expect(g == [.object([("hooks", .array([.object([
            ("type", .string("command")), ("command", .string(ClaudeSettings.hookCommand(helper: helper))),
            ("async", .bool(true)), ("timeout", .number("5"))])]))])])
        #expect(out.hasSuffix("\n"))
    }

    @Test func everyEventCozydevReadsHasItsEntry() throws {
        let installed = try ClaudeSettings.installing(into: nil, helper: helper)
        for name in CodexHooksTests.names where ClaudeAdapter.event(CodexHooksTests.hook(name)) != nil {
            #expect(ClaudeSettings.events.contains(name), "\(name)")
            #expect(try commands(installed, name) == [ClaudeSettings.hookCommand(helper: helper)], "\(name)")
        }
    }

    @Test func theTwelveOfBeforeReadAsInstalledAndAreNotComplete() throws {
        let entry = OrderedJSON.object([("hooks", .array([.object([
            ("type", .string("command")), ("command", .string(ClaudeSettings.hookCommand(helper: helper))),
            ("async", .bool(true)), ("timeout", .number("5"))])]))])
        let twelve = OrderedJSON.object([("hooks", .object(ClaudeSettings.baseEvents.map { ($0, .array([entry])) }))]).pretty()
        #expect(ClaudeSettings.isInstalled(in: twelve, helper: helper))
        #expect(!ClaudeSettings.isComplete(in: twelve, helper: helper))
        let all = try ClaudeSettings.installing(into: twelve, helper: helper)
        #expect(ClaudeSettings.isComplete(in: all, helper: helper))
        #expect(ClaudeSettings.isInstalled(in: all, helper: helper))
        // A second entry of ours under a new event is not what cozydev wrote.
        let doubled = all.replacingOccurrences(of: "\"Notification\": [", with: "\"Notification\": [\n" + entry.pretty() + ",")
        #expect(!ClaudeSettings.isInstalled(in: doubled, helper: helper))
    }

    @Test func turningOnWritesTheNewEventsAndKeepsEveryOtherEntry() throws {
        let out = try ClaudeSettings.installing(into: solarClawd, helper: helper)
        for event in ["PermissionRequest", "Notification", "Interrupt", "TaskCreated", "TaskCompleted"] {
            #expect(try commands(out, event) == [ClaudeSettings.hookCommand(helper: helper)], "\(event)")
        }
        #expect(try groups(out, "PostToolUse").first == (try groups(solarClawd, "PostToolUse")).first)
        #expect(try ClaudeSettings.removing(from: out) == solarClawd)
    }

    @Test func installKeepsOtherHooksAndKeys() throws {
        let out = try ClaudeSettings.installing(into: solarClawd, helper: helper)
        let before = try groups(solarClawd, "PostToolUse")
        let after = try groups(out, "PostToolUse")
        #expect(after.count == 2)
        #expect(after.first == before.first)
        let v = try parse(out)
        guard case .object(let top) = v else { return }
        #expect(top.map(\.0) == ["model", "hooks", "env"])
        #expect(out.contains("\"A\": \"1.0\""))
        guard case .object(let hooks)? = member(v, "hooks") else { return }
        #expect(hooks.map(\.0) == ["PostToolUse"] + ClaudeSettings.events.filter { $0 != "PostToolUse" })
    }

    @Test func installTwiceIsOnce() throws {
        let once = try ClaudeSettings.installing(into: solarClawd, helper: helper)
        let twice = try ClaudeSettings.installing(into: once, helper: helper)
        #expect(once == twice)
        #expect(ClaudeSettings.isInstalled(in: once, helper: helper))
    }

    @Test func installReplacesOldPath() throws {
        let old = try ClaudeSettings.installing(into: solarClawd, helper: "/old/cozydev-hook")
        let new = try ClaudeSettings.installing(into: old, helper: helper)
        #expect(!new.contains("/old/cozydev-hook"))
        #expect(try groups(new, "PostToolUse").count == 2)
        #expect(try groups(new, "Stop").count == 1)
        #expect(ClaudeSettings.isInstalled(in: new, helper: helper))
        #expect(!ClaudeSettings.isInstalled(in: old, helper: helper))
    }

    @Test func replacementWorksWhereverTheOldEntryWas() throws {
        let text = """
        {"hooks": {"Stop": [
          {"hooks": [{"type": "command", "command": \(jsonString(ClaudeSettings.hookCommand(helper: "/old dir/cozydev-hook")))}, {"type": "command", "command": "mine.sh"}]},
          {"hooks": [{"type": "command", "command": "other.sh"}]}
        ]}}
        """
        let out = try ClaudeSettings.installing(into: text, helper: helper)
        let g = try groups(out, "Stop")
        #expect(g.count == 3)
        #expect(!out.contains("old dir"))
        #expect(out.contains("mine.sh") && out.contains("other.sh"))
    }

    @Test func removeLeavesOthers() throws {
        let installed = try ClaudeSettings.installing(into: solarClawd, helper: helper)
        #expect(try ClaudeSettings.removing(from: installed) == solarClawd)
        let noHooks = "{\n  \"model\": \"opus\"\n}\n"
        let i2 = try ClaudeSettings.installing(into: noHooks, helper: helper)
        #expect(try ClaudeSettings.removing(from: i2) == noHooks)
        #expect(!ClaudeSettings.isInstalled(in: noHooks, helper: helper))
    }

    @Test func removeOnlyOursFromMixedGroup() throws {
        let q = ClaudeSettings.hookCommand(helper: helper)
        let text = """
        {"hooks": {"Stop": [{"hooks": [{"type": "command", "command": "mine.sh"}, {"type": "command", "command": "\(q)", "async": true}]}]}}
        """
        let out = try ClaudeSettings.removing(from: text)
        #expect(try groups(out, "Stop").count == 1)
        #expect(out.contains("mine.sh") && !out.contains("cozydev-hook"))
    }

    @Test func whatIsOurs() throws {
        let ours = ["/a/cozydev-hook", "'/a b/cozydev-hook'", "\"/a b/cozydev-hook\"", "  /a/cozydev-hook ",
                    "/a\\ b/cozydev-hook", "'/it'\\''s/cozydev-hook'",
                    ClaudeSettings.hookCommand(helper: "/it's a/cozydev-hook")]
        for c in ours {
            let text = "{\"hooks\":{\"Stop\":[{\"hooks\":[{\"type\":\"command\",\"command\":\(jsonString(c))}]}]}}"
            #expect(try ClaudeSettings.removing(from: text).contains("cozydev-hook") == false, "\(c)")
        }
        // No cozydev ever wrote a hook with words after the helper: such a line is someone's own.
        for c in ["/a/not-cozydev-hook", "/a/cozydev-hook-x", "echo /a/cozydev-hook", "cozydev-hook", "", "/a/cozydev-hook --x"] {
            let text = "{\"hooks\":{\"Stop\":[{\"hooks\":[{\"type\":\"command\",\"command\":\(jsonString(c))}]}]}}"
            #expect(try ClaudeSettings.removing(from: text).contains("\"Stop\"") == true, "\(c)")
        }
    }

    @Test func refusals() {
        #expect(throws: (any Error).self) { try ClaudeSettings.installing(into: "// x\n{}", helper: helper) }
        #expect(throws: (any Error).self) { try ClaudeSettings.installing(into: "[]", helper: helper) }
        #expect(throws: (any Error).self) { try ClaudeSettings.removing(from: "[]") }
        #expect(throws: (any Error).self) { try ClaudeSettings.installing(into: "{\"hooks\": []}", helper: helper) }
        #expect(throws: (any Error).self) { try ClaudeSettings.removing(from: "{\"hooks\": 3}") }
        #expect(throws: (any Error).self) { try ClaudeSettings.installing(into: "{\"hooks\": {\"Stop\": {}}}", helper: helper) }
        #expect(throws: (any Error).self) { try ClaudeSettings.removing(from: "{\"hooks\": {\"Stop\": \"x\"}}") }
        #expect(throws: (any Error).self) { try ClaudeSettings.installing(into: "{\"a\":1,}", helper: helper) }
        #expect(!ClaudeSettings.isInstalled(in: "garbage", helper: helper))
    }

    @Test func refusalReasonIsPlain() {
        do { _ = try ClaudeSettings.installing(into: "[]", helper: helper); Issue.record("should throw") }
        catch { #expect("\(error)".contains("object")) }
    }

    @Test func quotesTheHelper() throws {
        let home = "/Users/O'Neil Jr/Applications/cozydev-hook"
        let out = try ClaudeSettings.installing(into: nil, helper: home)
        guard let hooksValue = try groups(out, "Stop").first.flatMap({ member($0, "hooks") }),
              case .array(let hs) = hooksValue,
              case .string(let cmd)? = member(hs[0], "command") else { Issue.record("shape"); return }
        let quoted = "'/Users/O'\\''Neil Jr/Applications/cozydev-hook'"
        #expect(cmd == "test -x \(quoted) && exec \(quoted) ; true")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "printf %s " + quoted]
        let pipe = Pipe()
        p.standardOutput = pipe
        try p.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        #expect(String(decoding: data, as: UTF8.self) == home)
        #expect(ClaudeSettings.isInstalled(in: out, helper: home))
    }

    @Test func deepAndHugeInput() throws {
        let deep = String(repeating: "[", count: 10_000)
        #expect(throws: (any Error).self) { try ClaudeSettings.installing(into: deep, helper: helper) }
        let big = String(repeating: "y", count: 5_000_000)
        let out = try ClaudeSettings.installing(into: "{\"note\": \"\(big)\"}", helper: helper)
        #expect(out.contains(big))
        #expect(try ClaudeSettings.removing(from: out).hasPrefix("{\n  \"note\": \"yyy"))
    }

    @Test func duplicateKeysAreRefused() {
        let texts = ["{\"hooks\": {}, \"hooks\": {\"Stop\": []}}",
                     "{\"hooks\": {\"Stop\": [], \"Stop\": []}}",
                     "{\"env\": {\"a\": [{\"k\": 1, \"k\": 2}]}}"]
        for t in texts {
            #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse(t) }
            #expect(throws: (any Error).self) { try ClaudeSettings.installing(into: t, helper: helper) }
            #expect(throws: (any Error).self) { try ClaudeSettings.removing(from: t) }
        }
    }

    // MARK: - The status line

    /// The `statusLine` object's members by key, nil when there is none or it is not an object.
    func statusLine(of text: String) -> [String: OrderedJSON]? {
        guard let v = try? parse(text), case .object(let m)? = member(v, "statusLine") else { return nil }
        return Dictionary(m, uniquingKeysWith: { a, _ in a })
    }

    @Test func wrappingKeepsThePreviousCommandAndTheOtherKeys() throws {
        let before = #"{"model":"x","statusLine":{"type":"command","command":"npx -y ccstatusline@latest","padding":0}}"#
        let after = try ClaudeSettings.wrappingStatusLine(in: before, helper: "/h/cozydev-hook")
        let line = try #require(statusLine(of: after))
        #expect(line["command"] == .string(ClaudeSettings.statusLineCommand(helper: "/h/cozydev-hook", previous: "npx -y ccstatusline@latest")))
        #expect(line["padding"] == .number("0") && line["type"] == .string("command"))
        #expect(ClaudeSettings.statusLine(in: after, helper: "/h/cozydev-hook") == .ours)
        #expect(try OrderedJSON.parse(ClaudeSettings.unwrappingStatusLine(in: after)) == OrderedJSON.parse(before))
    }

    @Test func wrappingNothingAddsAndRemovesTheWholeStatusLine() throws {
        let after = try ClaudeSettings.wrappingStatusLine(in: #"{"model":"x"}"#, helper: "/h/cozydev-hook")
        #expect(statusLine(of: after)?["command"] == .string(ClaudeSettings.statusLineCommand(helper: "/h/cozydev-hook", previous: nil)))
        #expect(try OrderedJSON.parse(ClaudeSettings.unwrappingStatusLine(in: after)) == OrderedJSON.parse(#"{"model":"x"}"#))
        #expect(try ClaudeSettings.wrappingStatusLine(in: nil, helper: "/h/cozydev-hook").contains("statusline"))
    }

    @Test func aWrapIsNeverWrapped() throws {
        var text = #"{"statusLine":{"type":"command","command":"my-line --flag"}}"#
        for k in 0..<10 { text = try ClaudeSettings.wrappingStatusLine(in: text, helper: k % 2 == 0 ? "/a/cozydev-hook" : "/b/cozydev-hook") }
        #expect(statusLine(of: text)?["command"] == .string(ClaudeSettings.statusLineCommand(helper: "/b/cozydev-hook", previous: "my-line --flag")))
        #expect(ClaudeSettings.statusLine(in: text, helper: "/b/cozydev-hook") == .ours)
        #expect(ClaudeSettings.statusLine(in: text, helper: "/a/cozydev-hook") == .other)
    }

    @Test func aPreviousCommandComesBackAsItWas() throws {
        for command in [#"echo "a b" 'c' $HOME; ls | wc -l"#, "it's", "two\nlines", #"back\slash"#, "  padded  ", "mine'\u{301}; x"] {
            let before = OrderedJSON.object([("statusLine", .object([("type", .string("command")), ("command", .string(command))]))]).pretty()
            let wrapped = try ClaudeSettings.wrappingStatusLine(in: before, helper: "/h/cozydev-hook")
            #expect(try OrderedJSON.parse(ClaudeSettings.unwrappingStatusLine(in: wrapped)) == OrderedJSON.parse(before), "\(command)")
        }
    }

    @Test func aStatusLineThatIsNotACommandIsLeftAlone() {
        for odd in [#"{"statusLine":"x"}"#, #"{"statusLine":null}"#, #"{"statusLine":{"type":"other","command":"x"}}"#,
                    #"{"statusLine":{"type":"command"}}"#, #"{"statusLine":{"type":"command","command":7}}"#] {
            #expect(throws: ClaudeSettings.EditError.self) { try ClaudeSettings.wrappingStatusLine(in: odd, helper: "/h/cozydev-hook") }
            #expect(ClaudeSettings.statusLine(in: odd, helper: "/h/cozydev-hook") == .notACommand, "\(odd)")
        }
        #expect(ClaudeSettings.statusLine(in: "{}", helper: "/h/cozydev-hook") == .none)
    }

    @Test func aWrapEditedByHandStillUnwraps() throws {
        let text = #"{"statusLine":{"type":"command","command":"/h/cozydev-hook statusline -- npx -y ccstatusline"}}"#
        #expect(statusLine(of: try ClaudeSettings.unwrappingStatusLine(in: text))?["command"] == .string("npx -y ccstatusline"))
        // Without "--" the helper runs the words after "statusline", so they are the command that comes back.
        let bare = #"{"statusLine":{"type":"command","command":"/h/cozydev-hook statusline ~/bin/sl.sh","padding":0}}"#
        let line = statusLine(of: try ClaudeSettings.unwrappingStatusLine(in: bare))
        #expect(line?["command"] == .string("~/bin/sl.sh") && line?["padding"] == .number("0"))
    }

    @Test func aWrapInsideAWrapComesOutAsOne() throws {
        let text = #"{"statusLine":{"type":"command","command":"'/a/cozydev-hook' statusline -- ''\\''/b/cozydev-hook'\\'' statusline -- my-line'"}}"#
        // (the inner is the one word `'/b/cozydev-hook' statusline -- my-line`, written as shellQuoted writes it)
        let again = try ClaudeSettings.wrappingStatusLine(in: text, helper: "/c/cozydev-hook")
        #expect(statusLine(of: again)?["command"] == .string(ClaudeSettings.statusLineCommand(helper: "/c/cozydev-hook", previous: "my-line")))
    }

    @Test func wrapsSixteenDeepComeOutAsOneAndDeeperAreRefused() throws {
        func nested(_ depth: Int) -> String {
            // Written by hand, unquoted: quoted wraps grow threefold a level, these a few words a level.
            let command = String(repeating: "/a/cozydev-hook statusline -- ", count: depth) + "my-line"
            return OrderedJSON.object([("statusLine", .object([("type", .string("command")), ("command", .string(command))]))]).pretty()
        }
        let sixteen = try ClaudeSettings.wrappingStatusLine(in: nested(16), helper: "/c/cozydev-hook")
        #expect(statusLine(of: sixteen)?["command"] == .string(ClaudeSettings.statusLineCommand(helper: "/c/cozydev-hook", previous: "my-line")))
        #expect(throws: ClaudeSettings.EditError.self) { try ClaudeSettings.wrappingStatusLine(in: nested(17), helper: "/c/cozydev-hook") }
        // Taking it out refuses as well, rather than leave a wrap behind and say it is gone.
        #expect(try statusLine(of: ClaudeSettings.unwrappingStatusLine(in: nested(16)))?["command"] == .string("my-line"))
        #expect(throws: ClaudeSettings.EditError.self) { try ClaudeSettings.unwrappingStatusLine(in: nested(17)) }
        // Removing the hooks still removes them, and leaves such a status line as it was.
        let hooked = try ClaudeSettings.installing(into: nested(17), helper: "/h/cozydev-hook")
        #expect(try OrderedJSON.parse(ClaudeSettings.removing(from: hooked)) == OrderedJSON.parse(nested(17)))
    }

    // MARK: - The lines where the helper is gone, and where it is

    /// A fresh folder for one test, taken away when the test is done with it.
    func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// An executable script at `url`, made of `body`.
    func script(_ url: URL, _ body: String) throws {
        try ("#!/bin/sh\n" + body + "\n").write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    /// The line run as Claude Code runs it, through `/bin/sh -c`, with `stdin` on its standard input. The input comes
    /// from a file, so a line that exits before reading it cannot break a pipe under the test.
    func runs(_ line: String, stdin: String, in dir: URL) throws -> (out: String, err: String, code: Int32) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", line]
        p.currentDirectoryURL = dir
        let inputFile = dir.appendingPathComponent("stdin-\(UUID().uuidString)")
        try Data(stdin.utf8).write(to: inputFile)
        let input = try FileHandle(forReadingFrom: inputFile)
        defer { try? input.close(); try? FileManager.default.removeItem(at: inputFile) }
        let output = Pipe(), error = Pipe()
        p.standardInput = input
        p.standardOutput = output
        p.standardError = error
        try p.run()
        let out = output.fileHandleForReading.readDataToEndOfFile()
        let err = error.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (String(decoding: out, as: UTF8.self), String(decoding: err, as: UTF8.self), p.terminationStatus)
    }

    @Test func aHookWhoseHelperIsGoneEndsWithZeroAndSaysNothing() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let line = ClaudeSettings.hookCommand(helper: dir.appendingPathComponent("bin/cozydev-hook").path)
        let run = try runs(line, stdin: #"{"hook_event_name":"Stop"}"#, in: dir)
        #expect(run.out == "" && run.err == "" && run.code == 0)
    }

    @Test func theStatusLineRunsThePersonsOwnCommandWhereTheHelperIsGone() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let line = ClaudeSettings.statusLineCommand(helper: dir.appendingPathComponent("bin/cozydev-hook").path,
                                                    previous: "cat; exit 3")
        let run = try runs(line, stdin: #"{"x":1}"#, in: dir)
        #expect(run.out == #"{"x":1}"# && run.err == "" && run.code == 3)
    }

    @Test func aStatusLineOfNoneWithNoHelperSaysNothing() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let line = ClaudeSettings.statusLineCommand(helper: dir.appendingPathComponent("bin/cozydev-hook").path, previous: nil)
        let run = try runs(line, stdin: #"{"x":1}"#, in: dir)
        #expect(run.out == "" && run.err == "" && run.code == 0)
    }

    @Test func whereTheHelperIsItIsRunOnceWithTheSameWords() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let helper = dir.appendingPathComponent("cozydev-hook")
        let words = dir.appendingPathComponent("words")
        try script(helper, """
            printf '%s\\n' "$*" >> \(ClaudeSettings.shellQuoted(words.path))
            for last; do :; done
            exec /bin/sh -c "$last"
            """)
        let line = ClaudeSettings.statusLineCommand(helper: helper.path, previous: "printf mine; exit 4")
        let run = try runs(line, stdin: #"{"x":1}"#, in: dir)
        #expect(run.out == "mine" && run.code == 4)
        #expect(try String(contentsOf: words, encoding: .utf8) == "statusline -- printf mine; exit 4\n")
    }

    @Test func aHookWhereTheHelperIsRunsItAndTakesItsCode() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let helper = dir.appendingPathComponent("cozydev-hook")
        let mark = dir.appendingPathComponent("mark")
        try script(helper, "cat >> \(ClaudeSettings.shellQuoted(mark.path)); exit 5")
        let stdin = #"{"hook_event_name":"Stop"}"#
        let run = try runs(ClaudeSettings.hookCommand(helper: helper.path), stdin: stdin, in: dir)
        #expect(run.out == "" && run.code == 5)
        #expect(try String(contentsOf: mark, encoding: .utf8) == stdin)
    }

    @Test func aQuoteFollowedByACombiningMarkStaysInsideTheWord() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let previous = "printf mine'\u{301}; echo PWNED; '"
        let own = try runs(previous, stdin: "{}", in: dir)
        let gone = dir.appendingPathComponent("bin/cozydev-hook").path
        let run = try runs(ClaudeSettings.statusLineCommand(helper: gone, previous: previous), stdin: "{}", in: dir)
        #expect(Array(run.out.unicodeScalars) == Array(own.out.unicodeScalars) && run.code == own.code)
        let path = dir.appendingPathComponent("x'\u{301}; echo PWNED; '/cozydev-hook").path
        let hook = try runs(ClaudeSettings.hookCommand(helper: path), stdin: "{}", in: dir)
        #expect(hook.out == "" && hook.err == "" && hook.code == 0)
    }

    @Test func theLinesHoldWhateverThePathsAndTheCommandHold() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let helper = dir.appendingPathComponent("O'Neil Jr/bin/cozydev-hook").path
        let previous = #"printf '%s' "a;b" && printf "'""# + "\ntrue"
        let run = try runs(ClaudeSettings.statusLineCommand(helper: helper, previous: previous), stdin: "{}", in: dir)
        #expect(run.out == "a;b'" && run.err == "" && run.code == 0)
        let hook = try runs(ClaudeSettings.hookCommand(helper: helper), stdin: "{}", in: dir)
        #expect(hook.out == "" && hook.err == "" && hook.code == 0)
    }

    // MARK: - cozydev's own lines, older and new

    /// A settings text whose status line is `command`.
    func withStatusLine(_ command: String) -> String {
        OrderedJSON.object([("statusLine", .object([("type", .string("command")), ("command", .string(command))]))]).pretty()
    }

    /// A settings text whose every event has one entry, running `command`.
    func withHooks(_ command: String) -> String {
        let entry = OrderedJSON.object([("hooks", .array([.object([("type", .string("command")), ("command", .string(command))])]))])
        return OrderedJSON.object([("hooks", .object(ClaudeSettings.events.map { ($0, .array([entry])) }))]).pretty()
    }

    /// The commands of every entry under `event`.
    func commands(_ text: String, _ event: String) throws -> [String] {
        try groups(text, event).flatMap { g -> [String] in
            guard case .array(let hs)? = member(g, "hooks") else { return [] }
            return hs.compactMap { if case .string(let c)? = member($0, "command") { return c } else { return nil } }
        }
    }

    @Test func aWrapInTheOlderFormIsOursAndComesOffWhole() throws {
        let text = withStatusLine("'/h/cozydev-hook' statusline -- 'mine'")
        #expect(ClaudeSettings.statusLine(in: text, helper: "/h/cozydev-hook") == .ours)
        #expect(statusLine(of: try ClaudeSettings.unwrappingStatusLine(in: text))?["command"] == .string("mine"))
        let again = try ClaudeSettings.wrappingStatusLine(in: text, helper: "/h/cozydev-hook")
        #expect(statusLine(of: again)?["command"] == .string(ClaudeSettings.statusLineCommand(helper: "/h/cozydev-hook", previous: "mine")))
    }

    @Test func hooksInTheOlderFormAreInstalledAndAreWrittenAnewOnce() throws {
        let older = withHooks("'/h/cozydev-hook'")
        #expect(ClaudeSettings.isInstalled(in: older, helper: "/h/cozydev-hook"))
        let anew = try ClaudeSettings.installing(into: older, helper: "/h/cozydev-hook")
        for event in ClaudeSettings.events {
            #expect(try commands(anew, event) == [ClaudeSettings.hookCommand(helper: "/h/cozydev-hook")], "\(event)")
        }
    }

    @Test func aWrapInsideAWrapOfEitherFormLeavesOne() throws {
        let newInside = ClaudeSettings.statusLineCommand(helper: "/b/cozydev-hook", previous: "mine")
        let olderOutsideNew = "'/a/cozydev-hook' statusline -- " + ClaudeSettings.shellQuoted(newInside)
        let newOutsideOlder = ClaudeSettings.statusLineCommand(helper: "/a/cozydev-hook", previous: "'/b/cozydev-hook' statusline -- 'mine'")
        for command in [olderOutsideNew, newOutsideOlder] {
            let text = withStatusLine(command)
            let again = try ClaudeSettings.wrappingStatusLine(in: text, helper: "/c/cozydev-hook")
            #expect(statusLine(of: again)?["command"] == .string(ClaudeSettings.statusLineCommand(helper: "/c/cozydev-hook", previous: "mine")), "\(command)")
            #expect(statusLine(of: try ClaudeSettings.unwrappingStatusLine(in: text))?["command"] == .string("mine"), "\(command)")
        }
    }

    /// The second reader's case: an older line someone made their own, with a command after the helper, is theirs.
    /// Turning the new signals on, or the hooks off, never takes it out.
    @Test func anOlderLineWithACommandAfterItIsTheirsAndStays() throws {
        let theirs = "'/h/cozydev-hook' && my-session-logger"
        let text = withHooks(theirs)
        #expect(try commands(ClaudeSettings.removing(from: text), "Stop") == [theirs])
        let upgraded = try ClaudeSettings.installing(into: text, helper: "/h/cozydev-hook")
        #expect(try commands(upgraded, "Stop").contains(theirs))
    }

    @Test func aLineThatOnlyBeginsLikeOursIsNotOurs() throws {
        let hook = "test -x '/h/cozydev-hook' && exec '/h/cozydev-hook' ; rm -rf x"
        #expect(try commands(ClaudeSettings.removing(from: withHooks(hook)), "Stop") == [hook])
        let line = "test -x '/h/cozydev-hook' && exec '/h/cozydev-hook' statusline -- 'a' ; exec /bin/sh -c 'b'"
        #expect(ClaudeSettings.statusLine(in: withStatusLine(line), helper: "/h/cozydev-hook") == .other)
    }

    @Test func anotherHelpersLinesAreReplacedByThisOnes() throws {
        let other = try ClaudeSettings.installing(into: nil, helper: "/other/cozydev-hook")
        #expect(!ClaudeSettings.isInstalled(in: other, helper: "/h/cozydev-hook"))
        let ours = try ClaudeSettings.installing(into: other, helper: "/h/cozydev-hook")
        for event in ClaudeSettings.events {
            #expect(try commands(ours, event) == [ClaudeSettings.hookCommand(helper: "/h/cozydev-hook")], "\(event)")
        }
    }

    @Test func takingCozydevOutLeavesNoLineOfEitherForm() throws {
        let before = #"{"model":"opus","statusLine":{"type":"command","command":"my-line","padding":0}}"#
        var text = try ClaudeSettings.installing(into: before, helper: "/h/cozydev-hook")
        text = try ClaudeSettings.wrappingStatusLine(in: text, helper: "/h/cozydev-hook")
        let out = try ClaudeSettings.removing(from: text)
        #expect(try OrderedJSON.parse(out) == OrderedJSON.parse(before))
        #expect(!out.contains("cozydev-hook"))
    }

    @Test func removingTheHooksUnwrapsTheStatusLine() throws {
        var text = try ClaudeSettings.installing(into: #"{"statusLine":{"type":"command","command":"my-line"}}"#, helper: "/h/cozydev-hook")
        text = try ClaudeSettings.wrappingStatusLine(in: text, helper: "/h/cozydev-hook")
        #expect(try OrderedJSON.parse(ClaudeSettings.removing(from: text)) == OrderedJSON.parse(#"{"statusLine":{"type":"command","command":"my-line"}}"#))
    }
}
