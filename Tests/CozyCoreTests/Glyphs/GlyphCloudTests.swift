import Foundation
import Testing
@testable import CozyCore

/// A point cloud in a glyph theme: what is written comes back, and what the calm or the caps do not hold is refused.
@Suite struct GlyphCloudTests {
    // MARK: Helpers

    /// A cloud within every bound: the camera 10 units from what it looks at, level, over a canvas of 240 × 600 pt.
    static let plain = GlyphCloud(
        camera: GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 40, centre: [120, 300]), unit: 1.0 / 256,
        fog: [2, 50], sizeAt: 10, light: [0.3, 0.8, -0.5], ambient: 0.3, back: 0.5, lit: 0.5, emitters: 0)

    static let shining = GlyphEmit(strength: 1, reach: .near)
    static let glow = GlyphGlow(near: .init(reach: 6, gain: 1))

    static func point(
        _ x: Int = 0, _ y: Int = 0, _ z: Int = 0, light: Int = 200, size: Int = 12, ink: Int = 1, normal: Int? = nil
    ) -> GlyphCloudPoint {
        GlyphCloudPoint(x: x, y: y, z: z, light: light, size: size, ink: ink, normal: normal)
    }

    static func cloudLayer(
        _ cloud: GlyphCloud = plain, points: [GlyphCloudPoint], emit: GlyphEmit? = nil, name: String = "stars"
    ) -> GlyphLayer {
        var data = Data()
        for point in points { point.append(to: &data) }
        return GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: points.count)],
            cells: data, emit: emit, cloud: cloud)
    }

    private static func still(_ name: String, when: String) -> GlyphEntry {
        var data = Data()
        GlyphCell.put(column: 4, row: 4, mark: .dot, size: 3, ink: 1, through: 0, ground: 0).append(to: &data)
        return .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 1)], cells: data,
            when: [when]))
    }

    /// A canvas of 80 × 200 cells, two inks, the two entries the reader asks of every theme and a cloud.
    static func theme(
        _ cloud: GlyphCloud = plain, points: [GlyphCloudPoint], emit: GlyphEmit? = nil, glow: GlyphGlow? = nil
    ) -> GlyphTheme {
        base(layers: [.layer(cloudLayer(cloud, points: points, emit: emit))], glow: glow)
    }

    static func base(layers: [GlyphEntry], glow: GlyphGlow? = nil) -> GlyphTheme {
        GlyphTheme(
            name: "sky", title: "Sky", author: "Someone", license: "MIT", version: "1.0.0",
            canvas: GlyphCanvas(columns: 80, rows: 200, anchor: .bottom),
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 6, alpha: 1)],
            inks: GlyphInks(stops: [
                .init(elevation: -6, side: .both, colours: [RGB(r: 0, g: 0, b: 0), RGB(r: 20, g: 30, b: 60)]),
                .init(elevation: 10, side: .rising, colours: [RGB(r: 10, g: 10, b: 10), RGB(r: 255, g: 255, b: 255)]),
            ]),
            stack: [still("question", when: "asking"), still("alarm", when: "urgent")] + layers, glow: glow)
    }

    private func refusal(_ theme: GlyphTheme) throws -> String? {
        let file = try GlyphFile.write(theme)
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(file) }
        return error?.description
    }

    private func read(_ theme: GlyphTheme) throws -> GlyphTheme { try GlyphFile.read(GlyphFile.write(theme)) }

    private func points(_ count: Int, size: Int = 1) -> [GlyphCloudPoint] {
        (0..<count).map { Self.point($0 % 1000, $0 / 1000, 0, size: size) }
    }

    // MARK: What is written comes back

    @Test(arguments: [
        nil,
        GlyphCloudMotion.turn(ticks: GlyphCaps.turnTicks.lowerBound, pivot: [1.5, -2], reverse: false),
        .turn(ticks: GlyphCaps.turnTicks.upperBound, pivot: [-512, 512], reverse: true),
        .sway(ticks: GlyphCaps.swingTicks.lowerBound, degrees: GlyphCaps.swayDegrees),
        .drift(ticks: GlyphCaps.swingTicks.upperBound, along: [0.5, -0.25, 0.5]),
    ])
    func aCloudComesBackFromItsFileAsItWasWritten(motion: GlyphCloudMotion?) throws {
        var cloud = Self.plain
        cloud.camera.motion = motion
        cloud.emitters = 2
        let axes: [SIMD3<Double>] = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]
        var points = [
            Self.point(-32768, -32768, -32768, light: 0, size: 1, ink: 1),
            Self.point(32767, 32767, 32767, light: 255, size: 255, ink: 0, normal: 16383),
            Self.point(0, 0, 0, light: 90, size: 40, ink: 1),
        ]
        points += axes.map { Self.point(5, -6, 7, normal: GlyphCloudPoint.code(of: $0)) }
        let theme = Self.theme(cloud, points: points, emit: Self.shining, glow: Self.glow)
        #expect(try read(theme) == theme)
        var withoutLight = cloud
        withoutLight.light = nil
        let dark = Self.theme(withoutLight, points: points, emit: Self.shining, glow: Self.glow)
        #expect(try read(dark) == dark)
    }

    @Test func aNormalComesBackWithinTwoDegrees() {
        var directions: [SIMD3<Double>] = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]
        for x in [-1.0, 1] { for y in [-1.0, 1] { for z in [-1.0, 1] { directions.append([x, y, z]) } } }
        directions += [
            [1, 1, 0], [1, -1, 0], [-1, 1, 0], [-1, -1, 0], [1, 0, 1], [1, 0, -1], [-1, 0, 1], [-1, 0, -1],
            [0.3, 1, 0.2], [0.1, -0.7, -0.4], [-0.6, 0.2, -1], [0.9, 0.05, -0.05],
        ]
        for v in directions {
            let unit = v / (v * v).sum().squareRoot()
            let back = GlyphCloudPoint.direction(of: GlyphCloudPoint.code(of: v))
            let degrees = acos(min(1, max(-1, (unit * back).sum()))) * 180 / .pi
            #expect(degrees <= 2, "\(v) came back \(degrees) degrees off")
        }
    }

    // MARK: Refusals

    struct Calm: Sendable, CustomTestStringConvertible {
        var name: String
        var bad: GlyphCloudMotion
        var good: GlyphCloudMotion
        var testDescription: String { name }
    }

    /// The camera of `plain` is 10 units from what it looks at, so a drift may go `driftShare × 10` away.
    static let calms: [Calm] = {
        let reach = GlyphCaps.driftShare * 10
        let turn = { (ticks: Int) in GlyphCloudMotion.turn(ticks: ticks, pivot: [0, 0], reverse: false) }
        return [
            Calm(name: "a turn a tick short", bad: turn(GlyphCaps.turnTicks.lowerBound - 1), good: turn(GlyphCaps.turnTicks.lowerBound)),
            Calm(name: "a turn of no ticks", bad: turn(0), good: turn(GlyphCaps.turnTicks.lowerBound)),
            Calm(name: "a turn a tick long", bad: turn(GlyphCaps.turnTicks.upperBound + 1), good: turn(GlyphCaps.turnTicks.upperBound)),
            Calm(
                name: "a sway a tick short", bad: .sway(ticks: GlyphCaps.swingTicks.lowerBound - 1, degrees: 1),
                good: .sway(ticks: GlyphCaps.swingTicks.lowerBound, degrees: 1)),
            Calm(
                name: "a sway of no ticks", bad: .sway(ticks: 0, degrees: 1),
                good: .sway(ticks: GlyphCaps.swingTicks.lowerBound, degrees: 1)),
            Calm(
                name: "a sway a tick long", bad: .sway(ticks: GlyphCaps.swingTicks.upperBound + 1, degrees: 1),
                good: .sway(ticks: GlyphCaps.swingTicks.upperBound, degrees: 1)),
            Calm(
                name: "a sway past its degrees", bad: .sway(ticks: 300, degrees: GlyphCaps.swayDegrees + 0.01),
                good: .sway(ticks: 300, degrees: GlyphCaps.swayDegrees)),
            Calm(name: "a sway of no degrees", bad: .sway(ticks: 300, degrees: 0), good: .sway(ticks: 300, degrees: 0.5)),
            Calm(
                name: "a drift a tick short", bad: .drift(ticks: GlyphCaps.swingTicks.lowerBound - 1, along: [0, 0, 0.5]),
                good: .drift(ticks: GlyphCaps.swingTicks.lowerBound, along: [0, 0, 0.5])),
            Calm(
                name: "a drift of no ticks", bad: .drift(ticks: 0, along: [0, 0, 0.5]),
                good: .drift(ticks: GlyphCaps.swingTicks.lowerBound, along: [0, 0, 0.5])),
            Calm(
                name: "a drift a tick long", bad: .drift(ticks: GlyphCaps.swingTicks.upperBound + 1, along: [0, 0, 0.5]),
                good: .drift(ticks: GlyphCaps.swingTicks.upperBound, along: [0, 0, 0.5])),
            Calm(
                name: "a drift too far", bad: .drift(ticks: 300, along: [0, 0, reach + 0.01 * reach]),
                good: .drift(ticks: 300, along: [0, 0, reach])),
        ]
    }()

    @Test(arguments: calms)
    func aCameraOutsideTheCalmIsRefused(calm: Calm) throws {
        var cloud = Self.plain
        cloud.camera.motion = calm.bad
        let line = try refusal(Self.theme(cloud, points: [Self.point()]))
        #expect(line?.contains("stars") == true, "\(line ?? "")")
        cloud.camera.motion = calm.good
        let theme = Self.theme(cloud, points: [Self.point()])
        #expect(try read(theme) == theme)
    }

    enum Over: Sendable, CustomTestStringConvertible, CaseIterable {
        case onePoint, threeClouds, area, shiningArea
        var testDescription: String { "\(self)" }
    }

    @Test(arguments: Over.allCases)
    func aCloudOverItsCapIsRefused(over: Over) throws {
        let one: GlyphCloudPoint = Self.point(size: 255)
        let each = one.area
        switch over {
        case .onePoint:
            #expect(try refusal(Self.theme(points: points(GlyphCaps.cloudPoints + 1))) != nil)
            let theme = Self.theme(points: points(GlyphCaps.cloudPoints))
            #expect(try read(theme) == theme)
        case .threeClouds:
            func layers(_ second: Int) -> [GlyphEntry] {
                [
                    .layer(Self.cloudLayer(points: points(GlyphCaps.cloudPoints), name: "far")),
                    .layer(Self.cloudLayer(points: points(second), name: "near")),
                    .layer(Self.cloudLayer(points: points(1), name: "last")),
                ]
            }
            let line = try refusal(Self.base(layers: layers(GlyphCaps.cloudPoints)))
            #expect(line?.contains("cloud points") == true, "\(line ?? "")")
            let theme = Self.base(layers: layers(GlyphCaps.cloudPoints - 1))
            #expect(try read(theme) == theme)
        case .area:
            let count = Int(GlyphCaps.cloudArea / each) + 1
            let line = try refusal(Self.theme(points: Array(repeating: one, count: count)))
            #expect(line?.contains("area") == true, "\(line ?? "")")
            let theme = Self.theme(points: Array(repeating: one, count: count - 1))
            #expect(try read(theme) == theme)
        case .shiningArea:
            // A shining point counts nine times, so a ninth as many reach the same area.
            let count = Int(GlyphCaps.cloudArea / (9 * each)) + 1
            var cloud = Self.plain
            cloud.emitters = count
            let line = try refusal(Self.theme(cloud, points: Array(repeating: one, count: count), emit: Self.shining, glow: Self.glow))
            #expect(line?.contains("area") == true, "\(line ?? "")")
            cloud.emitters = count - 1
            let theme = Self.theme(cloud, points: Array(repeating: one, count: count - 1), emit: Self.shining, glow: Self.glow)
            #expect(try read(theme) == theme)
        }
    }

    struct Bound: Sendable, CustomTestStringConvertible {
        var name: String
        /// What the refusal's line says about the bound.
        var says: String
        var change: @Sendable (inout GlyphCloud) -> Void
        var emit: GlyphEmit? = nil
        var noPoints = false
        var testDescription: String { name }
    }

    /// The canvas of `plain`'s theme in points, and a step past a bound.
    static let width = 80 * GlyphGrid.unit, height = 200 * GlyphGrid.unit
    static let step = 0.01

    static let bounds: [Bound] = [
        Bound(name: "unit below", says: "unit") { $0.unit = GlyphCaps.cloudUnit.lowerBound * 0.99 },
        Bound(name: "unit above", says: "unit") { $0.unit = GlyphCaps.cloudUnit.upperBound * 1.01 },
        Bound(name: "eye past its reach", says: "eye[0]") { $0.camera.eye = [GlyphCaps.cloudReach + step, 0, -10] },
        Bound(name: "eye past its reach, negative", says: "eye[2]") { $0.camera.eye = [0, 0, -GlyphCaps.cloudReach - step] },
        Bound(name: "look past its reach", says: "look[1]") { $0.camera.look = [0, GlyphCaps.cloudReach + step, 0] },
        Bound(name: "pivot past its reach", says: "pivot[1]") {
            $0.camera.motion = .turn(ticks: GlyphCaps.turnTicks.lowerBound, pivot: [0, GlyphCaps.cloudReach + step], reverse: false)
        },
        Bound(name: "fov below", says: "fov") { $0.camera.fov = GlyphCaps.cloudFov.lowerBound - step },
        Bound(name: "fov above", says: "fov") { $0.camera.fov = GlyphCaps.cloudFov.upperBound + step },
        Bound(name: "centre right of the canvas", says: "centre x") { $0.camera.centre = [width + step, 300] },
        Bound(name: "centre below the canvas", says: "centre y") { $0.camera.centre = [120, height + step] },
        Bound(name: "centre left of the canvas", says: "centre x") { $0.camera.centre = [-step, 300] },
        Bound(name: "fog start", says: "fog start") { $0.fog = [GlyphCaps.cloudFogStart.upperBound + step, 50] },
        Bound(name: "fog length below", says: "fog length") { $0.fog = [2, GlyphCaps.cloudFogLength.lowerBound * 0.99] },
        Bound(name: "fog length above", says: "fog length") { $0.fog = [2, GlyphCaps.cloudFogLength.upperBound + step] },
        Bound(name: "fog of one number", says: "fog") { $0.fog = [2] },
        Bound(name: "sizeAt below", says: "sizeAt") { $0.sizeAt = GlyphCaps.cloudSizeAt.lowerBound * 0.99 },
        Bound(name: "sizeAt above", says: "sizeAt") { $0.sizeAt = GlyphCaps.cloudSizeAt.upperBound + step },
        Bound(name: "ambient above", says: "ambient") { $0.ambient = 1 + step },
        Bound(name: "ambient below", says: "ambient") { $0.ambient = -step },
        Bound(name: "back", says: "back") { $0.back = 1 + step },
        Bound(name: "lit", says: "lit") { $0.lit = 1 + step },
        Bound(name: "a light of no length", says: "light") { $0.light = [0, 0, 0] },
        Bound(name: "a light of almost none", says: "light") { $0.light = [GlyphCaps.cloudLightLength * 0.5, 0, 0] },
        Bound(name: "a light past its reach", says: "light[0]") { $0.light = [GlyphCaps.cloudLightReach + step, 0, 0] },
        Bound(name: "an eye on its look", says: "from its look") { $0.camera.eye = [0, 0, 0] },
        Bound(name: "an eye nearly on its look", says: "from its look") {
            $0.camera.eye = [0, 0, -GlyphCaps.cloudLookDistance * 0.9]
        },
        Bound(name: "a view straight down", says: "steeper") { $0.camera.eye = [0, 10, 0] },
        Bound(name: "a view steeper than the limit", says: "steeper") {
            // Just over cloudSteep of the view is vertical, 10 units from the look.
            let up = GlyphCaps.cloudSteep + 0.005
            $0.camera.eye = [0, 10 * up, -10 * (1 - up * up).squareRoot()]
        },
        Bound(name: "emitters over the points", says: "emitters") { $0.emitters = 5 },
        Bound(name: "shining points without emit", says: "no emit") { $0.emitters = 1 },
        Bound(name: "emit without shining points", says: "no shining points", change: { _ in }, emit: GlyphCloudTests.shining),
        Bound(name: "a cloud of no points", says: "no points", change: { _ in }, noPoints: true),
    ]

    @Test(arguments: bounds)
    func aCloudWithANumberOutsideItsBoundIsRefused(bound: Bound) throws {
        // The cloud as it stands, with its glow, is read.
        let good = Self.theme(points: [Self.point(), Self.point(1), Self.point(2), Self.point(3)], glow: Self.glow)
        #expect(try read(good) == good)
        var cloud = Self.plain
        bound.change(&cloud)
        let points = bound.noPoints ? [] : [Self.point(), Self.point(1), Self.point(2), Self.point(3)]
        let line = try refusal(Self.theme(cloud, points: points, emit: bound.emit, glow: Self.glow))
        #expect(line?.contains("stars") == true && line?.contains(bound.says) == true, "\(line ?? "")")
    }

    /// The theme with its cloud's bytes changed by `change`.
    private func patched(_ points: [GlyphCloudPoint], _ change: (inout Data) -> Void) -> GlyphTheme {
        var theme = Self.theme(points: points)
        guard case .layer(var layer) = theme.stack[2] else { return theme }
        change(&layer.cells)
        theme.stack[2] = .layer(layer)
        return theme
    }

    @Test func aCloudsPointsAreHeldToTheFile() throws {
        let sizeless = Self.point(size: 0)
        let foreign = Self.point(ink: 2)
        for (bad, says) in [(sizeless, "size 0"), (foreign, "ink")] {
            let line = try refusal(Self.theme(points: [Self.point(), bad]))
            #expect(line?.contains("stars") == true && line?.contains(says) == true, "\(line ?? "")")
        }
        // Bit 13 of the third word is spare; bit 18 is the normal's first, which a flat point has none of.
        let spare = patched([Self.point(), Self.point()]) { $0[12 + 9] |= 0x20 }
        let line = try refusal(spare)
        #expect(line?.contains("stars") == true && line?.contains("spare") == true, "\(line ?? "")")
        let stray = patched([Self.point(), Self.point()]) { $0[12 + 10] |= 0x04 }
        let strayLine = try refusal(stray)
        #expect(strayLine?.contains("stars") == true && strayLine?.contains("flat") == true, "\(strayLine ?? "")")
        // A frame count the block does not hold.
        let theme = Self.theme(points: [Self.point(), Self.point()])
        let file = try GlyphFile.write(theme)
        let bytes = [UInt8](file)
        let length = Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24
        var head = try JSONSerialization.jsonObject(with: Data(bytes[8..<(8 + length)])) as! [String: Any]
        var stack = head["stack"] as! [[String: Any]]
        stack[2]["frames"] = [[0, 3]]
        head["stack"] = stack
        let json = try JSONSerialization.data(withJSONObject: head, options: [.sortedKeys])
        var raised = Data("CZG2".utf8)
        raised.append(contentsOf: [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: json.count >> $0) })
        raised += json + Data(bytes[(8 + length)...])
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(raised) }
        #expect(error?.description.contains("stars") == true, "\(error?.description ?? "")")
    }

    enum Other: Sendable, CustomTestStringConvertible, CaseIterable {
        case free, loop, twoFrames, enter, exit, on, count
        var testDescription: String { "\(self)" }
    }

    @Test(arguments: Other.allCases)
    func aCloudIsAStillOfItsOwn(other: Other) throws {
        var layer = Self.cloudLayer(points: points(4))
        switch other {
        case .free: layer.free = true
        case .loop: layer.kind = .loop
        case .twoFrames: layer.frames = [GlyphFrame(first: 0, shades: 0, puts: 2), GlyphFrame(first: 2, shades: 0, puts: 2)]
        case .enter: layer.enter = "ground"
        case .exit: layer.exit = "ground"
        case .on: layer.on = "asking"
        case .count: layer.count = "agents"
        }
        let line = try refusal(Self.base(layers: [.layer(layer)]))
        #expect(line?.contains("stars") == true && line?.contains("a cloud") == true, "\(line ?? "")")
    }

    // MARK: A cloud's bytes are no cells

    @Test func aCloudsPointsAreNotCountedAsCells() throws {
        // Bytes that, read as cells, would name inks and marks the theme does not have.
        let many = (0...GlyphCaps.cellsAFrame).map { Self.point($0 % 30_000, 0x7fff - $0 % 5, -1 - $0 % 7, light: 255, size: 4) }
        let theme = Self.theme(points: many)
        let back = try read(theme)
        let without = Self.base(layers: [])
        func use(_ theme: GlyphTheme, _ name: String) -> Int? {
            GlyphCaps.use(of: theme, fileBytes: 0).first { $0.name == name }?.used
        }
        #expect(use(back, "cells a frame") == use(without, "cells a frame"))
        #expect(use(back, "cloud points") == many.count)
        #expect(use(back, "points in a cloud") == many.count)
    }

    @Test func aCloudsBytesAreNotReadAsCells() {
        // The first point's bytes, read as a cell, are a light that lays and feeds; the second's an emitting, tiled put.
        let light = Self.point(0, 0x0207, 0)
        let put = Self.point(0, 0, -16384)
        var plain = Self.theme(points: [light, put])
        let index = 2
        var traits = GlyphTraits(of: plain)
        #expect(traits.lights.isEmpty && !traits.anyLight && traits.rich.isEmpty && !traits.free)
        #expect(traits.clouds == [index] && !traits.emitters.contains(index))
        guard case .layer(var layer) = plain.stack[index], var cloud = layer.cloud else {
            Issue.record("the cloud layer is not at \(index)")
            return
        }
        cloud.emitters = 2
        layer.cloud = cloud
        layer.emit = Self.shining
        plain.stack[index] = .layer(layer)
        traits = GlyphTraits(of: plain)
        #expect(traits.emitters == [index] && traits.clouds == [index])
    }

    // MARK: A cloud in characters

    /// The theme's characters for the clouds in characters: three, their images blank, of the theme's cell.
    static func letters(_ theme: GlyphTheme) -> GlyphChars {
        GlyphChars(set: " .#", images: Data(count: GlyphChars.bytes(count: 3, cell: theme.canvas.cell)))
    }

    /// A ramp of the three characters within every bound.
    static let ramp = GlyphCloudChars(among: [0, 1, 2], gain: 1, dim: 0.4)

    /// The theme of `cloud` with the three characters, or without them.
    private static func lettered(_ cloud: GlyphCloud, chars: Bool = true) -> GlyphTheme {
        var theme = Self.theme(cloud, points: [Self.point(), Self.point(1), Self.point(2)])
        if chars { theme.chars = letters(theme) }
        return theme
    }

    struct CharBound: Sendable, CustomTestStringConvertible {
        var name: String, says: String, ramp: GlyphCloudChars, chars = true
        var testDescription: String { name }
    }

    static let charBounds: [CharBound] = {
        let gain = GlyphCaps.cloudCharGain, step = 0.01
        func with(_ change: (inout GlyphCloudChars) -> Void) -> GlyphCloudChars {
            var ramp = GlyphCloudTests.ramp
            change(&ramp)
            return ramp
        }
        return [
            CharBound(name: "in a theme without characters", says: "no chars", ramp: ramp, chars: false),
            CharBound(name: "among of none", says: "at least two", ramp: with { $0.among = [] }),
            CharBound(name: "among of one", says: "at least two", ramp: with { $0.among = [2] }),
            CharBound(name: "among with a repeat", says: "twice", ramp: with { $0.among = [0, 2, 0] }),
            CharBound(name: "among past the set", says: "character 3", ramp: with { $0.among = [0, 3] }),
            CharBound(name: "among below the set", says: "character -1", ramp: with { $0.among = [-1, 0] }),
            CharBound(name: "gain below", says: "gain", ramp: with { $0.gain = gain.lowerBound * 0.99 }),
            CharBound(name: "gain above", says: "gain", ramp: with { $0.gain = gain.upperBound + step }),
            CharBound(name: "dim below", says: "dim", ramp: with { $0.dim = -step }),
            CharBound(name: "dim above", says: "dim", ramp: with { $0.dim = 1 + step }),
        ]
    }()

    @Test(arguments: charBounds)
    func aCloudOfCharactersOutsideItsBoundsIsRefused(bound: CharBound) throws {
        // The ramp at its bounds is read.
        for good in [
            Self.ramp, GlyphCloudChars(among: [2, 0], gain: GlyphCaps.cloudCharGain.lowerBound, dim: 0),
            GlyphCloudChars(among: [0, 1, 2], gain: GlyphCaps.cloudCharGain.upperBound, dim: 1),
        ] {
            var cloud = Self.plain
            cloud.chars = good
            let theme = Self.lettered(cloud)
            #expect(try read(theme) == theme)
        }
        var cloud = Self.plain
        cloud.chars = bound.ramp
        let line = try refusal(Self.lettered(cloud, chars: bound.chars))
        #expect(line?.contains("stars") == true && line?.contains(bound.says) == true, "\(line ?? "")")
    }

    @Test func cloudsOfCharactersThatDifferAreRefused() throws {
        var first = Self.plain, second = Self.plain
        first.chars = Self.ramp
        second.chars = GlyphCloudChars(among: Self.ramp.among.reversed(), gain: Self.ramp.gain, dim: Self.ramp.dim)
        let points = [Self.point(), Self.point(1)]
        func theme(_ other: GlyphCloud) -> GlyphTheme {
            var theme = Self.base(layers: [
                .layer(Self.cloudLayer(first, points: points)), .layer(Self.cloudLayer(other, points: points, name: "moon")),
            ])
            theme.chars = Self.letters(theme)
            return theme
        }
        // Two clouds of one ramp are one picture, and a cloud of dots beside them is no part of it.
        #expect(try read(theme(first)) == theme(first))
        #expect(try read(theme(Self.plain)) == theme(Self.plain))
        let line = try refusal(theme(second))
        #expect(line?.contains("moon") == true && line?.contains("one picture") == true, "\(line ?? "")")
    }

    @Test func aCloudsCharactersAreKeptThroughTheFile() throws {
        // Two densities, the pair's cloud in characters: each density reads back as written, and the cloud is one of
        // the clouds in characters.
        let themes = GlyphDensityFileTests.pair().map { theme in
            var theme = theme
            theme.chars = Self.letters(theme)
            let i = theme.stack.count - 1
            if case .layer(var layer) = theme.stack[i] {
                layer.cloud?.chars = GlyphCloudChars(among: [0, 2, 1], gain: 2.5, dim: 0.25)
                theme.stack[i] = .layer(layer)
            }
            return theme
        }
        let file = try GlyphDensityFileTests.write(themes)
        for theme in themes {
            let back = try GlyphFile.read(file, density: theme.density)
            #expect(back == theme, "at \(theme.density)")
            let traits = GlyphTraits(of: back)
            #expect(traits.charClouds == [back.stack.count - 1] && traits.clouds == traits.charClouds)
        }
        // A theme whose cloud has none writes what it wrote before, and its cloud's head says nothing of characters.
        let plain = GlyphDensityFileTests.pair(densities: [1])[0]
        let before = try Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("one-density.scene.bin"))
        let written = try GlyphFile.write(plain)
        #expect(written == before)
        let cloud = GlyphDensityFileTests.Parts(written).head["stack"].flatMap { ($0 as? [[String: Any]])?.last?["cloud"] }
        #expect((cloud as? [String: Any])?["chars"] == nil && cloud != nil)
        #expect(GlyphTraits(of: plain).charClouds.isEmpty)
    }
}
