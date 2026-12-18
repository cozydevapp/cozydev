import Darwin
import Foundation

/// The stored preview: a copy of a baked glyph theme in the state folder, which a start shows without the developer's
/// switch (`SceneFile.launch`), and which `cozydev-theme app preview` keeps and takes away. A copy rather than a
/// pointer, so a cleaned build folder does not take it away; a theme baked again is seen once it is kept again.
public enum PreviewMode {
    public static let fileName = "preview.scene.json"

    /// Why a file was not kept, said with its path.
    public struct Refusal: Error, CustomStringConvertible {
        public let description: String
    }

    /// The stored preview: the file in the state folder when it is there, is a file and not a link, and begins as a
    /// glyph theme does (`GlyphFile.isGlyphFile`). Nil otherwise: a start is then as it was.
    public static func file(directory: URL) -> URL? {
        let file = directory.appendingPathComponent(fileName)
        guard let head = PlainFile.head(file, count: GlyphFile.magic.count, followsLinks: false),
              GlyphFile.isGlyphFile(head)
        else { return nil }
        return file
    }

    /// Keeps a copy of `baked` as the preview, written beside it and moved into place. Throws, and keeps the old
    /// preview, when `baked` is not a glyph theme.
    public static func keep(_ baked: URL, directory: URL) throws {
        guard let head = PlainFile.head(baked, count: GlyphFile.magic.count, followsLinks: true) else {
            throw Refusal(description: "\(baked.path) cannot be read as a file")
        }
        guard GlyphFile.isGlyphFile(head) else { throw Refusal(description: "\(baked.path) is not a glyph theme") }
        // Read whole and under the cap its own head names, as a start reads it, so a broken bake is refused here and
        // not first seen as plain ink.
        let bytes: Data
        do {
            bytes = try PlainFile.read(baked, limit: limit(of: baked), followsLinks: true)
            // Every form it holds and every density of each, since the screen it shows on picks one: a broken 1.5
            // or a broken screen form is a broken preview.
            for form in try GlyphFile.forms(of: bytes) {
                let part = try GlyphFile.part(bytes, form: form)
                for density in try GlyphFile.densities(of: part) { _ = try GlyphFile.read(part, density: density) }
            }
        } catch PlainFile.Refusal.tooLarge {
            throw Refusal(description: "\(baked.path) is over the \(limit(of: baked)) bytes a glyph theme may take")
        } catch let error as GlyphFileError {
            throw Refusal(description: "\(baked.path): \(error.description)")
        } catch {
            throw Refusal(description: "\(baked.path) cannot be read: \(error)")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let partial = directory.appendingPathComponent(".\(fileName).\(UUID().uuidString)")
        try bytes.write(to: partial)
        guard rename(partial.path, directory.appendingPathComponent(fileName).path) == 0 else {
            let why = String(cString: strerror(errno))
            try? FileManager.default.removeItem(at: partial)
            throw Refusal(description: "the preview could not be put in \(directory.path): \(why)")
        }
    }

    /// Takes the preview away; nothing there is already no preview.
    public static func clear(directory: URL) throws {
        let file = directory.appendingPathComponent(fileName)
        guard unlink(file.path) == 0 || errno == ENOENT else {
            throw Refusal(description: "\(file.path) could not be taken away: \(String(cString: strerror(errno)))")
        }
    }

    /// The cap a glyph file is read under, as a start reads it (`GlyphFile.fileLimit(of:)`): its forms' and their
    /// densities', or one density's for a file whose cap cannot be told, whose read then says what is wrong.
    private static func limit(of file: URL) -> Int { GlyphFile.fileLimit(of: file) }
}
