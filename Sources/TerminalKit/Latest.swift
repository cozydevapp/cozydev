import Foundation

/// A mailbox that keeps only the newest value. A flood of puts asks for one
/// drain, not one per value: `put` says true exactly when nothing was waiting.
final class Latest<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value?

    func put(_ value: Value) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let wasEmpty = self.value == nil
        self.value = value
        return wasEmpty
    }

    func take() -> Value? {
        lock.lock()
        defer { lock.unlock() }
        let taken = value
        value = nil
        return taken
    }
}
