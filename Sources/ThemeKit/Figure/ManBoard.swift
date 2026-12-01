import CoreGraphics
import CozyCore
import Foundation

/// The board: one self-contained page that draws every pose, moment and draft of the man, the klump, and the small
/// things (the small klump and the mushrooms, each mushroom in the four cap colours), moving, at 2 px/pt (each sheet
/// pixel 2 × 2 CSS px, 4 × 4 device px on a Retina screen), in dawn, day, dusk and night. The looks are chosen
/// from it. The frames are the bake's own (`ManBake.manFrame`, `ManBake.klumpFrame`, `ManBake.thingFrames`, the faces'
/// `ManBake.faceSprite`), not a redrawing, so the page shows what the app would draw. Last come the cap's effects
/// (`CapEffects`) on him standing: the rain's drops, the shooting star, the aurora and the comet.
public enum ManBoard {
    public enum Failure: Error, Equatable {
        /// The theme's scene has no sky layer with stops to take the colours behind him from.
        case noSky(String)
    }

    /// The four times of day as a sun elevation and azimuth (`ManPalette` takes a rising sun below azimuth 180 for
    /// dawn, a setting one for dusk), in the order the page lists them.
    static let times: [(name: String, elevation: Double, azimuth: Double)] = [
        ("dawn", 0, 90), ("day", 45, 180), ("dusk", 0, 270), ("night", -30, 0),
    ]

    /// The faces the page's picker offers.
    static let pickerFaces: [ManFace] = [.rest, .asking, .done, .sleep]

    /// A klump frame lasts this long when nothing says otherwise, seconds; a thing's frame and a drafted face's too.
    static let klumpHold = 0.5

    /// A frame of a drafted pose that `ManPose` does not have yet lasts this long, seconds.
    static let draftHold = 0.8

    /// Writes `index.html` into `folder`, making it if it is missing. The sky behind him is taken from the sky layer
    /// of the scene file of the theme folder `theme`, named by its manifest.
    public static func write(
        to folder: URL, theme: URL,
        drafts: [String: [String: [FigurePose]]] = ManFigure.drafts,
        klumpDrafts: [String: [String: [FigurePose]]] = ManFigure.klumpDrafts,
        thingDrafts: [String: [String: ThingFigure.Drawing]] = ThingFigure.drafts,
        faceDrafts: [String: [String: ManFigure.FaceDrawing]] = ManFigure.faceDrafts
    ) throws {
        let skies = try skyColors(scene: try Bake.sceneFile(in: theme))
        let page = try html(
            skies: skies, drafts: drafts, klumpDrafts: klumpDrafts, thingDrafts: thingDrafts, faceDrafts: faceDrafts)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(page.utf8).write(to: folder.appendingPathComponent("index.html"), options: .atomic)
    }

    // MARK: One pose as a picture

    /// A pose's frames as the bake draws them (`ManBake.drawn(pose:)`), in day colours on a pale sky, each pixel
    /// `sheetScale` square, in rows of the frames that fit a picture's side, every cell the size of the largest so
    /// that his feet keep one place. Nil for a name that is no pose of his or one the board has no frames for.
    static func sheet(pose name: String) throws -> Raster? {
        guard ManFigure.poses[name] != nil else { return nil }
        let view = try ManBake.manView()
        let frames = try ManBake.drawn(pose: name).enumerated().map { i, pose in
            try ManBake.manFrame(pose, name: name, index: i, face: ManFigure.faceAnchor(in: pose), view: view)
        }
        guard !frames.isEmpty else { return nil }
        let left = frames.map(\.origin.x).min()!, top = frames.map(\.origin.y).min()!
        let width = frames.map { $0.origin.x + $0.sprite.width }.max()! - left
        let height = frames.map { $0.origin.y + $0.sprite.height }.max()! - top
        let gap = 4, cellW = width * sheetScale + gap, cellH = height * sheetScale + gap
        let across = max(1, min(frames.count, 1800 / cellW))
        let down = (frames.count + across - 1) / across
        var raster = Raster(width: across * cellW, height: down * cellH, fill: SIMD3(226, 232, 240))
        let palette = ManPalette.man(elevation: 45, azimuth: 180)
        for (n, frame) in frames.enumerated() {
            let x0 = (n % across) * cellW + (frame.origin.x - left) * sheetScale
            let y0 = (n / across) * cellH + (frame.origin.y - top) * sheetScale
            for y in 0..<frame.sprite.height {
                for x in 0..<frame.sprite.width {
                    let index = Int(frame.sprite.pixels[y * frame.sprite.width + x])
                    guard index != 0, palette.indices.contains(index) else { continue }
                    let c = palette[index]
                    let colour = SIMD3(Double(c >> 24 & 255), Double(c >> 16 & 255), Double(c >> 8 & 255))
                    let alpha = Double(c & 255) / 255
                    for dy in 0..<sheetScale {
                        for dx in 0..<sheetScale {
                            let at = (x0 + x * sheetScale + dx, y0 + y * sheetScale + dy)
                            raster[at.0, at.1] = raster[at.0, at.1] * (1 - alpha) + colour * alpha
                        }
                    }
                }
            }
        }
        return raster
    }

    /// How many pixels a sheet pixel is on a pose's picture.
    static let sheetScale = 4

    // MARK: The sky

    /// The colour behind him at each time: the sky layer's stops, interpolated at the time's sun elevation, taking
    /// each stop's `horizon` colour since he stands on the ground at the horizon's foot. The stops are blended
    /// linearly in elevation; the sky is flat across the card, not a gradient.
    static func skyColors(scene: URL) throws -> [String: String] {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: scene)) as? [String: Any]
        let layers = json?["layers"] as? [[String: Any]] ?? []
        guard let sky = layers.first(where: { $0["kind"] as? String == "sky" }),
            let stops = (sky["params"] as? [String: Any])?["stops"] as? [[String: Any]]
        else { throw Failure.noSky(scene.path) }
        let parsed: [(elevation: Double, rgb: [Double])] = stops.compactMap { stop in
            guard let e = (stop["elevation"] as? NSNumber)?.doubleValue, let h = stop["horizon"] as? String,
                h.hasPrefix("#"), h.count == 7, let v = UInt32(h.dropFirst(), radix: 16)
            else { return nil }
            return (e, [Double(v >> 16 & 255), Double(v >> 8 & 255), Double(v & 255)])
        }.sorted { $0.elevation < $1.elevation }
        guard let first = parsed.first, let last = parsed.last else { throw Failure.noSky(scene.path) }
        var out: [String: String] = [:]
        for time in times {
            let e = min(max(time.elevation, first.elevation), last.elevation)
            let hi = parsed.firstIndex { $0.elevation >= e } ?? parsed.count - 1
            let lo = max(0, hi - 1)
            let span = parsed[hi].elevation - parsed[lo].elevation
            let t = span > 0 ? (e - parsed[lo].elevation) / span : 0
            let rgb = zip(parsed[lo].rgb, parsed[hi].rgb).map { Int(($0 + ($1 - $0) * t).rounded()) }
            out[time.name] = String(format: "#%02x%02x%02x", rgb[0], rgb[1], rgb[2])
        }
        return out
    }

    // MARK: The data

    /// `#rrggbb`, or `#rrggbbaa` when the colour is not opaque, from `0xRRGGBBAA`.
    static func css(_ color: UInt32) -> String {
        color & 255 == 255 ? String(format: "#%06x", color >> 8) : String(format: "#%08x", color)
    }

    /// A sprite as rows of palette indices, one digit a pixel, 0 transparent: the hex digits, and on past them
    /// through the alphabet (base 36) for the cap's inks, which come after his 16 colours.
    static func rows(_ sprite: IndexedSprite) -> [String] {
        (0..<sprite.height).map { y in
            String(
                (0..<sprite.width).map { x in
                    String(sprite.pixels[y * sprite.width + x], radix: 36).first!
                })
        }
    }

    /// How many ticks of a cap's effect the page shows, a tick a frame: two seconds.
    static let effectTicks = 48
    /// The rain on the page: the weather's splashes a point a tick at the amount 1, "rain", as his cap has them
    /// in the app, and the half that was tried against it.
    static let effectRain = 0.022, effectRainHalf = 0.011
    /// The ticks a shooting star takes over his cap, 0.4 s.
    static let effectStarTicks = 10

    /// The cap's four effects on a frame of his, `effectTicks` frames each: the rain's drops; a shooting star that
    /// crosses and is gone; the aurora at its strongest; and a comet, which here crosses in the two seconds so its
    /// every place can be seen, where in the app it takes the days it is up.
    static func capEffects(on frame: ManFrame) -> [(name: String, frames: [ManFrame])] {
        func frames(_ rain: Double, _ sky: (Int) -> CapSky) -> [ManFrame] {
            (0..<effectTicks).map { tick in
                let shown = CapEffects.apply(
                    to: frame.sprite, origin: frame.origin, rain: rain, sky: sky(tick), tick: tick, seed: 1)
                return ManFrame(
                    sprite: shown.sprite, face: frame.face, origin: shown.origin, hands: frame.hands, eyes: frame.eyes)
            }
        }
        return [
            ("effect/rain", frames(effectRain) { _ in .none }),
            ("effect/star", frames(0) { tick in
                CapSky(star: tick < effectStarTicks ? Double(tick) / Double(effectStarTicks) : nil, aurora: 0, comet: nil)
            }),
            ("effect/aurora", frames(0) { _ in CapSky(star: nil, aurora: 1, comet: nil) }),
            ("effect/comet", frames(0) { tick in
                CapSky(star: nil, aurora: 0, comet: Double(tick) / Double(effectTicks))
            }),
        ]
    }

    static func frameJSON(_ frame: ManFrame) -> [String: Any] {
        var out: [String: Any] = ["at": [frame.origin.x, frame.origin.y], "rows": rows(frame.sprite)]
        if let face = frame.face { out["face"] = [face.x, face.y] }
        for (hand, at) in frame.hands { out[hand.rawValue] = [at.x, at.y] }
        if let eyes = frame.eyes { out["eyes"] = [eyes.x, eyes.y] }
        return out
    }

    /// Seconds each frame is held, or nil when the pose holds still: the moment's holds when it has them, a draft's
    /// own (`<name>/<variant>`) before its moment's, since the drafts of one moment may differ in frames; else the
    /// pose's frame rate.
    static func holds(_ name: String, variant: String? = nil, count: Int, rate: Double) -> [Double]? {
        if let held = variant.flatMap({ ManSprites.momentHolds["\(name)/\($0)"] }) ?? ManSprites.momentHolds[name] {
            return held.isEmpty ? nil : held
        }
        return count > 1 && rate > 0 ? Array(repeating: 1 / rate, count: count) : nil
    }

    static func entry(
        _ name: String, variant: String?, kind: String, frames: [ManFrame], holds: [Double]?
    ) -> [String: Any] {
        var out: [String: Any] = ["name": name, "kind": kind, "frames": frames.map(frameJSON)]
        if let variant { out["variant"] = variant }
        if let holds { out["holds"] = holds }
        return out
    }

    static func html(
        skies: [String: String], drafts: [String: [String: [FigurePose]]],
        klumpDrafts: [String: [String: [FigurePose]]],
        thingDrafts: [String: [String: ThingFigure.Drawing]] = [:],
        faceDrafts: [String: [String: ManFigure.FaceDrawing]] = [:]
    ) throws -> String {
        let view = try ManBake.manView()
        func manFrames(_ poses: [FigurePose], name: String) throws -> [ManFrame] {
            try poses.enumerated().map { i, pose in
                try ManBake.manFrame(
                    pose, name: name, index: i, face: ManFigure.faceAnchor(in: pose), view: view)
            }
        }
        var entries: [[String: Any]] = []
        // His poses and moments as the bake draws them, the cap lagging but in `ManBake.heldAsDrawn`, a moment under
        // its own name.
        for name in try ManBake.ordered(ManFigure.poses.keys, ManPose.allCases.map(\.rawValue)) {
            let frames = try manFrames(ManBake.drawn(pose: name), name: name)
            let rate = ManPose(rawValue: name).map(ManSprites.frameRate) ?? 0
            entries.append(
                entry(name, variant: nil, kind: "man", frames: frames, holds: holds(name, count: frames.count, rate: rate)))
        }
        for moment in ManMoment.allCases {
            guard let poses = ManFigure.moments[moment] else { continue }
            let frames = try manFrames(ManBake.drawn(poses, looping: false), name: moment.rawValue)
            entries.append(
                entry(
                    moment.rawValue, variant: nil, kind: "man", frames: frames,
                    holds: holds(moment.rawValue, count: frames.count, rate: 0)))
        }
        for name in drafts.keys.sorted() {
            for letter in drafts[name]!.keys.sorted() {
                let frames = try manFrames(drafts[name]![letter]!, name: "\(name)/\(letter)")
                // A draft of a pose that is not a pose yet has no frame rate of its own, and would show its first
                // frame only: its frames are stepped through at `draftHold`.
                let rate = ManPose(rawValue: name).map(ManSprites.frameRate) ?? 1 / draftHold
                entries.append(
                    entry(
                        "\(name)/\(letter)", variant: letter, kind: "man", frames: frames,
                        holds: holds(name, variant: letter, count: frames.count, rate: rate)))
            }
        }
        // A drafted face on him standing: a frame of his for each of the face's, which is drawn over it instead of
        // the picker's.
        let standing = try manFrames([FigurePose()], name: ManPose.stand.rawValue)[0]
        for name in faceDrafts.keys.sorted() {
            for letter in faceDrafts[name]!.keys.sorted() {
                let drawing = faceDrafts[name]![letter]!, count = drawing.frames.count
                var shown = entry(
                    "face/\(name)/\(letter)", variant: letter, kind: "man",
                    frames: Array(repeating: standing, count: count),
                    holds: holds("face/\(name)", variant: letter, count: count, rate: 1 / klumpHold))
                shown["faces"] = try drawing.frames.map { shapes in
                    ["rows": rows(try ManBake.faceSprite(shapes, size: drawing.size))]
                }
                entries.append(shown)
            }
        }
        func klumpFrames(_ poses: [FigurePose], hanging: Bool) throws -> [ManFrame] {
            try poses.map { try ManBake.klumpFrame($0, hanging: hanging) }
        }
        func klumpHolds(_ name: String, variant: String? = nil, count: Int) -> [Double]? {
            holds(name, variant: variant, count: count, rate: 1 / klumpHold)
        }
        for name in try ManBake.ordered(ManFigure.klumpPoses.keys, KlumpPose.allCases.map(\.rawValue)) {
            let frames = try klumpFrames(ManFigure.klumpPoses[name]!, hanging: name == KlumpPose.hang.rawValue)
            entries.append(
                entry(
                    "klump/\(name)", variant: nil, kind: "klump", frames: frames,
                    holds: klumpHolds("klump/\(name)", count: frames.count)))
        }
        for name in klumpDrafts.keys.sorted() {
            for letter in klumpDrafts[name]!.keys.sorted() {
                let frames = try klumpFrames(klumpDrafts[name]![letter]!, hanging: name == KlumpPose.hang.rawValue)
                entries.append(
                    entry(
                        "klump/\(name)/\(letter)", variant: letter, kind: "klump", frames: frames,
                        holds: klumpHolds("klump/\(name)", variant: letter, count: frames.count)))
            }
        }
        // The small things and their drafts, each with the palette it is baked for.
        func thing(_ name: String, variant: String?, _ drawing: ThingFigure.Drawing) throws -> [String: Any] {
            let frames = try ManBake.thingFrames(drawing, name: name)
            var shown = entry(
                name, variant: variant, kind: "thing", frames: frames,
                holds: holds(name, count: frames.count, rate: 1 / klumpHold))
            shown["colours"] = drawing.colours.rawValue
            return shown
        }
        for name in try ManBake.ordered(ThingFigure.things.keys, ThingSprites.frameNames) {
            entries.append(try thing("thing/\(name)", variant: nil, ThingFigure.things[name]!))
        }
        for name in thingDrafts.keys.sorted() {
            for letter in thingDrafts[name]!.keys.sorted() {
                entries.append(try thing("thing/\(name)/\(letter)", variant: letter, thingDrafts[name]![letter]!))
            }
        }
        // The cap's effects on him standing, a tick a frame.
        for effect in capEffects(on: standing) {
            entries.append(
                entry(
                    effect.name, variant: nil, kind: "man", frames: effect.frames,
                    holds: Array(repeating: 1 / Double(FrameSchedule.ticksPerSecond), count: effect.frames.count)))
        }

        var faces: [String: Any] = [:]
        for face in pickerFaces {
            let drawing = ManFigure.faces[face]!
            faces[face.rawValue] = try drawing.frames.map { shapes in
                ["rows": rows(try ManBake.faceSprite(shapes, size: drawing.size))]
            }
        }
        var timeJSON: [String: Any] = [:]
        for time in times {
            timeJSON[time.name] = [
                "sky": skies[time.name]!,
                "man": ManPalette.man(elevation: time.elevation, azimuth: time.azimuth).map(css),
                "klump": ManPalette.klump(elevation: time.elevation).map(css),
                "garden": ManPalette.garden(elevation: time.elevation).map(css),
            ]
        }
        let board: [String: Any] = [
            "box": [ManSprites.pointSize.width, ManSprites.pointSize.height],
            "maxSprite": [ManSprites.maxSprite.width, ManSprites.maxSprite.height],
            "reachBelow": ManSprites.reachBelow,
            "klumpBox": [ManSprites.klumpPointSize.width, ManSprites.klumpPointSize.height],
            "capIndex": Int(ThingSprites.Index.cap), "capColours": ThingSprites.capColours,
            "times": timeJSON, "order": times.map(\.name), "faces": faces, "entries": entries,
        ]
        let data = try JSONSerialization.data(withJSONObject: board, options: [.sortedKeys, .withoutEscapingSlashes])
        // Nothing in the data may close the script early.
        let json = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "</", with: "<\\/")
        return page.replacingOccurrences(of: "__BOARD__", with: json)
    }

    // MARK: The page

    static let page = #"""
        <!doctype html>
        <html lang="en"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>The man's board</title>
        <style>
        :root { --ink: #e8e6f0; --dim: #9a98a8; --card: #1c1b24; --page: #121118; --line: #34323f; }
        body { margin: 0; padding: 16px; background: var(--page); color: var(--ink); font: 14px/1.4 -apple-system, sans-serif; }
        header { position: sticky; top: 0; z-index: 2; background: var(--page); padding-bottom: 12px; display: flex; gap: 24px; flex-wrap: wrap; align-items: center; }
        h1 { font-size: 16px; margin: 0; }
        .group { display: flex; gap: 4px; align-items: center; }
        .group span { color: var(--dim); margin-right: 4px; }
        button { font: inherit; color: var(--ink); background: var(--card); border: 1px solid var(--line); border-radius: 6px; padding: 4px 10px; cursor: pointer; }
        button[aria-pressed="true"] { background: #3d3a6b; border-color: #7a76d0; }
        #grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(300px, 1fr)); gap: 12px; }
        .card { background: var(--card); border: 1px solid var(--line); border-radius: 8px; padding: 10px; }
        .name { font-weight: 600; }
        .letter { display: inline-block; min-width: 1.4em; text-align: center; margin-left: 6px; border-radius: 4px; background: #3d3a6b; }
        .meta { color: var(--dim); font-size: 12px; }
        .stage { display: flex; gap: 8px; margin: 8px 0; align-items: flex-end; }
        canvas { image-rendering: pixelated; border-radius: 4px; }
        </style></head><body>
        <header><h1>The man's board</h1>
        <div class="group" id="times"><span>time</span></div>
        <div class="group" id="faces"><span>face</span></div>
        <div class="group"><button id="pause" aria-pressed="false">pause</button></div>
        </header>
        <div id="grid"></div>
        <script type="application/json" id="board">__BOARD__</script>
        <script>
        "use strict";
        const board = JSON.parse(document.getElementById("board").textContent);
        const SCALE = 2;  // CSS px per sheet pixel
        const [BW, BH] = board.box, [MW, MH] = board.maxSprite, [KW, KH] = board.klumpBox;
        // A frame's sprite sits at its origin in his box; the canvas holds his box with the room maxSprite allows over
        // it and at its sides, and under it the room a frame on skis reaches (ManSprites.reachBelow).
        const padX = (MW - BW) / 2, padY = MH - BH, under = board.reachBelow;
        const state = { time: "day", face: "rest", paused: false };
        const cards = [];

        function paint(ctx, rows, colors, dx, dy) {
          rows.forEach((row, y) => {
            for (let x = 0; x < row.length; x++) {
              const i = parseInt(row[x], 36);
              if (i === 0) continue;
              ctx.fillStyle = colors[i];
              ctx.fillRect(dx + x, dy + y, 1, 1);
            }
          });
        }
        function makeCanvas(w, h) {
          const c = document.createElement("canvas");
          c.width = w; c.height = h;
          c.style.width = w * SCALE + "px"; c.style.height = h * SCALE + "px";
          return c;
        }
        // A man's frame: the sprite at its origin, then the face over its anchor (a drafted face's own frame, else the
        // picked face); mirrored about his box's middle.
        function drawMan(canvas, frame, mirror, own) {
          const t = board.times[state.time], ctx = canvas.getContext("2d");
          ctx.setTransform(1, 0, 0, 1, 0, 0);
          ctx.fillStyle = t.sky; ctx.fillRect(0, 0, canvas.width, canvas.height);
          ctx.translate(padX, padY);
          if (mirror) { ctx.translate(BW, 0); ctx.scale(-1, 1); }
          paint(ctx, frame.rows, t.man, frame.at[0], frame.at[1]);
          const face = own || (board.faces[state.face] || [])[0];
          if (face && frame.face) paint(ctx, face.rows, t.man, frame.face[0], frame.face[1]);
        }
        function drawKlump(canvas, frame, mirror) {
          const t = board.times[state.time], ctx = canvas.getContext("2d");
          ctx.setTransform(1, 0, 0, 1, 0, 0);
          ctx.fillStyle = t.sky; ctx.fillRect(0, 0, canvas.width, canvas.height);
          if (mirror) { ctx.translate(KW, 0); ctx.scale(-1, 1); }
          paint(ctx, frame.rows, t.klump, 0, 0);
        }
        // A thing's frame with a pixel of sky round it. A mushroom's canvas k has cap colour k; the small klump's
        // second canvas is mirrored.
        const PAD = 1;
        function drawThing(canvas, frame, e, k) {
          const t = board.times[state.time], ctx = canvas.getContext("2d");
          ctx.setTransform(1, 0, 0, 1, 0, 0);
          ctx.fillStyle = t.sky; ctx.fillRect(0, 0, canvas.width, canvas.height);
          let colors = t.klump;
          if (e.colours === "garden") {
            colors = t.garden.slice();
            colors[board.capIndex] = t.garden[board.capIndex + k];
          } else if (k === 1) { ctx.translate(canvas.width, 0); ctx.scale(-1, 1); }
          paint(ctx, frame.rows, colors, PAD, PAD);
        }
        let klumpRest = null;

        function build() {
          const grid = document.getElementById("grid");
          for (const e of board.entries) {
            const card = document.createElement("div"); card.className = "card";
            const title = document.createElement("div");
            const name = document.createElement("span"); name.className = "name";
            name.textContent = e.variant ? e.name.slice(0, e.name.lastIndexOf("/")) : e.name;
            title.appendChild(name);
            if (e.variant) {
              const l = document.createElement("span"); l.className = "letter"; l.textContent = e.variant;
              title.appendChild(l);
            }
            const meta = document.createElement("div"); meta.className = "meta";
            meta.textContent = e.frames.length + (e.frames.length === 1 ? " frame, held" : " frames") +
              (!e.holds ? "" : e.holds.length > 8 && e.holds.every(h => h === e.holds[0])
                ? ", " + e.holds[0].toFixed(2) + " s each" : ", " + e.holds.map(h => h.toFixed(2)).join(" / ") + " s");
            const stage = document.createElement("div"); stage.className = "stage";
            const isMan = e.kind === "man", isThing = e.kind === "thing";
            let w = isMan ? MW : KW, h = isMan ? MH + under : KH;
            if (isThing) { w = e.frames[0].rows[0].length + 2 * PAD; h = e.frames[0].rows.length + 2 * PAD; }
            const a = makeCanvas(w, h), b = makeCanvas(w, h);
            stage.append(a, b);
            // A mushroom has a canvas for each cap colour.
            const more = [];
            if (isThing && e.colours === "garden") for (let k = 2; k < board.capColours; k++) {
              const c = makeCanvas(w, h); more.push(c); stage.appendChild(c);
            }
            let side = null;
            if (isMan) { side = makeCanvas(KW, KH); stage.appendChild(side); }
            card.append(title, meta, stage);
            grid.appendChild(card);
            cards.push({ e, a, b, more, side, i: 0, until: 0 });
          }
          klumpRest = (board.entries.find(e => e.name === "klump/rest") || {}).frames;
        }
        function draw(c) {
          const f = c.e.frames[c.i];
          if (c.e.kind === "man") {
            const own = c.e.faces ? c.e.faces[c.i] : null;
            drawMan(c.a, f, false, own); drawMan(c.b, f, true, own);
            if (klumpRest) drawKlump(c.side, klumpRest[0], false);
          } else if (c.e.kind === "thing") {
            [c.a, c.b, ...c.more].forEach((canvas, k) => drawThing(canvas, f, c.e, k));
          } else { drawKlump(c.a, f, false); drawKlump(c.b, f, true); }
        }
        function tick(now) {
          if (!state.paused) for (const c of cards) {
            if (!c.e.holds || now < c.until) continue;
            c.i = (c.i + 1) % c.e.frames.length;
            c.until = now + c.e.holds[c.i] * 1000;
            draw(c);
          }
          requestAnimationFrame(tick);
        }
        function pick(group, names, key) {
          const box = document.getElementById(group);
          for (const n of names) {
            const btn = document.createElement("button"); btn.textContent = n;
            btn.setAttribute("aria-pressed", String(state[key] === n));
            btn.onclick = () => {
              state[key] = n;
              box.querySelectorAll("button").forEach(x => x.setAttribute("aria-pressed", String(x === btn)));
              cards.forEach(draw);
            };
            box.appendChild(btn);
          }
        }
        build();
        pick("times", board.order, "time");
        pick("faces", Object.keys(board.faces), "face");
        document.getElementById("pause").onclick = ev => {
          state.paused = !state.paused; ev.target.setAttribute("aria-pressed", String(state.paused));
        };
        cards.forEach(draw);
        requestAnimationFrame(tick);
        </script></body></html>
        """#
}
