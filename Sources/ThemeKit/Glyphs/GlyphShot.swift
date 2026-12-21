import CoreGraphics
import CozyCore
import Foundation
import SceneEngine

/// A glyph theme as the studio pictures it: drawn by the engine's own `GlyphScene`, two pixels a point as the app draws
/// it on a Retina screen, or one as it draws it on a screen of one (`ShotOptions.pixels`). A shot is the app's frame on one tick: a fresh scene asked once a tick from tick 0, as a
/// window's link asks it, with no signal until `signalsAt` and the options' signals from then on, so a clip the question
/// enters plays as it would. The world is seen at the clock `at` + (s − `seconds`) × `lapse`, as a format-1 shot's is
/// when there is no lapse, with the options' place, weather and Kp; its wind is the weather's and does not move, so
/// each waves field's running flow is the one an app whose wind stood still would have (ruling 6).
///
/// The theme is baked in memory for the ticks drawn (`GlyphBake.theme(loopTicks:)`): a loop's draw function runs only
/// for the frames those ticks show, and stills, parts and clips are whole. The frames the player steps over without
/// drawing need no cells. The window is drawn as the app draws it (`window`): its text's edge the app's when the
/// options give none, the theme baked once, in the density the window shows (R5), and drawn at the window's scale.
public enum GlyphShot {
    /// The scene's pixels a point, as `GlyphScene.pixelsPerPoint` gives a Retina screen.
    public static let scale = 2

    /// The pixels a point a shot is drawn at: the options' `pixels`, 1 or 2.
    static func pixels(_ options: ShotOptions) -> Int { options.pixels == 1 ? 1 : scale }

    /// The theme at the options' moment, two pixels a point, after `options.seconds` of the scene: the player is stepped
    /// from tick 0 with no signal and the options' signals arrive at `signalsAt` seconds, so a clip plays as it would.
    /// `values` are the theme's `cozy.value`s, baked in as `--value` gives them.
    public static func render(
        folder: URL, options: ShotOptions, signalsAt: Double = 0, values: [String: String] = [:], renderer: SceneRenderer
    ) throws -> RGBAImage {
        let tick = tick(of: options.seconds)
        let (theme, options, _) = try baked(folder: folder, options: options, values: values, loopTicks: tick...tick)
        return try shot(theme: theme, options: options, signalsAt: signalsAt, renderer: renderer).image
    }

    /// The frames of ticks `ticks`, stepped the same way.
    public static func frames(
        folder: URL, options: ShotOptions, signalsAt: Double = 0, values: [String: String] = [:], ticks: ClosedRange<Int>,
        renderer: SceneRenderer
    ) throws -> [RGBAImage] {
        let (theme, options, _) = try baked(folder: folder, options: options, values: values, loopTicks: ticks)
        return try frames(theme: theme, options: options, signalsAt: signalsAt, ticks: Array(ticks), renderer: renderer)
    }

    /// The frames of a glyph theme folder over `film` (`cozydev-theme shot --film`): the theme baked once for the
    /// film's whole span with its `values`, in the density the window shows, and one PNG a tick shown from one run, each
    /// the shot of its tick, handed to `write` as it is drawn so a film that fails partway leaves its first frames
    /// written (the error names the tick). The options' `seconds` is the film's `from`, so `--at` is the world at the
    /// film's first frame, as `clip` has it. Returns how many frames were written, what it says of how the window is
    /// drawn, and how many bakes it took.
    public static func film(
        folder: URL, options: ShotOptions, signalsAt: Double = 0, film: GlyphFilm, values: [String: String] = [:],
        write: (Int, Data) throws -> Void
    ) throws -> (frames: Int, said: String, bakes: Int) {
        var options = options
        options.seconds = film.from
        let (theme, windowed, bakes) = try baked(
            folder: folder, options: options, values: values, loopTicks: film.ticks)
        let frames = try filmed(theme: theme, options: windowed, signalsAt: signalsAt, film: film, write: write)
        return (frames, said(theme: theme, options: windowed), bakes)
    }

    /// The frames of a baked glyph file over `film` (`cozydev-theme shot <file>.scene.bin --film`), as `film(folder:)`
    /// films its folder: the window `window` gives from the forms the file holds, the form and density the folder's
    /// bake would draw it in read from the file (`file(_:options:)`), and one PNG a tick handed to `write`. A file
    /// carries its values as it was baked. Returns how many frames were written and what it says of how the window is
    /// drawn.
    public static func film(
        file: URL, options: ShotOptions, signalsAt: Double = 0, film: GlyphFilm, write: (Int, Data) throws -> Void
    ) throws -> (frames: Int, said: String) {
        var options = options
        options.seconds = film.from
        let (theme, windowed) = try Self.file(file, options: options)
        let frames = try filmed(theme: theme, options: windowed, signalsAt: signalsAt, film: film, write: write)
        return (frames, said(theme: theme, options: windowed))
    }

    /// The shot of a baked glyph file as a PNG, as `png(folder:)` shoots its folder, and what it says of how it is drawn.
    public static func png(file: URL, options: ShotOptions, signalsAt: Double = 0) throws -> (png: Data, said: String) {
        let (theme, options) = try Self.file(file, options: options)
        let (image, scene, _) = try Shot.withRenderer { renderer in
            try shot(theme: theme, options: options, signalsAt: signalsAt, renderer: renderer)
        }
        let png = try Shot.encode(
            try picture(image, text: options.text ? scene.textRim(at: options.at) : nil, options: options))
        return (png, said(theme: theme, options: options))
    }

    /// Whether `url` is a glyph file, told by its first bytes (`GlyphFile.isGlyphFile`), as the app tells one.
    public static func isGlyphFile(_ url: URL) -> Bool {
        PlainFile.head(url, count: GlyphFile.magic.count, followsLinks: true).map(GlyphFile.isGlyphFile) ?? false
    }

    /// The theme a baked glyph file holds for a picture of the window, with the options as the window has them. The
    /// window is `window`'s from the forms the file holds; the form drawn is the options' (refused, naming the file's,
    /// when it lacks it), else the one the window shows (the strip's in a strip, the screen's over a whole view, each
    /// when the file has it, else the form it has); the density is the one a bake for that window draws: a screen
    /// form over the whole view the one that covers it (`GlyphFit.cover`), any other the densest the form lists not
    /// over the window's desired scale (`GlyphFit.density`), each read from the file at that density
    /// (`GlyphFile.read`).
    static func file(_ url: URL, options: ShotOptions) throws -> (theme: GlyphTheme, options: ShotOptions) {
        let bytes = try PlainFile.read(url, limit: GlyphFile.fileLimit(of: url), followsLinks: true)
        let several = bytes.starts(with: GlyphFile.formsMagic)
        // A file of one form is read once at density 1, for its form and then as its first theme.
        let single = several ? nil : try GlyphFile.read(bytes, density: 1)
        let forms = try single.map { [$0.canvas.form] } ?? GlyphFile.forms(of: bytes)
        let windowed = window(options, forms: forms).options
        let strip = inStrip(windowed)
        let form: GlyphForm
        if let named = options.form {
            guard forms.contains(named) else {
                throw StudioError(
                    "\(url.lastPathComponent) has no \(named.rawValue) form; it has "
                        + forms.map(\.rawValue).joined(separator: " and "))
            }
            form = named
        } else {
            let order: [GlyphForm] = strip ? [.strip, .screen] : [.screen, .strip]
            form = order.first { forms.contains($0) } ?? forms[0]
        }
        let part = several ? try GlyphFile.part(bytes, form: form) : bytes
        let first = try single ?? GlyphFile.read(part, density: 1)
        let density = form == .screen && !strip
            ? GlyphFit.cover(
                width: Double(windowed.width), height: Double(windowed.height), canvas: first.canvas,
                pixelsPerPoint: Double(pixels(windowed))
            ).density
            : GlyphFit.density(
                desired: GlyphFit.desired(
                    width: Double(windowed.width), height: Double(windowed.height), textRight: windowed.textRight),
                of: first.canvas.densities)
        let theme = GlyphFile.same(density, 1) ? first : try GlyphFile.read(part, density: density)
        return (theme, windowed)
    }

    /// The one loop the film runs: the ticks `film` shows, from one run of a theme already baked for them, each
    /// encoded with the prose test over it when the options ask for text and written before the next is drawn.
    private static func filmed(
        theme: GlyphTheme, options: ShotOptions, signalsAt: Double, film: GlyphFilm, write: (Int, Data) throws -> Void
    ) throws -> Int {
        try Shot.withRenderer { renderer -> Int in
            let run = try GlyphShotRun(theme: theme, options: options, signalsAt: signalsAt)
            var written = 0
            for tick in film.shown {
                do {
                    let image = try run.draw(tick: tick, still: false, renderer: renderer)
                    let rim = options.text ? run.scene.textRim(at: options.at) : nil
                    try write(tick, try Shot.encode(try picture(image, text: rim, options: options)))
                } catch {
                    throw StudioError("film: tick \(tick) failed after \(written) frame\(written == 1 ? "" : "s") written: \(error)")
                }
                written += 1
            }
            return written
        }
    }

    /// Cuts a region out of an image: "canvas", "strip", "core" or "layer:<name>" (the box of that layer's cells; a cloud's is the canvas).
    public static func region(_ name: String, of image: RGBAImage, folder: URL, options: ShotOptions) throws -> RGBAImage {
        let tick = tick(of: options.seconds)
        let (theme, options, _) = try baked(folder: folder, options: options, loopTicks: tick...tick)
        return crop(image, to: try rect(name, theme: theme, options: options, tick: tick, scale: image.width / max(options.width, 1)))
    }

    /// The window as the app draws it: with no size given, where a theme of `forms` is shown
    /// (`GlyphMoments.defaultSize`: the whole screen for a theme with a screen form, else the panel, or as `--form`
    /// names), without text; with no size and a text edge given, the terminal's 960 × 600, the only window that edge
    /// belongs to; full without text, as the background, unless they give
    /// one; any other window with the text's edge the app gives a window of its size (`StudioRun.textRight`) when the
    /// options give none and do not say there is no text. And the scale that window asks for (`GlyphFit.desired`), at
    /// which a bake runs the density the window shows.
    public static func window(_ options: ShotOptions, forms: [GlyphForm]) -> (options: ShotOptions, wanted: Double) {
        var options = options
        // An edge given without a size asks for the terminal: the panel or the whole screen with it would be a strip
        // no window of the app has (code review, 2026-12-21).
        if !options.sized, options.textRight == nil,
            let shape = ShotOptions.shapes.first(where: {
                $0.name == GlyphMoments.defaultSize(forms: forms, form: options.form)
            })
        {
            (options.width, options.height, options.shape) = (shape.width, shape.height, shape.name)
            if options.textRight == nil { options.noText = true }
        }
        if options.shape == "full", options.textRight == nil { options.noText = true }
        if options.textRight == nil, !options.noText {
            options.textRight = StudioRun.textRight(
                width: options.width, height: options.height, given: nil, glyphs: true)
        }
        let wanted = GlyphFit.desired(
            width: Double(options.width), height: Double(options.height), textRight: options.textRight)
        return (options, wanted)
    }

    /// The theme baked for a picture of the window (`window`) in the form it draws and the density that form's view
    /// wants (`bake`), with the options as the window has them.
    static func baked(
        folder: URL, options: ShotOptions, values: [String: String] = [:], loopTicks: ClosedRange<Int>
    ) throws -> (theme: GlyphTheme, options: ShotOptions, bakes: Int) {
        var windowed = options
        let made = try bake(
            folder: folder, values: values, loopTicks: loopTicks, form: options.form,
            unsized: !options.sized && options.form == nil, pixels: pixels(options)
        ) { forms in
            windowed = window(options, forms: forms).options
            return (windowed.width, windowed.height, windowed.textRight, inStrip(windowed))
        }
        return (made.theme, windowed, made.bakes)
    }

    /// A window as a bake needs it: its size in points, the text's edge (nil for none) and whether it is a strip.
    typealias Window = (width: Int, height: Int, textRight: Double?, inStrip: Bool)

    /// The theme baked for the window `window` gives from the forms the theme declares, with the forms. A window
    /// known before the bake (a size given, or a form named) is baked as `bake` bakes it. One that is `unsized` is
    /// where the theme is shown, which its forms say, so the one run that is drawn says them: it tries the screen
    /// form at density 1, as over the whole screen without text, and for a theme of the strip alone the strip at the
    /// panel's desired scale (a form the theme lacks is refused before any cell is made); each is then the run its
    /// window's own bake would make.
    static func bake(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>, form: GlyphForm?, unsized: Bool,
        pixels: Int, window: ([GlyphForm]) throws -> Window
    ) throws -> (theme: GlyphTheme, map: SourceMap, bakes: Int, forms: [GlyphForm]) {
        guard unsized else {
            let w = try window([])
            return try bake(
                folder: folder, values: values, loopTicks: loopTicks, form: form, width: w.width, height: w.height,
                textRight: w.textRight, inStrip: w.inStrip, pixels: pixels)
        }
        let panel = ShotOptions.shapes.first { $0.name == "panel" }!
        let panelWanted = GlyphFit.desired(width: Double(panel.width), height: Double(panel.height), textRight: nil)
        let made = try GlyphBake.declaring(
            folder: folder, values: values, loopTicks: loopTicks, wanted: panelWanted, screenWanted: 1, form: form,
            order: [.screen, .strip])
        let w = try window(made.forms)
        let built = made.theme.canvas.form
        if built == .strip, w.inStrip,
            GlyphFile.same(GlyphFit.desired(width: Double(w.width), height: Double(w.height), textRight: w.textRight), panelWanted)
        {
            return (made.theme, made.map, 1, made.forms)
        }
        if built == .screen, !w.inStrip {
            let covered = try covering(
                made: (made.theme, made.map), folder: folder, values: values, loopTicks: loopTicks, width: w.width,
                height: w.height, pixels: pixels)
            return (covered.theme, covered.map, covered.bakes, made.forms)
        }
        // A window the first run does not show (one its own sizes or text gave otherwise): baked for it.
        let again = try bake(
            folder: folder, values: values, loopTicks: loopTicks, form: form, width: w.width, height: w.height,
            textRight: w.textRight, inStrip: w.inStrip, pixels: pixels)
        return (again.theme, again.map, again.bakes + 1, again.forms)
    }

    /// The theme baked for a view of `width` × `height` points with the text to `textRight` (nil for none), in a
    /// strip or over the whole view (`inStrip`), on a screen of `pixels` a point, with the source rows its layers and
    /// fields were made on and the forms the theme declares. The form is `form`, refused naming the forms the theme
    /// has when it lacks it; without one, the form the view shows: a view in a strip the strip's and any other the
    /// screen's, each when the theme has it, else the form it has. A strip is baked at the view's desired scale
    /// (`GlyphFit.desired`), as before; a screen form over the whole view at the density it covers the view in
    /// (`GlyphFit.cover`), which its canvas says, so a second bake is made when that is not the first's; `bakes` says
    /// how many. Over the whole view the screen form is tried at density 1, the one it covers most views in, and the
    /// strip at its desired scale, in the one bake (a form the theme lacks is refused before any cell is made), so
    /// each is mostly baked once.
    static func bake(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>, form: GlyphForm?, width: Int,
        height: Int, textRight: Double?, inStrip: Bool, pixels: Int
    ) throws -> (theme: GlyphTheme, map: SourceMap, bakes: Int, forms: [GlyphForm]) {
        let desired = GlyphFit.desired(width: Double(width), height: Double(height), textRight: textRight)
        let order: [GlyphForm] = form.map { [$0] } ?? (inStrip ? [.strip, .screen] : [.screen, .strip])
        let made = try GlyphBake.declaring(
            folder: folder, values: values, loopTicks: loopTicks, wanted: desired, screenWanted: inStrip ? nil : 1,
            form: form, order: order)
        guard made.theme.canvas.form == .screen, !inStrip else { return (made.theme, made.map, 1, made.forms) }
        let covered = try covering(
            made: (made.theme, made.map), folder: folder, values: values, loopTicks: loopTicks, width: width,
            height: height, pixels: pixels)
        return (covered.theme, covered.map, covered.bakes, made.forms)
    }

    /// A screen form's theme over the whole view of `width` × `height`: `made` when it shows the density that covers
    /// the view (`GlyphFit.cover`), else baked again at that density.
    private static func covering(
        made: (theme: GlyphTheme, map: SourceMap), folder: URL, values: [String: String],
        loopTicks: ClosedRange<Int>, width: Int, height: Int, pixels: Int
    ) throws -> (theme: GlyphTheme, map: SourceMap, bakes: Int) {
        let covers = GlyphFit.cover(
            width: Double(width), height: Double(height), canvas: made.theme.canvas, pixelsPerPoint: Double(pixels)
        ).density
        guard !GlyphFile.same(covers, made.theme.density) else { return (made.theme, made.map, 1) }
        let again = try GlyphBake.mapped(
            folder: folder, values: values, loopTicks: loopTicks, wanted: covers, form: .screen)
        return (again.theme, again.map, 2)
    }

    /// Whether the window is drawn as a terminal's or the panel's, in a strip right of its text: one with text (given
    /// or the app's), and the panel's size; any other window without text is a surface the scene has to itself.
    static func inStrip(_ options: ShotOptions) -> Bool {
        inStrip(width: options.width, height: options.height, text: !options.noText)
    }

    /// Whether a window `width` × `height` that has `text` or not is drawn in a strip: with text, or at the panel's size.
    static func inStrip(width: Int, height: Int, text: Bool) -> Bool {
        let panel = ShotOptions.shapes.first { $0.name == "panel" }
        return text || (width == panel?.width && height == panel?.height)
    }

    /// The region a picture is cut to: the one `given`, else the core, or the focus for a screen form drawn without
    /// text, which has no core.
    static func region(_ given: String?, theme: GlyphTheme, options: ShotOptions) -> String {
        given ?? (theme.canvas.form == .screen && !inStrip(options) ? "focus" : "core")
    }

    /// What a picture of the theme in the window says of how it is drawn: "the strip form, scale 1.5, density 1.5,
    /// the text to 1000 pt" (or "no text").
    static func said(theme: GlyphTheme, options: ShotOptions) -> String {
        let fit = grid(theme: theme, options: options, scale: pixels(options)).fit
        // Three decimals at most: a scale of 4/3 is said 1.333.
        func number(_ x: Double) -> String { GlyphFile.word((x * 1000).rounded() / 1000) }
        return "the \(theme.canvas.form.rawValue) form, scale \(number(fit.scale)), density \(number(theme.density)), "
            + (options.textRight.map { "the text to \(number($0)) pt" } ?? "no text")
    }

    // MARK: Inside the studio

    /// The tick a scene time lands on: its seconds times 24, rounded down, as the scene's own clock counts it.
    /// Seconds are held under a billion (or not a number taken as one), far past every limit a caller holds and well
    /// inside an Int, so a caller's guard refuses them rather than the conversion trapping.
    static func tick(of seconds: Double) -> Int {
        let bounded = seconds.isNaN ? 1e9 : min(max(0, seconds), 1e9)
        return Int((bounded * Double(FrameSchedule.ticksPerSecond) + 1e-9).rounded(.down))
    }

    /// The shot of a theme already baked, with the scene that drew it and the view it drew, for what it says it shows.
    static func shot(theme: GlyphTheme, options: ShotOptions, signalsAt: Double, renderer: SceneRenderer) throws
        -> (image: RGBAImage, scene: GlyphScene, view: Int)
    {
        let run = try GlyphShotRun(theme: theme, options: options, signalsAt: signalsAt)
        let image = try run.draw(tick: tick(of: options.seconds), still: options.still, renderer: renderer)
        return (image, run.scene, GlyphShotRun.view)
    }

    /// The frames of `ticks`, in rising order, from one run.
    static func frames(
        theme: GlyphTheme, options: ShotOptions, signalsAt: Double, ticks: [Int], renderer: SceneRenderer
    ) throws -> [RGBAImage] {
        let run = try GlyphShotRun(theme: theme, options: options, signalsAt: signalsAt)
        return try ticks.sorted().map { try run.draw(tick: $0, still: false, renderer: renderer) }
    }

    /// The shot as a PNG, with the prose test over it when the options ask for text: the theme baked first, then drawn
    /// under the renderer's hold; and what it says of how it is drawn (`said`).
    public static func png(folder: URL, options: ShotOptions, signalsAt: Double = 0, values: [String: String] = [:]) throws
        -> (png: Data, said: String)
    {
        let tick = tick(of: options.seconds)
        let (theme, options, _) = try baked(folder: folder, options: options, values: values, loopTicks: tick...tick)
        let (image, scene, _) = try Shot.withRenderer { renderer in
            try shot(theme: theme, options: options, signalsAt: signalsAt, renderer: renderer)
        }
        let png = try Shot.encode(
            try picture(image, text: options.text ? scene.textRim(at: options.at) : nil, options: options))
        return (png, said(theme: theme, options: options))
    }

    /// The image as an opaque picture, its alpha left out as the window's layer leaves it, with the prose test over it
    /// at the rim `text` gives.
    static func picture(_ image: RGBAImage, text rim: Double?, options: ShotOptions) throws -> CGImage {
        let flat = raster(image).cgImage()
        guard let rim else { return flat }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw ShotError("no \(image.width) × \(image.height) image") }
        context.interpolationQuality = .none
        context.draw(flat, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        TextOverlay.draw(into: context, width: Double(options.width), height: Double(options.height), rim: rim)
        guard let made = context.makeImage() else { throw ShotError("no \(image.width) × \(image.height) image") }
        return made
    }

    /// The image's colours without its alpha.
    static func raster(_ image: RGBAImage) -> Raster {
        var out = Raster(width: image.width, height: image.height)
        for i in 0..<(image.width * image.height) {
            out.rgb[3 * i] = image.pixels[4 * i]
            out.rgb[3 * i + 1] = image.pixels[4 * i + 1]
            out.rgb[3 * i + 2] = image.pixels[4 * i + 2]
        }
        return out
    }

    // MARK: Regions

    /// The names a region is given by, as a refusal lists them.
    static let regionNames =
        "canvas, strip, core, focus, window, layer:<name> or a box <x>,<y>,<w>,<h> in the window's pixels (two a point)"
    /// The focus region's size in the theme's points.
    static let focusBox = (width: 480.0, height: 320.0)

    /// A region's box in the image's pixels (`scale` a point), clipped to the image. The strip is every column the scene
    /// draws (its area and the fade), the whole height; the canvas is the canvas's cells where the grid lays them; the
    /// core is 240 × 600 of the theme's points (its scale times that on the screen) at the window's right edge, by the
    /// canvas's anchor, whatever the canvas's own size (a screen form's in a strip round its focus's height); a screen
    /// form drawn without text has neither strip nor core, and they are refused naming focus and canvas. The focus is a
    /// screen form's 480 × 320 of the theme's points centred on its focus and held inside the view, and a strip form
    /// has none. A layer's box is that of its cells (a free layer's of its marks), each at its place in the whole canvas (its tile's origin added), over every frame of a still, parts or
    /// clip, and over the frame a loop shows on `tick`; a tone layer's is that of its tone cells, each its step's
    /// square of the theme's tone cells. The window is the whole frame, and a box `<x>,<y>,<w>,<h>` is of the window's
    /// pixels, as the zoom counts them, clipped to the frame. A glyph theme has no engine man and no places: its man is
    /// its own layer.
    static func rect(_ name: String, theme: GlyphTheme, options: ShotOptions, tick: Int, scale: Int) throws -> PixelRect {
        let frameWidth = options.width * scale, frameHeight = options.height * scale
        if name == "window" { return PixelRect(x: 0, y: 0, w: frameWidth, h: frameHeight) }
        if case .box(let x, let y, let w, let h)? = Studio.region(name) {
            let box = PixelRect(x: x, y: y, w: w, h: h).clipped(frameWidth, frameHeight)
            guard !box.isEmpty else {
                throw StudioError(
                    "the box \(Printable.quoted(name)) lies outside the frame, which is \(frameWidth) × \(frameHeight) "
                        + "pixels (two a point)")
            }
            return box
        }
        if name == "man" || name.hasPrefix("place:") {
            let names = theme.layers.map(\.name)
            throw StudioError(
                "a glyph theme has no \(name == "man" ? "engine man" : "places"): its man is the theme's own layer "
                    + "(layer:<name>), and it has no places; its layers are "
                    + (names.isEmpty ? "none" : names.map(Printable.name).joined(separator: ", ")))
        }
        let screen = theme.canvas.form == .screen
        if (name == "core" || name == "strip"), screen, !inStrip(options) {
            throw StudioError(
                "\(name) is a terminal's region: a screen form drawn without text has no strip or core; "
                    + "give focus (480 × 320 pt round where the eye rests) or canvas")
        }
        if name == "focus", !screen {
            throw StudioError("focus is a screen form's region: the strip form has no focus; give core, strip or canvas")
        }
        let grid = Self.grid(theme: theme, options: options, scale: scale)
        guard grid.columns > 0, grid.rows > 0 else {
            throw StudioError("the window has no strip: the text reaches its right edge, so no region has a cell")
        }
        let canvasX = grid.left + Double(grid.canvasColumn) * grid.cellWidth
        let canvasY = grid.top + Double(grid.canvasRow) * grid.cellHeight
        let canvasW = Double(theme.canvas.columns(at: grid.fit.density)) * grid.cellWidth
        let canvasH = Double(theme.canvas.rows(at: grid.fit.density)) * grid.cellHeight
        var box: (x: Double, y: Double, w: Double, h: Double)
        switch name {
        case "strip":
            box = (grid.left, 0, grid.width - grid.left, grid.height)
        case "canvas":
            box = (canvasX, canvasY, canvasW, canvasH)
        case "core" where screen:
            // A screen form in a strip: the core at the window's right edge, round the focus's height.
            let (w, h) = GlyphGrid.core
            let y = (grid.focus?.y ?? 0) / grid.fit.scale - h / 2
            box = (grid.width - w, min(max(y, 0), max(grid.height - h, 0)), w, h)
        case "core":
            let (w, h) = GlyphGrid.core
            let y: Double
            switch theme.canvas.anchor {
            case .top: y = canvasY
            case .bottom: y = canvasY + canvasH - h
            case .middle: y = canvasY + (canvasH - h) / 2
            }
            box = (canvasX + canvasW - w, y, w, h)
        case "focus":
            guard let focus = grid.focus else { throw StudioError("focus: the window draws no cell, so it has no focus") }
            // The focus is in the view's points; the box in the theme's, held inside the view where it fits.
            let (w, h) = Self.focusBox
            let x = focus.x / grid.fit.scale - w / 2, y = focus.y / grid.fit.scale - h / 2
            box = (min(max(x, 0), max(grid.width - w, 0)), min(max(y, 0), max(grid.height - h, 0)), w, h)
        default:
            guard name.hasPrefix("layer:"), !name.dropFirst(6).isEmpty else {
                throw StudioError("\(Printable.quoted(name)) is no region: give \(regionNames)")
            }
            let wanted = String(name.dropFirst(6))
            guard let layer = theme.layers.first(where: { $0.name == wanted }) else {
                let names = theme.layers.map(\.name)
                throw StudioError(
                    "the theme has no layer \(Printable.name(wanted)); its layers are "
                        + (names.isEmpty ? "none" : names.map(Printable.name).joined(separator: ", ")))
            }
            if layer.cloud != nil {
                // A cloud's points move with its camera: its box is the canvas's.
                box = (canvasX, canvasY, canvasW, canvasH)
                break
            }
            let frames = layer.kind == .loop
                ? [GlyphPlayer.loopFrame(of: layer, tick: tick)].filter(layer.frames.indices.contains)
                : Array(layer.frames.indices)
            if let tone = layer.tone {
                // Tone cells of the drawn density, `step` of them a side, counted from the canvas's corner.
                let size = theme.canvas.toneCell ?? theme.canvas.cell
                let side = (w: Double(size.width) / grid.fit.density, h: Double(size.height) / grid.fit.density)
                var low = (column: Int.max, row: Int.max), high = (column: Int.min, row: Int.min)
                for index in frames where layer.frames.indices.contains(index) {
                    let f = layer.frames[index]
                    let held = layer.cells.count / GlyphToneCell.recordBytes
                    for i in max(f.first, 0)..<max(min(f.first + f.puts, held), max(f.first, 0)) {
                        let c = GlyphToneCell.at(i, in: layer.cells)
                        low = (min(low.column, c.column), min(low.row, c.row))
                        high = (max(high.column, c.column), max(high.row, c.row))
                    }
                }
                guard low.column <= high.column else {
                    throw StudioError(
                        "\(Printable.name(wanted)) has no tone cells"
                            + (layer.kind == .loop ? " in the frame tick \(tick) shows" : ""))
                }
                let step = Double(tone.step)
                box = (
                    canvasX + Double(low.column) * step * side.w, canvasY + Double(low.row) * step * side.h,
                    Double(high.column - low.column + 1) * step * side.w,
                    Double(high.row - low.row + 1) * step * side.h)
                break
            }
            if layer.free {
                // Its marks' own boxes, each its size across about its centre.
                var low = (x: Double.infinity, y: Double.infinity), high = (x: -Double.infinity, y: -Double.infinity)
                for index in frames {
                    let frame = layer.frames[index]
                    for i in frame.first..<(frame.first + frame.cells) {
                        let mark = GlyphFreeMark.at(i, in: layer.cells, form: theme.canvas.form)
                        let x = canvasX + canvasW - mark.fromRight, y = canvasY + mark.y
                        // The shader's quad without its pixel and a half: half the size along the mark's own axes, a
                        // soft dot's softness beyond it, turned with the mark.
                        let soft = mark.mark == .dot ? Double(max(mark.weight - 3, 0)) / 4 * mark.size / 2 : 0
                        let reach = mark.size / 2 + soft / 2
                        let half = reach * (abs(cos(mark.angle)) + abs(sin(mark.angle)))
                        low = (min(low.x, x - half), min(low.y, y - half))
                        high = (max(high.x, x + half), max(high.y, y + half))
                    }
                }
                guard low.x <= high.x else {
                    throw StudioError(
                        "\(Printable.name(wanted)) has no marks" + (layer.kind == .loop ? " in the frame tick \(tick) shows" : ""))
                }
                box = (low.x, low.y, high.x - low.x, high.y - low.y)
                break
            }
            var low = (column: Int.max, row: Int.max), high = (column: Int.min, row: Int.min)
            for index in frames {
                for c in GlyphCheck.placed(layer, frame: index, columns: theme.columns, rows: theme.rows) {
                    low = (min(low.column, c.column), min(low.row, c.row))
                    high = (max(high.column, c.column), max(high.row, c.row))
                }
            }
            guard low.column <= high.column else {
                throw StudioError(
                    "\(Printable.name(wanted)) has no cells" + (layer.kind == .loop ? " in the frame tick \(tick) shows" : ""))
            }
            box = (
                canvasX + Double(low.column) * grid.cellWidth, canvasY + Double(low.row) * grid.cellHeight,
                Double(high.column - low.column + 1) * grid.cellWidth,
                Double(high.row - low.row + 1) * grid.cellHeight)
        }
        // The box is in the theme's points: the image's pixels a theme point.
        let k = Double(scale) * grid.fit.scale
        let rect = PixelRect(
            x: Int((box.x * k).rounded()), y: Int((box.y * k).rounded()), w: Int((box.w * k).rounded()),
            h: Int((box.h * k).rounded())
        ).clipped(options.width * scale, options.height * scale)
        guard !rect.isEmpty else { throw StudioError("\(Printable.quoted(name)) lies outside the window") }
        return rect
    }

    /// A map's boxes, and what has none on its tick, each with why.
    struct Mapped { var boxes: [(name: String, box: PixelRect)], unboxed: [String] }

    /// The map of `tick`: `layerBoxes`, and the stack's entries that got no box.
    static func mapped(theme: GlyphTheme, options: ShotOptions, tick: Int) throws -> Mapped {
        let boxes = try layerBoxes(theme: theme, options: options, tick: tick)
        let boxed = Set(boxes.map(\.name))
        let unboxed = theme.stack.compactMap { entry -> String? in
            switch entry {
            case .field(let name, _, _, _): return "\(Printable.name(name)) (a field: it has no box)"
            case .layer(let layer) where !boxed.contains(layer.name):
                return "\(Printable.name(layer.name)) (draws nothing in the window on this tick)"
            case .layer: return nil
            }
        }
        return Mapped(boxes: boxes, unboxed: unboxed)
    }

    /// Each layer's own box on `tick`, front to back as the stack has them, in the window's pixels (two a point), as
    /// the region `layer:<name>` counts it: a cloud's is the canvas's. A layer that draws nothing on that tick, or
    /// only outside the window, has no box and is left out.
    static func layerBoxes(theme: GlyphTheme, options: ShotOptions, tick: Int) throws -> [(name: String, box: PixelRect)] {
        var boxes: [(name: String, box: PixelRect)] = []
        for layer in theme.layers {
            do {
                boxes.append((layer.name, try rect("layer:\(layer.name)", theme: theme, options: options, tick: tick, scale: scale)))
            } catch is StudioError {
                continue
            }
        }
        return boxes
    }

    /// The window's grid as the scene lays it in an image of `scale` pixels a point: at the window's fit, in the one
    /// density the scene holds, the theme's.
    static func grid(theme: GlyphTheme, options: ShotOptions, scale: Int) -> GlyphGrid {
        GlyphGrid(
            width: options.width, height: options.height, textRight: options.textRight, inStrip: inStrip(options),
            canvas: theme.canvas, pixelsPerPoint: Double(scale), drawn: theme.density)
    }

    /// The part of the image inside `rect`.
    static func crop(_ image: RGBAImage, to rect: PixelRect) -> RGBAImage {
        let r = rect.clipped(image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: r.w * r.h * 4)
        for y in 0..<r.h {
            let from = 4 * ((r.y + y) * image.width + r.x), to = 4 * y * r.w
            pixels.replaceSubrange(to..<(to + 4 * r.w), with: image.pixels[from..<(from + 4 * r.w)])
        }
        return RGBAImage(width: r.w, height: r.h, pixels: pixels)
    }
}

/// One glyph scene stepped tick by tick from 0 for a shot's options, drawn at the ticks asked, in rising order. It is
/// the app's order on each tick: the view's `revision` (which steps the player), then on a drawn tick the frame.
final class GlyphShotRun {
    /// The view the run draws: the scene keeps a player for each.
    static let view = 1

    let scene: GlyphScene
    let options: ShotOptions
    private let signals: SceneSignals
    private let signalsAt: Double
    /// The next tick the scene is asked for.
    private var next = 0
    private var prepared = false
    /// The day of the frame last made, at which a lapsed run stamps its given weather (`frame`).
    private final class Day { var date: Date; init(_ date: Date) { self.date = date } }
    private let day: Day

    init(theme: GlyphTheme, options: ShotOptions, signalsAt: Double) throws {
        self.options = options
        self.signalsAt = signalsAt
        // The world's moment of second 0 and of the signals' arrival, on the shot's clock as `frame` runs it.
        let start = options.at.addingTimeInterval(-options.seconds * options.lapse)
        day = Day(start)
        var inputs = WorldInputs()
        inputs.place = options.place
        inputs.weather = options.weather
        inputs.weatherAt = options.weather.map { _ in start }
        inputs.kp = options.kp
        inputs.satellites = options.iss ? ShotOptions.satelliteElements : [:]
        inputs.lastRainAt = options.rainedMinutes.map { options.at.addingTimeInterval(-60 * $0) }
        let world = inputs
        if options.lapse == 1 {
            scene = GlyphScene(theme: theme, world: { world })
        } else {
            // A lapsed run passes six of the world's hours, past which a weather report goes stale, in seconds: the
            // weather it was given is stamped at each frame's day, as a moment's is, so it holds the whole run.
            let day = day
            scene = GlyphScene(theme: theme, world: {
                var lapsed = world
                if lapsed.weather != nil { lapsed.weatherAt = day.date }
                return lapsed
            })
        }
        do {
            signals = try SceneSignals.parse(options.signals, now: start.addingTimeInterval(signalsAt * options.lapse))
        } catch let error as SceneSignalsError {
            throw ShotOptionsError("--signals: no signal called \(error.word)")
        }
    }

    /// The frame of `tick`: the world at its moment on the shot's clock, `at` + (s − `seconds`) × `lapse`, and the
    /// signals once they have arrived. Without a lapse the product is by 1, which leaves the difference exactly as it
    /// was, so every date is today's to the bit.
    func frame(_ tick: Int, still: Bool = false) -> SceneFrame {
        let s = Double(tick) / Double(FrameSchedule.ticksPerSecond)
        let date = options.at.addingTimeInterval((s - options.seconds) * options.lapse)
        day.date = date
        return SceneFrame(
            width: options.width, height: options.height, time: s,
            date: date,
            still: still, light: options.light, view: Self.view,
            signals: s + 1e-9 >= signalsAt ? signals : SceneSignals(), coarse: options.coarse,
            textRight: options.textRight, inStrip: GlyphShot.inStrip(options))
    }

    /// The scene asked for every tick before `tick` not yet asked, then `tick` drawn at the options' pixels a point. A
    /// tick already passed is refused: the run only goes forward.
    func draw(tick: Int, still: Bool, renderer: SceneRenderer) throws -> RGBAImage {
        guard tick >= next else { throw StudioError("tick \(tick) is behind the run, which is at tick \(next)") }
        if !prepared {
            try scene.prepare(renderer)
            prepared = true
        }
        while next < tick {
            _ = scene.revision(layer: 0, frame: frame(next))
            next += 1
        }
        let shown = frame(tick, still: still)
        _ = scene.revision(layer: 0, frame: shown)
        next = tick + 1
        return try OffscreenRender.render(
            glyphs: scene, frame: shown, scale: GlyphShot.pixels(options), renderer: renderer)
    }
}

/// A film as `clip` counts one: `--film --from <s> --to <s>` in the scene's seconds, `to` not before `from`, and
/// `--every <ticks>` between two frames shown (24 ticks a second), 1 when not given. `--at` is the world at `from`.
public struct GlyphFilm: Equatable, Sendable {
    /// The most frames a film shows, an hour at 24 frames a second.
    public static let longest = 24 * 3600

    public var from: Double
    public var to: Double
    public var every: Int

    public init(from: Double, to: Double, every: Int = 1) {
        self.from = from
        self.to = to
        self.every = max(every, 1)
    }

    /// The scene ticks the seconds fall on.
    public var ticks: ClosedRange<Int> {
        let first = GlyphShot.tick(of: from)
        return first...max(first, GlyphShot.tick(of: to))
    }

    /// The ticks shown, rising: the first, then every `every` up to the last.
    public var shown: [Int] { Array(stride(from: ticks.lowerBound, through: ticks.upperBound, by: every)) }

    /// Takes `--film`, `--from`, `--to` and `--every` and their values out of `arguments`, leaving the rest; nil when
    /// there is no `--film`. Throws, naming the flag, for a value it cannot read, for `--every`, `--from` or `--to`
    /// without `--film`, for the old `--film <from>:<to>` and for `--time`, which the film's `--from` replaces.
    public static func take(from arguments: inout [String]) throws -> GlyphFilm? {
        func value(_ flag: String) throws -> String? {
            guard let at = arguments.firstIndex(of: flag) else { return nil }
            guard at + 1 < arguments.count, !arguments[at + 1].hasPrefix("--") else { throw ShotOptionsError("\(flag) needs a value") }
            let value = arguments[at + 1]
            arguments.removeSubrange(at...(at + 1))
            return value
        }
        guard let film = arguments.firstIndex(of: "--film") else {
            for flag in ["--every", "--from", "--to"] where arguments.contains(flag) { throw ShotOptionsError("\(flag) needs --film") }
            return nil
        }
        if film + 1 < arguments.count, !arguments[film + 1].hasPrefix("--") {
            throw ShotOptionsError("--film takes no value now: give `--film --from <s> --to <s>`")
        }
        arguments.remove(at: film)
        if arguments.contains("--time") { throw ShotOptionsError("--time with --film: the film's --from is its time") }
        func seconds(_ flag: String) throws -> Double {
            guard let text = try value(flag) else { throw ShotOptionsError("--film needs \(flag) <s>: give `--film --from <s> --to <s>`") }
            guard let number = Double(text), number.isFinite, number >= 0 else {
                throw ShotOptionsError("\(flag): \(text) is not seconds from 0")
            }
            return number
        }
        let from = try seconds("--from"), to = try seconds("--to")
        guard to >= from else { throw ShotOptionsError("--to \(to) is before --from \(from)") }
        var every = 1
        if let stepText = try value("--every") {
            guard let step = Int(stepText), step >= 1 else { throw ShotOptionsError("--every: \(stepText) is not ticks from 1") }
            every = step
        }
        let result = GlyphFilm(from: from, to: to, every: every)
        // Counted before the ticks are listed, so a film of a vast span is refused without being laid out.
        let span = result.ticks
        guard (span.upperBound - span.lowerBound) / every + 1 <= longest else {
            throw ShotOptionsError("--film: \(from) to \(to) s shows over \(longest) frames")
        }
        return result
    }
}
