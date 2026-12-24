@testable import Switcher
import XCTest

final class AppWindowsPanelLayoutTests: XCTestCase {
    private let box = CGSize(width: 280, height: 180)
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    // MARK: - Thumbnail size

    func testLandscapeWindowFillsTheBoxHeight() {
        XCTAssertEqual(AppWindowsPanelLayout.thumbnailSize(windowSize: CGSize(width: 1200, height: 900)), CGSize(width: 240, height: 180))
    }

    func testVeryWideWindowIsLimitedByTheBoxWidth() {
        XCTAssertEqual(AppWindowsPanelLayout.thumbnailSize(windowSize: CGSize(width: 2800, height: 900)), CGSize(width: 280, height: 90))
    }

    func testPortraitWindowKeepsItsAspectRatio() {
        XCTAssertEqual(AppWindowsPanelLayout.thumbnailSize(windowSize: CGSize(width: 600, height: 1200)), CGSize(width: 90, height: 180))
    }

    func testUnknownOrEmptySizeGetsTheWholeBox() {
        XCTAssertEqual(AppWindowsPanelLayout.thumbnailSize(windowSize: nil), box)
        XCTAssertEqual(AppWindowsPanelLayout.thumbnailSize(windowSize: CGSize(width: 0, height: 500)), box)
    }

    // MARK: - Tile width

    func testVeryNarrowThumbnailGetsTheMinimumTileWidth() {
        XCTAssertEqual(AppWindowsPanelLayout.minTileWidth, 86)
        XCTAssertEqual(AppWindowsPanelLayout.tileWidth(thumbnailWidth: 50), 98)
    }

    /// A FaceTime call's window is portrait: its thumbnail is 108pt wide, and the tile only adds its insets.
    func testPortraitThumbnailSetsTheTileWidth() {
        let thumbnail = AppWindowsPanelLayout.thumbnailSize(windowSize: CGSize(width: 600, height: 1000))
        XCTAssertEqual(thumbnail.width, 108)
        XCTAssertEqual(AppWindowsPanelLayout.tileWidth(thumbnailWidth: thumbnail.width), 120)
    }

    func testWideThumbnailSetsTheTileWidth() {
        XCTAssertEqual(AppWindowsPanelLayout.tileWidth(thumbnailWidth: 240), 252)
    }

    // MARK: - Placement beside the Dock

    private func origin(_ size: CGSize = CGSize(width: 400, height: 300), beside item: CGRect, _ edge: DockEdge) -> CGPoint {
        AppWindowsPanelLayout.panelOrigin(panelSize: size, anchor: .dockItem(item: item, edge: edge, gap: 10, screen: screen))
    }

    func testBottomDockCentersAboveTheIcon() {
        let item = CGRect(x: 700, y: 0, width: 60, height: 60)
        XCTAssertEqual(origin(beside: item, .bottom), CGPoint(x: 530, y: 70))
    }

    func testBottomDockIconNearTheEdgeIsClampedToTheScreen() {
        let item = CGRect(x: 10, y: 0, width: 60, height: 60)
        XCTAssertEqual(origin(beside: item, .bottom), CGPoint(x: 0, y: 70))
    }

    func testLeftDockOpensToTheRight() {
        let item = CGRect(x: 0, y: 400, width: 60, height: 60)
        XCTAssertEqual(origin(beside: item, .left), CGPoint(x: 70, y: 280))
    }

    func testRightDockOpensToTheLeft() {
        let item = CGRect(x: 1380, y: 400, width: 60, height: 60)
        XCTAssertEqual(origin(beside: item, .right), CGPoint(x: 970, y: 280))
    }

    func testPanelLargerThanTheScreenSticksToItsTopLeft() {
        let item = CGRect(x: 700, y: 0, width: 60, height: 60)
        XCTAssertEqual(origin(CGSize(width: 2000, height: 1000), beside: item, .bottom), CGPoint(x: 0, y: -100))
    }

    func testWithoutADockIconItIsCenteredOnItsOwnScreen() {
        let second = CGRect(x: 1440, y: -200, width: 1920, height: 1080)
        let origin = AppWindowsPanelLayout.panelOrigin(panelSize: CGSize(width: 400, height: 300), anchor: .centered(screen: second))
        XCTAssertEqual(origin, CGPoint(x: 2200, y: 190))
    }

    // MARK: - Height limit

    /// 252pt tiles at a 1152pt grid width: 4 per row (8 + 4 × 260 = 1048; a 5th would end at 1308).
    private let tile = CGFloat(252)
    private let gridWidth = CGFloat(1152)
    private var rowHeight: CGFloat { AppWindowsPanelLayout.tileHeight + AppWindowsPanelLayout.gridPadding }

    private func heightFor(rows: Int) -> CGFloat { AppWindowsPanelLayout.gridPadding + CGFloat(rows) * rowHeight }

    func testExactFitShowsEveryWindowWithNoLabel() {
        let grid = AppWindowsPanelLayout.grid(widths: Array(repeating: tile, count: 12), widthMax: gridWidth, heightMax: heightFor(rows: 3))
        XCTAssertEqual(grid.shownCount, 12)
        XCTAssertEqual(grid.hiddenCount, 0)
        XCTAssertEqual(grid.layout.rows.count, 3)
    }

    func testOneRowTooManyGivesTheLastKeptSlotToTheLabel() {
        let grid = AppWindowsPanelLayout.grid(
            widths: Array(repeating: tile, count: 12), widthMax: gridWidth, heightMax: heightFor(rows: 3) - 1)
        XCTAssertEqual(grid.shownCount, 7)
        XCTAssertEqual(grid.hiddenCount, 5)
        XCTAssertEqual(grid.layout.origins.count, 8)
        XCTAssertEqual(grid.layout.rows.count, 2)
        XCTAssertEqual(grid.layout.origins.last, CGPoint(x: 8 + 3 * (tile + 8), y: 8 + rowHeight))
    }

    func testHiddenCountIsEveryWindowThatDidNotFit() {
        let grid = AppWindowsPanelLayout.grid(widths: Array(repeating: tile, count: 30), widthMax: gridWidth, heightMax: heightFor(rows: 2))
        XCTAssertEqual(grid.shownCount, 7)
        XCTAssertEqual(grid.hiddenCount, 23)
    }

    func testGridNeverTallerThanItsRoom() {
        for height in stride(from: heightFor(rows: 1), through: 1200, by: 37) {
            let grid = AppWindowsPanelLayout.grid(widths: Array(repeating: tile, count: 40), widthMax: gridWidth, heightMax: height)
            XCTAssertLessThanOrEqual(grid.layout.maxY, height)
        }
    }

    func testNarrowLabelNeverStartsANewRow() {
        let widths: [CGFloat] = [172, 292, 172, 292, 172, 292, 172, 292]
        let grid = AppWindowsPanelLayout.grid(widths: widths, widthMax: 1000, heightMax: heightFor(rows: 1))
        XCTAssertEqual(grid.layout.rows, [[0, 1, 2, 3]])
        XCTAssertEqual(grid.shownCount, 3)
        XCTAssertEqual(grid.hiddenCount, 5)
    }

    func testAtLeastOneWindowOnAScreenShorterThanOneRow() {
        let grid = AppWindowsPanelLayout.grid(widths: Array(repeating: tile, count: 6), widthMax: gridWidth, heightMax: 100)
        XCTAssertEqual(AppWindowsPanelLayout.maxRows(heightMax: 100), 1)
        XCTAssertEqual(grid.shownCount, 3)
        XCTAssertEqual(grid.hiddenCount, 3)
    }

    /// With room for one row, the one window kept (292pt) and the label (98pt) share it only in 8 + 292 + 8 + 98 + 8
    /// = 414pt of grid: 80% of a 517.5pt screen. Below that the label takes a second row.
    func testNarrowScreenWithRoomForOneRowPutsTheLabelOnASecondRow() {
        XCTAssertEqual(AppWindowsPanelLayout.overflowTileWidth, 98)
        let narrow = AppWindowsPanelLayout.grid(widths: [292, 292], widthMax: 413, heightMax: heightFor(rows: 1))
        XCTAssertEqual(narrow.layout.rows, [[0], [1]])
        XCTAssertEqual(narrow.shownCount, 1)
        XCTAssertEqual(narrow.hiddenCount, 1)
        XCTAssertEqual(narrow.layout.maxY, heightFor(rows: 2))
        let wide = AppWindowsPanelLayout.grid(
            widths: [292, 292], widthMax: 518 * AppWindowsPanelLayout.maxWidthRatio, heightMax: heightFor(rows: 1))
        XCTAssertEqual(wide.layout.rows, [[0, 1]])
    }

    /// The two-row panel above is taller than its 426pt room above a bottom Dock, so it is moved down over the icon.
    func testNarrowScreenTwoRowPanelOverlapsABottomDockIcon() {
        let item = CGRect(x: 220, y: 4, width: 60, height: 66)
        let visible = CGRect(x: 0, y: 4, width: 500, height: 500)
        let anchor = AppWindowsPanelAnchor.dockItem(item: item, edge: .bottom, gap: 8, screen: visible)
        let grid = AppWindowsPanelLayout.grid(
            widths: [292, 292], widthMax: visible.width * AppWindowsPanelLayout.maxWidthRatio,
            heightMax: AppWindowsPanelLayout.heightMax(anchor: anchor))
        XCTAssertEqual(grid.layout.maxY, heightFor(rows: 2))
        let origin = AppWindowsPanelLayout.panelOrigin(panelSize: CGSize(width: grid.layout.maxX, height: grid.layout.maxY), anchor: anchor)
        XCTAssertEqual(origin.y, visible.maxY - grid.layout.maxY)
        XCTAssertLessThan(origin.y, item.maxY)
    }

    func testBottomDockRoomStartsAboveTheIcon() {
        let item = CGRect(x: 700, y: 4, width: 60, height: 66)
        let anchor = AppWindowsPanelAnchor.dockItem(item: item, edge: .bottom, gap: 8, screen: CGRect(x: 0, y: 4, width: 1440, height: 871))
        XCTAssertEqual(AppWindowsPanelLayout.heightMax(anchor: anchor), 875 - 78)
    }

    func testWidthLimitIsAShareOfTheScreenWidth() {
        XCTAssertEqual(AppWindowsPanelLayout.widthMax(anchor: .centered(screen: screen)), 1152)
        XCTAssertEqual(AppWindowsPanelLayout.widthMax(anchor: .dockItem(item: .zero, edge: .left, gap: 8, screen: screen)), 1152)
    }

    func testBottomDockPanelNeverReachesTheIcon() {
        let item = CGRect(x: 700, y: 4, width: 60, height: 66)
        let visible = CGRect(x: 0, y: 4, width: 1440, height: 871)
        let anchor = AppWindowsPanelAnchor.dockItem(item: item, edge: .bottom, gap: 8, screen: visible)
        let grid = AppWindowsPanelLayout.grid(
            widths: Array(repeating: tile, count: 40), widthMax: gridWidth, heightMax: AppWindowsPanelLayout.heightMax(anchor: anchor))
        let origin = AppWindowsPanelLayout.panelOrigin(panelSize: CGSize(width: grid.layout.maxX, height: grid.layout.maxY), anchor: anchor)
        XCTAssertEqual(origin.y, item.maxY + 8)
        XCTAssertLessThanOrEqual(origin.y + grid.layout.maxY, visible.maxY)
    }

    /// One portrait window: the panel is its 120pt tile plus the grid padding, with no margin beside it.
    func testOnePortraitWindowPanelHugsItsTile() {
        let grid = AppWindowsPanelLayout.grid(widths: [120], widthMax: gridWidth, heightMax: heightFor(rows: 1))
        XCTAssertEqual(grid.layout.maxX, 8 + 120 + 8)
        XCTAssertEqual(grid.layout.origins, [CGPoint(x: 8, y: 8)])
    }

    func testSideDocksAndCenteredUseTheWholeHeight() {
        let item = CGRect(x: 0, y: 400, width: 60, height: 60)
        XCTAssertEqual(AppWindowsPanelLayout.heightMax(anchor: .dockItem(item: item, edge: .left, gap: 8, screen: screen)), 900)
        XCTAssertEqual(AppWindowsPanelLayout.heightMax(anchor: .dockItem(item: item, edge: .right, gap: 8, screen: screen)), 900)
        XCTAssertEqual(AppWindowsPanelLayout.heightMax(anchor: .centered(screen: screen)), 900)
    }

    // MARK: - One tile

    /// The row: 6 of inset, a title row of 18, and the same buttons and gap as the switcher's.
    func testWindowButtonsStartTheTitleRowAsInTheSwitcher() {
        let tile = AppWindowsPanelLayout.tile(thumbnailSize: CGSize(width: 280, height: 175), buttons: 3, pictureSize: nil)
        XCTAssertEqual(tile.buttons, [6, 27, 48].map { CGRect(x: $0, y: 8, width: 14, height: 14) })
        XCTAssertEqual(tile.icon, CGRect(x: 70, y: 7, width: 16, height: 16))
        let none = AppWindowsPanelLayout.tile(thumbnailSize: CGSize(width: 280, height: 175), buttons: 0, pictureSize: nil)
        XCTAssertTrue(none.buttons.isEmpty)
        XCTAssertEqual(none.icon.minX, 6)
    }

    func testStandInIconStaysTheSizeOfAnIconAndTheTileKeepsItsWidth() {
        let box = AppWindowsPanelLayout.thumbnailSize(windowSize: CGSize(width: 1280, height: 800))
        let with = AppWindowsPanelLayout.tile(thumbnailSize: box, buttons: 3, pictureSize: box)
        let without = AppWindowsPanelLayout.tile(thumbnailSize: box, buttons: 3, pictureSize: nil)
        XCTAssertEqual(with.size, without.size)
        XCTAssertEqual(without.picture.width, 86)
        XCTAssertEqual(without.picture.height, 86)
        XCTAssertEqual(without.picture.midX, with.picture.midX)
        XCTAssertEqual(without.picture.midY, with.picture.midY)
    }

    /// The measured case of `CaptureArea`: a small TextEdit window with its Save sheet hanging below it.
    func testPictureWithASheetKeepsItsOwnShape() {
        let window = CGSize(width: 389, height: 188), capture = CGSize(width: 390, height: 286)
        let thumbnail = AppWindowsPanelLayout.thumbnailSize(windowSize: window)
        let size = AppWindowsPanelLayout.pictureSize(capture, windowSize: window)
        XCTAssertEqual(thumbnail, CGSize(width: 280, height: 135))
        XCTAssertEqual(size, CGSize(width: 245, height: 180))
        let tile = AppWindowsPanelLayout.tile(thumbnailSize: thumbnail, buttons: 3, pictureSize: size)
        // The window says how wide the tile is, and the picture is in the middle of it.
        XCTAssertEqual(tile.size, AppWindowsPanelLayout.tile(thumbnailSize: thumbnail, buttons: 3, pictureSize: thumbnail).size)
        XCTAssertEqual(tile.picture, CGRect(x: 24, y: 28, width: 245, height: 180))
    }

    /// A narrow window's thumbnail is rounded to whole points, and fitting it a second time would lose one.
    func testPictureOfTheWindowAloneIsAsLargeAsItsThumbnail() {
        for size in [CGSize(width: 1280, height: 800), CGSize(width: 149, height: 1200), CGSize(width: 389, height: 188)] {
            XCTAssertEqual(AppWindowsPanelLayout.pictureSize(size, windowSize: size), AppWindowsPanelLayout.thumbnailSize(windowSize: size))
        }
    }

    func testTitleSitsALittleLowerInItsRowAndEndsWhereTheRowDoes() {
        let tile = AppWindowsPanelLayout.tile(thumbnailSize: CGSize(width: 280, height: 175), buttons: 3, pictureSize: nil)
        XCTAssertEqual(tile.title.minY, AppWindowsPanelLayout.tileInset + 1)
        XCTAssertEqual(tile.title.maxY, AppWindowsPanelLayout.tileInset + AppWindowsPanelLayout.titleHeight)
    }
}
