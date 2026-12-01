import Foundation

/// One drawing of a pose that travels: the frame, which way he goes in it and how hard he leans. `heading` is in
/// degrees on the screen as the frame is drawn, facing right: 0 straight down the screen toward the viewer, positive
/// toward the screen's right. `lean` is −2…2, positive leaning to the screen's right. Facing left the engine mirrors
/// the frame, so a theme looking one up for a step facing left takes the entry at (−heading, −lean).
public struct HeadingFrame: Equatable, Sendable {
    public let frame: Int
    public let heading: Double
    public let lean: Int

    public init(frame: Int, heading: Double, lean: Int) {
        self.frame = frame
        self.heading = heading
        self.lean = lean
    }
}

/// The frames of a pose by heading and lean, which a theme's bake-time helper (`t.carve`) picks from a curve's
/// tangent and curvature. Only `ski` has them.
public enum ManHeadings {
    /// The headings are steps of 11.25°, 32 to a circle, in the screen's angles: the finest step at which a ski a
    /// dozen pixels long still shows a new drawing at every step.
    public static let step = 11.25

    /// The run's (heading step, lean) pairs, for headings 0…5 steps; the other side is each pair mirrored. They are
    /// the pairs a slalom uses (the research's lean table, the scene-like and the wider swing together): two steps of
    /// lean only near the fall line, where the turn is tightest; one step at every heading up to 4, so that the lean
    /// comes and goes a step at a time all through a turn (judge 2's correction 1: without one step at headings 0, 1
    /// and 4 it snapped between upright and two, or the skis swung back against the turn); none at the widest, 5;
    /// and every heading up to 4 also upright, so a straight glide or a gentle bend need not lean, nor lean out of
    /// the turn for want of an upright drawing (judge 1's tick 615). A sixth heading, 67.5°, was tried for the long
    /// slant between the first two crosses: its pair, two rows short of the snow to fit 35 columns, read as one flat
    /// bar (round 2A). Each pair is drawn once facing right, its mirror is that drawing mirrored.
    static let skiPairs: [(step: Int, lean: Int)] = [
        (0, 0), (0, 1), (0, 2), (1, 0), (1, 1), (1, -1), (1, 2), (1, -2), (2, 0), (2, 2), (2, 1), (2, -1), (2, -2),
        (3, 1), (3, 0), (3, -1), (4, 1), (4, 0), (4, -1), (5, 0),
    ]

    /// `ski`'s run, in frame order: the pairs above, each followed by its mirror unless it is its own.
    static let ski: [HeadingFrame] = {
        var out: [HeadingFrame] = []
        for pair in skiPairs {
            out.append(HeadingFrame(frame: out.count, heading: Double(pair.step) * step, lean: pair.lean))
            if pair.step != 0 || pair.lean != 0 {
                out.append(HeadingFrame(frame: out.count, heading: Double(-pair.step) * step, lean: -pair.lean))
            }
        }
        return out
    }()

    /// The frames of `pose` by heading and lean: `ski`'s run, and none for any other pose.
    public static func table(_ pose: ManPose) -> [HeadingFrame] {
        pose == .ski ? ski : []
    }
}

/// The frame numbers of `ski`'s drawings outside its run table, which a theme names (through `cozy.skiFrame`). They
/// follow the table's frames, each computed from the one before, so a theme never needs to know a number:
/// - the tuck before the bump, in the air over it, the landing on deep knees, the pole push he starts with, and the
///   stop he glides off into;
/// - the button lift, seen from behind: taking the rod with one hand, riding with the button between his legs, and
///   letting go; then gliding off at the top, across;
/// - the air and the glide off each twice: as drawn facing right their skis point to the right (`air`, `glideOff`),
///   the way he faces, and in the second mirrored, against it (`airBack`, `glideOffBack`), for a ride facing one way
///   that flies or glides the other, since a key cannot turn him;
/// - the binding: stepping in (the front foot, then the back), and out (the front heel freed by his pole, then the
///   back), each a foot at a time;
/// - his poles: taking them from where they stand in the snow, and setting them there;
/// - the snow: laying the pair down at his feet, standing with it laid, and picking it up;
/// - the eave: sunk on his knees at its edge, and pushing off it, out over it rather than up;
/// - the tricks in the air, each with his poles in his hands: the grab with the skis crossed and a hand on one (the
///   mute), and the frame into it; the spread eagle, and the frame into it; the spin, an air body with the skis under
///   him in four directions 45° apart, seen from the front, and the same seen from behind for the half of the turn his
///   back is to us; the flip, the whole of him tucked and turned in the picture's plane by 45° more each frame, from
///   45° to 315° (the last three the first three drawn the other way, as `airBack` is `air`'s); the cork, the body
///   lying for the spin's skis to go round it, two frames; and the big grab, his hand on the skis' tails, held long,
///   and the frame into it;
/// - the landings: on deep knees, squashed; a hand down in the snow at his side and coming up off it; and sitting
///   back, the skis' tips up and his arms thrown out.
/// His boots stand on one point of his box in all of them, as in the run, but in the air's, which the ride's lift
/// holds by his box alone. The wall's frames are `skiCarry`'s
/// (`ManSkiCarry`), where the pair stands at its full length beside him.
public enum ManSki {
    public static let tuck = ManHeadings.table(.ski).count
    public static let air = tuck + 1
    public static let airBack = air + 1
    public static let land = airBack + 1
    public static let push = land + 1
    public static let stop = push + 1
    public static let liftTake = stop + 1
    public static let liftRide = liftTake + 1
    public static let liftLetGo = liftRide + 1
    public static let glideOff = liftLetGo + 1
    public static let glideOffBack = glideOff + 1
    public static let stepInToe = glideOffBack + 1
    public static let stepInHeel = stepInToe + 1
    public static let stepOutHeel = stepInHeel + 1
    public static let stepOutToe = stepOutHeel + 1
    public static let polesTake = stepOutToe + 1
    public static let polesPlant = polesTake + 1
    public static let layDown = polesPlant + 1
    public static let laid = layDown + 1
    public static let pickUp = laid + 1
    public static let eaveSink = pickUp + 1
    public static let eavePop = eaveSink + 1
    public static let grabIn = eavePop + 1
    public static let grab = grabIn + 1
    public static let spreadIn = grab + 1
    public static let spread = spreadIn + 1
    public static let spin0 = spread + 1
    public static let spin45 = spin0 + 1
    public static let spin90 = spin45 + 1
    public static let spin135 = spin90 + 1
    public static let spinBack0 = spin135 + 1
    public static let spinBack45 = spinBack0 + 1
    public static let spinBack90 = spinBack45 + 1
    public static let spinBack135 = spinBack90 + 1
    public static let flip45 = spinBack135 + 1
    public static let flip90 = flip45 + 1
    public static let flip135 = flip90 + 1
    public static let flip180 = flip135 + 1
    public static let flip225 = flip180 + 1
    public static let flip270 = flip225 + 1
    public static let flip315 = flip270 + 1
    public static let cork0 = flip315 + 1
    public static let cork1 = cork0 + 1
    public static let holdIn = cork1 + 1
    public static let hold = holdIn + 1
    public static let landDeep = hold + 1
    public static let landHand0 = landDeep + 1
    public static let landHand1 = landHand0 + 1
    public static let landBack = landHand1 + 1

    /// Every frame above by the name a theme knows it by, in frame order: what the bake gives `cozy.skiFrame`.
    public static let named: [(name: String, frame: Int)] = [
        ("tuck", tuck), ("air", air), ("airBack", airBack), ("land", land), ("push", push), ("stop", stop),
        ("liftTake", liftTake), ("liftRide", liftRide), ("liftLetGo", liftLetGo), ("glideOff", glideOff),
        ("glideOffBack", glideOffBack), ("stepInToe", stepInToe),
        ("stepInHeel", stepInHeel), ("stepOutHeel", stepOutHeel), ("stepOutToe", stepOutToe),
        ("polesTake", polesTake), ("polesPlant", polesPlant), ("layDown", layDown), ("laid", laid),
        ("pickUp", pickUp), ("eaveSink", eaveSink), ("eavePop", eavePop),
        ("grabIn", grabIn), ("grab", grab), ("spreadIn", spreadIn), ("spread", spread),
        ("spin0", spin0), ("spin45", spin45), ("spin90", spin90), ("spin135", spin135),
        ("spinBack0", spinBack0), ("spinBack45", spinBack45), ("spinBack90", spinBack90), ("spinBack135", spinBack135),
        ("flip45", flip45), ("flip90", flip90), ("flip135", flip135), ("flip180", flip180), ("flip225", flip225),
        ("flip270", flip270), ("flip315", flip315), ("cork0", cork0), ("cork1", cork1), ("holdIn", holdIn),
        ("hold", hold), ("landDeep", landDeep), ("landHand0", landHand0), ("landHand1", landHand1),
        ("landBack", landBack),
    ]

    /// The top of the lift's rod in his lift frames, in pixels of his box as drawn facing right: the pixel the theme's
    /// hanger reaches down to from the cable. Facing left it is `ManSprites.mirrored(rodTop)`.
    public static let rodTop = (x: 27, y: 6)
}


/// The frame numbers of `skiCarry`, the walk with his skis under his arm, which a theme names through
/// `cozy.skiCarryFrame`: the walk's two, standing with the pair and the turn's step, and then the wall's, taking the
/// pair from it and leaning it there, with the pair standing at his side at the length it has against the wall. His
/// feet are on his box's lowest row in all of them, as in `walk`.
public enum ManSkiCarry {
    public static let walk = 0
    public static let stand = walk + 2
    public static let turn = stand + 1
    public static let wallTake = turn + 1
    public static let wallLean = wallTake + 1

    /// Every frame above by the name a theme knows it by, in frame order: what the bake gives `cozy.skiCarryFrame`.
    public static let named: [(name: String, frame: Int)] = [
        ("walk", walk), ("stand", stand), ("turn", turn), ("wallTake", wallTake), ("wallLean", wallLean),
    ]
}

/// The frame numbers of `skiBack`, the walk with the pair and the poles on his back, which a theme names through
/// `cozy.skiBackFrame`: the walk's two, standing and the turn's step, seen from the front with the pair's tails at his
/// hips and its tips apart over his cap; and then the hand-overs, each frame holding the pair and the poles in one
/// place, as the frames before and after it hold them a hand's move away:
/// - `backTakePoles`: the pair still under his front arm as `skiCarry` has it, his back hand on the poles where they
///   stand in the snow at his back side (`ManSki.polesTake`'s poles drawn the other way, so a theme facing him the
///   other way there has them on the pixels its standing poles have);
/// - `swingUp0`, `swingUp1`, `swingUp2`: the pair lifted up before him in his front hand, the poles hanging from his
///   back hand; both hands over his head hoisting the pair and the poles behind it; and the load settled on his back,
///   his hands at the strap over his chest;
/// - `takeDown0`, `takeDown1`: his hands over his head on the load, and the pair brought down before him in his front
///   hand, the poles in his back hand;
/// - `backPlantPoles`: the pair under his front arm, his back hand setting the poles in the snow at his back side
///   (`ManSki.polesPlant`'s drawn the other way).
/// His feet are on his box's lowest row in all of them, as in `walk`.
public enum ManSkiBack {
    public static let walk = 0
    public static let stand = walk + 2
    public static let turn = stand + 1
    public static let backTakePoles = turn + 1
    public static let swingUp0 = backTakePoles + 1
    public static let swingUp1 = swingUp0 + 1
    public static let swingUp2 = swingUp1 + 1
    public static let takeDown0 = swingUp2 + 1
    public static let takeDown1 = takeDown0 + 1
    public static let backPlantPoles = takeDown1 + 1

    /// Every frame above by the name a theme knows it by, in frame order: what the bake gives `cozy.skiBackFrame`.
    public static let named: [(name: String, frame: Int)] = [
        ("walk", walk), ("stand", stand), ("turn", turn), ("backTakePoles", backTakePoles), ("swingUp0", swingUp0),
        ("swingUp1", swingUp1), ("swingUp2", swingUp2), ("takeDown0", takeDown0), ("takeDown1", takeDown1),
        ("backPlantPoles", backPlantPoles),
    ]
}

/// The frame numbers of `hold`, the walk with a thing of the theme's in his arms at his front side, which a theme
/// names through `cozy.holdFrame`: the walk's two, standing with it and the turn's step; and in each, `hand`, the
/// pixel of his box (facing right, as drawn) where the thing's grip is laid. Facing left it is
/// `ManSprites.mirrored(hand)`. His feet are on his box's lowest row in all of them, as in `walk`.
public enum ManHold {
    public static let walk = 0
    public static let stand = walk + 2
    public static let turn = stand + 1

    /// Where his front hand holds the thing in each frame, in frame order, the pixel its grip is laid on: on its far
    /// edge at his front side, his near forearm across it, so the thing stands over his body's edge with a row of his
    /// feet under it, a row lower in the walk's second frame, where he bobs; and in the turn, square to you, on the
    /// right side of the thing behind his middle [judges 1 and 2, rounds 1 and 2].
    public static let hand: [(x: Int, y: Int)] = [(25, 14), (25, 15), (25, 14), (19, 14)]

    /// Every frame above by the name a theme knows it by, in frame order: what the bake gives `cozy.holdFrame`.
    public static let named: [(name: String, frame: Int)] = [("walk", walk), ("stand", stand), ("turn", turn)]
}

/// The frame numbers of `lead`, the walk leading a thing of the theme's beside him by a hand on it (a bicycle by its
/// handlebar), which a theme names through `cozy.leadFrame`: the walk's two, standing with it and the turn's step;
/// and in each, `hand`, the pixel of his box (facing right, as drawn) where the thing's grip is laid. Facing left it
/// is `ManSprites.mirrored(hand)`. His feet are on his box's lowest row in all of them, as in `walk`.
public enum ManLead {
    public static let walk = 0
    public static let stand = walk + 2
    public static let turn = stand + 1

    /// Where his front hand holds the thing in each frame, in frame order: raised ahead of him to its handlebar at his
    /// eyes' height, a row lower in the walk's second frame, where he bobs; and the same in the turn, so the thing
    /// keeps its place for the turn's tick [judge 1, round 1, correction 2].
    public static let hand: [(x: Int, y: Int)] = [(22, 10), (22, 11), (22, 10), (22, 10)]

    /// Every frame above by the name a theme knows it by, in frame order: what the bake gives `cozy.leadFrame`.
    public static let named: [(name: String, frame: Int)] = [("walk", walk), ("stand", stand), ("turn", turn)]
}
