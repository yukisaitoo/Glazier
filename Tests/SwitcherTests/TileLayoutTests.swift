import CoreGraphics
@testable import Switcher
import Testing

@Suite struct TileLayoutTests {
    /// Medium on a 1680 by 1050 display: tiles 265 high, a picture box about 383 by 216, tiles at least 189 wide.
    private let metrics = SwitcherMetrics(
        size: .medium, displaySize: CGSize(width: 1680, height: 1050), physicalWidth: nil, titleHeight: 17)

    @Test func aLargeWindowsPictureIsFittedIntoTheBoxAndSetsTheTilesWidth() {
        let layout = TileLayout(.captured(CGSize(width: 1680, height: 1050)), metrics: metrics)
        #expect(layout.picture == CGRect(x: 12, y: 37, width: 346, height: 216))
        #expect(layout.size == CGSize(width: 370, height: 265))
    }

    @Test func theTitleRowHoldsTheIconAndThenTheTitleToTheTilesInset() {
        let layout = TileLayout(.captured(CGSize(width: 1680, height: 1050)), metrics: metrics)
        #expect(layout.icon == CGRect(x: 12, y: 12, width: 20, height: 20))
        #expect(layout.title == CGRect(x: 38, y: 14, width: 320, height: 17))
    }

    @Test func aSmallWindowsPictureIsNotBlownUp() {
        let layout = TileLayout(.captured(CGSize(width: 200, height: 100)), metrics: metrics)
        #expect(layout.picture.size == CGSize(width: 200, height: 100))
        #expect(layout.size.width == 224)
    }

    @Test func aNarrowWindowsTileKeepsTheNarrowestWidthAndCentresThePicture() {
        let layout = TileLayout(.captured(CGSize(width: 100, height: 1000)), metrics: metrics)
        #expect(layout.picture.size == CGSize(width: 22, height: 216))
        #expect(layout.size.width == 189)
        #expect(abs(layout.picture.midX - layout.size.width / 2) <= 0.5)
        #expect(layout.picture.minY == 37)
    }

    @Test func aWideAndLowWindowIsFittedToTheBoxesWidth() {
        let layout = TileLayout(.captured(CGSize(width: 2000, height: 100)), metrics: metrics)
        #expect(layout.picture.width == metrics.pictureBox.width.rounded())
        #expect(layout.picture.height == (100 * metrics.pictureBox.width / 2000).rounded())
    }

    @Test func aPictureThatIsAwaitedTakesTheSameRoomAsThePictureWill() {
        let size = CGSize(width: 1680, height: 1050)
        #expect(TileLayout(.awaited(windowSize: size), metrics: metrics) == TileLayout(.captured(size), metrics: metrics))
    }

    @Test func anIconStandingInIsAboutHalfTheBoxHighAndSitsInTheMiddleOfTheRoom() {
        let layout = TileLayout(.icon, metrics: metrics)
        #expect(layout.picture.size == CGSize(width: 104, height: 104))
        #expect(layout.size.width == 189)
        // The room under the title row is 216 high, so 56 is left over above and below the icon.
        #expect(layout.picture.minY == 93)
    }

    @Test func aWindowOfNoSizeGetsTheIcon() {
        let noSize = TileLayout(.captured(.zero), metrics: metrics)
        #expect(noSize.picture.size == CGSize(width: 104, height: 104))
        #expect(noSize.size == TileLayout(.icon, metrics: metrics).size)
        #expect(TileLayout(.awaited(windowSize: CGSize(width: 0, height: 300)), metrics: metrics).picture.width == 104)
    }

    @Test func aWindowThatOffersTwoButtonsLeavesNoGap() {
        let two = TileLayout(.icon, metrics: metrics, buttons: 2)
        #expect(two.buttons.map(\.minX) == [12, 33])
        // 12 of inset, two buttons of 14 with 7 between, 8 before the icon.
        #expect(two.icon.minX == 55)
    }

    @Test func theWindowButtonsPushTheIconAndTheTitleAlong() {
        let plain = TileLayout(.captured(CGSize(width: 1680, height: 1050)), metrics: metrics)
        let pushed = TileLayout(.captured(CGSize(width: 1680, height: 1050)), metrics: metrics, buttons: 3)
        // Three buttons of 14 with 7 between them, and 8 before the icon.
        #expect(pushed.buttons.map(\.minX) == [12, 33, 54])
        #expect(pushed.buttons.allSatisfy { $0.size == CGSize(width: 14, height: 14) && $0.midY == pushed.icon.midY })
        #expect(plain.buttons.isEmpty)
        #expect(pushed.icon.minX == plain.icon.minX + 64)
        #expect(pushed.title.minX == plain.title.minX + 64)
        #expect(pushed.title.maxX == plain.title.maxX)
        #expect(pushed.picture == plain.picture)
    }
}
