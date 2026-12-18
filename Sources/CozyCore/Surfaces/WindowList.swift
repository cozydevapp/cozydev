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
    /// a size; `gaveFrames` is false when the answer holds windows and none of them has a frame. Read as
    /// `parse(list:primaryHeight:)` reads it.
    public static func parse(_ answer: [[String: Any]], primaryHeight: Double) -> (windows: [ListedWindow], gaveFrames: Bool) {
        parse(list: answer as NSArray, primaryHeight: primaryHeight)
    }

    /// The windows of one answer of `CGWindowListCopyWindowInfo` as it is handed over: an array of dictionaries, read
    /// key by key without being bridged to Swift. Front to back, as `parse(_:primaryHeight:)` gives them.
    ///
    /// A window whose frame is not finite or has no size is left out but counts as framed. An answer that holds
    /// anything that is no dictionary reads as nothing, with frames: so did the cast to Swift dictionaries it stands
    /// in for. Numbers are read through `NSNumber`, which takes CoreFoundation's numbers and Swift's alike.
    public static func parse(list answer: NSArray, primaryHeight: Double) -> (windows: [ListedWindow], gaveFrames: Bool) {
        var windows: [ListedWindow] = []
        var framed = false
        for element in answer {
            guard let entry = element as? NSDictionary else { return ([], true) }
            guard let bounds = entry.object(forKey: Key.bounds) as? NSDictionary,
                  let x = number(bounds.object(forKey: Key.x)), let y = number(bounds.object(forKey: Key.y)),
                  let width = number(bounds.object(forKey: Key.width)), let height = number(bounds.object(forKey: Key.height))
            else { continue }
            framed = true
            guard x.isFinite, y.isFinite, width.isFinite, height.isFinite, width > 0, height > 0,
                  let windowNumber = (entry.object(forKey: Key.number) as? NSNumber)?.intValue,
                  let pid = (entry.object(forKey: Key.pid) as? NSNumber)?.int32Value
            else { continue }
            let layer = (entry.object(forKey: Key.layer) as? NSNumber)?.intValue ?? 0
            let owner = (entry.object(forKey: Key.owner) as? NSString).map { $0 as String } ?? ""
            let frame = ScreenFlip.appKit(
                fromTopLeft: CGRect(x: x, y: y, width: width, height: height), primaryHeight: primaryHeight)
            windows.append(ListedWindow(number: windowNumber, pid: pid, owner: owner, layer: layer, frame: frame))
        }
        return (windows, answer.count == 0 || framed)
    }

    /// The number of every window in an answer, with or without a frame; nil when the answer holds anything that is no
    /// dictionary, since such an answer says nothing about which windows are open.
    public static func numbers(list answer: NSArray) -> Set<Int>? {
        var numbers = Set<Int>()
        for element in answer {
            guard let entry = element as? NSDictionary else { return nil }
            if let number = (entry.object(forKey: Key.number) as? NSNumber)?.intValue { numbers.insert(number) }
        }
        return numbers
    }

    /// The keys read, made once as `NSString`s so that no lookup bridges a Swift string.
    private enum Key {
        static let bounds: NSString = "kCGWindowBounds"
        static let number: NSString = "kCGWindowNumber"
        static let pid: NSString = "kCGWindowOwnerPID"
        static let layer: NSString = "kCGWindowLayer"
        static let owner: NSString = "kCGWindowOwnerName"
        static let x: NSString = "X"
        static let y: NSString = "Y"
        static let width: NSString = "Width"
        static let height: NSString = "Height"
    }

    private static func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }
}
