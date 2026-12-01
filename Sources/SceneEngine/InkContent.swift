import Foundation
import Metal

/// The scene a launch stands in when no scene file loads: one layer that draws nothing, so every window shows
/// plain ink, as it would with no scene at all, until the first good doc replaces it in place
/// (`SceneEngine.replace(content:)`). The developer tools stand it in too while the doc they watch is bad. A
/// normal launch makes one only when no theme, Lighthouse included, loads, so the app always has an engine.
public final class InkContent: SceneContent {
    public let layers = [SceneLayerSpec(name: "ink", cadence: .onChange, coarsens: false)]

    /// The glyph rim of a window with no scene, TerminalApp's own until a scene asks for another.
    static let rim = 0.9

    public init() {}

    public func prepare(_ renderer: SceneRenderer) throws {}

    public func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {}

    public func textRim(at date: Date) -> Double { Self.rim }

    /// Drawn once, the same every time.
    public func revision(layer: Int, frame: SceneFrame) -> Int? { 0 }

    public func drawsNothing(layer: Int, frame: SceneFrame) -> Bool { true }
}
