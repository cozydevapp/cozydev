import Foundation

/// The sparks of his conjuring: a ring of six over the garden that draws in and turns as the mushrooms come up,
/// a pixel each, in the garden's own overlay (`ThingSprites.Index.spark`).
public enum GardenSparks {
    /// How many frames the sparks have, and how long each shows: ten of a twelfth of a second, 0.83 s in all.
    public static let frames = path.count
    public static let frameSeconds: TimeInterval = 1.0 / 12
    /// The rows the garden's box has over the tallest mushroom's top for the sparks, where it has the room.
    public static let reach = 8

    /// The box the path was drawn in: the garden Lighthouse had when the ring was picked, 54 points of ground falling 5
    /// rows, with the sparks' rows over it. In any other box the path is fitted.
    static let drawn = (width: 60, height: 21)

    /// The ring as it was picked, frame by frame: each spark's column and row in the `drawn` box, the row from
    /// its top.
    static let path: [[(x: Int, y: Int)]] = [
        [(54, 11), (49, 6), (37, 2), (23, 2), (11, 6), (6, 11)],
        [(51, 9), (44, 5), (31, 3), (18, 4), (10, 8), (9, 9)],
        [(47, 7), (38, 4), (26, 4), (16, 6), (11, 10), (13, 7)],
        [(42, 6), (33, 4), (22, 5), (15, 8), (13, 10), (18, 6)],
        [(37, 6), (29, 5), (20, 7), (16, 10), (17, 9), (23, 6)],
        [(33, 6), (26, 6), (20, 8), (18, 11), (27, 6)],
        [(30, 7), (24, 7), (21, 10), (20, 10), (24, 8)],
        [(28, 8), (24, 9), (22, 11), (27, 8), (32, 8)],
        [(27, 9), (25, 10), (26, 9), (29, 8), (33, 9)],
        [(28, 10), (27, 11), (27, 10), (29, 9), (30, 9), (32, 10)],
    ]

    /// A frame's sparks in a garden's box `width` by `height`, each as its column and its row from the box's top,
    /// every one inside the box. In a box the size of `drawn` they are the pick's own pixels. In another the ring
    /// keeps its rows from the top, where the sparks' room is, and its columns are spread over the box's width as
    /// they are over the drawn one's, so it reaches as far toward each end of a longer or a shorter garden; in a
    /// box lower than the ring, the sparks below it lie on its bottom row. None for a frame the sparks do not
    /// have, or a box with no pixel.
    public static func pixels(frame: Int, width: Int, height: Int) -> [(x: Int, y: Int)] {
        guard path.indices.contains(frame), width > 0, height > 0 else { return [] }
        let span = drawn.width - 1
        return path[frame].map { spark in
            let x = (spark.x * (width - 1) + span / 2) / span
            return (min(max(x, 0), width - 1), min(max(spark.y, 0), height - 1))
        }
    }
}
