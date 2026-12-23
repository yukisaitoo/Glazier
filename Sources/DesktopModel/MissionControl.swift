import CoreGraphics
import Foundation

/// Asks the window server which of the window manager's gestures is on screen right now.
public enum MissionControl {
    /// One round trip to the window server on the calling thread, which may be any thread.
    public static func gesture() -> MissionControlOverlay.Gesture {
        gesture(in: surfaces())
    }

    public static func gesture(in surfaces: [MissionControlOverlay.Surface]) -> MissionControlOverlay.Gesture {
        MissionControlOverlay.gesture(surfaces, screenSizes: displaySizes())
    }

    /// Every window on screen, front to back. One round trip to the window server, on any thread.
    public static func surfaces() -> [MissionControlOverlay.Surface] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.map { window in
            MissionControlOverlay.Surface(
                windowID: window[kCGWindowNumber as String] as? CGWindowID, ownerName: window[kCGWindowOwnerName as String] as? String,
                layer: window[kCGWindowLayer as String] as? Int,
                bounds: (window[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
            )
        }
    }

    /// From CoreGraphics and not from `NSScreen`: these are in the same points as a window's bounds, and can be
    /// read on any thread.
    private static func displaySizes() -> [CGSize] {
        var count = UInt32(0)
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return [] }
        return displays.prefix(Int(count)).map { CGDisplayBounds($0).size }
    }
}
