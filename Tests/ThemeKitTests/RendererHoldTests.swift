import Foundation
import Testing
@testable import ThemeKit

/// The renderer's hold, each test on a hold of its own, so the suite's draws on `Shot`'s do not stand in the way.
@Suite struct RendererHoldTests {
    /// What the threads did, in order.
    final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [String] = []
        func add(_ entry: String) { lock.withLock { entries.append(entry) } }
        var all: [String] { lock.withLock { entries } }
    }

    /// Waits until `ready` holds, at most `seconds`; whether it did.
    static func until(_ seconds: Double = 5, _ ready: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !ready() {
            guard Date() < end else { return false }
            Thread.sleep(forTimeInterval: 0.001)
        }
        return true
    }

    /// The suite's draws ran one at a time behind a single lock, and the processor worked 1.35 cores of ten.
    @Test func twoDrawsHoldTheRendererAtOnce() {
        let hold = RendererHold()
        let firstIn = DispatchSemaphore(value: 0)
        let secondIn = DispatchSemaphore(value: 0)
        let done = DispatchSemaphore(value: 0)
        let together = Log()
        Thread {
            hold.shared {
                firstIn.signal()
                if secondIn.wait(timeout: .now() + 5) == .success { together.add("first saw the second") }
            }
            done.signal()
        }.start()
        firstIn.wait()
        Thread {
            hold.shared { secondIn.signal() }
            done.signal()
        }.start()
        done.wait()
        done.wait()
        #expect(together.all == ["first saw the second"], "the second draw waited for the first")
    }

    /// `cost` reads the process's GPU time, so a draw beside it would be counted as the theme's.
    @Test func aCostRunWaitsForTheDrawsAndTheyForIt() {
        let hold = RendererHold()
        let log = Log()
        let drawIn = DispatchSemaphore(value: 0)
        let letGo = DispatchSemaphore(value: 0)
        let done = DispatchSemaphore(value: 0)
        Thread {
            hold.shared {
                drawIn.signal()
                letGo.wait()
                log.add("first draw out")
            }
            done.signal()
        }.start()
        drawIn.wait()
        Thread {
            hold.exclusive { log.add("cost") }
            done.signal()
        }.start()
        #expect(Self.until { hold.aloneWaiting == 1 }, "the cost run waits while a draw holds the renderer")
        // A draw that comes while the cost run waits goes in after it, not beside the first draw.
        Thread {
            hold.shared { log.add("later draw") }
            done.signal()
        }.start()
        #expect(Self.until { hold.drawsWaiting == 1 }, "the later draw waits behind the cost run")
        #expect(log.all.isEmpty)
        letGo.signal()
        for _ in 0..<3 { done.wait() }
        #expect(log.all == ["first draw out", "cost", "later draw"])
    }
}
