import CoreGraphics
@testable import DesktopModel
import Testing

struct DesktopDisplayTests {
    @Test func theMainDisplaysVisibleFrameStartsBelowTheMenuBar() {
        // A 1440 by 900 display with a 25 point menu bar and a 70 point Dock at the bottom, as AppKit gives it.
        let visible = CGRect(x: 0, y: 70, width: 1440, height: 805)
        #expect(DesktopDisplay.topLeft(visible, mainHeight: 900) == CGRect(x: 0, y: 25, width: 1440, height: 805))
    }

    @Test func aDisplayAboveTheMainOneHasANegativeTop() {
        let above = CGRect(x: -240, y: 900, width: 1920, height: 1080)
        #expect(DesktopDisplay.topLeft(above, mainHeight: 900) == CGRect(x: -240, y: -1080, width: 1920, height: 1080))
    }

    @Test func aDisplayBelowTheMainOneStartsAtItsHeight() {
        let below = CGRect(x: 0, y: -1080, width: 1920, height: 1080)
        #expect(DesktopDisplay.topLeft(below, mainHeight: 900) == CGRect(x: 0, y: 900, width: 1920, height: 1080))
    }
}
