import AppKit
import Foundation
import Metal
import Testing
@testable import CozyCore
@testable import SceneEngine

/// The man drawn in his own small overlay, from the sheets of its pixels a point (1 in the app, 2 in some tests),
/// with the scene's layers above his layer still passing in front of him.
@Suite struct FigureOverlayTests {
    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// A stand-in figure for the overlay's own geometry, 24 × 16 of five colours, so its numbers stay its own
    /// whatever the man's size: a round body with a transparent corner on every side.
    static let palette: [UInt32] = [0x0000_0000, 0x5FA8_A0FF, 0x1E2A_33FF, 0xF4F1_EAFF, 0xE39A_9AFF]
    static let standIn: IndexedSprite = {
        var pixels = [UInt8]()
        for y in 0..<16 {
            for x in 0..<24 {
                let dx = Double(x) - 11.5, dy = Double(y) - 7.5
                let r = (dx * dx) / 144 + (dy * dy) / 64
                pixels.append(r > 1 ? 0 : r > 0.7 ? 2 : UInt8(1 + (x + y) % 4 / 2 * 2))
            }
        }
        return IndexedSprite(width: 24, height: 16, pixels: pixels)
    }()

    /// The man's layer with a plates layer in front of it, holding a 2 × 2 pt red square at `square` when given,
    /// and the beam the alarm names.
    static func doc(square: Anchor?) -> SceneDoc {
        let red = Palette(stops: [PaletteStop(elevation: 0, colors: ["#ff0000"])])
        let plate = Plate(palette: "p", width: 2, height: 2, shapes: [Shape(geometry: .box(x: 0, y: 0, w: 2, h: 2), ink: 1)])
        return SceneDoc(
            name: "test", title: "Test", author: "cozydev", version: "1", license: "MIT", horizon: 0.3,
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 15, alpha: 0.9)], palettes: ["p": red],
            plates: ["square": plate], sprites: [:], places: ["home": Anchor(x: 20, y: 0)], paths: [], tracks: [:],
            schedules: [], routine: [], alarm: AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(name: "man", kind: .man, cadence: 1),
                LayerDoc(
                    name: "front", kind: .plates, cadence: 24,
                    items: square.map { [LayerItem(id: "square", plate: "square", anchor: $0)] } ?? []),
                LayerDoc(name: "beam", kind: .beam, cadence: 1),
            ])
    }

    func scene(_ doc: SceneDoc) throws -> DocScene {
        let scene = DocScene(doc: try DocSceneTests.validated(doc), world: { WorldInputs() })
        try scene.prepare(renderer)
        return scene
    }

    /// Reads an RGBA pixel of a bgra8Unorm texture the test made shared.
    static func pixel(_ texture: MTLTexture, _ x: Int, _ y: Int) -> [Int] {
        var bytes = [UInt8](repeating: 0, count: 4)
        texture.getBytes(&bytes, bytesPerRow: 4, from: MTLRegionMake2D(x, y, 1, 1), mipmapLevel: 0)
        return [Int(bytes[2]), Int(bytes[1]), Int(bytes[0]), Int(bytes[3])]
    }

    static func rgba(_ value: UInt32) -> [Int] {
        [Int(value >> 24), Int((value >> 16) & 0xFF), Int((value >> 8) & 0xFF), Int(value & 0xFF)]
    }

    static func man(x: Int, y: Int) -> FigureDraw {
        FigureDraw(
            box: SceneBox(x: x, y: y, width: 24, height: 16), sprite: standIn,
            paletteRGBA: palette, mirrored: false)
    }

    @Test func overlayClipsToTheView() throws {
        let draw = Self.man(x: -12, y: 30)
        let sprite = draw.sprite
        let overlay = try FigureOverlay(renderer: renderer)
        overlay.place(draw, viewSize: CGSize(width: 100, height: 100), backingScale: 2)
        // His box with the margin, 64 pt each side, 8 above and 9 below (what his skis reach under his box,
        // `ManSprites.reachBelow`), clipped at the view's left edge; the layer's y counts up from the view's bottom.
        let placement = try #require(overlay.placement)
        #expect(placement.padded == SceneBox(x: -76, y: 22, width: 152, height: 33))
        #expect(placement.visible == SceneBox(x: 0, y: 22, width: 76, height: 33))
        #expect(overlay.layer.frame == CGRect(x: 0, y: 100 - 55, width: 76, height: 33))
        #expect(placement.drawableSize == CGSize(width: 152, height: 66))
        #expect(overlay.layer.contentsScale == 2)
        #expect(!overlay.layer.isHidden)

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: 152, height: 64, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = [.renderTarget, .shaderRead]
        let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let buffer = try #require(renderer.queue.makeCommandBuffer())
        overlay.encode(draw, placement: placement, above: [], into: buffer, target: target)
        buffer.commit()
        buffer.waitUntilCompleted()
        // The sprite's right half at his place inside the overlay, 2 × 2 pixels a sprite pixel; transparent around.
        for y in 0..<64 {
            for x in 0..<152 {
                let sx = (x - (-12) * 2) / 2, sy = (y + 22 * 2 - 30 * 2)
                let inside = (0..<24).contains(sx) && sy >= 0 && sy < 32
                let index = inside ? Int(sprite.pixels[(sy / 2) * sprite.width + sx]) : 0
                let expected = index == 0 ? [0, 0, 0, 0] : Self.rgba(Self.palette[index])
                #expect(Self.pixel(target, x, y) == expected, "(\(x), \(y))")
            }
        }

        overlay.place(nil, viewSize: CGSize(width: 100, height: 100), backingScale: 2)
        #expect(overlay.layer.isHidden)
    }

    /// The overlay is clipped at the view's right and bottom edges too, and a figure wholly outside the view has no
    /// placement: its overlay is hidden and nothing is drawn for it.
    @Test func overlayClipsToTheRightAndBottom() throws {
        let view = CGSize(width: 100, height: 60)
        let overlay = try FigureOverlay(renderer: renderer)
        overlay.place(Self.man(x: 90, y: 50), viewSize: view, backingScale: 2)
        #expect(overlay.placement?.visible == SceneBox(x: 26, y: 42, width: 74, height: 18))
        #expect(overlay.layer.frame == CGRect(x: 26, y: 0, width: 74, height: 18))
        #expect(overlay.placement?.drawableSize == CGSize(width: 148, height: 36))

        for outside in [Self.man(x: 100, y: 10), Self.man(x: 10, y: 60), Self.man(x: -24, y: 10)] {
            #expect(FigureOverlay.placement(for: outside, keeping: overlay.placement, viewSize: view, backingScale: 2) == nil)
            overlay.place(outside, viewSize: view, backingScale: 2)
            #expect(overlay.layer.isHidden && !overlay.isPlaced)
        }
        // And `SceneRenderer.encodeFigures` draws nothing for a nil placement.
        let buffer = try #require(renderer.queue.makeCommandBuffer())
        let textures = LayerTextures(device: renderer.device)
        let drawn = renderer.encodeFigures(
            [Self.man(x: 100, y: 10)], overlays: [overlay], placements: [nil], only: [0], textures: textures,
            aboveMan: [], into: buffer)
        #expect(drawn.count == 1 && drawn[0] == nil)
        buffer.commit()
    }

    /// A walking step keeps the overlay's placement, so the frame presents with the buffer and never waits: every
    /// step of 1 pt either way inside the margin, across the view's left edge too, keeps it, and only leaving the
    /// padded box, a change of the view's grid or of the backing scale gives a new one.
    @Test func aStepKeepsThePlacement() throws {
        let view = CGSize(width: 400, height: 100)
        for start in [100, 2] {
            let first = try #require(
                FigureOverlay.placement(for: Self.man(x: start, y: 40), keeping: nil, viewSize: view, backingScale: 2))
            var current = first
            for step in 1...64 {
                // While some of him is in view: past the left edge he has no placement at all.
                for x in [start + step, start - step] where x > -24 {
                    let next = FigureOverlay.placement(
                        for: Self.man(x: x, y: 40), keeping: current, viewSize: view, backingScale: 2)
                    #expect(next == first, "x \(x) from \(start)")
                    current = next ?? current
                }
            }
            #expect(
                FigureOverlay.placement(for: Self.man(x: start + 65, y: 40), keeping: first, viewSize: view, backingScale: 2)
                    != first)
            #expect(
                FigureOverlay.placement(for: Self.man(x: start, y: 40), keeping: first, viewSize: CGSize(width: 401, height: 100), backingScale: 2)
                    != first)
            #expect(
                FigureOverlay.placement(for: Self.man(x: start, y: 40), keeping: first, viewSize: view, backingScale: 1)
                    != first)
        }
    }

    /// Drawing a figure at a new placement leaves the overlay's frame as it was: only `place`, in the transaction
    /// that presents the drawable, moves it, so its pixels and its frame show in the same frame. The drawable is
    /// the new size.
    @Test func encodeLeavesTheFrameToThePresent() throws {
        let view = CGSize(width: 200, height: 100)
        let overlay = try FigureOverlay(renderer: renderer)
        overlay.place(Self.man(x: 100, y: 20), viewSize: view, backingScale: 2)
        let before = overlay.layer.frame
        #expect(before == CGRect(x: 36, y: 55, width: 152, height: 33))

        // He walks out of the padded box: a new placement, clipped at the right edge, and a narrower drawable.
        let moved = Self.man(x: 165, y: 20)
        let placed = try #require(
            FigureOverlay.placement(for: moved, keeping: overlay.placement, viewSize: view, backingScale: 2))
        #expect(placed != overlay.placement)
        let buffer = try #require(renderer.queue.makeCommandBuffer())
        let drawable = overlay.encode(moved, at: placed, above: [], into: buffer)
        #expect(overlay.layer.frame == before)
        #expect(overlay.layer.drawableSize == CGSize(width: 198, height: 66))
        if let drawable { #expect(drawable.texture.width == 198 && drawable.texture.height == 66) }
        buffer.commit()
        buffer.waitUntilCompleted()

        overlay.place(placed, viewHeight: view.height)
        #expect(overlay.layer.frame == CGRect(x: 101, y: 55, width: 99, height: 33))
    }

    @Test func frontLayersPassInFront() throws {
        // Where the director puts him, asked of a scene without the square.
        let probe = try scene(Self.doc(square: nil))
        let frame = DocSceneTests.frame(0)
        _ = probe.revision(layer: 0, frame: frame)
        let man = try #require(probe.figureDraws(frame: frame).first)
        // The square over his middle, two of his body's pixels each way.
        let squareX = man.box.x + 11, squareTop = man.box.y + 7
        let square = Anchor(x: squareX, y: DocSceneTests.horizonRow - squareTop)

        let scene = try scene(Self.doc(square: square))
        let image = OffscreenRender.render(
            scene, renderer: renderer, width: DocSceneTests.width, height: DocSceneTests.height, frame: { _ in frame })
        #expect(image.width == DocSceneTests.width && image.height == DocSceneTests.height)
        let draw = try #require(scene.figureDraws(frame: frame).first)
        #expect(draw.box == man.box)

        func rgba(_ x: Int, _ y: Int) -> [Int] {
            let i = (y * image.width + x) * 4
            return image.pixels[i..<i + 4].map(Int.init)
        }
        let squarePixels = (squareX..<squareX + 2, squareTop..<squareTop + 2)
        var checked = 0
        for y in draw.box.y..<draw.box.y + draw.box.height {
            for x in draw.box.x..<draw.box.x + draw.box.width {
                if squarePixels.0.contains(x), squarePixels.1.contains(y) {
                    #expect(rgba(x, y) == [255, 0, 0, 255], "(\(x), \(y))")
                    continue
                }
                // One of his sheet's pixels to each of the image's.
                var column = x - draw.box.x
                if draw.mirrored { column = draw.sprite.width - 1 - column }
                let index = Int(draw.sprite.pixels[(y - draw.box.y) * draw.sprite.width + column])
                let expected = index == 0 ? [0, 0, 0, 0] : Self.rgba(draw.paletteRGBA[index])
                #expect(rgba(x, y) == expected, "(\(x), \(y))")
                checked += 1
            }
        }
        #expect(checked == 23 * 22 - 4)
    }

    @Test func manLayerDrawsNothing() throws {
        let scene = try scene(DocSceneTests.doc())
        let frame = DocSceneTests.frame(0)
        _ = scene.revision(layer: DocSceneTests.man, frame: frame)
        let man = try #require(scene.directorOutput(view: 1)).man
        #expect(!man.hidden)
        #expect(scene.drawsNothing(layer: DocSceneTests.man, frame: frame))
        let draws = scene.figureDraws(frame: frame)
        #expect(draws.count == 1, "he alone: his klump is under his cap")
        let draw = try #require(draws.first)
        #expect(draw.box == SceneBox(x: man.x, y: man.feetRow - 22, width: 23, height: 22))
        #expect(draw.mirrored == !man.facingRight)
    }

    /// The man's layer draws nothing, so his walk never redraws it: its revision stays while his draw moves, and
    /// asking it still walks his director.
    @Test func manLayerRevisionStaysAsHeWalks() throws {
        let scene = try scene(DocSceneTests.walkDoc)
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = DocSceneTests.day
        var revisions = Set<Int?>()
        var boxes = Set<Int>()
        for tick in 0...24 {
            let frame = DocSceneTests.frame(Double(tick) / 24, signals: tick == 0 ? SceneSignals() : asking)
            revisions.insert(scene.revision(layer: DocSceneTests.man, frame: frame))
            if let draw = scene.figureDraws(frame: frame).first { boxes.insert(draw.box.x) }
        }
        #expect(revisions.count == 1)
        #expect(boxes.count > 1, "he walked")
    }

    // MARK: The real man

    /// The man's draw in the base doc and where the director put him.
    func manDraw(
        _ scene: DocScene, frame: SceneFrame = DocSceneTests.frame(0)
    ) throws -> (draw: FigureDraw, man: ManPlacement) {
        _ = scene.revision(layer: DocSceneTests.man, frame: frame)
        let man = try #require(scene.directorOutput(view: 1)).man
        #expect(!man.hidden)
        let draw = try #require(scene.figureDraws(frame: frame).first)
        return (draw, man)
    }

    /// From his sheet he is a 23 × 22 sprite, a pixel a point, in his 23 × 22 pt box, his feet on the row the
    /// director gives.
    @Test func figureUsesTheSheet() throws {
        let (draw, man) = try manDraw(try scene(DocSceneTests.doc()))
        #expect(draw.sprite.width == 23 && draw.sprite.height == 22)
        #expect(draw.box == SceneBox(x: man.x, y: man.feetRow - 22, width: 23, height: 22))
        #expect(draw.box.y + draw.box.height == man.feetRow)
        #expect(draw.mirrored == !man.facingRight)
    }

    /// Lifted, his box is drawn that many points over his place's row, his x as it was.
    @Test func aLiftRaisesHisBox() throws {
        let scene = try scene(DocSceneTests.doc())
        let man = ManPlacement(x: 100, feetRow: 400, pose: .blown, frame: 0, facingRight: true, hidden: false, lift: 30)
        let draw = try #require(scene.manDraw(man, face: .rest, at: 0))
        #expect(draw.x == 100 && draw.top == 400 - 22 - 30)
        var ground = man
        ground.lift = 0
        #expect(try #require(scene.manDraw(ground, face: .rest, at: 0)).top == 400 - 22)
    }

    /// The brim rule with his gaze (ruling R9): for every frame with a face anchor, pose or moment, every face and
    /// each of its frames, and every gaze the director can ask for, the eyes are drawn only on his dark screen, never
    /// on the cap, its spots or the outline, and the gaze as shown loses no eye pixel the face shows looking straight.
    @Test func theGazeKeepsTheEyesOnTheScreen() {
        let screen = ManSprites.Index.faceShadow...ManSprites.Index.faceHi
        let frames = ManPose.allCases.flatMap { ManSprites.frames($0) } + ManMoment.allCases.flatMap { ManSprites.moment($0) }
        var checked = 0
        for shown in frames where shown.face != nil {
            for face in ManFace.allCases {
                for faceFrame in 0..<max(ManSprites.faceFrameCount(face), 1) {
                    func eyes(_ gaze: ManGaze) -> (sprite: IndexedSprite, count: Int) {
                        let sprite = DocScene.faced(shown, face: face, faceFrame: faceFrame, gaze: gaze)
                        return (sprite, zip(sprite.pixels, shown.sprite.pixels).filter { $0 != $1 }.count)
                    }
                    let straight = eyes(ManGaze(dx: 0, dy: 0)).count
                    for dx in -1...1 {
                        for dy in -1...1 {
                            let gaze = ManGaze(dx: dx, dy: dy)
                            let drawn = eyes(gaze)
                            for (i, (now, was)) in zip(drawn.sprite.pixels, shown.sprite.pixels).enumerated() where now != was {
                                #expect(now == ManSprites.Index.eye && screen.contains(was), "\(face) gaze \(gaze) at \(i)")
                            }
                            #expect(drawn.count >= straight, "\(face) \(faceFrame) gaze \(gaze): \(drawn.count) of \(straight)")
                            checked += 1
                        }
                    }
                }
            }
        }
        #expect(checked > 1000)
    }

    /// The face the agent's tool asks for is drawn over his frame with its top left on the frame's own anchor: its
    /// eyes are the eye's index there, and every other pixel is the frame's.
    @Test func faceOverlaid() throws {
        var reading = SceneSignals()
        reading.tool = .read
        let scene = try scene(DocSceneTests.doc())
        let (draw, man) = try manDraw(scene, frame: DocSceneTests.frame(0, signals: reading))
        let frames = ManSprites.frames(man.pose)
        let frame = frames[man.frame % frames.count]
        let anchor = try #require(frame.face, "\(man.pose) has a face")
        let face = ManSprites.face(.read, frame: 0)
        let width = frame.sprite.width
        #expect(draw.sprite.width == width && draw.sprite.height == frame.sprite.height)
        var eyes = 0
        for y in 0..<frame.sprite.height {
            for x in 0..<width {
                let fx = x - anchor.x, fy = y - anchor.y
                let onFace = (0..<face.width).contains(fx) && (0..<face.height).contains(fy)
                let faced = onFace ? face.pixels[fy * face.width + fx] : 0
                let expected = faced != 0 ? faced : frame.sprite.pixels[y * width + x]
                #expect(draw.sprite.pixels[y * width + x] == expected, "(\(x), \(y))")
                if faced != 0 { eyes += 1 }
            }
        }
        #expect(eyes > 0)
        #expect(draw.sprite != frame.sprite, "the read face differs from the frame's own")
    }

    /// At night his cap is the night's: with the world's sun at −20° the cap's base, index 3, is #23306e, and the
    /// palette is the night's with the second's twinkle.
    @Test func nightPalette() throws {
        let scene = try scene(DocSceneTests.doc())
        scene.adjustWorld = { $0.sun = SkyPosition(elevation: -20, azimuth: 270) }
        let (draw, _) = try manDraw(scene)
        #expect(draw.paletteRGBA[3] == 0x2330_6EFF)
        #expect(
            draw.paletteRGBA
                == ManPalette.twinkled(
                    ManPalette.man(elevation: -20, azimuth: 270), second: 0, elevation: -20, moving: true))
    }

    @Test func hiddenViewHidesOverlays() throws {
        let scene = try scene(DocSceneTests.doc())
        let engine = try SceneEngine(renderer: renderer, content: scene, system: SystemMotionState())
        let view = engine.makeView()
        view.setFrameSize(NSSize(width: 320, height: 200))
        let overlays = view.figureOverlays
        #expect(!overlays.isEmpty)
        let draw = FigureDraw(
            box: SceneBox(x: 10, y: 10, width: 24, height: 16), sprite: Self.standIn,
            paletteRGBA: Self.palette, mirrored: false)
        for overlay in overlays { overlay.place(draw, viewSize: CGSize(width: 320, height: 200), backingScale: 2) }
        // No window: the view is hidden.
        view.update()
        #expect(overlays.allSatisfy { $0.layer.isHidden })
        withExtendedLifetime(view) {}
    }

    // MARK: The klump

    /// A beckon from the tab whose middle is at `x`, moving, since the test's day.
    static func beckon(x: Double = 120, moving: Bool = true) -> SceneSignals {
        var signals = SceneSignals()
        signals.beckon = Beckon(x: x, light: .asking, since: DocSceneTests.day, moving: moving)
        return signals
    }

    /// With a beckon the klump stays under his cap and the overlays draw him alone. Seated on his cap it is a
    /// figure of its own after his: its 15 × 19 sprite in its 15 × 19 pt box, in its own colours (the glow among
    /// them, partly transparent), mirrored as it faces, with its feet on the row the director gives.
    @Test func theKlumpOnHisCapIsAFigureOfItsOwn() throws {
        let scene = try scene(DocSceneTests.doc())
        let frame = DocSceneTests.frame(0, signals: Self.beckon())
        _ = scene.revision(layer: DocSceneTests.man, frame: frame)
        let output = try #require(scene.directorOutput(view: 1))
        #expect(output.klump.hidden && output.klump.depth == Klump.sunk)
        #expect(scene.figureDraws(frame: frame).map(\.padding) == [.man])
        // As the director has it while he conjures: at the cap's spot, at no depth.
        var klump = output.klump
        klump.hidden = false
        klump.depth = 0
        #expect(klump.pose == .rest && klump.feetRow == output.man.feetRow - ManSprites.pointSize.height)
        let drawn = try #require(scene.klumpDraw(klump))
        let draw = try #require(scene.klumpFigureDraw(drawn, moment: scene.moment(for: frame)))
        #expect(draw.sprite.width == 15 && draw.sprite.height == 19)
        #expect(draw.box == SceneBox(x: klump.x, y: klump.feetRow - 16, width: 15, height: 19))
        #expect(draw.clip == SceneBox(x: klump.x, y: klump.feetRow - 16, width: 15, height: 18))
        let frames = ManSprites.klumpFrames(klump.pose)
        #expect(draw.sprite == frames[klump.frame % frames.count].sprite)
        #expect(draw.mirrored == !klump.facingRight)
        let sun = scene.moment(for: frame).world.sun
        #expect(draw.paletteRGBA == ManPalette.klump(elevation: sun.elevation))
        #expect(draw.paletteRGBA[9] & 0xFF == 0x4C)
        #expect(draw.padding == .klump)
        // The glow is in the sprite as its index.
        #expect(draw.sprite.pixels.contains(9))
    }

    /// Under his cap the klump is out of sight, and only the man is drawn: in a storm it hides there.
    @Test func hiddenKlumpIsNotDrawn() throws {
        let scene = try scene(DocSceneTests.doc())
        scene.adjustWorld = { $0.storm = true }
        let frame = DocSceneTests.frame(0, still: true)
        _ = scene.revision(layer: DocSceneTests.man, frame: frame)
        #expect(try #require(scene.directorOutput(view: 1)).klump.hidden)
        #expect(scene.figureDraws(frame: frame).count == 1)
    }

    /// In the alarm the man's layer alone moves: each of its ticks walks the director, and with a beckon the klump
    /// stays under his cap, so no tick changes any layer's revision, and the frame draws the overlays alone (the man's
    /// layer draws nothing, and its revision is only its size).
    @Test func beckonRedrawsNoSceneLayerInAlarm() throws {
        let scene = try scene(DocSceneTests.doc())
        let man = DocSceneTests.man
        let followers = Set(scene.layers.indices.filter { scene.layers[$0].followsMan })
        var schedule = FrameSchedule(cadences: scene.layers.map(\.cadence), origin: 0)
        #expect(schedule.linkRate(only: [man]) == 24)
        var drawn: [Int: Int?] = [:]
        for tick in 0...120 {
            let t = Double(tick) / 24
            let due = schedule.layersToLook(at: t, moving: true, only: [man], follows: followers)
            func frame(_ layer: Int) -> SceneFrame {
                SceneFrame(
                    width: DocSceneTests.width, height: DocSceneTests.height, time: t, date: DocSceneTests.day,
                    still: layer != man, light: false, view: 1, signals: tick == 0 ? SceneSignals() : Self.beckon(),
                    directorStill: false)
            }
            #expect(due.contains(man), "the man's layer is due at tick \(tick)")
            let changed = due.filter { layer in
                let revision = scene.revision(layer: layer, frame: frame(layer))
                defer { drawn[layer] = revision }
                return drawn[layer].map { $0 != revision } ?? true
            }
            #expect(scene.figureDraws(frame: frame(man)).count == 1)
            if tick > 0 { #expect(changed.isEmpty, "tick \(tick) redrew \(changed)") }
            schedule.didDraw(due, at: t)
        }
        let output = try #require(scene.directorOutput(view: 1))
        #expect(output.klump.pose == .rest && output.klump.hidden)
    }

    /// The man's layer is due every tick whatever the doc gives it: it is the clock the director, and the klump with
    /// it, moves by in the alarm, which runs the link for that layer alone. A loaded scene's must be 1 anyway.
    @Test func manLayerIsTheAlarmsClock() throws {
        var doc = DocSceneTests.doc()
        doc.layers[DocSceneTests.man].cadence = 0
        let scene = DocScene(doc: doc, world: { WorldInputs() })
        #expect(scene.layers[DocSceneTests.man].cadence == .everyTicks(1))
        #expect(FrameSchedule(cadences: scene.layers.map(\.cadence), origin: 0).linkRate(only: [DocSceneTests.man]) == 24)
    }

    /// A glow pixel, partly transparent in the palette, is drawn premultiplied and blended source-over: alone it
    /// is its colour times its alpha, under a front layer the front over it, and onto the still image over the
    /// scene. The overlay's other pixels stay transparent, so the scene shows through the padding.
    @Test func glowBlendsOverTheScene() throws {
        let glow: UInt32 = 0x7FE0_7A4C
        let sprite = IndexedSprite(width: 2, height: 1, pixels: [1, 0])
        let draw = FigureDraw(
            box: SceneBox(x: 1, y: 0, width: 2, height: 1), sprite: sprite, paletteRGBA: [0, glow], mirrored: false)
        let pipeline = try FigureOverlay.pipeline(renderer)
        func texture(_ fill: [UInt8]?) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: 4, height: 1, mipmapped: false)
            descriptor.storageMode = .shared
            descriptor.usage = [.renderTarget, .shaderRead]
            let made = try #require(renderer.device.makeTexture(descriptor: descriptor))
            if let fill {
                let bytes = (0..<4).flatMap { _ in fill }
                made.replace(region: MTLRegionMake2D(0, 0, 4, 1), mipmapLevel: 0, withBytes: bytes, bytesPerRow: 16)
            }
            return made
        }
        func run(onto target: MTLTexture, above: [MTLTexture], load: MTLLoadAction) throws {
            let buffer = try #require(renderer.queue.makeCommandBuffer())
            FigureOverlay.encode(
                draw, above: above.map { (texture: $0, coarse: false) }, scale: 1, offset: .zero, pipeline: pipeline,
                into: buffer, target: target, load: load)
            buffer.commit()
            buffer.waitUntilCompleted()
        }
        func near(_ a: [Int], _ b: [Int]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) <= 1 } }
        let a = 0x4C
        let alone = [0x7F * a / 255, 0xE0 * a / 255, 0x7A * a / 255, a]

        // The overlay: cleared, then the glow alone.
        let overlay = try texture(nil)
        try run(onto: overlay, above: [], load: .clear)
        #expect(near(Self.pixel(overlay, 1, 0), alone), "\(Self.pixel(overlay, 1, 0))")
        for x in [0, 2, 3] { #expect(Self.pixel(overlay, x, 0) == [0, 0, 0, 0]) }

        // A half-covering red front layer, premultiplied (b g r a in the texture), over the glow.
        let front = try texture([0, 0, 128, 128])
        let under = try texture(nil)
        try run(onto: under, above: [front], load: .clear)
        let keep = 1 - 128.0 / 255
        let expected = [128 + Int(Double(alone[0]) * keep), Int(Double(alone[1]) * keep), Int(Double(alone[2]) * keep),
                        128 + Int(Double(a) * keep)]
        #expect(near(Self.pixel(under, 1, 0), expected), "\(Self.pixel(under, 1, 0)) vs \(expected)")

        // The still image: onto an opaque blue scene, the glow over it and the blue through it.
        let scene = try texture([255, 0, 0, 255])
        try run(onto: scene, above: [], load: .load)
        let blue = Int(255 * (1 - Double(a) / 255))
        #expect(near(Self.pixel(scene, 1, 0), [alone[0], alone[1], alone[2] + blue, 255]), "\(Self.pixel(scene, 1, 0))")
        #expect(Self.pixel(scene, 2, 0) == [0, 0, 255, 255])
    }

    /// The klump's overlay holds its hop onto his cap and back: 22 pt up with a 6 pt arc over it, and sideways to
    /// the cap's middle, all without being placed again.
    @Test func theKlumpHopsOntoTheCapInsideItsOverlay() throws {
        let view = CGSize(width: 1000, height: 1000)
        func klump(_ x: Int, _ y: Int) -> FigureDraw {
            FigureDraw(
                box: SceneBox(x: x, y: y, width: 15, height: 19), sprite: Self.standIn, paletteRGBA: Self.palette,
                mirrored: false, padding: .klump)
        }
        // Beside him on the ground, then on his cap: 23 pt left and 22 pt up, at the top of the arc 6 more.
        let beside = try #require(FigureOverlay.placement(for: klump(523, 500), keeping: nil, viewSize: view, backingScale: 2))
        for (x, y) in [(512, 472), (504, 472), (504, 478)] {
            #expect(FigureOverlay.placement(for: klump(x, y), keeping: beside, viewSize: view, backingScale: 2) == beside)
        }
        // And back down from the cap.
        let onCap = try #require(FigureOverlay.placement(for: klump(504, 478), keeping: nil, viewSize: view, backingScale: 2))
        for (x, y) in [(512, 472), (523, 500)] {
            #expect(FigureOverlay.placement(for: klump(x, y), keeping: onCap, viewSize: view, backingScale: 2) == onCap)
        }
    }

    /// A leading padding lays a new box out ahead of a figure that left the old one: it stands half the margin
    /// inside the edge it came in by, on each side it left by, and a figure inside keeps its box.
    @Test func aLeadingBoxIsLaidOutAhead() throws {
        let view = CGSize(width: 1000, height: 1000)
        func klump(_ x: Int, _ y: Int) -> FigureDraw {
            FigureDraw(
                box: SceneBox(x: x, y: y, width: 13, height: 16), sprite: Self.standIn, paletteRGBA: Self.palette,
                mirrored: false, padding: FigurePadding(x: 64, y: 64, leads: true))
        }
        let first = try #require(FigureOverlay.placement(for: klump(500, 500), keeping: nil, viewSize: view, backingScale: 2))
        #expect(first.padded == SceneBox(x: 436, y: 436, width: 141, height: 144))
        #expect(FigureOverlay.placement(for: klump(564, 436), keeping: first, viewSize: view, backingScale: 2) == first)
        // Up and to the left, out by the top: the box's bottom now lies half a margin under the figure.
        let up = try #require(FigureOverlay.placement(for: klump(480, 435), keeping: first, viewSize: view, backingScale: 2))
        #expect(up.padded == SceneBox(x: 416, y: 435 + 16 + 32 - 144, width: 141, height: 144))
        // Out by the right and the bottom at once.
        let down = try #require(FigureOverlay.placement(for: klump(565, 600), keeping: first, viewSize: view, backingScale: 2))
        #expect(down.padded == SceneBox(x: 565 - 32, y: 600 - 32, width: 141, height: 144))
        // The man's padding stays centred.
        let man = Self.man(x: 500, y: 500)
        let placed = try #require(FigureOverlay.placement(for: man, keeping: nil, viewSize: view, backingScale: 2))
        let moved = Self.man(x: 565, y: 500)
        #expect(FigureOverlay.placement(for: moved, keeping: placed, viewSize: view, backingScale: 2)?.padded
            == SceneBox(x: 501, y: 492, width: 152, height: 33))
    }

    // MARK: A sprite larger than his box

    /// His 23 × 22 box filled, and the same with a raised arm: a 29 × 30 sprite whose box part, from (3, 8), is the
    /// small one, and whose top 8 rows hold the arm from its left column to its right.
    static let small: IndexedSprite = {
        var pixels = [UInt8]()
        for y in 0..<22 { for x in 0..<23 { pixels.append(UInt8(1 + (x + y) % 4)) } }
        return IndexedSprite(width: 23, height: 22, pixels: pixels)
    }()
    static let large: IndexedSprite = {
        var pixels = [UInt8](repeating: 0, count: 29 * 30)
        for y in 0..<8 { for x in 3..<29 { pixels[y * 29 + x] = 4 } }
        for y in 0..<22 { for x in 0..<23 { pixels[(y + 8) * 29 + x + 3] = small.pixels[y * 23 + x] } }
        return IndexedSprite(width: 29, height: 30, pixels: pixels)
    }()

    static func him(x: Int, y: Int, large: Bool, mirrored: Bool = false) -> FigureDraw {
        let box = SceneBox(x: x, y: y, width: 23, height: 22)
        let sprite = large ? Self.large : Self.small
        return FigureDraw(
            box: box, sprite: sprite, paletteRGBA: palette, mirrored: mirrored,
            spriteRect: FigureDraw.spriteRect(
                box: box, origin: large ? (-3, -8) : (0, 0), width: sprite.width, height: sprite.height,
                mirrored: mirrored))
    }

    /// A frame larger than his box is drawn from its own top left, mirrored about his box's middle, and never
    /// moves the overlay: his box alone places it.
    @Test func aLargeSpriteKeepsThePlacement() throws {
        let view = CGSize(width: 400, height: 100)
        #expect(Self.him(x: 100, y: 40, large: true).spriteRect == SceneBox(x: 97, y: 32, width: 29, height: 30))
        #expect(Self.him(x: 100, y: 40, large: false).spriteRect == SceneBox(x: 100, y: 40, width: 23, height: 22))
        // Reaching 6 pt to the left facing right, he reaches 6 pt to the right facing left.
        let box = SceneBox(x: 100, y: 40, width: 23, height: 22)
        #expect(FigureDraw.spriteRect(box: box, origin: (-6, -8), width: 29, height: 30, mirrored: false).x == 94)
        #expect(FigureDraw.spriteRect(box: box, origin: (-6, -8), width: 29, height: 30, mirrored: true).x == 100)
        for mirrored in [false, true] {
            let first = try #require(
                FigureOverlay.placement(
                    for: Self.him(x: 100, y: 40, large: false, mirrored: mirrored), keeping: nil, viewSize: view,
                    backingScale: 2))
            var current = first
            for i in 0..<8 {
                let next = try #require(
                    FigureOverlay.placement(
                        for: Self.him(x: 100, y: 40, large: i % 2 == 0, mirrored: mirrored), keeping: current,
                        viewSize: view, backingScale: 2))
                #expect(next == first, "frame \(i), mirrored \(mirrored)")
                current = next
            }
            // A fresh placement for the large frame is the small one's too.
            #expect(
                FigureOverlay.placement(
                    for: Self.him(x: 100, y: 40, large: true, mirrored: mirrored), keeping: nil, viewSize: view,
                    backingScale: 2) == first)
        }
    }

    /// Under the tab row, his raised arm reaching above the view's top, and at the left edge facing left: the overlay
    /// stays inside the view, the large frame keeps the small one's placement, and his box alone places it.
    @Test(arguments: [false, true])
    func aLargeSpriteAtTheTopOrLeftEdgeKeepsInside(_ mirrored: Bool) throws {
        let view = CGSize(width: 100, height: 100)
        let x = mirrored ? 2 : 40, y = 3
        let small = Self.him(x: x, y: y, large: false, mirrored: mirrored)
        let large = Self.him(x: x, y: y, large: true, mirrored: mirrored)
        #expect(large.spriteRect.y < 0, "the arm reaches over the view's top")
        if mirrored { #expect(large.spriteRect.x + large.spriteRect.width > x + 23) }
        let placement = try #require(
            FigureOverlay.placement(for: small, keeping: nil, viewSize: view, backingScale: 2))
        #expect(placement.visible.x >= 0 && placement.visible.x + placement.visible.width <= 100)
        #expect(placement.visible.y >= 0 && placement.visible.y + placement.visible.height <= 100)
        let kept = try #require(
            FigureOverlay.placement(for: large, keeping: placement, viewSize: view, backingScale: 2))
        let fresh = try #require(
            FigureOverlay.placement(for: large, keeping: nil, viewSize: view, backingScale: 2))
        #expect(fresh == placement, "his box alone places the overlay")
        #expect(kept.visible.y >= 0 && kept.visible.x >= 0)
    }

    /// At the view's right edge a raised arm is cut by the overlay's visible part, which stays inside the view, and
    /// his box is drawn exactly as the small frame draws it; the arm above his box is drawn.
    @Test func aLargeSpriteAtTheRightEdgeIsClipped() throws {
        let view = CGSize(width: 100, height: 100)
        let x = 100 - 2 - 23, y = 40
        let overlay = try FigureOverlay(renderer: renderer)
        let small = Self.him(x: x, y: y, large: false), large = Self.him(x: x, y: y, large: true)
        let placement = try #require(
            FigureOverlay.placement(for: small, keeping: nil, viewSize: view, backingScale: 2))
        #expect(FigureOverlay.placement(for: large, keeping: placement, viewSize: view, backingScale: 2) == placement)
        #expect(placement.visible.x >= 0 && placement.visible.x + placement.visible.width <= 100)
        #expect(placement.visible.y >= 0 && placement.visible.y + placement.visible.height <= 100)

        func render(_ draw: FigureDraw) throws -> MTLTexture {
            let size = placement.drawableSize
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: Int(size.width), height: Int(size.height), mipmapped: false)
            descriptor.storageMode = .shared
            descriptor.usage = [.renderTarget, .shaderRead]
            let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
            let buffer = try #require(renderer.queue.makeCommandBuffer())
            overlay.encode(draw, placement: placement, above: [], into: buffer, target: target)
            buffer.commit()
            buffer.waitUntilCompleted()
            return target
        }
        let a = try render(small), b = try render(large)
        let visible = placement.visible
        // His box, in the target's pixels at 2 a point: the same pixels in both, his feet on the same row.
        for ty in (y - visible.y) * 2..<(y + 22 - visible.y) * 2 {
            for tx in (x - visible.x) * 2..<(x + 23 - visible.x) * 2 {
                #expect(Self.pixel(a, tx, ty) == Self.pixel(b, tx, ty), "(\(tx), \(ty))")
            }
        }
        // The arm over his box, up to the view's edge: drawn by the large frame only.
        let arm = Self.rgba(Self.palette[4])
        for ty in (y - 8 - visible.y) * 2..<(y - visible.y) * 2 {
            for tx in (x - visible.x) * 2..<a.width {
                #expect(Self.pixel(b, tx, ty) == arm, "(\(tx), \(ty))")
                #expect(Self.pixel(a, tx, ty) == [0, 0, 0, 0], "(\(tx), \(ty))")
            }
        }
    }

    /// A frame on skis reaches under his box, his skis pointing at you before his feet (`ManSprites.reachBelow`); the
    /// man's overlay leaves that much room under his box, so such a frame lies inside it and keeps the placement, and
    /// nothing of it is cut.
    @Test func hisSkisUnderHisBoxAreInsideHisOverlay() throws {
        let view = CGSize(width: 400, height: 200)
        let box = SceneBox(x: 100, y: 60, width: 23, height: 22)
        let first = try #require(FigureOverlay.placement(
            for: FigureDraw(box: box, sprite: Self.small, paletteRGBA: Self.palette, mirrored: false),
            keeping: nil, viewSize: view, backingScale: 2))
        let below = ManSprites.reachBelow, top = 1
        let height = box.height - top + below
        let skis = FigureDraw(
            box: box, sprite: IndexedSprite(width: 23, height: height, pixels: [UInt8](repeating: 1, count: 23 * height)),
            paletteRGBA: Self.palette, mirrored: false,
            spriteRect: FigureDraw.spriteRect(box: box, origin: (0, top), width: 23, height: height, mirrored: false))
        #expect(skis.spriteRect.y + skis.spriteRect.height == box.y + box.height + below)
        #expect(FigureOverlay.placement(for: skis, keeping: first, viewSize: view, backingScale: 2) == first)
        #expect(first.padded.y + first.padded.height >= skis.spriteRect.y + skis.spriteRect.height)
    }

    /// A kept placement is kept only while his sprite lies inside it too: after he moved up inside the padded box,
    /// a frame reaching 8 px up would be cut at the drawable's edge, so it places the overlay anew, from his box,
    /// and the reaching sprite lies inside the new one. A frame of his box's size at the same spot keeps it.
    @Test func aReachingSpriteOutsideTheKeptBoxRePlaces() throws {
        let view = CGSize(width: 400, height: 100)
        let first = try #require(
            FigureOverlay.placement(for: Self.him(x: 100, y: 40, large: false), keeping: nil, viewSize: view, backingScale: 2))
        let box = SceneBox(x: 100, y: 36, width: 23, height: 22)
        let small = FigureDraw(box: box, sprite: Self.small, paletteRGBA: Self.palette, mirrored: false)
        #expect(FigureOverlay.placement(for: small, keeping: first, viewSize: view, backingScale: 2) == first)
        var pixels = [UInt8](repeating: 0, count: 23 * 30)
        for i in 0..<(23 * 22) { pixels[8 * 23 + i] = Self.small.pixels[i] }
        let tall = IndexedSprite(width: 23, height: 30, pixels: pixels)
        let reaching = FigureDraw(
            box: box, sprite: tall, paletteRGBA: Self.palette, mirrored: false,
            spriteRect: FigureDraw.spriteRect(box: box, origin: (0, -8), width: 23, height: 30, mirrored: false))
        #expect(reaching.spriteRect.y < first.padded.y)
        let next = try #require(
            FigureOverlay.placement(for: reaching, keeping: first, viewSize: view, backingScale: 2))
        #expect(next != first)
        #expect(next.padded == SceneBox(x: 36, y: 28, width: 151, height: 39))
        #expect(reaching.spriteRect.y >= next.padded.y)
    }

    // MARK: The garden

    /// The base doc with a garden on the ground right of him: its left end 70 pt in and 2 pt over the horizon, its
    /// right end `length` further and `rise` higher. Its places are named after "home", where he starts (a doc
    /// with no routine starts him at the first place by name); `home` moves him.
    static func gardenDoc(rise: Int = 0, length: Int = Spots.gardenLength, home: Anchor? = nil) -> SceneDoc {
        var places = ["plotLeft": Anchor(x: 70, y: 2), "plotRight": Anchor(x: 70 + length, y: 2 + rise)]
        places["home"] = home
        var doc = DocSceneTests.doc(places: places)
        doc.spots = Spots(garden: ["plotLeft", "plotRight"])
        return doc
    }

    /// The palette index a draw has at a scene pixel, 0 outside its sprite.
    static func index(of draw: FigureDraw, x: Int, y: Int) -> Int {
        let rect = draw.spriteRect
        guard x >= rect.x, x < rect.x + rect.width, y >= rect.y, y < rect.y + rect.height else { return 0 }
        let column = draw.mirrored ? rect.width - 1 - (x - rect.x) : x - rect.x
        return Int(draw.sprite.pixels[(y - rect.y) * draw.sprite.width + column])
    }

    /// A frame of the man's layer `t` seconds after `date`, with the signals `words` say as of `date`.
    static func gardenFrame(
        _ words: String, at t: Double = 0, date: Date = DocSceneTests.day, everyday: Bool = true, still: Bool = false
    ) throws -> SceneFrame {
        SceneFrame(
            width: DocSceneTests.width, height: DocSceneTests.height, time: t, date: date.addingTimeInterval(t),
            still: still, light: false, view: 1, signals: try SceneSignals.parse(words, now: date), everyday: everyday)
    }

    /// How many of a sprite's pixels are a cap's, in any of the garden's cap colours.
    static func caps(_ sprite: IndexedSprite) -> Int {
        sprite.pixels.filter { $0 >= ThingSprites.Index.cap }.count
    }

    /// A mushroom's frames, the last of them grown.
    static func mushroom(_ size: MushroomSize) throws -> [ManFrame] {
        let frames = ThingSprites.mushroom(size)
        try #require(frames.count >= 2)
        return frames
    }

    /// The tallest and the widest of the mushrooms' frames.
    static var mushroomReach: (width: Int, height: Int) {
        let sprites = MushroomSize.allCases.flatMap { ThingSprites.mushroom($0) }.map(\.sprite)
        return (sprites.map(\.width).max() ?? 0, sprites.map(\.height).max() ?? 0)
    }

    /// A day, as a moment in it, whose first `commits` mushrooms stand clear of each other, so none hides another's
    /// pixels: the days differ, and some put a back row's mushroom half behind one in front.
    static func clearDay(commits: Int, length: Int = Spots.gardenLength) throws -> Date {
        let reach = mushroomReach.width
        let days = (0..<60).map { DocSceneTests.day.addingTimeInterval(Double($0) * 86400) }
        return try #require(
            days.first { date in
                let garden = GardenLayout.mushrooms(
                    commits: commits, day: GardenDay.name(at: date, calendar: .current), length: length)
                return garden.allSatisfy { a in garden.allSatisfy { b in a == b || abs(a.x - b.x) >= reach } }
            })
    }

    @Test func theGardenIsDrawnOnItsGround() throws {
        let date = try Self.clearDay(commits: 5)
        let scene = try scene(Self.gardenDoc())
        let frame = try Self.gardenFrame("commits=5", date: date)
        let draws = scene.figureDraws(frame: frame)
        try #require(draws.count == 2, "the garden and he")
        let garden = draws[0]
        let line = try #require(scene.gardenLine(width: DocSceneTests.width, horizonRow: DocSceneTests.horizonRow))
        #expect(line == (x: 70, row: 68, length: 56, rise: 0))
        // Its box covers the ground from end to end, with the caps' reach past each, and stands on it.
        let box = garden.box
        #expect(box.x <= line.x && box.x >= line.x - Self.mushroomReach.width)
        #expect(box.x + box.width >= line.x + line.length && box.x + box.width <= line.x + line.length + Self.mushroomReach.width)
        #expect(box.y + box.height == line.row)
        #expect(garden.spriteRect == box)
        #expect(garden.sprite.width == box.width && garden.sprite.height == box.height)
        #expect(garden.sprite.pixels.count == box.width * box.height)
        #expect(!garden.mirrored)
        #expect(garden.padding == FigurePadding(x: 2, y: 2))
        // In the garden's colours, which go dark with the sun as his do.
        let sun = scene.moment(for: frame).world.sun
        #expect(garden.paletteRGBA == ManPalette.garden(elevation: sun.elevation))
        #expect(garden.sprite.pixels.allSatisfy { Int($0) < garden.paletteRGBA.count })
        // Five small mushrooms, each with its own cap, in a colour of the day's.
        let small = try #require(try Self.mushroom(.small).last)
        #expect(Self.caps(small.sprite) > 0)
        #expect(Self.caps(garden.sprite) == 5 * Self.caps(small.sprite))
        #expect(garden.sprite.pixels.filter { $0 != 0 }.count == 5 * small.sprite.pixels.filter { $0 != 0 }.count)
        let day = GardenDay.name(at: date, calendar: .current)
        let stand = GardenLayout.mushrooms(commits: 5, day: day, length: line.length)
        #expect(stand.count == 5)
        for mushroom in stand {
            // Its foot is drawn on the ground at its place, the back row a point higher; nothing under it.
            let column = line.x + mushroom.x - box.x
            let foot = box.height - 1 - mushroom.row
            #expect(garden.sprite.pixels[foot * box.width + column] != 0, "\(mushroom)")
            if mushroom.row == 1 { #expect(garden.sprite.pixels[(foot + 1) * box.width + column] == 0, "\(mushroom)") }
            // Its cap is its colour of the four.
            let colour = ThingSprites.Index.cap + UInt8(mushroom.colour)
            let near = (0..<box.height).contains { y in
                (column - 1...column + 1).contains { garden.sprite.pixels[y * box.width + $0] == colour }
            }
            #expect(near, "\(mushroom)")
        }

        // On a slope each stands on the ground under it: the box is the rise taller, and still on the lower end.
        let sloped = try self.scene(Self.gardenDoc(rise: 9))
        let up = try #require(sloped.figureDraws(frame: frame).first)
        #expect(up.box.height == box.height + 9 && up.box.y + up.box.height == line.row)
        #expect(up.box.x == box.x && up.box.width == box.width)
        let rightmost = try #require(stand.max { $0.x < $1.x }), leftmost = try #require(stand.min { $0.x < $1.x })
        func footRow(_ mushroom: Mushroom) -> Int? {
            let column = line.x + mushroom.x - up.box.x
            return (0..<up.box.height).last { up.sprite.pixels[$0 * up.box.width + column] != 0 }
        }
        let high = try #require(footRow(rightmost)), low = try #require(footRow(leftmost))
        // The row each one's ground is on, the back row's a point under its foot.
        #expect(high + rightmost.row < low + leftmost.row, "the right end stands higher: \(high) and \(low)")
        // Falling to the right it stands on its right end, the lower one.
        let falling = try self.scene(Self.gardenDoc(rise: -9))
        let down = try #require(falling.figureDraws(frame: frame).first)
        #expect(down.box.height == box.height + 9 && down.box.y + down.box.height == line.row + 9)
    }

    @Test func noGardenWithoutTheSpotOrWithoutCommits() throws {
        // A theme that names no garden draws what it drew, whatever the day's commits.
        let plain = try scene(DocSceneTests.doc())
        let before = plain.figureDraws(frame: try Self.gardenFrame(""))
        #expect(before.count == 1)
        #expect(try scene(DocSceneTests.doc()).figureDraws(frame: try Self.gardenFrame("commits=24,sprout")) == before)
        // A garden with no commit draws none, and a sprout with no commit has nothing to sprout.
        for words in ["", "commits=0", "sprout", "commits=0,sprout"] {
            #expect(try scene(Self.gardenDoc()).figureDraws(frame: try Self.gardenFrame(words)) == before, "\(words)")
        }
        let grown = try scene(Self.gardenDoc()).figureDraws(frame: try Self.gardenFrame("commits=5"))
        #expect(grown.count == 2 && Array(grown.dropFirst()) == before)

        // A garden as steep as the format lets a theme name one (`Spots.gardenRise`) is drawn whole: its box fits
        // one overlay, with the mushrooms on it. The format's bound is held under what an overlay holds.
        let most = ThingSprites.maxSide - 1 - Self.mushroomReach.height
        #expect(Spots.gardenRise <= most)
        for rise in [Spots.gardenRise, -Spots.gardenRise] {
            let draws = try scene(Self.gardenDoc(rise: rise)).figureDraws(frame: try Self.gardenFrame("commits=24"))
            #expect(draws.count == 2, "rise \(rise)")
            #expect((draws.first?.sprite.height ?? .max) <= ThingSprites.maxSide, "rise \(rise)")
        }
        // A steeper one never reaches a scene through the reader, which refuses it. One a doc built in code holds
        // is not drawn: its box would be more than one overlay.
        for rise in [Spots.gardenRise + 1, -Spots.gardenRise - 1, 200, 4000, -4000] {
            let steep = Self.gardenDoc(rise: rise)
            guard case .failure(let errors) = SceneDocReader.read(try JSONEncoder().encode(steep)) else {
                Issue.record("a garden rising \(rise) rows was read")
                continue
            }
            #expect(errors.errors.map(\.path) == ["spots.garden"], "rise \(rise): \(errors.errors)")
        }
        for rise in [most + 1, -most - 1, 4000] {
            let unread = DocScene(doc: Self.gardenDoc(rise: rise), world: { WorldInputs() })
            try unread.prepare(renderer)
            let draws = unread.figureDraws(frame: try Self.gardenFrame("commits=24,sprout", at: 0.1))
            #expect(draws.count == 1, "rise \(rise)")
        }
    }

    @Test func aNewMushroomSprouts() throws {
        let date = try Self.clearDay(commits: 5)
        let scene = try scene(Self.gardenDoc())
        func sprite(_ words: String, at t: Double, everyday: Bool = true, still: Bool = false) throws -> IndexedSprite {
            let frame = try Self.gardenFrame(words, at: t, date: date, everyday: everyday, still: still)
            return try #require(scene.figureDraws(frame: frame).first).sprite
        }
        let small = try Self.mushroom(.small)
        let grown = try #require(small.last)
        let first = try sprite("commits=5,sprout", at: 0.1), second = try sprite("commits=5,sprout", at: 0.3)
        let after = try sprite("commits=5,sprout", at: 0.6)
        #expect(first != after && second != after && first != second)
        // The four that stood, and the newest in its sprouting frames, a quarter of a second each.
        #expect(Self.caps(first) == 4 * Self.caps(grown.sprite) + Self.caps(small[0].sprite))
        #expect(Self.caps(second) == 4 * Self.caps(grown.sprite) + Self.caps(small[min(1, small.count - 2)].sprite))
        #expect(Self.caps(after) == 5 * Self.caps(grown.sprite))
        // Grown once the half second has passed, as a garden that only stands there, and at once in a still frame, in
        // the saver modes and with Reduce Motion.
        #expect(after == (try sprite("commits=5", at: 0.6)))
        #expect(after == (try sprite("commits=5,sprout", at: 30)))
        #expect(after == (try sprite("commits=5,sprout", at: 0.1, still: true)))
        #expect(after == (try sprite("commits=5,sprout", at: 0.1, everyday: false)))
        // A clock that went back since the commit shows it grown too.
        #expect(after == (try sprite("commits=5,sprout", at: -5)))

        // A mushroom that grows shows its smaller self until the new size's sprout is over.
        let twelve = try sprite("commits=12", at: 1), thirteen = try sprite("commits=13", at: 1)
        let growing = try sprite("commits=13,sprout", at: 0.1)
        #expect(twelve != thirteen && growing != thirteen)
        #expect(thirteen == (try sprite("commits=13,sprout", at: 0.6)))
        // Every pixel the twelve small ones show is still drawn while the oldest grows.
        #expect(zip(twelve.pixels, growing.pixels).allSatisfy { $0 == 0 || $1 != 0 })
    }

    /// The garden's sprite is composed when what it shows changes (the count, the day, a sprout's frame), and
    /// never for a tick that shows the same garden, however the weather over it changes.
    @Test func theGardensSpriteIsComposedOnlyWhenItChanges() throws {
        let scene = try scene(Self.gardenDoc())
        #expect(scene.gardenComposes == 0)
        var sprites = Set<[UInt8]>()
        for tick in 0..<48 {
            let draw = scene.figureDraws(frame: try Self.gardenFrame("commits=7", at: Double(tick) / 24)).first
            sprites.insert(try #require(draw).sprite.pixels)
        }
        #expect(scene.gardenComposes == 1 && sprites.count == 1)
        // A sprout is three sprites: its two frames and the mushroom grown.
        for tick in 0..<48 {
            _ = scene.figureDraws(frame: try Self.gardenFrame("commits=8,sprout", at: Double(tick) / 24))
        }
        #expect(scene.gardenComposes == 4)
        // The next day lays the same count out anew.
        let tomorrow = DocSceneTests.day.addingTimeInterval(86400)
        let next = scene.figureDraws(frame: try Self.gardenFrame("commits=8", date: tomorrow)).first
        #expect(scene.gardenComposes == 5)
        let today = scene.figureDraws(frame: try Self.gardenFrame("commits=8")).first
        #expect(scene.gardenComposes == 6 && next?.sprite != today?.sprite)

        // Past the full garden nothing comes up or grows: a commit's moment there composes nothing, and the
        // garden stands as the full one does. The app holds the count to 24 and gives no moment past it, so the
        // signals are made here.
        let full = try #require(scene.figureDraws(frame: try Self.gardenFrame("commits=24", at: 3)).first)
        let composed = scene.gardenComposes
        var past = SceneSignals()
        past.commits = GardenState.full + 1
        past.commitAt = DocSceneTests.day
        for tick in 0..<24 {
            let t = Double(tick) / 24
            let frame = SceneFrame(
                width: DocSceneTests.width, height: DocSceneTests.height, time: t,
                date: DocSceneTests.day.addingTimeInterval(t), still: false, light: false, view: 1, signals: past,
                everyday: true)
            #expect(scene.figureDraws(frame: frame).first?.sprite == full.sprite, "tick \(tick)")
        }
        #expect(scene.gardenComposes == composed)
    }

    @Test func theGardenFitsAnOverlay() throws {
        // A full garden on the longest ground, on any day and through its sprout: one overlay's sprite.
        #expect(Spots.gardenLength == 56 && GardenState.full == 24)
        let scene = try scene(Self.gardenDoc())
        for n in 0..<30 {
            let date = DocSceneTests.day.addingTimeInterval(Double(n) * 86400)
            for (words, t) in [("commits=24", 0.0), ("commits=24,sprout", 0.1), ("commits=24,sprout", 0.3)] {
                let draw = try #require(scene.figureDraws(frame: try Self.gardenFrame(words, at: t, date: date)).first)
                let sprite = draw.sprite
                #expect(sprite.width <= ThingSprites.maxSide && sprite.height <= ThingSprites.maxSide)
                #expect(sprite.width * sprite.height <= FigureOverlay.maxSpriteBytes)
                #expect(sprite.pixels.count == sprite.width * sprite.height)
                #expect(draw.padding == FigurePadding(x: 2, y: 2))
                #expect(sprite.pixels.contains { $0 != 0 })
            }
        }
    }

    @Test func heIsDrawnOverTheGarden() throws {
        let without = try scene(Self.gardenDoc()).figureDraws(frame: try Self.gardenFrame(""))
        let draws = try scene(Self.gardenDoc()).figureDraws(frame: try Self.gardenFrame("commits=3"))
        // The overlays lie in the draws' order, the first undermost: the garden, then he. His klump is under his cap.
        #expect(without.map(\.padding) == [.man])
        #expect(draws.map(\.padding) == [FigurePadding(x: 2, y: 2), .man])
        #expect(Array(draws.dropFirst()) == without)
        #expect(draws[0].paletteRGBA.count == 4 + ThingSprites.capColours)
        // In the image too: standing in the garden he covers the mushrooms behind him, and the rest of them show.
        let amid = try scene(Self.gardenDoc(home: Anchor(x: 90, y: 2)))
        let frame = try Self.gardenFrame("commits=24")
        let image = OffscreenRender.render(
            amid, renderer: renderer, width: DocSceneTests.width, height: DocSceneTests.height, frame: { _ in frame })
        let figures = amid.figureDraws(frame: frame)
        try #require(figures.count == 2)
        let garden = figures[0], man = figures[1]
        var shown = 0, covered = 0
        for y in garden.box.y..<garden.box.y + garden.box.height {
            for x in garden.box.x..<garden.box.x + garden.box.width {
                let index = Self.index(of: garden, x: x, y: y)
                guard index != 0 else { continue }
                let i = (y * image.width + x) * 4
                let his = Self.index(of: man, x: x, y: y)
                let expected = his != 0 ? man.paletteRGBA[his] : garden.paletteRGBA[index]
                #expect(image.pixels[i..<i + 4].map(Int.init) == Self.rgba(expected), "(\(x), \(y))")
                if his != 0 { covered += 1 } else { shown += 1 }
            }
        }
        #expect(shown > 0 && covered > 0, "\(shown) shown, \(covered) covered")
    }

    // MARK: What the window shows of the garden

    typealias Sprout = GardenShow.Sprout

    /// The garden's line and box in the test's layer, and the day's name at `date`.
    func gardenPlace(_ scene: DocScene, date: Date) throws -> (
        line: (x: Int, row: Int, length: Int, rise: Int), box: SceneBox, day: String
    ) {
        let line = try #require(scene.gardenLine(width: DocSceneTests.width, horizonRow: DocSceneTests.horizonRow))
        let box = try #require(DocScene.gardenBox(line))
        return (line, box, GardenDay.name(at: date, calendar: .current))
    }

    /// The garden a show gives at `t` on the scene's clock, with no commit in the signals unless `words` say so.
    /// The wall clock is `t` seconds after `date` for a time within the day, and `date` for any other, so the
    /// sun and the garden's day stay the day's own.
    func garden(
        _ scene: DocScene, _ show: GardenShow, at t: Double, date: Date = DocSceneTests.day, words: String = "",
        everyday: Bool = true, still: Bool = false
    ) throws -> FigureDraw? {
        let frame = SceneFrame(
            width: DocSceneTests.width, height: DocSceneTests.height, time: t,
            date: date.addingTimeInterval(abs(t) < 600 ? t : 0), still: still, light: false, view: 1,
            signals: try SceneSignals.parse(words, now: date), everyday: everyday)
        return scene.gardenDraw(frame: frame, moment: scene.moment(for: frame), show: show)
    }

    /// Where a sprite's pixels are the spark's, as column and row.
    static func sparks(_ sprite: IndexedSprite) -> Set<[Int]> {
        Set(sprite.pixels.indices.filter { sprite.pixels[$0] == ThingSprites.Index.spark }
            .map { [$0 % sprite.width, $0 / sprite.width] })
    }

    @Test func twoMushroomsSproutAtOnce() throws {
        let date = try Self.clearDay(commits: 5)
        let scene = try scene(Self.gardenDoc())
        let (line, box, day) = try gardenPlace(scene, date: date)
        func sprite(_ commits: Int, _ sprouting: [Sprout]) -> IndexedSprite {
            DocScene.gardenSprite(
                GardenKey(commits: commits, day: day, length: line.length, rise: line.rise, sprouting: sprouting, spark: nil),
                width: box.width, height: box.height)
        }
        let small = try Self.mushroom(.small)
        try #require(small.count == 3)
        func drawn(_ sprite: IndexedSprite) -> Int { sprite.pixels.filter { $0 != 0 }.count }
        let grown = drawn(small[2].sprite)
        try #require(drawn(small[0].sprite) != drawn(small[1].sprite))
        // Commit 4's mushroom in its second sprouting frame and commit 5's in its first, the three before them grown.
        let both = sprite(5, [Sprout(commit: 4, frame: 1), Sprout(commit: 5, frame: 0)])
        #expect(drawn(both) == 3 * grown + drawn(small[1].sprite) + drawn(small[0].sprite))
        // Each of the two is its own: against the garden grown, the pixels that differ lie at those two mushrooms,
        // and at both of them.
        let stand = GardenLayout.mushrooms(commits: 5, day: day, length: line.length)
        let all = sprite(5, [])
        #expect(drawn(all) == 5 * grown)
        let reach = Self.mushroomReach.width
        func columns(_ a: IndexedSprite, _ b: IndexedSprite) -> Set<Int> {
            Set(a.pixels.indices.filter { a.pixels[$0] != b.pixels[$0] }.map { $0 % a.width - (line.x - box.x) })
        }
        let changed = columns(both, all)
        let fourth = stand[3].x, fifth = stand[4].x
        #expect(changed.allSatisfy { abs($0 - fourth) <= reach / 2 || abs($0 - fifth) <= reach / 2 }, "\(changed)")
        #expect(changed.contains { abs($0 - fourth) <= reach / 2 } && changed.contains { abs($0 - fifth) <= reach / 2 })
        // One of them alone leaves the other grown, and a frame past a mushroom's sprout is the mushroom grown.
        let onlyFifth = columns(sprite(5, [Sprout(commit: 5, frame: 0)]), all)
        #expect(!onlyFifth.isEmpty && onlyFifth.allSatisfy { abs($0 - fifth) <= reach / 2 })
        for frame in [2, 3, 99, -1, .max, .min] {
            #expect(sprite(5, [Sprout(commit: 4, frame: frame)]) == all, "frame \(frame)")
        }
        // A commit that is not among those that show sprouts nothing.
        for commit in [0, 6, 25, -3, .max] {
            #expect(sprite(5, [Sprout(commit: commit, frame: 0)]) == all, "commit \(commit)")
        }
    }

    @Test func aMushroomThatGrowsShowsItsSmallerSelfUnderTheSprout() throws {
        let scene = try scene(Self.gardenDoc())
        let (line, box, day) = try gardenPlace(scene, date: DocSceneTests.day)
        func sprite(_ commits: Int, _ sprouting: [Sprout]) -> IndexedSprite {
            DocScene.gardenSprite(
                GardenKey(commits: commits, day: day, length: line.length, rise: line.rise, sprouting: sprouting, spark: nil),
                width: box.width, height: box.height)
        }
        // Commit 13 grows the day's first mushroom to medium: while it is in its sprout, every pixel the twelve
        // small ones show is still drawn, and the garden is not yet the one of thirteen.
        let twelve = sprite(12, []), thirteen = sprite(13, [])
        for frame in 0..<DocScene.sproutFrames {
            let growing = sprite(13, [Sprout(commit: 13, frame: frame)])
            #expect(growing != thirteen, "frame \(frame)")
            #expect(zip(twelve.pixels, growing.pixels).allSatisfy { $0 == 0 || $1 != 0 }, "frame \(frame)")
        }
        #expect(twelve != thirteen)
        // Commit 1's own sprout is long over by then: only the commit that last touched a mushroom sprouts it.
        #expect(sprite(13, [Sprout(commit: 1, frame: 0)]) == thirteen)
        // Through a show too: twelve up and the thirteenth rising.
        let show = GardenShow(up: 12, rising: .init(to: 13, since: 2, step: 0.3, conjured: true))
        #expect(try #require(try garden(scene, show, at: 1.9)).sprite == twelve)
        #expect(try #require(try garden(scene, show, at: 2.1)).sprite == sprite(13, [Sprout(commit: 13, frame: 0)]))
        #expect(try #require(try garden(scene, show, at: 2.6)).sprite == thirteen)
    }

    @Test func theGardenStandsAsTheWindowShowsIt() throws {
        let scene = try scene(Self.gardenDoc())
        // The app has counted nine, and the window shows the four it has let come up.
        let four = try #require(try garden(scene, GardenShow(up: 4), at: 1, words: "commits=9"))
        let nine = try #require(scene.figureDraws(frame: try Self.gardenFrame("commits=9", at: 1)).first)
        let counted = try #require(
            try self.scene(Self.gardenDoc()).figureDraws(frame: try Self.gardenFrame("commits=4", at: 1)).first)
        #expect(four == counted && four.sprite != nine.sprite)
        #expect(four.box == nine.box && four.paletteRGBA == nine.paletteRGBA)
        // Nothing up and no spark is no garden; a show past the full garden is the full one.
        #expect(try garden(scene, GardenShow(up: 0), at: 1, words: "commits=9") == nil)
        #expect(try garden(scene, GardenShow(up: -3), at: 1) == nil)
        let full = try #require(try garden(scene, GardenShow(up: GardenState.full), at: 1))
        for show in [GardenShow(up: 4000), GardenShow(up: 20, rising: .init(to: .max, since: 0, step: 0, conjured: true))] {
            #expect(try #require(try garden(scene, show, at: 9)).sprite == full.sprite)
        }
        // A show is held to the garden's size before it is asked what sprouts. One that says more rise than a
        // garden holds draws the full garden, those that fit in their sprout; one whose count is under none
        // begins at none, so its first commit comes up first.
        let small = try Self.mushroom(.small)
        let over = GardenShow(up: 20, rising: .init(to: GardenState.full + 3000, since: 0, step: 0, conjured: true))
        let fitted = GardenShow(up: 20, rising: .init(to: GardenState.full, since: 0, step: 0, conjured: true))
        #expect(try #require(try garden(scene, over, at: 0.1)) == (try #require(try garden(scene, fitted, at: 0.1))))
        let under = GardenShow(up: -3, rising: .init(to: 5, since: 0, step: 0.3, conjured: true))
        let first = try #require(try garden(scene, under, at: 0.1), "its first commit has begun")
        #expect(first.sprite.pixels.filter { $0 != 0 }.count == small[0].sprite.pixels.filter { $0 != 0 }.count)
        // The most a show can say, inside the sprout's time, is the same full garden and takes no longer.
        let most = GardenShow(up: 20, rising: .init(to: .max, since: 0, step: 0, conjured: true))
        #expect(try #require(try garden(scene, most, at: 0.1)) == (try #require(try garden(scene, fitted, at: 0.1))))
        let all = GardenShow(up: 0, rising: .init(to: GardenState.full, since: 0, step: 0, conjured: true))
        for up in [-3, .min] {
            let widest = GardenShow(up: up, rising: .init(to: .max, since: 0, step: 0, conjured: true))
            #expect(try #require(try garden(scene, widest, at: 0.1)) == (try #require(try garden(scene, all, at: 0.1))), "\(up)")
            #expect(try garden(scene, widest, at: 0.1, still: true) == full)
        }
        #expect(try garden(scene, GardenShow(up: .min, rising: .init(to: .min, since: 0, step: 0, conjured: true)), at: 0.1) == nil)
        // The show the scene is handed in place of the director's is the one drawn.
        let frame = try Self.gardenFrame("commits=9", at: 1)
        #expect(scene.figureDraws(frame: frame, show: GardenShow(up: 4), inFront: nil).first == four)
    }

    /// Two up, three rising and his gesture under way.
    static let conjuring = GardenShow(
        up: 2, rising: .init(to: 5, since: 0, step: 0.3, conjured: true), sparksSince: 0)

    @Test func aStillFrameShowsNoSproutAndNoSpark() throws {
        let scene = try scene(Self.gardenDoc())
        let moving = try #require(try garden(scene, Self.conjuring, at: 0.1))
        #expect(!Self.sparks(moving.sprite).isEmpty && moving.paletteRGBA.count == 9)
        // Still, everything the show has begun or will bring up stands grown, as a garden that only stands there.
        let grown = try #require(try garden(scene, GardenShow(up: 5), at: 0.1))
        let still = try #require(try garden(scene, Self.conjuring, at: 0.1, still: true))
        #expect(still == grown)
        #expect(Self.sparks(still.sprite).isEmpty && still.paletteRGBA.count == 8)
        #expect(moving.sprite != still.sprite && moving.box == still.box)
        // Sparks alone, with nothing up, are nothing in a still frame.
        #expect(try garden(scene, GardenShow(up: 0, sparksSince: 0), at: 0.1, still: true) == nil)
        #expect(try garden(scene, GardenShow(up: 0, sparksSince: 0), at: 0.1) != nil)
    }

    @Test func withoutEverydayMotionThereIsNoSpark() throws {
        let scene = try scene(Self.gardenDoc())
        let grown = try #require(try garden(scene, GardenShow(up: 5), at: 0.1))
        let saver = try #require(try garden(scene, Self.conjuring, at: 0.1, everyday: false))
        #expect(saver == grown)
        #expect(Self.sparks(saver.sprite).isEmpty && saver.paletteRGBA.count == 8)
        #expect(try garden(scene, GardenShow(up: 0, sparksSince: 0), at: 0.1, everyday: false) == nil)
    }

    @Test func theSparksStayInsideTheBox() throws {
        // The widest garden the format lets a theme name and the narrowest, flat and as steep as it may be.
        for (length, rise) in [(Spots.gardenLength, 0), (1, 0), (Spots.gardenLength, Spots.gardenRise), (1, -Spots.gardenRise)] {
            let scene = try scene(Self.gardenDoc(rise: rise, length: length))
            let box = try gardenPlace(scene, date: DocSceneTests.day).box
            for frame in 0..<GardenSparks.frames {
                let t = (Double(frame) + 0.5) * GardenSparks.frameSeconds
                let draw = try #require(try garden(scene, GardenShow(up: 0, sparksSince: 0), at: t))
                #expect(draw.box == box && draw.spriteRect == box)
                #expect(draw.sprite.width == box.width && draw.sprite.height == box.height)
                #expect(draw.sprite.pixels.count == box.width * box.height)
                // Every pixel of the frame's path is drawn, none cut and none anywhere else.
                let path = GardenSparks.pixels(frame: frame, width: box.width, height: box.height)
                #expect(!path.isEmpty)
                #expect(Self.sparks(draw.sprite) == Set(path.map { [$0.x, $0.y] }), "\(length) × \(rise), frame \(frame)")
                #expect(draw.sprite.pixels.allSatisfy { Int($0) < draw.paletteRGBA.count })
            }
        }
    }

    @Test func theBoxWithTheSparksFitsOneOverlay() throws {
        let reach = Self.mushroomReach
        // Flat, the sparks have their whole room over the tallest mushroom's top.
        let flat = try #require(DocScene.gardenBox((x: 70, row: 68, length: Spots.gardenLength, rise: 0)))
        #expect(flat.height == 1 + reach.height + GardenSparks.reach)
        #expect(flat.y + flat.height == 68)
        // At the format's caps the box is one overlay's, with the room that is left, and the garden is drawn.
        for rise in [Spots.gardenRise, -Spots.gardenRise] {
            let line = (x: 70, row: 68, length: Spots.gardenLength, rise: rise)
            let box = try #require(DocScene.gardenBox(line), "rise \(rise)")
            let ground = abs(rise) + 1 + reach.height
            #expect(box.height == min(ground + GardenSparks.reach, ThingSprites.maxSide), "rise \(rise)")
            #expect(box.width <= ThingSprites.maxSide && box.height <= ThingSprites.maxSide)
            #expect(box.width * box.height <= FigureOverlay.maxSpriteBytes)
            let scene = try scene(Self.gardenDoc(rise: rise))
            let show = GardenShow(up: 20, rising: .init(to: 24, since: 0, step: 0.1, conjured: true), sparksSince: 0)
            let draw = try #require(try garden(scene, show, at: 0.1), "rise \(rise)")
            #expect(draw.sprite.pixels.count == box.width * box.height)
            #expect(!Self.sparks(draw.sprite).isEmpty && Self.caps(draw.sprite) > 0)
        }
    }

    @Test func theSproutIsAsLongAsTheConjuringCountsOn() {
        #expect(DocScene.sproutFrameSeconds * Double(DocScene.sproutFrames) == OwnScripts.conjureSprout)
    }

    @Test func theSparksBeginWithHisGesture() throws {
        let scene = try scene(Self.gardenDoc())
        let box = try gardenPlace(scene, date: DocSceneTests.day).box
        func path(_ frame: Int) -> Set<[Int]> {
            Set(GardenSparks.pixels(frame: frame, width: box.width, height: box.height).map { [$0.x, $0.y] })
        }
        let show = GardenShow(up: 2, sparksSince: 5)
        let plain = try #require(try garden(scene, GardenShow(up: 2), at: 5))
        // None before his gesture, the first frame as it begins, each for a twelfth of a second, none after the last.
        for t in [0, 4.9, 4.999] { #expect(try garden(scene, show, at: t) == plain, "\(t)") }
        let first = try #require(try garden(scene, show, at: 5.0))
        #expect(Self.sparks(first.sprite) == path(0))
        #expect(first.paletteRGBA == ManPalette.garden(elevation: scene.moment(for: try Self.gardenFrame("")).world.sun.elevation, sparks: true))
        #expect(Self.sparks(try #require(try garden(scene, show, at: 5.08)).sprite) == path(0))
        #expect(Self.sparks(try #require(try garden(scene, show, at: 5.09)).sprite) == path(1))
        let last = GardenSparks.frames - 1
        let end = 5 + Double(GardenSparks.frames) * GardenSparks.frameSeconds
        #expect(Self.sparks(try #require(try garden(scene, show, at: end - 0.01)).sprite) == path(last))
        for t in [end + 0.01, 60, 1e12, .infinity, .nan] { #expect(try garden(scene, show, at: t) == plain, "\(t)") }
        // The mushrooms under the sparks are the ones that stand.
        #expect(zip(plain.sprite.pixels, first.sprite.pixels).allSatisfy { $1 == ThingSprites.Index.spark || $0 == $1 })
        // A garden with sparks and no commit up yet is drawn for as long as they last.
        let empty = GardenShow(up: 0, sparksSince: 5)
        #expect(try garden(scene, empty, at: 4.9) == nil)
        #expect(Self.sparks(try #require(try garden(scene, empty, at: 5)).sprite) == path(0))
        #expect(try garden(scene, empty, at: end + 0.01) == nil)
        // A gesture at no time has no sparks.
        for since in [TimeInterval.nan, .infinity, -.infinity] {
            #expect(try garden(scene, GardenShow(up: 2, sparksSince: since), at: 5) == plain, "\(since)")
        }
    }

    @Test func aGardenThatOnlyStandsComposesOnce() throws {
        let scene = try scene(Self.gardenDoc())
        var seen: [FigureDraw] = []
        for tick in 0..<48 {
            let draws = scene.figureDraws(frame: try Self.gardenFrame("commits=7", at: Double(tick) / 24))
            seen.append(try #require(draws.first))
        }
        #expect(scene.gardenComposes == 1)
        // Its draw is the same from tick to tick, so its overlay is not drawn again (`FigureRedraw`).
        #expect(seen.allSatisfy { $0 == seen[0] })
        // A conjuring composes once for each thing it shows: ten frames of sparks and, under them, three mushrooms'
        // two sprouting frames each, some on the same tick. After it the garden stands again, composed once.
        var sprites = Set<[UInt8]>()
        for tick in 0..<72 {
            let draw = try #require(try garden(scene, Self.conjuring, at: Double(tick) / 24))
            sprites.insert(draw.sprite.pixels)
        }
        #expect(scene.gardenComposes == 1 + sprites.count)
        let after = scene.gardenComposes
        for tick in 72..<120 { _ = try garden(scene, Self.conjuring, at: Double(tick) / 24) }
        #expect(scene.gardenComposes == after)
    }

    // MARK: The garden before his feet

    @Test func theGardenIsDrawnUnderHimByDefault() throws {
        let scene = try scene(Self.gardenDoc())
        let frame = try Self.gardenFrame("commits=3")
        let draws = scene.figureDraws(frame: frame)
        #expect(draws.map(\.padding) == [DocScene.gardenPadding, .man])
        // The director asks for nothing else, and shows the garden as the count has it.
        let output = try #require(scene.directorOutput(view: 1))
        #expect(output.gardenInFront == false)
        #expect(output.garden == GardenShow(up: 3))
        #expect(scene.figureDraws(frame: frame, show: nil, inFront: false) == draws)
    }

    @Test func theGardenCanBeDrawnBeforeHisFeet() throws {
        let scene = try scene(Self.gardenDoc())
        let frame = try Self.gardenFrame("commits=3")
        let under = scene.figureDraws(frame: frame)
        let before = scene.figureDraws(frame: frame, show: nil, inFront: true)
        // The same two draws, the garden's now after his.
        try #require(under.count == 2 && before.count == 2)
        #expect(before.map(\.padding) == [.man, DocScene.gardenPadding])
        #expect(before == [under[1], under[0]])
        // The small klumps stay over them all.
        var draws: [FigureDraw] = []
        for tick in 1...12 {
            var small = Self.broodFrame(tick, agents: 2)
            small = SceneFrame(
                width: small.width, height: small.height, time: small.time, date: small.date, still: false,
                light: false, view: 1, signals: try SceneSignals.parse("commits=3,agents=2", now: DocSceneTests.day),
                everyday: true)
            draws = scene.figureDraws(frame: small, show: nil, inFront: true)
        }
        try #require(draws.count == 4)
        #expect(draws.map(\.padding) == [.man, DocScene.gardenPadding, DocScene.smallPadding, DocScene.smallPadding])
        // Without a garden to draw the flag changes nothing.
        let none = try Self.gardenFrame("")
        let bare = try self.scene(Self.gardenDoc())
        #expect(bare.figureDraws(frame: none, show: nil, inFront: true) == bare.figureDraws(frame: none))

        // In the image the overlays lie in the draws' order: where he stands in the garden, the mushrooms before
        // him show and he does not.
        let amid = try self.scene(Self.gardenDoc(home: Anchor(x: 90, y: 2)))
        let full = try Self.gardenFrame("commits=24")
        let figures = amid.figureDraws(frame: full, show: nil, inFront: true)
        try #require(figures.count == 2)
        let man = figures[0], garden = figures[1]
        var covered = 0
        for y in garden.box.y..<garden.box.y + garden.box.height {
            for x in garden.box.x..<garden.box.x + garden.box.width
            where Self.index(of: garden, x: x, y: y) != 0 && Self.index(of: man, x: x, y: y) != 0 { covered += 1 }
        }
        #expect(covered > 0, "some mushroom stands before him")
    }

    /// A change of the order is two figures whose draws changed places: both overlays are drawn again, each with
    /// the other's figure, so neither keeps pixels of the figure it showed.
    @Test func figuresThatChangePlacesInTheOrderAreBothDrawn() {
        let placed = Self.placements(Self.three)
        let swapped = [Self.three[1], Self.three[0], Self.three[2]]
        let placements = Self.placements(swapped, keeping: placed)
        let only = FigureRedraw.indices(
            draws: swapped, drawn: Self.three, placements: placements, placed: placed, all: false, hit: { _ in false })
        #expect(only == [0, 1])
    }

    // MARK: The small klumps

    /// A frame of the man's layer at a tick of 1/24 s, in everyday motion, with `agents` subagents in the tab.
    static func broodFrame(_ tick: Int, agents: Int, width: Int = DocSceneTests.width) -> SceneFrame {
        var signals = SceneSignals()
        signals.agents = agents
        let t = Double(tick) / 24
        return SceneFrame(
            width: width, height: DocSceneTests.height, time: t, date: DocSceneTests.day.addingTimeInterval(t),
            still: false, light: false, view: 1, signals: signals, everyday: true)
    }

    /// Two subagents are two more draws after his while they are on their way: each a frame of the small
    /// klump's sheet as it is, in its own box with its feet on the director's row, in the klump's colours, with a
    /// padding that leads. With none on its way the list is what it was.
    @Test func aSmallKlumpIsADrawOfItsOwn() throws {
        let scene = try scene(DocSceneTests.doc())
        let before = scene.figureDraws(frame: Self.broodFrame(0, agents: 0))
        #expect(before.map(\.padding) == [.man])
        // The second sets out 0.3 s after the first: half a second in, both are in sight.
        var draws: [FigureDraw] = []
        var sun = scene.moment(for: Self.broodFrame(0, agents: 0)).world.sun
        for tick in 1...12 {
            let frame = Self.broodFrame(tick, agents: 2)
            draws = scene.figureDraws(frame: frame)
            sun = scene.moment(for: frame).world.sun
        }
        let smalls = try #require(scene.directorOutput(view: 1)).smalls
        try #require(smalls.count == 2 && draws.count == 3)
        #expect(draws.prefix(1).map(\.padding) == [.man])
        #expect(draws.prefix(1).map(\.box) == before.map(\.box), "he is where he was")
        #expect(ThingSprites.smallKlump.count == 2)
        for (small, draw) in zip(smalls, draws.suffix(2)) {
            let sprite = ThingSprites.smallKlump[small.frame].sprite
            #expect(draw.sprite == sprite)
            #expect(draw.box == SceneBox(
                x: small.x, y: small.feetRow - sprite.height, width: sprite.width, height: sprite.height))
            #expect(draw.spriteRect == draw.box)
            #expect(draw.mirrored == !small.facingRight)
            #expect(draw.paletteRGBA == ManPalette.klump(elevation: sun.elevation))
            #expect(draw.padding == FigurePadding(x: 64, y: 32, leads: true))
        }
        // Gone by the side of the scene, they are no draw: none is kept for a small klump that is away.
        for tick in 13...(24 * 5) { draws = scene.figureDraws(frame: Self.broodFrame(tick, agents: 2)) }
        #expect(try #require(scene.directorOutput(view: 1)).smalls.isEmpty)
        #expect(draws.map(\.padding) == [.man] && draws.map(\.box) == before.map(\.box))
    }

    /// A trip of 200 pt to a door, each tick's draw given to the overlay's placement as the view gives it: the
    /// padding leads, so the overlay is placed when the small klump comes out of his cap and twice more on its way,
    /// and every other tick moves only the sprite inside it.
    @Test func aSmallKlumpSeldomLeavesItsBox() throws {
        // He starts at the first place by name, "home"; the door's end is 200 pt right of him.
        let doc = DocSceneTests.doc(
            places: ["inn": Anchor(x: 220, y: 0), "loft": Anchor(x: 220, y: 20)],
            paths: [PathEdge(from: "inn", to: "loft", kind: .door, seconds: 2)])
        let scene = try scene(doc)
        let width = 400
        let view = CGSize(width: width, height: DocSceneTests.height)
        var placement: FigureOverlay.Placement?
        var changes = 0, ticks = 0
        var first: SceneBox?, last: SceneBox?
        for tick in 0...(24 * 5) {
            let draws = scene.figureDraws(frame: Self.broodFrame(tick, agents: tick == 0 ? 0 : 1, width: width))
            let small = draws.count > 1 ? draws[1] : nil
            let placed = FigureOverlay.placement(for: small, keeping: placement, viewSize: view, backingScale: 1)
            if let small {
                #expect(placed != nil, "in the view at tick \(tick)")
                if placed != placement { changes += 1 }
                first = first ?? small.box
                last = small.box
                ticks += 1
            }
            placement = placed
        }
        let from = try #require(first), to = try #require(last)
        #expect(to.x - from.x >= 185 && to.x - from.x <= 200, "\(from.x) to \(to.x)")
        #expect(ticks <= 72, "\(ticks) ticks")
        #expect(changes <= 3, "placed \(changes) times")
        #expect(placement == nil, "no overlay is kept once it is gone")
    }

    // MARK: The sky in his cap, and the rain off it

    /// A frame of the man's layer at a tick of 1/24 s, 600 pt wide, in everyday motion unless told otherwise, with
    /// the text's right edge where given.
    static func capFrame(
        _ tick: Int, textRight: Double? = nil, everyday: Bool = true, still: Bool = false
    ) -> SceneFrame {
        let t = Double(tick) / 24
        return SceneFrame(
            width: 600, height: DocSceneTests.height, time: t, date: DocSceneTests.day.addingTimeInterval(t),
            still: still, light: false, view: 1, everyday: everyday, textRight: textRight)
    }

    /// His draw at each of 48 ticks in a scene where he stands at x 100, with the world as `adjust` leaves it.
    func capDraws(
        textRight: Double? = nil, everyday: Bool = true, still: Bool = false,
        adjust: (@Sendable (inout WorldSnapshot) -> Void)? = nil,
        doc: SceneDoc = DocSceneTests.doc(places: ["home": Anchor(x: 100, y: 0)])
    ) throws -> [FigureDraw] {
        let scene = try scene(doc)
        scene.adjustWorld = adjust
        return try (0..<48).map { tick in
            let frame = Self.capFrame(tick, textRight: textRight, everyday: everyday, still: still)
            let draw = try #require(scene.figureDraws(frame: frame).first)
            #expect(draw.box.x == 100 && draw.padding == .man)
            return draw
        }
    }

    /// The rain splashes off his cap where it falls: with the text's edge at 400 he stands at 100 in the dry, and
    /// his draw is the one of a day without rain; with no text, or the text's edge left of him, drops show over
    /// his cap on some ticks, in the drops' inks, and nothing else of him changes.
    @Test func hisCapIsDryLeftOfTheRain() throws {
        let rain: @Sendable (inout WorldSnapshot) -> Void = { $0.precipitation = 2 }
        let dry = try capDraws(textRight: 400)
        #expect(try capDraws(textRight: 400, adjust: rain) == dry)
        for edge in [nil, 40.0] {
            let wet = try capDraws(textRight: edge, adjust: rain)
            #expect(wet != dry, "edge \(String(describing: edge))")
            #expect(zip(wet, dry).contains { $0 == $1 }, "not on every tick")
            for (draw, plain) in zip(wet, dry) where draw != plain {
                #expect(draw.box == plain.box && draw.paletteRGBA == plain.paletteRGBA && draw.mirrored == plain.mirrored)
                let rect = draw.spriteRect
                #expect(rect.width == draw.sprite.width && rect.height == draw.sprite.height)
                for y in (rect.y - 1)..<(rect.y + rect.height + 1) {
                    for x in (rect.x - 1)..<(rect.x + rect.width + 1) {
                        let now = Self.index(of: draw, x: x, y: y), was = Self.index(of: plain, x: x, y: y)
                        if now != was {
                            #expect(was == 0 && (now == Int(CapEffects.Ink.drop) || now == Int(CapEffects.Ink.dropFading)))
                        }
                    }
                }
            }
        }
        // Half of the rain is left 28 pt right of the text's edge: his cap's middle is at 111.5.
        #expect(try capDraws(textRight: 111.5 - 29, adjust: rain) != dry)
        #expect(try capDraws(textRight: 111.5 - 27, adjust: rain) == dry)
        // Snow does not splash.
        #expect(try capDraws(adjust: { $0.precipitation = 4 }) == dry)
    }

    /// Where the theme says that all that falls is snow, the rain does not splash off his cap: in rain his draw is
    /// the one of a dry day.
    @Test func hisCapIsDryWhereTheRainFallsAsSnow() throws {
        var doc = DocSceneTests.doc(places: ["home": Anchor(x: 100, y: 0)])
        doc.layers.append(LayerDoc(name: "weather", kind: .weather, cadence: 1, params: .weather(WeatherParams(falls: .snow))))
        let dry = try capDraws(doc: doc)
        #expect(try capDraws(adjust: { $0.precipitation = 2 }, doc: doc) == dry)
    }

    /// The turn round of the above: where real snow falls as rain, drops show on his cap in snow as they do in rain,
    /// and not where it falls as snow.
    @Test func hisCapIsWetWhereTheSnowFallsAsRain() throws {
        var doc = DocSceneTests.doc(places: ["home": Anchor(x: 100, y: 0)])
        doc.layers.append(LayerDoc(name: "weather", kind: .weather, cadence: 1, params: .weather(WeatherParams(falls: .rain))))
        let dry = try capDraws()
        let snow: @Sendable (inout WorldSnapshot) -> Void = { $0.precipitation = 4 }
        #expect(try capDraws(adjust: snow, doc: doc) != dry)
        #expect(try capDraws(adjust: snow) == dry)
    }

    /// The frame he is shown with at each of 48 ticks in the scene of `capDraws`, and his draw.
    func capShown(
        everyday: Bool = true, still: Bool = false, adjust: (@Sendable (inout WorldSnapshot) -> Void)? = nil
    ) throws -> [(draw: FigureDraw, shown: ManFrame)] {
        let scene = try scene(DocSceneTests.doc(places: ["home": Anchor(x: 100, y: 0)]))
        scene.adjustWorld = adjust
        return try (0..<48).map { tick in
            let frame = Self.capFrame(tick, everyday: everyday, still: still)
            let draw = try #require(scene.figureDraws(frame: frame).first)
            let man = try #require(scene.directorOutput(view: 1)).man
            return (draw, try #require(DocScene.shownFrame(man)))
        }
    }

    /// How many of his pixels over 48 ticks are in `ink`. Every pixel in one of the cap's inks is where the frame he
    /// is shown with has a cap pixel, and the sprite is the frame's size at the frame's place.
    func lit(_ ticks: [(draw: FigureDraw, shown: ManFrame)], _ ink: UInt8) -> Int {
        var count = 0
        for (draw, shown) in ticks {
            #expect(draw.sprite.width == shown.sprite.width && draw.sprite.height == shown.sprite.height)
            #expect(
                draw.spriteRect == FigureDraw.spriteRect(
                    box: draw.box, origin: shown.origin, width: shown.sprite.width, height: shown.sprite.height,
                    mirrored: draw.mirrored))
            for (now, before) in zip(draw.sprite.pixels, shown.sprite.pixels) where now >= 16 {
                #expect(CapEffects.cap.contains(before))
                if now == ink { count += 1 }
            }
        }
        return count
    }

    /// The whole sky and a rain at once.
    static let wetSky: @Sendable (inout WorldSnapshot) -> Void = { world in
        world.precipitation = 2
        world.aurora = 0.9
        world.events.append(ActiveEvent(kind: "shootingStar", seed: 1, age: 0.2, length: 0.9))
        world.events.append(ActiveEvent(kind: "comet", seed: 1, age: 86400, length: 3 * 86400))
        world.comet = SkyPosition(elevation: 30, azimuth: 0)
    }

    /// In a still frame, in the saver modes and with Reduce Motion his draw is exactly what it was: a rain changes
    /// nothing of it, and under the whole sky (which he may look up at) none of his pixels is in a cap's ink.
    @Test func hisCapIsDryInAStillFrame() throws {
        let rain: @Sendable (inout WorldSnapshot) -> Void = { $0.precipitation = 2 }
        #expect(try capDraws(adjust: rain) != capDraws())
        #expect(try capDraws(still: true, adjust: rain) == capDraws(still: true))
        #expect(try capDraws(everyday: false, adjust: rain) == capDraws(everyday: false))
        #expect(try capDraws(everyday: false, still: true, adjust: rain) == capDraws(everyday: false, still: true))
        let inks = [CapEffects.Ink.drop, CapEffects.Ink.dropFading, CapEffects.Ink.star, CapEffects.Ink.aurora,
            CapEffects.Ink.comet]
        let moving = try capShown(adjust: Self.wetSky)
        for ink in inks { #expect(moving.contains { $0.draw.sprite.pixels.contains(ink) }, "ink \(ink)") }
        for (everyday, still) in [(true, true), (false, false), (false, true)] {
            let ticks = try capShown(everyday: everyday, still: still, adjust: Self.wetSky)
            for (draw, shown) in ticks {
                #expect(draw.sprite.pixels.allSatisfy { $0 < 16 }, "everyday \(everyday) still \(still)")
                #expect(draw.sprite.width == shown.sprite.width && draw.sprite.height == shown.sprite.height)
            }
        }
    }

    /// The sky shows in his cap in everyday motion: an aurora over 0.3, a shooting star in its first 0.4 s, and a
    /// comet while it is up, each on cap pixels only.
    @Test func theSkyShowsInHisCap() throws {
        #expect(lit(try capShown(), CapEffects.Ink.aurora) == 0)
        #expect(lit(try capShown(adjust: { $0.aurora = 0.8 }), CapEffects.Ink.aurora) > 0)
        #expect(lit(try capShown(adjust: { $0.aurora = 0.3 }), CapEffects.Ink.aurora) == 0)
        func star(_ age: Double) -> @Sendable (inout WorldSnapshot) -> Void {
            { $0.events.append(ActiveEvent(kind: "shootingStar", seed: 1, age: age, length: 0.9)) }
        }
        #expect(lit(try capShown(adjust: star(0.2)), CapEffects.Ink.star) > 0)
        #expect(lit(try capShown(adjust: star(0.5)), CapEffects.Ink.star) == 0)
        let comet: @Sendable (inout WorldSnapshot) -> Void = { world in
            world.events.append(ActiveEvent(kind: "comet", seed: 1, age: 86400, length: 3 * 86400))
            world.comet = SkyPosition(elevation: 30, azimuth: 0)
        }
        #expect(lit(try capShown(adjust: comet), CapEffects.Ink.comet) == 48, "one pixel on every tick")
        // A comet event whose comet is not up shows nothing.
        let down: @Sendable (inout WorldSnapshot) -> Void = { world in
            world.events.append(ActiveEvent(kind: "comet", seed: 1, age: 86400, length: 3 * 86400))
            world.comet = nil
        }
        #expect(lit(try capShown(adjust: down), CapEffects.Ink.comet) == 0)
    }

    /// His palette ends with the cap's five inks at the world's sun.
    @Test func theInksFollowHisPalette() throws {
        for elevation in [30.0, -20.0] {
            let scene = try scene(DocSceneTests.doc())
            scene.adjustWorld = { $0.sun = SkyPosition(elevation: elevation, azimuth: 200) }
            let (draw, _) = try manDraw(scene)
            #expect(draw.paletteRGBA.count == 24)
            #expect(Array(draw.paletteRGBA[16..<21]) == CapEffects.inks(elevation: elevation))
        }
        #expect(CapEffects.inks(elevation: 30) != CapEffects.inks(elevation: -20))
    }

    // MARK: Drawing again

    static let redrawView = CGSize(width: 400, height: 200)

    /// Three figures well apart in a 400 × 200 view, and where their overlays stand.
    static let three = [man(x: 40, y: 40), man(x: 200, y: 40), man(x: 300, y: 120)]

    static func placements(
        _ draws: [FigureDraw], keeping: [FigureOverlay.Placement?] = [], view: CGSize = redrawView
    ) -> [FigureOverlay.Placement?] {
        draws.indices.map { i in
            FigureOverlay.placement(
                for: draws[i], keeping: i < keeping.count ? keeping[i] : nil, viewSize: view, backingScale: 1)
        }
    }

    @Test func onlyTheFigureThatChangedIsDrawn() {
        let placed = Self.placements(Self.three)
        var draws = Self.three
        draws[1].mirrored = true
        let only = FigureRedraw.indices(
            draws: draws, drawn: Self.three, placements: placed, placed: placed, all: false, hit: { _ in false })
        #expect(only == [1])
    }

    @Test func aFigureWhosePlacementMovedIsDrawn() throws {
        let placed = Self.placements(Self.three)
        var placements = placed
        var moved = try #require(placements[2])
        moved.visible.x += 1
        placements[2] = moved
        let only = FigureRedraw.indices(
            draws: Self.three, drawn: Self.three, placements: placements, placed: placed, all: false,
            hit: { _ in false })
        #expect(only == [2])
    }

    /// A figure that appears is drawn, unless it appears outside the view; one that goes is hidden by its placement
    /// and never drawn.
    @Test func aNewFigureIsDrawn() {
        let drawn = Array(Self.three.prefix(2))
        let placed = Self.placements(drawn)
        let only = FigureRedraw.indices(
            draws: Self.three, drawn: drawn, placements: Self.placements(Self.three), placed: placed, all: false,
            hit: { _ in false })
        #expect(only == [2])

        let outside = drawn + [Self.man(x: 500, y: 40)]
        let none = FigureRedraw.indices(
            draws: outside, drawn: drawn, placements: Self.placements(outside), placed: placed, all: false,
            hit: { _ in false })
        #expect(none.isEmpty)
    }

    @Test func aLayerAboveRedrawsOnlyTheFiguresItMeets() {
        let placed = Self.placements(Self.three)
        let only = FigureRedraw.indices(
            draws: Self.three, drawn: Self.three, placements: placed, placed: placed, all: false, hit: { $0 == 0 })
        #expect(only == [0])
    }

    @Test func staleFiguresAreAllDrawn() {
        let draws = Self.three + [Self.man(x: 500, y: 40)]
        let placed = Self.placements(draws)
        let only = FigureRedraw.indices(
            draws: draws, drawn: draws, placements: placed, placed: placed, all: true, hit: { _ in false })
        #expect(only == [0, 1, 2])
    }

    @Test func nothingChangedDrawsNothing() {
        let placed = Self.placements(Self.three)
        let only = FigureRedraw.indices(
            draws: Self.three, drawn: Self.three, placements: placed, placed: placed, all: false, hit: { _ in false })
        #expect(only.isEmpty)
    }

    /// A frame whose command buffer failed leaves the figures stale, and the next one draws every figure in view
    /// again, though no draw, placement or layer above changed.
    @Test func aFailedFrameDrawsEveryFigureAgain() {
        let placed = Self.placements(Self.three)
        let only = FigureRedraw.indices(
            draws: Self.three, drawn: Self.three, placements: placed, placed: placed,
            all: SceneView.redrawsEveryFigure(stale: true, manChanged: false), hit: { _ in false })
        #expect(only == [0, 1, 2])
    }

    /// A resize that changes the scene's grid gives every overlay a new placement, and redraws the man's layer,
    /// so every figure in view is drawn again.
    @Test func aResizeDrawsEveryFigureAgain() {
        let placed = Self.placements(Self.three)
        let resized = Self.placements(
            Self.three, keeping: placed, view: CGSize(width: Self.redrawView.width + 10, height: Self.redrawView.height))
        #expect(zip(resized, placed).allSatisfy { $0 != $1 })
        let only = FigureRedraw.indices(
            draws: Self.three, drawn: Self.three, placements: resized, placed: placed, all: false, hit: { _ in false })
        #expect(only == [0, 1, 2])
        #expect(SceneView.redrawsEveryFigure(stale: false, manChanged: true))
        #expect(!SceneView.redrawsEveryFigure(stale: false, manChanged: false))
    }
}

// MARK: A figure on a way

/// A doc scene whose man is drawn through `clip`, as the man on a way is drawn: of its own figures his alone, the
/// first, so the shot holds nothing the overlay of him does not.
final class ClippedManScene: SceneContent {
    let inner: DocScene
    let clip: SceneBox

    init(_ inner: DocScene, clip: SceneBox) {
        self.inner = inner
        self.clip = clip
    }

    var layers: [SceneLayerSpec] { inner.layers }
    func prepare(_ renderer: SceneRenderer) throws { try inner.prepare(renderer) }
    func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {
        inner.encode(layer: layer, frame: frame, into: encoder)
    }
    func textRim(at date: Date) -> Double { inner.textRim(at: date) }
    func revision(layer: Int, frame: SceneFrame) -> Int? { inner.revision(layer: layer, frame: frame) }
    func drawsNothing(layer: Int, frame: SceneFrame) -> Bool { inner.drawsNothing(layer: layer, frame: frame) }
    func box(layer: Int, frame: SceneFrame) -> LayerBox? { inner.box(layer: layer, frame: frame) }
    func figureDraws(frame: SceneFrame) -> [FigureDraw] {
        guard var man = inner.figureDraws(frame: frame).first else { return [] }
        man.clip = clip
        return [man]
    }
}

extension FigureOverlayTests {
    static let wayColour: UInt32 = 0x5FA8_A0FF
    /// His 23 × 22 box in one colour.
    static let solid = IndexedSprite(width: 23, height: 22, pixels: [UInt8](repeating: 1, count: 23 * 22))

    /// A figure's overlay drawn into a target its drawable's size, cleared first.
    func overlayPixels(_ draw: FigureDraw, view: CGSize, scale: CGFloat) throws -> (MTLTexture, FigureOverlay.Placement) {
        let overlay = try FigureOverlay(renderer: renderer)
        let placement = try #require(
            FigureOverlay.placement(for: draw, keeping: nil, viewSize: view, backingScale: scale))
        let size = placement.drawableSize
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: Int(size.width), height: Int(size.height), mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = [.renderTarget, .shaderRead]
        let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let buffer = try #require(renderer.queue.makeCommandBuffer())
        overlay.encode(draw, placement: placement, above: [], into: buffer, target: target)
        buffer.commit()
        buffer.waitUntilCompleted()
        return (target, placement)
    }

    /// A clip of his left 10 columns: at 2 pixels a point, with the overlay's own offset, the colour is in exactly
    /// those columns of his box and nowhere else.
    @Test func aClippedFigureDrawsOnlyInsideItsClip() throws {
        let box = SceneBox(x: 100, y: 40, width: 23, height: 22)
        let draw = FigureDraw(
            box: box, sprite: Self.solid, paletteRGBA: [0, Self.wayColour], mirrored: false,
            clip: SceneBox(x: 50, y: 0, width: 60, height: 100))
        let (target, placement) = try overlayPixels(draw, view: CGSize(width: 400, height: 100), scale: 2)
        let colour = Self.rgba(Self.wayColour)
        var drawn = 0
        for ty in 0..<target.height {
            for tx in 0..<target.width {
                let x = placement.visible.x + tx / 2, y = placement.visible.y + ty / 2
                let inside = (100..<110).contains(x) && (40..<62).contains(y)
                #expect(Self.pixel(target, tx, ty) == (inside ? colour : [0, 0, 0, 0]), "(\(tx), \(ty))")
                if inside { drawn += 1 }
            }
        }
        #expect(drawn == 10 * 22 * 4)
    }

    /// A clip that misses his sprite draws nothing, and an empty one too: the overlay is cleared, the still image
    /// left as it was, and no scissor of no size is handed to Metal.
    @Test func aFigureWhollyOutsideItsClipDrawsNothing() throws {
        let box = SceneBox(x: 100, y: 40, width: 23, height: 22)
        for clip in [
            SceneBox(x: 0, y: 0, width: 100, height: 100), SceneBox(x: 123, y: 40, width: 50, height: 22),
            SceneBox(x: 100, y: 62, width: 23, height: 10), SceneBox(x: 105, y: 45, width: 0, height: 0),
        ] {
            let draw = FigureDraw(
                box: box, sprite: Self.solid, paletteRGBA: [0, Self.wayColour], mirrored: false, clip: clip)
            let (target, _) = try overlayPixels(draw, view: CGSize(width: 400, height: 100), scale: 2)
            var lit = 0
            for ty in 0..<target.height {
                for tx in 0..<target.width where Self.pixel(target, tx, ty) != [0, 0, 0, 0] { lit += 1 }
            }
            #expect(lit == 0, "\(clip)")

            // Onto a filled image, loading what is there, as the shots draw.
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: 200, height: 100, mipmapped: false)
            descriptor.storageMode = .shared
            descriptor.usage = [.renderTarget, .shaderRead]
            let image = try #require(renderer.device.makeTexture(descriptor: descriptor))
            let fill = [UInt8]((0..<(200 * 100)).flatMap { _ -> [UInt8] in [255, 0, 0, 255] })
            image.replace(region: MTLRegionMake2D(0, 0, 200, 100), mipmapLevel: 0, withBytes: fill, bytesPerRow: 800)
            let buffer = try #require(renderer.queue.makeCommandBuffer())
            FigureOverlay.encode(
                draw, above: [], scale: 1, offset: .zero, pipeline: try FigureOverlay.pipeline(renderer), into: buffer,
                target: image, load: .load)
            buffer.commit()
            buffer.waitUntilCompleted()
            for y in 40..<62 {
                for x in 100..<123 { #expect(Self.pixel(image, x, y) == [0, 0, 255, 255], "(\(x), \(y)) \(clip)") }
            }
        }
    }

    /// On a way his draw's box is the way's extent, at every key, so his overlay is placed once for the whole way;
    /// his sprite is drawn where he is, through the way's clip.
    @Test func theBoxOfAManOnAWayIsTheWaysExtent() throws {
        let scene = try scene(DocSceneTests.doc())
        let frame = DocSceneTests.frame(0)
        let way = WayState(
            clip: SceneBox(x: 0, y: 0, width: 110, height: 100), extent: SceneBox(x: 96, y: 28, width: 31, height: 34),
            place: "home")
        func draw(x: Int, feetRow: Int, way: WayState?) throws -> FigureDraw {
            let man = ManPlacement(x: x, feetRow: feetRow, pose: .walk, frame: 0, facingRight: false, hidden: false, way: way)
            let drawn = try #require(scene.manDraw(man, face: .rest, at: 0))
            return try #require(scene.manFigureDraw(drawn, frame: frame, moment: scene.moment(for: frame)))
        }
        let first = try draw(x: 100, feetRow: 62, way: way), second = try draw(x: 104, feetRow: 50, way: way)
        #expect(first.box == way.extent && second.box == way.extent)
        #expect(first.clip == way.clip && second.clip == way.clip)
        #expect(second.spriteRect.x - first.spriteRect.x == 4 && first.spriteRect.y - second.spriteRect.y == 12)
        // Off the way he is his own box, as before, and unclipped; on it his sprite is where it would be off it.
        let off = try draw(x: 100, feetRow: 62, way: nil)
        #expect(off.box == SceneBox(x: 100, y: 40, width: 23, height: 22) && off.clip == nil)
        #expect(off.spriteRect == first.spriteRect && off.sprite == first.sprite)

        let view = CGSize(width: 400, height: 200)
        let placed = try #require(FigureOverlay.placement(for: first, keeping: nil, viewSize: view, backingScale: 2))
        #expect(FigureOverlay.placement(for: second, keeping: placed, viewSize: view, backingScale: 2) == placed)
    }

    /// On a way the klump's draw is his: its box his extent grown for it, at every key, and his clip; its sprite is
    /// drawn over its own box, as off the way.
    @Test func theKlumpOnAWayIsDrawnThroughHisClip() throws {
        let scene = try scene(DocSceneTests.doc())
        let frame = DocSceneTests.frame(0)
        let way = WayState(
            clip: SceneBox(x: 0, y: 0, width: 110, height: 100), extent: SceneBox(x: 88, y: 9, width: 47, height: 53),
            place: "home")
        func draw(x: Int, feetRow: Int, way: WayState?) throws -> FigureDraw {
            let klump = KlumpPlacement(
                x: x, feetRow: feetRow, pose: .rest, frame: 0, hidden: false, facingRight: true, way: way)
            let drawn = try #require(scene.klumpDraw(klump))
            return try #require(scene.klumpFigureDraw(drawn, moment: scene.moment(for: frame)))
        }
        let first = try draw(x: 104, feetRow: 40, way: way), second = try draw(x: 108, feetRow: 28, way: way)
        #expect(first.box == way.extent && second.box == way.extent)
        #expect(first.clip == way.clip && second.clip == way.clip)
        #expect(first.spriteRect == SceneBox(x: 104, y: 24, width: 15, height: 19))
        #expect(second.spriteRect.x - first.spriteRect.x == 4 && first.spriteRect.y - second.spriteRect.y == 12)
        let off = try draw(x: 104, feetRow: 40, way: nil)
        #expect(off.box == first.spriteRect && off.spriteRect == first.spriteRect && off.clip == nil)
        #expect(off.sprite == first.sprite && off.padding == .klump)
    }

    /// The shot draws a clipped man as his overlay does: the same pixels, his left columns only.
    @Test func theOffscreenShotClipsAsTheOverlayDoes() throws {
        let frame = DocSceneTests.frame(0)
        let probe = try scene(Self.doc(square: nil))
        _ = probe.revision(layer: 0, frame: frame)
        let man = try #require(probe.figureDraws(frame: frame).first)
        let clip = SceneBox(x: man.box.x - 40, y: 0, width: 52, height: DocSceneTests.height)

        let clipped = ClippedManScene(try scene(Self.doc(square: nil)), clip: clip)
        let image = OffscreenRender.render(
            clipped, renderer: renderer, width: DocSceneTests.width, height: DocSceneTests.height, frame: { _ in frame })
        var draw = man
        draw.clip = clip
        let (target, placement) = try overlayPixels(
            draw, view: CGSize(width: DocSceneTests.width, height: DocSceneTests.height), scale: 1)
        func rgba(_ x: Int, _ y: Int) -> [Int] {
            let i = (y * image.width + x) * 4
            return image.pixels[i..<i + 4].map(Int.init)
        }
        var lit = 0
        for y in 0..<image.height {
            for x in 0..<image.width {
                let v = placement.visible
                let inOverlay = (v.x..<v.x + v.width).contains(x) && (v.y..<v.y + v.height).contains(y)
                let expected = inOverlay ? Self.pixel(target, x - v.x, y - v.y) : [0, 0, 0, 0]
                #expect(rgba(x, y) == expected, "(\(x), \(y))")
                if rgba(x, y) != [0, 0, 0, 0] {
                    lit += 1
                    #expect(x < man.box.x + 12, "(\(x), \(y)) is right of the clip")
                }
            }
        }
        #expect(lit > 0)
    }

    /// A front layer's plate over the part of him inside the clip still covers him there.
    @Test func theLayersAboveStillCoverAClippedMan() throws {
        let frame = DocSceneTests.frame(0)
        let probe = try scene(Self.doc(square: nil))
        _ = probe.revision(layer: 0, frame: frame)
        let man = try #require(probe.figureDraws(frame: frame).first)
        let squareX = man.box.x + 11, squareTop = man.box.y + 7
        let square = Anchor(x: squareX, y: DocSceneTests.horizonRow - squareTop)
        // His left 15 columns, the square among them.
        let clip = SceneBox(x: man.box.x, y: man.box.y, width: 15, height: man.box.height)

        let clipped = ClippedManScene(try scene(Self.doc(square: square)), clip: clip)
        let image = OffscreenRender.render(
            clipped, renderer: renderer, width: DocSceneTests.width, height: DocSceneTests.height, frame: { _ in frame })
        func rgba(_ x: Int, _ y: Int) -> [Int] {
            let i = (y * image.width + x) * 4
            return image.pixels[i..<i + 4].map(Int.init)
        }
        for y in man.box.y..<man.box.y + man.box.height {
            for x in man.box.x..<man.box.x + man.box.width {
                if (squareX..<squareX + 2).contains(x), (squareTop..<squareTop + 2).contains(y) {
                    #expect(rgba(x, y) == [255, 0, 0, 255], "(\(x), \(y))")
                    continue
                }
                var column = x - man.box.x
                if man.mirrored { column = man.sprite.width - 1 - column }
                let index = Int(man.sprite.pixels[(y - man.box.y) * man.sprite.width + column])
                let expected = index == 0 || x >= man.box.x + 15 ? [0, 0, 0, 0] : Self.rgba(man.paletteRGBA[index])
                #expect(rgba(x, y) == expected, "(\(x), \(y))")
            }
        }
    }
}
