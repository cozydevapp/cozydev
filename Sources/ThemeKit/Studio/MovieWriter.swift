import CoreMedia
import CoreVideo
import VideoToolbox
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A moving picture written as its frames come: nothing but the frame in hand is held.
protocol MovieWriter: AnyObject {
    /// One frame more; a frame of another size than the first's is laid on a frame of the first's size at its top left.
    func add(_ frame: Raster) throws
    /// Closes the file; its bytes.
    func finish() throws -> Int
    /// Stops the writing and removes what was written.
    func cancel()
    /// The bytes written to the file so far.
    var bytes: Int { get }
    /// The file's size with every frame given so far written: a writer whose encoder hands frames back later waits
    /// for them first, so that the size does not depend on how fast the Mac encodes.
    func settled() throws -> Int
}

extension MovieWriter {
    /// The frame at `width` × `height`: itself when it is that size, else laid on the ground at its top left.
    static func sized(_ frame: Raster, width: Int, height: Int) -> Raster {
        guard frame.width != width || frame.height != height else { return frame }
        var out = Raster(width: width, height: height, fill: Pictures.ground)
        out.paste(frame, x: 0, y: 0)
        return out
    }
}

/// An animated PNG written a frame at a time: each frame is encoded alone by ImageIO, and its image data is laid in
/// the file as the animation's next frame (`fcTL` and `fdAT`; the first frame's stays `IDAT`, the still a viewer
/// without animation shows). The frame count in `acTL` is written when the file is finished. It loops for ever.
final class MovingPNGWriter: MovieWriter {
    private let url: URL
    private let width: Int, height: Int
    private let delay: (num: UInt16, den: UInt16)
    private var handle: FileHandle?
    private var header: [UInt8]?
    /// Where `acTL`'s frame count lies in the file.
    private var countOffset: UInt64 = 0
    private var frames = 0
    private var sequence: UInt32 = 0
    private(set) var bytes = 0

    /// Each frame is written as it is given, so the bytes are already all there are.
    func settled() throws -> Int { bytes }

    init(url: URL, width: Int, height: Int, fps: Double) throws {
        guard width >= 1, height >= 1, fps > 0, fps.isFinite else {
            throw PicturesError("a moving PNG is at least 1 × 1 at a rate above 0, not \(width) × \(height) at \(fps)")
        }
        self.url = url
        (self.width, self.height) = (width, height)
        // A whole rate is 1/fps exactly; another to the millisecond.
        delay = fps == fps.rounded() && fps <= Double(UInt16.max)
            ? (1, UInt16(fps)) : (UInt16(min((1000 / fps).rounded(), Double(UInt16.max))), 1000)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw PicturesError("cannot write \(url.path)")
        }
        handle = try FileHandle(forWritingTo: url)
    }

    func add(_ frame: Raster) throws {
        guard let handle else { throw PicturesError("\(url.lastPathComponent) is already closed") }
        let png = try Self.sized(frame, width: width, height: height).png()
        let chunks = try Self.chunks([UInt8](png))
        guard let ihdr = chunks.first(where: { $0.type == "IHDR" }) else {
            throw PicturesError("ImageIO wrote a PNG without IHDR")
        }
        let data = chunks.filter { $0.type == "IDAT" }.flatMap(\.data)
        var out: [UInt8] = []
        if header == nil {
            header = ihdr.data
            out += [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
            out += Self.chunk("IHDR", ihdr.data)
            // The colour chunks ImageIO wrote before its image data, which every frame shares.
            let firstData = chunks.firstIndex { $0.type == "IDAT" } ?? chunks.count
            for chunk in chunks[..<firstData] where chunk.type != "IHDR" { out += Self.chunk(chunk.type, chunk.data) }
            countOffset = UInt64(bytes + out.count + 8)
            out += Self.chunk("acTL", Self.be32(0) + Self.be32(0))
        } else if header != ihdr.data {
            throw PicturesError("ImageIO wrote frame \(frames) of \(url.lastPathComponent) in another form than the first")
        }
        out += Self.chunk("fcTL", frameControl())
        if frames == 0 {
            out += Self.chunk("IDAT", data)
        } else {
            out += Self.chunk("fdAT", Self.be32(sequence) + data)
            sequence += 1
        }
        try handle.write(contentsOf: Data(out))
        bytes += out.count
        frames += 1
    }

    func finish() throws -> Int {
        guard let handle else { throw PicturesError("\(url.lastPathComponent) is already closed") }
        guard frames > 0 else {
            cancel()
            throw PicturesError("no frames for \(url.lastPathComponent)")
        }
        let end = Self.chunk("IEND", [])
        try handle.write(contentsOf: Data(end))
        bytes += end.count
        // acTL's frame count and its CRC, now that the count is known.
        let control = Self.chunk("acTL", Self.be32(UInt32(frames)) + Self.be32(0))
        try handle.seek(toOffset: countOffset - 8)
        try handle.write(contentsOf: Data(control))
        try handle.close()
        self.handle = nil
        return bytes
    }

    func cancel() {
        try? handle?.close()
        handle = nil
        try? FileManager.default.removeItem(at: url)
    }

    private func frameControl() -> [UInt8] {
        defer { sequence += 1 }
        // Sequence, size, offset 0, 0, delay, dispose none, blend source.
        return Self.be32(sequence) + Self.be32(UInt32(width)) + Self.be32(UInt32(height)) + Self.be32(0) + Self.be32(0)
            + Self.be16(delay.num) + Self.be16(delay.den) + [0, 0]
    }

    // MARK: PNG chunks

    static func chunks(_ png: [UInt8]) throws -> [(type: String, data: [UInt8])] {
        var at = 8, out: [(type: String, data: [UInt8])] = []
        while at + 12 <= png.count {
            let length = Int(png[at]) << 24 | Int(png[at + 1]) << 16 | Int(png[at + 2]) << 8 | Int(png[at + 3])
            guard at + 12 + length <= png.count else { throw PicturesError("ImageIO wrote a PNG cut short") }
            let type = String(decoding: png[(at + 4)..<(at + 8)], as: UTF8.self)
            out.append((type, Array(png[(at + 8)..<(at + 8 + length)])))
            at += 12 + length
        }
        return out
    }

    static func chunk(_ type: String, _ data: [UInt8]) -> [UInt8] {
        let typed = Array(type.utf8) + data
        return be32(UInt32(data.count)) + typed + be32(crc(typed))
    }

    static func be32(_ v: UInt32) -> [UInt8] { [UInt8(v >> 24), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }
    static func be16(_ v: UInt16) -> [UInt8] { [UInt8(v >> 8), UInt8(v & 0xFF)] }

    static let crcTable: [UInt32] = (0..<256).map { n in
        var c = UInt32(n)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc(_ bytes: [UInt8]) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for b in bytes { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }
}

/// An H.264 mp4 written a frame at a time: each scene pixel magnified `scale` times by nearest neighbour before
/// encoding, so that it stays a sharp block, and the sides padded to even ones (H.264's 4:2:0 wants them) with the
/// pictures' ground at the right and the bottom. VideoToolbox encodes each frame as it comes and its bytes go
/// straight into the file's `mdat`; the `moov` that indexes them is written when the file is finished.
///
/// It is VideoToolbox and not `AVAssetWriter` because the writer's finishing waits on a thread of Swift's cooperative
/// pool: called while the renderer is held and the pool's other threads wait for it (the tests drew one at a time
/// until 2026-11-23, and still wait while a cost run holds it alone), it never finishes.
final class MP4Writer: MovieWriter {
    private let url: URL
    private let width: Int, height: Int, scale: Int
    /// The encoded picture's sides: the frame's times the scale, rounded up to even.
    let outWidth: Int, outHeight: Int
    /// The track's ticks a second and a frame's ticks: a whole rate exactly, another to 1/90000 s.
    private let timescale: Int32, frameTicks: Int64
    private let fps: Double
    private var session: VTCompressionSession?
    private var handle: FileHandle?
    /// What the encoder's handler hands over, under `lock`.
    private let lock = NSLock()
    private var sizes: [UInt32] = []
    private var keys: [UInt32] = []
    private var avcC: Data?
    private var written = 0
    private var encodeError: String?
    private var frames = 0
    /// Where `mdat` starts in the file.
    private let mdatOffset: Int

    init(url: URL, width: Int, height: Int, fps: Double, scale: Int) throws {
        guard width >= 1, height >= 1, scale >= 1, fps > 0, fps.isFinite else {
            throw PicturesError("an mp4 is at least 1 × 1 at a scale from 1 and a rate above 0")
        }
        self.url = url
        (self.width, self.height, self.scale, self.fps) = (width, height, scale, fps)
        outWidth = (width * scale + 1) / 2 * 2
        outHeight = (height * scale + 1) / 2 * 2
        if fps == fps.rounded(), fps <= 1000 {
            (timescale, frameTicks) = (Int32(fps), 1)
        } else {
            (timescale, frameTicks) = (90_000, Int64((90_000 / fps).rounded()))
        }
        var made: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil, width: Int32(outWidth), height: Int32(outHeight), codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey: outWidth, kCVPixelBufferHeightKey: outHeight,
            ] as CFDictionary,
            compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &made)
        guard status == noErr, let session = made else {
            throw PicturesError("VideoToolbox makes no H.264 encoder of \(outWidth) × \(outHeight) (\(status))")
        }
        self.session = session
        let properties: [CFString: Any] = [
            kVTCompressionPropertyKey_RealTime: false,
            kVTCompressionPropertyKey_ProfileLevel: kVTProfileLevel_H264_High_AutoLevel,
            // Frames in the order they come, so that the file needs no composition offsets.
            kVTCompressionPropertyKey_AllowFrameReordering: false,
            kVTCompressionPropertyKey_Quality: 0.9,
            kVTCompressionPropertyKey_MaxKeyFrameInterval: max(Int(fps.rounded()) * 2, 1),
            kVTCompressionPropertyKey_ColorPrimaries: kCVImageBufferColorPrimaries_ITU_R_709_2,
            kVTCompressionPropertyKey_TransferFunction: kCVImageBufferTransferFunction_ITU_R_709_2,
            kVTCompressionPropertyKey_YCbCrMatrix: kCVImageBufferYCbCrMatrix_ITU_R_709_2,
        ]
        for (key, value) in properties {
            // A property the encoder does not take (the quality, on some machines) leaves its default.
            _ = VTSessionSetProperty(session, key: key, value: value as CFTypeRef)
        }
        VTCompressionSessionPrepareToEncodeFrames(session)

        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            VTCompressionSessionInvalidate(session)
            throw PicturesError("cannot write \(url.path)")
        }
        let handle = try FileHandle(forWritingTo: url)
        self.handle = handle
        let ftyp = Self.box("ftyp", Self.fourCC("isom") + Self.be32(512) + Self.fourCC("isom") + Self.fourCC("iso2")
            + Self.fourCC("avc1") + Self.fourCC("mp41"))
        // The mdat's size is written when the file is finished.
        let head = ftyp + Self.be32(0) + Self.fourCC("mdat")
        try handle.write(contentsOf: Data(head))
        mdatOffset = ftyp.count
        written = head.count
    }

    var bytes: Int {
        lock.lock()
        defer { lock.unlock() }
        return written
    }

    func settled() throws -> Int {
        if let session, frames > 0 {
            VTCompressionSessionCompleteFrames(
                session, untilPresentationTimeStamp: CMTime(value: Int64(frames - 1) * frameTicks, timescale: timescale))
        }
        try failIfEncodingFailed()
        return bytes
    }

    func add(_ frame: Raster) throws {
        guard let session else { throw PicturesError("\(url.lastPathComponent) is already closed") }
        try failIfEncodingFailed()
        let frame = Self.sized(frame, width: width, height: height)
        var made: CVPixelBuffer?
        let pool = VTCompressionSessionGetPixelBufferPool(session)
        if let pool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) }
        if made == nil {
            CVPixelBufferCreate(nil, outWidth, outHeight, kCVPixelFormatType_32BGRA, nil, &made)
        }
        guard let buffer = made else { throw PicturesError("no pixel buffer for frame \(frames) of \(url.lastPathComponent)") }
        CVPixelBufferLockBaseAddress(buffer, [])
        let row = CVPixelBufferGetBytesPerRow(buffer)
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let ground = Raster.bytes(Pictures.ground)
        frame.rgb.withUnsafeBufferPointer { rgb in
            for y in 0..<outHeight {
                let line = base + y * row
                let from = y / scale
                for x in 0..<outWidth {
                    let p = line + 4 * x
                    if from < height, x / scale < width {
                        let i = 3 * (from * width + x / scale)
                        (p[0], p[1], p[2]) = (rgb[i + 2], rgb[i + 1], rgb[i])
                    } else {
                        (p[0], p[1], p[2]) = (ground.2, ground.1, ground.0)
                    }
                    p[3] = 255
                }
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        let time = CMTime(value: Int64(frames) * frameTicks, timescale: timescale)
        let status = VTCompressionSessionEncodeFrame(
            session, imageBuffer: buffer, presentationTimeStamp: time,
            duration: CMTime(value: frameTicks, timescale: timescale), frameProperties: nil, infoFlagsOut: nil
        ) { [weak self] status, _, sample in
            self?.take(status, sample)
        }
        guard status == noErr else { throw PicturesError("frame \(frames) of \(url.lastPathComponent) did not encode (\(status))") }
        frames += 1
    }

    /// An encoded frame, in the order they were given: its bytes appended to `mdat`.
    private func take(_ status: OSStatus, _ sample: CMSampleBuffer?) {
        lock.lock()
        defer { lock.unlock() }
        guard encodeError == nil else { return }
        guard status == noErr, let sample, let block = CMSampleBufferGetDataBuffer(sample), let handle else {
            encodeError = "the encoder gave no frame (\(status))"
            return
        }
        if avcC == nil, let format = CMSampleBufferGetFormatDescription(sample),
            let atoms = CMFormatDescriptionGetExtension(
                format, extensionKey: kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms) as? [String: Any]
        {
            avcC = atoms["avcC"] as? Data
        }
        let length = CMBlockBufferGetDataLength(block)
        var data = Data(count: length)
        let copied = data.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!) }
        guard copied == noErr else {
            encodeError = "a frame's bytes could not be read (\(copied))"
            return
        }
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
        let notSync = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false
        do {
            try handle.write(contentsOf: data)
        } catch {
            encodeError = "\(error)"
            return
        }
        sizes.append(UInt32(length))
        if !notSync { keys.append(UInt32(sizes.count)) }
        written += length
    }

    private func failIfEncodingFailed() throws {
        lock.lock()
        defer { lock.unlock() }
        if let encodeError { throw PicturesError("the mp4 \(url.path) did not encode: \(encodeError)") }
    }

    func finish() throws -> Int {
        guard let session, let handle else { throw PicturesError("\(url.lastPathComponent) is already closed") }
        guard frames > 0 else {
            cancel()
            throw PicturesError("no frames for \(url.lastPathComponent)")
        }
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        VTCompressionSessionInvalidate(session)
        self.session = nil
        do {
            try failIfEncodingFailed()
            lock.lock()
            let (sizes, keys, avcC, written) = (self.sizes, self.keys, self.avcC, self.written)
            lock.unlock()
            guard sizes.count == frames, let avcC else {
                throw PicturesError("the mp4 \(url.path) got \(sizes.count) of its \(frames) frames back from the encoder")
            }
            guard written <= Int(UInt32.max) else { throw PicturesError("the mp4 \(url.path) is over 4 GB") }
            let moov = self.moov(sizes: sizes, keys: keys, avcC: avcC)
            try handle.write(contentsOf: Data(moov))
            try handle.seek(toOffset: UInt64(mdatOffset))
            try handle.write(contentsOf: Data(Self.be32(UInt32(written - mdatOffset))))
            try handle.close()
            self.handle = nil
            lock.lock()
            self.written += moov.count
            let total = self.written
            lock.unlock()
            return total
        } catch {
            cancel()
            throw error
        }
    }

    func cancel() {
        if let session { VTCompressionSessionInvalidate(session) }
        session = nil
        try? handle?.close()
        handle = nil
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: The movie box

    /// The index of the frames in `mdat`: one track, one chunk that holds every frame from just after `mdat`'s header.
    private func moov(sizes: [UInt32], keys: [UInt32], avcC: Data) -> [UInt8] {
        typealias B = MP4Writer
        let count = UInt32(sizes.count)
        let mediaDuration = UInt32(Int64(count) * frameTicks)
        let movieDuration = UInt32((Double(count) / fps * 1000).rounded())
        let matrix: [UInt8] = [0x0001_0000, 0, 0, 0, 0x0001_0000, 0, 0, 0, 0x4000_0000].flatMap { B.be32($0) }
        let mvhd = B.full("mvhd", B.be32(0) + B.be32(0) + B.be32(1000) + B.be32(movieDuration) + B.be32(0x0001_0000)
            + B.be16(0x0100) + [UInt8](repeating: 0, count: 10) + matrix + [UInt8](repeating: 0, count: 24) + B.be32(2))
        let tkhd = B.full("tkhd", flags: 3, B.be32(0) + B.be32(0) + B.be32(1) + B.be32(0) + B.be32(movieDuration)
            + [UInt8](repeating: 0, count: 8) + B.be16(0) + B.be16(0) + B.be16(0) + B.be16(0) + matrix
            + B.be32(UInt32(outWidth) << 16) + B.be32(UInt32(outHeight) << 16))
        let mdhd = B.full("mdhd", B.be32(0) + B.be32(0) + B.be32(UInt32(timescale)) + B.be32(mediaDuration)
            + B.be16(0x55C4) + B.be16(0))
        let hdlr = B.full("hdlr", B.be32(0) + B.fourCC("vide") + [UInt8](repeating: 0, count: 12) + Array("VideoHandler".utf8) + [0])
        let vmhd = B.full("vmhd", flags: 1, [UInt8](repeating: 0, count: 8))
        let dinf = B.box("dinf", B.full("dref", B.be32(1) + B.full("url ", flags: 1, [])))
        let colr = B.box("colr", B.fourCC("nclx") + B.be16(1) + B.be16(1) + B.be16(1) + [0])
        let avc1 = B.box("avc1", [UInt8](repeating: 0, count: 6) + B.be16(1) + B.be16(0) + B.be16(0)
            + [UInt8](repeating: 0, count: 12) + B.be16(UInt16(outWidth)) + B.be16(UInt16(outHeight))
            + B.be32(0x0048_0000) + B.be32(0x0048_0000) + B.be32(0) + B.be16(1) + [UInt8](repeating: 0, count: 32)
            + B.be16(0x0018) + B.be16(0xFFFF) + B.box("avcC", [UInt8](avcC)) + colr)
        let stsd = B.full("stsd", B.be32(1) + avc1)
        let stts = B.full("stts", B.be32(1) + B.be32(count) + B.be32(UInt32(frameTicks)))
        let stss = B.full("stss", B.be32(UInt32(keys.count)) + keys.flatMap(B.be32))
        let stsc = B.full("stsc", B.be32(1) + B.be32(1) + B.be32(count) + B.be32(1))
        let stsz = B.full("stsz", B.be32(0) + B.be32(count) + sizes.flatMap(B.be32))
        let stco = B.full("stco", B.be32(1) + B.be32(UInt32(mdatOffset + 8)))
        let stbl = B.box("stbl", stsd + stts + stss + stsc + stsz + stco)
        let minf = B.box("minf", vmhd + dinf + stbl)
        let mdia = B.box("mdia", mdhd + hdlr + minf)
        let trak = B.box("trak", tkhd + mdia)
        return B.box("moov", mvhd + trak)
    }

    static func box(_ type: String, _ body: [UInt8]) -> [UInt8] { be32(UInt32(8 + body.count)) + fourCC(type) + body }
    /// A box with a version (0) and flags.
    static func full(_ type: String, flags: UInt32 = 0, _ body: [UInt8]) -> [UInt8] { box(type, be32(flags) + body) }
    static func fourCC(_ s: String) -> [UInt8] { Array(s.utf8) }
    static func be32(_ v: UInt32) -> [UInt8] { MovingPNGWriter.be32(v) }
    static func be16(_ v: UInt16) -> [UInt8] { MovingPNGWriter.be16(v) }
}
