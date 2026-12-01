import CozyCore
import Darwin
import Foundation
import SceneEngine

/// One case through the path the app takes: the reader, and when the reader takes it, the engine off screen.
public enum SceneTrial {
    public struct Outcome: Equatable, Codable {
        /// The reader took it.
        public var accepted: Bool
        /// It was prepared and drawn in every state; false when refused or when prepare threw.
        public var drawn: Bool
        public var readSeconds: Double
        /// 0 when nothing was drawn.
        public var slowestDraw: Double
        /// The process's physical footprint, in bytes, as the read ended.
        public var footprintAfterRead: Int

        public init(accepted: Bool, drawn: Bool, readSeconds: Double, slowestDraw: Double, footprintAfterRead: Int) {
            self.accepted = accepted
            self.drawn = drawn
            self.readSeconds = readSeconds
            self.slowestDraw = slowestDraw
            self.footprintAfterRead = footprintAfterRead
        }
    }

    /// The shot arguments of the four states a taken scene is drawn in: rest, a question, a storm, night.
    public static let states: [[String]] = [
        [], ["--signals", "asking"], ["--weather", "95,8,22,100"], ["--at", "2026-10-26T23:30"],
    ].map { $0 + ["--time", "5"] }

    /// The reader's answer and, when it takes the doc, the scene made, prepared and drawn in each state: six frames
    /// a second apart at 960 × 600. A scene that does not prepare is an outcome, as the app keeps its last scene
    /// then; the function throws only when there is no renderer. A trap or a loop without end is the caller's to
    /// survive.
    public static func run(_ data: Data) throws -> Outcome {
        try autoreleasepool {
            let started = DispatchTime.now()
            let read = SceneDocReader.read(data)
            var outcome = Outcome(
                accepted: false, drawn: false, readSeconds: seconds(since: started), slowestDraw: 0,
                footprintAfterRead: footprint())
            guard case .success(let doc) = read else { return outcome }
            outcome.accepted = true
            let options = try states.map { try ShotOptions.parse($0) }
            try Shot.withRenderer { renderer in
                var slowest = 0.0
                for state in options {
                    // A doc that will not prepare is what the app answers by keeping its last scene.
                    guard let run = try? ShotRun(doc: doc, options: state, renderer: renderer) else { return }
                    for second in 0...Int(state.seconds) {
                        let began = DispatchTime.now()
                        _ = run.render(at: Double(second), still: false)
                        slowest = max(slowest, seconds(since: began))
                    }
                }
                outcome.drawn = true
                outcome.slowestDraw = slowest
            }
            return outcome
        }
    }

    private static func seconds(since start: DispatchTime) -> Double {
        Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e9
    }

    /// `task_info`'s `phys_footprint`, the figure Activity Monitor shows as memory; 0 when it cannot be read.
    static func footprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }
}
