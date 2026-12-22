import CoreGraphics
@testable import Switcher
import Testing

@Suite struct DockBadgeLayoutTests {
    @Test func theBadgeIsSizedFromTheIconAndNeverSmallerThanItCanBeRead() {
        let small = DockBadgeLayout(iconSize: 16)
        #expect(small.height == 11 && small.textHeight == 8 && small.padding == 2)
        let medium = DockBadgeLayout(iconSize: 20)
        #expect(medium.height == 11 && medium.overhang == 1)
        let large = DockBadgeLayout(iconSize: 64)
        #expect(large.height == 28 && large.textHeight == 16 && large.padding == 3)
    }

    @Test func aHugeIconsBadgeStopsGrowingWithItsText() {
        let layout = DockBadgeLayout(iconSize: 128)
        #expect(layout.textHeight == 18)
        // 18 points of text ask for a pill 32 high, less than the 55 the icon would give.
        #expect(layout.height == 32)
    }

    @Test func thePillIsACircleForOneDigitAndGrowsWithMore() {
        let layout = DockBadgeLayout(iconSize: 20)
        #expect(layout.size(textWidth: 5) == CGSize(width: 11, height: 11))
        #expect(layout.size(textWidth: 17.2) == CGSize(width: 22, height: 11))
    }

    @Test func itHangsOverTheIconsTopRightCornerAndGrowsToTheLeft() {
        let layout = DockBadgeLayout(iconSize: 20)
        let icon = CGRect(x: 76, y: 12, width: 20, height: 20)
        #expect(layout.frame(of: CGSize(width: 11, height: 11), onIcon: icon) == CGRect(x: 86, y: 11, width: 11, height: 11))
        #expect(layout.frame(of: CGSize(width: 22, height: 11), onIcon: icon).maxX == 97)
    }

    @Test func aTextLongerThanFourCharactersShowsAsAnEmptyBadge() {
        #expect(DockBadgeLayout.shownText("9999") == "9999")
        #expect(DockBadgeLayout.shownText("12345").isEmpty)
        #expect(DockBadgeLayout.shownText("•") == "•")
    }
}
