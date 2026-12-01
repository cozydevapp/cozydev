import Testing
@testable import CozyCore

@Suite struct SceneGridTests {
    @Test func roundsUpAndNeverZero() {
        #expect(SceneGrid.pixels(width: 960, height: 600, pointsPerPixel: 2) == (480, 300))
        #expect(SceneGrid.pixels(width: 961, height: 1, pointsPerPixel: 2) == (481, 1))
        #expect(SceneGrid.pixels(width: 0, height: 0, pointsPerPixel: 2) == (1, 1))
    }

    @Test func gridIsInPointsNotPixels() {
        // The function takes points only, so the same 800 × 500 pt window
        // gets the same grid on a 1x and a 2x screen, and each scene pixel
        // covers a whole number of device pixels on both.
        let grid = SceneGrid.pixels(width: 800, height: 500, pointsPerPixel: SceneGrid.pointsPerPixel)
        #expect(grid == (800, 500))
        for scale in [1.0, 2.0] {
            let devicePerScenePixel = SceneGrid.pointsPerPixel * scale
            #expect(devicePerScenePixel == devicePerScenePixel.rounded())
            #expect(Double(grid.width) * devicePerScenePixel == 800 * scale)
            #expect(Double(grid.height) * devicePerScenePixel == 500 * scale)
        }
    }

    @Test func gridIsOnePointManTwo() {
        #expect(SceneGrid.pointsPerPixel == 1)
        #expect(SceneGrid.coarsePointsPerPixel == 2)
        #expect(SceneGrid.manPointsPerPixel == 1)
        #expect(SceneGrid.manScale == 1)
    }

    @Test func coarseCoversTheBaseGrid() {
        for points in 1...999 {
            let side = Double(points)
            let base = SceneGrid.pixels(width: side, height: side, pointsPerPixel: SceneGrid.pointsPerPixel)
            let coarse = SceneGrid.pixels(width: side, height: side, pointsPerPixel: SceneGrid.coarsePointsPerPixel)
            #expect(2 * coarse.width >= base.width, "width \(points) pt")
            #expect(2 * coarse.height >= base.height, "height \(points) pt")
        }
    }
}
