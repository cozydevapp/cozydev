import Foundation

/// A mounted disk image, as the registry and the volume describe it.
public struct MountedImage: Equatable, Sendable {
    public var volume: URL
    public var name: String
    public var imageFile: URL?      // nil when the registry gave none
    public var hasApp: Bool         // a cozydev.app in its root; false when the policy forbids looking
    public var app: CodeIdentity?   // that app's; nil when unread

    public init(volume: URL, name: String, imageFile: URL?, hasApp: Bool, app: CodeIdentity?) {
        self.volume = volume
        self.name = name
        self.imageFile = imageFile
        self.hasApp = hasApp
        self.app = app
    }
}

/// What this Mac lets the app do without putting up a privacy prompt.
public struct DiskPolicy: Equatable, Sendable {
    public enum Proof: Equatable, Sendable { case signature, presence, name }
    public var trashes: Bool        // R1
    public var statsFile: Bool      // R2
    public var proof: Proof         // R3
    public var reveals: Bool        // R4

    public init(trashes: Bool, statsFile: Bool, proof: Proof, reveals: Bool) {
        self.trashes = trashes
        self.statsFile = statsFile
        self.proof = proof
        self.reveals = reveals
    }

    /// The trial's four rulings (the pass's ledger, "The rulings").
    public static let ruled = DiskPolicy(
        // R1: trashItem on a file in ~/Downloads put up the Downloads prompt on the MacBook (27.2.1), so the app does not trash.
        trashes: false,
        // R2: stat of the file put up the same prompt, so the app never looks at the file.
        statsFile: false,
        // R3, provisional, the Mac mini is tried at the stop: reading on the volume was silent on the MacBook.
        proof: .signature,
        // R4, provisional, the Mac mini is tried at the stop: activateFileViewerSelecting was silent on the MacBook.
        reveals: true)
}

/// The question asked once after a start from Applications: eject the disk image this came from?
public enum DiskQuestion {
    public enum Form: Equatable, Sendable { case ejectAndTrash(file: URL), eject(reveal: URL?) }
    public enum Step: Equatable, Sendable { case nothing, ask(volume: URL, form: Form) }
    public enum Outcome: Equatable, Sendable { case done, busy, notTrashed }

    /// Whether this start asks, and uses the question up whether or not a disk is found.
    public static func counts(asks: Bool, asked: Bool, bundlePath: String, home: URL, hasFeed: Bool) -> Bool {
        asks && !asked && hasFeed && AppPlace.inApplications(bundlePath, home: home)
    }

    /// The mounted images that are cozydev's by the policy's proof, each with a file behind it.
    public static func ours(running: CodeIdentity, images: [MountedImage], policy: DiskPolicy) -> [MountedImage] {
        images.filter { image in
            guard image.imageFile != nil else { return false }
            switch policy.proof {
            case .signature: return image.app?.cdhash == running.cdhash
            case .presence: return image.name == "cozydev" && image.hasApp
            case .name: return image.name == "cozydev"
            }
        }
    }

    public static func step(running: CodeIdentity, images: [MountedImage], downloads: URL,
                            policy: DiskPolicy, fileExists: (URL) -> Bool) -> Step {
        let found = ours(running: running, images: images, policy: policy)
        guard found.count == 1, let image = found.first, let file = image.imageFile else { return .nothing }
        // Compared as text and never resolved: resolving a path in Downloads is itself a look at the folder.
        guard file.path.hasPrefix(downloads.path + "/") else { return .ask(volume: image.volume, form: .eject(reveal: nil)) }
        if policy.statsFile && !fileExists(file) { return .nothing }
        if policy.trashes && policy.statsFile { return .ask(volume: image.volume, form: .ejectAndTrash(file: file)) }
        return .ask(volume: image.volume, form: .eject(reveal: policy.reveals ? file : nil))
    }

    /// Ejects, and only then trashes or reveals.
    public static func carryOut(_ form: Form, volume: URL, eject: (URL) throws -> Void,
                                trash: (URL) throws -> Void, reveal: (URL) -> Void) -> Outcome {
        do { try eject(volume) } catch { return .busy }
        switch form {
        case .ejectAndTrash(let file):
            do { try trash(file) } catch { return .notTrashed }
        case .eject(let file):
            if let file { reveal(file) }
        }
        return .done
    }
}
