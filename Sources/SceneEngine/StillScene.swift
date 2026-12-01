import CoreGraphics
import Foundation
import CozyCore

/// One picture of a theme at a moment, and what the text over it needs: the theme's own rim at that sun and how much
/// of each part of the day the moment is, so the shadow's slider needs no new picture (`rim(with:)`).
public struct SceneStill {
    /// A pixel a scene pixel, sRGB, premultiplied as the layers hold it, over transparency: whoever shows it lays it
    /// over the window's ink, as the window's scene is laid.
    public let image: CGImage
    public let themeRim: Double
    public let weights: DayWeights

    /// The rim of the text over the picture with the look's shadow for the moment's parts added, held at 1, as the
    /// windows' rim is (`DocScene.textRim(at:)`).
    public func rim(with tune: SceneTune) -> Double {
        min(1, themeRim + max(tune.shadow(at: weights), 0))
    }
}

/// A scene of its own made from the doc in use, drawn once a picture at the moment it is given: the place, clear
/// weather fresh at the date, no Kp, no ISS and no event, its lights settled. The windows' scene, its date and its
/// views are not touched; the GPU's device and pipelines are the engine's renderer's. It is drawn only when asked, on
/// the main thread, and holds its layers' textures only while a picture is drawn.
///
/// The man is left out of the picture (the Look's ruling on whether the man stands in it): a director of its own would stand
/// him where no window has him. The `layers:` given to the render is the one argument that would bring him in.
public final class StillScene {
    /// The clear sky every still is drawn under.
    static let clear = Weather(temperature: 15, code: 0, cloudCover: 0, wind: 3)

    private let scene: DocScene
    private let renderer: SceneRenderer
    /// The world the next picture is drawn in, which the scene asks once a tick.
    private var inputs = WorldInputs()
    private var date = Date()
    /// Every layer but the man's.
    private let layers: [Int]

    init(doc: SceneDoc, renderer: SceneRenderer) throws {
        self.renderer = renderer
        // Weak, so the scene's world does not hold the still that holds the scene.
        weak var box: StillScene?
        let scene = DocScene(
            doc: doc, world: { box?.inputs ?? WorldInputs() }, pinnedDate: { box?.date ?? Date() })
        scene.lightsSettled = true
        // The theme's calm: no event of the date (the sky's and the theme's, the calendar's days, a rainbow, a comet,
        // the ISS), which a preview pinned to that date would otherwise show every time.
        scene.adjustWorld = { world in
            world.events = []
            world.skyDays = []
            world.rainbow = false
            world.comet = nil
            world.iss = nil
        }
        try scene.prepare(renderer)
        self.scene = scene
        layers = scene.layers.indices.filter { !scene.layers[$0].isMan }
        box = self
    }

    /// The theme at the date seen from the place, the look's tune applied, `width` × `height` scene pixels with the
    /// text's right edge at `textRight` points; nil when no picture could be made of what the GPU gave back.
    public func picture(
        width: Int, height: Int, date: Date, place: Place, tune: SceneTune, textRight: Double
    ) -> SceneStill? {
        var inputs = WorldInputs()
        inputs.place = place
        inputs.weather = Self.clear
        inputs.weatherAt = date
        self.inputs = inputs
        self.date = date
        scene.tune = tune
        scene.worldChanged()
        let frame = SceneFrame(
            width: width, height: height, time: 0, date: date, still: true, light: false, view: 1,
            textRight: textRight)
        let drawn = OffscreenRender.render(
            scene, renderer: renderer, width: width, height: height, frame: { _ in frame }, layers: layers)
        guard let moment = scene.drawnMoment, let image = Self.image(drawn) else { return nil }
        return SceneStill(image: image, themeRim: moment.themeRim, weights: moment.weights)
    }

    /// The read-back pixels as an sRGB picture, alpha premultiplied and last.
    static func image(_ drawn: RGBAImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let provider = CGDataProvider(data: Data(drawn.pixels) as CFData)
        else { return nil }
        return CGImage(
            width: drawn.width, height: drawn.height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: drawn.width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
