import Foundation
import Testing
@testable import CozyCore

@Suite struct ManFaceTests {
    static func signals(waiting: SceneSignals.Waiting = .none, tool: ToolKind = .none) -> SceneSignals {
        var s = SceneSignals()
        s.waiting = waiting
        s.tool = tool
        return s
    }

    /// The longest run of non-transparent pixels along a row.
    static func longestRun(_ s: IndexedSprite) -> Int {
        var longest = 0
        for y in 0..<s.height {
            var run = 0
            for x in 0..<s.width {
                run = s.pixels[y * s.width + x] != 0 ? run + 1 : 0
                longest = max(longest, run)
            }
        }
        return longest
    }

    // MARK: The drawings

    @Test func restFaceEyes() {
        // The appendix's eyes relative to the anchor, a pixel wide and two tall, the right one 5 pt to the right, 1.15
        // times as far apart: 5.75 pt, which the bake puts on the pixel at 6, the bars kept on whole pixels.
        let s = ManSprites.face(.rest, frame: 0)
        #expect(s.width == 7)
        #expect(s.height == 5)
        for y in 0..<s.height {
            for x in 0..<s.width {
                let eye = [0, 6].contains(x) && y <= 1
                #expect(s.pixels[y * s.width + x] == (eye ? ManSprites.Index.eye : 0), "\(x),\(y)")
            }
        }
    }

    @Test func everyFaceIsDrawn() {
        // Every face has eye pixels, and only eye pixels or transparent ones, so the dark screen shows
        // through everywhere else.
        for face in ManFace.allCases {
            for i in 0..<ManSprites.faceFrameCount(face) {
                let s = ManSprites.face(face, frame: i)
                #expect(s.pixels.contains(ManSprites.Index.eye), "\(face) \(i)")
                #expect(s.pixels.allSatisfy { $0 == 0 || $0 == ManSprites.Index.eye }, "\(face) \(i)")
            }
        }
    }

    @Test func facesDifferFromRest() {
        // Each face but the ones that share a drawing on purpose looks different from rest.
        let rest = ManSprites.face(.rest, frame: 0)
        for face in ManFace.allCases where face != .rest {
            #expect(ManSprites.face(face, frame: 0) != rest, "\(face)")
        }
        // Happy is done's `^ ^`, held longer. The web scans, so no frame of it is the glance up.
        #expect(ManSprites.face(.happy, frame: 0) == ManSprites.face(.done, frame: 0))
        for i in 0..<ManSprites.faceFrameCount(.web) {
            #expect(ManSprites.face(.web, frame: i) != ManSprites.face(.lookUp, frame: 0))
        }
    }

    @Test func commandCursorBlinks() {
        // Two frames, the cursor on and off, changing 1.5 times a second; every other face is one held frame.
        #expect(ManSprites.faceFrameCount(.command) == 2)
        #expect(ManSprites.faceFrameRate(.command) == 1.5)
        let on = ManSprites.face(.command, frame: 0)
        let off = ManSprites.face(.command, frame: 1)
        #expect(on != off)
        #expect(off == ManSprites.face(.rest, frame: 0))
        // A frame past the last wraps round.
        #expect(ManSprites.face(.command, frame: 2) == on)
        for face in ManFace.allCases where face != .command && face != .web && face != .zz {
            #expect(ManSprites.faceFrameCount(face) == 1, "\(face)")
            #expect(ManSprites.faceFrameRate(face) == 0, "\(face)")
        }
    }

    @Test func zzGrowsASecondLetter() {
        // The yawn's face: two frames, a small z and then a z beside it, changing 1.5 times a second as the command
        // cursor does. The second frame keeps the first's letter and adds one, and neither is the shut eyes of sleep.
        #expect(ManSprites.faceFrameCount(.zz) == 2)
        #expect(ManSprites.faceFrameRate(.zz) == 1.5)
        let one = ManSprites.face(.zz, frame: 0), two = ManSprites.face(.zz, frame: 1)
        #expect(one.width == two.width && one.height == two.height)
        let lit = { (s: IndexedSprite) in Set(s.pixels.indices.filter { s.pixels[$0] != 0 }) }
        #expect(lit(one).isStrictSubset(of: lit(two)))
        #expect(lit(two).count == 2 * lit(one).count)
        #expect(one != ManSprites.face(.sleep, frame: 0))
        #expect(ManSprites.face(.zz, frame: 2) == one)
    }

    @Test func webScans() {
        // Three frames, the eyes a step further right in each, three steps a second, and then over again.
        #expect(ManSprites.faceFrameCount(.web) == 3)
        #expect(ManSprites.faceFrameRate(.web) == 3)
        let frames = (0..<3).map { ManSprites.face(.web, frame: $0) }
        func firstLit(_ s: IndexedSprite) -> Int {
            (0..<s.pixels.count).first { s.pixels[$0] != 0 }.map { $0 % s.width } ?? -1
        }
        #expect(firstLit(frames[0]) < firstLit(frames[1]) && firstLit(frames[1]) < firstLit(frames[2]))
        #expect(ManSprites.face(.web, frame: 3) == frames[0])
    }

    @Test func facesStayOnTheScreen() {
        // Drawn at a frame's anchor, every eye pixel of every face falls on the face's own colours, in every frame that
        // has an anchor, poses and moments alike. The anchor is in his box's pixels, and the sprite starts at the
        // frame's origin. In the frames where a hand is raised in front of his face, a wide face's (edit, web) outer
        // eye may fall on the hand instead, his body's colours, and the overlay leaves it out (`DocScene.overlay`);
        // in the cast's swing back any face's front eye may, and in the yawn's wide frame his hand at his mouth
        // covers the foot of an eye. `zz` is held to the yawn's frames and to standing.
        typealias I = ManSprites.Index
        let screen: Set<UInt8> = [I.faceShadow, I.face, I.faceHi]
        let handInFront: Set<String> = ["look", "gaze", "wave", "moment-greet", "moment-send"]
        let wide: Set<ManFace> = [.edit, .web]
        let hand: Set<UInt8> = [I.outline, I.bodyShadow, I.body, I.bodyHi]
        let named = ManPose.allCases.map { ("\($0)", ManSprites.frames($0)) }
            + ManMoment.allCases.map { (ManSprites.momentPrefix + $0.rawValue, ManSprites.moment($0)) }
        for (pose, frames) in named {
            for (n, frame) in frames.enumerated() {
                guard let anchor = frame.face else { continue }
                let body = frame.sprite
                for face in ManFace.allCases {
                    for i in 0..<ManSprites.faceFrameCount(face) {
                        let s = ManSprites.face(face, frame: i)
                        for p in s.pixels.indices where s.pixels[p] != 0 {
                            let x = anchor.x + p % s.width - frame.origin.x, y = anchor.y + p / s.width - frame.origin.y
                            let inside = x >= 0 && y >= 0 && x < body.width && y < body.height
                            let under = inside ? body.pixels[y * body.width + x] : 0
                            if handInFront.contains(pose) && wide.contains(face) && hand.contains(under) { continue }
                            // Swinging the rod back over his shoulder (`cast` 1) his front arm crosses his face beside
                            // the eye, as chosen at the storm and fishing pass's Checkpoint A: the
                            // arm covers any face's front eye there.
                            if pose == "cast" && n == 1 && hand.contains(under) { continue }
                            // Yawning wide (`yawn` 1) his back hand is at his mouth, before his face: it is what
                            // makes the drawing a yawn, and it covers the low pixels of any face's eye on that
                            // side, the first z's lower half among them.
                            if pose == "yawn" && n == 1 && hand.contains(under) { continue }
                            // In the sip (`sip` 1) his head is over to the mug at his face's front edge (the
                            // sip's drawing b): the mug, in the eyes' colour, and his hand round it cover a
                            // wide face's front eye, as a raised hand does.
                            if pose == "sip" && n == 1 && wide.contains(face)
                                && (hand.contains(under) || under == I.eye) { continue }
                            // `zz` is the yawn's face and shows only while he yawns. It is a row taller than the
                            // other faces as baked, so on a frame whose screen is a row shorter or whose face is
                            // moved (the walk's bob, the run, reading at his tea) its last row would fall off the
                            // screen, where the overlay leaves it out; it is held to the frames it is shown on, and
                            // to standing, which he yawns from.
                            if face == .zz && pose != "yawn" && pose != "stand" { continue }
                            // In the held grab (`ski`'s `hold`) the tails come up past his front shoulder before his
                            // face, as drawn for the roof line's second look: like a raised hand, they cover a wide
                            // face's front eye, and the overlay leaves it out.
                            if pose == "ski" && n == ManSki.hold && wide.contains(face) && under != 0
                                && !screen.contains(under) { continue }
                            #expect(screen.contains(under), "\(face) \(i) on \(pose) \(n): \(x),\(y)")
                        }
                    }
                }
            }
        }
    }

    @Test func shutEyesAreLines() {
        // Asleep and mid-blink the eyes are one-pixel lines, at least two pixels wide, so they never read as the open
        // eyes' dots.
        for face in [ManFace.sleep, .blink] {
            let s = ManSprites.face(face, frame: 0)
            let rows = Set(s.pixels.indices.filter { s.pixels[$0] != 0 }.map { $0 / s.width })
            #expect(rows.count == 1, "\(face)")
            #expect(Self.longestRun(s) >= 2, "\(face)")
        }
    }

    // MARK: Choosing

    @Test func sleepWins() {
        var chooser = FaceChooser()
        for waiting in [SceneSignals.Waiting.none, .asking, .done] {
            for tool in ToolKind.allCases {
                let face = chooser.face(
                    signals: Self.signals(waiting: waiting, tool: tool), asleep: true, glanceUntil: 5, happyUntil: 5,
                    at: 1)
                #expect(face == .sleep, "\(waiting) \(tool)")
            }
        }
    }

    @Test func zzWhileYawning() {
        var chooser = FaceChooser()
        for waiting in [SceneSignals.Waiting.none, .asking, .done] {
            for tool in ToolKind.allCases {
                let face = chooser.face(
                    signals: Self.signals(waiting: waiting, tool: tool), asleep: false, yawning: true, glanceUntil: 5,
                    happyUntil: 5, at: 1)
                #expect(face == .zz, "\(waiting) \(tool)")
            }
        }
        // Never otherwise, whatever else is going on.
        for waiting in [SceneSignals.Waiting.none, .asking, .done] {
            for tool in ToolKind.allCases {
                for until in [nil, 5.0] {
                    let face = chooser.face(
                        signals: Self.signals(waiting: waiting, tool: tool), asleep: false, yawning: false,
                        glanceUntil: until, happyUntil: until, at: 2)
                    #expect(face != .zz, "\(waiting) \(tool)")
                }
            }
        }
    }

    @Test func sleepBeatsZz() {
        var chooser = FaceChooser()
        let face = chooser.face(
            signals: Self.signals(), asleep: true, yawning: true, glanceUntil: nil, happyUntil: nil, at: 1)
        #expect(face == .sleep)
    }

    /// The yawn's face steps at its rate from wherever its clock is counted.
    @Test func aFacesFrameFollowsItsClock() {
        #expect(ManSprites.faceFrame(.zz, at: 0) == 0)
        #expect(ManSprites.faceFrame(.zz, at: 0.66) == 0)
        #expect(ManSprites.faceFrame(.zz, at: 0.67) == 1)
        #expect(ManSprites.faceFrame(.zz, at: 1.34) == 0)
        #expect(ManSprites.faceFrame(.rest, at: 12.3) == 0)
        #expect(ManSprites.faceFrame(.web, at: 0.7) == 2)
        #expect(ManSprites.faceFrame(.zz, at: .nan) == 0 && ManSprites.faceFrame(.zz, at: -0.1) == 1)
    }

    @Test func glanceThenTool() {
        var chooser = FaceChooser()
        let reading = Self.signals(tool: .read)
        #expect(chooser.face(signals: reading, asleep: false, glanceUntil: 1, happyUntil: nil, at: 0) == .lookUp)
        #expect(chooser.face(signals: reading, asleep: false, glanceUntil: 1, happyUntil: nil, at: 0.9) == .lookUp)
        #expect(chooser.face(signals: reading, asleep: false, glanceUntil: 1, happyUntil: nil, at: 1.0) == .read)
        #expect(chooser.face(signals: reading, asleep: false, glanceUntil: nil, happyUntil: nil, at: 1.2) == .read)
    }

    @Test func toolHeld() {
        var chooser = FaceChooser()
        func at(_ t: TimeInterval, _ tool: ToolKind) -> ManFace {
            chooser.face(signals: Self.signals(tool: tool), asleep: false, glanceUntil: nil, happyUntil: nil, at: t)
        }
        #expect(at(0, .edit) == .edit)
        #expect(at(0.5, .none) == .edit)
        #expect(at(1.0, .none) == .edit)
        #expect(at(1.49, .none) == .edit)
        #expect([ManFace.rest, .blink].contains(at(1.5, .none)))
        // A new tool waits out the old one's 1.5 s too, and then holds its own.
        #expect(at(10, .command) == .command)
        #expect(at(10.4, .web) == .command)
        #expect(at(11.5, .web) == .web)
        #expect(at(12, .read) == .web)
        #expect(at(13, .read) == .read)
    }

    @Test func everyToolHasItsFace() {
        let faces: [ToolKind: ManFace] = [
            .command: .command, .edit: .edit, .read: .read, .web: .web, .other: .other,
        ]
        for (tool, face) in faces {
            var chooser = FaceChooser()
            #expect(
                chooser.face(signals: Self.signals(tool: tool), asleep: false, glanceUntil: nil, happyUntil: nil, at: 0)
                    == face)
        }
    }

    @Test func askingAndDone() {
        var chooser = FaceChooser()
        #expect(
            chooser.face(
                signals: Self.signals(waiting: .asking, tool: .edit), asleep: false, glanceUntil: nil, happyUntil: nil,
                at: 0) == .asking)
        // Asking holds as long as the question waits.
        #expect(
            chooser.face(
                signals: Self.signals(waiting: .asking), asleep: false, glanceUntil: nil, happyUntil: nil, at: 60)
                == .asking)
        #expect(
            chooser.face(signals: Self.signals(waiting: .done), asleep: false, glanceUntil: nil, happyUntil: nil, at: 61)
                == .done)
    }

    @Test func doneIsQuick() {
        // The `^ ^` of done shows for a moment after the agent finishes, and then he rests again.
        var chooser = FaceChooser()
        let done = Self.signals(waiting: .done)
        #expect(chooser.face(signals: done, asleep: false, glanceUntil: nil, happyUntil: nil, at: 0) == .done)
        #expect(chooser.face(signals: done, asleep: false, glanceUntil: nil, happyUntil: nil, at: 0.9) == .done)
        #expect([ManFace.rest, .blink].contains(chooser.face(signals: done, asleep: false, glanceUntil: nil, happyUntil: nil, at: 1.0)))
        #expect([ManFace.rest, .blink].contains(chooser.face(signals: done, asleep: false, glanceUntil: nil, happyUntil: nil, at: 30)))
        // A new done after a question shows it again.
        _ = chooser.face(signals: Self.signals(waiting: .asking), asleep: false, glanceUntil: nil, happyUntil: nil, at: 40)
        #expect(chooser.face(signals: done, asleep: false, glanceUntil: nil, happyUntil: nil, at: 50) == .done)
    }

    @Test func happyAfterReturn() {
        var chooser = FaceChooser()
        #expect(
            chooser.face(
                signals: Self.signals(waiting: .asking, tool: .edit), asleep: false, glanceUntil: 3, happyUntil: 2,
                at: 1) == .happy)
        #expect(
            chooser.face(signals: Self.signals(), asleep: false, glanceUntil: nil, happyUntil: 2, at: 2) != .happy)
    }

    @Test func blinks() {
        // At rest he blinks for 0.15 s about every 4–6 s, at times fixed by t alone.
        func blinkStarts(_ chooser: inout FaceChooser) -> [TimeInterval] {
            var starts: [TimeInterval] = [], ends: [TimeInterval] = [], was = false
            for k in 0...24_000 {
                let t = Double(k) * 0.005
                let blink =
                    chooser.face(signals: Self.signals(), asleep: false, glanceUntil: nil, happyUntil: nil, at: t)
                    == .blink
                if blink && !was { starts.append(t) }
                if !blink && was { ends.append(t) }
                was = blink
            }
            for (s, e) in zip(starts, ends) { #expect(abs(e - s - 0.15) < 0.011, "blink at \(s) lasts \(e - s)") }
            return starts
        }
        var a = FaceChooser(), b = FaceChooser()
        let starts = blinkStarts(&a)
        #expect(starts.count >= 20 && starts.count <= 30, "\(starts.count) blinks in 120 s")
        for (s, next) in zip(starts, starts.dropFirst()) {
            #expect(next - s >= 4 - 0.011 && next - s <= 6 + 0.011, "\(next - s) s between blinks at \(s)")
        }
        #expect(blinkStarts(&b) == starts)
        // The answer at a time does not depend on what was asked before: a fresh chooser agrees anywhere.
        for t in starts.prefix(5) {
            var fresh = FaceChooser()
            #expect(fresh.face(signals: Self.signals(), asleep: false, glanceUntil: nil, happyUntil: nil, at: t + 0.05) == .blink)
        }
        // The gaps are not all the same.
        let gaps = Set(zip(starts, starts.dropFirst()).map { (($1 - $0) * 100).rounded() })
        #expect(gaps.count > 3)
    }
}
