import Foundation

/// The rules of moving cozydev from its disk image to Applications.
public enum AppMove {
    public enum Found: Equatable, Sendable { case nothing, notOurs, same, newer, older }

    public static func found(running: CodeIdentity, target: CodeIdentity?, exists: Bool) -> Found {
        guard exists else { return .nothing }
        // An ad hoc signature on either side says nothing about who made it, so it is never taken for ours.
        guard let target, let team = running.team, target.team == team,
              target.identifier == running.identifier else { return .notOurs }
        if target.cdhash == running.cdhash { return .same }
        if target.build > running.build { return .newer }
        return .older
    }

    /// What lies at `url` as far as the move may trust it: nil unless its signature is valid as its own identity.
    public static func target(at url: URL, identity: (URL) -> CodeIdentity?, isValid: (URL, CodeIdentity) -> Bool) -> CodeIdentity? {
        guard let read = identity(url), isValid(url, read) else { return nil }
        return read
    }

    public enum Refusal: Equatable, Sendable { case translocated, notOnADisk, notOurs, targetRuns }
    public enum Decision: Equatable, Sendable { case copy, askReplace, openExisting, refuse(Refusal) }

    public static func decision(translocated: Bool, readOnly: Bool, found: Found, targetRuns: Bool) -> Decision {
        if translocated { return .refuse(.translocated) }
        // The mark can be lit in any build, and a build lying in a writable folder must never copy itself.
        if !readOnly { return .refuse(.notOnADisk) }
        switch found {
        case .notOurs: return .refuse(.notOurs)
        case .same, .newer: return .openExisting
        case .older: return targetRuns ? .refuse(.targetRuns) : .askReplace
        case .nothing: return .copy
        }
    }

    /// `/Applications`, or `<home>/Applications` for someone who cannot write there.
    public static func folder(applicationsWritable: Bool, home: URL) -> URL {
        applicationsWritable
            ? URL(fileURLWithPath: "/Applications", isDirectory: true)
            : home.appendingPathComponent("Applications", isDirectory: true)
    }

    /// The process that opens the copy once `pid` is gone: the path is an argument of its own, never part of the script.
    public static func waiter(pid: Int32, opening app: URL) -> (launchPath: String, arguments: [String]) {
        // The script is fixed; the pid and the path reach it as $1 and $2, so no quote in the path can change what runs.
        let script = "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; exec /usr/bin/open \"$2\""
        return ("/bin/sh", ["-c", script, "cozydev-waiter", String(pid), app.path])
    }
}

/// The copy into Applications, which gets its name only when it is the running code.
public struct AppMover {
    public enum Failure: Error, Equatable { case copy, signature, replace, rename }

    /// The copy's name while it is being made, and the old one's while the new takes its place.
    static let partialName = ".cozydev.app.partial"
    static let asideName = ".cozydev.app.aside"
    static let appName = "cozydev.app"

    let identity: (URL) -> CodeIdentity?
    let isValid: (URL, CodeIdentity) -> Bool
    let move: (URL, URL) throws -> Void
    let trash: (URL) throws -> Void

    public init(identity: @escaping (URL) -> CodeIdentity? = CodeSigning.identity,
                isValid: @escaping (URL, CodeIdentity) -> Bool = CodeSigning.isValid,
                move: @escaping (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) },
                trash: @escaping (URL) throws -> Void) {
        self.identity = identity
        self.isValid = isValid
        self.move = move
        self.trash = trash
    }

    /// Copies `app` into `folder` (made if missing) as `cozydev.app` and returns the copy.
    ///
    /// Whatever is thrown, `folder` is left as it was before the call: an old copy back under its name and nothing
    /// of the attempt left. The copy is made under a temporary name and gets its name only once its signature is
    /// valid as the running code's, so nothing half ever carries the app's name.
    public func install(_ app: URL, into folder: URL, as running: CodeIdentity, replacing: Bool) throws -> URL {
        let fm = FileManager.default
        let target = folder.appendingPathComponent(Self.appName)
        let partial = folder.appendingPathComponent(Self.partialName)
        let aside = folder.appendingPathComponent(Self.asideName)

        let madeFolder = !fm.fileExists(atPath: folder.path)
        do { try fm.createDirectory(at: folder, withIntermediateDirectories: true) } catch { throw Failure.copy }
        // Undoes what this call made, for every way out by a throw.
        func undo() {
            try? fm.removeItem(at: partial)
            if madeFolder, (try? fm.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
                try? fm.removeItem(at: folder)
            }
        }

        // An attempt that died (the Mac slept, the disk filled, the app was force-quit) may have left its copy.
        if fm.fileExists(atPath: partial.path) || isLink(partial) {
            do { try fm.removeItem(at: partial) } catch { throw Failure.copy }
        }
        do { try fm.copyItem(at: app, to: partial) } catch { undo(); throw Failure.copy }
        guard isValid(partial, running) else { undo(); throw Failure.signature }
        do { try clearQuarantine(partial) } catch { undo(); throw Failure.copy }

        guard replacing, fm.fileExists(atPath: target.path) || isLink(target) else {
            // Without replacing, a move onto a name that is taken fails rather than overwriting it.
            do { try move(partial, target) } catch { undo(); throw Failure.rename }
            // An old one left aside by a replace that died goes to the trash now, so that no whole app stays hidden
            // in the folder; the new one already has its name, so a trash that fails costs nothing more.
            if fm.fileExists(atPath: aside.path) || isLink(aside) { try? retire(aside, in: folder) }
            return target
        }
        // An old one left aside by an attempt that died goes to the trash, where it can still be found.
        if fm.fileExists(atPath: aside.path) || isLink(aside) {
            do { try retire(aside, in: folder) } catch { undo(); throw Failure.replace }
        }
        do { try move(target, aside) } catch { undo(); throw Failure.replace }
        do { try move(partial, target) } catch {
            try? fm.moveItem(at: aside, to: target)
            undo()
            throw Failure.rename
        }
        do { try retire(aside, in: folder) } catch {
            // The old one goes back under its name; the new one is removed.
            try? fm.removeItem(at: target)
            try? fm.moveItem(at: aside, to: target)
            undo()
            throw Failure.replace
        }
        return target
    }

    /// Hands an old copy lying aside to the trash under a name Finder shows (a dot name is hidden in the Trash too,
    /// where the person could not find it to put it back). When the trash refuses, the copy is aside again as it was.
    private func retire(_ old: URL, in folder: URL) throws {
        let fm = FileManager.default
        // The version comes from the old copy's own Info.plist, so it is made fit for a name before it is used.
        let read: String? = identity(old)?.version
        let version = read
            .map { text in String(text.map { $0 == "/" || $0 == ":" ? "-" : $0 }.prefix(64)) }
            .flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        let names = [version.map { "cozydev \($0).app" }, "cozydev (replaced).app"].compactMap { $0 }
        var handed = old
        for name in names {
            let shown = folder.appendingPathComponent(name)
            guard !fm.fileExists(atPath: shown.path), !isLink(shown) else { continue }
            if (try? fm.moveItem(at: old, to: shown)) != nil { handed = shown; break }
        }
        do { try trash(handed) } catch {
            if handed != old { try? fm.moveItem(at: handed, to: old) }
            throw error
        }
    }

    private func isLink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    /// Takes `com.apple.quarantine` off every file of the copy, the copy's own folder with them, and off nothing else.
    /// A file the copy holds read-only is given its owner's write for the moment it takes, then its mode back.
    /// Throws when a mark cannot be taken off, so that no copy carrying one is given the app's name.
    private func clearQuarantine(_ copy: URL) throws {
        var paths = [copy.path]
        if let walk = FileManager.default.enumerator(atPath: copy.path) {
            for case let relative as String in walk { paths.append(copy.appendingPathComponent(relative).path) }
        }
        for path in paths {
            if removexattr(path, "com.apple.quarantine", XATTR_NOFOLLOW) == 0 { continue }
            let failure = errno
            // No mark there, or a volume that keeps no extended attributes and so can hold no mark: nothing to take.
            if failure == ENOATTR || failure == ENOTSUP { continue }
            var info = stat()
            guard lstat(path, &info) == 0 else { throw Failure.copy }
            // A link's own mark is not what Gatekeeper reads; the file it leads to in the copy is walked by itself.
            if (info.st_mode & S_IFMT) == S_IFLNK { continue }
            guard failure == EACCES || failure == EPERM, chmod(path, info.st_mode | S_IWUSR) == 0 else { throw Failure.copy }
            let removed = removexattr(path, "com.apple.quarantine", XATTR_NOFOLLOW) == 0
            chmod(path, info.st_mode & 0o7777)
            guard removed else { throw Failure.copy }
        }
    }
}
