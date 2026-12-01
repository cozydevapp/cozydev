extension ItemFade {
    /// The narrowest strip right of the text, in points, that an item fades in; narrower and it is drawn whole.
    public static let leastStrip = 200.0

    /// The two window x of the ramp: nought at `gone`, opaque at `solid`. Nil when nothing fades: no text edge, or a
    /// strip right of it narrower than `leastStrip`, where the item stays opaque the whole way.
    public func ramp(textRight: Double?, width: Double) -> (gone: Double, solid: Double)? {
        guard let textRight, width - textRight >= Self.leastStrip else { return nil }
        return (gone: textRight - gone * textRight, solid: textRight + solid)
    }
}
