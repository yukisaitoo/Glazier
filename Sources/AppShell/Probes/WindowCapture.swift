#if DEBUG
import AppKit
import ScreenCaptureKit

@MainActor
enum WindowCapture {
    /// A picture of one window, whole, even when other windows cover it. Nil when ScreenCaptureKit lists no
    /// window that matches. See docs/research/testing-facts.md "A window can be captured while it is behind other windows".
    static func image(where matches: (SCWindow) -> Bool) async throws -> NSBitmapImageRep? {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let window = content.windows.first(where: matches) else { return nil }
        return try await image(of: window)
    }

    /// A picture of a window already found, for taking many in a row without asking for the window list each time.
    static func image(of window: SCWindow) async throws -> NSBitmapImageRep {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let configuration = SCStreamConfiguration()
        configuration.width = Int(window.frame.width * CGFloat(filter.pointPixelScale))
        configuration.height = Int(window.frame.height * CGFloat(filter.pointPixelScale))
        configuration.showsCursor = false
        return NSBitmapImageRep(cgImage: try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration))
    }
}
#endif
