import CoreGraphics
@testable import Switcher
import Testing

@Suite struct TileRowResolverTests {
    /// Three rows in a grid 600 wide: three tiles, two wide tiles, one tile in the middle.
    private let rows = [[0, 1, 2], [3, 4], [5]]
    private let frames = [
        CGRect(x: 0, y: 0, width: 200, height: 100), CGRect(x: 200, y: 0, width: 200, height: 100),
        CGRect(x: 400, y: 0, width: 200, height: 100), CGRect(x: 0, y: 100, width: 300, height: 100),
        CGRect(x: 300, y: 100, width: 300, height: 100), CGRect(x: 200, y: 200, width: 200, height: 100)
    ]

    private func move(from index: Int, _ rowStep: Int, wraps: Bool = true) -> Int? {
        TileRowResolver.index(from: index, rowStep: rowStep, in: .init(rows: rows, frames: frames, width: 600), wraps: wraps)
    }

    @Test func downGoesToTheTileUnderTheMiddleOfThisOne() {
        #expect(move(from: 0, 1) == 3)
        #expect(move(from: 2, 1) == 4)
        #expect(move(from: 3, 1) == 5)
    }

    @Test func upGoesToTheTileOverTheMiddleOfThisOne() {
        #expect(move(from: 3, -1) == 0)
        #expect(move(from: 4, -1) == 2)
        #expect(move(from: 5, -1) == 3)
    }

    @Test func aRowWithNothingOverOrUnderGivesItsNearestEnd() {
        let narrow = [[0], [1]]
        let frames = [CGRect(x: 500, y: 0, width: 100, height: 100), CGRect(x: 0, y: 100, width: 100, height: 100)]
        let grid = TileRowResolver.Grid(rows: narrow, frames: frames, width: 600)
        #expect(TileRowResolver.index(from: 0, rowStep: 1, in: grid, wraps: true) == 1)
        #expect(TileRowResolver.index(from: 1, rowStep: -1, in: grid, wraps: true) == 0)
    }

    @Test func pastTheLastRowTheMoveGoesAroundToTheFirst() {
        #expect(move(from: 5, 1) == 1)
        #expect(move(from: 0, -1) == 5)
    }

    @Test func aMoveThatMayNotWrapStopsAtTheEdge() {
        #expect(move(from: 5, 1, wraps: false) == nil)
        #expect(move(from: 1, -1, wraps: false) == nil)
        #expect(move(from: 1, 1, wraps: false) == 3)
    }

    @Test func oneRowHasNowhereToGo() {
        let frames = Array(self.frames.prefix(3))
        let grid = TileRowResolver.Grid(rows: [[0, 1, 2]], frames: frames, width: 600)
        #expect(TileRowResolver.index(from: 1, rowStep: 1, in: grid, wraps: true) == nil)
    }

    @Test func aTileThatIsNotInTheGridGoesNowhere() {
        #expect(move(from: 9, 1) == nil)
    }
}
