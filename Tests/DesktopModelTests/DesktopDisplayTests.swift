import CoreGraphics
@testable import DesktopModel
import Testing

struct DesktopDisplayTests {
    /// Next to a main display of 1440 by 900 points, as AppKit gives each rectangle and as a window's frame has it.
    @Test(arguments: [
        // The main display's visible frame, under a 25 point menu bar and above a 70 point Dock.
        (CGRect(x: 0, y: 70, width: 1440, height: 805), 25),
        // A display above the main one.
        (CGRect(x: -240, y: 900, width: 1920, height: 1080), -1080),
        // A display below it.
        (CGRect(x: 0, y: -1080, width: 1920, height: 1080), 900)
    ] as [(CGRect, CGFloat)])
    func aRectangleIsMeasuredFromTheTopOfTheMainDisplay(appKit: CGRect, top: CGFloat) {
        let flipped = CGRect(x: appKit.minX, y: top, width: appKit.width, height: appKit.height)
        #expect(DesktopDisplay.flipped(appKit, mainHeight: 900) == flipped)
        #expect(DesktopDisplay.flipped(flipped, mainHeight: 900) == appKit)
    }
}
