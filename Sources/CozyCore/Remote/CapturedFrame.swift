import Foundation

/// One frame the app kept for the remote's `frames`: what it showed and what drew it, a line of `rows.jsonl` in the
/// capture's folder, beside the frame's pictures.
public struct CapturedFrame: Codable, Equatable, Sendable {
    /// One figure overlay as the frame left it.
    public struct Figure: Codable, Equatable, Sendable {
        public var overlay: Int
        /// The picture's file name when this overlay drew in this frame, else nil: it kept its pixels.
        public var picture: String?
        /// `[x, y, w, h]`, the overlay's visible box in the scene picture's pixels; nil when it is hidden.
        public var rect: [Int]?

        public init(overlay: Int, picture: String?, rect: [Int]?) {
            self.overlay = overlay
            self.picture = picture
            self.rect = rect
        }
    }

    /// The most frames one `frames` asks for: what a capture at 960 × 600 wrote without falling behind and under
    /// 300 MB, measured on the app (the task's write-up gives the numbers).
    public static let most = 720
    /// The newest capture folders the app keeps; an older one is removed when a capture begins.
    public static let kept = 8

    /// 0-based within the capture.
    public var index: Int
    /// The scene's seconds the frame's layers were drawn at.
    public var seconds: Double
    /// `Int((seconds × 24).rounded())`.
    public var tick: Int
    public var day: Date
    /// The window's motion as the app's `state` names it.
    public var motion: String
    /// The layers due.
    public var looked: [Int]
    /// The layers drawn again.
    public var redrawn: [Int]
    /// The picture's file name when the scene's drawable was drawn in this frame, else nil.
    public var scene: String?
    public var figures: [Figure]
    /// The scene picture's pixels.
    public var width: Int, height: Int
    /// The presented drawable's `presentedTime`: 0 when it was dropped, nil when none was presented.
    public var presented: Double?
    /// What sets the frame apart: the first frame, drawn at once, says so.
    public var note: String?

    public init(
        index: Int, seconds: Double, tick: Int, day: Date, motion: String, looked: [Int], redrawn: [Int],
        scene: String?, figures: [Figure], width: Int, height: Int, presented: Double?, note: String?
    ) {
        self.index = index
        self.seconds = seconds
        self.tick = tick
        self.day = day
        self.motion = motion
        self.looked = looked
        self.redrawn = redrawn
        self.scene = scene
        self.figures = figures
        self.width = width
        self.height = height
        self.presented = presented
        self.note = note
    }

    /// The note of the frame drawn at once, when the capture begins.
    public static let drawnAtOnce = "drawn at once: nothing new"
    /// The note of a first frame that is the next one shown, since every layer was waiting to be drawn again when
    /// the capture began.
    public static let drawnNext = "the next frame shown: every layer was due to be drawn again"

    /// JSON on one line, keys sorted, the day ISO 8601 with its milliseconds.
    public func line() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(AppState.formatter(fractional: true).string(from: date))
        }
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }

    /// A line `line()` wrote.
    public static func read(_ line: String) throws -> CapturedFrame {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = AppState.formatter(fractional: true).date(from: text)
                ?? AppState.formatter(fractional: false).date(from: text)
            else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "not an ISO 8601 date: \(text)")
            }
            return date
        }
        return try decoder.decode(CapturedFrame.self, from: Data(line.utf8))
    }
}
