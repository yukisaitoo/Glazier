import AppKit
import PrivateAPI

/// One display, as plain values, in the coordinates of a window's frame: origin at the top left of the main display.
public struct DesktopDisplay: Sendable, Equatable {
    public let id: CGDirectDisplayID
    public let frame: CGRect
    /// The frame without the menu bar and the Dock.
    public let visibleFrame: CGRect
    /// How many pixels the display has to a point.
    public let scale: CGFloat

    public init(id: CGDirectDisplayID, frame: CGRect, visibleFrame: CGRect, scale: CGFloat = 2) {
        self.id = id
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.scale = scale
    }

    /// The displays as AppKit lists them, the main display first.
    @MainActor static var all: [DesktopDisplay] {
        let screens = NSScreen.screens
        // AppKit puts the origin at the bottom left of the main display, which is the first screen.
        guard let mainHeight = screens.first?.frame.height else { return [] }
        return screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return DesktopDisplay(
                id: id.uint32Value, frame: flipped(screen.frame, mainHeight: mainHeight),
                visibleFrame: flipped(screen.visibleFrame, mainHeight: mainHeight), scale: screen.backingScaleFactor)
        }
    }

    @MainActor static var withActiveMenuBar: CGDirectDisplayID? {
        let displays = all
        guard displays.count > 1, MenuBarDisplayCallIsAvailable(),
            let active = CGSCopyActiveMenuBarDisplayIdentifier(CGSMainConnectionID()) as String? else { return nil }
        return displays.first { identifier(of: $0.id) == active }?.id
    }

    /// The name macOS's Space calls give a display: its UUID.
    public static func identifier(of id: CGDirectDisplayID) -> String? {
        CGDisplayCreateUUIDFromDisplayID(id).flatMap { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String? }
    }

    /// `rect` measured from the other corner of the main display: from its top left when AppKit measured it from the
    /// bottom left, and the other way round. `mainHeight` is the main display's height.
    public static func flipped(_ rect: CGRect, mainHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
