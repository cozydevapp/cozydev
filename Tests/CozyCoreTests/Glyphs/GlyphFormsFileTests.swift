import Foundation
import Testing
@testable import CozyCore

/// One file holds a theme's forms: a theme with a screen form is an envelope of one `CZG2` part a form, each read on
/// its own; a theme of the strip alone is the file it was. A table that lies is refused before any part is used, and
/// the cap a file is read under is its parts' caps together, each measured from its own head, however long.
@Suite struct GlyphFormsFileTests {
    // MARK: Helpers

    typealias Parts = GlyphDensityFileTests.Parts

    static let strip = GlyphFormFileTests.theme(.strip, columns: 100, rows: 40)
    static let screen = GlyphFormFileTests.screen(columns: 300, rows: 40, marked: [0, 200, 299])

    /// An envelope written by hand: the magic, `count` (by default the parts'), each part's tag and length (the last
    /// one's grown by `longer`), then the parts.
    static func envelope(_ parts: [(tag: String, bytes: Data)], count: Int? = nil, longer: Int = 0) -> Data {
        var file = Data("CZGF".utf8)
        func u32(_ value: Int) { file.append(contentsOf: [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: value >> $0) }) }
        u32(count ?? parts.count)
        for (i, part) in parts.enumerated() {
            file.append(contentsOf: Array(part.tag.utf8))
            u32(part.bytes.count + (i == parts.count - 1 ? longer : 0))
        }
        for part in parts { file.append(part.bytes) }
        return file
    }

    /// The theme in `form`'s part of `data` at density 1, nil when it cannot be read.
    static func read(_ data: Data, _ form: GlyphForm) -> GlyphTheme? {
        try? GlyphFile.read(GlyphFile.part(data, form: form))
    }

    static func temporary(_ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("forms-\(UUID().uuidString).scene.bin")
        try data.write(to: url)
        return url
    }

    // MARK: Tests

    @Test func aThemeOfTwoFormsReadsBackEachFormAsItWasWritten() throws {
        let data = try GlyphFile.write(forms: [.strip: (Self.strip, []), .screen: (Self.screen, [])])
        #expect(Self.read(data, .strip) == Self.strip)
        #expect(Self.read(data, .screen) == Self.screen)
        #expect((try? GlyphFile.forms(of: data)) == [.strip, .screen])
        #expect(GlyphFile.isGlyphFile(data))
    }

    @Test func aFileOfTheStripAloneIsNotWrapped() throws {
        let data = try GlyphFile.write(forms: [.strip: (Self.strip, [])])
        #expect(data == (try GlyphFile.write(Self.strip)))
        #expect((try? GlyphFile.forms(of: data)) == [.strip])
        #expect((try? GlyphFile.part(data, form: .strip)) == data)
    }

    @Test func aScreenOnlyThemeIsAnEnvelopeOfOnePart() throws {
        let data = try GlyphFile.write(forms: [.screen: (Self.screen, [])])
        #expect(data.prefix(4) == Data("CZGF".utf8))
        #expect((try? GlyphFile.forms(of: data)) == [.screen])
        #expect(Self.read(data, .screen) == Self.screen)
        #expect(Self.read(data, .strip) == nil)
    }

    enum Lie: String, CaseIterable {
        case noPart, twoScreens, stripTagOverAScreen, pastTheEnd, threeParts, unknownTag
    }

    @Test(arguments: Lie.allCases) func aTableThatLiesIsRefusedBeforeAnyBlockIsUnpacked(_ lie: Lie) throws {
        let strip = try GlyphFile.write(Self.strip), screen = try GlyphFile.write(Self.screen)
        let data: Data
        switch lie {
        case .noPart: data = Self.envelope([])
        case .twoScreens: data = Self.envelope([("scrn", screen), ("scrn", screen)])
        case .stripTagOverAScreen: data = Self.envelope([("strp", screen)])
        case .pastTheEnd: data = Self.envelope([("strp", strip), ("scrn", screen)], longer: 1)
        case .threeParts: data = Self.envelope([("strp", strip), ("scrn", screen), ("scrn", screen)])
        case .unknownTag: data = Self.envelope([("strp", strip), ("tile", screen)])
        }
        let forms = #expect(throws: GlyphFileError.self, "\(lie)") { _ = try GlyphFile.forms(of: data) }
        #expect(forms?.description.contains("table") == true, "\(lie): \(forms?.description ?? "")")
        let part = #expect(throws: GlyphFileError.self, "\(lie)") { _ = try GlyphFile.part(data, form: .screen) }
        #expect(part?.description.contains("table") == true, "\(lie): \(part?.description ?? "")")
    }

    @Test func formsThatDisagreeAboutTheThemeAreNotWrittenAsOne() throws {
        var screen = Self.screen
        screen.title = "Another"
        let error = #expect(throws: GlyphFileError.self) {
            _ = try GlyphFile.write(forms: [.strip: (Self.strip, []), .screen: (screen, [])])
        }
        #expect(error?.description.contains("title") == true, "\(error?.description ?? "")")
    }

    @Test func readingOneFormDoesNotUnpackTheOthers() throws {
        var strip = Parts(try GlyphFile.write(Self.strip))
        for i in strip.blocks.indices {
            strip.blocks[i].packed = Data((0..<strip.blocks[i].packed.count).map { UInt8(truncatingIfNeeded: $0 &* 151 &+ 7) })
        }
        let data = Self.envelope([("strp", strip.file), ("scrn", try GlyphFile.write(Self.screen))])
        #expect(Self.read(data, .screen) == Self.screen)
        // The strip's part is broken, as its own read says.
        #expect(Self.read(data, .strip) == nil)
    }

    @Test func theLimitOfAnEnvelopeIsItsPartsLimitsTogether() throws {
        // A strip of two densities and a screen of area 6: 1 + 2.25 times 6 MiB, 6 times 6 MiB, and the table.
        let strip = GlyphDensityFileTests.pair()
        let screen = Self.agreeing(GlyphFormFileTests.screen(columns: 768, rows: 512), with: strip[0])
        let url = try Self.temporary(try GlyphFile.write(forms: [
            .strip: (strip[0], [strip[1]]), .screen: (screen, []),
        ]))
        defer { try? FileManager.default.removeItem(at: url) }
        let expected = 8 + 2 * 8 + GlyphCaps.fileBytes(for: [1, 1.5]) + GlyphCaps.fileBytes(for: [1], area: 6)
        #expect(GlyphFile.fileLimit(of: url) == expected)
    }

    @Test func aPartWhoseHeadIsLongerThanAStripsWholeHeadCapIsStillMeasured() throws {
        // Eight loops of 7 200 frames over the six tiles of a canvas of 768 × 512, as the head writes their counts:
        // a head of over 5 MiB, past the 4 MiB of a strip's four densities.
        var parts = Parts(try GlyphFile.write(GlyphFormFileTests.screen(columns: 768, rows: 512)))
        var stack = parts.head["stack"] as! [[String: Any]]
        let alarm = stack.first { $0["layer"] as? String == "alarm" }!
        for n in 0..<8 {
            var loop = alarm
            loop["layer"] = "loop\(n)"
            loop["frames"] = Array(repeating: Array(repeating: 1_048_576, count: 12), count: 7200)
            stack.append(loop)
        }
        parts.head["stack"] = stack
        let screen = parts.file
        let head = Int(screen[4]) | Int(screen[5]) << 8 | Int(screen[6]) << 16 | Int(screen[7]) << 24
        #expect(head > 5 << 20)

        let bare = try Self.temporary(screen)
        defer { try? FileManager.default.removeItem(at: bare) }
        #expect(GlyphFile.fileLimit(of: bare) == GlyphCaps.fileBytes(for: [1], area: 6))

        let wrapped = try Self.temporary(Self.envelope([("strp", try GlyphFile.write(Self.strip)), ("scrn", screen)]))
        defer { try? FileManager.default.removeItem(at: wrapped) }
        #expect(GlyphFile.fileLimit(of: wrapped) == 24 + GlyphCaps.fileBytes + GlyphCaps.fileBytes(for: [1], area: 6))
    }

    @Test func aThemeWithAScreenFormCanBeKeptAsThePreview() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("forms-preview-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let state = root.appendingPathComponent("state", isDirectory: true)
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        let bytes = try GlyphFile.write(forms: [.strip: (Self.strip, []), .screen: (Self.screen, [])])
        let baked = root.appendingPathComponent("forms.scene.bin")
        try bytes.write(to: baked)

        var refusal = ""
        do { try PreviewMode.keep(baked, directory: state) } catch { refusal = "\(error)" }
        #expect(refusal == "")
        let kept = PreviewMode.file(directory: state)
        #expect(kept != nil)
        let back = kept.flatMap { try? Data(contentsOf: $0) } ?? Data()
        #expect(back == bytes)
        #expect(Self.read(back, .screen) == Self.screen)
    }

    /// `theme` with what the forms must agree on taken from `other`.
    static func agreeing(_ theme: GlyphTheme, with other: GlyphTheme) -> GlyphTheme {
        var theme = theme
        theme.name = other.name
        theme.title = other.title
        theme.author = other.author
        theme.license = other.license
        theme.version = other.version
        theme.rim = other.rim
        theme.inks = other.inks
        theme.canvas.cell = other.canvas.cell
        theme.canvas.ground = other.canvas.ground
        return theme
    }
}
