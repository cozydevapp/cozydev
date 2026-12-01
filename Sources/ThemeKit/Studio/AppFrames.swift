import CoreGraphics
import CozyCore
import Foundation
import ImageIO

/// One frame the app kept, composed into the picture it showed: its row, the scene with the figures over it, and
/// what was drawn new in it.
public struct AppFrame: Equatable {
    public var row: CapturedFrame
    /// The scene's pixels as the frame showed them, without the terminal's text or what Core Animation draws.
    public var picture: Raster
    /// "scene", "figure 0", …: the pictures this frame drew; empty when it drew nothing new.
    public var new: [String]
}

/// The app's captured frames (`frames` on the remote, `FrameCapture` in the app) read back and composed.
public enum AppFrames {
    /// Each frame composed: the latest scene picture, with each overlay's latest picture drawn source-over at its
    /// row's rect, hidden ones left out. Throws when `folder` is not inside `stateFolder`, or it has neither `done` nor
    /// `stopped`. A frame before the capture's first scene picture, or with a figure shown whose picture the capture
    /// has not yet had, cannot be composed whole and is left out.
    public static func read(_ folder: URL, stateFolder: URL) throws -> [AppFrame] {
        let name = Printable.name(folder.lastPathComponent)
        let inside = try Self.inside(folder, stateFolder: stateFolder)
        guard ended(inside) else {
            throw StudioError("the capture \(name) has not ended: it has neither done nor stopped")
        }
        let text: String
        do {
            text = try String(contentsOf: inside.appendingPathComponent("rows.jsonl"), encoding: .utf8)
        } catch {
            throw StudioError("the capture \(name) has no rows.jsonl that reads")
        }

        /// A picture the row names, read only when it is a plain file name in the capture's folder.
        func url(_ picture: String) throws -> URL {
            guard !picture.isEmpty, !picture.contains("/"), !picture.hasPrefix("."), picture.hasSuffix(".png") else {
                throw StudioError("the capture \(name) names a picture \(Printable.quoted(picture)) outside its folder")
            }
            return inside.appendingPathComponent(picture)
        }

        var scene: Raster?
        var figures: [Int: Figure] = [:]
        var frames: [AppFrame] = []
        for line in text.split(separator: "\n") where !line.isEmpty {
            let row: CapturedFrame
            do {
                row = try CapturedFrame.read(String(line))
            } catch {
                throw StudioError("a row of the capture \(name) does not read: \(Printable.quoted("\(error)"))")
            }
            var new: [String] = []
            if let picture = row.scene {
                scene = try Raster.load(try url(picture))
                new.append("scene")
            }
            for figure in row.figures {
                guard let picture = figure.picture else { continue }
                figures[figure.overlay] = try Figure(try url(picture))
                new.append("figure \(figure.overlay)")
            }
            guard var picture = scene else { continue }
            var whole = true
            for figure in row.figures {
                guard let rect = figure.rect else { continue }
                guard let drawn = figures[figure.overlay], rect.count == 4 else {
                    whole = false
                    break
                }
                guard (drawn.width, drawn.height) == (rect[2], rect[3]) else {
                    throw StudioError(
                        "the capture \(name)'s figure \(figure.overlay) in frame \(row.index) is \(drawn.width) × "
                            + "\(drawn.height) px, and its rect \(rect[2]) × \(rect[3])")
                }
                drawn.draw(over: &picture, x: rect[0], y: rect[1])
            }
            if whole { frames.append(AppFrame(row: row, picture: picture, new: new)) }
        }
        return frames
    }

    /// The frame a shot uses: the first whose `new` is not empty, else the first.
    public static func shot(_ frames: [AppFrame]) -> AppFrame? {
        frames.first { !$0.new.isEmpty } ?? frames.first
    }

    /// The tick the app's director stood at in a frame: its seconds × 24 rounded down, as the walker steps
    /// (`Walker.step(to:)`). The row's own `tick` is them rounded, a tick later for a frame drawn in the second half
    /// of one.
    public static func directorTick(_ row: CapturedFrame) -> Int {
        Int((row.seconds * StudioRun.perSecond + 1e-9).rounded(.down))
    }

    /// What every picture of the app's lacks, said wherever one is shown.
    public static let lacks =
        "the app's picture has neither the terminal's text nor what Core Animation draws (fireflies, the tab's glow, the caption)"

    /// A frame as one line: "tick 312, 13.0 s, full, redrawn sea clouds, figure 0 moved". `layers` names the scene's
    /// layers by index, when the scene file is known; `before` is the frame before it in the capture.
    public static func line(_ frame: AppFrame, before: AppFrame?, layers: [String]?) -> String {
        let row = frame.row
        var parts = ["tick \(row.tick)", "\(String(format: "%.1f", row.seconds)) s", Printable.name(row.motion)]
        if !row.redrawn.isEmpty {
            let names = row.redrawn.map { i in
                layers.flatMap { $0.indices.contains(i) ? Printable.name($0[i]) : nil } ?? "layer \(i)"
            }
            parts.append("redrawn " + names.joined(separator: " "))
        }
        for figure in row.figures {
            let was = before?.row.figures.first { $0.overlay == figure.overlay }?.rect
            if figure.picture != nil {
                parts.append("figure \(figure.overlay) " + (figure.rect == nil ? "drawn, hidden" : was == figure.rect ? "drawn" : "moved"))
            } else if before != nil, was != figure.rect {
                parts.append("figure \(figure.overlay) " + (figure.rect == nil ? "hidden" : "moved"))
            }
        }
        if frame.new.isEmpty { parts.append("nothing new") }
        if row.presented == 0 { parts.append("dropped (presented 0)") }
        if let note = row.note { parts.append(Printable.name(note)) }
        return parts.joined(separator: ", ")
    }

    /// A figure's picture: premultiplied sRGB with its alpha, four bytes a pixel, the top row first.
    struct Figure {
        var width: Int, height: Int
        var rgba: [UInt8]

        init(_ url: URL) throws {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else { throw StudioError("\(Printable.name(url.lastPathComponent)) is not a picture that reads") }
            (width, height) = (image.width, image.height)
            rgba = [UInt8](repeating: 0, count: width * height * 4)
            let drawn = rgba.withUnsafeMutableBytes { bytes -> Bool in
                guard let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard drawn else { throw StudioError("\(Printable.name(url.lastPathComponent)) could not be drawn") }
        }

        /// Drawn source-over onto `raster` with its top left at `x`, `y`, clipped to it: the compositor's blend.
        func draw(over raster: inout Raster, x: Int, y: Int) {
            for row in 0..<height {
                let ty = y + row
                guard ty >= 0, ty < raster.height else { continue }
                for column in 0..<width {
                    let tx = x + column
                    guard tx >= 0, tx < raster.width else { continue }
                    let s = 4 * (row * width + column)
                    let a = Int(rgba[s + 3])
                    guard a > 0 else { continue }
                    let d = 3 * (ty * raster.width + tx)
                    for c in 0..<3 {
                        raster.rgb[d + c] = UInt8(min(255, Int(rgba[s + c]) + (Int(raster.rgb[d + c]) * (255 - a) + 127) / 255))
                    }
                }
            }
        }
    }

    /// The folder with its links resolved, when it lies inside the state folder; else it throws.
    static func inside(_ folder: URL, stateFolder: URL) throws -> URL {
        guard let real = realPath(folder), let state = realPath(stateFolder), real.hasPrefix(state + "/") else {
            throw StudioError(
                "\(Printable.name(folder.lastPathComponent)) is not a capture in the app's state folder "
                    + Printable.name(stateFolder.path))
        }
        return URL(fileURLWithPath: real, isDirectory: true)
    }

    /// Whether a capture's folder (already found inside the state folder) has `done` or `stopped`.
    static func ended(_ inside: URL) -> Bool {
        ["done", "stopped"].contains { FileManager.default.fileExists(atPath: inside.appendingPathComponent($0).path) }
    }

    /// The path with every link resolved, or nil when it does not exist.
    static func realPath(_ url: URL) -> String? {
        guard let resolved = realpath(url.path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}

extension Stage {
    /// The moment with every step sent put on the tick the app's director first saw it, its `when` and `within`
    /// dropped, the unsent left out, so the tool runs what the app was given when the app's frames show it. The app
    /// makes each frame about a link period before its second, so a word is first seen by the frame after the last
    /// one made when it was taken: tick `afterTicks[i] + 1`. A step whose reply named no tick (an older app) goes on
    /// the first tick after the second it was taken at, `⌊t × 24⌋ + 1`, which can be a tick early.
    public static func aligned(_ moment: Moment, applied: [Double?], afterTicks: [Int?] = []) -> Moment {
        var aligned = moment
        let perSecond = StudioRun.perSecond
        let steps = (moment.steps ?? []).enumerated().compactMap { i, step -> Moment.Step? in
            guard applied.indices.contains(i), let taken = applied[i] else { return nil }
            let after = afterTicks.indices.contains(i) ? afterTicks[i] : nil
            let tick = after.map { Double($0) + 1 } ?? (taken * perSecond).rounded(.down) + 1
            return Moment.Step(at: tick / perSecond, do: step.do)
        }
        aligned.steps = steps.isEmpty ? nil : steps
        return aligned
    }
}
