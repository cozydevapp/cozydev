import CoreGraphics
import Foundation
import ImageIO
import Metal
import QuartzCore
import UniformTypeIdentifiers
import CozyCore

/// A picture read back from a drawable: BGRA, 8 bits a channel, premultiplied, rows packed, top row first.
public struct RawPicture: Sendable {
    public var width: Int
    public var height: Int
    public var bgra: [UInt8]

    public init(width: Int, height: Int, bgra: [UInt8]) {
        self.width = width
        self.height = height
        self.bgra = bgra
    }
}

/// Writes a captured picture to a file, on the capture's own queue.
public protocol FrameWriter: Sendable {
    func write(_ picture: RawPicture, to url: URL) throws
}

/// A PNG in sRGB through ImageIO, alpha kept: the scene's picture is opaque, a figure's is clear around him.
public struct PNGWriter: FrameWriter {
    public init() {}

    public func write(_ picture: RawPicture, to url: URL) throws {
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)
            .union(.byteOrder32Little)
        guard picture.width > 0, picture.height > 0, picture.bgra.count >= picture.width * picture.height * 4,
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let provider = CGDataProvider(data: Data(picture.bgra) as CFData),
            let image = CGImage(
                width: picture.width, height: picture.height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: picture.width * 4, space: space, bitmapInfo: info, provider: provider, decode: nil,
                shouldInterpolate: false, intent: .defaultIntent),
            let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else {
            throw CaptureRefusal(message: "\(url.lastPathComponent) could not be made into a PNG")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw CaptureRefusal(message: "\(url.lastPathComponent) could not be written")
        }
    }
}

/// Why a capture was not begun, or why it stopped.
public struct CaptureRefusal: Error, Equatable {
    public var message: String
    public init(message: String) { self.message = message }
}

/// The remote's `frames`: the next frames a window shows, kept in a numbered folder of the app's state folder
/// (`frames/<k>`), each frame's pictures (`scene-<index>.png`, `figure-<index>-<overlay>.png`) and its row, one
/// line of `rows.jsonl` written after them, then `done` after the last, or `stopped` holding why it stopped early;
/// the rows written by then stand.
///
/// The view hands each frame in on the main thread, and a serial queue of its own writes it, so the main thread
/// never waits on a file. A writer more than `backlog` frames behind stops the capture rather than holding more
/// pictures in memory. Only the newest `keep` folders are kept.
///
/// Made by the engine only with the developer switch on.
public final class FrameCapture {
    /// The newest capture folders kept.
    public static let keep = CapturedFrame.kept
    /// The frames the writer may lag before the capture stops.
    public static let backlog = 48
    /// The wall seconds without a shown frame before the capture stops.
    public static let quiet = 60.0

    private let frames: URL
    private let writer: FrameWriter
    private let queue = DispatchQueue(label: "cozydev.frame-capture", qos: .utility)
    private var run: Run?

    /// One capture: its folder and count, what main has handed in, and what the queue has yet to write.
    private final class Run: @unchecked Sendable {
        let folder: URL
        let count: Int
        /// When main last had a frame handed in.
        var lastShown: Date
        private let lock = NSLock()
        private var pending = 0
        private var failure: String?
        /// The queue's own: whether `done` or `stopped` is written, after which nothing more is.
        var closed = false

        init(folder: URL, count: Int, at now: Date) {
            self.folder = folder
            self.count = count
            lastShown = now
        }

        var behind: Int { lock.withLock { pending } }
        var failed: String? { lock.withLock { failure } }
        func queued() { lock.withLock { pending += 1 } }
        func written() { lock.withLock { pending -= 1 } }
        func fail(_ reason: String) { lock.withLock { if failure == nil { failure = reason } } }
    }

    public init(stateFolder: URL, writer: FrameWriter = PNGWriter()) {
        frames = stateFolder.appendingPathComponent("frames", isDirectory: true)
        self.writer = writer
    }

    /// The folder the capture writes in, or why not; `motion` is the judged window's.
    public func begin(count: Int, motion: String, at now: Date) -> Result<URL, CaptureRefusal> {
        if let run { return .failure(CaptureRefusal(message: "a capture is running: \(taken) of \(run.count) taken")) }
        guard motion != "hidden" else {
            return .failure(CaptureRefusal(message: "the window is hidden: it draws nothing to keep"))
        }
        guard (1...CapturedFrame.most).contains(count) else {
            return .failure(CaptureRefusal(message: "frames takes a number from 1 to \(CapturedFrame.most)"))
        }
        let folder: URL
        do {
            let manager = FileManager.default
            try manager.createDirectory(at: frames, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let next = (Self.numbered(in: frames).last ?? 0) + 1
            folder = frames.appendingPathComponent(String(next), isDirectory: true)
            try manager.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            guard manager.createFile(atPath: folder.appendingPathComponent("rows.jsonl").path, contents: nil) else {
                throw CaptureRefusal(message: "rows.jsonl could not be made")
            }
        } catch {
            return .failure(CaptureRefusal(message: "the capture's folder could not be made: \(error)"))
        }
        run = Run(folder: folder, count: count, at: now)
        taken = 0
        // On the queue, after every write still to come for an older capture.
        let frames = frames
        queue.async { Self.prune(frames) }
        return .success(folder)
    }

    public var isRunning: Bool { run != nil }

    /// The frames handed in to the capture running, or to the last one, counted on main.
    public private(set) var taken = 0

    /// One shown frame: its row (index filled in here) and the pictures drawn in it.
    public func take(_ row: CapturedFrame, scene: RawPicture?, figures: [Int: RawPicture]) {
        guard let run else { return }
        if let failed = run.failed {
            stop(run, failed)
            return
        }
        let index = taken
        taken += 1
        run.lastShown = Date()
        if run.behind >= Self.backlog {
            stop(run, "writing fell behind at frame \(index)")
            return
        }
        var row = row
        row.index = index
        row.scene = scene == nil ? nil : "scene-\(index).png"
        for overlay in figures.keys where !row.figures.contains(where: { $0.overlay == overlay }) {
            row.figures.append(CapturedFrame.Figure(overlay: overlay, picture: nil, rect: nil))
        }
        row.figures.sort { $0.overlay < $1.overlay }
        for i in row.figures.indices {
            row.figures[i].picture = figures[row.figures[i].overlay] == nil
                ? nil : "figure-\(index)-\(row.figures[i].overlay).png"
        }
        let last = taken == run.count
        if last { self.run = nil }
        run.queued()
        let writer = writer
        queue.async {
            defer { run.written() }
            guard !run.closed else { return }
            do {
                if let scene, let name = row.scene { try writer.write(scene, to: run.folder.appendingPathComponent(name)) }
                for figure in row.figures {
                    if let name = figure.picture, let picture = figures[figure.overlay] {
                        try writer.write(picture, to: run.folder.appendingPathComponent(name))
                    }
                }
                let handle = try FileHandle(forWritingTo: run.folder.appendingPathComponent("rows.jsonl"))
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: Data((try row.line() + "\n").utf8))
            } catch {
                let reason = "writing failed at frame \(index): \(error)"
                run.fail(reason)
                Self.close(run, file: "stopped", saying: reason)
                return
            }
            if last { Self.close(run, file: "done", saying: "") }
        }
    }

    /// Called by the view each tick; ends a capture with nothing shown for `quiet` seconds.
    public func tick(at now: Date) {
        guard let run else { return }
        if let failed = run.failed {
            stop(run, failed)
        } else if now.timeIntervalSince(run.lastShown) > Self.quiet {
            stop(run, "no frame was shown for \(Int(Self.quiet)) s; the window is still or hidden")
        }
    }

    /// `reset`: ends a running capture, its folder marked stopped with the reason.
    public func end(_ reason: String) {
        guard let run else { return }
        stop(run, reason)
    }

    /// Waits until every write handed to the queue so far is done.
    func flush() {
        queue.sync {}
    }

    private func stop(_ run: Run, _ reason: String) {
        if self.run === run { self.run = nil }
        queue.async { Self.close(run, file: "stopped", saying: reason) }
    }

    /// Writes `done` or `stopped` once, on the queue.
    private static func close(_ run: Run, file: String, saying text: String) {
        guard !run.closed else { return }
        run.closed = true
        try? Data((text.isEmpty ? "" : text + "\n").utf8).write(to: run.folder.appendingPathComponent(file))
    }

    /// The capture folders' numbers, lowest first.
    private static func numbered(in frames: URL) -> [Int] {
        ((try? FileManager.default.contentsOfDirectory(atPath: frames.path)) ?? []).compactMap { name in
            Int(name).flatMap { $0 > 0 && String($0) == name ? $0 : nil }
        }.sorted()
    }

    /// Removes every capture folder but the newest `keep`.
    private static func prune(_ frames: URL) {
        for number in numbered(in: frames).dropLast(keep) {
            try? FileManager.default.removeItem(at: frames.appendingPathComponent(String(number), isDirectory: true))
        }
    }
}

/// A capture as one view takes it, on the main thread: how many frames are still to be shot, the shots on their
/// way, handed to the capture in the order they were drawn once each has its pictures and, when a drawable was
/// presented, its `presentedTime`, and the timer that ticks the capture while it runs, since a still scene draws no
/// frame to tick it.
final class ViewCapture {
    let capture: FrameCapture
    private let device: MTLDevice
    /// Frames still to be shot.
    private(set) var left: Int
    private var waiting: [Shot] = []
    /// The note the first shot's row carries when it has none of its own: the capture began with a full redraw
    /// pending, so its first frame is the next one shown.
    var firstNote: String?
    private var timer: Timer?
    private let onStop: () -> Void

    /// One frame on its way: its row, the copies its drawables were blitted into, and what came back.
    final class Shot: @unchecked Sendable {
        var row: CapturedFrame
        let scene: MTLTexture?
        let figures: [Int: MTLTexture]
        let awaitsPresent: Bool
        var pictures: (scene: RawPicture?, figures: [Int: RawPicture])?
        var presented: Double?
        var failed = false

        init(row: CapturedFrame, scene: MTLTexture?, figures: [Int: MTLTexture], awaitsPresent: Bool) {
            self.row = row
            self.scene = scene
            self.figures = figures
            self.awaitsPresent = awaitsPresent
        }

        var isReady: Bool { failed || (pictures != nil && (!awaitsPresent || presented != nil)) }

        /// Each overlay as the frame left it, once it is placed: its visible box, which is already in the scene
        /// picture's pixels at a pixel a point, or nil when it is hidden.
        func place(_ overlays: [FigureOverlay]) {
            row.figures = overlays.enumerated().map { i, overlay in
                let rect = overlay.layer.isHidden ? nil : overlay.placement.map {
                    [$0.visible.x, $0.visible.y, $0.visible.width, $0.visible.height]
                }
                return CapturedFrame.Figure(overlay: i, picture: nil, rect: rect)
            }
        }
    }

    init(capture: FrameCapture, count: Int, device: MTLDevice, onStop: @escaping () -> Void) {
        self.capture = capture
        self.device = device
        left = count
        self.onStop = onStop
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.capture.tick(at: Date())
            if !self.capture.isRunning { self.onStop() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        waiting = []
    }

    /// Blits each drawable drawn in the frame into a copy of its own in `buffer`, before it is committed, and reads
    /// the copies back when the buffer completes; nil once every frame asked for is shot. `scene` is the scene's
    /// drawable when it was drawn, `overlays` each overlay's when it was.
    func shoot(_ row: CapturedFrame, scene: CAMetalDrawable?, overlays: [CAMetalDrawable?], into buffer: MTLCommandBuffer)
        -> Shot?
    {
        guard left > 0, let blit = buffer.makeBlitCommandEncoder() else { return nil }
        blit.label = "capture"
        left -= 1
        let managed = !device.hasUnifiedMemory
        func copy(_ source: MTLTexture) -> MTLTexture? {
            // A drawable made before the layer let go of framebufferOnly cannot be read: its picture is left out.
            guard !source.isFramebufferOnly else { return nil }
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: source.pixelFormat, width: source.width, height: source.height, mipmapped: false)
            descriptor.storageMode = managed ? .managed : .shared
            guard let target = device.makeTexture(descriptor: descriptor) else { return nil }
            blit.copy(from: source, to: target)
            if managed { blit.synchronize(resource: target) }
            return target
        }
        let sceneCopy = scene.flatMap { copy($0.texture) }
        var figureCopies: [Int: MTLTexture] = [:]
        for (i, overlay) in overlays.enumerated() {
            if let overlay, let target = copy(overlay.texture) { figureCopies[i] = target }
        }
        blit.endEncoding()
        var row = row
        if row.note == nil { row.note = firstNote }
        firstNote = nil
        let shown = scene ?? overlays.compactMap { $0 }.first
        let shot = Shot(row: row, scene: sceneCopy, figures: figureCopies, awaitsPresent: shown != nil)
        waiting.append(shot)
        buffer.addCompletedHandler { [weak self] buffer in
            let completed = buffer.status == .completed
            let pictures = completed
                ? (scene: shot.scene.map(Self.read), figures: shot.figures.mapValues(Self.read)) : nil
            DispatchQueue.main.async {
                if let pictures { shot.pictures = pictures } else { shot.failed = true }
                self?.handIn()
            }
        }
        shown?.addPresentedHandler { [weak self] drawable in
            let time = drawable.presentedTime
            DispatchQueue.main.async {
                shot.presented = time
                self?.handIn()
            }
        }
        return shot
    }

    /// The shots that are ready, handed in in the order they were drawn. A frame whose buffer failed is left out
    /// and shot again with the next one.
    private func handIn() {
        while let head = waiting.first, head.isReady {
            waiting.removeFirst()
            if head.failed {
                left += 1
                continue
            }
            var row = head.row
            row.presented = head.awaitsPresent ? head.presented : nil
            capture.take(row, scene: head.pictures?.scene, figures: head.pictures?.figures ?? [:])
        }
        if !capture.isRunning { onStop() }
    }

    private static func read(_ texture: MTLTexture) -> RawPicture {
        var bytes = [UInt8](repeating: 0, count: texture.width * texture.height * 4)
        // Bounded by the texture: the buffer and the region read are both its width × height; no theme data sizes it.
        bytes.withUnsafeMutableBytes { buffer in
            texture.getBytes(
                buffer.baseAddress!, bytesPerRow: texture.width * 4,
                from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        }
        return RawPicture(width: texture.width, height: texture.height, bgra: bytes)
    }
}
