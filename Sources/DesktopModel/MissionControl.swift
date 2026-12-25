import CoreGraphics
import Foundation

/// Asks the window server which of the window manager's gestures is on screen right now.
public enum MissionControl {
    public enum Gesture: Equatable, Sendable {
        case none
        case missionControl
        case appExpose
        case showDesktop
    }

    /// The process name the window server records as the owner of the windows a gesture draws. It is not localized.
    public static let windowManagerProcessName = "WindowManager"

    /// One round trip to the window server on the calling thread, which may be any thread.
    public static func gesture() -> Gesture {
        gesture(in: OnScreenWindow.all())
    }

    /// `windows` is every window on screen.
    public static func gesture(in windows: [OnScreenWindow]) -> Gesture {
        MissionControlResolver.gesture(windows, screenSizes: displaySizes())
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
