import CoreGraphics
@testable import Switcher
import Testing

@Suite struct SwitcherMetricsTests {
    private func metrics(_ size: SwitcherMetrics.Size = .medium, display: CGSize = CGSize(width: 1680, height: 1050)) -> SwitcherMetrics {
        SwitcherMetrics(size: size, displaySize: display, physicalWidth: nil, titleHeight: 17)
    }

    @Test func aLargerSizeHasFewerRowsAndALargerIconAndFont() {
        #expect(SwitcherMetrics.Size.allCases.map { metrics($0).rows } == [4, 3, 2])
        #expect(SwitcherMetrics.Size.allCases.map { metrics($0).iconSize } == [16, 20, 22])
        #expect(SwitcherMetrics.Size.allCases.map { metrics($0).fontSize } == [13, 14, 16])
    }

    @Test func aDisplayStoodOnItsSideHasMoreRows() {
        let portrait = CGSize(width: 1050, height: 1680)
        #expect(SwitcherMetrics.Size.allCases.map { metrics($0, display: portrait).rows } == [7, 6, 5])
    }

    @Test func theGridTakesTheDisplayLessThePanelsPadding() {
        // A display that does not say how wide it is gets nine tenths of its width. The height is always eight tenths.
        #expect(metrics().maxGridWidth == 1480)
        #expect(metrics().maxGridHeight == 808)
    }

    /// The owner's display, on which the widest Large tile is too narrow for a picture of half the panel's height.
    @Test func aWindowTheShapeOfTheDisplayLeavesNoGapUnderItsPicture() {
        for size in SwitcherMetrics.Size.allCases {
            let metrics = metrics(size)
            let picture = TileLayout.fitted(metrics.displaySize, into: metrics.pictureBox)
            #expect(metrics.pictureBox.height - picture.height <= 1, "\(size)")
        }
        #expect(metrics(.large).tileHeight < metrics(.large).maxGridHeight / 2)
    }

    /// Shorter tiles leave room for part of another row, and on a large TV for whole ones.
    @Test func aLongListIsCutOffBetweenTwoRows() {
        let displays: [(CGSize, CGFloat)] = [
            (CGSize(width: 1680, height: 1050), 286), (CGSize(width: 3840, height: 2160), 1320), (CGSize(width: 3440, height: 1440), 800)
        ]
        for (display, millimetres) in displays {
            for size in SwitcherMetrics.Size.allCases {
                let metrics = SwitcherMetrics(size: size, displaySize: display, physicalWidth: millimetres, titleHeight: 17)
                let rowsShown = (metrics.maxGridHeight - SwitcherMetrics.tileSpacing) / (metrics.tileHeight + SwitcherMetrics.tileSpacing)
                #expect(abs(rowsShown - rowsShown.rounded()) < 0.02, "\(display) \(size)")
                #expect(Int(rowsShown.rounded()) >= metrics.rows)
                #expect(metrics.maxGridHeight <= display.height * 0.8 - 32 + 0.5)
            }
        }
    }

    @Test func aVeryWideDisplayDoesNotMakeTheTilesFlat() {
        let wide = metrics(.medium, display: CGSize(width: 3440, height: 1440))
        #expect(wide.pictureBox.width / wide.pictureBox.height < 1.7)
    }

    @Test func theRowsShareTheGridsHeight() {
        for size in SwitcherMetrics.Size.allCases {
            let metrics = metrics(size)
            let used = CGFloat(metrics.rows) * (metrics.tileHeight + SwitcherMetrics.tileSpacing) + SwitcherMetrics.tileSpacing
            #expect(abs(used - metrics.maxGridHeight) <= CGFloat(metrics.rows))
        }
        #expect(metrics().tileHeight == 268)
    }

    @Test func aWideDisplayThatSaysItsWidthGetsANarrowerPanel() {
        let wide = SwitcherMetrics(size: .medium, displaySize: CGSize(width: 3440, height: 1440), physicalWidth: 800, titleHeight: 17)
        #expect(wide.maxGridWidth == (3440 * 0.75 - 32).rounded())
    }

    @Test func aTileIsNeverNarrowerThanItsNarrowestNorWiderThanItsWidest() {
        for size in SwitcherMetrics.Size.allCases {
            let metrics = metrics(size)
            #expect(metrics.minTileWidth > 0 && metrics.minTileWidth <= metrics.maxTileWidth)
            #expect(metrics.maxTileWidth < metrics.maxGridWidth)
        }
    }

    @Test func thePictureBoxIsTheWidestTileLessItsInsetsAndItsTitleRow() {
        let metrics = metrics()
        #expect(metrics.titleRowHeight == 20)
        // The tile's 268, less two insets of 10, the title row of 20 and the 5 under it.
        #expect(metrics.pictureBox.height == 223)
        #expect(metrics.pictureBox.width == metrics.maxTileWidth - 20)
    }

    @Test func aTitleTallerThanTheIconSetsTheTitleRowsHeight() {
        let metrics = SwitcherMetrics(size: .small, displaySize: CGSize(width: 1680, height: 1050), physicalWidth: nil, titleHeight: 19)
        #expect(metrics.titleRowHeight == 19)
    }
}
