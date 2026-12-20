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

    /// R1: a cloud turns and tilts about its own pivot, else about its turn motion's at height 0, else about the origin,
    /// and a pivot past the reach or not finite is held where the engine can draw it.
    @Test func aCloudsPivotIsItsOwnElseItsTurnsElseTheOrigin() {
        var cloud = Self.plain
        #expect(cloud.heldPivot == SIMD3(0, 0, 0))
        cloud.camera.motion = .turn(ticks: GlyphCaps.turnTicks.lowerBound, pivot: [4, -5], reverse: false)
        #expect(cloud.heldPivot == SIMD3(4, 0, -5))
        cloud.pivot = [4, 7, -5]
        #expect(cloud.heldPivot == SIMD3(4, 7, -5))
        cloud.pivot = [GlyphCaps.cloudReach * 2, -.infinity, .nan]
        #expect(cloud.heldPivot == SIMD3(GlyphCaps.cloudReach, 0, 0))
    }

    /// R3: an angle is drawn at its step of a sixteenth of a degree, the same step for the same direction however many
    /// turns or which way round it is written.
    @Test func anAngleFoldsIntoOneTurnOfSteps() {
        #expect(GlyphAngle.step(180) == GlyphAngle.step(-180))
        #expect(GlyphAngle.step(540) == GlyphAngle.step(180))
        #expect(GlyphAngle.step(0.03) == 0)
        #expect(GlyphAngle.step(0.04) == 1)
        #expect(GlyphAngle.step(-0.04) == 5759)
    }

    /// R3: a value that is not finite stands at the step of no turn, and one too large for a whole number of steps is
    /// folded before it is rounded, so neither traps.
    @Test func aNumberThatIsNoAngleTrapsNowhere() {
        #expect(GlyphAngle.step(.nan) == 0)
        #expect(GlyphAngle.step(.infinity) == 0)
        #expect(GlyphAngle.step(-.infinity) == 0)
        for huge in [1e300, -1e300, 1e20, -1e20] { #expect((0..<5760).contains(GlyphAngle.step(huge)), "\(huge)") }
        let far = GlyphAngle.step(360_000_000.03), near = GlyphAngle.step(0.03)
        #expect(abs(far - near) <= 1 || abs(far - near) == 5759, "\(far) against \(near)")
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

    // MARK: Points gathered into characters are counted apart (R9)

    /// `count` copies of `point` as a cloud's records, appended as bytes by doubling, not one point at a time.
    static func records(_ point: GlyphCloudPoint, count: Int) -> Data {
        var data = Data()
        point.append(to: &data)
        while data.count < count * GlyphCloudPoint.bytes { data.append(data) }
        return data.prefix(count * GlyphCloudPoint.bytes)
    }

    /// A cloud in characters of `count` copies of `point`, each naming material 0, its first `emitters` shining.
    static func lettered(
        _ count: Int, of point: GlyphCloudPoint = GlyphCloudTests.point(size: 1), emitters: Int = 0, emit: GlyphEmit? = nil,
        name: String = "letters"
    ) -> GlyphEntry {
        var cloud = plain
        cloud.chars = true
        cloud.emitters = emitters
        return .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: count)],
            cells: records(point, count: count), emit: emit, cloud: cloud))
    }

    /// A cloud of dots of `count` points of size 1.
    static func dotted(_ count: Int, name: String) -> GlyphEntry {
        .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: count)],
            cells: records(point(size: 1), count: count), cloud: plain))
    }

    /// `base` of `layers` with `GlyphMaterialTests`' characters and materials.
    static func letteredTheme(_ layers: [GlyphEntry], glow: GlyphGlow? = nil) -> GlyphTheme {
        var theme = base(layers: layers, glow: glow)
        theme.chars = GlyphMaterialTests.letters(theme)
        theme.materials = GlyphMaterialTests.materials
        return theme
    }

    @Test func aThemeOverTheCapOnPointsInCharactersIsRefused() throws {
        func layers(_ far: Int) -> [GlyphEntry] {
            [Self.lettered(far, name: "far"), Self.lettered(1, name: "near")]
        }
        let line = try refusal(Self.letteredTheme(layers(GlyphCaps.charCloudPoints)))
        #expect(line?.contains("in characters") == true, "\(line ?? "")")
        let theme = Self.letteredTheme(layers(GlyphCaps.charCloudPoints - 1))
        #expect(try read(theme) == theme)
    }

    @Test func pointsInCharactersAndInDotsAreCountedApart() throws {
        let theme = Self.letteredTheme([
            Self.dotted(GlyphCaps.cloudPoints, name: "far"),
            Self.dotted(GlyphCaps.cloudPointsATheme - GlyphCaps.cloudPoints, name: "near"),
            Self.lettered(GlyphCaps.cloudPoints + 1),
        ])
        let back = try read(theme)
        #expect(back == theme)
        let use = GlyphCaps.use(of: back, fileBytes: 0)
        func used(_ name: String) -> Int? { use.first { $0.name == name }?.used }
        #expect(used("cloud points") == GlyphCaps.cloudPointsATheme)
        #expect(used("points in a cloud") == GlyphCaps.cloudPoints)
        #expect(used("points gathered") == GlyphCaps.cloudPoints + 1)
    }

    @Test func aGatheredPointThatDoesNotShineCountsNothingTowardTheArea() throws {
        let one = Self.point(size: 255)
        let n = Int(GlyphCaps.cloudArea / one.area) + 1
        let theme = Self.letteredTheme([Self.lettered(n, of: one)])
        #expect(try read(theme) == theme)
    }

    @Test func shiningPointsInCharactersCountNineTimesTowardTheArea() throws {
        let one = Self.point(size: 255)
        let m = Int(GlyphCaps.cloudArea / (9 * one.area)) + 1
        let over = Self.letteredTheme([Self.lettered(m, of: one, emitters: m, emit: Self.shining)], glow: Self.glow)
        let line = try refusal(over)
        #expect(line?.contains("area") == true, "\(line ?? "")")
        let fits = Self.letteredTheme(
            [Self.lettered(m, of: one, emitters: m - 1, emit: Self.shining)], glow: Self.glow)
        #expect(try read(fits) == fits)
    }

    @Test func aCloudInCharactersShinesWithAtMostACloudOfDotsPoints() throws {
        let count = GlyphCaps.cloudPoints + 1
        let over = Self.letteredTheme([Self.lettered(count, emitters: count, emit: Self.shining)], glow: Self.glow)
        let line = try refusal(over)
        #expect(line?.contains("shining") == true, "\(line ?? "")")
        let fits = Self.letteredTheme(
            [Self.lettered(count, emitters: GlyphCaps.cloudPoints, emit: Self.shining)], glow: Self.glow)
        #expect(try read(fits) == fits)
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
        // Bit 13 of the third word is a material's, which a point of a cloud of dots has none of; bit 18 is the
        // normal's first, which a flat point has none of.
        let spare = patched([Self.point(), Self.point()]) { $0[12 + 9] |= 0x20 }
        let line = try refusal(spare)
        #expect(line?.contains("stars") == true && line?.contains("dots") == true, "\(line ?? "")")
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

    // MARK: Sixty-four surfaces (R9)

    @Test func aPointOfTheFirstThirtyTwoIsWrittenAsBefore() {
        // The twelve bytes main writes for this point: a file of today's materials and surfaces is written as before.
        var data = Data()
        GlyphCloudPoint(x: 1, y: -2, z: 3, light: 200, size: 12, ink: 5, normal: 0x1234, material: 31).append(to: &data)
        #expect(Array(data) == [0x01, 0x00, 0xfe, 0xff, 0x03, 0x00, 0xc8, 0x0c, 0x05, 0xe0, 0xd3, 0x48])
    }

    @Test func aPointInToneNamesItsSixtyFourthSurface() {
        let point = GlyphCloudPoint(x: 1, y: -2, z: 3, light: 200, size: 8, ink: 0, normal: 0x1234, material: 63)
        var data = Data()
        point.append(to: &data)
        let back = GlyphCloudPoint(record: data, inTone: true)
        #expect(back == point, "\(back)")
        // Read as a point of another kind, the sixth bit is its ink's highest.
        let other = GlyphCloudPoint(record: data, inTone: false)
        #expect(other.material == 31 && other.ink == 2048, "\(other)")
    }

    @Test func aCloudInCharactersKeepsThirtyTwoMaterials() throws {
        // A point that names material 32 stands, in characters, as material 0 in an ink of 2 048, which no theme has.
        let named = GlyphCloudPoint(x: 0, y: 0, z: 0, light: 200, size: 8, ink: 0, material: 32)
        let theme = Self.letteredTheme([Self.lettered(1, of: named)])
        let line = try refusal(theme)
        #expect(line?.contains("ink 2048") == true, "\(line ?? "read")")
    }
}
