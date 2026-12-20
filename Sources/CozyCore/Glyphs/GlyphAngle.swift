import Foundation

/// An angle as the engine draws it (R3): in steps of a sixteenth of a degree, within one turn.
public enum GlyphAngle {
    /// The steps in a degree.
    public static let stepsADegree = 16

    /// The step `degrees` stands at.
    public static func step(_ degrees: Double) -> Int { 0 }

    /// The degrees a step stands for.
    public static func degrees(step: Int) -> Double { Double(step) / Double(stepsADegree) }
}
