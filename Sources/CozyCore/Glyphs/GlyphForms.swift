import Foundation

/// A theme's forms in one file. A theme of the strip alone is a `CZG2` file, byte for byte what it was before forms. A
/// theme with a screen form is an envelope: `"CZGF"`, a `u32` part count (1 or 2), then a part's tag (four ASCII
/// bytes, `strp` or `scrn`) and its `u32` length, a part; then the parts end to end in the table's order, the strip's
/// first. Each part is a whole `CZG2` file, read on its own, so reading one form never unpacks another. Little-endian.
///
/// The table is judged before any part is used: one or two parts, known tags, no form twice, the strip's first, each
/// part within the file and the parts filling it, and each part's canvas of the form its tag names.
extension GlyphFile {
    public static let formsMagic: [UInt8] = Array("CZGF".utf8)

    /// A form's tag in the table.
    static func tag(_ form: GlyphForm) -> String {
        switch form {
        case .strip: "strp"
        case .screen: "scrn"
        }
    }

    /// The file for a theme's forms, each a theme at density 1 and its further densities as `write(_:denser:)` takes
    /// them. The strip alone gives `write(_:denser:)`'s bytes unwrapped; anything with a screen form an envelope. It
    /// throws for no form, a theme whose canvas is not of the form it is given as, and forms that differ in what a
    /// theme's forms share: its name, title, author, license and version, its inks' stops' elevations and sides, its
    /// rim, its cell and its ground.
    public static func write(forms: [GlyphForm: (theme: GlyphTheme, denser: [GlyphTheme])]) throws -> Data {
        let given = GlyphForm.allCases.filter { forms[$0] != nil }
        guard let first = given.first.flatMap({ forms[$0] }) else { throw GlyphFileError("a theme has no form to write") }
        for form in given where forms[form]!.theme.canvas.form != form {
            throw GlyphFileError("the \(form)'s form has a canvas of the \(forms[form]!.theme.canvas.form)'s")
        }
        if given == [.strip] { return try write(first.theme, denser: first.denser) }
        for form in given.dropFirst() {
            if let what = disagreement(first.theme, forms[form]!.theme) {
                throw GlyphFileError("the \(form)'s form differs from the \(given[0])'s in \(what)")
            }
        }
        let parts = try given.map { try write(forms[$0]!.theme, denser: forms[$0]!.denser) }
        var file = Data(formsMagic)
        func u32(_ value: Int) { file.append(contentsOf: [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: value >> $0) }) }
        u32(parts.count)
        for (form, part) in zip(given, parts) {
            file.append(contentsOf: Array(tag(form).utf8))
            u32(part.count)
        }
        for part in parts { file.append(part) }
        return file
    }

    /// What two forms of a theme differ in of what they share, or nil.
    static func disagreement(_ a: GlyphTheme, _ b: GlyphTheme) -> String? {
        if a.name != b.name { return "name" }
        if a.title != b.title { return "title" }
        if a.author != b.author { return "author" }
        if a.license != b.license { return "license" }
        if a.version != b.version { return "version" }
        if a.inks.stops.count != b.inks.stops.count
            || zip(a.inks.stops, b.inks.stops).contains(where: { $0.elevation != $1.elevation || $0.side != $1.side })
        {
            return "its inks' stops"
        }
        if a.rim != b.rim { return "rim" }
        if a.canvas.cell != b.canvas.cell { return "cell" }
        if a.canvas.ground != b.canvas.ground { return "ground" }
        return nil
    }

    /// The forms a file holds, in its order: the strip's alone for a `CZG2` file, an envelope's from its table, judged.
    public static func forms(of data: Data) throws -> [GlyphForm] {
        if data.prefix(4).elementsEqual(magic) { return [.strip] }
        return try table(data).map(\.form)
    }

    /// The `CZG2` bytes of `form` in `data`: a slice of an envelope, not a copy of its other parts; the data itself
    /// for a `CZG2` file asked for the strip's.
    public static func part(_ data: Data, form: GlyphForm) throws -> Data {
        if data.prefix(4).elementsEqual(magic) {
            guard form == .strip else { throw GlyphFileError("the file holds the strip's form alone, not the \(form)'s") }
            return data
        }
        guard let part = try table(data).first(where: { $0.form == form }) else {
            throw GlyphFileError("the file holds no \(form)'s form")
        }
        return data[part.range]
    }

    /// An envelope's parts, each its form and its bytes' range in `data`, or a refusal naming the table.
    private static func table(_ data: Data) throws -> [(form: GlyphForm, range: Range<Int>)] {
        guard data.prefix(4).elementsEqual(formsMagic) else {
            throw GlyphFileError("not a glyph theme: it does not begin with CZG2 or CZGF")
        }
        let bytes = [UInt8](data.prefix(8 + 8 * 2)), start = data.startIndex
        func u32(_ at: Int) -> Int { (0..<4).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) } }
        guard bytes.count >= 8 else { throw GlyphFileError("the forms' table: the file ends inside it") }
        let count = u32(4)
        guard (1...GlyphForm.allCases.count).contains(count) else {
            throw GlyphFileError("the forms' table has \(count) parts; a theme has 1 or 2")
        }
        guard bytes.count >= 8 + 8 * count else { throw GlyphFileError("the forms' table: the file ends inside it") }
        var parts: [(form: GlyphForm, range: Range<Int>)] = []
        var at = 8 + 8 * count
        for i in 0..<count {
            let raw = Array(bytes[(8 + 8 * i)..<(12 + 8 * i)])
            guard let form = GlyphForm.allCases.first(where: { Array(tag($0).utf8) == raw }) else {
                let shown = raw.allSatisfy { (0x20..<0x7f).contains($0) }
                    ? "\"\(String(decoding: raw, as: UTF8.self))\"" : raw.map { String(format: "%02x", $0) }.joined()
                throw GlyphFileError("the forms' table: part \(i) has the tag \(shown), not strp or scrn")
            }
            guard !parts.contains(where: { $0.form == form }) else {
                throw GlyphFileError("the forms' table has two parts of the \(form)'s form")
            }
            if form == .strip, !parts.isEmpty {
                throw GlyphFileError("the forms' table puts the strip's part after the screen's; the strip's is first")
            }
            let length = u32(12 + 8 * i)
            guard length <= data.count - at else {
                throw GlyphFileError("the forms' table: the \(form)'s part reaches past the end of the file")
            }
            parts.append((form, (start + at)..<(start + at + length)))
            at += length
        }
        guard at == data.count else {
            throw GlyphFileError("the forms' table: \(data.count - at) bytes follow the last part")
        }
        for part in parts {
            let said: GlyphForm
            do { said = try canvasForm(of: data[part.range]) } catch let error as GlyphFileError {
                throw GlyphFileError("the forms' table: the \(part.form)'s part: \(error.description)")
            }
            guard said == part.form else {
                throw GlyphFileError(
                    "the forms' table tags a part as the \(part.form)'s, and its canvas is the \(said)'s")
            }
        }
        return parts
    }

    /// The cap a glyph file is read under, told from its head and table alone: a `CZG2` file's that of the densities
    /// and the canvas its head gives, an envelope's its table's bytes and every part's cap together. Each head is read
    /// by its length, held to `GlyphCaps.largestHeadBytes`, so a screen form's long head is never cut short. A file
    /// whose cap cannot be told gets a file of one density's on a strip canvas, and its read then says what is wrong.
    public static func fileLimit(of file: URL) -> Int {
        func read(_ count: Int, at offset: Int) -> [UInt8]? {
            PlainFile.head(file, count: count, at: offset, followsLinks: true).map { [UInt8]($0) }
        }
        func u32(_ bytes: [UInt8], _ at: Int) -> Int { (0..<4).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) } }
        /// The cap of the `CZG2` file that begins at `offset`.
        func limit(at offset: Int) -> Int? {
            guard let lead = read(8, at: offset), lead.count == 8 else { return nil }
            let length = min(u32(lead, 4), GlyphCaps.largestHeadBytes)
            guard let head = read(8 + length, at: offset) else { return nil }
            return try? fileLimit(ofHead: Data(head))
        }
        guard let lead = read(8, at: 0), lead.count == 8 else { return GlyphCaps.fileBytes }
        guard lead.prefix(4).elementsEqual(formsMagic) else { return limit(at: 0) ?? GlyphCaps.fileBytes }
        let count = u32(lead, 4)
        guard (1...GlyphForm.allCases.count).contains(count), let table = read(8 + 8 * count, at: 0),
              table.count == 8 + 8 * count
        else { return GlyphCaps.fileBytes }
        var at = 8 + 8 * count, total = at
        for i in 0..<count {
            guard let part = limit(at: at) else { return GlyphCaps.fileBytes }
            total += part
            at += u32(table, 12 + 8 * i)
        }
        return total
    }
}
