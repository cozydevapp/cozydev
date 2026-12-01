import GhosttyKit

/// The only module that imports GhosttyKit.
public enum TerminalKit {
    /// The version of the linked libghostty, for example "1.4.0".
    public static func ghosttyVersion() -> String {
        let info = ghostty_info()
        guard let version = info.version else { return "" }
        let bytes = UnsafeBufferPointer(start: version, count: Int(info.version_len))
        return String(decoding: bytes.lazy.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
