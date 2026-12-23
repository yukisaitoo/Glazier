import AppKit
@testable import Switcher
import Testing

@Suite struct NativeLookTests {
    /// 'g' and 'p' hang below the line, and the largest size is the one whose default line height is too small.
    @Test func aTitlesLayerHoldsAllOfTheFont() {
        for size in SwitcherMetrics.Size.allCases {
            let font = TileLook.font(ofSize: size.fontSize)
            #expect(NativeLook.titleHeight(of: font) >= font.ascender - font.descender)
        }
    }
}
