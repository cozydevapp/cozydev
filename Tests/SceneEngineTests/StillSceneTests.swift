import Testing
import Foundation
import CoreGraphics
@testable import CozyCore
@testable import SceneEngine

/// The Look pane's still: one picture of the theme in use at a moment of its own, drawn by a scene of its own, which
/// leaves the windows' scene, its date and its man where they were.
@MainActor @Suite struct StillSceneTests {
    /// The sky's small doc, read through the reader as a scene file is.
    static var doc: SceneDoc {
        get throws { try SceneDocReader.read(try JSONEncoder().encode(SkyShaderTests.doc())).get() }
    }

    /// A day in April, when Stockholm has a full day and a full night: about its solar noon and midnight.
    static let noon = ISO8601DateFormatter().date(from: "2026-04-15T13:10:00+02:00")!
    static let midnight = ISO8601DateFormatter().date(from: "2026-04-16T01:10:00+02:00")!

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// An engine on the doc, its scene pinned at noon.
    func engine(doc: SceneDoc) throws -> SceneEngine {
        try engine(content: DocScene(doc: doc, world: { WorldInputs() }, pinnedDate: { Self.noon }))
    }

    func engine(content: SceneContent) throws -> SceneEngine {
        try SceneEngine(renderer: renderer, content: content, system: SystemMotionState())
    }

    /// The content drawn offscreen as a window would draw it at the date, every layer.
    func picture(of content: SceneContent, at date: Date) -> RGBAImage {
        OffscreenRender.render(
            content, renderer: renderer, width: 240, height: 150,
            frame: { _ in SceneFrame(width: 240, height: 150, time: 10, date: date, still: true, light: false, view: 1) })
    }

    /// The mean of the picture's own values, weighed for luminance, 0...1.
    func meanLuminance(_ image: CGImage) -> Double {
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let context = CGContext(
            data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var sum = 0.0
        for i in 0..<(w * h) {
            sum += 0.2126 * Double(bytes[4 * i]) + 0.7152 * Double(bytes[4 * i + 1]) + 0.0722 * Double(bytes[4 * i + 2])
        }
        return sum / Double(w * h) / 255
    }

    @Test func aStillIsOfItsOwnMomentAndLeavesTheScenesAlone() throws {
        let engine = try engine(doc: Self.doc)                         // pinned at noon
        let before = picture(of: engine.content, at: Self.noon)        // the windows' own scene, drawn offscreen
        let still = try #require(engine.stillScene())
        let night = try #require(still.picture(width: 240, height: 150, date: Self.midnight, place: Astro.stockholm, tune: SceneTune(), textRight: 240))
        let day = try #require(still.picture(width: 240, height: 150, date: Self.noon, place: Astro.stockholm, tune: SceneTune(), textRight: 240))
        #expect(meanLuminance(night.image) < meanLuminance(day.image))
        #expect(night.weights.night > 0.9 && day.weights.day > 0.9)
        #expect(picture(of: engine.content, at: Self.noon) == before && engine.sceneDate == nil)   // the windows' scene was not moved
    }

    @Test func theStillsRimIsTheThemesWithThePartsShadow() throws {
        let still = try #require(try engine(doc: Self.doc).stillScene())
        let night = try #require(still.picture(width: 240, height: 150, date: Self.midnight, place: Astro.stockholm, tune: SceneTune(), textRight: 240))
        #expect(abs(night.rim(with: SceneTune(shadow: [.night: 0.4])) - min(1, night.themeRim + 0.4 * night.weights.night)) < 1e-12)
        #expect(night.rim(with: SceneTune(shadow: [.day: 1])) == night.themeRim)
    }

    @Test func aDimmerSkyIsInThePicture() throws {
        let still = try #require(try engine(doc: Self.doc).stillScene())
        let plain = try #require(still.picture(width: 240, height: 150, date: Self.noon, place: Astro.stockholm, tune: SceneTune(), textRight: 240))
        let dim = try #require(still.picture(width: 240, height: 150, date: Self.noon, place: Astro.stockholm, tune: SceneTune(skyDim: [.day: 0.5]), textRight: 240))
        #expect(meanLuminance(dim.image) < meanLuminance(plain.image))
    }

    /// The events' small doc, with a balloon the theme keeps up all the time when `balloon` says so. It is used as
    /// given, past the reader, which would refuse events up more than 8 % of the time.
    static func eventsDoc(balloon: Bool) -> SceneDoc {
        var doc = EventShaderTests.doc()
        if balloon {
            doc.schedules = [SlotSchedule(
                kind: "balloon", salt: 99, slotSeconds: 3600, chance: 1, seconds: 3600, when: EventCondition())]
        }
        return doc
    }

    @Test func aStillShowsNoEventThoughItsMomentHasOne() throws {
        func noon(_ doc: SceneDoc) throws -> SceneStill {
            let still = try #require(try engine(doc: doc).stillScene())
            return try #require(still.picture(width: 480, height: 300, date: Self.noon, place: Astro.stockholm, tune: SceneTune(), textRight: 0))
        }
        let calm = try noon(Self.eventsDoc(balloon: false))
        let balloon = try noon(Self.eventsDoc(balloon: true))
        #expect(Self.pixels(balloon.image) == Self.pixels(calm.image))
    }

    /// The picture's own bytes, for comparing two stills.
    static func pixels(_ image: CGImage) -> Data? { image.dataProvider?.data as Data? }

    @Test func plainInkHasNoStill() throws {
        #expect(try engine(content: InkContent()).stillScene() == nil)
    }
}
