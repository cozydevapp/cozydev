import CoreGraphics
import Foundation

/// One window of the system's window list, as CoreGraphics gives it without any permission: its number, its
/// process, the name of the app that owns it, its layer and its frame.
public struct ListedWindow: Equatable, Sendable {
    public var number: Int, pid: Int32
    /// The owning app's name (`kCGWindowOwnerName`), empty when the list did not give it.
    public var owner: String
    public var layer: Int
    /// AppKit's coordinates.
    public var frame: CGRect

    public init(number: Int, pid: Int32, owner: String = "", layer: Int, frame: CGRect) {
        self.number = number
        self.pid = pid
        self.owner = owner
        self.layer = layer
        self.frame = frame
    }

    /// The windows of one answer of `CGWindowListCopyWindowInfo`, front to back, each with a finite frame that has
    /// a size; `gaveFrames` is false when the answer holds windows and none of them has a frame.
    ///
    /// Numbers are read through `NSNumber`, which takes CoreFoundation's numbers and Swift's alike.
    public static func parse(_ answer: [[String: Any]], primaryHeight: Double) -> (windows: [ListedWindow], gaveFrames: Bool) {
        var windows: [ListedWindow] = []
        var framed = false
        for entry in answer {
            guard let bounds = entry["kCGWindowBounds"] as? [String: Any],
                  let x = number(bounds["X"]), let y = number(bounds["Y"]),
                  let width = number(bounds["Width"]), let height = number(bounds["Height"])
            else { continue }
            framed = true
            guard x.isFinite, y.isFinite, width.isFinite, height.isFinite, width > 0, height > 0,
                  let windowNumber = (entry["kCGWindowNumber"] as? NSNumber)?.intValue,
                  let pid = (entry["kCGWindowOwnerPID"] as? NSNumber)?.int32Value
            else { continue }
            let layer = (entry["kCGWindowLayer"] as? NSNumber)?.intValue ?? 0
            let owner = entry["kCGWindowOwnerName"] as? String ?? ""
            let frame = ScreenFlip.appKit(
                fromTopLeft: CGRect(x: x, y: y, width: width, height: height), primaryHeight: primaryHeight)
            windows.append(ListedWindow(number: windowNumber, pid: pid, owner: owner, layer: layer, frame: frame))
        }
        return (windows, answer.isEmpty || framed)
    }

    private static func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }
}
