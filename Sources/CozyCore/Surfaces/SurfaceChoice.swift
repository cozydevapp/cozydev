import CoreGraphics
import Foundation

/// The kinds of view that carry a scene: a terminal window's, and the three places outside the terminal.
public enum SurfaceKind: String, Codable, Sendable, CaseIterable { case terminal, window, panel, background }

/// Where the scene stands outside the terminal, as the person chose it.
public struct SurfaceChoice: Codable, Equatable, Sendable {
    public enum Place: String, Codable, Sendable { case off, window, panel, background }
    public enum Spot: String, Codable, Sendable, CaseIterable { case corner, left, right, full }
    public var place: Place = .off
    /// The window's ready place last picked, and the frame it was last left in by hand (nil: the spot's own).
    public var spot: Spot = .corner
    public var windowFrame: CGRect?
    /// Keep on top as chosen; nil is the spot's own way: the corner on top, the halves not.
    public var onTop: Bool?
    /// The panel's app, by bundle id, and the width side by side gave it.
    public var app: String?
    public var sideWidth: Double?
    /// The background's screens by display UUID; nil is every screen.
    public var screens: [String]?

    public init() {}

    /// The place that shows: off under a theme that is no glyph theme, with the choice itself kept.
    public func shown(glyphs: Bool) -> Place { glyphs ? place : .off }

    /// Whether the window is kept above other apps' windows: as chosen, else in the corner only, where a maximised
    /// terminal would otherwise cover it for good.
    public var keepsOnTop: Bool { onTop ?? (spot == .corner) }

    private enum CodingKeys: String, CodingKey { case place, spot, windowFrame, onTop, app, sideWidth, screens }

    /// The place must be one this build knows; what else is missing is the choice's own default, and anything of
    /// another shape makes the whole file unread.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        place = try values.decode(Place.self, forKey: .place)
        spot = try values.decodeIfPresent(Spot.self, forKey: .spot) ?? .corner
        windowFrame = try values.decodeIfPresent(CGRect.self, forKey: .windowFrame)
        onTop = try values.decodeIfPresent(Bool.self, forKey: .onTop)
        app = try values.decodeIfPresent(String.self, forKey: .app)
        sideWidth = try values.decodeIfPresent(Double.self, forKey: .sideWidth)
        screens = try values.decodeIfPresent([String].self, forKey: .screens)
    }
}

/// The choice in `<state>/surface.json`. A file that is missing, of another shape or naming a place this build does
/// not know is no place.
///
/// A run that does not save the session holds its choice in memory only, as it does the garden.
public final class SurfaceStore {
    public static let fileName = "surface.json"
    /// A choice is a few hundred bytes; anything far larger is not one.
    static let fileLimit = 64 * 1024

    public let fileURL: URL
    public let saves: Bool
    public private(set) var choice: SurfaceChoice

    public init(directory: URL, saves: Bool) {
        fileURL = directory.appendingPathComponent(Self.fileName)
        self.saves = saves
        choice = Self.read(fileURL) ?? SurfaceChoice()
    }

    public func set(_ choice: SurfaceChoice) {
        self.choice = choice
        guard saves else { return }
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(choice).write(to: fileURL, options: .atomic)
        } catch {
            FileHandle.standardError.write(Data("cozydev: could not keep the scene's place: \(error)\n".utf8))
        }
    }

    /// The choice in the file, or nil when there is none that reads: opened without following a link and without
    /// waiting, as the other files of the state folder are.
    static func read(_ url: URL) -> SurfaceChoice? {
        guard let data = try? PlainFile.read(url, limit: fileLimit, followsLinks: false) else { return nil }
        return try? JSONDecoder().decode(SurfaceChoice.self, from: data)
    }
}
