#if DEBUG
import AppKit
import DesktopModel
import ScreenCaptureKit

@MainActor
enum WindowCapture {
    /// A picture of one window, whole, even when other windows cover it. Nil when ScreenCaptureKit lists no
    /// window that matches. See docs/research/live-testing.md "Capturing a window by ID needs Screen Recording" and "A
    /// window can be captured while it is behind other windows".
    static func image(where matches: (SCWindow) -> Bool) async throws -> NSBitmapImageRep? {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let window = content.windows.first(where: matches) else { return nil }
        return try await image(of: window)
    }

    /// A picture of a window already found, for taking many in a row without asking for the window list each time.
    static func image(of window: SCWindow) async throws -> NSBitmapImageRep {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let configuration = SCStreamConfiguration()
        // Pixels per point differ by display: 2 on the built-in screen, 1 on the fixture's virtual display.
        configuration.width = Int(window.frame.width * CGFloat(filter.pointPixelScale))
        configuration.height = Int(window.frame.height * CGFloat(filter.pointPixelScale))
        configuration.showsCursor = false
        return NSBitmapImageRep(cgImage: try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration))
    }

    /// A picture of a piece of the screen as it looks, every window included. `rect` is in AppKit's screen
    /// coordinates. Nil when it is on no display. Needs Screen Recording.
    static func image(ofScreenIn rect: CGRect) async throws -> NSBitmapImageRep? {
        guard let (filter, configuration) = try await pieceOfScreen(rect) else { return nil }
        return NSBitmapImageRep(cgImage: try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration))
    }

    /// What captures a piece of the screen, once or as a stream, at the display's own pixels. `rect` is in AppKit's
    /// screen coordinates. Nil when it is on no display.
    static func pieceOfScreen(_ rect: CGRect) async throws -> (filter: SCContentFilter, configuration: SCStreamConfiguration)? {
        // ScreenCaptureKit measures from the top left of the first screen, AppKit from its bottom left.
        guard let firstScreen = NSScreen.screens.first else { return nil }
        let flipped = DesktopDisplay.flipped(rect, mainHeight: firstScreen.frame.maxY)
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.frame.contains(CGPoint(x: flipped.midX, y: flipped.midY)) }) else {
            return nil
        }
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = flipped.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        configuration.width = Int(rect.width * CGFloat(filter.pointPixelScale))
        configuration.height = Int(rect.height * CGFloat(filter.pointPixelScale))
        configuration.showsCursor = false
        return (filter, configuration)
    }
}
#endif
