import Foundation

/// The user's own themes as the app knows them. Main thread, but for the listing, which runs on `queue`.
public final class OwnThemes {
    private let folder: ThemeFolder
    private let bundled: Set<String>
    private let queue: DispatchQueue
    private let log: (String) -> Void
    private var known = ThemeFolder.Listing.empty
    private var again = false
    /// Counts the themes taken; a reading that began under an earlier count is stale when it ends.
    private var taken = 0

    /// By id; what the menu shows.
    public private(set) var entries: [ThemeEntry] = []
    public private(set) var isReading = false
    /// `entries` changed.
    public var onChange: (() -> Void)?
    /// A reading ended: its listing and the seconds it took on `queue`.
    public var onRead: ((ThemeFolder.Listing, Double) -> Void)?

    public init(folder: ThemeFolder, bundled: Set<String>, queue: DispatchQueue = .global(qos: .utility),
                log: @escaping (String) -> Void)
    {
        self.folder = folder
        self.bundled = bundled
        self.queue = queue
        self.log = log
    }

    /// Reads the folder on `queue` unless a reading runs; one asked for during a reading follows it.
    public func refresh() {
        if isReading { again = true; return }
        read()
    }

    /// A theme known to be in the folder (the launch showed it, an add wrote it): in the list at once, in place of
    /// its id's, and its file is read anew by the next reading. A reading that runs now is thrown away when it ends
    /// and another follows, so a listing older than the theme never drops it.
    public func took(_ entry: ThemeEntry) {
        taken += 1
        // Without its stamp the next reading cannot take the file for unchanged, even if it was written over within
        // the same second at the same size.
        known.stamps[entry.id] = nil
        entries = (entries.filter { $0.id != entry.id } + [entry]).sorted { $0.id < $1.id }
        if isReading { again = true }
        onChange?()
    }

    private func read() {
        isReading = true
        again = false
        let (folder, bundled, known, count) = (self.folder, self.bundled, self.known, taken)
        queue.async { [weak self] in
            let start = DispatchTime.now().uptimeNanoseconds
            let listing = folder.list(known: known, bundled: bundled)
            let seconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
            Self.onMain { self?.read(listing, seconds: seconds, count: count) }
        }
    }

    private func read(_ listing: ThemeFolder.Listing, seconds: Double, count: Int) {
        isReading = false
        if count != taken {
            // Older than a theme taken since: nothing of it is kept, notes included, so the next reading says them.
            read()
            return
        }
        known = listing
        for note in listing.notes { log(note) }
        let changed = listing.entries != entries
        entries = listing.entries
        if changed { onChange?() }
        onRead?(listing, seconds)
        if again { read() }
    }

    /// Back on the main run loop in its common modes, so a reading ends while a menu tracks or a sheet is up, and
    /// also from inside a run of the loop that a block on the main queue made, as a test on the main actor does.
    private static func onMain(_ block: @escaping () -> Void) {
        let main = CFRunLoopGetMain()
        CFRunLoopPerformBlock(main, CFRunLoopMode.commonModes.rawValue, block)
        CFRunLoopWakeUp(main)
    }
}
