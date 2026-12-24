@testable import Switcher
import XCTest

final class TileGridLayoutTests: XCTestCase {
    private let padding = CGFloat(5)
    private let tileHeight = CGFloat(100)

    private func layout(_ widths: [CGFloat], widthMax: CGFloat) -> TileGridLayout.Result {
        TileGridLayout.compute(TileGridLayout.Input(widths: widths, tileHeight: tileHeight,
            widthMax: widthMax, padding: padding))
    }

    // MARK: - One row

    func testTilesAdvanceByTheirOwnWidthPlusPadding() {
        let result = layout([40, 40], widthMax: 100)
        XCTAssertEqual(result.origins, [CGPoint(x: 5, y: 5), CGPoint(x: 50, y: 5)])
        XCTAssertEqual(result.rows, [[0, 1]])
        XCTAssertEqual(result.maxX, 95)
        XCTAssertEqual(result.maxY, 110)
    }

    func testEmptyGridStillReservesOneRow() {
        let result = layout([], widthMax: 100)
        XCTAssertEqual(result.origins, [])
        XCTAssertEqual(result.rows, [[]])
        XCTAssertEqual(result.maxX, 0)
        XCTAssertEqual(result.maxY, 110)
    }

    func testSingleTileFillsTheGridExactly() {
        let result = layout([90], widthMax: 100)
        XCTAssertEqual(result.rows, [[0]])
        XCTAssertEqual(result.maxX, 100)
    }

    // MARK: - Wrapping

    func testATileThatWouldCrossTheEdgeStartsANewRow() {
        let result = layout([40, 40, 40], widthMax: 100)
        XCTAssertEqual(result.origins, [CGPoint(x: 5, y: 5), CGPoint(x: 50, y: 5), CGPoint(x: 5, y: 110)])
        XCTAssertEqual(result.rows, [[0, 1], [2]])
        XCTAssertEqual(result.maxX, 95)
        XCTAssertEqual(result.maxY, 215)
    }

    func testEachRowIsOneTileHeightPlusPaddingBelowTheLast() {
        let result = layout([90, 90, 90, 90], widthMax: 100)
        XCTAssertEqual(result.origins.map { $0.y }, [5, 110, 215, 320])
        XCTAssertEqual(result.rows, [[0], [1], [2], [3]])
        XCTAssertEqual(result.maxY, 425)
    }

    func testSingleTileWiderThanTheGrid() {
        let result = layout([200], widthMax: 100)
        XCTAssertEqual(result.rows, [[], [0]])
        XCTAssertEqual(result.origins, [CGPoint(x: 5, y: 110)])
        XCTAssertEqual(result.maxX, 210)
    }

    func testALoneTileOnALaterRowWiderThanRowOneWidensTheGrid() {
        XCTAssertEqual(layout([100, 950], widthMax: 1000).maxX, 960)
    }

    // MARK: - Centering

    func testAFullRowIsNotMoved() {
        let offsets = TileGridLayout.centeringOffsets(rowWidths: [[40, 40]], padding: padding, within: 95)
        XCTAssertEqual(offsets, [0])
    }

    func testAShortRowIsCentered() {
        let offsets = TileGridLayout.centeringOffsets(rowWidths: [[40, 40], [40]], padding: padding, within: 95)
        XCTAssertEqual(offsets, [0, 23])
    }

    func testAnEmptyRowGetsNoOffset() {
        let offsets = TileGridLayout.centeringOffsets(rowWidths: [[], [40]], padding: padding, within: 95)
        XCTAssertEqual(offsets, [0, 23])
    }

    func testARowWiderThanTheSpaceIsNotPulledBack() {
        let offsets = TileGridLayout.centeringOffsets(rowWidths: [[400]], padding: padding, within: 95)
        XCTAssertEqual(offsets, [0])
    }
}
