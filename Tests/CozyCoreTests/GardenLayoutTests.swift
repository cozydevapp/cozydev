import Foundation
import Testing
@testable import CozyCore

@Suite struct GardenLayoutTests {
    static let day = "2026-11-10"

    static func garden(_ commits: Int, day: String = day, length: Int = Spots.gardenLength) -> [Mushroom] {
        GardenLayout.mushrooms(commits: commits, day: day, length: length)
    }

    /// How many mushrooms of each size stand: small, medium, large.
    static func sizes(_ commits: Int) -> [Int] {
        let garden = garden(commits)
        return MushroomSize.allCases.map { size in garden.filter { $0.size == size }.count }
    }

    /// The ground's climb along the garden's line is the straight line to its right end at the nearest row: level, up
    /// and down, and nothing for a line with no length or a place that is no number.
    @Test func theGroundClimbsAlongTheLine() {
        #expect(GardenLayout.climb(rise: 0, at: 30, length: 54) == 0)
        #expect(GardenLayout.climb(rise: 8, at: 0, length: 64) == 0)
        #expect(GardenLayout.climb(rise: 8, at: 32, length: 64) == 4)
        #expect(GardenLayout.climb(rise: 8, at: 64, length: 64) == 8)
        #expect(GardenLayout.climb(rise: -5, at: 43, length: 54) == -4)
        #expect(GardenLayout.climb(rise: -3, at: 40, length: 40) == -3)
        #expect(GardenLayout.climb(rise: 8, at: 10, length: 0) == 0)
        #expect(GardenLayout.climb(rise: 8, at: .nan, length: 64) == 0)
    }

    @Test func theSizesFollowTheCount() {
        #expect(Self.garden(0).isEmpty)
        #expect(Self.garden(-3).isEmpty)
        #expect(Self.sizes(1) == [1, 0, 0])
        #expect(Self.sizes(12) == [12, 0, 0])
        #expect(Self.sizes(13) == [11, 1, 0])
        #expect(Self.sizes(20) == [4, 8, 0])
        #expect(Self.sizes(21) == [4, 7, 1])
        // Commit 25 and commit 9 999 show the full garden.
        #expect(Self.sizes(24) == [4, 4, 4])
        #expect(Self.sizes(25) == [4, 4, 4])
        #expect(Self.sizes(9_999) == [4, 4, 4])
        #expect(Self.garden(9_999) == Self.garden(24))
    }

    @Test func theOldestGrowFirst() {
        // 13...20 grow the eight oldest to medium in the order they came, 21...24 the four oldest to large.
        func size(_ planted: Int, at commits: Int) -> MushroomSize? {
            Self.garden(commits).first { $0.planted == planted }?.size
        }
        #expect(size(1, at: 13) == .medium && size(2, at: 13) == .small)
        #expect(size(8, at: 19) == .small && size(8, at: 20) == .medium && size(9, at: 20) == .small)
        #expect(size(1, at: 21) == .large && size(2, at: 21) == .medium)
        #expect(size(4, at: 24) == .large && size(5, at: 24) == .medium && size(9, at: 24) == .small)
    }

    @Test func everyMushroomIsPlantedOnceAndStaysWhereItCameUp() {
        for commits in [1, 5, 12, 17, 24] {
            let garden = Self.garden(commits)
            #expect(garden.map(\.planted).sorted() == Array(1...min(commits, 12)), "\(commits)")
            #expect(garden.allSatisfy { (0..<ThingSprites.capColours).contains($0.colour) }, "\(commits)")
            #expect(garden.allSatisfy { $0.row == 0 || $0.row == 1 }, "\(commits)")
        }
        // A later commit moves and recolours none that stood.
        let full = Self.garden(24)
        for commits in 1...24 {
            for mushroom in Self.garden(commits) {
                let later = full.first { $0.planted == mushroom.planted }
                #expect(later?.x == mushroom.x && later?.row == mushroom.row && later?.colour == mushroom.colour)
            }
        }
        // Six a row.
        #expect(full.filter { $0.row == 0 }.count == 6 && full.filter { $0.row == 1 }.count == 6)
    }

    @Test func everyMushroomStandsOnTheGarden() {
        for length in [1, 2, 7, 30, 55, 56] {
            for day in ["2026-11-10", "2026-11-11", "2027-01-01"] {
                let garden = Self.garden(24, day: day, length: length)
                #expect(garden.count == 12, "\(length)")
                #expect(garden.allSatisfy { (0..<length).contains($0.x) }, "\(length) on \(day)")
            }
        }
        #expect(Self.garden(24, length: 0).isEmpty)
        #expect(Self.garden(24, length: -5).isEmpty)
    }

    @Test func theDayLaysTheGardenOut() {
        #expect(Self.garden(12) == Self.garden(12))
        #expect(Self.garden(12, day: "2026-11-10") != Self.garden(12, day: "2026-11-11"))
        // Over a month the days differ in where the first mushroom comes up and in its colour.
        let firsts = (1...30).map { Self.garden(1, day: String(format: "2026-11-%02d", $0))[0] }
        #expect(Set(firsts.map(\.x)).count > 6)
        #expect(Set(firsts.map(\.colour)).count == ThingSprites.capColours)
        // The hash of the day's name is FNV-1a, the same at every launch and on every Mac.
        #expect(GardenLayout.hash("") == 0xCBF2_9CE4_8422_2325)
        #expect(GardenLayout.hash("a") == 0xAF63_DC4C_8601_EC8C)
    }

    /// How many columns of a size's grown mushroom are drawn.
    static func width(_ size: MushroomSize) -> Int {
        ThingSprites.mushroom(size).last.map { ThingSpritesTests.width($0.sprite) } ?? 0
    }

    @Test func noTwoInARowOverlapOnAFullLengthGarden() {
        for n in 1...60 {
            let day = "2027-\(n)"
            for commits in [12, 20, 24] {
                let garden = Self.garden(commits, day: day)
                for row in 0...1 {
                    let inRow = garden.filter { $0.row == row }.sorted { $0.x < $1.x }
                    for (a, b) in zip(inRow, inRow.dropFirst()) {
                        // Each stands on its middle column: a's right half and b's left half fit between them.
                        let need = Self.width(a.size) / 2 + (Self.width(b.size) + 1) / 2
                        #expect(b.x - a.x >= need, "\(day), \(commits) commits, row \(row): \(a.x) and \(b.x)")
                    }
                }
            }
        }
    }

    @Test func theNewestIsTheOnePlantedOrGrown() {
        #expect(GardenLayout.newest(commits: 0) == nil)
        #expect(GardenLayout.newest(commits: -1) == nil)
        #expect(GardenLayout.newest(commits: 1) == 1)
        #expect(GardenLayout.newest(commits: 12) == 12)
        #expect(GardenLayout.newest(commits: 13) == 1)
        #expect(GardenLayout.newest(commits: 20) == 8)
        #expect(GardenLayout.newest(commits: 21) == 1)
        #expect(GardenLayout.newest(commits: 24) == 4)
        #expect(GardenLayout.newest(commits: 25) == nil)
    }
}
