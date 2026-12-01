import Foundation

/// A mushroom's three sizes: it comes up small, and the oldest grow as the day's commits go on.
public enum MushroomSize: Int, CaseIterable, Sendable {
    case small, medium, large

    /// The size as the sheet names it, in `mushroom-<name>`.
    public var name: String {
        switch self {
        case .small: return "small"
        case .medium: return "medium"
        case .large: return "large"
        }
    }
}

/// The small things drawn outside the man, as `cozydev-theme man` baked them from their shapes at a pixel a point:
/// the small klump, one for each subagent, and the mushrooms of the day's commits. They have a sheet of their own,
/// `things@1x.sheet`; the shapes stay in ThemeKit (`ThingFigure`).
public enum ThingSprites {
    /// The small klump's frames: 0 squashed, 1 stretched, as the klump's `hop`. They are drawn with the klump's
    /// palette (`ManPalette.klump`) and its indices (`ManSprites.Index.Klump`).
    public static let smallKlump: [ManFrame] = sheet[smallKlumpName] ?? []

    /// The small klump's box in points, which every frame of it fills: it stands on the box's bottom edge, the
    /// middle of its foot at the box's middle.
    public static let smallKlumpSize: (width: Int, height: Int) = {
        let sprite = smallKlump.first?.sprite
        return (sprite?.width ?? 7, sprite?.height ?? 8)
    }()

    /// A mushroom's frames: the last is the mushroom grown, those before it its sprouting. They are drawn with the
    /// garden's palette (`ManPalette.garden`).
    public static func mushroom(_ size: MushroomSize) -> [ManFrame] {
        sheet[mushroomPrefix + size.name] ?? []
    }

    /// Palette indices of a mushroom: its stem, the cap's underside, its spots, and its cap, which a garden recolours.
    /// After the garden's four caps comes the spark of his conjuring, which no mushroom's frame is drawn in: the
    /// garden draws it over them (`GardenSparks`).
    public enum Index {
        public static let stem: UInt8 = 1, under: UInt8 = 2, spot: UInt8 = 3, cap: UInt8 = 4
        public static let spark: UInt8 = 8
    }

    /// How many cap colours the garden's palette has, from `Index.cap` on.
    public static let capColours = 4

    /// The most pixels a side a thing's frame may have: what one overlay holds.
    public static let maxSide = 64

    /// The small klump's frames are named `small` in the sheet, and a mushroom's `mushroom-<size>`.
    public static let smallKlumpName = "small"
    public static let mushroomPrefix = "mushroom-"

    /// Every name in the sheet, in the order the bake writes them.
    public static let frameNames = [smallKlumpName] + MushroomSize.allCases.map { mushroomPrefix + $0.name }

    static let sheet = ManSprites.load("things@1x")
}
