import CoreGraphics
import CozyCore
import Foundation

/// Bakes the man's and the klump's rigs, and the small things', into the text sheets CozyCore reads (`ManSheet`,
/// `ManSprites`, `ThingSprites`), at a pixel a point: `cozydev-theme man`.
public enum ManBake {
    public static let fileNames = ["man@1x.sheet", "klump@1x.sheet", "things@1x.sheet"]

    public enum Failure: Error, Equatable {
        case unknownPose(String)
        /// A frame of a pose that reaches further out of his box than `ManSprites.maxSprite` holds, or a thing's
        /// frame larger than `ThingSprites.maxSide` a side: its name and its index.
        case spriteTooLarge(String, Int)
        /// A frame of his that reaches further under his box than his overlay leaves room for
        /// (`ManSprites.reachBelow`), where the app would cut it: its name and its index.
        case reachesTooFarUnder(String, Int)
        /// Drafts left in `ManFigure.drafts`, `klumpDrafts` or `faceDrafts`, or in `ThingFigure.drafts`, as
        /// `<name>/<variant>` (`klump/`, `face/` or `thing/` before the others'): the sheets ship only what was
        /// chosen, so a checkpoint's drafts are moved or deleted before a bake.
        case draftsLeft([String])
    }

    /// Writes the sheets into `folder`, making it if it is missing.
    public static func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, text) in try sheets() {
            try Data(text.utf8).write(to: folder.appendingPathComponent(name), options: .atomic)
        }
    }

    /// The sheets by file name, in `fileNames`' order. A draft left in the tables stops the bake.
    public static func sheets(
        drafts: [String: [String: [FigurePose]]] = ManFigure.drafts,
        klumpDrafts: [String: [String: [FigurePose]]] = ManFigure.klumpDrafts,
        thingDrafts: [String: [String: ThingFigure.Drawing]] = ThingFigure.drafts,
        faceDrafts: [String: [String: ManFigure.FaceDrawing]] = ManFigure.faceDrafts
    ) throws -> [(name: String, text: String)] {
        var left: [String] = []
        for (name, variants) in drafts { left += variants.keys.map { "\(name)/\($0)" } }
        for (name, variants) in klumpDrafts { left += variants.keys.map { "klump/\(name)/\($0)" } }
        for (name, variants) in thingDrafts { left += variants.keys.map { "thing/\(name)/\($0)" } }
        for (name, variants) in faceDrafts { left += variants.keys.map { "face/\(name)/\($0)" } }
        guard left.isEmpty else { throw Failure.draftsLeft(left.sorted()) }
        return try [("man@1x.sheet", man()), ("klump@1x.sheet", klump()), ("things@1x.sheet", things())]
    }

    // MARK: Placing a figure in its box

    /// How much larger than the appendix the man and the klump are drawn (Checkpoint A, 2026-11-09): their rigs are
    /// in the appendix's points, and their boxes in `ManSprites` are this much larger.
    static let scale = 1.15

    /// The half pixel kept free of a figure round its outline, and a hair more.
    static let margin = 0.5 + 0.01

    /// How a figure sits in its box: a point of the rig (its feet, or the klump's top when it hangs) set on the
    /// middle of the box's bottom or top, half a pixel in, and the rig scaled about it by at most `scale` so the figure
    /// fits with that half pixel free on every side. The free half pixel is what keeps the outline pixel at the box's
    /// edge transparent of the figure, so the outline is never cut.
    struct Placement {
        var parts: [FigurePart]
        var box: CGRect
        var anchor: CGPoint
        var fromTop: Bool

        var margin: Double { ManBake.margin }
        var place: CGPoint { CGPoint(x: box.midX, y: fromTop ? box.minY + margin : box.maxY - margin) }

        func view(scale: Double) -> CGAffineTransform {
            CGAffineTransform(translationX: place.x, y: place.y).scaledBy(x: scale, y: scale)
                .translatedBy(x: -anchor.x, y: -anchor.y)
        }

        /// The largest scale, at most `limit`, at which the pose lies inside the box with the margin free.
        func fit(_ pose: FigurePose, limit: Double = ManBake.scale) throws -> Double {
            let b = try FigureRaster.bounds(parts, pose: pose)
            let a = anchor, p = place, m = margin
            var s = limit
            // How far the pose reaches from the anchor on each side, against the room the box has there.
            for (reach, room) in [
                (a.x - b.minX, p.x - box.minX - m), (b.maxX - a.x, box.maxX - m - p.x),
                (a.y - b.minY, p.y - box.minY - m), (b.maxY - a.y, box.maxY - m - p.y),
            ] where reach > 1e-9 {
                s = min(s, max(0, room) / reach)
            }
            return s
        }
    }

    // MARK: The man

    static let manBox = CGRect(x: 0, y: 0, width: ManSprites.pointSize.width, height: ManSprites.pointSize.height)

    /// His feet in the rig's points, the middle of the bottom of his legs, which the placement sets on the middle of
    /// his box's bottom.
    static let manFeet = CGPoint(x: 10, y: 18.7)

    /// The man is drawn at the scale his stand frame fits at, at most `scale`: 1.131, where the whole free pixel
    /// above his cap is what stops him. Every pose takes that scale, so he never changes size between frames; the
    /// tests check that no frame is cut. His poses come first, as `drawn(pose:)` has them, then his moments as frames
    /// `moment-<case>`, `drawn` with the cap's lag, and then his faces as frames `face-<case>`, their eyes `scale`
    /// times as far from the anchor, which moves with him.
    static func man() throws -> String {
        let view = try manView()
        var out = ""
        func add(_ frames: [FigurePose], name: String) throws {
            for (i, pose) in frames.enumerated() {
                let frame = try manFrame(pose, name: name, index: i, face: ManFigure.faceAnchor(in: pose), view: view)
                out += text(name, i, frame)
            }
        }
        for name in try ordered(ManFigure.poses.keys, ManPose.allCases.map(\.rawValue)) {
            try add(drawn(pose: name), name: name)
        }
        for moment in ManMoment.allCases {
            guard let frames = ManFigure.moments[moment] else { continue }
            try add(drawn(frames, looping: false), name: ManSprites.momentPrefix + moment.rawValue)
        }
        for face in ManFace.allCases {
            let drawing = ManFigure.faces[face]!
            for (i, shapes) in drawing.frames.enumerated() {
                let sprite = try faceSprite(shapes, size: drawing.size)
                out += text(ManSprites.facePrefix + face.rawValue, i, ManFrame(sprite: sprite, face: nil))
            }
        }
        return out
    }

    /// The poses whose frames are baked as they are drawn, without the cap's lag: the storm's and the rod's.
    /// Their frames are different drawings, not beats of one bob, set pixels
    /// apart in his box (a hang laid by its hand, a pull-up, a roll, a cast), so a cap that took the frame before's
    /// move would come off his head; and they were chosen on the board, which draws a drawing as it is. Step 3's
    /// `sit`, `pack` and `yawn` are the same: frames a step holds, picked from the board as drawn. So are `conjure`,
    /// and the tea pass's `pour`, `sip` and `gaze`, and `ski`, whose frames a ride's keys hold; `cup` and `carry` play
    /// by the clock and keep the lag. The climb up a ladder, with the load on his back and without, plays by the clock
    /// but its frames are a hand and the other foot reaching in turn, not beats of one bob, and from behind no face is
    /// drawn that a lagging brim could fall on.
    static let heldAsDrawn: Set<String> = [
        "fish", "cast", "bite", "land", "slip", "tumble", "blown", "flail", "climb", "roll", "sit", "pack", "yawn",
        "conjure", "pour", "sip", "gaze", "ski", "ladder", "ladderCarry",
    ]

    /// The poses that walk in their first two frames and stand and turn in the rest, as drawn: `hold`, `lead` and
    /// `skiBack`, whose rest are its hand-overs too. The cap lags only through the walk, which loops on its own;
    /// standing, turning and handing over it sits where it is drawn.
    static let walksThenStands: Set<String> = ["hold", "lead", "skiBack"]

    /// A pose's frames as the bake and the board draw them: as drawn for `heldAsDrawn`, the walk's two with the cap's
    /// lag and the rest as drawn for `walksThenStands`, else `drawn` looping, with the cap's lag.
    static func drawn(pose name: String) throws -> [FigurePose] {
        let frames = ManFigure.poses[name] ?? []
        if walksThenStands.contains(name) { return try drawn(Array(frames.prefix(2)), looping: true) + frames.dropFirst(2) }
        return heldAsDrawn.contains(name) ? frames : try drawn(frames, looping: true)
    }

    /// A pose's or a moment's frames as the bake draws them. In one of more than one frame the cap lags his body a
    /// frame (`ManFigure.capLag`), wrapping for a looping pose; and
    /// where that lag would drop the brim onto his eyes, the cap is lifted a pixel at a time, at most back to its own
    /// place in the frame, until no eye of any face drawn at the frame's anchor lies on the cap or on the brim's
    /// outline. A lag that lifts the cap is kept
    /// whole.
    static func drawn(_ frames: [FigurePose], looping: Bool) throws -> [FigurePose] {
        guard frames.count > 1 else { return frames }
        let view = try manView()
        return try zip(frames, ManFigure.capLag(frames, looping: looping)).map { own, lagged in
            let drop = (lagged.parts["cap"]?.dy ?? 0) - (own.parts["cap"]?.dy ?? 0)
            guard drop > 0, ManFigure.faceAnchor(in: lagged) != nil else { return lagged }
            var out = lagged, lift = 0.0
            let ownFrame = try manFrame(own, name: "own", index: 0, face: ManFigure.faceAnchor(in: own), view: view)
            while lift < drop, try capCoversEyes(out, own: ownFrame, view: view) {
                lift = min(drop, lift + 1 / view.a)
                out = lagged
                for name in ["cap", "spots0", "spots1", "spots2"] { out.parts[name]?.dy -= lift }
            }
            return out
        }
    }

    /// Whether, in a pose drawn through `view`, any eye pixel of any face drawn at its anchor lands on the cap or its
    /// spots, or off the dark screen where the frame's own drawing (`own`, without the lag) has it on the screen: the
    /// brim's outline come down onto the eye.
    static func capCoversEyes(_ pose: FigurePose, own: ManFrame, view: CGAffineTransform) throws -> Bool {
        let frame = try manFrame(pose, name: "lag", index: 0, face: ManFigure.faceAnchor(in: pose), view: view)
        guard let anchor = frame.face else { return false }
        func pixel(_ f: ManFrame, _ x: Int, _ y: Int) -> UInt8? {
            let px = anchor.x + x - f.origin.x, py = anchor.y + y - f.origin.y, s = f.sprite
            return px >= 0 && py >= 0 && px < s.width && py < s.height ? s.pixels[py * s.width + px] : nil
        }
        let screen = ManSprites.Index.faceShadow...ManSprites.Index.faceHi
        return try faceEyes().contains { x, y in
            guard let lagged = pixel(frame, x, y) else { return false }
            if capIndices.contains(lagged) { return true }
            return !screen.contains(lagged) && pixel(own, x, y).map(screen.contains) == true
        }
    }

    /// The cap's and its spots' palette indices in his sheet.
    static let capIndices: Set<UInt8> = {
        typealias I = ManSprites.Index
        return Set([I.capShadow, I.cap, I.capHi, I.spotShadow] + Array(I.spots))
    }()

    /// Every pixel any frame of any face lights, from the anchor.
    static func faceEyes() throws -> [(x: Int, y: Int)] {
        var lit = Set<[Int]>()
        for face in ManFace.allCases {
            let drawing = ManFigure.faces[face]!
            for shapes in drawing.frames {
                let sprite = try faceSprite(shapes, size: drawing.size)
                for i in sprite.pixels.indices where sprite.pixels[i] != 0 {
                    lit.insert([i % sprite.width, i / sprite.width])
                }
            }
        }
        return lit.sorted { ($0[1], $0[0]) < ($1[1], $1[0]) }.map { ($0[0], $0[1]) }
    }

    /// Where his rig goes in his box: his feet on the middle of its bottom, at the scale his stand frame fits at.
    static func manView() throws -> CGAffineTransform {
        let placement = Placement(parts: ManFigure.man, box: manBox, anchor: manFeet, fromTop: false)
        // Stand is the rig at rest. It is not read from `ManFigure.poses`, whose drawings place their eyes through
        // this view.
        return placement.view(scale: try placement.fit(FigurePose()))
    }

    /// One frame of his, a pose drawn through `view` with its face anchor (in the rig's points) when it has one. Its
    /// sprite is his box, grown to hold whatever of the pose reaches out of it with the outline's half pixel free,
    /// so a pose that stays inside is his box exactly; a pose that reaches under his box (on skis) starts where it
    /// reaches from rather than at his box's top. One that would need more than `ManSprites.maxSprite` throws.
    /// The face anchor, his hands and his eyes are written as the pixels of his box they fall in, the anchor as the
    /// pixel whose top left is nearest it; seen from behind he has neither face anchor nor eyes.
    static func manFrame(
        _ pose: FigurePose, name: String, index: Int, face: CGPoint?, view: CGAffineTransform
    ) throws -> ManFrame {
        let rig = ManFigure.rig(for: pose)
        let reach = try FigureRaster.bounds(rig, pose: pose, view: view).insetBy(dx: -margin, dy: -margin)
        var held = manBox.union(reach)
        // A frame that reaches under his box (his skis pointing at you, before his feet on its lowest row) starts
        // where it reaches from, not at his box's top, so it has the rows under his box that his box's empty top
        // would take.
        if reach.maxY > manBox.maxY {
            held = CGRect(x: held.minX, y: reach.minY, width: held.width, height: held.maxY - reach.minY)
        }
        let x0 = Int(held.minX.rounded(.down)), y0 = Int(held.minY.rounded(.down))
        let x1 = Int(held.maxX.rounded(.up)), y1 = Int(held.maxY.rounded(.up))
        let most = ManSprites.maxSprite, box = ManSprites.pointSize
        let side = (most.width - box.width) / 2, up = most.height - box.height
        // Under his box first: a frame that reaches past his overlay there is cut in the app whatever its size.
        guard y1 <= box.height + ManSprites.reachBelow else { throw Failure.reachesTooFarUnder(name, index) }
        guard x0 >= -side, x1 <= box.width + side, y0 >= -up, y1 - y0 <= most.height else {
            throw Failure.spriteTooLarge(name, index)
        }
        let sprite = try FigureRaster.render(
            rig, pose: pose, box: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0), view: view,
            indices: manIndex)
        func pixel(_ p: CGPoint) -> (x: Int, y: Int) {
            let q = p.applying(view)
            return (Int(q.x.rounded(.down)), Int(q.y.rounded(.down)))
        }
        return ManFrame(
            sprite: sprite,
            face: face.map {
                let p = nearestPixel($0.applying(view))
                return (p.x + pose.faceShift.x, p.y + pose.faceShift.y)
            },
            origin: (x0, y0),
            hands: ManFigure.hands(in: pose).mapValues(pixel),
            eyes: ManFigure.seenFromBehind(pose) ? nil : pixel(ManFigure.eyes(in: pose)))
    }

    /// A face's frame in a box `scale` times as large. Each eye keeps its hand-drawn pixels and only moves apart: it
    /// goes where the scale takes its middle and then on, by less than half a pixel, to where its middle falls on the
    /// pixel grid as it did at the face's own size; without that a bar would lie across a pixel edge and come out a
    /// pixel wider on one side than the other. The eyes are one to three pixels, so growing them by 15 % would add a
    /// pixel to some and none to others, and rest's two-pixel bars would grow to asking's three and into the command
    /// cursor's row.
    static func faceSprite(_ shapes: [FigureShape], size: CGSize) throws -> IndexedSprite {
        let rig = ManFigure.faceRig(shapes, size: size)
        func placed(_ c: Double) -> Double {
            let phase = c - c.rounded(.down)
            return (scale * c - phase).rounded() + phase
        }
        var pose = FigurePose()
        for part in rig where part.ramp == .eye {
            let b = try FigureRaster.bounds([part], pose: FigurePose())
            pose.parts[part.name] = PartMove(dx: placed(b.midX) - b.midX, dy: placed(b.midY) - b.midY)
        }
        return try FigureRaster.render(
            rig, pose: pose, box: CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale),
            indices: faceIndex)
    }

    /// A face's own pixels: the eyes lit, and the screen behind them left transparent, so the frame's dark face shows
    /// through.
    static func faceIndex(_ ramp: Ramp, _ shade: Shade) -> UInt8 {
        ramp == .eye && shade != .outline ? ManSprites.Index.eye : 0
    }

    static func manIndex(_ ramp: Ramp, _ shade: Shade) -> UInt8 {
        typealias I = ManSprites.Index
        if shade == .outline || shade == .line { return I.outline }
        func three(_ shadow: UInt8, _ base: UInt8, _ hi: UInt8) -> UInt8 {
            shade == .shadow ? shadow : shade == .hi ? hi : base
        }
        switch ramp {
        case .cap: return three(I.capShadow, I.cap, I.capHi)
        case .spot(let group):
            let star = I.spots.lowerBound + UInt8(max(0, min(group, 2)))
            return shade == .shadow ? I.spotShadow : star
        case .face: return three(I.faceShadow, I.face, I.faceHi)
        case .eye: return I.eye
        case .body: return three(I.bodyShadow, I.body, I.bodyHi)
        case .ski: return three(I.skiShadow, I.ski, I.skiHi)
        case .klump, .klumpEye, .stem, .ball, .gloss:
            preconditionFailure("the klump's colours are not in the man's sheet: \(ramp)")
        }
    }

    // MARK: The klump

    static let klumpBox = CGRect(
        x: 0, y: 0, width: ManSprites.klumpPointSize.width, height: ManSprites.klumpPointSize.height)

    /// The klump is drawn `scale` times the appendix's size, as the man is. Its foot stands on
    /// `ManSprites.klumpFeet`, or in `hang` the top of its ball hangs from `ManSprites.klumpHangTop`; both lie on whole
    /// rows, so its foot and its top fall on pixel edges. The box is large enough for its outline and whole glow in
    /// every pose, which the tests check.
    static func klump() throws -> String {
        var out = ""
        for name in try ordered(ManFigure.klumpPoses.keys, KlumpPose.allCases.map(\.rawValue)) {
            let hanging = name == KlumpPose.hang.rawValue
            for (i, pose) in ManFigure.klumpPoses[name]!.enumerated() {
                out += text(name, i, try klumpFrame(pose, hanging: hanging))
            }
        }
        return out
    }

    /// One frame of the klump, standing on its foot or, in `hanging`, hung from its top; the board draws its drafts
    /// with this too.
    static func klumpFrame(_ pose: FigurePose, hanging: Bool) throws -> ManFrame {
        let sprite = try FigureRaster.render(
            ManFigure.klump, pose: pose, box: klumpBox, view: klumpView(hanging: hanging), indices: klumpIndex)
        return ManFrame(sprite: glow(sprite), face: nil)
    }

    /// Where the klump's rig goes in its box: its foot on `ManSprites.klumpFeet`, or hung by its top from
    /// `ManSprites.klumpHangTop`, `scale` times the appendix's size.
    static func klumpView(hanging: Bool) -> CGAffineTransform {
        let anchor = CGPoint(x: ManFigure.klumpFoot.x, y: hanging ? ManFigure.klumpTop : ManFigure.klumpFoot.y)
        let place = hanging ? ManSprites.klumpHangTop : ManSprites.klumpFeet
        return CGAffineTransform(translationX: place.x, y: place.y).scaledBy(x: scale, y: scale)
            .translatedBy(x: -anchor.x, y: -anchor.y)
    }

    static func klumpIndex(_ ramp: Ramp, _ shade: Shade) -> UInt8 {
        typealias K = ManSprites.Index.Klump
        if shade == .outline || shade == .line { return K.outline }
        switch ramp {
        case .klump: return shade == .shadow ? K.shadow : shade == .hi ? K.hi : K.body
        case .klumpEye: return K.eye
        case .stem: return K.stem
        case .ball: return K.ball
        case .gloss: return K.gloss
        case .cap, .spot, .face, .eye, .body, .ski:
            preconditionFailure("the man's colours are not in the klump's sheet: \(ramp)")
        }
    }

    /// The faint glow round the klump, a point wide: one ring of transparent pixels touching the outline sideways
    /// only, so its corners are cut and it follows the klump's shape instead of filling its box.
    static func glow(_ sprite: IndexedSprite) -> IndexedSprite {
        let w = sprite.width, h = sprite.height
        var px = sprite.pixels
        for y in 0..<h {
            for x in 0..<w where sprite.pixels[y * w + x] == 0 {
                let touches = [(1, 0), (-1, 0), (0, 1), (0, -1)].contains { dx, dy in
                    let nx = x + dx, ny = y + dy
                    return nx >= 0 && ny >= 0 && nx < w && ny < h && sprite.pixels[ny * w + nx] != 0
                }
                if touches { px[y * w + x] = ManSprites.Index.Klump.glow }
            }
        }
        return IndexedSprite(width: w, height: h, pixels: px)
    }

    // MARK: The things

    /// The small things' sheet: each thing's frames under its name, in `ThingSprites.frameNames`' order.
    static func things() throws -> String {
        var out = ""
        for name in try ordered(ThingFigure.things.keys, ThingSprites.frameNames) {
            for (i, frame) in try thingFrames(ThingFigure.things[name]!, name: name).enumerated() {
                out += text(name, i, frame)
            }
        }
        return out
    }

    /// A thing's frames, each its whole box; the board draws the drafts with this too. A box larger than an overlay
    /// holds throws, by `name` and the frame's index.
    static func thingFrames(_ drawing: ThingFigure.Drawing, name: String) throws -> [ManFrame] {
        let box = CGRect(origin: .zero, size: drawing.size)
        let indices = drawing.colours == .klump ? klumpIndex : mushroomIndex
        return try drawing.frames.enumerated().map { i, pose in
            guard max(box.width, box.height) <= Double(ThingSprites.maxSide) else {
                throw Failure.spriteTooLarge(name, i)
            }
            let sprite = try FigureRaster.render(
                drawing.parts, pose: pose, box: box, view: drawing.view, indices: indices)
            return ManFrame(sprite: sprite, face: nil)
        }
    }

    /// A mushroom's indices. The garden's palette has no outline, so the outline round a mushroom is left clear; the
    /// row at the bottom of its cap, which the light from above leaves in shadow, is the cap's underside.
    static func mushroomIndex(_ ramp: Ramp, _ shade: Shade) -> UInt8 {
        typealias I = ThingSprites.Index
        if shade == .outline { return 0 }
        switch ramp {
        case .stem: return I.stem
        case .cap: return shade == .shadow ? I.under : I.cap
        case .spot: return I.spot
        case .face, .eye, .body, .ski, .klump, .klumpEye, .ball, .gloss:
            preconditionFailure("not a mushroom's colour: \(ramp)")
        }
    }

    // MARK: The text

    /// The names in the order they are listed in CozyCore; a name that is not listed there is a typo.
    static func ordered(_ names: some Collection<String>, _ order: [String]) throws -> [String] {
        if let stray = names.sorted().first(where: { !order.contains($0) }) { throw Failure.unknownPose(stray) }
        return order.filter { names.contains($0) }
    }

    /// A point in the box as the pixel whose top left is nearest it: where a sprite drawn from that point starts.
    static func nearestPixel(_ p: CGPoint) -> (x: Int, y: Int) {
        (Int(p.x.rounded()), Int(p.y.rounded()))
    }

    /// A frame as the sheet writes it: its header, with only the points it has (its origin only when the sprite
    /// does not start at his box's top left), and its rows.
    static func text(_ name: String, _ index: Int, _ frame: ManFrame) -> String {
        let sprite = frame.sprite
        var out = "frame \(name) \(index) \(sprite.width) \(sprite.height)"
        if frame.origin != (0, 0) { out += " at \(frame.origin.x) \(frame.origin.y)" }
        if let face = frame.face { out += " face \(face.x) \(face.y)" }
        for hand in ManHand.allCases {
            if let p = frame.hands[hand] { out += " \(hand.rawValue) \(p.x) \(p.y)" }
        }
        if let eyes = frame.eyes { out += " eyes \(eyes.x) \(eyes.y)" }
        out += "\n"
        for y in 0..<sprite.height {
            for x in 0..<sprite.width {
                let v = Int(sprite.pixels[y * sprite.width + x])
                out.append(v == 0 ? "." : ManSheet.characters[v - 1])
            }
            out += "\n"
        }
        return out
    }
}
