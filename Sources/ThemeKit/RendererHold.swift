import Foundation

/// The renderer's hold: any number of draws share it at once, and a cost run holds it alone, since it reads the GPU
/// time the process spends and another draw's would be counted in. A cost run that waits goes before the draws that
/// come after it, so a stream of draws cannot keep it out.
///
/// Neither kind may be taken inside the other, nor a draw inside a draw: with a cost run waiting, the inner draw
/// would wait for it and it for the outer.
final class RendererHold: @unchecked Sendable {
    private let condition = NSCondition()
    /// Draws holding it now.
    private var drawing = 0
    /// Whether a cost run holds it.
    private var alone = false
    private var waitingDraws = 0
    private var waitingAlone = 0

    /// Draws waiting to go in, for the tests.
    var drawsWaiting: Int { condition.withLock { waitingDraws } }
    /// Cost runs waiting to go in, for the tests.
    var aloneWaiting: Int { condition.withLock { waitingAlone } }

    /// `body` drawing beside any other draw, once no cost run holds the renderer or waits for it.
    func shared<T>(_ body: () throws -> T) rethrows -> T {
        condition.lock()
        waitingDraws += 1
        while alone || waitingAlone > 0 { condition.wait() }
        waitingDraws -= 1
        drawing += 1
        condition.unlock()
        defer {
            condition.lock()
            drawing -= 1
            if drawing == 0 { condition.broadcast() }
            condition.unlock()
        }
        return try body()
    }

    /// `body` with no draw beside it, once the draws holding the renderer have let it go.
    func exclusive<T>(_ body: () throws -> T) rethrows -> T {
        condition.lock()
        waitingAlone += 1
        while alone || drawing > 0 { condition.wait() }
        waitingAlone -= 1
        alone = true
        condition.unlock()
        defer {
            condition.lock()
            alone = false
            condition.broadcast()
            condition.unlock()
        }
        return try body()
    }
}
