import Foundation
import Testing
@testable import CozyCore

@Suite struct ClaudeOfferTests {
    func scratchFile(_ text: String) throws -> ClaudeSettingsFile {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-offer-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let path = folder.appendingPathComponent("settings.json")
        try Data(text.utf8).write(to: path)
        return ClaudeSettingsFile(path: path.path)
    }

    @Test func contextGoesWithTheTools() {
        #expect(ClaudeOffer.settled(.init(tools: false, context: true, colors: true)) == .init(tools: false, context: false, colors: true))
        #expect(ClaudeOffer.settled(.init(tools: true, context: true, colors: false)) == .init(tools: true, context: true, colors: false))
    }

    @Test func continueWithNothingTickedIsNotNow() {
        #expect(ClaudeOffer.isNotNow(ClaudeOffer.settled(.init(tools: false, context: true, colors: false))))
        #expect(!ClaudeOffer.isNotNow(.init(tools: false, context: false, colors: true)))
    }

    @Test func whoeverAnsweredBeforeOrUsedASwitchIsNotAsked() {
        #expect(ClaudeOffer.due(answered: nil, hooksOffer: nil, meterOffer: nil, hooks: .notInstalled))
        for (a, h, m) in [("answered", nil, nil), (nil, "accepted", nil), (nil, "declined", nil), (nil, nil, "accepted"), (nil, nil, "declined")] as [(String?, String?, String?)] {
            #expect(!ClaudeOffer.due(answered: a, hooksOffer: h, meterOffer: m, hooks: .notInstalled), "\(String(describing: (a, h, m)))")
        }
    }

    @Test func hooksAlreadyInOrAFileThatCannotBeReadNeedNoQuestion() {
        #expect(!ClaudeOffer.due(answered: nil, hooksOffer: nil, meterOffer: nil, hooks: .installed))
        #expect(!ClaudeOffer.due(answered: nil, hooksOffer: nil, meterOffer: nil, hooks: .refused("not JSON")))
    }

    @Test func theTickedBoxesAreWhatIsWritten() throws {
        let h = "/h/cozydev-hook"
        let both = try scratchFile(#"{"model":"opus"}"#)
        try ClaudeOffer.write(.init(tools: true, context: true, colors: false), to: both, helper: h)
        #expect(both.state(helper: h) == .installed && both.meter(helper: h) == .ours)
        let tools = try scratchFile(#"{"model":"opus"}"#)
        try ClaudeOffer.write(.init(tools: true, context: false, colors: false), to: tools, helper: h)
        #expect(tools.state(helper: h) == .installed && tools.meter(helper: h) == MeterNone)
        let none = try scratchFile(#"{"model":"opus"}"#)
        try ClaudeOffer.write(ClaudeOffer.settled(.init(tools: false, context: true, colors: false)), to: none, helper: h)
        #expect(none.state(helper: h) == .notInstalled && none.meter(helper: h) == MeterNone)
    }

    @Test func theRowsShowTheFileNotAnAnswerOnceGiven() throws {
        let h = "/h/cozydev-hook"
        let file = try scratchFile(#"{"model":"opus"}"#)
        try ClaudeOffer.write(.init(tools: true, context: true, colors: false), to: file, helper: h)
        func rows(_ yes: Bool) -> (ClaudeOffer.Row, ClaudeOffer.Row) {
            let r = ClaudeOffer.rows(hooks: file.state(helper: h), meter: file.meter(helper: h), saidYesToContext: yes)
            return (r.tools, r.context)
        }
        #expect(rows(true) == (.on, .on))
        try file.uninstall()
        #expect(rows(true) == (.off, .off))
    }

    @Test func aFileWithTheOldHooksSaysThereIsMoreToTurnOn() throws {
        let h = "/h/cozydev-hook"
        let entry = OrderedJSON.object([("hooks", .array([.object([
            ("type", .string("command")), ("command", .string(ClaudeSettings.hookCommand(helper: h))),
            ("async", .bool(true)), ("timeout", .number("5"))])]))])
        let twelve = OrderedJSON.object([("model", .string("opus")),
            ("hooks", .object(ClaudeSettings.baseEvents.map { ($0, .array([entry])) }))]).pretty()
        let file = try scratchFile(twelve)
        func tools() -> ClaudeOffer.Row {
            ClaudeOffer.rows(hooks: file.state(helper: h), meter: file.meter(helper: h), saidYesToContext: false,
                complete: file.isComplete(helper: h)).tools
        }
        #expect(file.state(helper: h) == .installed)
        #expect(tools() == .onWithMore)
        // The switch's own install leaves an older file alone; the row's "Turn on" writes the rest.
        #expect(try file.install(helper: h) == .unchanged)
        #expect(try file.upgrade(helper: h) == .wrote(backedUp: true))
        let now = String(data: FileManager.default.contents(atPath: file.path) ?? Data(), encoding: .utf8) ?? ""
        #expect(ClaudeSettings.isComplete(in: now, helper: h))
        let ours = ClaudeSettings.events.filter { event in
            now.components(separatedBy: "\"\(event)\": [").count == 2
        }
        #expect(ours == ClaudeSettings.events)
        #expect(tools() == .on)
        #expect(try file.upgrade(helper: h) == .unchanged)
    }

    @Test func anotherStatusLineOverOursIsTakenOverOnlyForWhoSaidYes() {
        #expect(ClaudeOffer.rows(hooks: .installed, meter: .other, saidYesToContext: true).context == .takenOver)
        #expect(ClaudeOffer.rows(hooks: .installed, meter: .other, saidYesToContext: false).context == .off)
        #expect(ClaudeOffer.rows(hooks: .refused("not JSON"), meter: .refused("not JSON"), saidYesToContext: false).tools == .refused("not JSON"))
    }
}
let MeterNone = ClaudeSettingsFile.MeterState.none
