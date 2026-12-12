import CryptoKit
import Foundation
import ImageIO
import SceneEngine
import Testing
import UniformTypeIdentifiers
@testable import ThemeKit

/// The pond as it draws today in every frame without rain: the level pass changes the engine under it, and none of
/// these frames may change by a pixel. The digests in `Fixtures/glyphs/pond-frames.json` were written before any
/// engine change, on the machine the file names; a GPU may round differently, so on a machine the file names as
/// another the test does not run, rather than fail on rounding. A fixture that cannot be read, or names no machine,
/// fails the test. The digests are of the engine before the pass, so they are not written again from a later one.
@Suite(.serialized) struct PondUnchangedTests {
    /// False only when the fixture reads and names a machine other than this one.
    static var onTheFixturesMachine: Bool {
        guard let data = try? Data(contentsOf: fixture),
            let held = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let was = held["machine"] as? String
        else { return true }
        return ProcessInfo.processInfo.environment["COZYDEV_WRITE_POND_FRAMES"] == "1" || was == machine
    }

    typealias Frame = (name: String, at: String, weather: String, signals: String, seconds: Double, still: Bool, textRight: Double?)

    static let frames: [Frame] = [
        ("day", GlyphCheck.day, "0,10,3,0", "", 2, false, 720),
        ("overcast", GlyphCheck.day, "3,10,3,100", "", 1, false, 720),
        ("golden", "2026-10-26T15:00", "0,10,3,0", "", 5, false, 720),
        ("night", GlyphCheck.night, "0,10,3,0", "", 7, false, 720),
        ("asking-still", GlyphCheck.night, "0,10,3,0", "asking", 0, true, 720),
        ("urgent", GlyphCheck.night, "0,10,3,0", "urgent", 3.5, false, 720),
        ("no-text", GlyphCheck.night, "0,10,3,0", "", 4, false, nil),
    ]

    static let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/glyphs/pond-frames.json")

    /// The SHA-256 of an image's pixels, in hex.
    static func digest(_ image: RGBAImage) -> String {
        SHA256.hash(data: Data(image.pixels)).map { String(format: "%02x", $0) }.joined()
    }

    static var machine: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var bytes = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &bytes, &size, nil, 0)
        return String(cString: bytes)
    }

    static func draw(_ frame: Frame, renderer: SceneRenderer) throws -> RGBAImage {
        let options = try GlyphCheck.options(
            at: frame.at, weather: frame.weather, signals: frame.signals, seconds: frame.seconds, still: frame.still,
            textRight: frame.textRight)
        return try GlyphShot.shot(theme: PondTests.baked, options: options, signalsAt: 0, renderer: renderer).image
    }

    static func png(_ image: RGBAImage, name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pond-\(name).png")
        guard let provider = CGDataProvider(data: Data(image.pixels) as CFData),
            let cg = CGImage(
                width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent),
            let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(out, cg, nil)
        return CGImageDestinationFinalize(out) ? url : nil
    }

    @Test(.enabled(if: onTheFixturesMachine, "the frames were drawn on another GPU"))
    func thePondWithoutRainDrawsAsItDidBeforeTheLevelPass() throws {
        let drawn = try Shot.withRenderer { renderer in
            try Self.frames.map { ($0.name, try Self.draw($0, renderer: renderer)) }
        }
        if ProcessInfo.processInfo.environment["COZYDEV_WRITE_POND_FRAMES"] == "1" {
            let json: [String: Any] = [
                "machine": Self.machine, "frames": Dictionary(uniqueKeysWithValues: drawn.map { ($0.0, Self.digest($0.1)) }),
            ]
            try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]).write(to: Self.fixture)
            Issue.record("written; run again")
            return
        }
        let held = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.fixture)) as! [String: Any]
        let digests = held["frames"] as! [String: String]
        let was = try #require(held["machine"] as? String, "the fixture names no machine")
        for (name, image) in drawn {
            let digest = Self.digest(image)
            if digest != digests[name] {
                let path = Self.png(image, name: name)?.path ?? "(no png)"
                Issue.record("\(name) differs: fixture from \(was), this machine \(Self.machine); frame written to \(path)")
            }
        }
    }
}
