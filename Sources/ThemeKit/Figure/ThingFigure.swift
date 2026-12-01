import CoreGraphics
import CozyCore
import Foundation

/// The small things drawn outside the man: the small klump, one for each subagent, and the mushrooms of the day's
/// commits. `ManBake` bakes them into `things@1x.sheet` with the raster that draws him, and the board shows them after
/// the klump. Each is drawn pixel by pixel (`drawn`), as picked from step 3's drafts [the builder's picks,
/// 2026-11-11; the ones not picked are at the tag `step-3-drafts`].
public enum ThingFigure {
    /// Which palette a thing is baked for.
    public enum Colours: String, Sendable {
        /// The klump's (`ManPalette.klump`, `ManSprites.Index.Klump`), outlined as it is.
        case klump
        /// The garden's (`ManPalette.garden`, `ThingSprites.Index`), which has no outline colour: a mushroom is
        /// three to seven pixels wide, and a dark line round it would be most of it.
        case garden
    }

    /// One thing: a rig, where it goes in the thing's box, and its frames as poses of the rig.
    public struct Drawing {
        public var colours: Colours
        /// The thing's box in points, which is its sprite's size in pixels; every frame is drawn into it.
        public var size: CGSize
        /// The parts back to front, in points of their own.
        public var parts: [FigurePart]
        /// A point of the rig, the place in the box it is set on, and how much larger than the rig the thing is drawn
        /// about it.
        public var anchor: CGPoint
        public var place: CGPoint
        public var scale: Double
        public var frames: [FigurePose]

        public init(
            colours: Colours, size: CGSize, parts: [FigurePart], anchor: CGPoint, place: CGPoint, scale: Double = 1,
            frames: [FigurePose]
        ) {
            self.colours = colours
            self.size = size
            self.parts = parts
            self.anchor = anchor
            self.place = place
            self.scale = scale
            self.frames = frames
        }

        /// Where the rig goes in the box.
        var view: CGAffineTransform {
            CGAffineTransform(translationX: place.x, y: place.y).scaledBy(x: scale, y: scale)
                .translatedBy(x: -anchor.x, y: -anchor.y)
        }
    }

    /// The things by the name of their frames in the sheet (`ThingSprites.frameNames`).
    ///
    /// The small klump, in the two frames of a hop, squashed and stretched, in a box whose first and last columns
    /// and rows are left for its outline: a pointed drop five pixels wide with the klump's lit ball at its tip and two
    /// dark eyes. The ball and the point are what make it the klump's child; a round bead would be a slime.
    ///
    /// The mushrooms, three frames each, two of sprouting and the mushroom grown: round caps 3, 5 and 7 pixels wide on
    /// thin stems, the cap's underside showing from the medium one up, and no spots.
    public static let things: [String: Drawing] = [
        ThingSprites.smallKlumpName: drawn(
            [
                [".......", ".......", ".......", "...O...", "..BBB..", ".BEBEB.", ".BBBBB.", "......."],
                [".......", "...O...", "...B...", "..BBB..", ".BEBEB.", ".BBBBB.", "..BBB..", "......."],
            ], colours: .klump),
        ThingSprites.mushroomPrefix + MushroomSize.small.name: drawn(
            [["...", "...", ".C."], ["...", "...", "CCC"], ["...", "CCC", ".S."]]),
        ThingSprites.mushroomPrefix + MushroomSize.medium.name: drawn([
            [".....", ".....", ".CCC.", "CCCCC", "..S.."],
            [".....", ".CCC.", "CCCCC", ".USU.", "..S.."],
            [".CCC.", "CCCCC", ".USU.", "..S..", "..S.."],
        ]),
        ThingSprites.mushroomPrefix + MushroomSize.large.name: drawn([
            [".......", ".......", "..CCC..", "CCCCCCC", ".UUSUU.", "...S...", "...S..."],
            [".......", "..CCC..", ".CCCCC.", "CCCCCCC", ".UUSUU.", "...S...", "...S..."],
            ["..CCC..", ".CCCCC.", "CCCCCCC", ".UUSUU.", "...S...", "...S...", "...S..."],
        ]),
    ]

    /// The looks being chosen at a checkpoint: a thing's name, then a variant letter, then the drawing. The board
    /// shows them as `thing/<name>/<letter>` beside the things, and the bake refuses to run while any is left, as
    /// with the man's drafts. Empty between checkpoints.
    public static let drafts: [String: [String: Drawing]] = [:]

    /// A thing drawn pixel by pixel: each frame a map of its box, top row first, `.` clear. A mushroom's inks are
    /// `C` the cap, `U` the cap's underside, `S` the stem and `P` a spot; the small klump's are `B` its body, which
    /// the bake lights from above and outlines, `E` an eye, `O` its ball and `G` its glint.
    ///
    /// The garden draws a mushroom that grows with its smaller self standing under the new size's sprouting frames,
    /// so a size's first two frames cover every pixel of the size before it, grown, and only the last, which is
    /// shown alone, stands taller on its stem. Every frame of a mushroom has the box's width and is the same left
    /// to right as right to left, which the garden's placing leans on.
    static func drawn(_ maps: [[String]], colours: Colours = .garden) -> Drawing {
        let width = maps[0][0].count, height = maps[0].count
        // Each ink's ramp, and whether it is shaded. The underside is a row of the cap's ramp with nothing of its
        // own group under it, which the bake paints as the underside; the klump's body is lit as the klump's is.
        let inks: [(Character, Ramp, Bool)] =
            colours == .garden
            ? [("S", .stem, false), ("C", .cap, false), ("U", .cap, true), ("P", .spot(group: 0), false)]
            : [("B", .klump, true), ("E", .klumpEye, false), ("O", .ball, false), ("G", .gloss, false)]
        var parts: [FigurePart] = []
        for (i, map) in maps.enumerated() {
            var pixels: [Character: [FigureShape]] = [:]
            for (y, row) in map.enumerated() {
                for (x, ink) in row.enumerated() where ink != "." {
                    pixels[ink, default: []].append(.roundRect(CGRect(x: x, y: y, width: 1, height: 1), radius: 0))
                }
            }
            for (ink, ramp, shaded) in inks {
                guard let shapes = pixels[ink] else { continue }
                // The klump is one group, so no line is drawn between its parts; a mushroom's parts are flat but
                // for the underside, whose group is its own.
                parts.append(FigurePart(
                    name: "\(i)\(ink)", group: colours == .klump ? "klump" : "\(i)\(ink)", ramp: ramp, detail: !shaded,
                    shapes: shapes, pivot: .zero))
            }
        }
        let frames = maps.indices.map { i in
            FigurePose(parts: Dictionary(uniqueKeysWithValues: parts.filter { !$0.name.hasPrefix("\(i)") }.map {
                ($0.name, PartMove(hidden: true))
            }))
        }
        return Drawing(
            colours: colours, size: CGSize(width: width, height: height), parts: parts, anchor: .zero, place: .zero,
            frames: frames)
    }
}
