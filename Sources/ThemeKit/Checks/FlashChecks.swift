import CozyCore
import Foundation
import SceneEngine

/// The flash gate (F1) as `check` reports it: the measuring is `FlashGate`'s, in the scene engine where the app asks
/// it too; here are the rule's name and the findings' words.
public enum FlashChecks {
    public static let rule = "F1"

    /// F1's findings for a doc the reader takes: a fail for each thing that flashes over the area, and when none does
    /// alone but all of them together would, a note naming them for the reviewer's eye.
    static func f1(doc: SceneDoc) -> [Finding] {
        let judged = FlashGate.judged(doc: doc)
        let failing = judged.filter(\.fails)
        let limit = "WCAG 2.3.1 fails more than \(FlashGate.flashesASecond) flashes a second over "
            + "\(FlashGate.area) px² of a \(FlashGate.block.width) × \(FlashGate.block.height) block"
        if !failing.isEmpty {
            return failing.map { flash in
                Finding(
                    rule: rule, severity: .fail,
                    detail: "item \(flash.item) flashes: flipbook \(flash.book) in palette \(flash.palette) at elevation "
                        + "\(Moments.plain(flash.elevation)) changes \(flash.changesASecond) times a second over "
                        + "\(flash.area) px² (\(flash.copies) \(flash.copies == 1 ? "copy" : "copies")); \(limit)")
            }
        }
        let together = judged.reduce(0) { $0 + $1.area }
        guard together >= FlashGate.area else { return [] }
        return [Finding(
            rule: rule, severity: .info,
            detail: "no thing flashes over the area alone, but together they come to \(together) px²: "
                + judged.map { "\($0.item) \($0.area) px²" }.joined(separator: ", ")
                + "; the check does not lay them out, so whether they stand within one block is for the reviewer's eye")]
    }
}
