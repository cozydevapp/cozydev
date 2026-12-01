import CoreGraphics
import CozyCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ThemeKit

/// `AppFrames`: the app's captured frames composed into the pictures it showed, from folders the tests write as the
/// app writes them: 8 × 6 scene pictures, a figure's picture clear around him, and a row each.
@Suite struct AppFramesTests {
    static let red = SIMD3<Double>(255, 0, 0), green = SIMD3<Double>(0, 255, 0)

    /// A fresh state folder, owned by the test.
    static func stateFolder() throws -> URL {
        let state = FileManager.default.temporaryDirectory.appendingPathComponent("appframes-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        return state
    }

    /// A PNG of `width` × `height` filled with an opaque colour, the pixels in `clear` transparent.
    static func png(_ url: URL, width: Int, height: Int, colour: SIMD3<Double>, clear: [(Int, Int)] = []) throws {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width where !clear.contains(where: { $0 == (x, y) }) {
                let i = 4 * (y * width + x)
                (bytes[i], bytes[i + 1], bytes[i + 2], bytes[i + 3]) = (UInt8(colour.x), UInt8(colour.y), UInt8(colour.z), 255)
            }
        }
        let image = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: false,
            intent: .defaultIntent)!
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    /// A row as the app writes it: `scene` names the frame's scene picture, `figures` each overlay's picture and rect.
    static func row(_ index: Int, scene: Bool, figures: [(picture: Bool, rect: [Int]?)], note: String? = nil) -> CapturedFrame {
        CapturedFrame(
            index: index, seconds: 10 + Double(index) / 24, tick: 240 + index, day: Date(timeIntervalSince1970: 0),
            motion: "full", looked: [], redrawn: [], scene: scene ? "scene-\(index).png" : nil,
            figures: figures.enumerated().map { overlay, figure in
                CapturedFrame.Figure(overlay: overlay, picture: figure.picture ? "figure-\(index)-\(overlay).png" : nil, rect: figure.rect)
            },
            width: 8, height: 6, presented: 1, note: note)
    }

    /// A capture's folder in `state`: the rows, a red scene for each row that has one, a 2 × 2 green figure clear at
    /// its top left for each figure picture, and `done` when `done`.
    @discardableResult static func writeRows(
        in state: URL, rows: [CapturedFrame] = [], done: Bool = true
    ) throws -> URL {
        let folder = state.appendingPathComponent("frames").appendingPathComponent(UUID().uuidString.prefix(6).lowercased())
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for row in rows {
            if let scene = row.scene { try png(folder.appendingPathComponent(scene), width: 8, height: 6, colour: red) }
            for figure in row.figures {
                if let name = figure.picture {
                    try png(folder.appendingPathComponent(name), width: 2, height: 2, colour: green, clear: [(0, 0)])
                }
            }
        }
        let lines = try rows.map { try $0.line() }.joined(separator: "\n") + (rows.isEmpty ? "" : "\n")
        try Data(lines.utf8).write(to: folder.appendingPathComponent("rows.jsonl"))
        if done { try Data().write(to: folder.appendingPathComponent("done")) }
        return folder
    }

    @Test func aFrameWhereOnlyHeMovedKeepsTheSceneItLastHad() throws {
        let state = try Self.stateFolder()
        defer { try? FileManager.default.removeItem(at: state) }
        let folder = try Self.writeRows(in: state, rows: [
            Self.row(0, scene: true, figures: [(true, [1, 1, 2, 2])], note: CapturedFrame.drawnAtOnce),
            Self.row(1, scene: false, figures: [(true, [4, 2, 2, 2])]),
        ])
        let frames = try AppFrames.read(folder, stateFolder: state)
        #expect(frames[0].picture[2, 2] == Self.green && frames[0].picture[1, 1] == Self.red)
        // Drawn over the scene it last had, not over the frame before, so where he stood is the scene again.
        #expect(frames[1].picture[5, 3] == Self.green && frames[1].picture[4, 2] == Self.red && frames[1].picture[2, 2] == Self.red)
        #expect(frames[1].new == ["figure 0"])
    }

    @Test func aHiddenFigureIsLeftOutOfThePicture() throws {
        let state = try Self.stateFolder()
        defer { try? FileManager.default.removeItem(at: state) }
        let folder = try Self.writeRows(in: state, rows: [
            Self.row(0, scene: true, figures: [(true, [1, 1, 2, 2])]),
            Self.row(1, scene: false, figures: [(false, nil)]),
        ])
        let frames = try AppFrames.read(folder, stateFolder: state)
        #expect(frames[1].picture == Raster(width: 8, height: 6, fill: Self.red))
        #expect(frames[1].new.isEmpty)
    }

    @Test func aFolderOutsideTheAppsStateIsNotRead() throws {
        let state = try Self.stateFolder(), other = try Self.stateFolder()
        defer {
            try? FileManager.default.removeItem(at: state)
            try? FileManager.default.removeItem(at: other)
        }
        let elsewhere = try Self.writeRows(in: other, rows: [Self.row(0, scene: true, figures: [])])
        #expect(throws: (any Error).self) { try AppFrames.read(elsewhere, stateFolder: state) }
        // A path that names the state folder but leads out of it.
        let climbing = state.appendingPathComponent("frames/../../\(other.lastPathComponent)/frames/\(elsewhere.lastPathComponent)")
        #expect(throws: (any Error).self) { try AppFrames.read(climbing, stateFolder: state) }
        let unfinished = try Self.writeRows(in: state, rows: [Self.row(0, scene: true, figures: [])], done: false)
        let error = #expect(throws: (any Error).self) { try AppFrames.read(unfinished, stateFolder: state) }
        #expect("\(error!)".contains(unfinished.lastPathComponent))
    }

    /// A row's picture name is the app's to write, and one that leads out of the capture's folder is not read.
    @Test func aPictureNamedOutOfTheFolderIsNotRead() throws {
        let state = try Self.stateFolder()
        defer { try? FileManager.default.removeItem(at: state) }
        var row = Self.row(0, scene: true, figures: [])
        row.scene = "../scene-0.png"
        let folder = try Self.writeRows(in: state, rows: [Self.row(0, scene: true, figures: [])])
        try Self.png(folder.deletingLastPathComponent().appendingPathComponent("scene-0.png"), width: 8, height: 6, colour: Self.red)
        try Data((try row.line() + "\n").utf8).write(to: folder.appendingPathComponent("rows.jsonl"))
        #expect(throws: (any Error).self) { try AppFrames.read(folder, stateFolder: state) }
    }

    /// A frame drawn in the second half of a tick has its row's tick rounded up, while its director stood at the
    /// tick before: the 48 frames across tea-break's door were compared a tick late, 35 of them out of tolerance.
    @Test func aFrameIsComparedAtTheTickItsDirectorStoodAt() {
        var row = Self.row(0, scene: true, figures: [])
        (row.seconds, row.tick) = ((219 - 0.48) / 24, 219)
        #expect(AppFrames.directorTick(row) == 218)
        (row.seconds, row.tick) = ((219 + 0.274) / 24, 219)
        #expect(AppFrames.directorTick(row) == 219)
        (row.seconds, row.tick) = (219.0 / 24, 219)
        #expect(AppFrames.directorTick(row) == 219)
    }

    @Test func aShotTakesTheFirstFrameWithSomethingNew() throws {
        let state = try Self.stateFolder()
        defer { try? FileManager.default.removeItem(at: state) }
        let folder = try Self.writeRows(in: state, rows: [
            Self.row(0, scene: true, figures: [(true, [1, 1, 2, 2])], note: CapturedFrame.drawnAtOnce),
            Self.row(1, scene: false, figures: [(false, [1, 1, 2, 2])]),
            Self.row(2, scene: true, figures: [(false, [1, 1, 2, 2])]),
        ])
        let frames = try AppFrames.read(folder, stateFolder: state)
        #expect(frames.map(\.new) == [["scene", "figure 0"], [], ["scene"]])
        #expect(AppFrames.shot(frames)?.row.index == 0)
        #expect(AppFrames.shot(Array(frames[1...]))?.row.index == 2)
        #expect(AppFrames.shot([frames[1]])?.row.index == 1)
        #expect(AppFrames.shot([]) == nil)
    }
}
