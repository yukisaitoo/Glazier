import AppKit
@testable import Switcher
import Testing

@MainActor
@Suite struct AppWindowsViewTests {
    @Test func aStandInIconStaysTheSizeOfAnIconAndTheTileKeepsItsWidth() {
        let box = AppWindowsPanelLayout.thumbnailSize(windowSize: CGSize(width: 1280, height: 800))
        let with = AppWindowsPanelLayout.tile(thumbnailSize: box, buttons: 3)
        let without = AppWindowsPanelLayout.tile(thumbnailSize: box, buttons: 3, hasPicture: false)
        #expect(with.size == without.size)
        #expect(without.picture.width == 86 && without.picture.height == 86)
        #expect(without.picture.midX == with.picture.midX && without.picture.midY == with.picture.midY)
    }

    @Test func aTitleSitsALittleLowerInItsRowAndEndsWhereTheRowDoes() {
        let tile = AppWindowsPanelLayout.tile(thumbnailSize: CGSize(width: 280, height: 175), buttons: 3)
        #expect(tile.title.minY == AppWindowsPanelLayout.tileInset + 1)
        #expect(tile.title.maxY == AppWindowsPanelLayout.tileInset + AppWindowsPanelLayout.titleHeight)
    }

    /// 'g' and 'p' hang below the line, and the largest size is the one whose default line height is too small.
    @Test func aTitlesLayerHoldsAllOfTheFont() {
        for size in SwitcherMetrics.Size.allCases {
            let font = NSFont.systemFont(ofSize: size.fontSize, weight: .medium)
            #expect(NativeLook.titleHeight(of: font) >= font.ascender - font.descender)
        }
    }
}
