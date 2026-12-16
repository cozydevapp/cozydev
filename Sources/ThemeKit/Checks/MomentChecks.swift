import CozyCore
import Foundation
import SceneEngine

/// The check's `moments` rule: a theme's own moments read, run without drawing and held to what they say.
enum MomentChecks {
    static let rule = "moments"

    /// The `moments` findings of a theme folder: its own moments' problems, their steps that gave up and their
    /// expectations that do not hold, each a fail, one note with the counts, and one naming each `by` that held from
    /// the run's first frame, when there is one. A moment that waits (`pending`) is listed apart as a note and neither
    /// linted nor run. With `only`, those of the theme's moments alone are linted and run, and the counts are theirs; a
    /// moment asked for so is run though it waits, and its lines say that it waits. The renderer is held by the caller,
    /// and nothing here takes its hold. With `moments`, the own moments are that file's and the references those of
    /// the folder it lies in, as `Moments.all` has it.
    static func findings(
        theme: URL, file: URL, doc: SceneDoc, renderer: SceneRenderer, only: Set<String>? = nil, moments source: URL? = nil
    ) throws -> [Finding] {
        func fail(_ detail: String) -> Finding { Finding(rule: rule, severity: .fail, detail: detail) }
        let moments: [Moment]
        let taken: Set<String>
        var unknown: [String] = []
        do {
            (moments, unknown) = try Moments.read(file: source ?? theme.appendingPathComponent(Moments.fileName))
            taken = Set(try Moments.all(theme: theme, doc: doc, file: source).filter { $0.origin != .theme }.map(\.moment.name))
        } catch let error as MomentsError {
            return [fail(error.message)]
        }

        // A stranger's file read leniently: what the reader passed over is said, and the moment is still judged; the
        // studio reads the file strictly, so the note says it will refuse the file until the field is gone.
        var findings: [Finding] = unknown.map {
            Finding(rule: rule, severity: .warn, detail: "the studio refuses this file until the field is gone: \($0)")
        }
        var holding = 0, leftToTheApp = 0, waiting = 0
        // A `by` over 0 that held on the run's first tick (its second 0) would have held at any second it named.
        var fromTheFirstFrame: [String] = []
        let asked = only.map { names in moments.filter { names.contains($0.name) } } ?? moments
        for moment in asked {
            var name = Printable.name(moment.name)
            if let why = Moments.waits(moment) {
                findings.append(Finding(rule: rule, severity: .info, detail: "waits: \(name): \(why)"))
                // Only a check that names it runs a moment that waits for the task that rewrites it.
                guard only != nil else {
                    waiting += 1
                    continue
                }
                name += ", which waits"
            }
            let problems = Moments.problems(moment, doc: doc, taken: taken, own: Set(moments.map(\.name)))
            findings += problems.map { fail("\(name): \($0)") }
            // A recipe with a problem is not run: what is wrong with it is already said.
            guard problems.isEmpty else { continue }
            // An agent moment is played by the app's own player: its lint is all the tool can say of it.
            if moment.isAgents {
                leftToTheApp += 1
                continue
            }
            let judged: (results: [ExpectationResult], gaveUp: [Int])
            do {
                judged = try Expectations.check(moment, file: file, renderer: renderer)
            } catch let error as StudioRunError {
                findings.append(fail("\(name): \(error.message)"))
                continue
            }
            let steps = moment.steps ?? []
            for i in judged.gaveUp {
                let step = steps[i]
                findings.append(fail(
                    "\(name): step \(i) (\(Printable.quoted(step.do))) waited "
                        + "\(Moments.plain(step.within ?? Moments.defaultWait)) s for "
                        + "\(Printable.quoted((step.when ?? []).joined(separator: " "))) and gave up"))
            }
            let expectations = moment.expect ?? []
            for result in judged.results {
                if result.holds { holding += 1 } else if result.judged { findings.append(fail("\(name): \(result.detail)")) }
                if result.holds, result.seconds == 0, expectations.indices.contains(result.index),
                    let by = expectations[result.index].by, by > 0 {
                    fromTheFirstFrame.append("\(name)[\(result.index)]")
                }
            }
        }
        findings.append(Finding(
            rule: rule, severity: .info,
            detail: "\(asked.count - waiting) moments, \(holding) expectations hold"
                + (leftToTheApp > 0 ? ", \(leftToTheApp) left to the app" : "")
                + (waiting > 0 ? ", \(waiting) waiting" : "")))
        if !fromTheFirstFrame.isEmpty {
            findings.append(Finding(
                rule: rule, severity: .info,
                detail: "\(fromTheFirstFrame.count) expectations held from the first frame and say nothing about their "
                    + "second: " + fromTheFirstFrame.joined(separator: ", ")))
        }
        return findings
    }
}
