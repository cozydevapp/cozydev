import CoreGraphics
import CozyCore
import Foundation

/// The drawings of his poses and moments, and the klump's two new poses, as chosen on the board at
/// Checkpoint A: each a move of the rig, the way step 1's poses are. `ManFigure.poses`,
/// `ManFigure.moments` and `ManFigure.klumpPoses` take them from here.
///
/// Points are the rig's, in the appendix's points, y growing downward; angles are in radians, positive turning
/// clockwise on the screen. His right arm, `armR`, is his front arm, since he faces right. His face is wider than his
/// body and his arms are drawn behind it, so an arm raised by turning alone hides behind the face: a raised arm is
/// placed by `reach`, from a shoulder under the face's side to a hand past its edge (x 17.2 in front, 2.8 behind;
/// the brim reaches 19.7 and 0.3 at y 5.7).
extension ManFigure {
    enum Drawings {
        typealias Moves = [String: PartMove]

        /// Where his rig goes in his box: what a drawing sets his eyes, a hand or a prop on whole pixels by. It is
        /// his stand frame's placing, so one that cannot be made is a broken rig, and stops the process saying so
        /// rather than leave every drawing half a pixel off without a word.
        static let view: CGAffineTransform = {
            do {
                return try ManBake.manView()
            } catch {
                preconditionFailure("ManFigure.Drawings: his rig cannot be placed in his box: \(error)")
            }
        }()

        /// A pixel in the rig's points, at the scale the bake draws him.
        static let pixel: Double = 1 / view.a

        static let capParts = ["cap", "spots0", "spots1", "spots2"]
        static let allParts = ManFigure.man.map(\.name)

        // MARK: Building a drawing

        /// Moves added to what a drawing has.
        static func add(_ m: inout Moves, _ names: [String], dx: Double = 0, dy: Double = 0, rotation: Double = 0) {
            for name in names {
                m[name, default: PartMove()].dx += dx
                m[name, default: PartMove()].dy += dy
                m[name, default: PartMove()].rotation += rotation
            }
        }

        /// The front shoulder at rest, and its mirror.
        static let frontShoulder = CGPoint(x: 14.5, y: 11.15), backShoulder = CGPoint(x: 5.5, y: 11.15)
        /// Where a raised arm comes from: under the face's side, hidden behind it.
        static let frontUnder = CGPoint(x: 16.4, y: 10.2), backUnder = CGPoint(x: 3.6, y: 10.2)

        /// An arm from the shoulder `from` to the hand `to`, both in the rig's rest points and carried with the face's
        /// move (a lean, a crouch), unless `fixed`: turned to point there, and stretched or shortened along its length
        /// to reach. The arm is 3.75 pt from shoulder to hand at rest; much past 5 it reads as stretched.
        static func reach(
            _ m: inout Moves, _ name: String, from: CGPoint, to: CGPoint, fixed: Bool = false, front: Bool = false
        ) {
            let part = ManFigure.man.first { $0.name == name }!
            let facePart = ManFigure.man.first { $0.name == "face" }!
            let carry = fixed ? PartMove() : (m["face"] ?? PartMove())
            let s0 = moved(from, by: carry, pivot: facePart.pivot), h = moved(to, by: carry, pivot: facePart.pivot)
            // The hand at rest relative to the shoulder (the pivot), which a stretch along the part's y lengthens.
            let rest = armEnds.values.first { $0.arm == name }!.end
            let ex = rest.x - part.pivot.x, ey = rest.y - part.pivot.y
            let length = max(hypot(h.x - s0.x, h.y - s0.y), abs(ex) + 0.1)
            let stretch = (length * length - ex * ex).squareRoot() / abs(ey)
            let angle = atan2(h.y - s0.y, h.x - s0.x) - atan2(ey * stretch, ex)
            m[name] = PartMove(
                dx: s0.x - part.pivot.x, dy: s0.y - part.pivot.y, rotation: angle, scaleY: stretch, front: front)
        }

        /// The cap and its spots: squashed toward the brim below 1, turned about the brim's middle and moved.
        static func cap(
            _ m: inout Moves, scaleY: Double = 1, rotation: Double = 0, dx: Double = 0, dy: Double = 0
        ) {
            for name in capParts {
                m[name, default: PartMove()].scaleY *= scaleY
            }
            // The brim dips below the brim's middle (its curve reaches for 1.4 pt), which a stretch would push down
            // onto his eyes, so a stretched cap is lifted by as much as that reach grows.
            add(&m, capParts, dx: dx, dy: dy - max(0, scaleY - 1) * 1.4, rotation: rotation)
        }

        /// His upper parts lowered by `d` (raised when it is negative) and his legs shortened (lengthened) to match,
        /// so his feet stay on the ground: a crouch, or up on his toes.
        static func crouch(_ m: inout Moves, _ d: Double) {
            add(&m, upper, dy: d)
            for leg in ["legL", "legR"] {
                m[leg, default: PartMove()].dy += d
                m[leg, default: PartMove()].scaleY *= (3.3 - d) / 3.3
            }
        }

        /// His legs set apart, `d` each way.
        static func legsApart(_ m: inout Moves, _ d: Double) {
            add(&m, ["legL"], dx: -d)
            add(&m, ["legR"], dx: d)
        }

        /// Every part moved, as in a hop.
        static func lift(_ m: inout Moves, _ h: Double) {
            add(&m, allParts, dy: -h)
        }

        /// The whole drawing turned by `angle` about `c`, composed onto each part's own move.
        static func turned(_ m: Moves, _ angle: Double, about c: CGPoint, rig: [FigurePart] = ManFigure.man) -> Moves {
            var out = m
            for part in rig {
                let move = m[part.name] ?? PartMove()
                let q = part.pivot
                let v = CGPoint(x: q.x + move.dx - c.x, y: q.y + move.dy - c.y)
                    .applying(CGAffineTransform(rotationAngle: angle))
                var turned = move
                turned.rotation += angle
                turned.dx = c.x + v.x - q.x
                turned.dy = c.y + v.y - q.y
                out[part.name] = turned
            }
            return out
        }

        /// The upper parts leaned by `angle` about his face's middle, added to what the drawing has.
        static func leaned(_ m: inout Moves, _ angle: Double, dx: Double = 0, dy: Double = 0) {
            for (name, move) in lean(angle, about: leanPivot, dx: dx, dy: dy) {
                m[name, default: PartMove()].dx += move.dx
                m[name, default: PartMove()].dy += move.dy
                m[name, default: PartMove()].rotation += move.rotation
            }
        }

        /// The eyes drawn into a drawing, where its face has taken the eyes' middles, upright: open bars, or shut
        /// lines. Each middle is set on the pixel grid of his box the way its shape needs, a bar's on a pixel's middle
        /// across and an edge up and down, a line's the other way round, so both eyes come out the same.
        static func eyes(_ m: inout Moves, shut: Bool) {
            let face = ManFigure.man.first { $0.name == "face" }!
            for part in drawnEyes {
                let isShut = part.name.hasPrefix("shut")
                let middle = moved(part.pivot, by: m["face"] ?? PartMove(), pivot: face.pivot).applying(view)
                let (fx, fy) = isShut ? (0.0, 0.5) : (0.5, 0.0)
                let snapped = CGPoint(x: (middle.x - fx).rounded() + fx, y: (middle.y - fy).rounded() + fy)
                    .applying(view.inverted())
                m[part.name] = PartMove(
                    dx: snapped.x - part.pivot.x, dy: snapped.y - part.pivot.y, hidden: isShut != shut)
            }
        }

        /// The drawing moved down or up so its lowest point rests on the ground his feet stand on.
        static func grounded(_ m: Moves) -> Moves {
            let pose = FigurePose(parts: m)
            guard let b = try? FigureRaster.bounds(rig(for: pose), pose: pose), !b.isNull else { return m }
            var out = m
            add(&out, rig(for: pose).map(\.name), dy: ManBake.manFeet.y - b.maxY)
            return out
        }

        /// A finished drawing. Upright, his face shows the agent through the face sprites, which are upright and
        /// move his eyes by the anchor, so his face part stays upright whatever leans round it (his body, arms and
        /// cap), since in the storm drafts the eyes did not quite follow; and
        /// his upper parts are moved by less than a pixel so the eyes' middle falls on the pixel grid as it does
        /// standing, so the face sprite sits in the face as it does in `stand`, clear of the brim. A lying drawing
        /// draws its own eyes and is left as it is.
        static func pose(_ m: Moves) -> FigurePose {
            var m = m
            if !drawsItsEyes(FigurePose(parts: m)) {
                m["face", default: PartMove()].rotation = 0
                // A leaning cap over the upright face tips its brim down on one side, onto an eye, so it is lifted by
                // as much as the brim drops at the eyes, 2.5 pt from its middle, with a pixel's room.
                let tip = abs(m["cap"]?.rotation ?? 0)
                if tip > 0 { add(&m, capParts, dy: -(tip * capLift)) }
                centred(&m)
            }
            return FigurePose(parts: m)
        }

        /// How far a leaning cap is lifted for each radian it leans, in points.
        static let capLift = 3.0

        /// His upper parts moved by less than a pixel each way so the eyes' middle has the pixel phase it has standing.
        static func centred(_ m: inout Moves) {
            let now = ManFigure.eyes(in: FigurePose(parts: m)).applying(view)
            let rest = eyesMiddle.applying(view)
            let target = CGPoint(x: rest.x + (now.x - rest.x).rounded(), y: rest.y + (now.y - rest.y).rounded())
            add(&m, upper, dx: (target.x - now.x) / view.a, dy: (target.y - now.y) / view.d)
        }

        /// A distance in whole pixels of `size` points: an eye moved by a fraction of a pixel would fall across a
        /// pixel edge and come out a pixel wider, or shorter, than the other.
        static func whole(_ d: Double, _ size: Double) -> Double { (d / size).rounded() * size }

        // MARK: The man

        /// His poses with a drawing here, by name, each a list of frames. Stand and walk are step 1's, in
        /// `ManFigure.poses`; the run is step 1's with its eyes leading (`leading`).
        static var poses: [String: [FigurePose]] {
            [
                "turn": turn, "look": look, "gaze": gaze, "point": point, "wave": wave, "light": light,
                "lantern": lantern, "fish": fish, "cast": cast, "bite": bite, "land": land, "grill": grill,
                "paddle": paddle, "surf": surf, "brace": brace, "slip": slip, "tumble": tumble, "blown": blown,
                "flail": flail, "climb": climb, "roll": roll, "lie": lie, "sleep": sleep, "sit": sit, "pack": pack,
                "yawn": yawn, "conjure": conjure, "pour": pour, "cup": cup, "sip": sip, "ski": ski,
                "ladder": ladder, "ladderCarry": ladderCarry,
            ]
        }

        /// His moments, each a list of frames played once.
        static var moments: [ManMoment: [FigurePose]] {
            [.send: send, .greet: greet, .settle: settle, .breathe: breathe]
        }

        /// Step 1's run with his face a pixel ahead, the way he runs, in both frames, so his eyes lead (Checkpoint A's
        /// `run/b`). The leaning cap is lifted as in `pose`, or its brim would fall on the
        /// leading eye.
        static func leading(_ frames: [FigurePose]) -> [FigurePose] {
            frames.map { frame in
                var m = frame.parts
                add(&m, capParts, dy: -abs(m["cap"]?.rotation ?? 0) * capLift)
                return FigurePose(parts: m, faceShift: (1, 0))
            }
        }

        /// Short names for the arms and the shoulders.
        static let front = "armR", back = "armL"
        static let fS = frontShoulder, bS = backShoulder, fU = frontUnder, bU = backUnder
        /// Where an arm drawn in front of him comes from: his shoulder, a little in front of his body's side.
        static let fF = CGPoint(x: 15.0, y: 11.2), bF = CGPoint(x: 5.0, y: 11.2)

        static func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

        /// A step facing you between facing one way and the other: his feet together and his arms in, square to you.
        static var turn: [FigurePose] {
            var m = Moves()
            add(&m, ["legL"], dx: 0.6)
            add(&m, ["legR"], dx: -0.6)
            reach(&m, front, from: fS, to: p(15.1, 14.8))
            reach(&m, back, from: bS, to: p(4.9, 14.8))
            return [pose(m)]
        }

        /// Looking out, a hand to his brow: the front hand up at the brim's edge, the back one on his hip.
        static var look: [FigurePose] {
            var m = Moves()
            reach(&m, front, from: fF, to: p(14.8, 5.8), front: true)
            reach(&m, back, from: bS, to: p(3.0, 13.4))
            return [pose(m)]
        }

        /// Pointing up and out, leaning after it.
        static var point: [FigurePose] {
            var m = Moves()
            leaned(&m, 0.06)
            reach(&m, front, from: fU, to: p(22.8, 5.0))
            return [pose(m)]
        }

        /// Waving, two strokes at 1.5 a second: a big wave high over his head, up on his toes as it goes up.
        static var wave: [FigurePose] {
            var m0 = Moves(), m1 = Moves()
            reach(&m0, front, from: fF, to: p(20.6, 4.4), front: true)
            crouch(&m1, -0.9)
            reach(&m1, front, from: fF, to: p(18.0, 2.6), front: true)
            return [pose(m0), pose(m1)]
        }

        /// Lighting the grill, crouched, a hand out low to it.
        static var light: [FigurePose] {
            var m = Moves()
            crouch(&m, 1.3)
            legsApart(&m, 0.6)
            reach(&m, front, from: fS, to: p(21.0, 13.8))
            return [pose(m)]
        }

        /// At the lit lantern, 2 pt over his head, both arms up to it.
        static var lantern: [FigurePose] {
            var m = Moves()
            crouch(&m, -0.7)
            reach(&m, front, from: fU, to: p(21.4, 3.6))
            reach(&m, back, from: bU, to: p(-1.4, 3.6))
            return [pose(m)]
        }

        /// The landing as it was before the rod took two hands: leaning back, the front hand pulled up. It is not
        /// baked; `land` puts its front hand where this one has it, so Lighthouse's landing fits as it did.
        static var landOneHand: [FigurePose] {
            var m = Moves()
            leaned(&m, -0.14, dx: -0.4)
            legsApart(&m, 0.7)
            reach(&m, front, from: fU, to: p(21.8, 7.0))
            return [pose(m)]
        }

        /// At the grill with his tongs (Lighthouse draws them in his front hand), the hand out over it.
        static var grill: [FigurePose] {
            var m = Moves()
            reach(&m, front, from: fS, to: p(21.4, 11.0))
            reach(&m, back, from: bS, to: p(3.0, 13.4))
            return [pose(m)]
        }

        /// Kneeling upright on his board and paddling, a hand in the water one stroke and then the other, 1.5 a
        /// second.
        static var paddle: [FigurePose] {
            func kneel(stroke: Bool) -> FigurePose {
                var m = Moves()
                add(&m, upper, dy: 2.0)
                for leg in ["legL", "legR"] { m[leg] = PartMove(dy: 2.0, scaleY: 0.4) }
                // The stroking hand reaches down by his knees into the water; the other comes up and forward.
                if stroke {
                    reach(&m, front, from: fS, to: p(20.2, 15.6))
                    reach(&m, back, from: bU, to: p(-1.0, 8.8))
                } else {
                    reach(&m, back, from: bS, to: p(-0.2, 15.6))
                    reach(&m, front, from: fU, to: p(21.0, 8.8))
                }
                return pose(m)
            }
            return [kneel(stroke: true), kneel(stroke: false)]
        }

        /// Riding the wave, crouched, his legs wide on the board and both arms out for balance.
        static var surf: [FigurePose] {
            var m = Moves()
            crouch(&m, 1.0)
            legsApart(&m, 1.4)
            reach(&m, front, from: fS, to: p(22.4, 9.8))
            reach(&m, back, from: bS, to: p(-2.4, 9.8))
            return [pose(m)]
        }

        /// Braced against the storm, crouched low with his legs wide and leaning into the wind, the back hand holding
        /// the brim down and the front arm out low. His face stays upright under the leaning cap (`pose`).
        static var brace: [FigurePose] {
            var m = Moves()
            crouch(&m, 1.0)
            legsApart(&m, 1.4)
            leaned(&m, 0.1, dx: 0.4)
            reach(&m, back, from: bF, to: p(2.6, 4.6), front: true)
            reach(&m, front, from: fS, to: p(20.4, 13.4))
            return [pose(m)]
        }

        /// On his back, his head to the right: the whole rig turned by `turn` about his middle and laid on the ground,
        /// his eyes drawn into him, open or shut.
        static func lying(_ m: Moves, shut: Bool, turn: Double = .pi / 2) -> FigurePose {
            var t = grounded(turned(m, turn, about: p(10, 9.5)))
            eyes(&t, shut: shut)
            return pose(t)
        }

        /// Lying on his back looking at the sky, his eyes open and a knee up.
        static var lie: [FigurePose] {
            var m = Moves()
            add(&m, ["legL"], dy: -0.3, rotation: 1.0)
            return [lying(m, shut: false)]
        }

        /// Asleep in the hammock, sunk into its curve, his eyes shut, his cap tipped forward and his legs up.
        static var sleep: [FigurePose] {
            var m = Moves()
            cap(&m, rotation: 0.25)
            add(&m, ["legL", "legR"], rotation: 0.5)
            reach(&m, front, from: fF, to: p(12.4, 13.8), front: true)
            return [lying(m, shut: true, turn: .pi / 2 - 0.25)]
        }

        // MARK: The moments

        /// After the light has gone: he looks up and right after the fireflies, leaning back, and waves a little,
        /// two strokes.
        static var looksAfter: [FigurePose] {
            var up = Moves()
            leaned(&up, -0.1, dx: 0.3)
            var w0 = up, w1 = up
            reach(&w0, front, from: fU, to: p(22.0, 6.6))
            reach(&w1, front, from: fU, to: p(20.8, 4.0))
            return [pose(w0), pose(w1), pose(w0)]
        }

        /// The send gesture: he takes his cap by the brim in both hands and lifts it like a lid; at 0.4 s it is held up
        /// high as the light goes, then set back, a little squashed; then he looks after the flies.
        static var send: [FigurePose] {
            func lid(_ up: Double, scaleY: Double = 1) -> FigurePose {
                var m = Moves()
                cap(&m, scaleY: scaleY, dy: -up)
                reach(&m, front, from: fF, to: p(18.6, 5.2 - up), front: true)
                reach(&m, back, from: bF, to: p(1.4, 5.2 - up), front: true)
                return pose(m)
            }
            return [lid(0), lid(1.2), lid(2.6), lid(0, scaleY: 0.92)] + looksAfter
        }

        /// The greeting, about 0.6 s: a dip, a small hop with his front hand lifting the cap, and down again.
        static var greet: [FigurePose] {
            var dip = Moves()
            crouch(&dip, 1.0)
            var hop = Moves()
            cap(&hop, rotation: -0.15, dx: 0.6, dy: -1.6)
            reach(&hop, front, from: fF, to: p(19.2, 3.4), front: true)
            add(&hop, ["legL"], dx: 0.3, dy: -0.4)
            add(&hop, ["legR"], dx: -0.3, dy: -0.4)
            lift(&hop, 2.0)
            var land = Moves()
            crouch(&land, 0.6)
            cap(&land, scaleY: 0.9)
            return [pose(dip), pose(hop), pose(land)]
        }

        /// After a run: the cap squashed one frame, then springing a little past rest, then still.
        static var settle: [FigurePose] {
            var squash = Moves()
            cap(&squash, scaleY: 0.78)
            crouch(&squash, 0.5)
            var spring = Moves()
            cap(&spring, scaleY: 1.1)
            return [pose(squash), pose(spring), FigurePose()]
        }

        /// A breath at rest: standing, his upper parts a pixel lower, and back.
        static var breathe: [FigurePose] {
            var low = Moves()
            add(&low, upper, dy: pixel)
            return [FigurePose(), pose(low), FigurePose()]
        }

        // MARK: The klump

        /// A klump drawing with its eyes open: the shut ones hidden, and the open ones kept upright and moved in
        /// whole pixels to where the drawing takes their middles, then on by `look`.
        static func klumpPose(_ m: Moves, look: CGPoint = .zero) -> FigurePose {
            var parts = m
            for name in ["shutL", "shutR"] { parts[name, default: PartMove()].hidden = true }
            let size = 1 / ManBake.scale
            for eye in ManFigure.klump where klumpFace.contains(eye.name) {
                let b = (try? FigureRaster.bounds([eye], pose: FigurePose())) ?? .zero
                let middle = CGPoint(x: b.midX, y: b.midY)
                let to = moved(middle, by: m[eye.name] ?? PartMove(), pivot: eye.pivot)
                parts[eye.name] = PartMove(
                    dx: whole(to.x - middle.x + look.x, size), dy: whole(to.y - middle.y + look.y, size))
            }
            return FigurePose(parts: parts)
        }

        /// The klump's features, which look somewhere by moving together.
        static let klumpFace = ["eyeL", "eyeR"]
        static let klumpAll = ManFigure.klump.map(\.name)

        /// Sitting on the stone, looking down at his line: squatted a little, its eyes down and out to the water.
        static var watch: [FigurePose] {
            // Squatted: the body and the stem squashed about its foot, and the features moved down with it.
            let squat = 0.9
            let middles = ["ball": 0.0, "gloss": 4.3, "eyeL": 6.05, "eyeR": 6.05, "shutL": 7.51, "shutR": 7.51]
            var m = Moves()
            for part in ManFigure.klump {
                if let middle = middles[part.name] {
                    m[part.name] = PartMove(dy: (1 - squat) * (klumpFoot.y - middle))
                } else {
                    m[part.name] = PartMove(scaleY: squat)
                }
            }
            return [klumpPose(m, look: CGPoint(x: 0.87, y: 0.87))]
        }

        /// Leaning on him as he looks at the stars (it sits on his left, to the right of him), tilted against his side.
        static var klumpLean: [FigurePose] {
            var m = Moves()
            add(&m, klumpAll, rotation: -0.25)
            return [klumpPose(m)]
        }
    }
}

/// The storm's and the rod's poses, drawn from the design's "Stormen" and "Fisket"
/// and chosen as drawn on the board at the pass's
/// Checkpoint A. The bake draws them without the cap's lag
/// (`ManBake.heldAsDrawn`), as the board showed them.
///
/// The rig faces right. In the storm he faces into the wind, so the wind blows toward −x, the railing's end post he
/// hangs from is on his +x side and the open air he is blown out into is on his −x side; at his rod the water is on
/// his +x side.
extension ManFigure.Drawings {
    static let middle = CGPoint(x: 10, y: 9.5)

    // MARK: Building a storm or rod drawing

    /// A drawing with his eyes drawn into it, open: one turned further than an upright face allows, as `lie` is.
    static func eyed(_ m: Moves) -> FigurePose {
        var t = m
        eyes(&t, shut: false)
        return FigurePose(parts: t)
    }

    /// Where one of his hands is in a drawing, in the rig's points.
    static func hand(_ m: Moves, _ which: ManHand) -> CGPoint {
        ManFigure.hands(in: FigurePose(parts: m))[which]!
    }

    /// The whole drawing moved so that one of his hands falls on the middle of a pixel of his box. A drawing that
    /// hangs from a hand is laid in the scene by that hand, so the pixel says where the rest of him is in his box.
    static func held(_ m: Moves, _ which: ManHand, on pixel: (x: Int, y: Int)) -> Moves {
        let now = hand(m, which).applying(view)
        var out = m
        add(&out, allParts, dx: (Double(pixel.x) + 0.5 - now.x) / view.a, dy: (Double(pixel.y) + 0.5 - now.y) / view.d)
        return out
    }

    /// The whole drawing moved by whole pixels of his box.
    static func nudged(_ m: Moves, right: Double = 0, down: Double = 0) -> Moves {
        var out = m
        add(&out, allParts, dx: right * pixel, dy: down * pixel)
        return out
    }

    /// An upright drawing finished as `pose` finishes one, and then his arms laid by `arms`, so that a hand can be
    /// put on a point that the finishing does not move: his face upright, a leaning cap lifted off his eyes, and his
    /// upper parts set on the pixel grid.
    static func upright(_ m: Moves, arms: (inout Moves) -> Void) -> FigurePose {
        var m = m
        m["face", default: PartMove()].rotation = 0
        let tip = abs(m["cap"]?.rotation ?? 0)
        if tip > 0 { add(&m, capParts, dy: -(tip * capLift)) }
        centred(&m)
        arms(&m)
        return FigurePose(parts: m)
    }

    /// An arm from a shoulder that moves with his body (a lean, a crouch) to a hand at a point that does not.
    static func grip(_ m: inout Moves, _ name: String, from: CGPoint, at: CGPoint, front: Bool = false) {
        let face = ManFigure.man.first { $0.name == "face" }!
        let shoulder = ManFigure.moved(from, by: m["face"] ?? PartMove(), pivot: face.pivot)
        reach(&m, name, from: shoulder, to: at, fixed: true, front: front)
    }

    // MARK: The storm

    /// Losing his footing. First his heels slide: braced still, but leaning harder into the wind, his back leg
    /// skidding out behind him and his front arm thrown out. Then his feet leave the deck: both arms up, his legs
    /// swept back under him, lifted two pixels off the deck.
    static var slip: [FigurePose] {
        var skid = Moves()
        crouch(&skid, 0.9)
        leaned(&skid, 0.3, dx: 1.4)
        add(&skid, ["legL"], dx: -2.8, rotation: 0.6)
        add(&skid, ["legR"], dx: -0.4)
        reach(&skid, front, from: fS, to: p(21.2, 9.4))
        reach(&skid, back, from: bF, to: p(2.6, 4.6), front: true)
        var off = Moves()
        leaned(&off, 0.3, dx: 0.6)
        add(&off, ["legL"], dx: -0.6, dy: -0.4, rotation: 0.95)
        add(&off, ["legR"], dx: -0.8, dy: -0.2, rotation: 0.7)
        reach(&off, front, from: fU, to: p(22.0, 4.6))
        reach(&off, back, from: bU, to: p(-1.6, 5.4))
        lift(&off, 2 * pixel)
        return [pose(skid), pose(off)]
    }

    /// The wind has him: his whole body turning from upright toward level as he is carried out past the rail's end,
    /// his legs trailing. In the first a hand is still on his cap and the other is thrown out toward the rail; in the
    /// second both hands are stretched past his cap for the end post. Each sits a little lower in his box than the
    /// one before, so he comes down onto the post as he is carried out.
    static var tumble: [FigurePose] {
        var taken = Moves()
        reach(&taken, front, from: fU, to: p(21.8, 3.4))
        reach(&taken, back, from: bF, to: p(2.6, 4.6), front: true)
        add(&taken, ["legL"], dy: -0.3, rotation: 0.45)
        add(&taken, ["legR"], rotation: 0.15)
        var out = Moves()
        overhead(&out, front, grip: 4.0)
        overhead(&out, back, grip: 3.4)
        add(&out, ["legL"], rotation: -0.3)
        add(&out, ["legR"], dy: -0.4, rotation: 0.3)
        return [
            eyed(nudged(turned(taken, 0.55, about: middle), down: 1)),
            eyed(nudged(turned(out, 1.05, about: middle), down: 4)),
        ]
    }

    /// His arms are behind his cap, so stretched over his head only his hands show past its top, `grip` far, and
    /// close together, four pixels apart: level on the wind his lower hand closes round the post and his upper one
    /// over the end of the rail's top bar, which is three pixels over it.
    static func overhead(_ m: inout Moves, _ name: String, grip: Double = 3.4) {
        let x = 10 + (name == front ? 2 : -2) * pixel
        reach(&m, name, from: p(x + (name == front ? 1.4 : -1.4), 2.5), to: p(x, -grip))
    }

    /// Both hands on the post in a drawing that is then turned by `angle`: his front hand at `at`, in the rig's
    /// points before the turn, and his back hand `apart` pixels straight above it once he is turned, since the post
    /// stands upright whatever he does. `over` draws the arms in front of his face.
    static func onPost(
        _ m: inout Moves, turnedBy angle: Double, front at: CGPoint, apart: Double,
        from shoulders: (front: CGPoint, back: CGPoint), over: Bool = false
    ) {
        let up = CGPoint(x: -sin(angle) * apart * pixel, y: -cos(angle) * apart * pixel)
        reach(&m, front, from: shoulders.front, to: at, front: over)
        reach(&m, back, from: shoulders.back, to: p(at.x + up.x, at.y + up.y), front: over)
    }

    /// The pixel of his box his lower hand has in every drawing that hangs level from the post. With it there his
    /// box in a gust is 23 pixels out from his watch and level with it, which is where the way out ends.
    static let post = (x: 24, y: 17)

    /// Hanging, before he is turned level: his hands over his head, his legs flapping by `flap` and his cap
    /// straining `capUp` off his head. With `free` his back arm has let go and is thrown out to that point.
    static func hanging(flap: Double, capUp: Double = 0, free: CGPoint? = nil) -> Moves {
        var m = Moves()
        cap(&m, dy: -capUp)
        overhead(&m, front)
        if let free { reach(&m, back, from: bU, to: free) } else { overhead(&m, back) }
        add(&m, ["legL"], dy: -0.5 * flap, rotation: 0.32 * flap)
        add(&m, ["legR"], dy: 0.5 * flap, rotation: -0.32 * flap)
        return m
    }

    /// A hanging drawing laid level on the wind, his cap toward the post and his legs out from it, his lower hand
    /// on `post`, and then swung by `sway` about that hand: the hand is the one spot of him that stays where it is.
    static func level(_ m: Moves, sway: Double) -> FigurePose {
        let flat = held(turned(m, .pi / 2, about: middle), .front, on: post)
        return eyed(turned(flat, sway, about: hand(flat, .front)))
    }

    /// Level on the wind as solar-clawd's keeper, both hands on the post, three drawings: his legs flutter, he sways
    /// a few degrees, and on the middle one his cap strains a pixel off his head. The drawings loop, so the middle
    /// one is the far end of the swing and the third is most of the way back to the first: the step from the last
    /// to the first is the smallest of the three, never a jerk.
    static var blown: [FigurePose] {
        [
            level(hanging(flap: 1.4), sway: -0.07),
            level(hanging(flap: -1.4, capUp: pixel), sway: 0.07),
            level(hanging(flap: 0.2), sway: -0.02),
        ]
    }

    /// One hand on the post, his other arm and his legs flailing, and swinging three times as far, in the same
    /// order: out, the far end, most of the way back.
    static var flail: [FigurePose] {
        [
            level(hanging(flap: 1.7, free: p(-3.4, 3.0)), sway: -0.2),
            level(hanging(flap: -1.7, capUp: pixel, free: p(-2.8, 12.0)), sway: 0.22),
            level(hanging(flap: 0.3, free: p(-4.2, 6.4)), sway: -0.06),
        ]
    }

    /// The pull-up. The gust eases and he sinks, hanging slantwise from straight arms; he pulls himself in until his
    /// head is over the rail, his hands at his chest and a knee up; he heaves himself over the rail on straight arms, his legs swinging up behind him;
    /// and he lands in a crouch with his cap squashed down.
    static var climb: [FigurePose] {
        var sink = Moves()
        onPost(&sink, turnedBy: 1.0, front: p(13.4, -3.0), apart: 3, from: (p(13.2, 2.5), p(8.8, 2.5)))
        add(&sink, ["legL"], rotation: -0.5)
        add(&sink, ["legR"], rotation: -0.3)
        var pull = Moves()
        onPost(&pull, turnedBy: 0.55, front: p(19.6, 10.8), apart: 4, from: (fF, p(12.6, 11.6)), over: true)
        add(&pull, ["legR"], dx: 0.6, dy: -1.8, rotation: -0.9)
        add(&pull, ["legL"], rotation: 0.2)
        var heave = Moves()
        leaned(&heave, 0.32, dx: 1.6)
        reach(&heave, front, from: fS, to: p(18.4, 15.2))
        reach(&heave, back, from: p(11.4, 12.2), to: p(14.2, 16.0), front: true)
        add(&heave, ["legL"], dx: -1.8, dy: -1.6, rotation: 1.3)
        add(&heave, ["legR"], dx: -2.2, dy: -1.2, rotation: 1.0)
        var land = Moves()
        crouch(&land, 1.4)
        legsApart(&land, 1.2)
        cap(&land, scaleY: 0.78)
        reach(&land, front, from: fS, to: p(19.8, 14.4))
        reach(&land, back, from: bS, to: p(0.2, 14.4))
        return [
            eyed(held(turned(sink, 1.0, about: middle), .front, on: (24, 8))),
            eyed(held(turned(pull, 0.55, about: middle), .front, on: (22, 14))),
            pose(nudged(heave, down: 5)),
            pose(land),
        ]
    }

    /// Sitting, his legs out in front of him.
    static func sitting(_ m: Moves) -> Moves {
        var s = m
        for leg in ["legL", "legR"] { s[leg, default: PartMove()].rotation -= .pi / 2 }
        // Both from under his body's front edge, the far one a little higher, so two legs show.
        add(&s, ["legL"], dx: 6.4, dy: -0.2)
        add(&s, ["legR"], dx: 1.0, dy: 1.0)
        return grounded(s)
    }

    /// The other way back: he heaves too hard and goes over the rail head first, his hands still on the post and
    /// his legs in the air; lands upside down on the deck; ends sitting with his cap askew; and sets it right.
    static var roll: [FigurePose] {
        var over = Moves()
        reach(&over, front, from: fU, to: p(22.4, 6.8))
        reach(&over, back, from: bU, to: p(-1.6, 8.2))
        add(&over, ["legL"], rotation: 0.5)
        add(&over, ["legR"], rotation: -0.3)
        var down = Moves()
        cap(&down, rotation: -0.16, dx: -0.4)
        reach(&down, front, from: fU, to: p(21.6, 7.4))
        reach(&down, back, from: bU, to: p(-1.6, 7.4))
        add(&down, ["legL"], rotation: -0.5)
        add(&down, ["legR"], rotation: 0.4)
        var sat = Moves()
        cap(&sat, rotation: 0.24, dx: 0.8)
        reach(&sat, front, from: fS, to: p(18.4, 14.6))
        reach(&sat, back, from: bS, to: p(1.6, 14.6))
        var fix = Moves()
        reach(&fix, front, from: fF, to: p(18.6, 5.2), front: true)
        reach(&fix, back, from: bS, to: p(1.6, 14.6))
        return [
            eyed(held(turned(over, 2.2, about: middle), .front, on: (9, 20))),
            eyed(nudged(turned(down, 3.4, about: middle), down: 2)),
            pose(sitting(sat)),
            pose(sitting(fix)),
        ]
    }

    // MARK: Fishing

    /// Where his hands hold the rod as he stands with it, in the rig's points: the back hand before his belly on
    /// its butt, the front hand further up it, the rod through both at 40° over the water.
    static let rodFront = CGPoint(x: 19.7, y: 10.2), rodBack = CGPoint(x: 14.8, y: 14.6)

    /// His two hands on the rod: the front arm out from his shoulder, the back arm across his belly, each moved from
    /// where it rests on the rod by `lift` (up is negative) and `out`, the back hand by `butt` instead when given.
    static func rodHands(
        _ m: inout Moves, lift: Double = 0, out: Double = 0, butt: (out: Double, lift: Double)? = nil
    ) {
        let b = butt ?? (out * 0.5, lift * 0.5)
        reach(&m, front, from: fS, to: p(rodFront.x + out, rodFront.y + lift))
        reach(&m, back, from: p(9.6, 12.4), to: p(rodBack.x + b.out, rodBack.y + b.lift), front: true)
    }

    /// The two stances at his rod. A stands straight. B leans back at ease behind the same grip: both hands are on
    /// the pixels they have in A, so one rod serves both.
    static var fish: [FigurePose] {
        var a = Moves()
        legsApart(&a, 0.5)
        let straight = upright(a) { rodHands(&$0) }
        let front = ManFigure.hands(in: straight)[.front]!, back = ManFigure.hands(in: straight)[.back]!
        var b = Moves()
        legsApart(&b, 0.8)
        add(&b, ["legL", "legR"], dx: 0.3)
        leaned(&b, -0.12, dx: -0.7)
        let leaning = upright(b) {
            grip(&$0, self.front, from: fS, at: front)
            grip(&$0, self.back, from: p(9.6, 12.4), at: back, front: true)
        }
        return [straight, leaning]
    }

    static func rodStance(
        lift: Double = 0, out: Double = 0, lean: Double = 0, crouched: Double = 0, apart: Double = 0.5
    ) -> FigurePose {
        var m = Moves()
        if crouched != 0 { crouch(&m, crouched) }
        legsApart(&m, apart)
        if lean != 0 { leaned(&m, lean, dx: lean * 5) }
        rodHands(&m, lift: lift, out: out)
        return pose(m)
    }

    /// The cast: he takes the rod up before him, swings it back over his shoulder leaning back, throws with a step
    /// forward, and follows through. Both hands stay on the rod.
    static var cast: [FigurePose] {
        var up = Moves()
        legsApart(&up, 0.5)
        reach(&up, front, from: fF, to: p(18.6, 6.6), front: true)
        reach(&up, back, from: p(10.6, 12.2), to: p(16.8, 11.8), front: true)
        var swung = Moves()
        legsApart(&swung, 0.8)
        leaned(&swung, -0.2, dx: -1.0)
        reach(&swung, front, from: fF, to: p(14.6, 3.6), front: true)
        reach(&swung, back, from: p(11.0, 11.6), to: p(17.8, 7.6), front: true)
        var thrown = Moves()
        crouch(&thrown, 0.7)
        add(&thrown, ["legR"], dx: 2.0)
        add(&thrown, ["legL"], dx: -1.0)
        leaned(&thrown, 0.2, dx: 1.2)
        reach(&thrown, front, from: fS, to: p(21.6, 11.4))
        reach(&thrown, back, from: p(10.8, 12.6), to: p(16.4, 13.2), front: true)
        return [pose(up), pose(swung), pose(thrown), rodStance(lift: 0.6, out: 0.8, lean: 0.07)]
    }

    /// A bite: he leans in after the float as it goes under, strikes too late with the rod pulled up and his weight
    /// back, waits staring with the rod still raised a little, and sinks a pixel when nothing is there.
    static var bite: [FigurePose] {
        [
            rodStance(lift: 0.9, out: 1.0, lean: 0.12, crouched: 0.6),
            rodStance(lift: -3.0, out: -1.6, lean: -0.14, apart: 0.9),
            rodStance(lift: -0.9, lean: 0.05),
            rodStance(lift: 0.5, crouched: pixel),
        ]
    }

    /// Landing a fish with both hands on the rod: the one-handed landing (`landOneHand`), leaning back with the front
    /// hand pulled up where it has it, and his back hand on the butt before his chest. It took the one-handed one's
    /// place at Checkpoint A.
    static var land: [FigurePose] {
        let front = ManFigure.hands(in: landOneHand[0])[.front]!
        var m = Moves()
        leaned(&m, -0.14, dx: -0.4)
        legsApart(&m, 0.7)
        return [upright(m) {
            grip(&$0, self.front, from: fU, at: front)
            reach(&$0, self.back, from: p(10.4, 11.8), to: p(17.2, 11.4), front: true)
        }]
    }
}

/// What he holds in step 3's poses, his book, his cup and the jar he packs into, drawn into his frames: parts of their
/// own, each shaped round its own origin, so a pose places one by its move (`Drawings.hold`) and a pose that does not
/// name it has none (`ManFigure.rig(for:)`). They are painted with his own colours, the dark of his face, the blue of
/// his body and the light of his eyes, so nothing new comes into his palette and nothing on him is orange.
extension ManFigure {
    static let props: [FigurePart] = {
        func part(
            _ name: String, _ group: String, _ ramp: Ramp, detail: Bool = false, hairline: Bool = false,
            bare: Bool = false, _ shapes: [FigureShape]
        ) -> FigurePart {
            FigurePart(
                name: name, group: group, ramp: ramp, detail: detail, shapes: shapes, pivot: .zero, hairline: hairline,
                bare: bare)
        }
        func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, radius: Double = 0) -> FigureShape {
            .roundRect(CGRect(x: x, y: y, width: w, height: h), radius: radius)
        }
        // Lengths are whole pixels of his box turned into the rig's points.
        let px = Drawings.pixel
        return [
            // The book, open and tipped toward you: a cover in his body's blue, six pixels by two, and one light
            // sheet of pages four by two standing a pixel over it. The pages are one piece, never two: two light
            // marks on a dark cover read as a second pair of eyes. `page` is a leaf standing up as he turns it.
            part("book", "book", .body, [box(-3 * px, -1 * px, 6 * px, 2 * px)]),
            part("pages", "book", .eye, detail: true, [box(-2 * px, -2 * px, 4 * px, 2 * px)]),
            part("page", "book", .eye, detail: true, [box(0, -4 * px, 1 * px, 2 * px)]),
            // The cup: light, two pixels by two, with a handle of his body's blue at its side.
            part("cup", "cup", .body, detail: true, [box(1 * px, -1 * px, 1 * px, 1 * px)]),
            part("rim", "cup", .eye, detail: true, [box(-1 * px, -2 * px, 2 * px, 2 * px)]),
            // Drafts for the tea at the railing: a mug with a handle and its steam, and the theme draws the
            // railing he stands behind.
            part("mug", "mug", .eye, [box(-1.5 * px, -3 * px, 3 * px, 3 * px, radius: 0.3)]),
            part("mugHandle", "mug", .body, detail: true, [box(1.5 * px, -2 * px, 1 * px, 1 * px)]),
            // The pot as he holds it: its body, the lid, the spout toward him and the handle away from him, and the tea
            // as it pours from the spout.
            part("pot", "pot", .eye, [box(-1.5 * px, -3 * px, 3 * px, 3 * px, radius: 0.4)]),
            part("potLid", "pot", .body, detail: true, [box(-1 * px, -4 * px, 2 * px, 1 * px)]),
            part("potSpout", "pot", .eye, detail: true, [box(-2.5 * px, -3 * px, 1 * px, 1 * px), box(-3.5 * px, -4 * px, 1 * px, 1 * px)]),
            part("potHandle", "pot", .body, detail: true, [box(1.5 * px, -3 * px, 1 * px, 2 * px)]),
            part("pour", "pour", .eye, detail: true, [box(0, 0, 1 * px, 2 * px)]),
            part("steamA", "steam", .eye, detail: true, [box(-1 * px, -5 * px, 1 * px, 1 * px), box(0, -7 * px, 1 * px, 1 * px)]),
            part("steamB", "steam", .eye, detail: true, [box(0, -5 * px, 1 * px, 1 * px), box(-1 * px, -7 * px, 1 * px, 1 * px)]),
            // What he puts away: a small light thing.
            part("keepsake", "keepsake", .eye, detail: true, [.circles([(center: .zero, r: 0.8 * px)])]),
            // The jar: glass in his body's blue with a glint down its side, standing on its foot at the origin; its
            // lid, and the cloth tied over the lid.
            part("jar", "jar", .body, [box(-2.5 * px, -6 * px, 5 * px, 6 * px, radius: 1.2)]),
            part("glint", "jar", .eye, detail: true, [box(-1.5 * px, -4 * px, 1 * px, 2 * px)]),
            part("lid", "lid", .face, [box(-2 * px, -7 * px, 4 * px, 1.5 * px, radius: 0.2)]),
            part("cloth", "lid", .eye, detail: true, [box(-2.5 * px, -6 * px, 5 * px, 1 * px)]),
            // On skis: a ski in its own red, a pixel and three fifths wide and four long with rounded ends and its tip
            // widened to two and a fifth, the shovel, standing on its tip at the origin and reaching back toward his
            // feet, a pose lengthening it by its stretch, so the light falls on
            // its upper edge; bare, with no line round it but its key under it, so a ski is two pixels of red, slimmer
            // than the boot on it, and does not read as his leg (judge 2, correction 3; so are the pairs below); a pole a hairline in the line's ink (judge 1, correction 3: as thick as his arm it read as
            // a third and fourth limb), a shaft from the grip at the origin down eight pixels and a basket three wide a
            // pixel and a half over its tip, a pose stretching it to its reach.
            part("skiL", "ski", .ski, bare: true, [box(-0.8 * px, -4 * px, 1.6 * px, 4 * px, radius: 0.4), box(-1.1 * px, -1.2 * px, 2.2 * px, 1.2 * px, radius: 0.5)]),
            part("skiR", "ski", .ski, bare: true, [box(-0.8 * px, -4 * px, 1.6 * px, 4 * px, radius: 0.4), box(-1.1 * px, -1.2 * px, 2.2 * px, 1.2 * px, radius: 0.5)]),
            // His ski boots, in his body's blue: a block three pixels and a fifth wide and one and three fifths tall,
            // on its sole's middle at the origin, wider than his leg, so with the line round it it reads as a boot on
            // the ski and the ski under it as a ski, not as his leg going on.
            part("bootL", "boot", .body, [box(-1.6 * px, -1.6 * px, 3.2 * px, 1.6 * px, radius: 0.4)]),
            part("bootR", "boot", .body, [box(-1.6 * px, -1.6 * px, 3.2 * px, 1.6 * px, radius: 0.4)]),
            part("poleL", "pole", .face, hairline: true, [box(-0.5 * px, 0, 1 * px, 8 * px), box(-1.5 * px, 6.5 * px, 3 * px, 1 * px)]),
            part("poleR", "pole", .face, hairline: true, [box(-0.5 * px, 0, 1 * px, 8 * px), box(-1.5 * px, 6.5 * px, 3 * px, 1 * px)]),
            // The button lift's rod, a hairline in the line's ink, the weight of the theme's cable and hanger it meets
            // (judge 1, correction 4: three pixels thick with its line it hung him by the shoulder), going up twenty
            // pixels from its foot at the origin, a pose turning it toward the hanger and stretching it to reach; and
            // the button at its foot, a disc three pixels across in the skis' red, so it shows between his legs.
            part("rod", "rod", .face, hairline: true, [box(-0.5 * px, -20 * px, 1 * px, 20 * px)]),
            part("button", "button", .ski, [.circles([(center: .zero, r: 1.5 * px)])]),
            // The back of his head, seen from behind on the lift: his face's shape in his body's blue, its middle at
            // the origin, in the face's place, which is hidden.
            part("nape", "nape", .body, [box(-7.2, -3.3, 14.4, 6.6, radius: 2.0)]),
            // The pair as it is carried, held together and seen from the side: twenty-nine pixels of the skis' red, two
            // tall, as narrow as the skis on his feet, from the tails at −14.5 to the tips at +14.5, where the shovels
            // turn up, as long as the pair standing at the wall in his frame; and the bindings, a dark band two pixels
            // wide over its upper row, so its lower row runs unbroken. A pose turns it.
            part("pairFlat", "pairFlat", .ski, bare: true, [
                box(-14.5 * px, -1 * px, 27 * px, 2 * px, radius: 0.4),
                .path(
                    "M\(12.5 * px) \(-1 * px) L\(14.1 * px) \(-2.8 * px) L\(14.9 * px) \(-2.2 * px) "
                        + "L\(14.1 * px) \(0) L\(12.5 * px) \(1 * px) Z"),
            ]),
            part("pairFlatBinding", "pairFlat", .face, detail: true, [box(-1 * px, -1 * px, 2 * px, 1 * px)]),
            // The pair as he swings it round on the turn's step, end on and foreshortened: eight pixels of the skis'
            // red, two tall, its middle at the origin, the same at both ends, so no tip shows to one side and it
            // cannot be seen the wrong way round (judge 1, correction 2).
            part("pairEnd", "pairEnd", .ski, bare: true, [box(-4 * px, -1 * px, 8 * px, 2 * px, radius: 0.4)]),
            // The pair standing on its tails, seen from the front as it leans on the wall, as slim as the pair lying
            // against the house (judge 1, correction 6): two skis two pixels wide with one between them, five across, from their tails at
            // the origin up twenty-one pixels to their tips, which are cut at a slant, higher on the outer edge, a pose
            // stretching it; and a dark binding across each, a third of the way up.
            part("pairUpright", "pairUpright", .ski, bare: true, [
                .path("M\(-2.5 * px) 0 L\(-0.5 * px) 0 L\(-0.5 * px) \(-19.6 * px) L\(-2.5 * px) \(-21 * px) Z"),
                .path("M\(0.5 * px) 0 L\(2.5 * px) 0 L\(2.5 * px) \(-21 * px) L\(0.5 * px) \(-19.6 * px) Z"),
            ]),
            part("pairUprightBinding", "pairUpright", .face, detail: true, [
                box(-2.5 * px, -8 * px, 2 * px, 1.5 * px), box(0.5 * px, -8 * px, 2 * px, 1.5 * px),
            ]),
            // The load on his back (`Drawings.backLoad`), one drawing seen from the front behind him and from behind
            // over his back, as the pair is carried on a pack: the two skis apart, each two pixels of red from its tail
            // at the origin's side up and out to its tip over his cap, a V round his head; his two poles together, two
            // hairlines inside the front side's ski; and the strap that holds them, a hairline across him from his
            // front shoulder to his back hip.
            part("pairBack", "pairBack", .ski, bare: true, Drawings.backPair.map { ManFigure.slat($0.tail, $0.tip, width: 2) }),
            part("polesBack", "polesBack", .face, hairline: true, Drawings.backPoles.map { ManFigure.slat($0.grip, $0.tip, width: 1) }),
            part("strap", "strap", .face, hairline: true, [ManFigure.slat(Drawings.backStrap.from, Drawings.backStrap.to, width: 1)]),
        ]
    }()

    /// A straight band `width` pixels wide from the middle of one end at `a` to the other's at `b`, both in pixels of
    /// his box from a part's origin, as a shape in the rig's points.
    static func slat(_ a: CGPoint, _ b: CGPoint, width: Double) -> FigureShape {
        let px = Drawings.pixel, length = hypot(b.x - a.x, b.y - a.y)
        let n = CGPoint(x: -(b.y - a.y) / length * width / 2, y: (b.x - a.x) / length * width / 2)
        let corners = [
            CGPoint(x: a.x + n.x, y: a.y + n.y), CGPoint(x: b.x + n.x, y: b.y + n.y),
            CGPoint(x: b.x - n.x, y: b.y - n.y), CGPoint(x: a.x - n.x, y: a.y - n.y),
        ]
        let path = corners.enumerated().map { i, c in "\(i == 0 ? "M" : "L")\(c.x * px) \(c.y * px)" }.joined(separator: " ")
        return .path(path + " Z")
    }
}

/// Step 3's poses, sitting with his tea and his book, packing and the yawn, as picked from the board's drafts
/// [the builder's picks, 2026-11-11; the other drafts are at the tag `step-3-drafts`]. The bake draws them without the
/// cap's lag (`ManBake.heldAsDrawn`), as the board showed them: their frames are held by steps, not beats of one bob.
extension ManFigure.Drawings {
    /// A prop set at a point of the rig, turned by `rotation`; `front` draws it over his hands. The point is moved to
    /// the nearest corner of a pixel of his box as `view` places the rig, so the prop's own whole pixels fall on whole
    /// pixels.
    static func hold(
        _ m: inout Moves, _ names: [String], at: CGPoint, rotation: Double = 0, front: Bool = false,
        view: CGAffineTransform = ManFigure.Drawings.view
    ) {
        let q = at.applying(view)
        let spot = CGPoint(x: q.x.rounded(), y: q.y.rounded()).applying(view.inverted())
        for name in names { m[name] = PartMove(dx: spot.x, dy: spot.y, rotation: rotation, front: front) }
    }

    // MARK: Sitting with his tea and his book

    /// Seated, perched: his legs reach forward and down to the ground and the rest of him comes down with them, so he
    /// sits a little under his standing height with his feet on the ground, on a seat three pixels tall or on nothing
    /// at all in a theme without one.
    static var seated: Moves {
        var m = Moves()
        add(&m, ["legL"], dx: 1.6, rotation: -0.95)
        add(&m, ["legR"], dx: 0.4, rotation: -0.8)
        return grounded(m)
    }

    /// Sitting, the book in his front hand before him; the cup is in his frames only when he drinks, so nothing of
    /// his needs a table to stand on. Reading, his eyes down on the page; a leaf standing as he turns it; the book
    /// laid on his knees and the cup lifted in his front hand, from where a table would be; and the cup tipped at his
    /// face, his head back.
    static var sit: [FigurePose] {
        // How far the seat lowered his body, in the rig's points.
        let seat = seated, d = seat["body"]?.dy ?? 0
        let book = p(17.4, 13.4 + d)
        func reading(turning: Bool) -> FigurePose {
            var m = seat
            reach(
                &m, front, from: p(fS.x, fS.y + d),
                to: turning ? p(book.x + 1.2, book.y - 2.4) : p(book.x + 2.2, book.y + 1.0), fixed: true)
            hold(&m, ["book", "pages"], at: book)
            if turning { hold(&m, ["page"], at: book) }
            // His eyes down on the page.
            var read = pose(m)
            read.faceShift = (1, 1)
            return read
        }
        func drinking(sip: Bool) -> FigurePose {
            var m = seat
            if sip { leaned(&m, -0.1, dx: -0.2) }
            hold(&m, ["book", "pages"], at: p(book.x - 0.4, book.y + pixel))
            let cup = sip ? p(17.6, 10.0 + d) : p(20.4, 10.4 + d)
            reach(&m, front, from: p(fF.x, fF.y + d), to: p(cup.x + 0.2, cup.y + 2.0), fixed: true, front: !sip)
            hold(&m, ["cup", "rim"], at: cup, rotation: sip ? -0.5 : 0, front: true)
            return pose(m)
        }
        return [reading(turning: false), reading(turning: true), drinking(sip: false), drinking(sip: true)]
    }

    // MARK: Packing

    /// Packing, crouched over a jar that stands on the ground before him: a thing held over it, his hand down in it,
    /// and both hands at its top, shutting it, its lid on and a cloth tied over it.
    static var pack: [FigurePose] {
        let x = 20.6, top = 6 * pixel
        let ground = ManBake.manFeet.y
        let foot = p(x, ground)
        func frame(crouch: Double, lean: Double, hand: CGPoint, thing: Bool, tying: Bool) -> FigurePose {
            var m = Moves()
            self.crouch(&m, crouch)
            legsApart(&m, 0.5)
            leaned(&m, lean, dx: lean * 5)
            grip(&m, front, from: fS, at: hand)
            if tying {
                grip(&m, back, from: p(10.6, 12.6), at: p(x - 1.6, ground - top + 0.6), front: true)
            } else {
                reach(&m, back, from: bS, to: p(3.2, 13.8))
            }
            hold(&m, tying ? ["jar", "glint", "lid", "cloth"] : ["jar", "glint"], at: foot)
            if thing { hold(&m, ["keepsake"], at: p(hand.x, hand.y + 1.3)) }
            return pose(m)
        }
        return [
            frame(crouch: 0.9, lean: 0.08, hand: p(x - 0.2, ground - top - 3.4), thing: true, tying: false),
            frame(crouch: 1.6, lean: 0.16, hand: p(x - 0.2, ground - top + 0.4), thing: false, tying: false),
            frame(crouch: 1.3, lean: 0.12, hand: p(x + 1.4, ground - top + 0.4), thing: false, tying: true),
        ]
    }

    // MARK: The yawn

    /// The yawn: the breath in, rising with his arms coming out; wide, up on his toes and leaning back, his front arm
    /// stretched high, his back hand to his mouth and his cap stretched tall; and settling, sunk a little with his cap
    /// squashed down.
    static var yawn: [FigurePose] {
        var breath = Moves()
        crouch(&breath, -0.4)
        cap(&breath, scaleY: 1.06)
        reach(&breath, front, from: fS, to: p(18.0, 13.2))
        reach(&breath, back, from: bS, to: p(2.0, 13.2))
        var wide = Moves()
        crouch(&wide, -0.9)
        leaned(&wide, -0.07, dx: -0.3)
        cap(&wide, scaleY: 1.18)
        reach(&wide, front, from: fU, to: p(21.4, 2.2))
        reach(&wide, back, from: bF, to: p(8.8, 10.2), front: true)
        var settle = Moves()
        crouch(&settle, 0.6)
        cap(&settle, scaleY: 0.9)
        return [pose(breath), pose(wide), pose(settle)]
    }
}

/// The conjuring: he stands at the garden's left end, faces it, and throws both arms out wide as the waiting mushrooms
/// come up. It is the wide V of Stop 2's three drafts, frame for frame as
/// the board showed it; the two not picked are kept at the tag `follow-up-drafts`. It must not read as `lantern`,
/// the alarm's pose, which has both hands up beside his cap on his toes: here his feet are flat and his hands are
/// out from his cap's sides.
extension ManFigure.Drawings {
    /// Three frames, played as frame 0 for 0.3 s and then 1, 2, 1, 2 for 0.425 s each: his arms rising; up, his legs
    /// set apart and his hands at his brim's height and four pixels out from it, leaning back a little; and up with
    /// his hands a pixel higher and a little nearer.
    static var conjure: [FigurePose] {
        func frame(out: Double, hand: Double, lean: Double) -> FigurePose {
            var m = Moves()
            legsApart(&m, 0.9)
            leaned(&m, lean, dx: lean * 4)
            reach(&m, front, from: fU, to: p(10 + out, hand))
            reach(&m, back, from: bU, to: p(10 - out, hand))
            return pose(m)
        }
        return [
            frame(out: 12.4, hand: 10.4, lean: 0),
            frame(out: 14.2, hand: 6.4, lean: -0.05),
            frame(out: 13.8, hand: 5.4, lean: -0.05),
        ]
    }
}

/// The tea at the railing and the stars from one (the tea pass), as they were seen as drafts: he stands
/// behind a railing the theme draws over him, so whatever rests on it lies in the rows over its top. The leaning is
/// `tea-rail/b`, the sip with his head over to the mug, and the stars `stars-rail/b`,
/// with the pointing.
extension ManFigure.Drawings {
    /// The railing's top edge in the rig's points, `tall` pixels over the floor his feet stand on.
    static func railTop(_ tall: Int) -> Double { ManBake.manFeet.y - Double(tall) * pixel }

    /// The mug in his front hand at `at` (its foot's middle), with a wisp of steam when it is not at his face.
    static func mug(_ m: inout Moves, at: CGPoint, tipped: Double = 0, steam: Int? = nil) {
        hold(&m, ["mug", "mugHandle"], at: at, rotation: tipped, front: true)
        if let steam { hold(&m, [steam % 2 == 0 ? "steamA" : "steamB"], at: at, front: true) }
    }

    /// At the balcony's railing, 6 tall: leaning, his back elbow out on its top and his weight that way, the mug
    /// standing on the rail at his front side with his hand round it, clear of his face so it never reads as a third
    /// eye (stage 0); the mug lifted (1); and the sip at his face's edge, his head tipped over to the mug (2).
    static func atRail(_ stage: Int, steam: Int? = nil) -> FigurePose {
        let top = railTop(ManReach.teaRail), arm = top - 1.0
        var m = Moves()
        crouch(&m, 0.5)
        add(&m, ["legR"], dx: -0.7)
        if stage < 2 { leaned(&m, -0.07, dx: -0.7) } else { leaned(&m, 0.13, dx: 0.9) }
        reach(&m, back, from: p(5.4, min(arm, 11.4)), to: p(0.2, arm), fixed: true, front: true)
        let at = [p(20.2, top), p(19.6, top - 2.2), p(16.6, 11.2)][stage]
        reach(&m, front, from: p(14.8, 11.8), to: p(at.x - 1.2, at.y - 1.0), fixed: true, front: true)
        mug(&m, at: at, tipped: stage == 2 ? -0.5 : 0, steam: steam)
        return pose(m)
    }

    /// Leaning on the railing with his mug, its steam in two frames.
    static var cup: [FigurePose] { [atRail(0, steam: 0), atRail(0, steam: 1)] }

    /// The mug lifted, and the sip.
    static var sip: [FigurePose] { [atRail(1), atRail(2)] }

    /// The table's top in the rig's points, `ManReach.teaTable` pixels over the floor.
    static var tableTop: Double { ManBake.manFeet.y - Double(ManReach.teaTable) * pixel }

    /// At the table: a hand out to the pot's spout, the pot standing at the table's near end clear of his face; the pot
    /// brought down before him, below his face, and the mug in his other hand under it; the pot tipped and the tea
    /// running into the mug; the pot set back and the mug filled, held in his other hand. He keeps it:
    /// no frame sets it down.
    static var pour: [FigurePose] {
        let onTable = p(24.6, tableTop - 1.6), low = p(19.2, 13.4), cup = p(15.4, 16.0)
        func frame(_ stage: Int) -> FigurePose {
            var m = Moves()
            // On the table the pot is the theme's, its spout at his reach's end and clear of his head; in his hand it
            // is in his frames, and the theme hides its own meanwhile.
            if stage == 0 || stage == 3 {
                reach(&m, front, from: fU, to: onTable, front: true)
            } else {
                let pot = stage == 1 ? low : p(low.x - 0.3, low.y - 0.3)
                reach(&m, front, from: fS, to: p(pot.x + 0.4, pot.y - 2.0), front: true)
                hold(&m, ["pot", "potLid", "potSpout", "potHandle"], at: pot, rotation: stage == 2 ? -0.6 : 0, front: true)
            }
            if stage > 0 {
                reach(&m, back, from: p(10.6, 12.8), to: p(cup.x - 1.4, cup.y - 1.2), fixed: true, front: true)
                mug(&m, at: cup, steam: stage == 3 ? 0 : nil)
                if stage == 2 { hold(&m, ["pour"], at: p(cup.x, cup.y - 5 * pixel), front: true) }
            }
            return pose(m)
        }
        return (0..<4).map(frame)
    }

    /// Walking with the mug held before him: `walk`'s frames, which `ManFigure.poses` passes in as it builds them.
    /// The mug stands at `mugAt` and his front arm starts at `armFrom`, both as in a standing frame and moved by the
    /// frame's own body offset; `hurry` carries the mug through the run's frames the same way.
    static func carry(_ walk: [FigurePose], mugAt: CGPoint = p(19.4, 12.8), armFrom: CGPoint = fS) -> [FigurePose] {
        walk.indices.map { k in
            var m = walk[k].parts
            let dx = m["body"]?.dx ?? 0, dy = m["body"]?.dy ?? 0
            let at = p(mugAt.x + dx, mugAt.y + dy)
            reach(&m, front, from: p(armFrom.x + dx, armFrom.y + dy), to: p(at.x - 1.2, at.y - 1.0), fixed: true, front: true)
            mug(&m, at: at, steam: k)
            return FigurePose(parts: m)
        }
    }

    /// Under the stars at the gallery's railing, 8 tall: a hand out on it at either side, his head back and his eyes
    /// up; and now and then his front hand up at a star. It was binoculars to his eyes until the tea pass.
    static var gaze: [FigurePose] {
        let arm = railTop(ManReach.starRail) - 1.0
        func frame(_ points: Bool) -> FigurePose {
            var m = Moves()
            crouch(&m, 0.3)
            // His head back and turned the way he faces: the cap tipped well back, his face up and forward under it.
            leaned(&m, -0.24, dx: -0.6)
            add(&m, ["face"], dx: 1.0, dy: -0.5)
            // The tipped brim dips at his back eye; a pixel higher it stays off it, as the brim must.
            add(&m, capParts, dy: -pixel)
            reach(&m, back, from: p(5.4, arm), to: p(0.2, arm), fixed: true, front: true)
            if points {
                reach(&m, front, from: fU, to: p(21.6, 3.6))
            } else {
                reach(&m, front, from: p(14.6, arm), to: p(19.8, arm), fixed: true, front: true)
            }
            var out = pose(m)
            out.faceShift = (2, -1)
            return out
        }
        return [frame(false), frame(true)]
    }
}

/// On skis (Mountain Hut, drawn in its second stage and redrawn in the skis' pass): first the run, a frame for each heading and
/// lean of `ManHeadings.table(.ski)` in its order, and then the tuck, the air, the landing, the pole push and the stop
/// (`ManSki`), and after them the lift's, the binding's, the poles' and the snow's (below). Each is held by the key or
/// the step that shows it. The skis, the poles, the lift's rod and its button are props painted with his
/// own ramps.
///
/// In every frame his boots stand on one point of his box (`boots`), on its lowest row as his feet are in every
/// pose, so a change of frame or of pose never moves his feet; the skis reach from there down to the snow under his
/// box. His upper body and face stay toward us, and the skis turn under him. A key cannot turn him on a ride, so each
/// heading is drawn both ways, the other way `mirrored`, as a frame of its own.
extension ManFigure.Drawings {
    /// A ski's length as `props` draws it, before a pose stretches it.
    static var skiLength: Double { 4 * pixel }

    /// A pole held at `hand`, its grip a pixel over the hand, stretched so its tip is at `tip`.
    static func pole(_ m: inout Moves, _ name: String, hand: CGPoint, tip: CGPoint, front: Bool = false) {
        let dx = tip.x - hand.x, dy = tip.y - hand.y
        let length = hypot(dx, dy)
        let top = CGPoint(x: hand.x - dx / length * pixel, y: hand.y - dy / length * pixel)
        m[name] = PartMove(
            dx: top.x, dy: top.y, rotation: atan2(-dx, dy), scaleY: (length + pixel) / (8 * pixel), front: front)
    }

    /// A point of his box in the rig's points.
    static func fromBox(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y).applying(view.inverted()) }

    /// A point of the rig in his box.
    static func inBox(_ p: CGPoint) -> CGPoint { p.applying(view) }

    /// A drawing drawn the other way: each part's move given to its mirror part (the left leg's to the right one, a
    /// prop's to its pair), its turn reversed and its place mirrored about his box's middle, the rig's x 10. His rig
    /// is symmetric about that middle but for the spots on his cap; a prop's shapes are symmetric about its own
    /// origin, so its place, its origin, is mirrored there.
    static func mirrored(_ pose: FigurePose) -> FigurePose {
        let rig = ManFigure.man + ManFigure.drawnEyes + ManFigure.props
        func pivot(_ name: String) -> CGPoint { rig.first { $0.name == name }!.pivot }
        func pair(_ name: String) -> String {
            if name.hasSuffix("L") { return String(name.dropLast()) + "R" }
            if name.hasSuffix("R") { return String(name.dropLast()) + "L" }
            return name
        }
        var out = Moves()
        for (name, move) in pose.parts {
            let other = pair(name)
            var m = move
            m.dx = 2 * middle.x - pivot(name).x - move.dx - pivot(other).x
            m.rotation = -move.rotation
            out[other] = m
        }
        return FigurePose(parts: out, faceShift: (-pose.faceShift.x, pose.faceShift.y))
    }

    /// Where his feet are in a drawing, in the rig's points: the bottom middle of each leg after its move.
    static func feet(_ m: Moves) -> (back: CGPoint, front: CGPoint) {
        func foot(_ name: String, _ x: Double) -> CGPoint {
            let part = ManFigure.man.first { $0.name == name }!
            return ManFigure.moved(p(x, 18.7), by: m[name] ?? PartMove(), pivot: part.pivot)
        }
        return (foot("legL", 7.3), foot("legR", 12.7))
    }

    // MARK: The run

    /// Where his boots stand in every frame on skis, in his box: the middle of the soles of his two boots, at the
    /// middle of his box across and on its lowest row, where his feet stand in every other pose, so a step from walking
    /// to standing on skis never moves his feet. A ski pointing at you reaches under his box from there, more than six
    /// rows under the line his boot draws over it. Its soles are where his feet are standing, half a pixel over his
    /// box's bottom edge (the outline's margin, `ManBake.margin`), so his lowest row of blue and the outline under it
    /// are his feet's own in every pose.
    static let boots = CGPoint(x: 11.5, y: 22.0 - ManBake.margin)

    /// The snow a ski's tip rests on, in his box: as far under his boots as a ski pointing at you reaches, on a pixel's
    /// edge, so its outline is `skiSnow`'s row, under his box.
    static let skiSnow = (boots.y + 8.25).rounded()

    /// How far his head sits down into his collar on skis, in points.
    static let headSink = 1.4

    /// How far a ski's tail reaches behind his boot, in pixels.
    static let skiTail = 2.5

    /// The heading his skis lie at on the crest, where he lays them, steps into them and out, and pushes off: the
    /// run's widest, down and across the slope (judge 1's correction 3, ruling R14: pointing straight at you the pair
    /// under his boots read as his legs). The theme faces him left there, so on the screen they point down to the
    /// left, the way the ride sets off.
    static let crest = 5 * ManHeadings.step * .pi / 180

    /// He stands on skis: his knees bent by `crouch` points, his legs set `apart` points each way and turned by `legs`
    /// radians (positive taking his hips to the screen's right of his boots, into a lean that way), and his upper body
    /// leaned by `lean` radians and moved `shift` points across, the way he leans; and then all of him moved so his
    /// boots stand on `boots`.
    static func stance(
        _ m: inout Moves, crouch c: Double, apart: Double, legs: Double = 0, lean: Double = 0, shift: Double = 0
    ) {
        // His head down into his collar, a hunch every frame on skis has: it keeps his legs long enough to show
        // between his body and his boots in the height his skis leave him.
        add(&m, ["face"] + capParts, dy: headSink)
        crouch(&m, c)
        legsApart(&m, apart)
        add(&m, ["legL", "legR"], rotation: legs)
        if lean != 0 || shift != 0 { leaned(&m, lean, dx: shift) }
        standOnBoots(&m)
    }

    /// All of him moved so the middle of his boots is on `boots`.
    static func standOnBoots(_ m: inout Moves) {
        let f = feet(m), at = fromBox(boots.x, boots.y)
        add(&m, allParts, dx: at.x - (f.back.x + f.front.x) / 2, dy: at.y - (f.back.y + f.front.y) / 2)
    }

    /// His ski boots on his feet, upright, each standing on its leg's bottom middle.
    static func bootsOn(_ m: inout Moves) {
        let f = feet(m)
        hold(&m, ["bootL"], at: f.back)
        hold(&m, ["bootR"], at: f.front)
    }

    /// His boots in his box: the bottom middle of each leg, the back one (his left, on the screen's left) first.
    static func bootsInBox(_ m: Moves) -> (back: CGPoint, front: CGPoint) {
        let f = feet(m)
        return (inBox(f.back), inBox(f.front))
    }

    /// A ski under the boot at `boot` (in his box), pointing at `heading` radians on the screen (0 straight down at
    /// you, positive toward the screen's right): its tip, the shovel's lowest corner, on the row `tip`, and its tail
    /// `tail` pixels behind the boot, both along the heading. Pointing at you it is short, foreshortened; turned
    /// across it is longer, as the same rows down take more of it. It is drawn behind him, so its tail goes behind his
    /// boot.
    static func ski(
        _ m: inout Moves, _ name: String, boot: CGPoint, heading: Double, tip: Double = skiSnow, tail: Double = skiTail
    ) {
        let along = CGPoint(x: sin(heading), y: cos(heading))
        // Turned, the shovel's rounded corner reaches under its tip by a little less than half its width.
        let ahead = (tip - 0.8 * abs(along.x) - boot.y) / along.y, behind = tail
        let end = CGPoint(x: boot.x + along.x * ahead, y: boot.y + along.y * ahead)
        // The tip on a pixel's edge across, so pointing at you the ski is two whole pixels wide, and its lowest corner
        // on the row `tip` exactly.
        let at = CGPoint(x: end.x.rounded(), y: end.y)
        let length = hypot(at.x - (boot.x - along.x * behind), at.y - (boot.y - along.y * behind)) / view.a
        let origin = fromBox(at.x, at.y)
        m[name] = PartMove(dx: origin.x, dy: origin.y, rotation: -heading, scaleY: length / skiLength, back: true)
    }

    /// A ski under the boot at `boot` (in his box) with its tip on the snow row at the column `toward`: the heading
    /// helper's ski turned to point there, as the plough's are.
    static func ski(_ m: inout Moves, _ name: String, boot: CGPoint, toward x: Double) {
        ski(&m, name, boot: boot, heading: atan2(x - boot.x, skiSnow - boot.y))
    }

    /// His boots and his two skis at `heading`. Turned well across, the one on the side he heads to is the farther
    /// and lies a row higher on the screen, its tip short of the snow row by one.
    static func skis(_ m: inout Moves, heading: Double, tip: Double = skiSnow) {
        bootsOn(&m)
        let b = bootsInBox(m), far = abs(heading) > 0.3 ? 1.0 : 0.0
        ski(&m, "skiL", boot: b.back, heading: heading, tip: tip - (heading < 0 ? far : 0))
        ski(&m, "skiR", boot: b.front, heading: heading, tip: tip - (heading > 0 ? far : 0))
    }

    /// A shoulder in his box after the drawing's moves: the front one, or the back.
    static func shoulder(_ m: Moves, front isFront: Bool) -> CGPoint {
        let face = ManFigure.man.first { $0.name == "face" }!
        return inBox(ManFigure.moved(isFront ? fS : bS, by: m["face"] ?? PartMove(), pivot: face.pivot))
    }

    /// An arm and its pole, in his box: the hand `out` pixels out from the shoulder (away from his body: to the right
    /// for his front arm) and `down` pixels down, and the pole's tip at `tip`, given the same way from the hand;
    /// `planted` sets the tip on the snow row `tip.down` instead, `tip.out` out from the hand.
    static func arm(
        _ m: inout Moves, front isFront: Bool, out: Double, down: Double, tip: (out: Double, down: Double),
        planted: Bool = false
    ) {
        let s = shoulder(m, front: isFront), sign = isFront ? 1.0 : -1.0
        let hand = CGPoint(x: s.x + sign * out, y: s.y + down)
        let end = CGPoint(x: hand.x + sign * tip.out, y: planted ? tip.down : hand.y + tip.down)
        grip(&m, isFront ? front : back, from: isFront ? fS : bS, at: fromBox(hand.x, hand.y))
        pole(&m, isFront ? "poleR" : "poleL", hand: fromBox(hand.x, hand.y), tip: fromBox(end.x, end.y))
    }

    /// A frame of the run, facing right: skis at `degrees` on the screen and the lean `lean`, −2…2, positive to the
    /// screen's right (`ManHeadings`). He leans into the turn from the boots up, his legs angled and his body over
    /// them, and sinks in his knees the more he leans. His cap is a pixel to the outside of a lean, as if it lagged.
    /// Leaning one step the inner pole reaches forward to its plant on the snow beside his skis' tips and the outer
    /// arm goes out; two steps, deepest in the turn, the inner hand is low by his hip with the pole passing back, and
    /// the outer arm is out wide. Upright, both poles trail out at his sides.
    static func carve(degrees: Double, lean: Int) -> FigurePose {
        let heading = degrees * .pi / 180, k = Double(lean), steps = abs(k)
        // The side he leans to, and whether that is his front arm's: the inner arm is that side's.
        let side = k > 0 ? 1.0 : -1.0, innerIsFront = k > 0
        var m = Moves()
        stance(&m, crouch: [-0.7, 0.4, 1.0][Int(steps)], apart: 0.2 + 0.15 * steps, legs: 0.22 * k, lean: 0.05 * k, shift: 1.3 * k)
        skis(&m, heading: heading)
        // The poles trail behind him: their tips back from the way he goes.
        let trail = -sin(heading) * 2.0
        switch steps {
        case 0:
            for isFront in [true, false] {
                let sign = isFront ? 1.0 : -1.0
                arm(&m, front: isFront, out: 1.4, down: 3.9, tip: (out: 2.6 + sign * trail, down: skiSnow - 2.5),
                    planted: true)
            }
        case 1:
            arm(&m, front: innerIsFront, out: 2.6, down: 2.9,
                tip: (out: 2.0 + side * sin(heading) * 2.0, down: skiSnow - 1.0), planted: true)
            arm(&m, front: !innerIsFront, out: 3.4, down: 1.9, tip: (out: 2.8 - side * trail, down: skiSnow - 3.0),
                planted: true)
        default:
            arm(&m, front: innerIsFront, out: 1.2, down: 4.2, tip: (out: 3.6 + side * trail, down: boots.y + 0.5),
                planted: true)
            arm(&m, front: !innerIsFront, out: 4.0, down: 0.6, tip: (out: 2.4 - side * trail, down: skiSnow - 3.5),
                planted: true)
        }
        if lean != 0 { add(&m, capParts, dx: -side * pixel) }
        return pose(m)
    }

    /// The run's frames in `ManHeadings.table(.ski)`'s order. A frame whose heading is to the left, or straight on
    /// with a lean to the left, is the mirror of its pair's drawing, so the two are each other's mirror to the pixel.
    static var run: [FigurePose] {
        ManHeadings.table(.ski).map { entry in
            let mirror = entry.heading < 0 || (entry.heading == 0 && entry.lean < 0)
            let drawn = carve(degrees: abs(entry.heading), lean: mirror ? -entry.lean : entry.lean)
            return mirror ? mirrored(drawn) : drawn
        }
    }

    static var ski: [FigurePose] {
        // The tuck: down on his knees as far as they go, his hands together under his chin over his face, and the
        // poles under his arms, out behind him to their baskets at his shoulders; the skis at you.
        var tuck = Moves()
        stance(&tuck, crouch: 1.7, apart: 0.25)
        add(&tuck, ManFigure.upper, dy: 0.6)
        skis(&tuck, heading: 0)
        let chin = inBox(ManFigure.moved(p(10, 11.0), by: tuck["face"]!, pivot: p(10, 7.7)))
        grip(&tuck, front, from: p(13.0, 12.6), at: fromBox(chin.x + 0.6, chin.y + 0.4), front: true)
        grip(&tuck, back, from: p(7.0, 12.6), at: fromBox(chin.x - 0.6, chin.y + 0.4), front: true)
        let side = chin.y + 1.6
        pole(&tuck, "poleL", hand: fromBox(chin.x - 2.0, side), tip: fromBox(chin.x - 8.0, side - 2.6))
        pole(&tuck, "poleR", hand: fromBox(chin.x + 2.0, side), tip: fromBox(chin.x + 8.0, side - 2.6))

        // In the air: his knees drawn up, the skis level under him and turned a little across, clear of the snow, his
        // arms out.
        var air = Moves()
        stance(&air, crouch: 0.6, apart: 0.3)
        skis(&air, heading: 0.95, tip: skiSnow - 2.5)
        arm(&air, front: true, out: 3.8, down: 0.4, tip: (out: 2.6, down: 5.4))
        arm(&air, front: false, out: 3.8, down: 0.4, tip: (out: 2.6, down: 5.4))

        // The landing: down on deep knees, his legs apart and his arms forward and out, the poles out at his sides.
        var land = Moves()
        stance(&land, crouch: 1.8, apart: 0.45)
        skis(&land, heading: 0)
        arm(&land, front: true, out: 2.6, down: 2.6, tip: (out: 3.2, down: 5.0))
        arm(&land, front: false, out: 2.6, down: 2.6, tip: (out: 3.2, down: 5.0))

        // The pole push he starts with: bent over a little, both poles planted on the snow beside his skis' fronts
        // and his arms pushing down on them; his skis already across the slope, as they lay where he stepped into
        // them and as the ride's first stretch has them (`crest`).
        var push = Moves()
        stance(&push, crouch: 1.1, apart: 0.25)
        add(&push, ManFigure.upper, dy: 0.4)
        skis(&push, heading: crest)
        arm(&push, front: true, out: 1.6, down: 4.0, tip: (out: 1.4, down: skiSnow - 2.5), planted: true)
        arm(&push, front: false, out: 1.6, down: 4.0, tip: (out: 1.4, down: skiSnow - 2.5), planted: true)

        // The stop: a plough, his knees in and his legs wide, the skis' tips together before him and their tails
        // out, and his poles planted out at his sides.
        var stop = Moves()
        stance(&stop, crouch: 1.0, apart: 0.8)
        add(&stop, ["legL"], rotation: 0.12)
        add(&stop, ["legR"], rotation: -0.12)
        standOnBoots(&stop)
        bootsOn(&stop)
        let b = bootsInBox(stop)
        ski(&stop, "skiL", boot: b.back, toward: 10.0)
        ski(&stop, "skiR", boot: b.front, toward: 13.0)
        arm(&stop, front: true, out: 2.4, down: 3.2, tip: (out: 2.8, down: skiSnow - 3.0), planted: true)
        arm(&stop, front: false, out: 2.4, down: 3.2, tip: (out: 2.8, down: skiSnow - 3.0), planted: true)

        // The air and the glide off the lift each come twice, the second mirrored (`ManSki.airBack`,
        // `ManSki.glideOffBack`): a key cannot turn him, so a ride facing one way that flies or glides the other has
        // its skis point the way he goes.
        return run + [pose(tuck), pose(air), mirrored(pose(air)), pose(land), pose(push), pose(stop)] + lift
            + [glideOff, mirrored(glideOff)] + binding + poles
            + onSnow + eave + tricks + landings
    }
}

/// The rest of his day on skis: the button lift seen from behind, the glide off it, the binding, his poles, the pair laid
/// on the snow, each a frame of `ski` named by `ManSki`; and `skiCarry`, the walk with the pair under his arm and the
/// wall's frames, named by `ManSkiCarry`. In every frame of `ski` his boots stand on `boots`, as in the run, so a step
/// from one to the next never moves his feet.
extension ManFigure.Drawings {
    /// How far apart his legs stand in the binding's, the poles' and the snow's frames, each way, in points.
    static let bindingApart = 0.35

    /// A prop at a point of his box, its origin on that point, turned and stretched.
    static func prop(
        _ m: inout Moves, _ name: String, at: CGPoint, rotation: Double = 0, scaleY: Double = 1, front: Bool = false,
        back: Bool = false
    ) {
        let o = fromBox(at.x, at.y)
        m[name] = PartMove(dx: o.x, dy: o.y, rotation: rotation, scaleY: scaleY, front: front, back: back)
    }

    /// The pair as he carries it, level and seen from the side, its middle at `at` in his box and its tips turned
    /// `rotation` radians down from the way he faces. It is drawn over his body, and under a hand moved `over` it.
    static func pairFlat(_ m: inout Moves, at: CGPoint, rotation: Double = 0) {
        prop(&m, "pairFlat", at: at, rotation: rotation)
        prop(&m, "pairFlatBinding", at: at, rotation: rotation)
    }

    /// The pair standing on its tails at `foot` in his box, `tall` pixels up to its tips, its top leaned `lean`
    /// radians toward the screen's right; `back` draws it behind him.
    static func pairUpright(_ m: inout Moves, foot: CGPoint, tall: Double, lean: Double = 0, back: Bool = false) {
        prop(&m, "pairUpright", at: foot, rotation: lean, scaleY: tall / 21, back: back)
        prop(&m, "pairUprightBinding", at: foot, rotation: lean, scaleY: tall / 21, back: back)
    }

    /// One of his hands at a point of his box, the front one or the back, its arm from its shoulder at rest or from
    /// `from`; `over` draws the arm over his face and what he holds.
    static func hand(_ m: inout Moves, front isFront: Bool, at: CGPoint, from: CGPoint? = nil, over: Bool = false) {
        grip(&m, isFront ? front : back, from: from ?? (isFront ? fS : bS), at: fromBox(at.x, at.y), front: over)
    }

    /// His back hand at `at` with both poles in it, held together, hanging down at his side and a little out to their
    /// tips `drop` pixels under it; held together they read as one, as they do in a hand at a distance.
    static func polesAtSide(_ m: inout Moves, at: CGPoint, drop: Double) {
        hand(&m, front: false, at: at)
        for name in ["poleL", "poleR"] {
            pole(&m, name, hand: fromBox(at.x, at.y), tip: fromBox(at.x - 1.0, at.y + drop))
        }
    }

    /// The lift's rod from its button at `button`, in his box, up to `ManSki.rodTop`, whose pixel it covers.
    static func rod(_ m: inout Moves, button: CGPoint) {
        let top = CGPoint(x: Double(ManSki.rodTop.x) + 0.5, y: Double(ManSki.rodTop.y) + 0.5)
        let dx = top.x - button.x, dy = top.y - button.y, length = hypot(dx, dy)
        // A third of a pixel past the top's middle, so the top pixel is the rod's whatever its slant.
        let reach = (length + 0.35) / length
        prop(&m, "rod", at: button, rotation: atan2(dx, -dy), scaleY: length * reach / 20, front: true)
        prop(&m, "button", at: button, front: true)
    }

    /// Where his legs meet his body in his box, between them: the middle of his legs' tops, a pixel under.
    static func crotch(_ m: Moves) -> CGPoint {
        func top(_ name: String) -> CGPoint {
            let part = ManFigure.man.first { $0.name == name }!
            return inBox(ManFigure.moved(part.pivot, by: m[name] ?? PartMove(), pivot: part.pivot))
        }
        let l = top("legL"), r = top("legR")
        return CGPoint(x: (l.x + r.x) / 2, y: (l.y + r.y) / 2 + 1.0)
    }

    /// Seen from behind on the lift: his face hidden and the back of his head in its place, so the frame has no face
    /// and no eyes (`ManFigure.seenFromBehind`); and his skis under him pointing away up the line, up the screen and
    /// against the way he faces, behind his legs, their tails toward you and to his front side. A ride faces the way
    /// it comes down, so it rides the lift up the other way: mirrored as it rides, the skis point up the way he goes,
    /// as `airBack` and `glideOffBack` do (judge 3's correction 5: pointing the way he faced, they slid 40° across
    /// his way all the way up).
    static func fromBehind(_ m: inout Moves) {
        let face = ManFigure.man.first { $0.name == "face" }!
        let middle = ManFigure.moved(face.pivot, by: m["face"] ?? PartMove(), pivot: face.pivot)
        m["face", default: PartMove()].hidden = true
        m["nape"] = PartMove(dx: middle.x, dy: middle.y, back: true)
        bootsOn(&m)
        let b = bootsInBox(m)
        // Their tails reach toward you under his boots, eight rows and more, so he stands on two skis in a track
        // (judge 1, correction 4: at four they were two red points); their fronts are behind him.
        let heading = -160 * Double.pi / 180
        ski(&m, "skiL", boot: b.back, heading: heading, tip: boots.y - 6, tail: 8.5)
        ski(&m, "skiR", boot: b.front, heading: heading, tip: boots.y - 6, tail: 8.5)
    }

    /// The button lift, seen from behind, ridden as one rides a real one: he takes the rod with his front hand, the button still at his side; rides standing
    /// straight and leaning a little back, the button between his legs, the rod going up from there past his shoulder
    /// to the hanger, his back hand with both poles at his side; and lets go, the button out from between his legs and
    /// his hand open.
    static var lift: [FigurePose] {
        func frame(_ stage: Int) -> FigurePose {
            var m = Moves()
            stance(&m, crouch: 0.1, apart: 0.45)
            fromBehind(&m)
            if stage == 1 {
                // Riding he stands straight and leans a little back against the pull: seen from behind, his head comes
                // back toward you, so it sits a little lower on his shoulders, and his cap shows more of its top.
                add(&m, ["nape"] + capParts, dy: 0.7)
                cap(&m, scaleY: 1.06)
            }
            let c = crotch(m), s = shoulder(m, front: true), back = shoulder(m, front: false)
            polesAtSide(&m, at: CGPoint(x: back.x - 1.6, y: back.y + 3.6), drop: 6.5)
            let top = CGPoint(x: Double(ManSki.rodTop.x) + 0.5, y: Double(ManSki.rodTop.y) + 0.5)
            switch stage {
            case 0:
                // The button hangs at his front hip, the rod in his hand over his shoulder.
                let button = CGPoint(x: c.x + 5.5, y: c.y - 0.5)
                rod(&m, button: button)
                let k = 0.45
                let at = CGPoint(x: button.x + (top.x - button.x) * k, y: button.y + (top.y - button.y) * k)
                hand(&m, front: true, at: at, over: true)
            case 1:
                rod(&m, button: c)
                let k = 0.42
                hand(&m, front: true, at: CGPoint(x: c.x + (top.x - c.x) * k, y: c.y + (top.y - c.y) * k), over: true)
            default:
                // Let go: the rod springs up and away, its button up by his shoulder, his front hand down and out.
                rod(&m, button: CGPoint(x: s.x + 6.0, y: s.y - 1.0))
                hand(&m, front: true, at: CGPoint(x: s.x + 3.2, y: s.y + 3.4))
            }
            return pose(m)
        }
        return (0..<3).map(frame)
    }

    /// Gliding off the lift at the top onto the crest: turned toward you again, upright, his skis as far across as the
    /// run's widest, his front arm out for balance and both poles in his back hand, trailing.
    static var glideOff: FigurePose {
        var m = Moves()
        stance(&m, crouch: -0.4, apart: 0.25)
        skis(&m, heading: crest)
        let s = shoulder(m, front: true), b = shoulder(m, front: false)
        hand(&m, front: true, at: CGPoint(x: s.x + 3.6, y: s.y + 1.6))
        polesAtSide(&m, at: CGPoint(x: b.x - 2.0, y: b.y + 3.2), drop: 7.0)
        return pose(m)
    }

    /// He stands in his ski boots with his legs `bindingApart`, upright or crouched by `crouch`.
    static func inBoots(_ m: inout Moves, crouch c: Double = 0) {
        stance(&m, crouch: c, apart: bindingApart)
        bootsOn(&m)
    }

    /// How many rows he lifts a foot in the binding, its knee coming up with it (judge 1, correction 8: at one row
    /// the step did not read).
    static let footLift = 2.5

    /// One of his feet lifted `footLift` rows straight up, with its boot: the foot he steps into his binding with, or
    /// out.
    static func lifted(_ m: inout Moves, front isFront: Bool) {
        add(&m, [isFront ? "legR" : "legL", isFront ? "bootR" : "bootL"], dy: -footLift * pixel)
        // Up by his body's hem, the boot is in front of it, as a knee brought up is.
        m[isFront ? "bootR" : "bootL"]?.front = true
    }

    /// How far a boot tips in the binding, in radians: toe down as he sets it into the toe piece, or heel up as he
    /// frees it, a pixel at its end.
    static let bootTip = 0.35

    /// One of his boots tipped by a pixel at one end, about a corner of its sole so its sole's span across stays: toe
    /// down (`toe`), its outer side raised about its inner corner; or heel up, its inner side raised about its outer
    /// corner.
    static func tipped(_ m: inout Moves, front isFront: Bool, toe: Bool) {
        let name = isFront ? "bootR" : "bootL"
        guard let move = m[name] else { return }
        // Outward is the screen's right for his front boot; the corner is half the boot's width out or in.
        let outward = isFront ? 1.0 : -1.0, half = 1.6 * pixel
        let corner = CGPoint(x: move.dx + (toe ? -outward : outward) * half, y: move.dy)
        let angle = (toe ? -outward : outward) * bootTip
        let v = CGPoint(x: move.dx - corner.x, y: move.dy - corner.y).applying(CGAffineTransform(rotationAngle: angle))
        m[name]?.dx = corner.x + v.x
        m[name]?.dy = corner.y + v.y
        m[name]?.rotation += angle
    }

    /// The binding, a foot at a time, the skis lying where the pair was laid, across the slope (`crest`); his poles
    /// planted out at his sides to lean on, and his body two pixels over the foot he stands on as the other comes up
    /// with its knee:
    /// - stepping in: his front boot lifted and tipped toe down into the toe piece; then its heel pressed down, his
    ///   weight over it and his body a row lower with the press, as his back boot is lifted and tipped toe down in
    ///   turn;
    /// - stepping out: his front boot lifted heel up as his front pole presses the binding free behind it; then it is
    ///   down out of it, flat, as his back boot comes up heel first, freed by his back pole.
    static var binding: [FigurePose] {
        enum Boot { case flat, toeIn, heelUp }
        func frame(front: Boot, back: Boot, dip: Bool = false) -> FigurePose {
            var m = Moves()
            inBoots(&m, crouch: 0.5 + (dip ? pixel : 0))
            skis(&m, heading: crest)
            // Over the foot that stands: the back one while the front is up, the front one while the back is.
            let weight = front != .flat ? -2.0 : back != .flat ? 2.0 : 0
            if weight != 0 { leaned(&m, 0, dx: weight * pixel) }
            let b = bootsInBox(m)
            for (side, state) in [(true, front), (false, back)] {
                if state == .heelUp {
                    // The pole's tip at the back of the boot's binding, behind the boot, up the screen.
                    let boot = side ? b.front : b.back
                    arm(&m, front: side, out: 0.6, down: 3.4, tip: (out: 0, down: 0), planted: true)
                    let s = shoulder(m, front: side)
                    let handAt = CGPoint(x: s.x + (side ? 0.6 : -0.6), y: s.y + 3.4)
                    pole(&m, side ? "poleR" : "poleL", hand: fromBox(handAt.x, handAt.y),
                         tip: fromBox(boot.x + (side ? 1.0 : -1.0), boot.y - 1.6))
                    // Its tip is behind the boot, so the boot is drawn over it.
                    m[side ? "poleR" : "poleL"]?.back = true
                } else {
                    arm(&m, front: side, out: 2.2, down: 3.0, tip: (out: 2.6, down: skiSnow - 3.0), planted: true)
                }
            }
            for (side, state) in [(true, front), (false, back)] where state != .flat {
                lifted(&m, front: side)
                tipped(&m, front: side, toe: state == .toeIn)
            }
            return pose(m)
        }
        return [
            frame(front: .toeIn, back: .flat), frame(front: .flat, back: .toeIn, dip: true),
            frame(front: .heelUp, back: .flat), frame(front: .flat, back: .heelUp),
        ]
    }

    /// Where his poles stand in the snow at the crest, in his box: the column of their shafts, held together, at his
    /// front hand's reach, their tips on the row his boots stand on. The theme stands its poles there.
    static let polesStand = (x: 23.5, y: boots.y)

    /// His poles: taking them from where they stand in the snow beside him, his front hand on their grips; and
    /// setting them there, his hand pushing them down into the snow.
    static var poles: [FigurePose] {
        func frame(_ planting: Bool) -> FigurePose {
            var m = Moves()
            inBoots(&m)
            let s = shoulder(m, front: true)
            let standing = polesStanding(planting: planting)
            hand(&m, front: true, at: standing.grip)
            m.merge(standing.poles) { _, pole in pole }
            hand(&m, front: false, at: CGPoint(x: shoulder(m, front: false).x - 0.6, y: s.y + 3.6))
            return pose(m)
        }
        return [frame(false), frame(true)]
    }

    /// His poles standing in the snow at `polesStand` with his front hand on their grips, as `poles` draws them: where
    /// the hand is, in his box, and the two poles' moves; `planting` pushes them down into the snow, his hand lower.
    /// Both in one hand, two shafts a pixel apart at the snow and three at the grips (judge 1, correction 9: held as
    /// one they read as a post), as the theme's pair standing there has them.
    static func polesStanding(planting: Bool) -> (grip: CGPoint, poles: Moves) {
        var m = Moves()
        inBoots(&m)
        let s = shoulder(m, front: true)
        let grip = CGPoint(x: polesStand.x - 0.7, y: s.y + (planting ? 2.2 : 0.4))
        let tipY = polesStand.y + (planting ? 0.6 : 0.0)
        var poles = Moves()
        for (name, side) in [("poleL", -1.0), ("poleR", 1.0)] {
            pole(&poles, name, hand: fromBox(polesStand.x + 2 * side, grip.y), tip: fromBox(polesStand.x + side, tipY))
        }
        return (grip, poles)
    }

    /// The pair and the snow, where he steps into it: crouched low with the pair already turned as it lies, across the
    /// slope (`crest`), held by its tails behind his boots, a row over the snow where the binding's skis lie, about to
    /// set it down; standing, his hands free, the pair laid (the theme's plate shows it from the tick he lets go, the
    /// binding's skis' pixels); and picking it up from there, half risen, the pair two rows up and still across, before
    /// he turns it level under his arm.
    static var onSnow: [FigurePose] {
        func holding(crouch c: Double, up: Double) -> Moves {
            var m = Moves()
            inBoots(&m, crouch: c)
            // The pair as it lies, across the slope, lifted `up` rows whole so it keeps its shape.
            skis(&m, heading: crest)
            add(&m, ["skiL", "skiR"], dy: -up * pixel)
            let b = bootsInBox(m)
            // His hands on the tails, behind his boots, over the rows his boots stand in, drawn over him so they show.
            hand(&m, front: true, at: CGPoint(x: b.front.x + 1.2, y: b.front.y - 2.6 - up), over: true)
            hand(&m, front: false, at: CGPoint(x: b.back.x - 1.2, y: b.back.y - 2.6 - up), over: true)
            return m
        }
        var down = holding(crouch: 1.7, up: 1)
        add(&down, ManFigure.upper, dy: 0.5)

        var laid = Moves()
        inBoots(&laid)
        let fs = shoulder(laid, front: true), bs = shoulder(laid, front: false)
        hand(&laid, front: true, at: CGPoint(x: fs.x + 1.2, y: fs.y + 3.8))
        hand(&laid, front: false, at: CGPoint(x: bs.x - 1.2, y: bs.y + 3.8))

        let up = holding(crouch: 1.0, up: 2)
        return [pose(down), pose(laid), pose(up)]
    }

    /// Where the pair stands at his front side by the wall, in his box facing right: its tails' middle, on the bottom
    /// of the row his feet stand on in `skiCarry`; how tall it is, as tall as a frame holds it over his box, its red 28
    /// rows (the wall's pair in `things.js` is 30, and the theme draws it to this); and how far its top leans, as the
    /// wall's pair leans (3 in 31), mirrored because he faces left at the wall and the frame is drawn facing right. It
    /// stands a pixel clear of his face's side, so his hand on it keeps clear of a wide face's eye.
    static let wallFoot = CGPoint(x: 23.0, y: 21.1)
    static let wallTall = 28.2
    static let wallLean = -atan(3.0 / 31.0)

    /// The wall, as `skiCarry`'s last two frames: taking the pair from it, his front hand on it halfway up; and leaning
    /// it there, his hand high on it as he lets it rest. It stands at his side as it stands against the wall, its full
    /// length and its lean, so it leaves the wall and comes back to it on a tick without changing.
    static var atWall: [Moves] {
        [(up: 10.0, from: fS), (up: 17.0, from: fU)].map { up, from in
            var m = Moves()
            bootsOn(&m)
            // The pair stands against the wall, behind him, so his cap is over its edge and his hand on it.
            pairUpright(&m, foot: wallFoot, tall: wallTall, lean: wallLean, back: true)
            // His front hand on the pair's near ski, over it, so it shows on the pair.
            let edge = CGPoint(
                x: wallFoot.x + sin(wallLean) * up - 2.5 * cos(wallLean) + 1.5, y: wallFoot.y - cos(wallLean) * up)
            hand(&m, front: true, at: edge, from: from, over: true)
            let b = shoulder(m, front: false)
            hand(&m, front: false, at: CGPoint(x: b.x - 1.2, y: b.y + 3.8))
            return m
        }
    }

    /// Walking with his skis under his arm, frames 0 and 1
    /// the walk's legs, 2 standing with them and 3 the turn's step, and then the wall's (`atWall`): the pair held
    /// together, level, tips forward, at his hip under his front arm, his hand on it. It rides still while his legs
    /// walk, so the pair does not bob: `ManFigure.poses` passes in `walk`'s frames, and only their legs are taken.
    static func skiCarry(_ walkFrames: [FigurePose]) -> [FigurePose] {
        let walk = walkFrames.map { frame in
            FigurePose(parts: frame.parts.filter { ["legL", "legR"].contains($0.key) })
        }
        var turn = Moves()
        add(&turn, ["legL"], dx: 0.6)
        add(&turn, ["legR"], dx: -0.6)
        let legs = walk.map(\.parts) + [Moves(), turn]
        return legs.enumerated().map { i, base in
            var m = base
            // The walk's bob: in its second frame his face and body are a row down, and the pair under his arm with
            // them (judge 1, correction 7).
            let bob = i == 1 ? 1.0 : 0
            if bob != 0 { add(&m, ManFigure.upper, dy: bob * pixel) }
            bootsOn(&m)
            if i == 3 {
                // The turn: square to you, swinging the pair round end on before him, his front hand on its middle.
                let at = CGPoint(x: 11.5, y: 16.0)
                // Drawn over his arm, so all of it shows, with his hand behind its middle.
                prop(&m, "pairEnd", at: at, front: true)
                hand(&m, front: true, at: CGPoint(x: at.x, y: at.y))
                let b = shoulder(m, front: false)
                hand(&m, front: false, at: CGPoint(x: b.x - 1.0, y: b.y + 3.6))
            } else {
                let at = CGPoint(x: 13.0, y: 16.0 + bob)
                pairFlat(&m, at: at)
                // His front arm over the pair, from his shoulder down across it to his hand on its lower edge, holding
                // it to him (judge 1, correction 7: a hand on its upper edge left the bar unbroken). The hand is back
                // by his side, behind his middle, so he clamps the pair under his arm rather than holding it out
                // before him.
                hand(&m, front: true, at: CGPoint(x: at.x - 2.5, y: at.y + 0.6), over: true)
                let b = shoulder(m, front: false)
                hand(&m, front: false, at: CGPoint(x: b.x - 1.0, y: b.y + 3.6))
            }
            return pose(m)
        } + atWall.map(pose)
    }
}

/// Carrying a thing of the theme's: `hold`, with it in his arms before his chest, and `lead`, leading it beside him by one hand on it (a
/// bicycle by its handlebar). Each is the walk's two frames, standing and the turn's step, as `skiCarry` is, and in
/// each his front hand is on the pixel the thing's grip is laid on (`ManHold.hand`, `ManLead.hand`). The thing is
/// not in his frames: the engine lays it at that pixel, over him in his arms and behind him when he leads it.
extension ManFigure.Drawings {
    /// The legs of the walk's two frames, which `ManFigure.poses` passes in, then standing and the turn's step, feet
    /// together; in the walk's second frame his upper half is a row down, as the walk bobs.
    static func carryingLegs(_ walkFrames: [FigurePose]) -> [Moves] {
        var turn = Moves()
        add(&turn, ["legL"], dx: 0.6)
        add(&turn, ["legR"], dx: -0.6)
        let legs = walkFrames.map { frame in frame.parts.filter { ["legL", "legR"].contains($0.key) } } + [Moves(), turn]
        return legs.enumerated().map { i, legs in
            var m = legs
            if i == 1 { add(&m, ManFigure.upper, dy: pixel) }
            return m
        }
    }

    /// The middle of a pixel of his box.
    static func centre(of pixel: (x: Int, y: Int)) -> CGPoint {
        CGPoint(x: Double(pixel.x) + 0.5, y: Double(pixel.y) + 0.5)
    }

    /// With a thing in his arms [judges 1 and 2, rounds 1 and 2]: the engine draws it over him at his front side,
    /// over his body's edge. His near forearm reaches across it to his hand on its far edge, drawn after it; his back
    /// arm is behind his body, so his belly is plain, its hand out at the thing's near edge low by his belly, which the
    /// engine also draws after it, so two hands hold it. Square to you in the turn, the thing stands behind his middle
    /// (the engine draws it behind him there), his hands out at either side of his body.
    static func inHisArms(_ walkFrames: [FigurePose]) -> [FigurePose] {
        carryingLegs(walkFrames).enumerated().map { i, legs in
            let grip = centre(of: ManHold.hand[i])
            return upright(legs) { m in
                if i == ManHold.turn {
                    // His arms behind his body, so his belly is plain, their hands out at either side of it.
                    hand(&m, front: true, at: grip)
                    hand(&m, front: false, at: CGPoint(x: Double(ManSprites.pointSize.width) - grip.x, y: grip.y))
                } else {
                    hand(&m, front: true, at: grip, over: true)
                    let bob = i == 1 ? 1.0 : 0
                    hand(&m, front: false, at: CGPoint(x: 18.5, y: 17.5 + bob))
                }
            }
        }
    }

    /// Leading a thing beside him by one hand [judge 1, round 1, correction 2]: leaning back a little toward it, his
    /// front arm raised from under his face's side up and ahead to its handlebar, and his back arm hanging at his
    /// side. The engine draws the thing over him but for his hand, so the hand lies on the bar. In the turn his legs
    /// come together and his hand stays on the bar, so the thing keeps its place for the turn's tick.
    static func ledBeside(_ walkFrames: [FigurePose]) -> [FigurePose] {
        carryingLegs(walkFrames).enumerated().map { i, legs in
            var m = legs
            leaned(&m, -0.1, dx: -0.3)
            let grip = centre(of: ManLead.hand[i])
            return upright(m) { m in
                hand(&m, front: true, at: grip, from: fU)
                let b = shoulder(m, front: false)
                hand(&m, front: false, at: CGPoint(x: b.x - 1.0, y: b.y + 3.6))
            }
        }
    }
}

/// The roof's frames: `skiBack`, the walk with the pair and the poles on his back and the hand-overs that put them there
/// and take them off (`ManSkiBack`); the climb up a ladder seen from behind, `ladder`, and the same with the load on his
/// back, `ladderCarry`; and in `ski` the sink at the eave and the push off it (`ManSki.eaveSink`, `ManSki.eavePop`).
/// The load is carried as skis are on a pack, seen from the front: the tails at his hips and the tips apart over his cap
/// (the research's picture of a pack carry, "Skidor på ryggen, stegen och taket"), the poles with them and a strap
/// across him; a part of its own, drawn behind him from the front and over his back from behind.
extension ManFigure.Drawings {
    /// The load's parts. `ladderCarry` is `ladder` with these added and nothing else changed.
    static let backLoad = ["pairBack", "polesBack", "strap"]

    /// The two skis of the load, from the middle of each tail to the middle of its tip, in pixels of his box from the
    /// load's origin, the middle between his hips (`backAt`): the tails four out at his hips, the tips twenty-two rows
    /// up and twelve out, over his cap's sides.
    static let backPair: [(tail: CGPoint, tip: CGPoint)] = [
        (CGPoint(x: -4, y: 0), CGPoint(x: -12, y: -23)), (CGPoint(x: 4, y: 0), CGPoint(x: 12, y: -23)),
    ]

    /// The two poles of the load, together inside the front side's ski, their grips up by its tip.
    static let backPoles: [(grip: CGPoint, tip: CGPoint)] = [
        (CGPoint(x: 8.5, y: -21), CGPoint(x: 1.5, y: 1)), (CGPoint(x: 9.5, y: -21), CGPoint(x: 2.5, y: 1)),
    ]

    /// The strap, from his front shoulder down across him to his back hip.
    static let backStrap = (from: CGPoint(x: 4.5, y: -5.5), to: CGPoint(x: -4, y: 0.5))

    /// Where the load's origin is in his box standing: between his hips.
    static let backAt = CGPoint(x: 11.5, y: 18.0)

    /// The load on his back, `down` pixels lower than standing (a bob, a crouch): behind him seen from the front, over
    /// his back seen from behind.
    static func backLoad(_ m: inout Moves, down: Double = 0, fromBehind: Bool = false) {
        for name in backLoad {
            prop(&m, name, at: CGPoint(x: backAt.x, y: backAt.y + down), back: !fromBehind)
        }
    }

    /// The body's bob in a drawing, in whole pixels of his box: how far his body is moved down.
    static func bob(_ m: Moves) -> Double { ((m["body"]?.dy ?? 0) / pixel).rounded() }

    /// With the pair and the poles on his back: the walk's two frames, standing and the turn's step, his front hand on
    /// the strap at his chest; and then the hand-overs (`ManSkiBack`).
    static func skiBack(_ walkFrames: [FigurePose]) -> [FigurePose] {
        let walk = carryingLegs(walkFrames).enumerated().map { i, legs -> FigurePose in
            var m = legs
            bootsOn(&m)
            backLoad(&m, down: bob(m))
            if i == 3 {
                reach(&m, front, from: fS, to: p(15.1, 14.8))
                reach(&m, back, from: bS, to: p(4.9, 14.8))
            } else {
                // His front hand on the strap over his chest, a thumb under it, as one walks with a load.
                let s = shoulder(m, front: true)
                hand(&m, front: true, at: CGPoint(x: s.x - 2.2, y: s.y + 2.6), over: true)
            }
            return pose(m)
        }
        return walk + backHandOvers
    }

    /// The pair under his front arm as `skiCarry` stands with it, his front hand on it.
    static func underArm(_ m: inout Moves) {
        let at = CGPoint(x: 13.0, y: 16.0)
        pairFlat(&m, at: at)
        hand(&m, front: true, at: CGPoint(x: at.x - 2.5, y: at.y + 0.6), over: true)
    }

    /// His poles standing in the snow at his back side, his back hand on them: `polesStanding` drawn the other way, so
    /// the pixels are those of the poles he takes at his front side, mirrored.
    static func polesAtBack(_ m: inout Moves, planting: Bool) {
        let standing = polesStanding(planting: planting)
        let width = Double(ManSprites.pointSize.width)
        // Over the pair's tails, which pass his hand there, so the hand shows on the poles.
        hand(&m, front: false, at: CGPoint(x: width - standing.grip.x, y: standing.grip.y), over: true)
        m.merge(mirrored(FigurePose(parts: standing.poles)).parts) { _, pole in pole }
    }

    /// The pair stood on its tails at his front side, his front hand on it at his shoulder's height, as at the wall.
    static func pairAtSide(_ m: inout Moves) {
        pairUpright(&m, foot: wallFoot, tall: wallTall, lean: wallLean, back: true)
        let up = 12.0
        let edge = CGPoint(
            x: wallFoot.x + sin(wallLean) * up - 2.5 * cos(wallLean) + 1.5, y: wallFoot.y - cos(wallLean) * up)
        hand(&m, front: true, at: edge, over: true)
    }

    /// Both hands over his cap, on the pair standing behind him and the poles beside it, as he hoists them onto his
    /// back or takes them off it.
    static func overHead(_ m: inout Moves) {
        pairUpright(&m, foot: CGPoint(x: 11.5, y: 16.0), tall: 23.0, back: true)
        overhead(&m, front, grip: 1.6)
        overhead(&m, back, grip: 1.6)
        let hands = ManFigure.hands(in: FigurePose(parts: m)), b = inBox(hands[.back]!)
        for (name, dx) in [("poleL", 0.0), ("poleR", 1.0)] {
            pole(&m, name, hand: fromBox(b.x - 1.0 + dx, b.y), tip: fromBox(b.x - 2.0 + dx, b.y + 17.0))
            m[name]?.back = true
        }
    }

    /// The hand-overs, in `ManSkiBack`'s order.
    static var backHandOvers: [FigurePose] {
        func frame(_ build: (inout Moves) -> Void) -> FigurePose {
            var m = Moves()
            bootsOn(&m)
            build(&m)
            return pose(m)
        }
        let takePoles = frame { m in
            underArm(&m)
            polesAtBack(&m, planting: false)
        }
        // Up: the pair stood up at his side, the poles lifted from the snow in his back hand; both over his head; and
        // the load settled on his back with a bob of his knees, both hands at the strap.
        let atSide = frame { m in
            pairAtSide(&m)
            let b = shoulder(m, front: false)
            // Lifted clear of the snow, their tips over his feet's row: the pair stands up to the frame's top.
            polesAtSide(&m, at: CGPoint(x: b.x - 2.8, y: b.y + 1.4), drop: 6.0)
        }
        let hoist = frame { m in overHead(&m) }
        let settle = frame { m in
            crouch(&m, pixel)
            backLoad(&m, down: 1)
            let s = shoulder(m, front: true)
            hand(&m, front: true, at: CGPoint(x: s.x - 2.0, y: s.y + 2.4), over: true)
            hand(&m, front: false, at: CGPoint(x: s.x - 6.0, y: s.y + 4.8), over: true)
        }
        let plantPoles = frame { m in
            underArm(&m)
            polesAtBack(&m, planting: true)
        }
        return [takePoles, atSide, hoist, settle, hoist, atSide, plantPoles]
    }

    /// Seen from behind on a ladder: his face hidden and the back of his head in its place, as on the lift, his boots
    /// on and no skis under them.
    static func ladderBack(_ m: inout Moves) {
        let face = ManFigure.man.first { $0.name == "face" }!
        let middle = ManFigure.moved(face.pivot, by: m["face"] ?? PartMove(), pivot: face.pivot)
        m["face", default: PartMove()].hidden = true
        m["nape"] = PartMove(dx: middle.x, dy: middle.y, back: true)
        bootsOn(&m)
    }

    /// Climbing a ladder, seen from behind, a hand and the other foot up a rung together: his front hand reaching over
    /// his cap to the rail as his back foot comes up; then both hands on the rails at his cap's top and both feet on a
    /// rung, a pixel higher as he steps up; and the same with the other hand and foot. Facing the ladder, his lower hand
    /// is hidden behind him, and only the hand over his cap shows. His hands are on the rungs two pixels either side of
    /// his middle (`overhead`), inside a ladder's rails.
    static var ladder: [FigurePose] {
        func climbing(_ isFront: Bool) -> FigurePose {
            var m = Moves()
            ladderBack(&m)
            // The foot up on the next rung, its boot over his body's hem so the step shows.
            lifted(&m, front: !isFront)
            overhead(&m, isFront ? front : back, grip: 3.2)
            reach(&m, isFront ? back : front, from: isFront ? bS : fS, to: p(isFront ? 7.6 : 12.4, 12.2))
            return pose(m)
        }
        func up() -> FigurePose {
            var m = Moves()
            crouch(&m, -pixel)
            ladderBack(&m)
            overhead(&m, front, grip: 0.4)
            overhead(&m, back, grip: 0.4)
            return pose(m)
        }
        let a = climbing(true), b = up()
        return [a, b, mirrored(a), b]
    }

    /// `ladder` with the load on his back, over it, as it rises and falls with his body.
    static var ladderCarry: [FigurePose] {
        ladder.map { frame in
            var m = frame.parts
            backLoad(&m, down: bob(m), fromBehind: true)
            return FigurePose(parts: m, faceShift: frame.faceShift)
        }
    }

    /// At the eave: sunk on deep knees with his arms swung back, the poles trailing up behind him past his cap; and the
    /// push off it, his legs long, his arms thrown forward and out at his shoulders' height, the poles hanging from
    /// them, and his skis' tips lifting off the edge, out over it rather than up.
    static var eave: [FigurePose] {
        var sink = Moves()
        stance(&sink, crouch: 1.8, apart: 0.25)
        add(&sink, ManFigure.upper, dy: 0.4)
        skis(&sink, heading: 0)
        arm(&sink, front: true, out: 2.4, down: 4.0, tip: (out: 4.0, down: -9.0))
        arm(&sink, front: false, out: 2.4, down: 4.0, tip: (out: 4.0, down: -9.0))
        var pop = Moves()
        stance(&pop, crouch: -0.6, apart: 0.25)
        skis(&pop, heading: 0, tip: skiSnow - 2.0)
        arm(&pop, front: true, out: 3.6, down: -0.4, tip: (out: 1.6, down: 6.5))
        arm(&pop, front: false, out: 3.6, down: -0.4, tip: (out: 1.6, down: 6.5))
        return [pose(sink), pose(pop)]
    }
}

/// The tricks in the air and the landings after them, frames of `ski` named by `ManSki` after the push off the eave,
/// drawn after the research's key poses ("Tricken som nyckelposer") and what tells them apart at his size ("Vad ögat
/// skiljer på i 22 pixlar"): each family changes his silhouette before any detail does. The held tricks (the grab, the
/// spread eagle, the big grab) are shapes of their own; the spin keeps his body and sends the skis round under him like
/// a propeller, his face giving way to the back of his head for the half of the turn his back is to us; the flip turns
/// the whole of him, tucked, in the picture's plane; the cork lays his body on its side for the skis to go round.
///
/// In the air his knees come up under him and his body stays where it is on the run, so his boots rise and the ride's
/// lift alone says how high he is; these frames are held by his box, not by his feet. The landings stand his boots on
/// `boots`, as every frame on the snow does. His poles are in his hands in all of them.
extension ManFigure.Drawings {
    /// His knees drawn up by `k` points: his legs shortened from their tops, so his body stays and his boots rise.
    static func kneesUp(_ m: inout Moves, _ k: Double) {
        for leg in ["legL", "legR"] {
            let s = m[leg]?.scaleY ?? 1
            m[leg, default: PartMove()].scaleY = s * (3.3 * s - k) / (3.3 * s)
        }
    }

    /// The body in the air: standing on skis as on the run, upright, his legs `apart`, then his knees drawn up by
    /// `knees` and his body lowered by `fold` toward them, his boots on his feet.
    static func airBody(_ m: inout Moves, knees: Double, fold: Double = 0, apart: Double = 0.3) {
        stance(&m, crouch: 0.2, apart: apart)
        kneesUp(&m, knees)
        if fold != 0 { add(&m, ManFigure.upper, dy: fold) }
        bootsOn(&m)
    }

    /// How much longer a ski is drawn in the air than standing on the snow pointing at you: under him in a spin the
    /// run's skis were lost (the sketch's weakest trick, the design's "Ej verifierat"), so in the air they reach this
    /// many pixels from the boot to the tip, and `airTail` back to the tail.
    static let airAhead = 9.0, airTail = 4.0

    /// A ski in the air under the boot at `boot` (in his box), pointing at `heading` on the screen as a hand on a map
    /// (0 straight down at you, π/2 to the screen's right, π away up the screen): its tip `ahead` pixels from the boot
    /// and its tail `behind` pixels back, drawn behind him unless `over`.
    static func airSki(
        _ m: inout Moves, _ name: String, boot: CGPoint, heading: Double, ahead: Double = airAhead,
        behind: Double = airTail, over: Bool = false
    ) {
        let along = CGPoint(x: sin(heading), y: cos(heading))
        let tip = CGPoint(x: boot.x + along.x * ahead, y: boot.y + along.y * ahead)
        let origin = fromBox(tip.x, tip.y)
        m[name] = PartMove(
            dx: origin.x, dy: origin.y, rotation: -heading, scaleY: (ahead + behind) / 4, front: over, back: !over)
    }

    /// How much shorter a ski is drawn pointing at you or away than across, as the spin sees it from the landing: the
    /// research's "Framifrån är skidorna korta vid 0° och 180° och i full längd vid 90° och 270°".
    static let spinForeshortening = 0.55

    /// Both skis parallel at `heading` as the spin sees them, each under its boot: as long as `airAhead` and `airTail`
    /// across, shorter toward you and away (`spinForeshortening`); turned across, the two lie `apart` rows from each
    /// other, the far one higher, so the pair reads as two.
    static func airSkis(_ m: inout Moves, heading: Double, apart: Double = 2.0) {
        let b = bootsInBox(m), across = abs(sin(heading)) * apart / 2
        let (backDy, frontDy) = sin(heading) >= 0 ? (across, -across) : (-across, across)
        // The heading and the length the ski has on the screen once its run toward you or away is shortened.
        let x = sin(heading), y = cos(heading) * spinForeshortening
        let seen = atan2(x, y), length = hypot(x, y)
        airSki(&m, "skiL", boot: CGPoint(x: b.back.x, y: b.back.y + backDy), heading: seen, ahead: airAhead * length,
               behind: airTail * length)
        airSki(&m, "skiR", boot: CGPoint(x: b.front.x, y: b.front.y + frontDy), heading: seen,
               ahead: airAhead * length, behind: airTail * length)
    }

    /// A hand at a point of his box with its pole, the pole's tip `tip` away from the hand, both in pixels of his box.
    static func handAndPole(_ m: inout Moves, front isFront: Bool, at h: CGPoint, tip: CGPoint, over: Bool = false) {
        hand(&m, front: isFront, at: h, over: over)
        pole(&m, isFront ? "poleR" : "poleL", hand: fromBox(h.x, h.y), tip: fromBox(h.x + tip.x, h.y + tip.y))
    }

    /// The tricks, in `ManSki`'s order from `grabIn`.
    static var tricks: [FigurePose] {
        [grabIn, grab, spreadIn, spread] + spin + flip + cork + [holdIn, holdTails]
    }

    // MARK: The grab, the spread eagle, the big grab

    /// The mute, in the air: his knees up and his body folded down to them, his skis crossed under him in an X, and
    /// his front hand down across his legs on the ski from his back foot, in front of its binding; his back arm out
    /// for balance, its pole trailing out.
    static var grab: FigurePose {
        var m = Moves()
        airBody(&m, knees: 1.6, fold: 1.0)
        let b = bootsInBox(m)
        airSki(&m, "skiL", boot: b.back, heading: 0.78, ahead: 8.0, behind: 7.0, over: true)
        airSki(&m, "skiR", boot: b.front, heading: -0.78, ahead: 8.0, behind: 7.0, over: true)
        let on = CGPoint(x: b.back.x + sin(0.78) * 4.0, y: b.back.y + cos(0.78) * 4.0)
        handAndPole(&m, front: true, at: on, tip: CGPoint(x: 5.5, y: -4.0), over: true)
        let s = shoulder(m, front: false)
        handAndPole(&m, front: false, at: CGPoint(x: s.x - 5.0, y: s.y - 1.0), tip: CGPoint(x: -3.0, y: 6.0))
        return pose(m)
    }

    /// Into the mute: his knees coming up and the skis turning in toward the cross, his front hand reaching down.
    static var grabIn: FigurePose {
        var m = Moves()
        airBody(&m, knees: 0.9, fold: 0.5)
        let b = bootsInBox(m)
        airSki(&m, "skiL", boot: b.back, heading: 0.4, ahead: 8.5, behind: 5.0)
        airSki(&m, "skiR", boot: b.front, heading: -0.4, ahead: 8.5, behind: 5.0)
        let s = shoulder(m, front: true)
        handAndPole(&m, front: true, at: CGPoint(x: s.x - 0.5, y: s.y + 5.5), tip: CGPoint(x: 5.0, y: -2.0), over: true)
        let t = shoulder(m, front: false)
        handAndPole(&m, front: false, at: CGPoint(x: t.x - 4.0, y: t.y + 1.0), tip: CGPoint(x: -3.0, y: 6.0))
        return pose(m)
    }

    /// The spread eagle: a star, his legs out wide to his sides and his skis pointing out from them, his arms up and
    /// out and his poles out past his hands.
    static func spreadFrame(_ k: Double) -> FigurePose {
        var m = Moves()
        stance(&m, crouch: 0.2 - 0.6 * k, apart: 0.3 + 0.9 * k)
        add(&m, ["legL"], rotation: 0.55 * k)
        add(&m, ["legR"], rotation: -0.55 * k)
        bootsOn(&m)
        let b = bootsInBox(m), out = 0.35 + 0.9 * k
        airSki(&m, "skiL", boot: b.back, heading: -out, ahead: 8.0, behind: 3.5)
        airSki(&m, "skiR", boot: b.front, heading: out, ahead: 8.0, behind: 3.5)
        for isFront in [true, false] {
            let s = shoulder(m, front: isFront), sign = isFront ? 1.0 : -1.0
            // Out past his face's side, under his cap's brim, so his hands show.
            let h = CGPoint(x: s.x + sign * (3.5 + 3.0 * k), y: s.y - 0.5 - 2.5 * k)
            handAndPole(&m, front: isFront, at: h, tip: CGPoint(x: sign * (1.5 + 2.5 * k), y: 5.0 - 10.0 * k))
        }
        return pose(m)
    }

    static var spreadIn: FigurePose { spreadFrame(0.45) }
    static var spread: FigurePose { spreadFrame(1.0) }

    /// The big grab, held long: his knees up and kicked out to his front side, his skis brought up steep across the
    /// front of him, their tips low at his back side and their tails up past his front side by his shoulder, his front
    /// hand on the tails there; his back arm out wide with its pole. `k` from 0, the skis under him as in the air, to
    /// 1, the grab held.
    static func tailGrab(_ k: Double) -> FigurePose {
        var m = Moves()
        airBody(&m, knees: 1.0 + 0.6 * k, fold: 0.3 * k)
        add(&m, ["legL", "legR"], rotation: -0.5 * k)
        bootsOn(&m)
        let b = bootsInBox(m)
        // The tails' end, out past his front shoulder, and the skis from there down through his boots to their tips.
        let s = shoulder(m, front: true)
        let tail = CGPoint(x: s.x + 3.0 + 3.5 * k, y: s.y + 4.0 - 9.0 * k)
        let heading = atan2(b.front.x - tail.x, b.front.y - tail.y)
        let behind = hypot(b.front.x - tail.x, b.front.y - tail.y)
        airSki(&m, "skiR", boot: b.front, heading: heading, ahead: 6.0, behind: behind, over: true)
        airSki(&m, "skiL", boot: CGPoint(x: b.back.x, y: b.back.y + 1.5), heading: heading, ahead: 6.0,
               behind: behind - 1.0, over: true)
        handAndPole(&m, front: true, at: CGPoint(x: tail.x - 0.5, y: tail.y + 1.5), tip: CGPoint(x: 3.0, y: 6.0), over: true)
        let t = shoulder(m, front: false)
        handAndPole(&m, front: false, at: CGPoint(x: t.x - 5.0, y: t.y - 1.0 - 2.0 * k), tip: CGPoint(x: -4.0, y: 5.0))
        return pose(m)
    }

    static var holdIn: FigurePose { tailGrab(0.4) }
    static var holdTails: FigurePose { tailGrab(1.0) }

    // MARK: The spin

    /// The spin's air body, seen from the front or from behind: his knees a little up and his arms in close, the poles
    /// hanging from his hands out and down at his sides; and his skis at `heading` under him.
    static func spinBody(heading: Double, fromBehind: Bool) -> Moves {
        var m = Moves()
        airBody(&m, knees: 1.0)
        if fromBehind {
            let face = ManFigure.man.first { $0.name == "face" }!
            let middle = ManFigure.moved(face.pivot, by: m["face"] ?? PartMove(), pivot: face.pivot)
            m["face", default: PartMove()].hidden = true
            m["nape"] = PartMove(dx: middle.x, dy: middle.y, back: true)
        }
        airSkis(&m, heading: heading)
        for isFront in [true, false] {
            let s = shoulder(m, front: isFront), sign = isFront ? 1.0 : -1.0
            handAndPole(&m, front: isFront, at: CGPoint(x: s.x + sign * 1.8, y: s.y + 3.4), tip: CGPoint(x: sign * 3.5, y: 5.5))
        }
        return m
    }

    /// The spin: from the front his skis at 0°, 45°, 90° and 135° under him, then from behind at 180° to 315°. Played
    /// in order he turns one way, backwards the other.
    static var spin: [FigurePose] {
        let front = [0.0, 45, 90, 135].map { pose(spinBody(heading: $0 * .pi / 180, fromBehind: false)) }
        let back = [180.0, 225, 270, 315].map { pose(spinBody(heading: $0 * .pi / 180, fromBehind: true)) }
        return front + back
    }

    // MARK: The flip

    /// His tuck, before the flip turns it: knees up to his chest, his body folded down onto them, both hands on his
    /// shins with the poles out at his sides, and his skis across under him, the pair the way it lies in a flip seen
    /// from the side. Drawn the same on both sides of his middle, so the flip's back half is its front half drawn the
    /// other way; his eyes drawn in, since the faces cannot turn.
    static var flipTuckMoves: Moves {
        var m = Moves()
        airBody(&m, knees: 1.8, fold: 0.8, apart: 0.35)
        let b = bootsInBox(m)
        airSki(&m, "skiL", boot: CGPoint(x: b.back.x, y: b.back.y + 0.5), heading: .pi / 2, ahead: 6.0, behind: 5.0,
               over: true)
        airSki(&m, "skiR", boot: CGPoint(x: b.front.x, y: b.front.y + 0.5), heading: -.pi / 2, ahead: 6.0, behind: 5.0,
               over: true)
        for isFront in [true, false] {
            let sign = isFront ? 1.0 : -1.0
            let shin = CGPoint(x: (isFront ? b.front.x : b.back.x) + sign * 1.5, y: b.back.y - 2.0)
            handAndPole(&m, front: isFront, at: shin, tip: CGPoint(x: sign * 5.0, y: -3.0), over: true)
        }
        // Centred on his box's middle across, so turning it about that middle and drawing it the other way agree.
        return m
    }

    /// The tuck as a drawing, upright: what the flip turns.
    static var flipTuck: FigurePose { FigurePose(parts: flipTuckMoves) }

    /// The tuck turned by `angle` about its own middle, his eyes drawn in.
    static func flipped(_ angle: Double) -> FigurePose {
        let m = flipTuckMoves
        let pose = FigurePose(parts: m)
        let rig = ManFigure.rig(for: pose)
        let b = (try? FigureRaster.bounds(rig, pose: pose)) ?? .zero
        let c = CGPoint(x: middle.x, y: b.midY)
        var t = turned(m, angle, about: c, rig: rig)
        eyes(&t, shut: false)
        return FigurePose(parts: t)
    }

    /// The flip, 45° to 315°: the first four turned, the last three the first three drawn the other way.
    static var flip: [FigurePose] {
        let first = (1...4).map { flipped(Double($0) * .pi / 4) }
        return first + [mirrored(first[2]), mirrored(first[1]), mirrored(first[0])]
    }

    // MARK: The cork

    /// The cork: the spin's body laid on its side, his head to the screen's right and his feet low to the left, the
    /// skis across his legs in the first and out past his feet in the second, so as they go round they sweep past at
    /// his body's height.
    static var cork: [FigurePose] {
        [CGFloat.pi / 2, 0].map { heading in
            let m = spinBody(heading: heading, fromBehind: false)
            let pose = FigurePose(parts: m)
            let rig = ManFigure.rig(for: pose)
            let b = (try? FigureRaster.bounds(rig, pose: pose)) ?? .zero
            var t = turned(m, -1.2, about: CGPoint(x: middle.x, y: b.midY), rig: rig)
            eyes(&t, shut: false)
            return FigurePose(parts: t)
        }
    }

    // MARK: The landings

    /// The landings, in `ManSki`'s order from `landDeep`: deep in his knees and squashed, his legs wide and his arms
    /// forward and out; a hand down in the snow at his back side, leaning on it, and coming up off it; and sitting
    /// back, his skis' tips up off the snow and his arms thrown up and out.
    static var landings: [FigurePose] {
        var deep = Moves()
        stance(&deep, crouch: 2.2, apart: 0.6)
        cap(&deep, scaleY: 0.85)
        skis(&deep, heading: 0)
        arm(&deep, front: true, out: 3.6, down: 1.6, tip: (out: 4.0, down: 3.0))
        arm(&deep, front: false, out: 3.6, down: 1.6, tip: (out: 4.0, down: 3.0))

        func handDown(_ up: Double) -> FigurePose {
            var m = Moves()
            stance(&m, crouch: 1.9 - 0.6 * up, apart: 0.5, lean: -0.12 * (1 - up), shift: -1.2 * (1 - up))
            skis(&m, heading: 0)
            let b = bootsInBox(m)
            handAndPole(&m, front: false, at: CGPoint(x: b.back.x - 7.0, y: b.back.y - 2.5 - 2.0 * up),
                        tip: CGPoint(x: -5.0, y: 1.0 - 2.0 * up))
            let s = shoulder(m, front: true)
            handAndPole(&m, front: true, at: CGPoint(x: s.x + 4.0, y: s.y - 3.0), tip: CGPoint(x: 4.0, y: 4.0))
            return pose(m)
        }

        var back = Moves()
        stance(&back, crouch: 1.0, apart: 0.4)
        skis(&back, heading: 0, tip: skiSnow - 2.0)
        let s = shoulder(back, front: true), t = shoulder(back, front: false)
        handAndPole(&back, front: true, at: CGPoint(x: s.x + 3.0, y: s.y - 6.0), tip: CGPoint(x: 3.0, y: 6.0))
        handAndPole(&back, front: false, at: CGPoint(x: t.x - 5.0, y: t.y + 1.0), tip: CGPoint(x: -4.0, y: -4.0))
        return [pose(deep), handDown(0), handDown(1), pose(back)]
    }
}
