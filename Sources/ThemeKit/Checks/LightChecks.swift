import CozyCore
import Foundation

/// The lights layer's rule: the alarm's asking light stays the strongest light in a scene (L1).
public enum LightChecks {
    /// A light may peak at no more than this share of the asking light's luma.
    static let share = 0.6

    /// L1: each light of each lights layer whose peak luma (strength × Rec. 709 weights on the encoded colour, as
    /// `LightSpot.peakLuminance`) is over `share` of the asking colour's, the alarm's beam layer's `asking` or its
    /// default. A doc without the alarm's beam layer has none (the reader refuses it). A light on a thing in the alarm's
    /// light (`LayerItem.alarmLight`) is the alarm's own, shining in its colours, and stands outside the rule.
    static func l1(doc: SceneDoc) -> [Finding] {
        // The alarm's own beam, as A1 to A3 take it.
        guard let beam = doc.layers.first(where: { $0.name == doc.alarm.beamLayer && $0.kind == .beam }) else { return [] }
        var asking: String?
        if case .beam(let params)? = beam.params { asking = params.asking }
        // The asking colour read as a light of strength 1, so its luma is the same weighing.
        let reference = LightSpot(at: "", color: asking ?? BeamParams.defaultAsking, radius: 4, strength: 1)
        guard let alarm = reference.peakLuminance else { return [] }
        let cap = share * alarm
        let alarms = Set(doc.layers.flatMap(\.items).filter { $0.alarmLight != nil }.map(\.id))
        var findings: [Finding] = []
        for layer in doc.layers {
            guard case .lights(let params)? = layer.params else { continue }
            for light in params.lights {
                if let on = light.on, alarms.contains(on) { continue }
                guard let peak = light.peakLuminance, peak > cap else { continue }
                let stands = light.at.map { "at \($0)" } ?? "on \(light.on ?? "")"
                findings.append(Finding(
                    rule: "L1", severity: .fail,
                    detail: "layer \(layer.name): the light \(stands) peaks at \(fixed(peak)), over \(fixed(cap)), "
                        + "\(Moments.plain(share)) of the alarm's asking light: "
                        + "the alarm is the strongest light in a scene"))
            }
        }
        return findings
    }

    static func fixed(_ x: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), x) }
}
