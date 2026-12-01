import Darwin
import Foundation
import IOKit

/// What macOS charges this process on the GPU, as `ioreg -c AGXDeviceUserClient` shows it: the sum of `accumulatedGPUTime` over the `AppUsage` of every
/// AGXDeviceUserClient whose `IOUserClientCreator` is this process. The user clients are not registered services,
/// so they are found as the children of each IOAccelerator in the service plane rather than by matching.
public enum ProcessGPUTime {
    /// accumulatedGPUTime of this process's AGXDeviceUserClient entries, in ns, read through IOKit; nil where macOS gives none.
    public static func now() -> UInt64? {
        var accelerators: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &accelerators)
            == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(accelerators) }

        let creator = "pid \(getpid()),"
        var total: UInt64 = 0
        var found = false
        while case let accelerator = IOIteratorNext(accelerators), accelerator != 0 {
            defer { IOObjectRelease(accelerator) }
            var children: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(accelerator, kIOServicePlane, &children) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(children) }
            while case let child = IOIteratorNext(children), child != 0 {
                defer { IOObjectRelease(child) }
                guard IOObjectConformsTo(child, "AGXDeviceUserClient") != 0,
                    let made = property(child, "IOUserClientCreator") as? String, made.hasPrefix(creator),
                    let usage = property(child, "AppUsage") as? [[String: Any]]
                else { continue }
                for entry in usage {
                    guard let time = entry["accumulatedGPUTime"] as? NSNumber else { continue }
                    total &+= time.uint64Value
                    found = true
                }
            }
        }
        return found ? total : nil
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
