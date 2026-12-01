/// Whether a frame is in the air, and whether a tick was turned away meanwhile. A view encodes no new frame while
/// the last is still on the GPU: without this, a scene the GPU cannot keep up with holds the main thread in
/// `nextDrawable` and `makeCommandBuffer` until it does. A tick turned away is asked for again when the frame lands,
/// since still and a paused link draw once and have no next tick of their own.
struct FrameGate {
    private(set) var isBusy = false
    private var refused = false

    /// A tick came while a frame was in the air and drew nothing.
    mutating func refuse() { refused = true }

    /// A frame was committed and is in the air.
    mutating func began() { isBusy = true }

    /// The frame in the air finished or failed. Says whether a tick was turned away meanwhile.
    mutating func landed() -> Bool {
        defer { isBusy = false; refused = false }
        return refused
    }
}
