import Foundation

/// Which of a frame's due layers to redraw. Each layer reports a number that
/// changes whenever its pixels would, or nil for "always redraw"; a due layer
/// whose number equals the one it was last drawn with keeps its texture, and
/// a frame left with no layer to draw makes no command buffer at all.
///
/// Revisions are given parallel to the layers they belong to: `revisions[i]`
/// is the revision of `due[i]` (or of `layers[i]`). Until a layer has been
/// drawn, or after `forget()`, it is drawn whatever its number.
public struct LayerRevisions {
    /// What each layer was last drawn with; nil until it is known, and `.some(nil)`
    /// for a layer drawn with no number.
    private var drawn: [Int??]

    public init(count: Int) {
        drawn = Array(repeating: nil, count: max(count, 0))
    }

    /// How many layers it keeps revisions for.
    public var count: Int { drawn.count }

    /// The due layers to draw, in their order: every one whose revision is nil, unknown or new.
    public func toDraw(due: [Int], revisions: [Int?]) -> [Int] {
        due.enumerated().compactMap { i, layer in
            let revision = i < revisions.count ? revisions[i] : nil
            guard let revision, drawn.indices.contains(layer), let last = drawn[layer], last == revision else {
                return layer
            }
            return nil
        }
    }

    /// The layers were drawn with these revisions.
    public mutating func didDraw(_ layers: [Int], revisions: [Int?]) {
        for (i, layer) in layers.enumerated() where drawn.indices.contains(layer) {
            drawn[layer] = .some(i < revisions.count ? revisions[i] : nil)
        }
    }

    /// Every layer is drawn once more, as after a change of size or look.
    public mutating func forget() {
        drawn = Array(repeating: nil, count: drawn.count)
    }

    /// These layers are drawn once more, as after a frame whose command buffer did not complete.
    public mutating func forget(_ layers: [Int]) {
        for layer in layers where drawn.indices.contains(layer) { drawn[layer] = nil }
    }
}
