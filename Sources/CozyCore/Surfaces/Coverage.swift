import CoreGraphics
import Foundation

/// How much of a screen the other windows cover, for the desktop background, which rests behind them.
public enum Coverage {
    /// The layers that count: ordinary windows and floating panels, from the normal level up to the Dock's, which is
    /// left out with the menu bar and the desktop. The Dock lists a window over the whole screen at its own level.
    static let layers = 0..<Int(CGWindowLevelForKey(.dockWindow))
    /// The grid a screen is counted on.
    static let columns = 48, rows = 30
    /// The process whose windows never cover: showing the desktop lays its overlay over the whole screen at layer
    /// 18, Mission Control its shield at 19, and Stage Manager lays its own over the strip's thumbnails.
    static let windowManager = "WindowManager"

    /// The windows that count as covering a background: layers 0 up to the Dock's (20), without the Dock's, the
    /// surfaces' own and WindowManager's, whose overlays lie over a desktop in plain sight.
    public static func covering(_ windows: [ListedWindow], surfaces: Set<Int>) -> [CGRect] {
        windows.filter { layers.contains($0.layer) && !surfaces.contains($0.number) && $0.owner != windowManager }
            .map(\.frame)
    }

    /// How much of a screen the rectangles cover, 0 to 1, counted on a grid of 48 by 30: a cell is covered when its
    /// centre lies in a rectangle.
    public static func fraction(of screen: CGRect, by windows: [CGRect]) -> Double {
        guard !windows.isEmpty, screen.width > 0, screen.height > 0 else { return 0 }
        let width = screen.width / Double(columns), height = screen.height / Double(rows)
        var covered = 0
        for row in 0..<rows {
            for column in 0..<columns {
                let centre = CGPoint(
                    x: screen.minX + (Double(column) + 0.5) * width, y: screen.minY + (Double(row) + 0.5) * height)
                if windows.contains(where: { $0.contains(centre) }) { covered += 1 }
            }
        }
        // Counted whole and divided once, so a share of whole rows or columns comes out exact.
        return Double(covered) / Double(columns * rows)
    }

    /// The screens a background shows on: the chosen ones that are connected; every connected one for nil.
    public static func screens(chosen: [String]?, connected: [String]) -> [String] {
        guard let chosen else { return connected }
        return connected.filter(chosen.contains)
    }
}

/// A background rests at 85 % covered and is seen again under 75 %.
public struct CoverRest: Sendable {
    /// The limits apart, so a window that is moved about the edge of the one does not set the scene on and off.
    static let restsAt = 0.85, seenUnder = 0.75

    public init() {}

    public private(set) var resting = false

    /// Takes a reading; with `enabled` false it never rests for cover. Returns whether it rests now.
    public mutating func take(_ fraction: Double, enabled: Bool) -> Bool {
        if !enabled {
            resting = false
        } else if fraction >= Self.restsAt {
            resting = true
        } else if fraction < Self.seenUnder {
            resting = false
        }
        return resting
    }
}
