import CoreGraphics
import CozyCore
import Foundation
import ImageIO
import SceneEngine

/// A moment a theme's reference frames hold: a name, which is the PNG's, the shot's flags, the layers it draws by
/// their names in the doc, or every layer when there are none, and the part of the frame judged, or the whole frame.
public struct ReferenceMoment: Codable, Equatable {
    public var name: String
    public var flags: [String]
    public var layers: [String]?
    /// A rectangle (`{"fromRight", "up", "width", "height"}`) or a box (`{"x", "y", "width", "height"}`) of the
    /// window, as a watch's: only that part is judged, so a small change in it is not lost in the whole frame.
    public var region: Moment.Region?
}

/// One moment's verdict: how far the render is from its reference, or that there is no reference to compare with.
public struct ReferenceResult {
    public var name: String
    public var missing: Bool
    public var difference: PerceptualDifference?
    public var passes: Bool

    /// One line for the command and the test's message.
    public var line: String {
        if missing { return "\(name): no reference (record it with cozydev-theme reference <folder> --record)" }
        guard let difference else { return name }
        return "\(name): \(passes ? "holds" : "DRIFTED"), \(difference)"
    }
}

/// A theme's reference frames (ruling R42): a few moments drawn by the shot's offline path and kept in the theme's
/// folder as `reference/<name>.png`, each judged against a fresh render by the perceptual measure
/// (`Perceptual.compare`, `PerceptualTolerance.standard`), so the look is locked without pinning any GPU's bytes.
///
/// The moments are `reference/moments.json`, {"moments": [{"name": "day", "flags": ["--at", "2026-10-26T13:00"]}]},
/// with the flags `cozydev-theme shot` takes except `--text`, and optionally `"layers": ["weather"]`, the doc's
/// layers by name, so a small or faint part (Lighthouse's rain) is judged alone over the ink rather than diluted by the
/// whole frame, and optionally `"region"`, a rectangle or a box of the window as a watch's, so a small change in a part
/// (rain's splashes on the roofs) is judged over that part alone rather than lost in the whole frame. A reference is a
/// scene pixel a PNG pixel, the layers over the ink: a 960 × 600 pt window's is
/// 960 × 600 PNG pixels, where the shot of it is 1920 × 1200, each scene pixel magnified to 2 × 2.
/// The scene file drawn is the one the folder's bake writes, as committed; bake first after changing the sources.
public enum Reference {
    static let folderName = "reference"
    static let momentsName = "moments.json"
    /// The most moments a theme keeps, and the largest moments file read.
    static let mostMoments = 32
    static let momentsBytes = 64 << 10
    /// The largest reference PNG read, and its largest side in pixels: a shot's largest window, 3072 × 1728 pt, fits
    /// (Lighthouse's are about 200 KB at 960 × 600). Both are checked before the file is read or its pixels allocated, as a
    /// theme folder may come from anyone.
    static let referenceBytes = 4 << 20
    static let largestSide = 4096

    /// The folder's scene file, by its manifest.
    public static func sceneFile(in theme: URL) throws -> URL {
        try Bake.sceneFile(in: theme.standardizedFileURL)
    }

    /// The theme's moments, checked: names are lower-case letters, digits, - and _, each once, and every moment's
    /// flags parse as a shot's without --text.
    public static func moments(in theme: URL) throws -> [ReferenceMoment] {
        let url = theme.appendingPathComponent(folderName).appendingPathComponent(momentsName)
        // Checked as a bake checks a theme's files: a regular file of at most the cap, before a byte is read.
        let data: Data
        do {
            data = Data(try Bake.readText(url, cap: momentsBytes, label: "\(folderName)/\(momentsName)").utf8)
        } catch BakeError.manifest(let message) {
            throw CompareError("\(message), in \(theme.path)")
        }
        struct File: Decodable { var moments: [ReferenceMoment] }
        let moments: [ReferenceMoment]
        do {
            moments = try JSONDecoder().decode(File.self, from: data).moments
        } catch {
            throw CompareError("\(momentsName) is not {\"moments\": [{\"name\": \"…\", \"flags\": [\"…\", …]}]}: \(error)")
        }
        guard !moments.isEmpty, moments.count <= mostMoments else {
            throw CompareError("\(momentsName) should hold 1 to \(mostMoments) moments, not \(moments.count)")
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-_")
        var seen = Set<String>()
        for moment in moments {
            guard !moment.name.isEmpty, moment.name.count <= 64, moment.name.unicodeScalars.allSatisfy(allowed.contains)
            else { throw CompareError("the moment \"\(moment.name)\" should be named by lower-case letters, digits, - and _") }
            guard seen.insert(moment.name).inserted else { throw CompareError("two moments are called \(moment.name)") }
            guard !moment.flags.contains("--text") else {
                throw CompareError("\(moment.name): a reference holds no prose (--text), which a shot draws at 2 pixels a point")
            }
            do {
                _ = try ShotOptions.parse(moment.flags)
            } catch let error as ShotOptionsError {
                throw CompareError("\(moment.name): \(error.message)")
            }
            if let layers = moment.layers {
                guard !layers.isEmpty, Set(layers).count == layers.count else {
                    throw CompareError("\(moment.name): its layers should name one or more of the doc's layers, each once")
                }
            }
            switch moment.region {
            case .man?, .item?, .place?:
                throw CompareError(
                    "\(moment.name): a reference's region is a rectangle {\"fromRight\", \"up\", \"width\", \"height\"} or a "
                        + "box {\"x\", \"y\", \"width\", \"height\"} of the window, not man, an item or a place, which follow a thing")
            default: break
            }
        }
        return moments
    }

    /// The part of a moment's frame that is judged: its region in a frame of the render's size, nil for the whole
    /// frame. A box that does not lie wholly inside the frame is refused with the frame's size.
    static func part(_ moment: ReferenceMoment, of file: URL, width: Int, height: Int) throws -> PixelRect? {
        guard let region = moment.region else { return nil }
        let horizonRow = DocScene.horizonRow(height: height, horizon: try Shot.doc(file).horizon)
        do {
            return try Pictures.windowRect(region, width: width, height: height, horizonRow: horizonRow)
        } catch let error as PicturesError {
            throw CompareError("\(moment.name): \(error.message)")
        }
    }

    /// The indices of a moment's layers in the scene file's doc, nil for every layer; a name the doc has not is an
    /// error.
    static func layers(_ moment: ReferenceMoment, of file: URL) throws -> [Int]? {
        guard let names = moment.layers else { return nil }
        let doc = try Shot.doc(file)
        return try names.map { name in
            guard let index = doc.layers.firstIndex(where: { $0.name == name }) else {
                throw CompareError("\(moment.name): the doc has no layer called \(name)")
            }
            return index
        }.sorted()
    }

    /// A moment drawn as its reference holds it.
    static func render(_ moment: ReferenceMoment, file: URL) throws -> Raster {
        try render(file: file, options: try ShotOptions.parse(moment.flags), layers: try layers(moment, of: file))
    }

    /// A reference PNG, refused before it is read unless it is a regular file of at most `referenceBytes`, and before
    /// its pixels are allocated when its header gives a side over `largestSide`.
    static func load(_ png: URL) throws -> Raster {
        try Raster(try image(png), toSRGB: true)
    }

    /// The checked image of `load`, before its pixels are read.
    static func image(_ png: URL) throws -> CGImage {
        let values = try? png.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard let values, values.isRegularFile == true, let size = values.fileSize else {
            throw CompareError("\(png.path) is not a file")
        }
        guard size <= referenceBytes else { throw CompareError("\(png.path) is \(size) bytes, at most \(referenceBytes)") }
        guard let source = CGImageSourceCreateWithURL(png as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw CompareError("\(png.path) is not an image") }
        guard (1...largestSide).contains(width), (1...largestSide).contains(height) else {
            throw CompareError("\(png.path) is \(width) × \(height), at most \(largestSide) a side")
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw CompareError("\(png.path) is not an image")
        }
        return image
    }

    /// One moment as a reference holds it: the layers over the ink, a scene pixel a pixel. With `layers`, only those
    /// layers.
    static func render(file: URL, options: ShotOptions, layers: [Int]? = nil) throws -> Raster {
        let image = try Shot.withRenderer { renderer in
            try ShotRun(file: file, options: options, renderer: renderer)
                .render(at: options.seconds, still: options.still, layers: layers)
        }
        var raster = Raster(width: image.width, height: image.height)
        raster.rgb = image.opaque(over: Shot.ink)
        return raster
    }

    /// A reference written, and whether its picture is not the one it replaced (a new one is changed).
    public struct Recorded: Equatable {
        public var name: String
        public var changed: Bool
    }

    /// Draws every moment, then writes each as reference/<name>.png in the theme's folder, so a moment that fails to
    /// draw leaves the set as it was. Returns the names written.
    @discardableResult
    public static func record(theme: URL) throws -> [String] {
        try recordChanges(theme: theme).map(\.name)
    }

    /// `record`, saying for each reference whether its picture differs from the one it replaced.
    public static func recordChanges(theme: URL) throws -> [Recorded] {
        let file = try sceneFile(in: theme)
        let folder = theme.appendingPathComponent(folderName)
        let drawn = try moments(in: theme).map { ($0.name, try render($0, file: file)) }
        var written: [Recorded] = []
        for (name, raster) in drawn {
            let png = folder.appendingPathComponent("\(name).png")
            let before = try? load(png)
            try raster.write(png)
            written.append(Recorded(name: name, changed: before != raster))
        }
        return written
    }

    /// What `--record` says: each reference written, marked changed or unchanged, and where.
    public static func recordText(_ written: [Recorded], theme: URL) -> String {
        "reference: wrote " + written.map { "\($0.name).png (\($0.changed ? "changed" : "unchanged"))" }.joined(separator: ", ")
            + " in \(theme.appendingPathComponent(folderName).path)"
    }

    /// Draws every moment and judges it against its reference. With `out`, a moment that drifted leaves its render
    /// (<name>.now.png) and a heat map of the difference (<name>.diff.png, black where none, white at ΔE 20) there.
    public static func check(
        theme: URL, tolerance: PerceptualTolerance = .standard, out: URL? = nil
    ) throws -> [ReferenceResult] {
        let file = try sceneFile(in: theme)
        let folder = theme.appendingPathComponent(folderName)
        var results: [ReferenceResult] = []
        let moments = try moments(in: theme)
        // Every moment's layers are names in the doc, recorded or not.
        for moment in moments { _ = try layers(moment, of: file) }
        for moment in moments {
            let png = folder.appendingPathComponent("\(moment.name).png")
            guard FileManager.default.fileExists(atPath: png.path) else {
                results.append(ReferenceResult(name: moment.name, missing: true, difference: nil, passes: false))
                continue
            }
            var reference = try load(png)
            let rendered = try render(moment, file: file)
            var now = rendered
            // With a region, only that part of both is judged; frames of two sizes are judged whole, and differ.
            if (reference.width, reference.height) == (rendered.width, rendered.height),
                let part = try part(moment, of: file, width: rendered.width, height: rendered.height)
            {
                reference = reference.cropped(part)
                now = rendered.cropped(part)
            }
            let a = PerceptualImage(width: reference.width, height: reference.height, srgb: reference.rgb, channels: 3)
            let b = PerceptualImage(width: now.width, height: now.height, srgb: now.rgb, channels: 3)
            let difference = Perceptual.compare(a, b)
            let passes = difference.within(tolerance)
            if !passes, let out {
                try rendered.write(out.appendingPathComponent("\(moment.name).now.png"))
                if difference.mean.isFinite {
                    var heat = Raster(width: now.width, height: now.height)
                    for (i, e) in Perceptual.deltaE(a, b).enumerated() {
                        heat[i % now.width, i / now.width] = Colour.heat(Double(e))
                    }
                    try heat.write(out.appendingPathComponent("\(moment.name).diff.png"))
                }
            }
            results.append(ReferenceResult(name: moment.name, missing: false, difference: difference, passes: passes))
        }
        return results
    }
}
