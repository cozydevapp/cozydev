import Foundation

/// A file's bytes, read once: only a plain file, opened without waiting, at most `limit` bytes. A pipe put where a
/// file should be cannot hold the caller up, and a file that grows while it is read cannot grow the read.
public enum PlainFile {
    public enum Refusal: Error, Equatable { case missing, notPlain, tooLarge, unreadable(String) }

    /// With `followsLinks` false a link is `notPlain`, never followed.
    public static func read(_ url: URL, limit: Int, followsLinks: Bool) throws -> Data {
        var flags = O_RDONLY | O_NONBLOCK | O_CLOEXEC
        if !followsLinks { flags |= O_NOFOLLOW }
        let descriptor = open(url.path, flags)
        guard descriptor >= 0 else {
            switch errno {
            case ENOENT, ENOTDIR: throw Refusal.missing
            case ELOOP: throw Refusal.notPlain
            default: throw Refusal.unreadable(String(cString: strerror(errno)))
            }
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw Refusal.unreadable(String(cString: strerror(errno))) }
        guard info.st_mode & S_IFMT == S_IFREG else { throw Refusal.notPlain }
        guard info.st_size <= off_t(limit) else { throw Refusal.tooLarge }
        let data: Data
        do { data = try handle.read(upToCount: limit + 1) ?? Data() } catch {
            throw Refusal.unreadable(error.localizedDescription)
        }
        guard data.count <= limit else { throw Refusal.tooLarge }
        return data
    }

    /// The first `count` bytes of a plain file from `offset`, fewer when it is shorter, read as `read` reads: no pipe
    /// waits and, with `followsLinks` false, no link is followed. Nil for anything `read` would refuse before its size.
    /// A format is told by these before any cap is applied, since each format has its own.
    public static func head(_ url: URL, count: Int, at offset: Int = 0, followsLinks: Bool) -> Data? {
        var flags = O_RDONLY | O_NONBLOCK | O_CLOEXEC
        if !followsLinks { flags |= O_NOFOLLOW }
        let descriptor = open(url.path, flags)
        guard descriptor >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, offset >= 0 else { return nil }
        guard offset < info.st_size else { return Data() }
        guard (try? handle.seek(toOffset: UInt64(offset))) != nil else { return nil }
        return (try? handle.read(upToCount: count)) ?? Data()
    }
}
