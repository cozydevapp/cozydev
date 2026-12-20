import Foundation

/// An angle as the engine draws it (R3): in steps of a sixteenth of a degree, within one turn.
public enum GlyphAngle {
    /// The steps in a degree.
    public static let stepsADegree = 16

    /// The steps in a whole turn.
    public static let stepsATurn = 360 * stepsADegree

    /// The step `degrees` stands at, within `0..<stepsATurn`: the value brought within one turn by its remainder before
    /// it is rounded, so that no finite value traps, and a value that is not finite at 0.
    public static func step(_ degrees: Double) -> Int {
        guard degrees.isFinite else { return 0 }
        let within = degrees.truncatingRemainder(dividingBy: 360)
        let step = Int((within * Double(stepsADegree)).rounded())
        return ((step % stepsATurn) + stepsATurn) % stepsATurn
    }

    /// The degrees a step stands for.
    public static func degrees(step: Int) -> Double { Double(step) / Double(stepsADegree) }
}
