import CoreGraphics
import CozyCore
import Foundation
import Testing

@testable import ThemeKit

@Suite struct ManBakeTests {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    @Test func sheetsAreBaked() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("man-bake-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        try ManBake.write(to: out)
        let checkedIn = Self.repo.appendingPathComponent("Sources/CozyCore/Resources/Man")
        for name in ManBake.fileNames {
            let fresh = try Data(contentsOf: out.appendingPathComponent(name))
            let kept = try Data(contentsOf: checkedIn.appendingPathComponent(name))
            #expect(fresh == kept, "\(name) differs from a fresh bake: run swift run cozydev-theme man --out Sources/CozyCore/Resources/Man")
        }
    }

    @Test func manFillsHisBoxAtTheScale() throws {
        // His stand frame fills his 23 × 22 pt box a little less than 1.15 times the appendix's size, where the free
        // pixel round him is a whole point.
        let placement = ManBake.Placement(
            parts: ManFigure.man, box: ManBake.manBox, anchor: ManBake.manFeet, fromTop: false)
        let fit = try placement.fit(ManFigure.poses["stand"]![0])
        #expect(fit >= 1.12 && fit <= 1.14, "\(fit)")
    }

    @Test func standKeepsItsBox() throws {
        // Standing he is his 23 × 22 box at its own top left, pixel for pixel the sheet's.
        let stand = try ManBake.manFrame(FigurePose(), name: "stand", index: 0, face: nil, view: try ManBake.manView())
        #expect(stand.sprite.width == 23 && stand.sprite.height == 22)
        #expect(stand.origin == (x: 0, y: 0))
        #expect(stand.sprite.pixels == ManSprites.frames(.stand)[0].sprite.pixels)
    }

    @Test func handsMoveWithTheArms() throws {
        // His front arm turned up and forward lifts his front hand; the back hand stays where it was.
        let view = try ManBake.manView()
        let stand = try ManBake.manFrame(FigurePose(), name: "stand", index: 0, face: nil, view: view)
        let raised = try ManBake.manFrame(
            FigurePose(parts: ["armR": PartMove(rotation: -1.2)]), name: "fixture", index: 0, face: nil, view: view)
        let before = try #require(stand.hands[.front]), after = try #require(raised.hands[.front])
        #expect(after.y < before.y)
        #expect(raised.hands[.back]?.x == stand.hands[.back]?.x && raised.hands[.back]?.y == stand.hands[.back]?.y)
        // Standing, the front hand is on his right, the way he faces, and his eyes lie between his hands.
        let back = try #require(stand.hands[.back]), eyes = try #require(stand.eyes)
        #expect(before.x > back.x)
        #expect(back.x < eyes.x && eyes.x < before.x && eyes.y < before.y)
    }

    @Test func aPoseReachesOutsideHisBox() throws {
        // His cap lifted 3 pt above his head grows the sprite upward: its origin moves up, his box stays inside it,
        // and his outline is not cut at its top. One reaching too far, up or under, is refused.
        let view = try ManBake.manView()
        var lifted = FigurePose()
        for name in ["cap", "spots0", "spots1", "spots2"] { lifted.parts[name] = PartMove(dy: -3) }
        let frame = try ManBake.manFrame(lifted, name: "fixture", index: 0, face: nil, view: view)
        #expect(frame.origin.x == 0 && frame.origin.y < 0)
        #expect(frame.sprite.width == 23 && frame.sprite.height == 22 - frame.origin.y)
        let s = frame.sprite
        #expect((0..<s.width).allSatisfy { [0, ManSprites.Index.outline].contains(s.pixels[$0]) })
        #expect(s.pixels.prefix(s.width).contains(ManSprites.Index.outline))
        // A cap thrown far beyond `maxSprite` is refused by name and frame.
        for name in ["cap", "spots0", "spots1", "spots2"] { lifted.parts[name] = PartMove(dy: -20) }
        #expect(throws: ManBake.Failure.spriteTooLarge("fixture", 2)) {
            try ManBake.manFrame(lifted, name: "fixture", index: 2, face: nil, view: view)
        }
        // A frame reaching under his box further than his overlay leaves room for (`ManSprites.reachBelow`), where the
        // app would cut it, is refused by name and frame: a ski laid a row past that room.
        let view2 = ManFigure.Drawings.view
        var under = FigurePose()
        let tip = CGPoint(x: 11.5, y: Double(ManSprites.pointSize.height + ManSprites.reachBelow) + 0.5)
            .applying(view2.inverted())
        under.parts["skiR"] = PartMove(dx: tip.x, dy: tip.y)
        #expect(throws: ManBake.Failure.reachesTooFarUnder("fixture", 3)) {
            try ManBake.manFrame(under, name: "fixture", index: 3, face: nil, view: view)
        }
    }

    @Test func rigUsesTheShadingGroups() {
        // FigureRaster's shading keys off these two group names.
        let groups = Set(ManFigure.man.map(\.group))
        #expect(groups.contains("leg"))
        #expect(groups.contains("face"))
        // The eyes are the faces' (Task 4), not the body's.
        #expect(!ManFigure.man.contains { $0.ramp == .eye })
    }

    @Test func badPathIsLoud() {
        let part = FigurePart(
            name: "typo", group: "body", ramp: .body, detail: false, shapes: [.path("M0 0 L1 1 X")], pivot: .zero)
        #expect(throws: FigurePath.ParseError.self) {
            try FigureRaster.render(
                [part], pose: FigurePose(), box: CGRect(x: 0, y: 0, width: 4, height: 4), indices: { _, _ in 1 })
        }
    }

    @Test func unknownPartInPoseIsLoud() {
        // A pose that moves a part the rig does not have is a typo, not a part at rest.
        #expect(throws: FigureRaster.Failure.self) {
            try FigureRaster.render(
                ManFigure.man, pose: FigurePose(parts: ["nope": PartMove(dx: 1)]),
                box: CGRect(x: 0, y: 0, width: 23, height: 22), indices: { _, _ in 1 })
        }
    }

    @Test func scaleStretchesAboutThePivot() throws {
        // A 2 × 2 pt square at the bottom of a 4 pt box, stretched to twice its height about its bottom edge.
        let part = FigurePart(
            name: "sq", group: "body", ramp: .body, detail: false,
            shapes: [.roundRect(CGRect(x: 1, y: 2, width: 2, height: 2), radius: 0)], pivot: CGPoint(x: 2, y: 4))
        let s = try FigureRaster.render(
            [part], pose: FigurePose(parts: ["sq": PartMove(scaleY: 2)]), box: CGRect(x: 0, y: 0, width: 4, height: 4),
            indices: { _, shade in shade == .outline ? 9 : 1 })
        // Rows 0–3 of columns 1–2 are the square's; its width keeps.
        for y in 0..<4 {
            #expect(s.pixels[y * 4 + 1] == 1)
            #expect(s.pixels[y * 4 + 2] == 1)
            #expect(s.pixels[y * 4 + 0] == 9)
        }
    }

    @Test func everyPoseNamesOnlyRigParts() {
        let man = Set(ManFigure.man.map(\.name)), klump = Set(ManFigure.klump.map(\.name))
        for (name, frames) in ManFigure.poses {
            // A lying pose moves the eyes it draws into itself, which its rig has (`ManFigure.rig(for:)`).
            for pose in frames {
                #expect(Set(pose.parts.keys).isSubset(of: man.union(ManFigure.rig(for: pose).map(\.name))), "\(name)")
            }
            #expect(ManFigure.faceAnchors[name]?.count == frames.count, "\(name) has a face anchor a frame")
        }
        for (name, frames) in ManFigure.klumpPoses {
            for pose in frames { #expect(Set(pose.parts.keys).isSubset(of: klump), "\(name)") }
        }
    }

    @Test func everyDraftFitsAndIsNamed() throws {
        // A draft, for a checkpoint still to come, is a pose's or a moment's, fits the largest sprite, names only parts
        // of the rig, and a moment's draft has a hold a frame under `<moment>/<variant>`. The klump's drafts are its
        // poses' and stay inside its box with their outline and glow round them. Between checkpoints both are empty.
        let view = try ManBake.manView()
        let moments = Set(ManMoment.allCases.map(\.rawValue))
        let poses = Set(ManPose.allCases.map(\.rawValue))
        for (name, variants) in ManFigure.drafts {
            #expect(poses.contains(name) || moments.contains(name), "\(name)")
            for (letter, frames) in variants {
                let key = "\(name)/\(letter)"
                #expect(!frames.isEmpty, "\(key)")
                for (i, pose) in frames.enumerated() {
                    _ = try ManBake.manFrame(
                        pose, name: key, index: i, face: ManFigure.faceAnchor(in: pose), view: view)
                }
                guard moments.contains(name) else { continue }
                let holds = try #require(ManSprites.momentHolds[key], "\(key) has holds")
                #expect(holds.count == frames.count && holds.allSatisfy { $0 > 0 }, "\(key)")
            }
        }
        let klumpNames = Set(KlumpPose.allCases.map(\.rawValue))
        for (name, variants) in ManFigure.klumpDrafts {
            #expect(klumpNames.contains(name), "klump/\(name)")
            for (letter, frames) in variants {
                #expect(!frames.isEmpty)
                for pose in frames {
                    let b = try FigureRaster.bounds(
                        ManFigure.klump, pose: pose, view: ManBake.klumpView(hanging: name == "hang"))
                    #expect(ManBake.klumpBox.insetBy(dx: 1.5, dy: 1.5).contains(b), "klump/\(name)/\(letter): \(b)")
                }
            }
        }
    }

    /// The storm's and the rod's poses are baked frame for frame as the board showed them at Checkpoint A, without
    /// the cap's lag: their frames are different drawings, not beats of one, and the lag would pull his cap off in the
    /// pull-up, the roll, the cast and the bite.
    /// Step 3's `sit`, `pack` and `yawn` are baked the same way, as the board showed their drafts, and so is
    /// `conjure`, the draft picked. The tea at the rail's `pour` and `sip`, and
    /// `gaze` at a railing, are too; `cup` and `carry` loop by the clock and keep the lag. So is the climb up a ladder,
    /// with the pair on his back and without: a hand and the other foot reach in turn, different drawings, not a bob.
    @Test func theStormsAndTheRodsPosesAreBakedAsTheBoardShowedThem() throws {
        #expect(ManBake.heldAsDrawn == [
            "fish", "cast", "bite", "land", "slip", "tumble", "blown", "flail", "climb", "roll", "sit", "pack", "yawn",
            "conjure", "pour", "sip", "gaze", "ski", "ladder", "ladderCarry",
        ])
        let view = try ManBake.manView()
        for name in ManBake.heldAsDrawn {
            let poses = try #require(ManFigure.poses[name], "\(name) is drawn")
            let drawn = try ManBake.drawn(pose: name)
            let pose = try #require(ManPose(rawValue: name))
            let baked = ManSprites.frames(pose)
            #expect(baked.count == poses.count && drawn.count == poses.count, "\(name)")
            for (i, drawing) in poses.enumerated() where i < baked.count && i < drawn.count {
                // The board draws a draft as it is, with `manFrame` and nothing else.
                let board = try ManBake.manFrame(
                    drawing, name: name, index: i, face: ManFigure.faceAnchor(in: drawing), view: view)
                let bake = try ManBake.manFrame(
                    drawn[i], name: name, index: i, face: ManFigure.faceAnchor(in: drawn[i]), view: view)
                #expect(bake == board, "\(name) \(i) is baked with the cap's lag")
                #expect(baked[i] == board, "\(name) \(i) in the sheet is not the board's drawing")
            }
        }
        // Every other pose of more than one frame keeps the lag: the walk's second frame has its cap where the first
        // has it.
        let walk = ManFigure.poses["walk"]!, walkDrawn = try ManBake.drawn(pose: "walk")
        #expect(walkDrawn[1].parts["cap"]?.dy != walk[1].parts["cap"]?.dy)
    }

    /// On skis his skis lie on the snow before his feet, the row a ski pointing at you reaches under his box, and
    /// nothing of them reaches under that: in every frame of the run's table, the tuck, the landing, the push, the
    /// stop, the glide off the lift and the binding's the skis' lowest row is that row; in the air they are clear of it
    /// by two rows or more. The skis are rasterised alone, outline included, in each frame's moves as the bake draws
    /// them.
    @Test func hisSkisLieOnTheSnowAndLeaveItInTheAir() throws {
        let frames = try ManBake.drawn(pose: "ski")
        let onSnow = ManHeadings.table(.ski).map(\.frame) + [
            ManSki.tuck, ManSki.land, ManSki.push, ManSki.stop, ManSki.glideOff, ManSki.stepInToe, ManSki.stepInHeel,
            ManSki.stepOutHeel, ManSki.stepOutToe,
        ]
        try #require(frames.count > max(ManSki.air, onSnow.max() ?? 0), "ski has \(frames.count) frames")
        let view = try ManBake.manView()
        let skis = ManFigure.props.filter { ["skiL", "skiR"].contains($0.name) }
        try #require(skis.count == 2)
        // The snow is the row under his boots that a ski pointing at you reaches, under his box.
        let lowest = Int(ManFigure.Drawings.skiSnow)
        // A box larger than any frame, with room under his box to show a ski that reaches there.
        let box = CGRect(x: -8, y: -10, width: 40, height: 50)
        func bottom(_ i: Int) throws -> Int {
            let names = Set(skis.map(\.name))
            let only = FigurePose(parts: frames[i].parts.filter { names.contains($0.key) })
            let s = try FigureRaster.render(skis, pose: only, box: box, view: view, indices: ManBake.manIndex)
            let rows = s.pixels.indices.filter { s.pixels[$0] != 0 }.map { Int(box.minY) + $0 / s.width }
            return try #require(rows.max(), "ski \(i) has no skis")
        }
        for i in onSnow {
            let b = try bottom(i)
            #expect(b == lowest, "ski \(i): the skis reach row \(b), not \(lowest)")
        }
        let air = try bottom(ManSki.air)
        #expect(air <= lowest - 2, "ski \(ManSki.air), the air: the skis reach row \(air)")
    }

    @Test func momentsAreNotPoses() throws {
        // The moments are baked into his sheet as `moment-<case>`, and no such name is a pose.
        let sheet = try ManSheet.parse(try ManBake.man())
        let names = sheet.keys.filter { $0.hasPrefix(ManSprites.momentPrefix) }
        #expect(Set(names) == Set(ManMoment.allCases.map { ManSprites.momentPrefix + $0.rawValue }))
        for name in names { #expect(ManPose(rawValue: name) == nil, "\(name)") }
        #expect(Set(ManFigure.moments.keys) == Set(ManMoment.allCases))
        // A draft left in the tables stops the bake: what ships is only what was chosen.
        #expect(throws: ManBake.Failure.draftsLeft(["wave/a"])) {
            try ManBake.sheets(drafts: ["wave": ["a": [FigurePose()]]], klumpDrafts: [:])
        }
        #expect(throws: ManBake.Failure.draftsLeft(["klump/lean/b"])) {
            try ManBake.sheets(drafts: [:], klumpDrafts: ["lean": ["b": [FigurePose()]]])
        }
    }

    @Test func capLagsTheBody() throws {
        // In a pose or moment of more than one frame the cap and its spots take the body's up-and-down move of the
        // frame before, wrapping for a looping pose and keeping its own in a moment's first frame. A lag that lifts
        // the cap is the body's move exactly; one that would drop it is kept short of his eyes
        // (`brimNeverCoversTheEyes`), so it is at most the body's move and never upward.
        func dy(_ pose: FigurePose, _ part: String) -> Double { pose.parts[part]?.dy ?? 0 }
        func check(_ own: [FigurePose], _ drawn: [FigurePose], looping: Bool, _ label: String) {
            #expect(own.count == drawn.count)
            for i in own.indices {
                let lag: Double
                if i == 0 && !looping {
                    lag = 0
                } else {
                    let before = own[(i + own.count - 1) % own.count]
                    lag = dy(before, "body") - dy(own[i], "body")
                }
                for part in ["cap", "spots0", "spots1", "spots2"] {
                    let moved = dy(drawn[i], part) - dy(own[i], part)
                    if lag <= 0 {
                        #expect(abs(moved - lag) < 1e-9, "\(label) \(i) \(part): \(moved) against \(lag)")
                    } else {
                        #expect(moved >= -1e-9 && moved <= lag + 1e-9, "\(label) \(i) \(part): \(moved) against \(lag)")
                    }
                    let capMoved = dy(drawn[i], "cap") - dy(own[i], "cap")
                    #expect(abs(moved - capMoved) < 1e-9, "the spots move with the cap")
                }
                for part in ["body", "face", "armL", "armR", "legL", "legR"] {
                    #expect(dy(drawn[i], part) == dy(own[i], part), "\(label) \(i) \(part) keeps its own move")
                }
            }
        }
        let walk = ManFigure.poses["walk"]!, greet = ManFigure.moments[.greet]!
        check(walk, try ManBake.drawn(walk, looping: true), looping: true, "walk")
        check(greet, try ManBake.drawn(greet, looping: false), looping: false, "greet")
        // The walk's lag shows: its second frame's cap sits where its first frame's did.
        let walkDrawn = try ManBake.drawn(walk, looping: true)
        #expect(dy(walkDrawn[1], "cap") != dy(walk[1], "cap"))
        // One frame is not moving, so it has no lag.
        let stand = ManFigure.poses["stand"]!
        #expect(try ManBake.drawn(stand, looping: true).map { dy($0, "cap") } == stand.map { dy($0, "cap") })
    }

    @Test func chosenPosesKeepTheirFaces() throws {
        // Lying (`lie`, `sleep`), or turned in the storm, his eyes are drawn into him or hidden and no face is drawn
        // over him; seen from behind, on the lift, he has none. Upright his
        // face part stays upright (but in the run, whose lean is step 1's) and the rest face lands in it, every eye
        // pixel on the dark screen, in every frame as baked, the cap's lag and all.
        let view = try ManBake.manView()
        let rest = ManFigure.faces[.rest]!
        let restSprite = try ManBake.faceSprite(rest.frames[0], size: rest.size)
        let restEyes = restSprite.pixels.indices.filter { restSprite.pixels[$0] != 0 }
            .map { ($0 % restSprite.width, $0 / restSprite.width) }
        let screen = ManSprites.Index.faceShadow...ManSprites.Index.faceHi
        let named: [(String, [FigurePose])] = try ManFigure.poses.map { name, _ in
            (name, try ManBake.drawn(pose: name))
        } + ManFigure.moments.map { moment, frames in
            (ManSprites.momentPrefix + moment.rawValue, try ManBake.drawn(frames, looping: false))
        }
        for (name, frames) in named {
            for (i, pose) in frames.enumerated() {
                if name == "lie" || name == "sleep" {
                    #expect(ManFigure.faceAnchor(in: pose) == nil, "\(name) \(i) draws its own eyes")
                    continue
                }
                // A drawing turned further than an upright face allows draws its own eyes too
                // (`aTurnedFrameDrawsItsEyesAndAnUprightOneHasAFace` in ManSpritesTests).
                if ManFigure.drawsItsEyes(pose) { continue }
                // Seen from behind, on the lift, he has no face (`theLiftsFramesAreSeenFromBehind`).
                if ManFigure.seenFromBehind(pose) {
                    #expect(ManFigure.faceAnchor(in: pose) == nil, "\(name) \(i) is seen from behind")
                    continue
                }
                if name != "run" && name != "hurry" {
                    #expect(abs(pose.parts["face"]?.rotation ?? 0) <= 0.05, "\(name) \(i) keeps its face upright")
                }
                let frame = try ManBake.manFrame(
                    pose, name: name, index: i, face: ManFigure.faceAnchor(in: pose), view: view)
                let anchor = try #require(frame.face, "\(name) \(i) has a face")
                let s = frame.sprite
                for (x, y) in restEyes {
                    let px = anchor.x + x - frame.origin.x, py = anchor.y + y - frame.origin.y
                    let on = px >= 0 && py >= 0 && px < s.width && py < s.height
                        && screen.contains(s.pixels[py * s.width + px])
                    #expect(on, "\(name) \(i): the face's eye at \(x),\(y) is off his face")
                }
            }
        }
    }

    @Test func thingsAreBaked() throws {
        // The kept sheet of the small things is a fresh bake's, and it is one of the sheets the command writes.
        #expect(ManBake.fileNames.contains("things@1x.sheet"))
        let kept = try String(
            contentsOf: Self.repo.appendingPathComponent("Sources/CozyCore/Resources/Man/things@1x.sheet"),
            encoding: .utf8)
        #expect(try ManBake.things() == kept, "things@1x.sheet differs from a fresh bake: run swift run cozydev-theme man")
        // Its frames are the things' by name, in order, and nothing else.
        let sheet = try ManSheet.parse(kept)
        #expect(Set(sheet.keys) == Set(ThingSprites.frameNames))
        #expect(Set(ThingFigure.things.keys) == Set(ThingSprites.frameNames))
        for (name, drawing) in ThingFigure.things { #expect(sheet[name]?.count == drawing.frames.count, "\(name)") }
    }

    @Test func thingDraftsAreLeftOutOfTheBake() throws {
        // A thing's draft stops the bake as a pose's does, named `thing/<name>/<variant>`; none ships.
        #expect(ThingFigure.drafts.isEmpty)
        let small = try #require(ThingFigure.things["small"])
        #expect(throws: ManBake.Failure.draftsLeft(["thing/small/a"])) {
            try ManBake.sheets(drafts: [:], klumpDrafts: [:], thingDrafts: ["small": ["a": small]], faceDrafts: [:])
        }
        // A thing larger than an overlay holds is refused by name and frame.
        var large = small
        large.size = CGSize(width: 65, height: 8)
        #expect(throws: ManBake.Failure.spriteTooLarge("thing/small/a", 0)) {
            try ManBake.thingFrames(large, name: "thing/small/a")
        }
    }

    /// The two poses he carries a theme's thing in are in the sheet the bake writes, a frame for every hand point,
    /// and a theme names their frames by the engine's numbers: `cozy.holdFrame` is `ManHold`'s, `cozy.leadFrame`
    /// `ManLead`'s.
    @Test func hisCarryingFramesBakeAndAThemeNamesThem() throws {
        let man = try #require(try ManBake.sheets().first { $0.name == "man@1x.sheet" }?.text)
        let sheet = try ManSheet.parse(man)
        #expect(sheet["hold"]?.count == ManHold.hand.count, "hold has \(sheet["hold"]?.count ?? 0) frames")
        #expect(sheet["lead"]?.count == ManLead.hand.count, "lead has \(sheet["lead"]?.count ?? 0) frames")
        let source = "function generate(input) { return {hold: cozy.holdFrame, lead: cozy.leadFrame}; }"
        let scripts = try #require(Bake.library) + [(name: "test.js", source: source)]
        let json = try JSSandbox(budget: JSBudget()).run(scripts: scripts, call: "generate", argument: "{}").json
        let given = try JSONDecoder().decode([String: [String: Int]].self, from: Data(json.utf8))
        #expect(given["hold"] == Dictionary(uniqueKeysWithValues: ManHold.named.map { ($0.name, $0.frame) }))
        #expect(given["lead"] == Dictionary(uniqueKeysWithValues: ManLead.named.map { ($0.name, $0.frame) }))
    }

    /// His frames for the roof are in the sheet the bake writes, and a theme names them by the engine's numbers:
    /// `skiBack` has a frame for every name `cozy.skiBackFrame` gives, which are `ManSkiBack`'s; `ski` has the sink at
    /// the eave and the push off it, which `cozy.skiFrame` names as `ManSki` does; and the climb up a ladder has as many
    /// frames with the pair on his back as without.
    @Test func hisBackCarryAndLadderFramesBakeAndAThemeNamesThem() throws {
        let man = try #require(try ManBake.sheets().first { $0.name == "man@1x.sheet" }?.text)
        let sheet = try ManSheet.parse(man)
        let back = sheet["skiBack"]?.count ?? 0, ski = sheet["ski"]?.count ?? 0
        for (name, frame) in ManSkiBack.named {
            #expect(frame < back, "skiBack has \(back) frames, none for \(name) (\(frame))")
        }
        for (name, frame) in [("eaveSink", ManSki.eaveSink), ("eavePop", ManSki.eavePop)] {
            #expect(frame < ski, "ski has \(ski) frames, none for \(name) (\(frame))")
        }
        let climb = sheet["ladder"]?.count ?? 0
        #expect(climb > 1, "ladder has \(climb) frames")
        #expect(sheet["ladderCarry"]?.count == climb, "ladderCarry has \(sheet["ladderCarry"]?.count ?? 0), ladder \(climb)")
        let source = """
            function generate(input) {
              return {back: cozy.skiBackFrame, eave: {eaveSink: cozy.skiFrame.eaveSink, eavePop: cozy.skiFrame.eavePop}};
            }
            """
        let scripts = try #require(Bake.library) + [(name: "test.js", source: source)]
        let json = try JSSandbox(budget: JSBudget()).run(scripts: scripts, call: "generate", argument: "{}").json
        let given = try JSONDecoder().decode([String: [String: Int]].self, from: Data(json.utf8))
        #expect(given["back"] == Dictionary(uniqueKeysWithValues: ManSkiBack.named.map { ($0.name, $0.frame) }))
        #expect(given["eave"] == ["eaveSink": ManSki.eaveSink, "eavePop": ManSki.eavePop])
    }

    /// His frames for the tricks and the landings are in the sheet the bake writes, and a theme names every one of
    /// them by the engine's number: `ski` has a frame for each name `ManSki` gives after the push off the eave, and
    /// `cozy.skiFrame` gives each name that number.
    @Test func hisTrickFramesBakeAndAThemeNamesThem() throws {
        let man = try #require(try ManBake.sheets().first { $0.name == "man@1x.sheet" }?.text)
        let ski = try ManSheet.parse(man)["ski"]?.count ?? 0
        let tricks = ManSki.named.filter { $0.frame > ManSki.eavePop }
        #expect(!tricks.isEmpty, "ManSki names no frame after the push off the eave")
        for (name, frame) in tricks {
            #expect(frame < ski, "ski has \(ski) frames, none for \(name) (\(frame))")
        }
        let source = """
            function generate(input) {
              return cozy.skiFrame;
            }
            """
        let scripts = try #require(Bake.library) + [(name: "test.js", source: source)]
        let json = try JSSandbox(budget: JSBudget()).run(scripts: scripts, call: "generate", argument: "{}").json
        let given = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        for (name, frame) in tricks {
            #expect(given[name] as? Int == frame, "cozy.skiFrame.\(name) is \(String(describing: given[name])), not \(frame)")
        }
    }

    /// The tricks can be told apart (the design's "Hans nya rutor"): no two of his frames in the air for the grab, the
    /// spread eagle, the spin, the flip, the cork and the big grab are the same pixels, and none is the plain air over
    /// the slalom's bump, so a ride that names one shows a drawing of its own.
    @Test func everyTrickIsADrawingOfItsOwn() throws {
        let man = try #require(try ManBake.sheets().first { $0.name == "man@1x.sheet" }?.text)
        let frames = try ManSheet.parse(man)["ski"] ?? []
        let names = [
            "grabIn", "grab", "spreadIn", "spread", "spin0", "spin45", "spin90", "spin135", "spinBack0", "spinBack45",
            "spinBack90", "spinBack135", "flip45", "flip90", "flip135", "flip180", "flip225", "flip270", "flip315",
            "cork0", "cork1", "holdIn", "hold",
        ]
        let number = Dictionary(uniqueKeysWithValues: ManSki.named.map { ($0.name, $0.frame) })
        func drawing(_ name: String) throws -> ManFrame {
            let frame = try #require(number[name], "ManSki names no \(name)")
            try #require(frame < frames.count, "ski has \(frames.count) frames, none for \(name) (\(frame))")
            return frames[frame]
        }
        func same(_ a: ManFrame, _ b: ManFrame) -> Bool {
            a.sprite == b.sprite && a.origin.x == b.origin.x && a.origin.y == b.origin.y
        }
        let air = try drawing("air")
        let tricks = try names.map { ($0, try drawing($0)) }
        for (i, (name, frame)) in tricks.enumerated() {
            #expect(!same(frame, air), "\(name) is the plain air's drawing")
            for (other, drawn) in tricks[..<i] {
                #expect(!same(frame, drawn), "\(name) is the same drawing as \(other)")
            }
        }
    }

    /// The flip goes all the way round in the picture's plane: on the rig, before it is rasterised, the seven flip
    /// drawings in order are his tuck (`ManFigure.Drawings.flipTuck`) turned by 45° more each, his body, face and cap
    /// turned together; and in the middle one, upside down, his cap is under his boots.
    @Test func theFlipTurnsAllTheWayRound() throws {
        let ski = try #require(ManFigure.poses["ski"], "ski is not drawn")
        let flips = [
            ManSki.flip45, ManSki.flip90, ManSki.flip135, ManSki.flip180, ManSki.flip225, ManSki.flip270, ManSki.flip315,
        ]
        try #require(flips.allSatisfy { $0 < ski.count }, "ski has \(ski.count) drawings, not every flip")
        let tuck = ManFigure.Drawings.flipTuck
        func turn(_ pose: FigurePose, _ part: String) -> Double { pose.parts[part]?.rotation ?? 0 }
        func wrapped(_ a: Double) -> Double { let t = a.truncatingRemainder(dividingBy: 2 * .pi); return t < 0 ? t + 2 * .pi : t }
        for (k, frame) in flips.enumerated() {
            let want = Double(k + 1) * .pi / 4
            for part in ["body", "face", "cap"] {
                let got = wrapped(turn(ski[frame], part) - turn(tuck, part))
                #expect(abs(got - want) < 1e-6, "flip \(45 * (k + 1)): his \(part) is turned \(got * 180 / .pi)° from the tuck")
            }
        }
        let upsideDown = ski[ManSki.flip180]
        func at(_ part: String, _ p: CGPoint) -> CGPoint {
            let rig = ManFigure.rig(for: upsideDown).first { $0.name == part }!
            return ManFigure.moved(p, by: upsideDown.parts[part] ?? PartMove(), pivot: rig.pivot)
        }
        let cap = at("cap", ManFigure.capPivot), boots = [at("bootL", .zero), at("bootR", .zero)]
        #expect(boots.allSatisfy { cap.y > $0.y }, "at flip180 his cap is at \(cap.y), his boots at \(boots.map(\.y))")
    }

    /// He climbs a ladder with the pair and the poles on his back or without them (down again when the alarm takes
    /// him), and the two climbs are one: on the rig, before it is rasterised, every drawing of `ladderCarry` is the
    /// same frame of `ladder` with the parts of the load on his back (`ManFigure.Drawings.backLoad`) added, and every
    /// other part moved as it is there.
    @Test func theLadderIsTheSameClimbWithAndWithoutThePair() throws {
        let bare = try #require(ManFigure.poses["ladder"], "ladder is not drawn")
        let carried = try #require(ManFigure.poses["ladderCarry"], "ladderCarry is not drawn")
        #expect(bare.count == carried.count, "ladder has \(bare.count) drawings, ladderCarry \(carried.count)")
        let load = ManFigure.Drawings.backLoad
        func same(_ a: PartMove, _ b: PartMove) -> Bool {
            a.dx == b.dx && a.dy == b.dy && a.rotation == b.rotation && a.scaleY == b.scaleY && a.hidden == b.hidden
                && a.front == b.front && a.back == b.back
        }
        for (i, (without, with)) in zip(bare, carried).enumerated() {
            #expect(load.allSatisfy { with.parts[$0] != nil }, "ladderCarry \(i) has no load on his back")
            #expect(load.allSatisfy { without.parts[$0] == nil }, "ladder \(i) has the load on his back")
            let rest = with.parts.filter { !load.contains($0.key) }
            #expect(Set(rest.keys) == Set(without.parts.keys), "ladderCarry \(i) moves other parts than ladder \(i)")
            let changed = rest.filter { name, move in without.parts[name].map { !same($0, move) } ?? true }.keys.sorted()
            #expect(changed.isEmpty, "ladderCarry \(i) moves \(changed) otherwise than ladder \(i)")
            #expect(with.faceShift == without.faceShift, "ladderCarry \(i) shifts his face otherwise")
        }
    }
}
