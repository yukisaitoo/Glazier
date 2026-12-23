import CoreGraphics
import Testing
@testable import WindowTracking

struct WindowThumbnailsTests {
    private let box = CGSize(width: 560, height: 360)
    private let window = CGSize(width: 389, height: 188)

    private func isPartial(_ actual: CGSize, area: CGSize?) -> Bool {
        WindowThumbnails.isPartial(actual, windowSize: window, area: area, 2, within: box)
    }

    @Test func aWholePictureIsNotPartialAndAMuchSmallerOneIs() throws {
        let whole = try #require(WindowThumbnails.capturePixelSize(window, 2, within: box))
        #expect(!isPartial(whole, area: nil) && !isPartial(whole, area: window))
        #expect(isPartial(CGSize(width: whole.width / 2, height: whole.height / 2), area: window))
    }

    /// The Save sheet of `CaptureArea`: it makes the picture taller and, in the same box, narrower.
    @Test func aPictureWithASheetHangingPastTheWindowIsWhole() throws {
        let area = CGSize(width: 390, height: 286)
        let whole = try #require(WindowThumbnails.capturePixelSize(area, 2, within: box))
        #expect(isPartial(whole, area: nil))
        #expect(!isPartial(whole, area: area))
    }

    /// The request was queued while the window was being drawn small, so the area is of that size too.
    @Test func aFrameAskedForInTheMiddleOfAnAnimationIsPartialThoughItMatchesItsArea() throws {
        let area = CGSize(width: 100, height: 48)
        #expect(isPartial(try #require(WindowThumbnails.capturePixelSize(area, 2, within: box)), area: area))
    }
}
