import Foundation

/// The klump's poses. In `watch` it sits on the stone and looks down at his line as he fishes; in `lean` it leans
/// against him as he looks at the stars.
public enum KlumpPose: String, CaseIterable, Sendable {
    case rest, hop, float, hang, drop, sleep, watch, lean
}

/// The man and his klump as `cozydev-theme man` baked them from their shapes, at a pixel a point. The app draws
/// these sheets on every screen, a Retina screen showing each pixel as 2 × 2 (Checkpoint A, 2026-11-09). Only these
/// pixels ship; the shapes stay in ThemeKit.
public enum ManSprites {
    /// His box in points, which places and moves him. He is drawn 1.15 times the appendix's size (Checkpoint A,
    /// 2026-11-09), so the appendix's 20 × 19 pt box is 23 × 22. A frame's sprite holds this box, and a pose that
    /// reaches out (a raised arm, the cap held up) is larger, starting at its frame's `origin`.
    public static let pointSize = (width: 23, height: 22)
    /// The largest sprite a frame of his may have: his box with 6 pt free on either side and 8 pt above, which the
    /// bake keeps every pose inside.
    public static let maxSprite = (width: 35, height: 30)
    /// How far under his box a frame of his may reach: his skis pointing at you, before his feet on its lowest row
    /// (`ski`). His overlay leaves this much room under his box (`FigurePadding.man`), and the bake keeps every frame
    /// inside it.
    public static let reachBelow = 9

    /// A point of a frame, in pixels of his box facing right, as it is when he faces left: mirrored about his box's
    /// middle.
    public static func mirrored(_ p: (x: Int, y: Int)) -> (x: Int, y: Int) {
        (pointSize.width - 1 - p.x, p.y)
    }
    /// The klump's box in points. It is drawn 1.15 times the appendix's size, as he is: 10.35 pt wide and 10.9 pt tall
    /// with its ball, and the box holds every pose of it (the drop is stretched to 13.3 pt) with its outline and its
    /// whole glow around it: over 2 pt free on either side and below, and at the top room for the drop's ball.
    public static let klumpPointSize = (width: 15, height: 19)
    /// Where the klump stands in its box, in points: the middle of its foot. Every pose but `hang` stands here.
    public static let klumpFeet = (x: 7.5, y: 16.0)
    /// Where the klump hangs from in its box, in points: the top of its ball, in `hang`.
    public static let klumpHangTop = (x: 7.5, y: 2.0)

    /// The palette indices the sheets are baked with. Index 0 is transparent.
    public enum Index {
        public static let outline: UInt8 = 1
        public static let capShadow: UInt8 = 2, cap: UInt8 = 3, capHi: UInt8 = 4
        /// The spots of the night's three star groups are 5, 6 and 7.
        public static let spots: ClosedRange<UInt8> = 5...7
        public static let spotShadow: UInt8 = 8
        public static let faceShadow: UInt8 = 9, face: UInt8 = 10, faceHi: UInt8 = 11
        public static let eye: UInt8 = 12
        public static let bodyShadow: UInt8 = 13, body: UInt8 = 14, bodyHi: UInt8 = 15
        /// The skis' own three, after the cap's five inks (`CapEffects.Ink`), so they do not take his body's blue.
        public static let skiShadow: UInt8 = 21, ski: UInt8 = 22, skiHi: UInt8 = 23

        /// The klump's own sheet.
        public enum Klump {
            public static let outline: UInt8 = 1
            public static let shadow: UInt8 = 2, body: UInt8 = 3, hi: UInt8 = 4
            public static let eye: UInt8 = 5, stem: UInt8 = 6, ball: UInt8 = 7, gloss: UInt8 = 8
            /// The faint glow round it, partly transparent.
            public static let glow: UInt8 = 9
        }
    }

    /// The frames of a pose. A pose without its own drawing yet shows `stand`.
    public static func frames(_ pose: ManPose) -> [ManFrame] {
        man[pose.rawValue] ?? man[ManPose.stand.rawValue] ?? []
    }

    /// A moment's frames, `moment-<case>` in his sheet, each held for `momentHolds[moment.rawValue]`.
    public static func moment(_ moment: ManMoment) -> [ManFrame] {
        man[momentPrefix + moment.rawValue] ?? []
    }

    /// The moments' frames are named `moment-<case>` in the man's sheet.
    public static let momentPrefix = "moment-"

    /// The klump's frames of a pose. A pose without its own drawing shows `rest`.
    public static func klumpFrames(_ pose: KlumpPose) -> [ManFrame] {
        klump[pose.rawValue] ?? klump[KlumpPose.rest.rawValue] ?? []
    }

    /// How many of a pose's frames its clock steps through when no frame is held: all of them, but for `skiCarry`,
    /// whose clock walks its two walk frames and never reaches the stand, the turn or the frames at the wall, `skiBack`,
    /// whose clock walks its two and never reaches the stand, the turn or the hand-overs, and `hold` and `lead`, whose
    /// clocks walk theirs and never reach the stand or the turn. The ladder's climb steps through all its frames.
    public static func cycle(_ pose: ManPose) -> Int {
        let count = max(frames(pose).count, 1)
        switch pose {
        case .skiCarry: return min(count, ManSkiCarry.walk + 2)
        case .skiBack: return min(count, ManSkiBack.walk + 2)
        case .hold: return min(count, ManHold.walk + 2)
        case .lead: return min(count, ManLead.walk + 2)
        default: return count
        }
    }

    /// Frames a second: walk, carry (the walk with his mug), skiCarry (the walk with his skis under his arm), skiBack
    /// (with them on his back), hold (with a thing in his arms) and lead (leading a thing beside him) 3; the climb up a
    /// ladder, with the pair on his back and without, 4, a hand and the other foot up a rung every half second; run,
    /// hurry (the run with his mug) and the two hangs from the post (blown, flail) 6, cup 4 (the mug's steam, the
    /// lowest the rule for what boils allows), paddle and wave 1.5, others 0 (held: the storm's other poses, the rod's
    /// and `ski` are stepped by a ride's keys or a script's steps, and `sit`, `pack`, `yawn`, `conjure`, `pour`, `sip`
    /// and `gaze` by what has him sit, pack, yawn, conjure, pour, sip and look up).
    public static func frameRate(_ pose: ManPose) -> Double {
        switch pose {
        case .walk, .carry, .skiCarry, .skiBack, .hold, .lead: return 3
        case .cup, .ladder, .ladderCarry: return 4
        case .run, .hurry, .blown, .flail: return 6
        case .paddle, .wave: return 1.5
        default: return 0
        }
    }

    /// A face's frame, drawn with its top left on the man's frame's `face` anchor. Its pixels are the eye's index or
    /// transparent, so the dark screen shows through. A frame past the last wraps round.
    public static func face(_ face: ManFace, frame: Int) -> IndexedSprite {
        let frames = man[facePrefix + face.rawValue] ?? []
        guard !frames.isEmpty else { preconditionFailure("ManSprites: no face-\(face.rawValue) in the sheets") }
        let count = frames.count
        return frames[((frame % count) + count) % count].sprite
    }

    /// How many frames a face has: `command` two, its cursor on and off, `web` three, its scan, `zz` two, one z and
    /// then two, every other face one.
    public static func faceFrameCount(_ face: ManFace) -> Int {
        man[facePrefix + face.rawValue]?.count ?? 0
    }

    /// Frames a second of a face: the command cursor blinks at 1.5 changes a second and the yawn's z gets its second
    /// as often, the web's scan steps 3 times a second (8 ticks a step), the rest are held.
    public static func faceFrameRate(_ face: ManFace) -> Double {
        switch face {
        case .command, .zz: return 1.5
        case .web: return 3
        default: return 0
        }
    }

    /// The frame a face shows `t` seconds into its clock: a face that changes steps through its frames at its
    /// rate, round and round. The clock is the scene's, except where the director says since when it counts
    /// (`DirectorOutput.faceSince`).
    public static func faceFrame(_ face: ManFace, at t: TimeInterval) -> Int {
        let rate = faceFrameRate(face), faces = max(faceFrameCount(face), 1)
        let steps = (t * rate).rounded(.down)
        guard steps.isFinite else { return 0 }
        let frame = Int(steps.truncatingRemainder(dividingBy: Double(faces)))
        return frame < 0 ? frame + faces : frame
    }

    /// Seconds each frame of a moment, or of a moment's draft, is held. The one home for moment timing: the board
    /// and the director read it. A chosen moment is keyed by its name, and a draft by `<moment>/<variant>` while one
    /// is being chosen. The send gesture lets the light go at 0.4 s, as the fireflies' spark leaves, is done with it
    /// by 0.8 s, and then looks after the flies and waves for 1.2 s.
    public static let momentHolds: [String: [Double]] = [
        "send": [0.2, 0.2, 0.2, 0.2, 0.4, 0.4, 0.4],
        "greet": [0.15, 0.3, 0.15],
        "settle": [0.15, 0.12, 0.25],
        "breathe": [1.5, 1.0, 1.5],
    ]

    /// The faces' frames are named `face-<case>` in the man's sheets.
    public static let facePrefix = "face-"

    // The sheets by name, poses and faces alike.
    static let man = load("man@1x")
    static let klump = load("klump@1x")

    /// A sheet from the resources; `ThingSprites` reads its own with it. They are baked and checked by the tests, so
    /// one that is missing or does not read is a broken build, and stops the process with its name.
    static func load(_ name: String) -> [String: [ManFrame]] {
        guard let url = resources?.appendingPathComponent("\(name).sheet"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { preconditionFailure("ManSprites: no \(name).sheet in CozyCore's resources") }
        do {
            return try ManSheet.parse(text)
        } catch {
            preconditionFailure("ManSprites: \(name).sheet does not read: \(error)")
        }
    }

    /// The folder of sheets. In the app the bundle sits in Contents/Resources, which SwiftPM's generated accessor
    /// does not look in, and that accessor stops the process when it finds no bundle. So the app's copy is looked
    /// for first, and `Bundle.module` (the tests and the tools) only after.
    private static let resources: URL? = {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("cozydev_CozyCore.bundle"),
            let bundle = Bundle(url: url)
        {
            return bundle.url(forResource: "Man", withExtension: nil)
        }
        return Bundle.module.url(forResource: "Man", withExtension: nil)
    }()
}
