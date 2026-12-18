#if DEBUG
import AppKit
import ScreenCaptureKit

@MainActor
enum WindowCapture {
    /// A picture of one window, whole, even when other windows cover it. Nil when ScreenCaptureKit lists no
    /// window that matches. Needs Screen Recording. See docs/research/live-testing.md.
    static func image(where matches: (SCWindow) -> Bool) async throws -> NSBitmapImageRep? {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let window = content.windows.first(where: matches) else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let configuration = SCStreamConfiguration()
        // Pixels per point differ by display: 2 on the built-in screen, 1 on the fixture's virtual display.
        configuration.width = Int(window.frame.width * CGFloat(filter.pointPixelScale))
        configuration.height = Int(window.frame.height * CGFloat(filter.pointPixelScale))
        configuration.showsCursor = false
        return NSBitmapImageRep(cgImage: try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration))
    }
}
#endif
