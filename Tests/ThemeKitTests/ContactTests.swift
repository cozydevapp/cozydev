import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// `measure --contact` on the contact fixture: faults that happened (a mug set down in the air, him drawn over what
/// should cover him, boots with nothing under them) and the clean moments that must stay quiet.
@Suite struct ContactTests {
    let contact: (folder: URL, file: URL)
    init() throws { contact = try Baked.fixture("contact") }

    func measured(
        _ moment: String, values: [String: String] = [:], folder: URL? = nil
    ) throws -> MotionReport {
        let output = try Studio.measure(
            scene: folder ?? contact.folder, moment: moment, size: nil, options: MeasureOptions(contact: true),
            values: values)
        return try JSONDecoder().decode(MotionReport.self, from: Data(output.json.utf8))
    }

    func kinds(_ report: MotionReport, _ kind: String, _ subject: String? = nil) -> [MotionFinding] {
        report.findings.filter { $0.kind == kind && (subject == nil || $0.subject == subject) }
    }

    @Test func theTableSaysWhoCoversHimAndForHowLong() throws {
        let report = try measured("urgent")
        let cover = try #require(report.contact?.covers.first { $0.front == "item:post" && $0.behind == "man" })
        #expect(cover.share > 0 && cover.to > cover.from)
        #expect(try measured("noon").contact?.covers.contains { $0.front == "item:post" } == false)
    }

    @Test func aFlagThatAppearsInTheOpenIsNotedAndOneBehindThePostIsNot() throws {
        let clean = try measured("asking")
        let showing = try #require(clean.contact?.showings.first { $0.item == "item:flag" && $0.shown })
        #expect(showing.open)
        let pop = try #require(kinds(clean, "item-pop", "item:flag").first)
        #expect(pop.tick == showing.tick)
        let hidden = try measured("asking", values: ["flag.hidden": "true"])
        let behind = try #require(hidden.contact?.showings.first { $0.item == "item:flag" && $0.shown })
        #expect(!behind.open)
        #expect(kinds(hidden, "item-pop", "item:flag").isEmpty)
    }

    @Test func aLoweredFloorIsNotedUnderHim() throws {
        #expect(!kinds(try measured("noon", values: ["floor.drop": "3"]), "unsupported", "man").isEmpty)
        #expect(kinds(try measured("noon"), "unsupported", "man").isEmpty)
    }

    @Test func aCleanMomentGivesNoContactFindings() throws {
        // The flag is drawn in open sky as soon as he leaves his place, which is a pop in `urgent`; with it behind
        // the post the moment is clean.
        for (moment, values) in [("noon", [:]), ("urgent", ["flag.hidden": "true"])] {
            let report = try measured(moment, values: values)
            #expect(kinds(report, "item-pop").isEmpty && kinds(report, "unsupported").isEmpty, "\(moment)")
        }
    }

    /// Sea Railway's list: at the lamp's post in the alarm's pose the table said "rests  none", as though nothing had
    /// stood still to be judged. From 10 s of `urgent` he holds the lantern up at the rocks, and nothing else rests.
    @Test func aPoseContactDoesNotJudgeIsSaidAsNotJudged() throws {
        let output = try Studio.measure(
            scene: contact.folder, moment: "urgent", size: nil, options: MeasureOptions(contact: true, from: 10, to: 12),
            values: ["flag.hidden": "true"])
        let report = try JSONDecoder().decode(MotionReport.self, from: Data(output.json.utf8))
        let rest = try #require(report.contact?.rests.first { $0.subject == "man" })
        #expect(!rest.judged && rest.pose == "lantern")
        let lines = try #require(report.contact?.lines())
        let section = lines.drop { !$0.hasPrefix("  rests") }
        #expect(section.first?.hasSuffix("none") == false)
        #expect(section.contains { $0.hasPrefix("    man  ") && $0.hasSuffix("not judged: pose lantern") })
        #expect(kinds(report, "unsupported", "man").isEmpty)
    }

    /// The fixture's flag, a line of the land layer's list.
    static let flagLine =
        #"    {id: "flag", plate: "flag", anchor: flagHidden ? {x: 409, y: 30} : {x: 300, y: 150}, when: ["not-at:a-stand"]},"#
    /// The fixture's last plate and its man's layer, lines to add plates and layers after or before.
    static let wallLine = #"  t.plate("wall", "land", 40, 20).fill(1);"#
    static let manLine = #"  t.layer({name: "man", kind: "man", cadence: 1});"#

    /// A copy of the fixture with each line `of` replaced by `with`, baked.
    func themed(_ edits: [(of: String, with: [String])]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pops-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["manifest.json", "moments.json"] {
            try FileManager.default.copyItem(
                at: contact.folder.appendingPathComponent(name), to: folder.appendingPathComponent(name))
        }
        var source = try String(contentsOf: contact.folder.appendingPathComponent("theme.js"), encoding: .utf8)
        for edit in edits {
            #expect(source.contains(edit.of))
            source = source.replacingOccurrences(of: edit.of, with: edit.with.joined(separator: "\n"))
        }
        try source.write(to: folder.appendingPathComponent("theme.js"), atomically: true, encoding: .utf8)
        _ = try Bake.bake(folder: folder)
        return folder
    }

    /// A copy of the fixture whose flag is replaced by `items` (lines of the land layer's list), baked.
    func folder(replacingTheFlagWith items: [String]) throws -> URL {
        try themed([(Self.flagLine, items)])
    }

    func flags(_ count: Int) -> [String] {
        (0..<count).map {
            #"    {id: "flag\#($0)", plate: "flag", anchor: {x: \#(200 + 12 * $0), y: 150}, when: ["not-at:a-stand"]},"#
        }
    }

    @Test func aSceneFullOfPopsShowsTenAndCountsTheRest() throws {
        let folder = try folder(replacingTheFlagWith: flags(14))
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try measured("asking", folder: folder)
        let pops = kinds(report, "item-pop")
        #expect(pops.filter { $0.tick != nil }.count == 10)
        #expect(pops.last?.detail == "and 4 more")
        // The table shows ten of the fourteen showings too, and says so; the JSON keeps all fourteen.
        #expect(report.contact?.showings.count == 14)
        let lines = try #require(report.contact?.lines())
        #expect(lines.filter { $0.hasPrefix("    item:flag") && $0.contains("  shown  ") }.count == 10)
        #expect(lines.contains("    and 4 more"))
    }

    /// The largest are the ones with the most drawn pixels, not the first found: one 20 × 20 crate that appears after
    /// eleven small flags is kept among ten.
    @Test func theLargestPopsAreKeptWhateverTheirOrder() throws {
        let big = #"    {id: "zbig", plate: "crate", anchor: {x: 330, y: 150}, when: ["not-at:a-stand"]},"#
        let folder = try folder(replacingTheFlagWith: flags(11) + [big])
        defer { try? FileManager.default.removeItem(at: folder) }
        let pops = kinds(try measured("asking", folder: folder), "item-pop").filter { $0.tick != nil }
        #expect(pops.count == 10)
        #expect(pops.contains { $0.subject == "item:zbig" })
    }

    /// A cup that appears on the table is a rest; one that appears in the air is not, and is noted.
    @Test func aCupThatAppearsInTheAirIsNotedAndOneOnTheTableIsNot() throws {
        let on = try measured("urgent", values: ["cup.on": "true", "flag.hidden": "true"])
        let rest = try #require(on.contact?.rests.first { $0.subject == "item:cup" })
        #expect(rest.rested)
        #expect(kinds(on, "unsupported", "item:cup").isEmpty)
        let air = try measured("urgent", values: ["cup.on": "true", "cup.lift": "6", "flag.hidden": "true"])
        #expect(try #require(air.contact?.rests.first { $0.subject == "item:cup" }).rested == false)
        #expect(!kinds(air, "unsupported", "item:cup").isEmpty)
    }

    /// What He Carries: the thing the alarm has him set down is judged where it first stands, as an item that is
    /// first shown is. On the floor by his stand it rests; with the floor lowered it stands on nothing, and is noted.
    @Test func aThingSetDownOnNothingIsAFinding() throws {
        let on = try measured("set-down")
        let rest = try #require(on.contact?.rests.first { $0.subject == "down:box" })
        #expect(rest.rested && rest.judged)
        #expect(kinds(on, "unsupported", "down:box").isEmpty)
        let off = try measured("set-down", values: ["floor.drop": "3"])
        #expect(try #require(off.contact?.rests.first { $0.subject == "down:box" }).rested == false)
        #expect(!kinds(off, "unsupported", "down:box").isEmpty)
        let lines = try #require(off.contact?.lines())
        #expect(lines.contains { $0.hasPrefix("    down:box  ") && $0.hasSuffix("on nothing") }, "\(lines)")
    }

    func showings(_ report: MotionReport) -> [ContactReport.Showing] { report.contact?.showings ?? [] }

    /// Lagoon's list (its tasks 5, 9 and 15): a thing hidden on the tick another is shown on the same pixels was an
    /// `item-pop` both ways. Here a twin of the flag stands at the flag's place while he is at his stand, and the flag
    /// takes over from it as he leaves: nothing in the frame changes there.
    @Test func aThingThatTakesOverTheSamePixelsIsAHandoverNotAPop() throws {
        let twin = #"    {id: "twin", plate: "flag", anchor: {x: 300, y: 150}, when: ["at:a-stand"]},"#
        let flag = #"    {id: "flag", plate: "flag", anchor: {x: 300, y: 150}, when: ["not-at:a-stand"]},"#
        let folder = try folder(replacingTheFlagWith: [twin, flag])
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try measured("asking", folder: folder)
        #expect(kinds(report, "item-pop").isEmpty)
        let shown = showings(report)
        #expect(shown.count == 2 && shown.allSatisfy { $0.handover && $0.changed == 0 }, "\(shown)")
    }

    /// The flag shown in open sky is still a pop, and every pixel it draws is one the frame changed.
    @Test func theSameThingShownOnEmptyGroundIsStillAPop() throws {
        let report = try measured("asking")
        #expect(kinds(report, "item-pop", "item:flag").count == 1)
        let showing = try #require(showings(report).first { $0.item == "item:flag" && $0.shown })
        #expect(!showing.handover && showing.changed == showing.pixels && showing.pixels > 0, "\(showing)")
        #expect(showing.share == 1 && showing.lightStep > 0, "\(showing)")
    }

    /// Lagoon's list (its task 9): a held book whose last drawing is empty was an `item-pop` when it was hidden,
    /// because its whole box was judged. Here a book of two drawings, the second empty, holds on it at his stand and is
    /// hidden as he leaves.
    @Test func aBookWhoseLastFrameIsEmptyStopsWithoutANote() throws {
        let folder = try themed([
            (Self.wallLine, [
                Self.wallLine,
                #"  t.flipbook("fading", "land", 6, 6, 2, (k, f) => { if (k === 0) f.box(0, 0, 6, 6, 3); }, {fps: 4, hold: true});"#,
            ]),
            (Self.manLine, [
                #"  t.layer({name: "books", kind: "sprites", cadence: 1, items: [{id: "fading", sprite: "fading", anchor: {x: 340, y: 150}, when: ["at:a-stand"]}]});"#,
                Self.manLine,
            ]),
        ])
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try measured("asking", folder: folder)
        let hidden = try #require(showings(report).first { $0.item == "item:fading" && !$0.shown })
        #expect(hidden.pixels == 0 && hidden.changed == 0, "\(hidden)")
        #expect(kinds(report, "item-pop", "item:fading").isEmpty)
    }

    /// Review Focus 4: a thing that stops is judged on the pixels it had on the tick before, not on its box. A 4 × 4
    /// square in a 40 × 40 plate, hidden in the open as he leaves his stand, had 16.
    @Test func aThingThatStopsIsJudgedOnThePixelsItHad() throws {
        let folder = try themed([
            (Self.wallLine, [Self.wallLine, #"  t.plate("speck", "land", 40, 40).box(18, 18, 4, 4, 3);"#]),
            (Self.flagLine, [#"    {id: "speck", plate: "speck", anchor: {x: 300, y: 150}, when: ["at:a-stand"]},"#]),
        ])
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try measured("asking", folder: folder)
        let hidden = try #require(showings(report).first { $0.item == "item:speck" && !$0.shown })
        #expect(hidden.pixels == 16 && hidden.changed == 16, "\(hidden)")
        #expect(kinds(report, "item-pop", "item:speck").count == 1)
    }

    /// The review of task 11: a thing that appears in the open with nearly half of it under a thing in front changes
    /// only the pixels it shows, so a share over its whole mask read it as a handover. A 4 × 19 bar shown behind the
    /// post, its top 10 rows clear of the post and its lower 9 under it, is a pop, and every pixel it shows changed.
    @Test func aThingNearlyHalfUnderThingsInFrontIsStillAPop() throws {
        let folder = try themed([
            (Self.wallLine, [Self.wallLine, #"  t.plate("bar", "land", 4, 19).fill(3);"#]),
            (Self.flagLine, [#"    {id: "bar", plate: "bar", anchor: {x: 410, y: 50}, when: ["not-at:a-stand"]},"#]),
        ])
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try measured("asking", folder: folder)
        let showing = try #require(showings(report).first { $0.item == "item:bar" && $0.shown })
        #expect(showing.open && !showing.handover, "\(showing)")
        #expect(kinds(report, "item-pop", "item:bar").count == 1, "\(report.findings.map(\.detail))")
    }

    /// The floor is a calibrated pair: a showing at it on either count is a handover, and one over it on both a pop.
    @Test func aShowingAtTheFloorIsAHandoverAndOneOverItAPop() {
        let floor = ContactMeasures.Floor(pixels: 6, share: 0.25)
        #expect(!ContactMeasures.isPop(changed: 6, share: 0.9, floor: floor) && !ContactMeasures.isPop(changed: 60, share: 0.25, floor: floor))
        #expect(ContactMeasures.isPop(changed: 7, share: 0.26, floor: floor))
    }
}
