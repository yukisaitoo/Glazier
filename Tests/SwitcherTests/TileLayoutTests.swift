import CoreGraphics
@testable import Switcher
import Testing

@Suite struct TileLayoutTests {
    /// Medium on a 1680 by 1050 display: tiles 268 high, a picture box about 389 by 223, tiles at least 190 wide.
    private let metrics = SwitcherMetrics(
        size: .medium, displaySize: CGSize(width: 1680, height: 1050), physicalWidth: nil, titleHeight: 17)

    @Test func aLargeWindowsPictureIsFittedIntoTheBoxAndSetsTheTilesWidth() {
        let layout = TileLayout(.captured(CGSize(width: 1680, height: 1050)), metrics: metrics)
        #expect(layout.picture == CGRect(x: 10, y: 35, width: 357, height: 223))
        #expect(layout.size == CGSize(width: 377, height: 268))
    }

    @Test func theTitleRowHoldsTheIconAndThenTheTitleToTheTilesInset() {
        let layout = TileLayout(.captured(CGSize(width: 1680, height: 1050)), metrics: metrics)
        #expect(layout.icon == CGRect(x: 10, y: 10, width: 20, height: 20))
        #expect(layout.title == CGRect(x: 36, y: 12, width: 331, height: 17))
    }

    @Test func aSmallWindowsPictureIsNotBlownUp() {
        let layout = TileLayout(.captured(CGSize(width: 200, height: 100)), metrics: metrics)
        #expect(layout.picture.size == CGSize(width: 200, height: 100))
        #expect(layout.size.width == 220)
    }

    @Test func aNarrowWindowsTileKeepsTheNarrowestWidthAndCentresThePicture() {
        let layout = TileLayout(.captured(CGSize(width: 100, height: 1000)), metrics: metrics)
        #expect(layout.picture.size == CGSize(width: 22, height: 223))
        #expect(layout.size.width == 190)
        #expect(abs(layout.picture.midX - layout.size.width / 2) <= 0.5)
        #expect(layout.picture.minY == 35)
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
        #expect(layout.picture.size == CGSize(width: 107, height: 107))
        #expect(layout.size.width == 190)
        // The room under the title row is 223 high, so 58 is left over above and below the icon.
        #expect(layout.picture.minY == 93)
    }

    @Test func aWindowOfNoSizeGetsTheIcon() {
        let noSize = TileLayout(.captured(.zero), metrics: metrics)
        #expect(noSize.picture.size == CGSize(width: 107, height: 107))
        #expect(noSize.size == TileLayout(.icon, metrics: metrics).size)
        #expect(TileLayout(.awaited(windowSize: CGSize(width: 0, height: 300)), metrics: metrics).picture.width == 107)
    }

    @Test func aWindowThatOffersTwoButtonsLeavesNoGap() {
        let two = TileLayout(.icon, metrics: metrics, buttons: 2)
        #expect(two.buttons.map(\.minX) == [10, 31])
        // 10 of inset, two buttons of 14 with 7 between, 8 before the icon.
        #expect(two.icon.minX == 53)
    }

    @Test func theWindowButtonsPushTheIconAndTheTitleAlong() {
        let plain = TileLayout(.captured(CGSize(width: 1680, height: 1050)), metrics: metrics)
        let pushed = TileLayout(.captured(CGSize(width: 1680, height: 1050)), metrics: metrics, buttons: 3)
        // Three buttons of 14 with 7 between them, and 8 before the icon.
        #expect(pushed.buttons.map(\.minX) == [10, 31, 52])
        #expect(pushed.buttons.allSatisfy { $0.size == CGSize(width: 14, height: 14) && $0.midY == pushed.icon.midY })
        #expect(plain.buttons.isEmpty)
        #expect(pushed.icon.minX == plain.icon.minX + 64)
        #expect(pushed.title.minX == plain.title.minX + 64)
        #expect(pushed.title.maxX == plain.title.maxX)
        #expect(pushed.picture == plain.picture)
    }

    @Test func aTileShowsThePictureWhenThereIsOne() {
        let picture = TileLayout.Picture(
            capture: CGSize(width: 900, height: 700), windowSize: CGSize(width: 800, height: 600), awaitsPictures: true)
        // The picture's own area, which a sheet can make larger than the window.
        #expect(picture == .captured(CGSize(width: 900, height: 700)))
    }

    @Test func aTileKeepsTheWindowsShapeWhileItsPictureIsToCome() {
        let size = CGSize(width: 800, height: 600)
        #expect(TileLayout.Picture(capture: nil, windowSize: size, awaitsPictures: true) == .awaited(windowSize: size))
    }

    @Test func aTileShowsTheIconAloneWithoutScreenRecordingOrWithoutASize() {
        #expect(TileLayout.Picture(capture: nil, windowSize: CGSize(width: 800, height: 600), awaitsPictures: false) == .icon)
        #expect(TileLayout.Picture(capture: nil, windowSize: nil, awaitsPictures: true) == .icon)
        #expect(TileLayout.Picture(capture: nil, windowSize: .zero, awaitsPictures: true) == .icon)
    }
}
