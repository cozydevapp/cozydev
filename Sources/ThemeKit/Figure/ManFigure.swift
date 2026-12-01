import CoreGraphics
import CozyCore
import Foundation

/// The man and his klump as rigs of shapes, from the design's appendix ("Bilaga: formerna och färgerna"), and
/// their poses and his moments (drawn in `ManFigure+Poses.swift`). The man's eyes are not in his rig: they are the
/// faces', drawn over the face anchor.
public enum ManFigure {
    // MARK: The man

    /// His parts back to front, in the appendix's points with the origin at the top left of its 20 × 19 pt box; the
    /// bake draws them `ManBake.scale` times as large in his 23 × 22 pt box.
    /// The legs and the face keep the group names `leg` and `face`, which the shading keys off.
    public static let man: [FigurePart] = {
        func part(_ name: String, _ group: String, _ ramp: Ramp, detail: Bool = false, _ shapes: [FigureShape],
                  pivot: CGPoint) -> FigurePart {
            FigurePart(name: name, group: group, ramp: ramp, detail: detail, shapes: shapes, pivot: pivot)
        }
        // The six spots, dealt in turn into the night's three star groups.
        let spots: [(CGPoint, Double)] = [
            (CGPoint(x: 5.6, y: 2.5), 0.8), (CGPoint(x: 13.6, y: 1.9), 0.9), (CGPoint(x: 9.6, y: 4.3), 0.62),
            (CGPoint(x: 16.6, y: 4.1), 0.62), (CGPoint(x: 3.2, y: 4.5), 0.58), (CGPoint(x: 11.4, y: 2.2), 0.5),
        ]
        let spotParts = (0..<3).map { g in
            part(
                "spots\(g)", "cap", .spot(group: g), detail: true,
                [.circles(spots.enumerated().filter { $0.offset % 3 == g }.map { (center: $0.element.0, r: $0.element.1) })],
                pivot: capPivot)
        }
        return [
            part("legL", "leg", .body, [.roundRect(CGRect(x: 6.3, y: 15.4, width: 2.0, height: 3.3), radius: 0.95)],
                 pivot: CGPoint(x: 7.3, y: 15.4)),
            part("legR", "leg", .body, [.roundRect(CGRect(x: 11.7, y: 15.4, width: 2.0, height: 3.3), radius: 0.95)],
                 pivot: CGPoint(x: 12.7, y: 15.4)),
            // The arms turn about their shoulders, the top ends of the tilted ellipses.
            part("armL", "arm", .body, [.ellipse(center: CGPoint(x: 4.8, y: 12.9), rx: 1.2, ry: 1.9, rotation: 0.38)],
                 pivot: CGPoint(x: 5.5, y: 11.15)),
            part("armR", "arm", .body, [.ellipse(center: CGPoint(x: 15.2, y: 12.9), rx: 1.2, ry: 1.9, rotation: -0.38)],
                 pivot: CGPoint(x: 14.5, y: 11.15)),
            part("body", "body", .body, [.path(
                "M7.6 10.3 L12.4 10.3 C14.2 10.3 14.7 11.8 14.6 13.4 C14.5 15.6 13.6 16.5 12 16.5 L8 16.5 "
                    + "C6.4 16.5 5.5 15.6 5.4 13.4 C5.3 11.8 5.8 10.3 7.6 10.3 Z")],
                 pivot: CGPoint(x: 10, y: 16.5)),
            part("face", "face", .face, [.roundRect(CGRect(x: 2.8, y: 4.4, width: 14.4, height: 6.6), radius: 2.0)],
                 pivot: CGPoint(x: 10, y: 7.7)),
            part("cap", "cap", .cap, [.path(
                "M0.3 5.7 C0.3 2.1 4.9 0.15 10 0.15 C15.1 0.15 19.7 2.1 19.7 5.7 Q10 7.1 0.3 5.7 Z")],
                 pivot: capPivot),
        ] + spotParts
    }()

    static let capPivot = CGPoint(x: 10, y: 5.7)

    /// Eyes drawn into a pose itself, for the lying poses: the faces are upright sprites, and on his back his face
    /// is turned a quarter. They are not in `man`, so standing his eyes stay the faces'; a pose that moves either
    /// of them draws both, and has no face anchor. Each turns about its own middle, which starts at the appendix's
    /// eye's middle, so a pose moves its middle with the face and keeps it upright: open, a bar a point wide and
    /// two tall; shut, the shapes `shutL` and `shutR`, lines two points wide and one tall, as the faces' shut lines.
    static let drawnEyes: [FigurePart] = {
        func eye(_ name: String, _ middle: CGPoint, width: Double, height: Double) -> FigurePart {
            FigurePart(
                name: name, group: "eye", ramp: .eye, detail: true,
                shapes: [.roundRect(
                    CGRect(x: middle.x - width / 2, y: middle.y - height / 2, width: width, height: height),
                    radius: 0)],
                pivot: middle)
        }
        let left = CGPoint(x: 7.5, y: 8.25), right = CGPoint(x: 12.5, y: 8.25)
        return [
            eye("eyeL", left, width: 1, height: 2), eye("eyeR", right, width: 1, height: 2),
            eye("shutL", left, width: 2, height: 1), eye("shutR", right, width: 2, height: 1),
        ]
    }()

    /// The rig a pose is drawn with: `man`, the drawn eyes when the pose moves any of them, and then the props the
    /// pose names (his book, his cup, the jar he packs into; `props`, in `ManFigure+Poses.swift`), back to front, with the parts the pose moves `front` (a
    /// hand over his face or on his cap, a cup at his face) taken out and drawn last, and those it moves `back` (his
    /// skis, whose tails are behind his boots) taken out and drawn first.
    public static func rig(for pose: FigurePose) -> [FigurePart] {
        let parts = (drawsItsEyes(pose) ? man + drawnEyes : man) + props.filter { pose.parts[$0.name] != nil }
        let isFront = { (part: FigurePart) in pose.parts[part.name]?.front ?? false }
        let isBack = { (part: FigurePart) in !isFront(part) && (pose.parts[part.name]?.back ?? false) }
        return parts.filter(isBack) + parts.filter { !isFront($0) && !isBack($0) } + parts.filter(isFront)
    }

    /// Whether a pose shows him from behind, as on the lift: his face part hidden, the back of his head (`nape`) in its
    /// place. Such a frame has no face anchor and no eyes, and nothing is drawn over it.
    static func seenFromBehind(_ pose: FigurePose) -> Bool {
        pose.parts["face"]?.hidden == true
    }

    /// Whether a pose draws its eyes into itself, as the lying poses do.
    static func drawsItsEyes(_ pose: FigurePose) -> Bool {
        drawnEyes.contains { pose.parts[$0.name] != nil }
    }

    /// The top left of the appendix's left eye, which the face sprites are drawn from.
    static let eyeAnchor = CGPoint(x: 7.0, y: 7.0)

    // MARK: The faces

    /// One face: its box in points from the anchor, and its frames, each a list of shapes lit as eyes on the dark
    /// screen at a pixel a point.
    public struct FaceDrawing {
        public var size: CGSize
        public var frames: [[FigureShape]]

        public init(size: CGSize, frames: [[FigureShape]]) {
            self.size = size
            self.frames = frames
        }
    }

    /// The faces, in points from the anchor, the top left of the appendix's left eye. The appendix's eyes stand at
    /// x 0 and 5, 1.0 × 2.5 pt, so a face is 6 pt wide, centred on the screen at x 3. Nothing can lie left of or
    /// above the anchor, so a look up is the bars cut short below, which leaves them pressed up under the brim, and
    /// the edit's look down to the side goes to his left, the viewer's right. Shut eyes are lines two pixels wide, so
    /// they never read as the open eyes' dots. The faces stay white bars and lines: no `>`, nothing that reads as a
    /// prompt. The brim dips into the screen's top row between the eyes, so only the eyes' own columns are free
    /// there, and the wider faces start a row lower.
    public static let faces: [ManFace: FaceDrawing] = {
        func bar(_ x: Double, _ y: Double = 0, height: Double = 2.5) -> FigureShape {
            .roundRect(CGRect(x: x, y: y, width: 1.0, height: height), radius: 0.3)
        }
        // A lit pixel at column x, row y, and a shut line two pixels wide.
        func dot(_ x: Double, _ y: Double) -> FigureShape {
            .roundRect(CGRect(x: x, y: y, width: 1, height: 1), radius: 0)
        }
        func line(_ x: Double, _ y: Double) -> FigureShape {
            .roundRect(CGRect(x: x, y: y, width: 2, height: 1), radius: 0)
        }
        // A slanted `z` three pixels square with its top left at column x, row y: two pixels over one over two.
        func z(_ x: Double, _ y: Double) -> [FigureShape] {
            func run(_ dx: Double, _ dy: Double, _ w: Double) -> FigureShape {
                .roundRect(CGRect(x: x + dx, y: y + dy, width: w, height: 1), radius: 0)
            }
            return [run(0, 0, 2), run(1, 1, 1), run(1, 2, 2)]
        }
        let box = CGSize(width: 6, height: 4)
        let rest = [bar(0), bar(5)]
        let up = [bar(0, height: 1.5), bar(5, height: 1.5)]
        // Each `^` is three pixels across, so the two touch at their feet; they still read as two points.
        let happy = [dot(1, 1), dot(0, 2), dot(2, 2), dot(4, 1), dot(3, 2), dot(5, 2)]
        return [
            .rest: FaceDrawing(size: box, frames: [rest]),
            // Halfway shut: the lines across the middle of the open eyes.
            .blink: FaceDrawing(size: box, frames: [[line(0, 1), line(4, 1)]]),
            // A wider eye would reach under the brim's dip and read as a frown, so the eyes open only taller: three
            // pixels against rest's two.
            .asking: FaceDrawing(
                size: box,
                frames: [[
                    .roundRect(CGRect(x: 0, y: 0, width: 1, height: 3), radius: 0),
                    .roundRect(CGRect(x: 5, y: 0, width: 1, height: 3), radius: 0),
                ]]),
            .done: FaceDrawing(size: box, frames: [happy]),
            // The cursor blinks right under the bars, a short line between them, since in a run the screen is only
            // three pixels tall; it is never a lasting `>_`.
            .command: FaceDrawing(size: box, frames: [rest + [line(2, 2)], rest]),
            .edit: FaceDrawing(size: CGSize(width: 7, height: 4), frames: [[bar(1, 1), bar(6, 1)]]),
            .read: FaceDrawing(size: box, frames: [[bar(0, 1), bar(5, 1)]]),
            // Scanning: the eyes, a pixel across the screen's middle, step right a point at a time and start over,
            // three steps a second (`ManSprites.faceFrameRate`). Nothing can lie left of the anchor, so the scan
            // starts at rest's columns and goes two to the right.
            .web: FaceDrawing(
                size: CGSize(width: 8, height: 4),
                frames: (0..<3).map { [dot(Double($0), 1), dot(Double($0) + 5, 1)] }),
            // One eye blinks, the other stays open.
            .other: FaceDrawing(size: box, frames: [[bar(0), line(4, 1)]]),
            .lookUp: FaceDrawing(size: box, frames: [up]),
            .happy: FaceDrawing(size: box, frames: [happy]),
            // Shut, the lines lower than a blink's.
            .sleep: FaceDrawing(size: box, frames: [[line(0, 2), line(4, 2)]]),
            // The yawn's: a small slanted z where his left eye is, and then a second beside it, 1.5 changes a second
            // (`ManSprites.faceFrameRate`). The brim dips into the screen's top row between his eyes, so the letters
            // stand in the three rows under it. At three pixels square a z is barely a letter, and nothing in it
            // reads as `>_`.
            .zz: FaceDrawing(size: CGSize(width: 7, height: 4), frames: [z(0, 1), z(0, 1) + z(4, 1)]),
        ]
    }()

    /// A face's frame as a rig: the dark screen behind, which a detail needs to fall back on, and each shape an eye of
    /// its own, so none vanishes at 1 px/pt.
    static func faceRig(_ shapes: [FigureShape], size: CGSize) -> [FigurePart] {
        let screen = FigurePart(
            name: "screen", group: "screen", ramp: .face, detail: false,
            shapes: [.roundRect(CGRect(origin: .zero, size: size), radius: 0)], pivot: .zero)
        return [screen] + shapes.enumerated().map { i, shape in
            FigurePart(name: "eye\(i)", group: "eye", ramp: .eye, detail: true, shapes: [shape], pivot: .zero)
        }
    }

    /// The parts above the legs, which bob and lean together.
    static let upper = ["armL", "armR", "body", "face", "cap", "spots0", "spots1", "spots2"]

    /// His poses, a list of frames each: stand and walk from step 1, the run step 1's with its eyes leading, and the
    /// rest as chosen at Checkpoint A. The bake draws a pose of more than one frame
    /// with the cap's lag (`ManBake.drawn`). Stand is the rig at rest, which the bake scales him by.
    public static let poses: [String: [FigurePose]] = {
        let stand = FigurePose()
        let walkA = FigurePose(parts: [
            "legL": PartMove(dx: -0.8, dy: -0.6), "legR": PartMove(dx: 0.8),
        ])
        var walkB = FigurePose(parts: ["legL": PartMove(dx: 0.8), "legR": PartMove(dx: -0.8, dy: -0.6)])
        for name in upper { walkB.parts[name] = PartMove(dy: 0.5) }
        func run(_ sign: Double) -> FigurePose {
            // The lean lifts the cap's back and pushes its brim forward, so his top half sits back a little and his
            // head ducks into his body, which keeps the cap inside his box. The body itself does not drop, so his
            // legs stay long enough to show at 1 px/pt.
            var moves = lean(0.15, about: leanPivot, dx: -0.5, dy: 0.4)
            for name in ["body", "armL", "armR"] { moves[name]?.dy -= 0.4 }
            moves["armL"]?.rotation += 0.5 * sign
            moves["armR"]?.rotation -= 0.5 * sign
            if sign > 0 {
                // A: the stride, the legs 1.4 pt apart each way.
                moves["legL"] = PartMove(dx: -1.4)
                moves["legR"] = PartMove(dx: 1.4)
            } else {
                // B: the legs pass under him, 0.7 pt in each. Crossed the full 1.4 pt they would stand 0.6 pt
                // apart and merge into one leg at 1 px/pt; and under his crouch a lifted leg would hide.
                moves["legL"] = PartMove(dx: 0.7)
                moves["legR"] = PartMove(dx: -0.7)
            }
            return FigurePose(parts: moves)
        }
        return Drawings.poses.merging([
            "stand": [stand],
            "walk": [walkA, walkB],
            "carry": Drawings.carry([walkA, walkB]),
            "skiCarry": Drawings.skiCarry([walkA, walkB]),
            "skiBack": Drawings.skiBack([walkA, walkB]),
            "hold": Drawings.inHisArms([walkA, walkB]),
            "lead": Drawings.ledBeside([walkA, walkB]),
            "run": Drawings.leading([run(1), run(-1)]),
            // The leaning run takes his face down and forward, so the mug rides low and a little ahead in his hand, under
            // the face's low edge; along a railing it runs at the top bar's height (column B of its drafts).
            "hurry": Drawings.leading(Drawings.carry(
                [run(1), run(-1)], mugAt: CGPoint(x: 20.4, y: 15.4), armFrom: CGPoint(x: 15.0, y: 13.0))),
        ]) { _, mine in mine }
    }()

    /// His moments, a list of frames each, played once, as chosen at Checkpoint A;
    /// the bake writes them as `moment-<case>`, with the cap's lag.
    public static let moments: [ManMoment: [FigurePose]] = Drawings.moments

    /// The point he leans about when he runs, in his face.
    static let leanPivot = CGPoint(x: 10, y: 9)

    /// The upper parts turned together by `angle` about one point and then moved by `dx`, `dy`, as moves about
    /// each part's own pivot.
    static func lean(_ angle: Double, about c: CGPoint, dx: Double, dy: Double) -> [String: PartMove] {
        var moves: [String: PartMove] = [:]
        for part in man where upper.contains(part.name) {
            let q = part.pivot
            // Turning about c is turning about q and then shifting q to where the turn about c takes it.
            let turned = CGPoint(x: q.x - c.x, y: q.y - c.y).applying(CGAffineTransform(rotationAngle: angle))
            moves[part.name] = PartMove(
                dx: c.x + turned.x - q.x + dx, dy: c.y + turned.y - q.y + dy, rotation: angle)
        }
        return moves
    }

    /// The middle of the appendix's two eyes, where a face is centred.
    static let eyesMiddle = CGPoint(x: 10.0, y: 8.25)

    /// Each frame's face anchor in the rig's points: the top left of an upright face whose middle sits where the
    /// eyes' middle moved with the face. The faces are drawn upright, so in a lean the anchor is not the turned left
    /// eye: that would lift the right eye into the brim, which turns with the face. The bake places the anchor in the
    /// box with the figure and writes the pixel nearest it.
    public static let faceAnchors: [String: [CGPoint?]] = poses.mapValues { $0.map { faceAnchor(in: $0) } }

    /// One pose's face anchor in the rig's points, or nil when the pose draws its eyes into itself (lying) or shows
    /// him from behind, so no face is drawn over it.
    static func faceAnchor(in pose: FigurePose) -> CGPoint? {
        if drawsItsEyes(pose) || seenFromBehind(pose) { return nil }
        let middle = eyes(in: pose)
        return CGPoint(x: middle.x - (eyesMiddle.x - eyeAnchor.x), y: middle.y - (eyesMiddle.y - eyeAnchor.y))
    }

    /// The looks being chosen at a checkpoint for poses and moments: a name, then a variant letter, then the frames.
    /// The board draws them beside the real poses, and the bake refuses to run while any is left, so only what
    /// was chosen ships; a moment's draft is timed by `ManSprites.momentHolds["<moment>/<variant>"]`. Empty
    /// between checkpoints; Checkpoint A's were chosen on 2026-11-09, the storm and fishing pass's on 2026-11-10, and
    /// step 3's (`sit`, `pack`, `yawn`) were picked on 2026-11-11, the ones not picked kept at the tag `step-3-drafts`.
    /// The conjuring's three were shown the same day, and the two not picked are kept at the tag `follow-up-drafts`.
    /// The tea pass's (`tea-rail`, `tea-pour`, `tea-walk`, `stars-rail`) were seen as drafts; the
    /// ones not picked are in the history before `pour`, `cup`, `sip`, `carry` and `gaze` took their place.
    public static let drafts: [String: [String: [FigurePose]]] = [:]

    /// The klump's drafts, the same way.
    public static let klumpDrafts: [String: [String: [FigurePose]]] = [:]

    /// Drafts of faces whose `ManFace` case does not exist yet: a face's name, then a variant letter, then the
    /// drawing, as `faces` has them. The board shows each as `face/<name>/<letter>` on a standing man, and the bake
    /// refuses to run while any is left. Empty between checkpoints; step 3's `zz` is in `faces` now.
    public static let faceDrafts: [String: [String: FaceDrawing]] = [:]

    /// A pose's frames with the cap lagging his body a frame: in every frame the cap and its spots take the body's
    /// up-and-down move of the frame before instead of their frame's own, so as he bobs the cap follows a frame late.
    /// A looping pose wraps, its first frame taking the last's; a moment plays once, so its first frame keeps its
    /// own. The rest of each part's move (a lean, a squash) stays. The bake applies it, and keeps the brim off his
    /// eyes (`ManBake.drawn`).
    public static func capLag(_ frames: [FigurePose], looping: Bool) -> [FigurePose] {
        let body = frames.map { $0.parts["body"]?.dy ?? 0 }
        return frames.enumerated().map { i, frame in
            guard i > 0 || looping else { return frame }
            let before = body[(i + frames.count - 1) % frames.count]
            var out = frame
            for name in ["cap", "spots0", "spots1", "spots2"] {
                out.parts[name, default: PartMove()].dy += before - body[i]
            }
            return out
        }
    }

    /// The middle of his eyes in a pose, in the rig's points: where the eyes' middle moved with the face.
    static func eyes(in pose: FigurePose) -> CGPoint {
        let face = man.first { $0.name == "face" }!
        return moved(eyesMiddle, by: pose.parts["face"] ?? PartMove(), pivot: face.pivot)
    }

    /// The far end of each arm at rest, in the rig's points: the bottom of its tilted ellipse, opposite the shoulder
    /// it turns about, so twice the ellipse's centre less the shoulder. He faces right, so his front hand is the
    /// right arm's.
    static let armEnds: [ManHand: (arm: String, end: CGPoint)] = [
        .front: ("armR", CGPoint(x: 15.9, y: 14.65)), .back: ("armL", CGPoint(x: 4.1, y: 14.65)),
    ]

    /// His hands in a pose, in the rig's points: the far end of each arm after its move.
    static func hands(in pose: FigurePose) -> [ManHand: CGPoint] {
        armEnds.mapValues { arm, end in
            let part = man.first { $0.name == arm }!
            return moved(end, by: pose.parts[arm] ?? PartMove(), pivot: part.pivot)
        }
    }

    /// Each pose frame's hands in the rig's points, the far end of each arm after its move; the bake places them in
    /// his box with the figure.
    public static let hands: [String: [[ManHand: CGPoint]]] = poses.mapValues { $0.map { hands(in: $0) } }

    /// A point of a part, after the part's move.
    static func moved(_ p: CGPoint, by move: PartMove, pivot: CGPoint) -> CGPoint {
        p.applying(
            CGAffineTransform(translationX: pivot.x + move.dx, y: pivot.y + move.dy)
                .rotated(by: move.rotation)
                .scaledBy(x: 1, y: move.scaleY)
                .translatedBy(x: -pivot.x, y: -pivot.y))
    }

    // MARK: The klump

    /// The klump's parts back to front, moved from beside him to its own origin (20.5 pt left and 10.2 pt up from
    /// the appendix), so it spans x 0–9 and y −0.85–8.6. Every part turns and stretches about its bottom centre.
    public static let klump: [FigurePart] = {
        let foot = klumpFoot
        func part(_ name: String, _ ramp: Ramp, detail: Bool = true, _ shapes: [FigureShape]) -> FigurePart {
            FigurePart(name: name, group: "klump", ramp: ramp, detail: detail, shapes: shapes, pivot: foot)
        }

        return [
            part("stem", .stem, [.path("M4.2 2.6 L4.4 0.6 L5.2 0.4 L5.1 2.6 Z")]),
            part("ball", .ball, [.circles([(center: CGPoint(x: 5.1, y: 0), r: 0.85)])]),
            part("body", .klump, detail: false, [.path(
                "M4.5 2.2 C7.2 2.2 9 5.1 9 6.9 Q9 8.6 4.5 8.6 Q0 8.6 0 6.9 C0 5.1 1.8 2.2 4.5 2.2 Z")]),
            part("gloss", .gloss, [.ellipse(center: CGPoint(x: 2.8, y: 4.3), rx: 0.75, ry: 0.5, rotation: -0.5)]),
            // Each eye is its own part, so neither vanishes at 1 px/pt (FigureRaster keeps a detail a pixel).
            part("eyeL", .klumpEye, [.roundRect(CGRect(x: 2.5, y: 5.3, width: 1.0, height: 1.5), radius: 0.3)]),
            part("eyeR", .klumpEye, [.roundRect(CGRect(x: 5.5, y: 5.3, width: 1.0, height: 1.5), radius: 0.3)]),
            // Shut eyes, hidden except in sleep: lines a little below the open eyes, centred under them and 2.2 pt
            // wide, so they are two pixels wide, never a dot. They are 0.78 pt high, 0.9 as the bake draws the
            // klump 1.15 times as large, so they are one pixel high.
            part("shutL", .klumpEye, [.roundRect(CGRect(x: 1.9, y: 7.12, width: 2.2, height: 0.78), radius: 0)]),
            part("shutR", .klumpEye, [.roundRect(CGRect(x: 4.9, y: 7.12, width: 2.2, height: 0.78), radius: 0)]),
        ]
    }()

    /// The heights of the middles of the klump's features, which a stretch moves rather than stretches.
    private static let klumpFeatureMiddles: [String: Double] = [
        "ball": 0, "gloss": 4.3, "eyeL": 6.05, "eyeR": 6.05, "shutL": 7.51, "shutR": 7.51,
    ]

    /// The klump's bottom centre, which it stands on.
    static let klumpFoot = CGPoint(x: 4.5, y: 8.6)
    /// The top of its ball, which it hangs from.
    static let klumpTop = -0.85

    /// The klump's poses, a list of frames each. In `hang` it hangs from its top, so the bake places those frames
    /// by their top; every other pose stands on its foot. `watch` and `lean` are as chosen at
    /// Checkpoint A.
    public static let klumpPoses: [String: [FigurePose]] = {
        func pose(_ moves: [String: PartMove] = [:], sleeping: Bool = false) -> FigurePose {
            var parts = moves
            for side in ["L", "R"] {
                parts["shut" + side, default: PartMove()].hidden = !sleeping
                if sleeping { parts["eye" + side, default: PartMove()].hidden = true }
            }
            return FigurePose(parts: parts)
        }
        // The body and the stem stretched by `scale` about the height `y`, and then moved down by `dy`. The ball, the
        // gloss and the eyes keep their size and go where the stretch takes their middles, so a squash never
        // flattens the eyes into the shut ones.
        func stretch(_ scale: Double, about y: Double = klumpFoot.y, dy: Double = 0) -> [String: PartMove] {
            var moves: [String: PartMove] = [:]
            for part in klump {
                if let middle = klumpFeatureMiddles[part.name] {
                    moves[part.name] = PartMove(dy: (scale - 1) * (middle - y) + dy)
                } else {
                    moves[part.name] = PartMove(dy: (1 - scale) * (y - part.pivot.y) + dy, scaleY: scale)
                }
            }
            return moves
        }
        return [
            "rest": [pose()],
            "hop": [pose(stretch(0.85)), pose(stretch(1.15))],
            "float": [pose()],
            "hang": [pose(stretch(1.1, about: klumpTop)), pose(stretch(1.1, about: klumpTop, dy: 0.5))],
            "drop": [pose(stretch(1.25))],
            "sleep": [pose(sleeping: true)],
            "watch": Drawings.watch,
            "lean": Drawings.klumpLean,
        ]
    }()
}
