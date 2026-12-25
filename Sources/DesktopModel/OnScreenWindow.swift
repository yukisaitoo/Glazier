import CoreGraphics
import Foundation

/// One window as the window server lists it, whichever process owns it. Unlike a `DesktopWindow` it may be anything
/// that is drawn: a menu, an overlay of macOS, the Dock.
public struct OnScreenWindow: Equatable, Sendable {
    /// Nil when the window server gave none.
    public let windowID: CGWindowID?
    public let ownerName: String?
    public let layer: Int?
    /// Origin at the top left of the main display.
    public let bounds: CGRect?

    public init(windowID: CGWindowID? = nil, ownerName: String?, layer: Int?, bounds: CGRect?) {
        self.windowID = windowID
        self.ownerName = ownerName
        self.layer = layer
        self.bounds = bounds
    }

    /// Every window on screen, front to back. One round trip to the window server, on any thread.
    public static func all() -> [OnScreenWindow] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.map { window in
            OnScreenWindow(
                windowID: window[kCGWindowNumber as String] as? CGWindowID, ownerName: window[kCGWindowOwnerName as String] as? String,
                layer: window[kCGWindowLayer as String] as? Int,
                bounds: (window[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) })
        }
    }
}
