import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// The compositor's skips, cache and boxes against stacking every layer, on tiny with more layers, drawn frame by
/// frame the way `SceneView` and `cozydev-theme cost` draw them.
@Suite struct StackTests {
    let tiny: BakedTiny

    init() throws {
        tiny = try BakedTiny.shared.get()
    }

    static let timing = ProcessInfo.processInfo.environment["COZYDEV_GPU_TIMING"] == "1"

    /// Tiny with the night sky's layers (an aurora that changes every 2 s, stars once a second, the moon, the sun),
    /// the events behind the clouds, drifting clouds and rain over everything: light layers with partial alpha (the
    /// aurora, the stars' halos, the beam, the shooting stars' glow) both under and over the split.
    func variant() throws -> URL {
        var doc = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: tiny.file)) as? [String: Any])
        var layers = try #require(doc["layers"] as? [[String: Any]])
        let sky: [[String: Any]] = [
            ["name": "aurora", "kind": "aurora", "cadence": 48, "coarsens": true],
            ["name": "stars", "kind": "stars", "cadence": 24, "coarsens": true],
            ["name": "moon", "kind": "moon", "cadence": 240, "coarsens": true],
            ["name": "sun", "kind": "sun", "cadence": 240, "coarsens": true],
            ["name": "behind", "kind": "eventsBehind", "cadence": 1],
            ["name": "clouds", "kind": "clouds", "cadence": 3, "coarsens": true],
        ]
        layers.insert(contentsOf: sky, at: 1)
        layers.append(["name": "weather", "kind": "weather", "cadence": 1, "coarsens": true])
        doc["layers"] = layers
        let file = tiny.folder.appendingPathComponent("stack-\(UUID().uuidString).scene.json")
        try JSONSerialization.data(withJSONObject: doc, options: [.sortedKeys]).write(to: file)
        return file
    }

    /// Partly cloudy, not rain: rain and an overcast sky hide the stars and the moon (ruling R34b), and the stack
    /// must show the stars cached.
    static let night = [
        "--at", "2026-10-26T22:00", "--signals", "asking", "--kp", "8", "--weather", "2,6,8,40", "--size", "480x300",
    ]
    static let day = ["--at", "2026-10-26T13:00", "--weather", "3,10,6,50", "--size", "480x300"]

    /// What a walk draws with: the layers' textures, the stack, and two targets of the base grid's size.
    final class Rig {
        let renderer: SceneRenderer
        let scene: DocScene
        let textures: LayerTextures
        let stack: LayerStack
        var stacked: MTLTexture
        var everyLayer: MTLTexture
        var frame: SceneFrame?
        var tick = 0
        var changed: [Int] = []

        init(renderer: SceneRenderer, scene: DocScene, options: ShotOptions) throws {
            self.renderer = renderer
            self.scene = scene
            textures = LayerTextures(device: renderer.device)
            stack = LayerStack(device: renderer.device)
            stacked = try Self.target(renderer, 1, 1)
            everyLayer = stacked
            try resize(width: options.width, height: options.height, coarse: options.coarse)
        }

        private static func target(_ renderer: SceneRenderer, _ width: Int, _ height: Int) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
            descriptor.storageMode = .shared
            descriptor.usage = [.renderTarget, .shaderRead]
            return try #require(renderer.device.makeTexture(descriptor: descriptor))
        }

        /// New grids, as a resize or the guard's level gives the app.
        func resize(width: Int, height: Int, coarse: Bool) throws {
            textures.resize(
                base: (width, height), coarse: ((width + 1) / 2, (height + 1) / 2), specs: scene.layers,
                useCoarse: coarse)
            if stacked.width != width || stacked.height != height {
                stacked = try Self.target(renderer, width, height)
                everyLayer = try Self.target(renderer, width, height)
            }
        }

        var width: Int { stacked.width }
        var height: Int { stacked.height }

        /// The walk's frame on one layer's texture, as `SceneView` makes it.
        func layerFrame(_ layer: Int) -> SceneFrame {
            let given = frame!
            let texture = textures.texture(layer)
            return SceneFrame(
                width: texture.width, height: texture.height, time: given.time, date: given.date, still: false,
                light: given.light, view: given.view, signals: given.signals, coarse: textures.isCoarse(layer))
        }

        /// Redraws `due` and stacks onto `target`, through `stack` or, with none, every layer over the whole target.
        func compose(_ due: [Int], stack: LayerStack?, into target: MTLTexture) -> MTLCommandBuffer {
            renderer.encodeFrame(
                content: scene, textures: textures, due: due, frame: layerFrame, target: target, stack: stack,
                tick: tick)
        }

        func bytes(_ texture: MTLTexture) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: texture.width * texture.height * 4)
            texture.getBytes(
                &bytes, bytesPerRow: texture.width * 4, from: MTLRegionMake2D(0, 0, texture.width, texture.height),
                mipmapLevel: 0)
            return bytes
        }

        func index(_ name: String) -> Int { scene.doc.layers.firstIndex { $0.name == name } ?? -1 }

        /// Whether the named layer draws something in the walk's frame.
        func shows(_ name: String) -> Bool {
            let layer = index(name)
            return layer >= 0 && !scene.drawsNothing(layer: layer, frame: layerFrame(layer))
        }
    }

    /// Walks the variant `ticks` ticks from the clock's start, two shooting stars crossing the behind layer at
    /// 0.5–1.4 s and 2.0–2.9 s and `adjust` changing the world besides, and at each tick draws what `FrameSchedule`
    /// and `LayerRevisions` say is due, as the app does, through the rig's `LayerStack` onto its `stacked` target;
    /// then `each`. At a tick in `changes`, the change is made first and every layer is invalidated, as `SceneView`
    /// does on a resize or a change of the guard's level. At the end, `after`.
    func walk(
        _ args: [String], ticks: Int, adjust: ((inout WorldSnapshot, Double) -> Void)? = nil,
        changes: [Int: (Rig) throws -> Void] = [:], each: @escaping (Rig) -> Void, after: (Rig) -> Void = { _ in }
    ) throws {
        let options = try ShotOptions.parse(args)
        let file = try variant()
        try Shot.withRenderer { renderer in
            let shot = try ShotRun(file: file, options: options, renderer: renderer)
            let scene = shot.scene
            let start = shot.date(at: 0)
            let forced = scene.adjustWorld
            scene.adjustWorld = { world in
                forced?(&world)
                world.events.removeAll { $0.kind == "shootingStar" }
                let s = world.date.timeIntervalSince(start)
                for from in [0.5, 2.0] where s >= from && s < from + 0.9 {
                    world.events.append(ActiveEvent(kind: "shootingStar", seed: 7, age: s - from, length: 0.9))
                }
                adjust?(&world, s)
            }
            let rig = try Rig(renderer: renderer, scene: scene, options: options)
            var schedule = FrameSchedule(cadences: scene.layers.map(\.cadence), origin: 0)
            var revisions = LayerRevisions(count: scene.layers.count)
            var failure: Error?
            shot.walk(to: (Double(ticks) - 0.5) / Double(FrameSchedule.ticksPerSecond)) { frame in
                guard failure == nil else { return }
                rig.frame = frame
                let t = frame.time
                if let change = changes[schedule.tick(at: t)] {
                    do { try change(rig) } catch { failure = error }
                    schedule.invalidateAll()
                    revisions.forget()
                    rig.stack.invalidate()
                }
                let due = schedule.layersToLook(at: t, moving: true)
                let marks = due.map { scene.revision(layer: $0, frame: rig.layerFrame($0)) }
                let changed = revisions.toDraw(due: due, revisions: marks)
                schedule.didDraw(due, at: t)
                guard !changed.isEmpty else { return }
                let byLayer = Dictionary(zip(due, marks), uniquingKeysWith: { first, _ in first })
                revisions.didDraw(changed, revisions: changed.map { byLayer[$0] ?? nil })
                rig.tick = schedule.tick(at: t)
                rig.changed = changed
                rig.compose(changed, stack: rig.stack, into: rig.stacked).commit()
                each(rig)
            }
            if let failure { throw failure }
            after(rig)
        }
    }

    /// What one frame showed: whether its bytes were the same both ways, and what the stack did.
    struct Shown {
        var tick: Int
        var same: Bool
        var difference: String
        var frame: StackPlan.Frame?
        var cached: [Int]
        var changed: [Int]
        var shows: [String: Bool]
        /// The stacked layers whose box is smaller than the target.
        var boxed: [Int]
    }

    /// The walk, each frame stacked every layer onto the second target and compared with the stack's, byte for byte.
    func compared(
        _ args: [String], ticks: Int, adjust: ((inout WorldSnapshot, Double) -> Void)? = nil,
        changes: [Int: (Rig) throws -> Void] = [:], watching names: [String]
    ) throws -> [Shown] {
        var shown: [Shown] = []
        try walk(args, ticks: ticks, adjust: adjust, changes: changes) { rig in
            let all = rig.compose([], stack: nil, into: rig.everyLayer)
            all.commit()
            all.waitUntilCompleted()
            let a = rig.bytes(rig.stacked), b = rig.bytes(rig.everyLayer)
            var difference = ""
            if a != b {
                let differing = zip(a, b).filter { $0 != $1 }.count
                let worst = zip(a, b).map { abs(Int($0) - Int($1)) }.max() ?? 0
                difference = "\(differing) bytes differ, by up to \(worst)"
            }
            shown.append(
                Shown(
                    tick: rig.tick, same: a == b, difference: difference, frame: rig.stack.lastFrame,
                    cached: rig.stack.cachedLayers, changed: rig.changed,
                    shows: Dictionary(uniqueKeysWithValues: names.map { ($0, rig.shows($0)) }),
                    boxed: (rig.stack.lastFrame?.stacked ?? []).filter { layer in
                        rig.stack.box(layer).map { $0.width * $0.height < rig.width * rig.height } ?? false
                    }))
        }
        // Byte for byte: the cache is bgra8Unorm like the target, composed in the same order onto the same clear, and
        // outside a layer's box the layer is transparent.
        for frame in shown where !frame.same {
            Issue.record("tick \(frame.tick): \(frame.difference)")
            break
        }
        return shown
    }

    /// At night, on both grids, through a resize and a change of the guard's level.
    @Test(arguments: [false, true]) func theStackEqualsEveryLayerStacked(coarse: Bool) throws {
        let changes: [Int: (Rig) throws -> Void] = [
            60: { try $0.resize(width: 400, height: 260, coarse: coarse) },
            84: { try $0.resize(width: 400, height: 260, coarse: !coarse) },
        ]
        let shown = try compared(
            Self.night + (coarse ? ["--coarse"] : []), ticks: 108, changes: changes,
            watching: ["behind", "aurora", "stars"])
        #expect(shown.count > 60, "\(shown.count) frames drawn")
        #expect(shown.contains { $0.tick > 60 && $0.tick < 84 }, "frames after the resize")
        #expect(shown.contains { $0.tick > 84 }, "frames after the level change")

        // Not vacuous: the cache was built, rebuilt and used; it held the aurora and the stars, and was rebuilt in
        // place when the stars were redrawn; the behind layer went from blank to showing and back, twice, and was not
        // stacked while blank.
        let aurora = try layer("aurora"), stars = try layer("stars"), behind = try layer("behind")
        let plans = shown.compactMap(\.frame)
        #expect(plans.count == shown.count)
        #expect(plans.contains { $0.fromCache && $0.rebuild == nil })
        // The boxes were used: the clouds, the beam and the land were stacked inside theirs.
        for name in ["clouds", "beam", "land"] {
            let index = try layer(name)
            #expect(shown.contains { $0.boxed.contains(index) }, "\(name) stacked inside its box")
        }
        // The man's layer draws nothing, since his overlay draws him, so it is never stacked.
        let man = try layer("man")
        #expect(!shown.contains { $0.frame?.stacked.contains(man) == true }, "the man's layer stacked")
        #expect(shown.contains { $0.shows["aurora"] == true && $0.cached.contains(aurora) }, "the aurora was cached")
        #expect(shown.contains { $0.shows["stars"] == true && $0.cached.contains(stars) }, "the stars were cached")
        #expect(
            shown.contains { $0.changed.contains(stars) && $0.frame?.fromCache == true && $0.frame?.rebuild != nil },
            "the stars' redraw rebuilt the cache in place")
        let turns = zip(shown, shown.dropFirst()).filter { $0.shows["behind"] != $1.shows["behind"] }.count
        #expect(turns >= 4, "the behind layer turned \(turns) times")
        #expect(shown.contains { $0.shows["behind"] == false && $0.frame?.stacked.contains(behind) == false })
        #expect(shown.contains { $0.shows["behind"] == true && $0.frame?.stacked.contains(behind) == true })
    }

    /// By day, across the sky's and the sun's redraw at 10 s, which the world is nudged to make sure of: the redraw
    /// rebuilds the cache in place, the split staying at the clouds, and every frame is the full stack's bytes.
    @Test func aSkyRedrawRebuildsTheCacheInPlace() throws {
        let shown = try compared(
            Self.day, ticks: 252, adjust: { world, s in if s >= 5 { world.sun.elevation += 0.5 } },
            watching: ["sun", "clouds"])
        let sky = try layer("sky"), sun = try layer("sun"), clouds = try layer("clouds")
        #expect(shown.allSatisfy { $0.shows["sun"] == true }, "the sun is up")
        let redraw = try #require(shown.first { $0.tick == 240 }, "a frame at 10 s")
        #expect(redraw.changed.contains(sky) && redraw.changed.contains(sun), "\(redraw.changed)")
        #expect(redraw.frame?.fromCache == true)
        #expect(redraw.frame?.rebuild?.contains(sky) == true && redraw.frame?.rebuild?.contains(sun) == true)
        #expect(redraw.frame?.stacked.first == clouds, "the split stays at the clouds")
        let before = try #require(shown.last { $0.tick < 240 && $0.tick > 24 })
        let after = try #require(shown.first { $0.tick > 240 })
        #expect(before.frame?.stacked == redraw.frame?.stacked && after.frame?.stacked == redraw.frame?.stacked)
        #expect(after.frame?.fromCache == true && after.frame?.rebuild == nil)
        // From a second in, every frame starts from the cache.
        #expect(shown.filter { $0.tick > 24 }.allSatisfy { $0.frame?.fromCache == true })
    }

    /// At dusk, with the sun climbing 4° a second from 1 s in: the land, a plates layer drawn on change, takes each
    /// palette step as it comes, as Lighthouse's laid rod goes as the man comes to his rod, instead of keeping the frame it
    /// was first drawn with; every frame is the full stack's bytes.
    @Test func aLayerDrawnOnChangeIsRedrawnWhenItChanges() throws {
        let dusk = ["--at", "2026-10-26T16:45", "--weather", "0,8,2,0", "--size", "480x300"]
        let shown = try compared(
            dusk, ticks: 96, adjust: { world, s in if s >= 1 { world.sun.elevation += 4 * (s - 1) } },
            watching: ["land"])
        let land = try layer("land")
        let redrawn = shown.filter { $0.tick > 24 && $0.changed.contains(land) }
        #expect(redrawn.count >= 3, "the land redrawn at ticks \(redrawn.map(\.tick))")
    }

    func layer(_ name: String) throws -> Int {
        let doc = try Shot.doc(variant())
        return try #require(doc.layers.firstIndex { $0.name == name })
    }

    /// The compositor alone at full screen after a second of the walk, timed back to back: through the stack it costs
    /// less than stacking every layer. Only with COZYDEV_GPU_TIMING=1.
    @Test func theStackCostsLess() throws {
        guard Self.timing else { return }
        var through: [Double] = [], every: [Double] = []
        try walk(Array(Self.night.dropLast(2)) + ["--size", "full"], ticks: 30, each: { _ in }) { rig in
            func timed(_ buffer: MTLCommandBuffer) -> Double {
                buffer.commit()
                buffer.waitUntilCompleted()
                return (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
            }
            for _ in 0..<48 {
                through.append(timed(rig.compose([], stack: rig.stack, into: rig.stacked)))
                every.append(timed(rig.compose([], stack: nil, into: rig.everyLayer)))
            }
        }
        let a = through.sorted()[24], b = every.sorted()[24]
        #expect(a < 0.8 * b, "through the stack \(a) ms, every layer \(b) ms")
    }
}
