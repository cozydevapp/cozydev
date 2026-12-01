import CozyCore
import DiskArbitration
import Foundation
import IOKit

/// The disk images mounted where Finder shows them, read from the system's lists of disks, and the eject of one.
///
/// Nothing here opens the image file, and nothing on a volume is read beyond what the policy's proof allows: the
/// volume's name comes from DiskArbitration, the file behind it from the registry, and no path is resolved against
/// the disk. Both calls block, so they are made off the main thread.
enum DiskImages {
    /// The visible volumes that are disk images, each with the file the registry names behind it.
    static func mounted(policy: DiskPolicy) -> [MountedImage] {
        // No resource keys are asked for, so the list itself reads nothing from any volume.
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [], options: [.skipHiddenVolumes]) ?? []
        guard !volumes.isEmpty, let session = DASessionCreate(kCFAllocatorDefault) else { return [] }
        return volumes.compactMap { volume in
            guard let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, volume as CFURL),
                  let description = DADiskCopyDescription(disk) as? [String: Any],
                  description[kDADiskDescriptionDeviceModelKey as String] as? String == "Disk Image"
            else { return nil }
            let name = description[kDADiskDescriptionVolumeNameKey as String] as? String ?? ""
            let (hasApp, app) = look(on: volume, proof: policy.proof)
            return MountedImage(volume: volume, name: name, imageFile: imageFile(of: disk), hasApp: hasApp, app: app)
        }
    }

    /// Unmounts every volume of the disk the volume lies on and ejects it, the only one of the system's three ways
    /// that also detaches an image whose volume is APFS. Throws when the disk stays, as when a file on it is open.
    static func eject(_ volume: URL) throws {
        let done = DispatchSemaphore(value: 0)
        let failure = Failure()
        FileManager.default.unmountVolume(at: volume, options: [.allPartitionsAndEjectDisk, .withoutUI]) { error in
            failure.error = error
            done.signal()
        }
        // A disk that neither goes nor refuses within a minute is taken as kept.
        guard done.wait(timeout: .now() + 60) == .success else { throw CocoaError(.fileWriteUnknown) }
        if let error = failure.error { throw error }
    }

    /// What the eject's handler hands back to the thread that waits for it.
    private final class Failure: @unchecked Sendable {
        var error: Error?
    }

    /// Whether `cozydev.app` lies in the volume's root, and its signature, as far as the proof lets the app look:
    /// under `.name` nothing on the volume is touched, under `.presence` only the name is looked up.
    private static func look(on volume: URL, proof: DiskPolicy.Proof) -> (hasApp: Bool, app: CodeIdentity?) {
        // Made as a folder, so that making the URL looks nothing up.
        let app = volume.appendingPathComponent("cozydev.app", isDirectory: true)
        switch proof {
        case .name:
            return (false, nil)
        case .presence:
            return (FileManager.default.fileExists(atPath: app.path), nil)
        case .signature:
            let identity = CodeSigning.identity(of: app)
            return (identity != nil, identity)
        }
    }

    /// The file behind the disk, from the registry entries above its media: the newer image stack names it as a
    /// file URL, the older one as a path in bytes. Nil when neither does.
    private static func imageFile(of disk: DADisk) -> URL? {
        let media = DADiskCopyIOMedia(disk)
        guard media != 0 else { return nil }
        defer { IOObjectRelease(media) }
        var parents: io_iterator_t = 0
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        guard IORegistryEntryCreateIterator(media, kIOServicePlane, options, &parents) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(parents) }
        while case let entry = IOIteratorNext(parents), entry != 0 {
            defer { IOObjectRelease(entry) }
            if IOObjectConformsTo(entry, "AppleDiskImageDevice") != 0,
               let text = IORegistryEntryCreateCFProperty(entry, "DiskImageURL" as CFString, kCFAllocatorDefault, 0)?
                   .takeRetainedValue() as? String,
               let url = URL(string: text), url.isFileURL {
                // Made again from its path as a file, so nothing is looked up to learn what it is.
                return URL(fileURLWithPath: url.path, isDirectory: false)
            }
            if IOObjectConformsTo(entry, "IOHDIXHDDrive") != 0,
               let bytes = IORegistryEntryCreateCFProperty(entry, "image-path" as CFString, kCFAllocatorDefault, 0)?
                   .takeRetainedValue() as? Data,
               let path = String(data: bytes, encoding: .utf8)?.trimmingCharacters(in: CharacterSet(charactersIn: "\0")),
               path.hasPrefix("/") {
                return URL(fileURLWithPath: path, isDirectory: false)
            }
        }
        return nil
    }
}
