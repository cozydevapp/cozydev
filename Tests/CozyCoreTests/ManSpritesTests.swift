import Testing
@testable import CozyCore

@Suite struct ManSpritesTests {
    @Test func standSize() throws {
        let sprite = try #require(ManSprites.frames(.stand).first).sprite
        #expect(sprite.width == 23)
        #expect(sprite.height == 22)
    }

    @Test func everyPoseHasFrames() {
        for pose in ManPose.allCases {
            #expect(!ManSprites.frames(pose).isEmpty, "\(pose)")
        }
    }

    @Test func walkHasTwoFrames() {
        #expect(ManSprites.frames(.walk).count == 2)
    }

    @Test func runHasTwoFrames() {
        #expect(ManSprites.frames(.run).count == 2)
    }

    @Test func faceAnchorWhereTheDesignSays() throws {
        let frame = try #require(ManSprites.frames(.stand).first)
        let face = try #require(frame.face)
        // The appendix's left eye (7, 7), 1.131 times as far from his feet, which stand on his box's bottom middle.
        #expect(face.x == 8)
        #expect(face.y == 8)
        // The eyes come from the face sprites, so no pixel of the body's sheet is an eye.
        #expect(!frame.sprite.pixels.contains(ManSprites.Index.eye))
    }

    @Test func klumpRestSize() throws {
        // The appendix's klump 1.15 times its size, as the man is, with its outline and its whole glow: 15 × 19 pt.
        let sprite = try #require(ManSprites.klumpFrames(.rest).first).sprite
        #expect(sprite.width == 15)
        #expect(sprite.height == 19)
        #expect(ManSprites.klumpPointSize == (width: 15, height: 19))
    }

    @Test func everyKlumpPoseHasFrames() {
        for pose in KlumpPose.allCases {
            #expect(!ManSprites.klumpFrames(pose).isEmpty, "\(pose)")
        }
    }

    @Test func everyFrameFitsItsBoxAndTheOverlay() {
        // Every frame of his holds his box, a pixel a point, and reaches at most 6 pt out sideways and 8 pt up, in a
        // sprite of at most `maxSprite`, which is small enough for the overlay's sprite bytes (4096). A frame on skis
        // reaches under his box, his skis pointing at you before his feet on its lowest row; it holds his box across
        // and down to its lowest row, starts where it reaches from rather than at his box's top, and reaches no
        // further under it than his overlay leaves room for (`ManSprites.reachBelow`), or the app would cut it.
        let box = ManSprites.pointSize, most = ManSprites.maxSprite
        #expect(most.width * most.height <= 4096)
        for pose in ManPose.allCases {
            for (i, frame) in ManSprites.frames(pose).enumerated() {
                let s = frame.sprite, o = frame.origin
                #expect(o.x <= 0 && (o.y <= 0 || o.y + s.height > box.height), "\(pose) \(i)")
                #expect(o.x + s.width >= box.width && o.y + s.height >= box.height, "\(pose) \(i)")
                #expect(s.width <= most.width && s.height <= most.height, "\(pose) \(i)")
                #expect(o.x >= -6 && o.x + s.width <= box.width + 6 && o.y >= -8, "\(pose) \(i)")
                let under = o.y + s.height - box.height
                #expect(
                    under <= ManSprites.reachBelow,
                    "\(pose) \(i) reaches \(under) under his box, past his overlay's \(ManSprites.reachBelow)")
            }
        }
        for pose in KlumpPose.allCases {
            for frame in ManSprites.klumpFrames(pose) {
                #expect(frame.sprite.width == ManSprites.klumpPointSize.width)
                #expect(frame.sprite.height == ManSprites.klumpPointSize.height)
            }
        }
    }

    @Test func noFrameIsCut() {
        // At the man's box's edge there is only his outline or nothing, so his outline is never cut. At the klump's
        // there is only its glow or nothing, so neither its outline nor its glow is cut.
        func edges(_ s: IndexedSprite) -> [UInt8] {
            (0..<s.width).flatMap { [s.pixels[$0], s.pixels[(s.height - 1) * s.width + $0]] }
                + (0..<s.height).flatMap { [s.pixels[$0 * s.width], s.pixels[$0 * s.width + s.width - 1]] }
        }
        typealias K = ManSprites.Index.Klump
        for pose in ManPose.allCases {
            for (i, frame) in ManSprites.frames(pose).enumerated() {
                #expect(edges(frame.sprite).allSatisfy { $0 == 0 || $0 == ManSprites.Index.outline }, "\(pose) \(i)")
            }
        }
        for pose in KlumpPose.allCases {
            for (i, frame) in ManSprites.klumpFrames(pose).enumerated() {
                #expect(edges(frame.sprite).allSatisfy { $0 == 0 || $0 == K.glow }, "klump \(pose) \(i)")
            }
        }
    }

    @Test func twoSeparateLegsWhenHeStandsAndRuns() {
        // In his bottom two points, below his body, his legs never merge: no run of colour is wider than a leg, and
        // some row shows both legs, parted by a gap or the dark outline. Standing and in both run frames.
        for pose in [ManPose.stand, .run] {
            for (i, frame) in ManSprites.frames(pose).enumerated() {
                let s = frame.sprite
                var bothShown = false
                for row in (s.height - 2)..<s.height {
                    var runs: [Int] = [], width = 0
                    for x in 0...s.width {
                        let v = x < s.width ? s.pixels[row * s.width + x] : 0
                        if v != 0 && v != ManSprites.Index.outline {
                            width += 1
                        } else if width > 0 {
                            runs.append(width)
                            width = 0
                        }
                    }
                    #expect(runs.allSatisfy { $0 <= 3 }, "\(pose) \(i), row \(row): \(runs)")
                    if runs.count == 2 { bothShown = true }
                }
                #expect(bothShown, "\(pose) \(i)")
            }
        }
    }

    @Test func klumpGlowFollowsItsOutline() {
        // The glow is one ring touching the outline sideways only, so its corners are cut and it follows the klump's
        // shape rather than filling a rectangle.
        typealias K = ManSprites.Index.Klump
        for pose in KlumpPose.allCases {
            for frame in ManSprites.klumpFrames(pose) {
                let s = frame.sprite
                for i in s.pixels.indices where s.pixels[i] == K.glow {
                    let x = i % s.width, y = i / s.width
                    let sideways = [(1, 0), (-1, 0), (0, 1), (0, -1)].contains { dx, dy in
                        let nx = x + dx, ny = y + dy
                        return nx >= 0 && ny >= 0 && nx < s.width && ny < s.height
                            && ![0, K.glow].contains(s.pixels[ny * s.width + nx])
                    }
                    #expect(sideways, "\(pose) glow at \(x),\(y) touches the klump only at a corner")
                }
            }
        }
    }

    @Test func klumpSleepsWithLines() {
        // Asleep, its eyes are one-pixel lines; awake they are taller.
        func eyeRows(_ s: IndexedSprite) -> Set<Int> {
            Set(s.pixels.indices.filter { s.pixels[$0] == ManSprites.Index.Klump.eye }.map { $0 / s.width })
        }
        // The longest run of eye pixels along a row.
        func longestEyeRun(_ s: IndexedSprite) -> Int {
            var longest = 0
            for y in 0..<s.height {
                var run = 0
                for x in 0..<s.width {
                    run = s.pixels[y * s.width + x] == ManSprites.Index.Klump.eye ? run + 1 : 0
                    longest = max(longest, run)
                }
            }
            return longest
        }
        let asleep = ManSprites.klumpFrames(.sleep)[0].sprite
        #expect(eyeRows(asleep).count == 1)
        // A shut eye is a line at least two pixels wide, never the open eye's one-pixel dot.
        #expect(longestEyeRun(asleep) >= 2)
        #expect(eyeRows(ManSprites.klumpFrames(.rest)[0].sprite).count > 1)
        // Both eyes are in every frame, awake or asleep, however small the klump is drawn.
        for pose in KlumpPose.allCases {
            for (i, frame) in ManSprites.klumpFrames(pose).enumerated() {
                let s = frame.sprite
                let columns = Set(s.pixels.indices.filter { s.pixels[$0] == ManSprites.Index.Klump.eye }.map { $0 % s.width })
                #expect((columns.max() ?? 0) - (columns.min() ?? 0) >= 2, "klump \(pose) \(i)")
            }
        }
    }

    @Test func everyPoseHasItsOwnDrawing() {
        // A drawing of its own was chosen for every pose at Checkpoint A, so none is left
        // sharing stand's. A pose he later chooses to show standing goes here, with the date of his words.
        let sharesStand: Set<ManPose> = []
        let stand = ManSprites.frames(.stand)
        for pose in ManPose.allCases where pose != .stand && !sharesStand.contains(pose) {
            #expect(ManSprites.frames(pose) != stand, "\(pose) shows stand")
        }
    }

    @Test func momentsAreTimed() {
        // Every moment has its frames in the sheet and a hold above nothing for each; the send gesture changes frame
        // at 0.4 s, as the fireflies' spark leaves.
        for moment in ManMoment.allCases {
            let frames = ManSprites.moment(moment)
            let holds = ManSprites.momentHolds[moment.rawValue] ?? []
            #expect(!frames.isEmpty, "\(moment)")
            #expect(holds.count == frames.count, "\(moment): \(holds.count) holds for \(frames.count) frames")
            #expect(holds.allSatisfy { $0 > 0 }, "\(moment)")
        }
        let send = ManSprites.momentHolds[ManMoment.send.rawValue] ?? []
        let changes = send.indices.map { send[...$0].reduce(0, +) }
        #expect(changes.contains { abs($0 - 0.4) < 1e-9 }, "send changes frame at 0.4 s: \(changes)")
        // A moment plays only over the poses it is drawn for.
        #expect(ManMoment.send.basePoses == [.stand, .look, .point, .wave])
        #expect(ManMoment.greet.basePoses == [.stand, .look, .point, .wave])
        #expect(ManMoment.settle.basePoses == [.stand] && ManMoment.breathe.basePoses == [.stand])
    }

    @Test func brimNeverCoversTheEyes() {
        // In every frame with a face anchor, poses and moments alike, no eye pixel of any face drawn there lands on
        // the cap: the cap's lag never brings the brim down over his eyes.
        let cap: Set<UInt8> = Set([ManSprites.Index.capShadow, ManSprites.Index.cap, ManSprites.Index.capHi,
            ManSprites.Index.spotShadow] + Array(ManSprites.Index.spots))
        let named = ManPose.allCases.map { ("\($0)", ManSprites.frames($0)) }
            + ManMoment.allCases.map { ("moment-\($0)", ManSprites.moment($0)) }
        for (name, frames) in named {
            for (i, frame) in frames.enumerated() {
                guard let anchor = frame.face else { continue }
                let s = frame.sprite
                for face in ManFace.allCases {
                    for f in 0..<ManSprites.faceFrameCount(face) {
                        let eyes = ManSprites.face(face, frame: f)
                        for p in eyes.pixels.indices where eyes.pixels[p] != 0 {
                            let x = anchor.x + p % eyes.width - frame.origin.x
                            let y = anchor.y + p / eyes.width - frame.origin.y
                            guard x >= 0, y >= 0, x < s.width, y < s.height else { continue }
                            #expect(
                                !cap.contains(s.pixels[y * s.width + x]),
                                "\(name) \(i), \(face) \(f): eye at \(x),\(y) under the cap")
                        }
                    }
                }
            }
        }
    }

    @Test func frameRates() {
        #expect(ManSprites.frameRate(.walk) == 3)
        #expect(ManSprites.frameRate(.run) == 6)
        #expect(ManSprites.frameRate(.blown) == 6)
        #expect(ManSprites.frameRate(.flail) == 6)
        #expect(ManSprites.frameRate(.paddle) == 1.5)
        #expect(ManSprites.frameRate(.wave) == 1.5)
        #expect(ManSprites.frameRate(.stand) == 0)
        // The other poses of the storm and the rod hold a frame: a ride's keys or a script's steps step them.
        for pose in [ManPose.slip, .tumble, .climb, .roll, .fish, .cast, .bite, .land] {
            #expect(ManSprites.frameRate(pose) == 0, "\(pose)")
        }
        // The tea at the rail: the mug's steam at 4 a second, the walk with the mug at the walk's 3, and the pour,
        // the sip and the stars held by their steps.
        #expect(ManSprites.frameRate(.cup) == 4)
        #expect(ManSprites.frameRate(.carry) == 3)
        #expect(ManSprites.frameRate(.hurry) == 6)
        for pose in [ManPose.pour, .sip, .gaze] {
            #expect(ManSprites.frameRate(pose) == 0, "\(pose)")
        }
    }

    // MARK: The storm's and the rod's poses, as chosen on the board

    @Test func thePosesAreInTheirOrder() {
        #expect(ManPose.allCases.map(\.rawValue) == [
            "stand", "walk", "run", "turn", "look", "gaze", "point", "wave", "light", "lantern", "fish", "cast", "bite",
            "land", "grill", "paddle", "surf", "brace", "slip", "tumble", "blown", "flail", "climb", "roll", "lie",
            "sleep", "sit", "pack", "yawn", "conjure", "pour", "cup", "sip", "carry", "hurry", "ski", "skiCarry", "hold",
            "lead", "skiBack", "ladder", "ladderCarry",
        ])
    }

    /// On a ride a key gives his pose and frame but cannot turn him, so each heading and lean of `ski`'s run is drawn
    /// both ways, as frames of their own: the frame at (−heading, −lean) is the one at (heading, lean) drawn the other
    /// way, each pixel of his box at x mirrored to 22 − x, their origins counted. The cap's spots are left out, ink and
    /// shade, as they are not symmetric on his cap. The glide straight at us is its own mirror.
    @Test func theRightTurnIsTheLeftTurnMirrored() throws {
        let frames = ManSprites.frames(.ski)
        let table = ManHeadings.table(.ski)
        try #require(!table.isEmpty, "ski has no run table")
        func inks(_ f: ManFrame, mirrored: Bool) -> [[Int]: UInt8] {
            var out: [[Int]: UInt8] = [:]
            let s = f.sprite
            for i in s.pixels.indices where s.pixels[i] != 0 {
                let x = f.origin.x + i % s.width, y = f.origin.y + i / s.width
                out[[mirrored ? ManSprites.pointSize.width - 1 - x : x, y]] = s.pixels[i]
            }
            return out
        }
        let spots = Set(Array(ManSprites.Index.spots) + [ManSprites.Index.spotShadow])
        for entry in table {
            let other = try #require(
                table.first { $0.heading == -entry.heading && $0.lean == -entry.lean },
                "no frame at \(-entry.heading)°, lean \(-entry.lean)")
            try #require(entry.frame < frames.count && other.frame < frames.count)
            let left = inks(frames[entry.frame], mirrored: true), right = inks(frames[other.frame], mirrored: false)
            var differ: [[Int]] = []
            for p in Set(left.keys).union(right.keys) {
                let a = left[p], b = right[p]
                if let a, spots.contains(a) { continue }
                if let b, spots.contains(b) { continue }
                if a != b { differ.append(p) }
            }
            #expect(
                differ.isEmpty,
                "frame \(entry.frame) mirrored is not frame \(other.frame): differ at \(differ.sorted { ($0[1], $0[0]) < ($1[1], $1[0]) })")
        }
    }

    /// The run's table runs both ways: each heading with its lean has its mirror, (−heading, −lean), every frame it
    /// names is in his sheet, and no two of its entries name the same frame or the same heading and lean.
    @Test func theRunsTableHasAFrameForEveryHeadingBothWays() throws {
        let table = ManHeadings.table(.ski)
        try #require(!table.isEmpty, "ski has no run table")
        let count = ManSprites.frames(.ski).count
        for entry in table {
            #expect(
                table.contains { $0.heading == -entry.heading && $0.lean == -entry.lean },
                "\(entry.heading)°, lean \(entry.lean) has no mirror")
            #expect((0..<count).contains(entry.frame), "frame \(entry.frame) is not in the sheet's \(count)")
        }
        #expect(Set(table.map(\.frame)).count == table.count, "two entries name one frame")
        #expect(Set(table.map { "\($0.heading) \($0.lean)" }).count == table.count, "a heading and lean twice")
        // The other frames a theme names come after the table's, and are in the sheet.
        for frame in [ManSki.tuck, ManSki.air, ManSki.land, ManSki.push, ManSki.stop] {
            #expect(!table.contains { $0.frame == frame } && (0..<count).contains(frame), "frame \(frame)")
        }
    }

    /// Judge 2's correction 3: his skis have no line round them, so they are slimmer than his boots and do not read
    /// as his legs, nor the pair he carries as a beam. Where nothing of him is but the skis, each column or row of
    /// them holds two pixels of their red at most and, under it, at most one of the line's ink, its key, and nothing
    /// at its sides: in the run's straight-on frame each row under his box (the two skis pointing at you, under his
    /// boots), and in `skiCarry`'s walk each column beyond his box (the pair's ends under his arm). (With the line
    /// round them a ski was four pixels across and the carried pair four rows.)
    @Test func theSkisHaveNoLineRoundThem() throws {
        typealias I = ManSprites.Index
        let red = I.skiShadow...I.skiHi
        let box = ManSprites.pointSize
        func ink(_ f: ManFrame, _ x: Int, _ y: Int) -> UInt8 {
            let s = f.sprite, px = x - f.origin.x, py = y - f.origin.y
            return px >= 0 && py >= 0 && px < s.width && py < s.height ? s.pixels[py * s.width + px] : 0
        }
        let straight = try #require(ManHeadings.table(.ski).first { $0.heading == 0 && $0.lean == 0 }).frame
        let f = ManSprites.frames(.ski)[straight]
        var faults: [String] = []
        for y in box.height..<(f.origin.y + f.sprite.height) {
            var x = f.origin.x
            while x < f.origin.x + f.sprite.width {
                guard red.contains(ink(f, x, y)) else { x += 1; continue }
                var end = x
                while red.contains(ink(f, end + 1, y)) { end += 1 }
                if end - x + 1 > 2 { faults.append("ski row \(y): \(end - x + 1) of red at \(x)") }
                if ink(f, x - 1, y) != 0 || ink(f, end + 1, y) != 0 { faults.append("ski row \(y): a line beside the red at \(x)...\(end)") }
                x = end + 1
            }
        }
        for frame in [ManSkiCarry.walk, ManSkiCarry.walk + 1] {
            let c = ManSprites.frames(.skiCarry)[frame]
            for x in (c.origin.x..<(c.origin.x + c.sprite.width)) where x < 0 || x >= box.width {
                let column = (c.origin.y..<(c.origin.y + c.sprite.height)).map { ink(c, x, $0) }.filter { $0 != 0 }
                let reds = column.filter { red.contains($0) }.count, lines = column.filter { $0 == I.outline }.count
                if reds > 2 || lines > 1 || column.count != reds + lines {
                    faults.append("skiCarry \(frame) column \(x): \(reds) of red and \(lines) of the line in \(column.count)")
                }
            }
        }
        #expect(faults.isEmpty, "\(faults.count): \(faults.prefix(6))")
    }

    /// The pixels of a frame in his box, by palette index.
    static func pixels(_ f: ManFrame) -> [(x: Int, y: Int, ink: UInt8)] {
        let s = f.sprite
        return s.pixels.indices.compactMap { i in
            s.pixels[i] == 0 ? nil : (f.origin.x + i % s.width, f.origin.y + i / s.width, s.pixels[i])
        }
    }

    /// A key or a step that changes his frame on skis never moves his feet: in every frame of the run's table, the
    /// tuck, the air, the landing, the push and the stop, the glide off the lift, the poles', the snow's, the sink at
    /// the eave and the push off it, and the landings after a trick (deep, a hand in the snow, sitting back), his
    /// boots stand on one point of his box, to the pixel (`feet`). The lift's frames, seen from behind, are left out,
    /// and so are the tricks in the air, which the ride's lift holds by his box alone.
    @Test func everyFrameOfTheRunStandsHisFeetInOnePlace() throws {
        let frames = ManSprites.frames(.ski)
        let named = ManHeadings.table(.ski).map(\.frame) + [
            ManSki.tuck, ManSki.air, ManSki.land, ManSki.push, ManSki.stop, ManSki.glideOff, ManSki.polesTake,
            ManSki.polesPlant, ManSki.layDown, ManSki.laid, ManSki.pickUp, ManSki.eaveSink, ManSki.eavePop,
            ManSki.landDeep, ManSki.landHand0, ManSki.landHand1, ManSki.landBack,
        ]
        var feet: [Int: [Int]] = [:]
        for frame in named {
            try #require(frame < frames.count, "ski has no frame \(frame)")
            feet[frame] = try #require(Self.feet(frames[frame]), "frame \(frame) has no legs")
        }
        let first = feet[named[0]]!
        let moved = named.filter { feet[$0]! != first }
        #expect(moved.isEmpty, "his feet (twice x, y) are at \(first) in frame \(named[0]) but \(moved.map { "\($0): \(feet[$0]!)" })")
    }

    /// Stepping into his binding or out of it he lifts and tips one boot at a time, and the other stands where his
    /// boots stand on the run: in each of the binding's four frames his lowest row of blue is the run's, and on one
    /// side of his middle that row's blue is the run's straight-on frame's, pixel for pixel.
    @Test func inTheBindingOneFootStandsPut() throws {
        let frames = ManSprites.frames(.ski)
        let body = ManSprites.Index.bodyShadow...ManSprites.Index.bodyHi
        let steps = [ManSki.stepInToe, ManSki.stepInHeel, ManSki.stepOutHeel, ManSki.stepOutToe]
        try #require(steps.allSatisfy { $0 < frames.count })
        let run = frames[ManHeadings.table(.ski)[0].frame]
        let feet = try #require(Self.feet(run))
        func sole(_ f: ManFrame, left: Bool) -> Set<Int> {
            let row = Self.pixels(f).filter { $0.y == feet[1] && body.contains($0.ink) }
            return Set(row.filter { ($0.x * 2 < feet[0]) == left }.map(\.x))
        }
        for step in steps {
            let f = frames[step]
            let lowest = Self.feet(f)?[1]
            #expect(lowest == feet[1], "frame \(step): his lowest row is \(String(describing: lowest)), not \(feet[1])")
            let stands = [true, false].contains { sole(f, left: $0) == sole(run, left: $0) }
            #expect(stands, "frame \(step): neither boot stands where the run's do")
        }
    }

    /// The feet of a frame: the lowest row of his legs' blue, and twice the middle of the blue's span over that row
    /// (twice, so a middle between two pixels is still whole). Only that row: in a lean his inner hand comes down by
    /// his hip to the row over it, and since his poles are hairlines (judge 1, correction 3) nothing hides it there.
    static func feet(_ f: ManFrame) -> [Int]? {
        let body = ManSprites.Index.bodyShadow...ManSprites.Index.bodyHi
        let blue = pixels(f).filter { body.contains($0.ink) }
        guard let bottom = blue.map(\.y).max() else { return nil }
        let row = blue.filter { $0.y == bottom }.map(\.x)
        return [row.min()! + row.max()!, bottom]
    }

    /// Going from one pose to another where he stands never moves his feet (the design's 9b): standing, standing with
    /// his skis under his arm and at the wall, laying them down, standing by them laid, picking them up, taking his
    /// poles and standing on his skis, and standing with the pair and the poles on his back, turning there and handing
    /// them over between his back, his arm and the snow, his feet are on one point of his box, so the engine, which
    /// places every pose's box by his feet, shows them on one spot.
    @Test func hisFeetStayPutFromPoseToPose() throws {
        let ski = ManSprites.frames(.ski), carry = ManSprites.frames(.skiCarry), back = ManSprites.frames(.skiBack)
        let named: [(String, ManFrame?)] = [
            ("stand", ManSprites.frames(.stand).first),
            ("skiCarry stand", carry.indices.contains(ManSkiCarry.stand) ? carry[ManSkiCarry.stand] : nil),
            ("skiCarry wallTake", carry.indices.contains(ManSkiCarry.wallTake) ? carry[ManSkiCarry.wallTake] : nil),
            ("ski layDown", ski.indices.contains(ManSki.layDown) ? ski[ManSki.layDown] : nil),
            ("ski laid", ski.indices.contains(ManSki.laid) ? ski[ManSki.laid] : nil),
            ("ski pickUp", ski.indices.contains(ManSki.pickUp) ? ski[ManSki.pickUp] : nil),
            ("ski polesTake", ski.indices.contains(ManSki.polesTake) ? ski[ManSki.polesTake] : nil),
            ("ski push", ski.indices.contains(ManSki.push) ? ski[ManSki.push] : nil),
        ] + ManSkiBack.named.filter { $0.frame >= ManSkiBack.stand }.map { name, frame in
            ("skiBack \(name)", back.indices.contains(frame) ? back[frame] : nil)
        }
        let feet = try named.map { name, frame in (name, try #require(frame.flatMap(Self.feet), "no \(name)")) }
        let moved = feet.filter { $0.1 != feet[0].1 }
        let report = moved.map { "\($0.0): \($0.1)" }
        #expect(moved.isEmpty, "his feet (twice x, y) are at \(feet[0].1) standing but \(report)")
    }

    /// Stepping in and out of his binding is drawn a foot at a time, toe and heel, so each of the four frames shows his
    /// boots otherwise than the others: his boots' blue, in the rows from his feet's row up two, differs between every
    /// two.
    @Test func theBindingsFourStepsDifferAtHisBoots() throws {
        let frames = ManSprites.frames(.ski)
        let steps = [ManSki.stepInToe, ManSki.stepInHeel, ManSki.stepOutHeel, ManSki.stepOutToe]
        try #require(steps.allSatisfy { $0 < frames.count })
        let row = try #require(Self.feet(frames[steps[0]]))[1]
        let body = ManSprites.Index.bodyShadow...ManSprites.Index.bodyHi
        func boots(_ f: ManFrame) -> Set<[Int]> {
            let blue = Self.pixels(f).filter { $0.y >= row - 2 && $0.y <= row && body.contains($0.ink) }
            return Set(blue.map { [$0.x, $0.y, Int($0.ink)] })
        }
        for (i, a) in steps.enumerated() {
            for b in steps[(i + 1)...] {
                #expect(boots(frames[a]) != boots(frames[b]), "frames \(a) and \(b) show his boots alike")
            }
        }
    }

    /// He lays the pair down and picks it up where it lies as he steps into it (the design's 14 and 14a): in `layDown`
    /// and `pickUp` the pair is already turned as it lies, its tips (the red of its lowest row) in the columns the
    /// binding's skis' tips lie in, at most two rows over the snow they lie on, so it never changes its shape on the
    /// tick it is laid or taken. Only the tips are compared: lying across the slope (ruling R14) the pair passes under
    /// his boots, which hide more or less of its tails as he crouches.
    @Test func hePutsThePairDownWhereHeStepsIntoIt() throws {
        let frames = ManSprites.frames(.ski)
        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        try #require([ManSki.stepInToe, ManSki.layDown, ManSki.pickUp].allSatisfy { $0 < frames.count })
        func skis(_ f: ManFrame) -> (columns: Set<Int>, low: Int) {
            let p = Self.pixels(f).filter { red.contains($0.ink) }
            let low = p.map(\.y).max() ?? .min
            return (Set(p.filter { $0.y == low }.map(\.x)), low)
        }
        let laid = skis(frames[ManSki.stepInToe])
        for frame in [ManSki.layDown, ManSki.pickUp] {
            let held = skis(frames[frame])
            #expect(
                held.columns == laid.columns,
                "frame \(frame): the pair's tips are in columns \(held.columns.sorted()), laid in \(laid.columns.sorted())")
            #expect(
                (0...2).contains(laid.low - held.low),
                "frame \(frame): the pair's lowest row is \(held.low), laid \(laid.low)")
        }
    }

    /// At the wall his hand is on the pair, halfway up as he takes it and high as he leans it back: the two frames
    /// differ, and in each his front hand shows, his blue within a pixel of its point, with the pair's red within two.
    @Test func atTheWallHisHandIsOnThePair() throws {
        let frames = ManSprites.frames(.skiCarry)
        try #require(ManSkiCarry.wallLean < frames.count)
        let take = frames[ManSkiCarry.wallTake], lean = frames[ManSkiCarry.wallLean]
        #expect(take.sprite != lean.sprite, "taking the pair and leaning it are the same picture")
        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        let body = ManSprites.Index.bodyShadow...ManSprites.Index.bodyHi
        for (name, f) in [("wallTake", take), ("wallLean", lean)] {
            let hand = try #require(f.hands[.front], "\(name) has no front hand")
            var ink: [[Int]: UInt8] = [:]
            for p in Self.pixels(f) { ink[[p.x, p.y]] = p.ink }
            func within(_ r: Int, _ inks: ClosedRange<UInt8>) -> Bool {
                (-r...r).contains { dx in
                    (-r...r).contains { dy in ink[[hand.x + dx, hand.y + dy]].map(inks.contains) == true }
                }
            }
            #expect(within(1, body), "\(name): his hand at \(hand) does not show")
            let near = within(2, red)
            #expect(near, "\(name): his hand at \(hand) is not on the pair")
        }
    }

    /// The button lift is seen from behind: as he
    /// takes the rod, rides with the button between his legs and lets go, his frames have no face point and no eyes
    /// point, so no face is drawn over him, and no eye of his own.
    @Test func theLiftsFramesAreSeenFromBehind() throws {
        let frames = ManSprites.frames(.ski)
        for frame in [ManSki.liftTake, ManSki.liftRide, ManSki.liftLetGo] {
            try #require(frame < frames.count, "ski has no frame \(frame)")
            let f = frames[frame]
            #expect(f.face == nil, "frame \(frame) has a face at \(String(describing: f.face))")
            #expect(f.eyes == nil, "frame \(frame) has eyes at \(String(describing: f.eyes))")
            #expect(!f.sprite.pixels.contains(ManSprites.Index.eye), "frame \(frame) draws an eye")
        }
    }

    /// Riding the lift the button sits between his legs and the rod rises from it to the top the theme's hanger
    /// reaches, a hairline in the line's ink, the weight of the cable it meets (judge 1, correction 4): in `liftRide`
    /// the line's ink runs unbroken, within a pixel and a half of the straight line from `ManSki.rodTop` to the middle
    /// between his boots, from that top down to a pixel within 2 of that middle that has his legs' blue at either side
    /// of it within 4 pixels: between his legs, where they meet his hips. The rod's top has no line round it.
    @Test func theRodRisesFromBetweenHisLegs() throws {
        let frames = ManSprites.frames(.ski)
        try #require(ManSki.liftRide < frames.count, "ski has no frame \(ManSki.liftRide)")
        let pixels = Self.pixels(frames[ManSki.liftRide])
        var ink: [[Int]: UInt8] = [:]
        for p in pixels { ink[[p.x, p.y]] = p.ink }
        let body = ManSprites.Index.bodyShadow...ManSprites.Index.bodyHi
        let line = ManSprites.Index.outline
        let blue = pixels.filter { body.contains($0.ink) }
        let bottom = try #require(blue.map(\.y).max(), "no boots")
        let soles = blue.filter { $0.y == bottom }.map(\.x)
        let middle = Double(soles.min()! + soles.max()!) / 2
        let top = [ManSki.rodTop.x, ManSki.rodTop.y]
        try #require(ink[top] == line, "the rod's top \(top) is not the line's ink")
        let beside = [[top[0] + 1, top[1]], [top[0], top[1] - 1]].filter { ink[$0] != nil }
        #expect(beside.isEmpty, "the rod's top \(top) has a line round it at \(beside)")
        // The rod: the line's ink that touches its top, side or corner, along the straight line to his boots' middle.
        let foot = (x: middle + 0.5, y: Double(bottom) + 0.5), from = (x: Double(top[0]) + 0.5, y: Double(top[1]) + 0.5)
        func near(_ q: [Int]) -> Bool {
            let vx = foot.x - from.x, vy = foot.y - from.y, px = Double(q[0]) + 0.5 - from.x, py = Double(q[1]) + 0.5 - from.y
            return abs(px * vy - py * vx) / (vx * vx + vy * vy).squareRoot() <= 1.5
        }
        var rod: Set<[Int]> = [top], todo = [top]
        while let p = todo.popLast() {
            for dx in -1...1 {
                for dy in -1...1 {
                    let q = [p[0] + dx, p[1] + dy]
                    if !rod.contains(q), ink[q] == line, near(q) { rod.insert(q); todo.append(q) }
                }
            }
        }
        func hasBlue(_ y: Int, _ xs: [Int]) -> Bool { xs.contains { ink[[$0, y]].map(body.contains) == true } }
        let between = rod.filter { p in
            abs(Double(p[0]) - middle) <= 2 && hasBlue(p[1], Array(p[0] - 4..<p[0]))
                && hasBlue(p[1], Array(p[0] + 1...p[0] + 4))
        }
        let lowest = rod.sorted { ($0[1], $0[0]) < ($1[1], $1[0]) }.last ?? []
        #expect(!between.isEmpty, "the rod from \(top) reaches \(lowest), not between his legs at x \(middle)")
    }

    /// At the wall he holds the pair at the length it has everywhere (the design's line 8, "samma par överallt"):
    /// taking it from the wall and leaning it there, the pair stands on his feet's row and its red runs as many rows,
    /// within one, as the pair under his arm runs columns as he walks, so it is never drawn shorter in his hand.
    @Test func atTheWallHeHoldsThePairAtItsFullLength() throws {
        let frames = ManSprites.frames(.skiCarry)
        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        let body = ManSprites.Index.bodyShadow...ManSprites.Index.bodyHi
        try #require(frames.count > ManSkiCarry.walk)
        let level = Self.pixels(frames[ManSkiCarry.walk]).filter { red.contains($0.ink) }.map(\.x)
        let length = try #require(level.max(), "skiCarry 0 has no pair") - level.min()! + 1
        for frame in [ManSkiCarry.wallTake, ManSkiCarry.wallLean] {
            try #require(frame < frames.count, "no frame \(frame)")
            let pixels = Self.pixels(frames[frame])
            let skis = pixels.filter { red.contains($0.ink) }.map(\.y)
            let blue = pixels.filter { body.contains($0.ink) }.map(\.y)
            let feet = try #require(blue.max(), "frame \(frame) has no feet")
            let low = try #require(skis.max(), "frame \(frame) has no skis"), high = skis.min()!
            #expect(low == feet, "frame \(frame): the pair stands on row \(low), his feet on \(feet)")
            #expect(
                abs(low - high + 1 - length) <= 1,
                "frame \(frame): the pair runs \(low - high + 1) rows, \(length) under his arm")
        }
    }

    /// Walking with his skis: `skiCarry` walks at the walk's
    /// pace, its two walking frames differ in his legs, and the pair bobs with his body as a walk bobs (judge 1,
    /// correction 7: it rode rigid): in the second frame his face is a row down, and the pair is the first's moved
    /// down with it. In the walk's frames and standing the pair lies level, its red in a row
    /// spanning more than his box is wide, within two rows of one of his hands, and his front arm crosses it: his
    /// body's blue in the pair's rows between its ends, from its upper row to its lower.
    @Test func hisWalkWithHisSkisIsAWalk() throws {
        #expect(ManSprites.frameRate(.skiCarry) == ManSprites.frameRate(.walk))
        let frames = ManSprites.frames(.skiCarry)
        try #require(frames.count >= 4, "skiCarry has \(frames.count) frames")
        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        let body = ManSprites.Index.bodyShadow...ManSprites.Index.bodyHi
        let face = ManSprites.Index.faceShadow...ManSprites.Index.faceHi
        func set(_ f: ManFrame, _ inks: ClosedRange<UInt8>) -> Set<[Int]> {
            Set(Self.pixels(f).filter { inks.contains($0.ink) }.map { [$0.x, $0.y] })
        }
        func faceBottom(_ f: ManFrame) -> Int { set(f, face).map { $0[1] }.max() ?? 0 }
        let bob = faceBottom(frames[1]) - faceBottom(frames[0])
        #expect(bob == 1, "his face bobs \(bob) rows between the walk's frames")
        let moved = Set(set(frames[0], red).map { [$0[0], $0[1] + bob] })
        #expect(set(frames[1], red) == moved, "the pair does not bob with his face")
        #expect(set(frames[0], body) != set(frames[1], body), "his legs do not walk")
        for (i, f) in frames.prefix(3).enumerated() {
            let skis = set(f, red)
            func span(_ y: Int) -> Int {
                let xs = skis.filter { $0[1] == y }.map { $0[0] }
                return xs.isEmpty ? 0 : xs.max()! - xs.min()! + 1
            }
            let hands = f.hands.values.map(\.y)
            try #require(!hands.isEmpty, "skiCarry \(i) has no hands")
            let rows = Set(hands.flatMap { ($0 - 2)...($0 + 2) })
            let most = rows.map(span).max() ?? 0
            #expect(most > ManSprites.pointSize.width, "skiCarry \(i): the pair spans \(most) by his hand")
            // His arm over it: a column between its ends where his blue fills its rows.
            let ys = skis.map { $0[1] }, xs = skis.map { $0[0] }
            let blue = set(f, body)
            let crossed = (xs.min()! + 1..<xs.max()!).contains { x in
                (ys.min()!...ys.max()!).allSatisfy { blue.contains([x, $0]) }
            }
            #expect(crossed, "skiCarry \(i): no arm crosses the pair")
        }
    }

    /// The pose stop: he clamps the pair
    /// to his side under his arm rather than holding it out before him. In the walk's frames and standing with it, the
    /// hand that holds the pair (his front one, drawn facing right) is at or behind the middle of his box, never ahead
    /// of it.
    @Test func heHoldsTheCarriedPairAtHisSideNotOutBeforeHim() throws {
        let frames = ManSprites.frames(.skiCarry)
        let middle = (ManSprites.pointSize.width - 1) / 2
        for frame in ManSkiCarry.walk...ManSkiCarry.stand {
            let hand = try #require(frames[frame].hands[.front], "skiCarry \(frame) has no front hand")
            #expect(hand.x <= middle, "skiCarry \(frame): his hand on the pair is at \(hand.x), ahead of his middle \(middle)")
        }
    }

    /// On skis that point at us the skis are foreshortened, but no longer to the stubs of six rows that read as his
    /// legs: in the frame whose heading is nearest 0 at lean 0, each ski's red pixels run more than 6 rows.
    @Test func aSkiPointingAtUsIsLongerThanTheOldStub() throws {
        let entry = try #require(
            ManHeadings.table(.ski).filter { $0.lean == 0 }.min { abs($0.heading) < abs($1.heading) })
        let frames = ManSprites.frames(.ski)
        try #require(entry.frame < frames.count)
        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        var left = Set(Self.pixels(frames[entry.frame]).filter { red.contains($0.ink) }.map { [$0.x, $0.y] })
        // Each ski is a run of red pixels that touch, side or corner.
        var skis: [[[Int]]] = []
        while let seed = left.first {
            var ski = [seed], todo = [seed]
            left.remove(seed)
            while let p = todo.popLast() {
                for dx in -1...1 {
                    for dy in -1...1 {
                        let q = [p[0] + dx, p[1] + dy]
                        if left.remove(q) != nil { ski.append(q); todo.append(q) }
                    }
                }
            }
            skis.append(ski)
        }
        let rows = skis.map { ski in Set(ski.map { $0[1] }).count }.sorted(by: >)
        try #require(rows.count >= 2, "frame \(entry.frame) has \(rows.count) skis")
        #expect(rows[0] > 6 && rows[1] > 6, "frame \(entry.frame): the skis run \(rows) rows")
    }

    /// Step 3's three, appended after `sleep`, as picked from the board's drafts [the builder's picks, step 3,
    /// 2026-11-11]: sitting with his book and his tea, four frames (reading, a page turning, the cup
    /// lifted, sipping); packing a jar, three (a thing held over it, his hand in it, shutting it); and the yawn, three
    /// (the breath in, wide, settling). Each frame is held by a step, so none plays by the clock.
    @Test func sittingPackingAndYawningHaveTheirFrames() {
        let counts: [(ManPose, Int)] = [(.sit, 4), (.pack, 3), (.yawn, 3)]
        for (pose, count) in counts {
            #expect(ManSprites.frames(pose).count == count, "\(pose): \(ManSprites.frames(pose).count)")
            #expect(ManSprites.frameRate(pose) == 0, "\(pose)")
        }
    }

    /// The tea at the rail, appended after `conjure`: the pour, four (a hand out to the pot; the pot down before him
    /// and the mug under it; pouring; the pot back and the mug filled; he keeps the mug); leaning with the mug, two
    /// (the steam's two); the sip, two (the mug lifted; the sip with his head over to it); and the walk with the mug,
    /// two, and the run with it, two. `gaze` is at a railing now, two (both hands on it, his head back; pointing).
    /// `sit` keeps its four for a theme without a rail.
    @Test func teaAtTheRailHasItsFrames() {
        let counts: [(ManPose, Int)] = [(.pour, 4), (.cup, 2), (.sip, 2), (.carry, 2), (.hurry, 2), (.gaze, 2), (.sit, 4)]
        for (pose, count) in counts {
            #expect(ManSprites.frames(pose).count == count, "\(pose): \(ManSprites.frames(pose).count)")
        }
    }

    // MARK: The conjuring, the wide V

    /// His arms rising, up, and up with its small change. A script's steps hold each, so none plays by the clock.
    @Test func conjureHasThreeFrames() {
        #expect(ManSprites.frames(.conjure).count == 3)
        #expect(ManSprites.frameRate(.conjure) == 0)
    }

    /// The small klumps travel only while he is in a calm pose or sits, and he is in neither while he conjures.
    @Test func conjureIsNotACalmPose() {
        #expect(!Director.calm.contains(.conjure))
    }

    /// The conjuring must not drift into `lantern`, the alarm's pose. This lays the frame with his arms up (frame 1)
    /// and `lantern`'s frame in his box by their origins, as they are drawn on the screen, and counts the pixels
    /// whose palette index differs, a transparent pixel against a drawn one included, in the box's rows above the
    /// higher of the two brims. A brim's row is the one with the most of the cap's shadow in it, the brim's
    /// underside: row 5 of his box for `lantern` and row 6 for the conjuring, so the rows counted are −1 to 4.
    /// It is the raw comparison: `lantern` stands on its toes, which lifts its whole cap a row, and most of the count
    /// comes from that. With the caps laid on each other 16 pixels of the two outlines differ above the brim, and
    /// this does not measure that.
    @Test func conjureDiffersFromLantern() throws {
        let frames = ManSprites.frames(.conjure)
        try #require(frames.count == 3)
        let lantern = try #require(ManSprites.frames(.lantern).first)
        func brim(_ f: ManFrame) throws -> Int {
            let s = f.sprite
            func shadow(_ y: Int) -> Int {
                s.pixels[y * s.width..<(y + 1) * s.width].count { $0 == ManSprites.Index.capShadow }
            }
            let row = try #require((0..<s.height).max { shadow($0) < shadow($1) })
            try #require(shadow(row) > 0)
            return f.origin.y + row
        }
        /// The palette index at a pixel of his box, 0 outside the frame's sprite.
        func pixel(_ f: ManFrame, _ x: Int, _ y: Int) -> UInt8 {
            let sx = x - f.origin.x, sy = y - f.origin.y, s = f.sprite
            guard sx >= 0, sx < s.width, sy >= 0, sy < s.height else { return 0 }
            return s.pixels[sy * s.width + sx]
        }
        /// How many pixels of his box differ between `up` and `lantern` in the rows above the higher brim.
        func differing(_ up: ManFrame) throws -> Int {
            let below = min(try brim(up), try brim(lantern))
            let top = min(up.origin.y, lantern.origin.y)
            let left = min(up.origin.x, lantern.origin.x)
            let right = max(up.origin.x + up.sprite.width, lantern.origin.x + lantern.sprite.width)
            var count = 0
            for y in top..<below {
                for x in left..<right where pixel(up, x, y) != pixel(lantern, x, y) { count += 1 }
            }
            return count
        }
        // The brims the rows are counted over: a brim found on another row would count other pixels.
        #expect(try brim(lantern) == 5 && brim(frames[1]) == 6 && brim(frames[2]) == 6)
        // As drawn, both frames with his arms out; his arms lie under the counted rows, so the numbers are his cap's
        // against the lantern's lifted cap and hands. A redraw that changes either is looked at beside `lantern` on
        // the board before the number is.
        #expect(try differing(frames[1]) == 64)
        #expect(try differing(frames[2]) == 64)
    }

    @Test func theStormsAndTheRodsPosesHaveTheirFrames() {
        let counts: [ManPose: Int] = [
            .fish: 2, .cast: 4, .bite: 4, .land: 1, .slip: 2, .tumble: 2, .blown: 3, .flail: 3, .climb: 4, .roll: 4,
        ]
        for (pose, count) in counts {
            #expect(ManSprites.frames(pose).count == count, "\(pose): \(ManSprites.frames(pose).count)")
        }
    }

    @Test func heHangsFromOneSpotWhileHeFlaps() throws {
        // blown's three frames have one front hand pixel, and flail's three have one: a ride lays him by that hand.
        // It is (24, 17) of his box, which puts Lighthouse's grip where the way out ends.
        for pose in [ManPose.blown, .flail] {
            let frames = ManSprites.frames(pose)
            let hands = frames.compactMap { $0.hands[.front] }.map { [$0.x, $0.y] }
            #expect(hands.count == 3 && Set(hands) == [[24, 17]], "\(pose): \(hands)")
            // The frames differ all the same: he flaps.
            #expect(Set(frames.map(\.sprite.pixels)).count == 3, "\(pose)")
        }
    }

    @Test func bothHandsAreOnThePostInBlown() throws {
        // The post is 8 tall: the hands are one over the other, 4 to 8 pixels apart, in every frame.
        for (i, frame) in ManSprites.frames(.blown).enumerated() {
            let front = try #require(frame.hands[.front]), back = try #require(frame.hands[.back])
            #expect((4...8).contains(abs(front.y - back.y)), "blown \(i): \(front) \(back)")
            #expect(abs(front.x - back.x) <= 1, "blown \(i): \(front) \(back)")
        }
    }

    @Test func theLeaningStanceHasTheStraightOnesGrip() throws {
        // fish 1 is his body leaning back behind fish 0's hands, so one rod serves both.
        let fish = ManSprites.frames(.fish)
        try #require(fish.count == 2)
        for hand in ManHand.allCases {
            let a = try #require(fish[0].hands[hand]), b = try #require(fish[1].hands[hand])
            #expect(a.x == b.x && a.y == b.y, "\(hand): \(a) \(b)")
        }
        #expect(fish[0] != fish[1])
    }

    @Test func theLandingHoldsTheRodWhereTheOneHandedOneDid() throws {
        // Two hands on the rod, the front one on the pixel the one-handed landing had, so Lighthouse's landing fits as it is.
        let land = try #require(ManSprites.frames(.land).first)
        #expect(land.hands[.front]?.x == 23 && land.hands[.front]?.y == 6)
        let back = try #require(land.hands[.back])
        #expect(back.y < 16, "the back hand is up on the rod, not at his side: \(back)")
    }

    @Test func aTurnedFrameDrawsItsEyesAndAnUprightOneHasAFace() {
        // blown, flail, tumble, climb 0–1 and roll 0–1 are turned further than an upright face allows: their eyes are
        // drawn in, two open eyes of 3 or 4 pixels, and no face anchor is written. Every other frame of the storm's and
        // the rod's poses has one, and no eye pixel of its own.
        func turned(_ pose: ManPose, _ i: Int) -> Bool {
            [.blown, .flail, .tumble].contains(pose) || ([.climb, .roll].contains(pose) && i < 2)
        }
        for pose in [ManPose.slip, .tumble, .blown, .flail, .climb, .roll, .fish, .cast, .bite, .land] {
            for (i, frame) in ManSprites.frames(pose).enumerated() {
                let eyes = frame.sprite.pixels.filter { $0 == ManSprites.Index.eye }.count
                #expect((frame.face == nil) == turned(pose, i), "\(pose) \(i)")
                if turned(pose, i) {
                    #expect(eyes >= 3 && eyes <= 4, "\(pose) \(i): \(eyes) eye pixels")
                } else {
                    #expect(eyes == 0, "\(pose) \(i): \(eyes) eye pixels")
                }
            }
        }
    }

    @Test func sheetParsesOriginHandsAndEyes() throws {
        let rows = String(repeating: "\(String(repeating: ".", count: 29))\n", count: 30)
        let large = try #require(
            try ManSheet.parse("frame x 0 29 30 at -3 -8 face 9 9 front 20 15 back 2 15 eyes 11 10\n" + rows)["x"]?.first)
        #expect(large.sprite.width == 29 && large.sprite.height == 30)
        #expect(large.origin == (x: -3, y: -8))
        #expect(large.face?.x == 9 && large.face?.y == 9)
        #expect(large.hands[.front]?.x == 20 && large.hands[.front]?.y == 15)
        #expect(large.hands[.back]?.x == 2 && large.hands[.back]?.y == 15)
        #expect(large.eyes?.x == 11 && large.eyes?.y == 10)
        // A step-1 line is a frame in his box, with no hands and no eyes.
        let plain = try #require(try ManSheet.parse("frame y 0 1 1 face 1 0\na\n")["y"]?.first)
        #expect(plain.origin == (x: 0, y: 0))
        #expect(plain.hands.isEmpty && plain.eyes == nil)
        // A frame differs from one that holds a hand elsewhere.
        let sprite = IndexedSprite(width: 1, height: 1, pixels: [1])
        #expect(
            ManFrame(sprite: sprite, face: nil, hands: [.front: (1, 2)])
                != ManFrame(sprite: sprite, face: nil, hands: [.front: (1, 3)]))
        #expect(
            ManFrame(sprite: sprite, face: nil, hands: [.front: (1, 2)])
                == ManFrame(sprite: sprite, face: nil, hands: [.front: (1, 2)]))
        // A key the format does not know, or one given twice, is refused.
        #expect(throws: ManSheet.Failure.self) { try ManSheet.parse("frame y 0 1 1 hat 1 0\na\n") }
        #expect(throws: ManSheet.Failure.self) { try ManSheet.parse("frame y 0 1 1 front 1 0 front 1 0\na\n") }
    }

    @Test func pointsMirrorAboutHisMiddle() {
        #expect(ManSprites.mirrored((20, 15)) == (2, 15))
        #expect(ManSprites.mirrored((11, 9)) == (11, 9))
    }

    @Test func sheetReadsItsFormat() throws {
        let text = """
            frame stand 0 3 2 face 1 0
            a.E
            .z.
            frame walk 0 1 1
            a
            frame walk 1 1 1
            b

            """
        let sheet = try ManSheet.parse(text)
        let stand = try #require(sheet["stand"]?.first)
        #expect(stand.sprite == IndexedSprite(width: 3, height: 2, pixels: [1, 0, 31, 0, 26, 0]))
        #expect(stand.face?.x == 1 && stand.face?.y == 0)
        #expect(sheet["walk"]?.count == 2)
        #expect(sheet["walk"]?[1].sprite.pixels == [2])
        // More rows than the header says, and a frame index with a gap before it, are refused.
        #expect(throws: ManSheet.Failure.self) { try ManSheet.parse("frame stand 0 2 1\nab\nab\n") }
        #expect(throws: ManSheet.Failure.self) { try ManSheet.parse("frame walk 1 1 1\na\n") }
    }
}

extension ManSpritesTests {
    /// Carrying a thing of the theme's: `hold` and `lead` walk at the walk's pace, their two walking frames differ in his legs, and in
    /// every frame the pixel the thing's grip is laid on (`ManHold.hand`, `ManLead.hand`) is his arm's: his body's
    /// blue or the line round it, within a pixel of the hand the bake drew his front arm to; in his arms that hand is
    /// out past his body, and leading it is raised to the bar [judge 1, round 1]. Standing and turning, his
    /// feet are where they are standing in `stand`, so a step from one to the other never moves them.
    @Test func hisCarryingPosesWalk() throws {
        let body = ManSprites.Index.bodyShadow...ManSprites.Index.bodyHi
        let standing = try #require(Self.feet(ManSprites.frames(.stand)[0]))
        for (pose, walk, still, hands) in [
            (ManPose.hold, ManHold.walk, [ManHold.stand, ManHold.turn], ManHold.hand),
            (.lead, ManLead.walk, [ManLead.stand, ManLead.turn], ManLead.hand),
        ] {
            #expect(ManSprites.frameRate(pose) == ManSprites.frameRate(.walk), "\(pose)")
            let frames = ManSprites.frames(pose)
            try #require(frames.count == hands.count, "\(pose) has \(frames.count) frames for \(hands.count) hands")
            func blue(_ f: ManFrame) -> Set<[Int]> {
                Set(Self.pixels(f).filter { body.contains($0.ink) }.map { [$0.x, $0.y] })
            }
            #expect(blue(frames[walk]) != blue(frames[walk + 1]), "\(pose): his legs do not walk")
            // Walking, his legs swing and may hide his boots behind the line round them, but his soles stay on the row
            // he stands on: neither walking frame lifts him off it.
            let ground = Self.pixels(ManSprites.frames(.stand)[0]).map(\.y).max()
            for frame in [walk, walk + 1] {
                #expect(
                    Self.pixels(frames[frame]).map(\.y).max() == ground,
                    "\(pose) \(frame): his walking feet are off the row he stands on")
            }
            for frame in still {
                #expect(Self.feet(frames[frame]) == standing, "\(pose) \(frame): his feet moved from where he stands")
            }
            for (i, f) in frames.enumerated() {
                let at = hands[i]
                let ink = Self.pixels(f).first { $0.x == at.x && $0.y == at.y }?.ink
                #expect(
                    ink.map { body.contains($0) || $0 == ManSprites.Index.outline } == true,
                    "\(pose) \(i): the grip's pixel \(at) is \(ink.map(String.init) ?? "empty"), not his arm")
                // In his arms the thing is held out at his front side, past his body; led, his hand is raised to its
                // handlebar at his eyes' height [judge 1, round 1].
                if pose == .hold, i != ManHold.turn {
                    #expect(at.x > ManSprites.pointSize.width - 4, "hold \(i): his hand at \(at) is not out past his body")
                }
                if pose == .lead {
                    #expect(
                        at.y < ManHold.hand[ManHold.stand].y,
                        "lead \(i): his hand at \(at) is not raised above where he holds a thing in his arms")
                }
                let drawn = try #require(f.hands[.front], "\(pose) \(i) has no front hand")
                // In his arms' turn the thing stands behind him, his hands on its sides, not at its grip.
                if pose == .hold, i == ManHold.turn { continue }
                #expect(
                    abs(drawn.x - at.x) <= 1 && abs(drawn.y - at.y) <= 1,
                    "\(pose) \(i): the grip's pixel \(at) is off his front hand at \(drawn)")
            }
        }
    }
}
