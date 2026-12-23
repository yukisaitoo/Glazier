import AppKit

/// One display, as plain values, in the coordinates of a window's frame: origin at the top left of the main display.
public struct DesktopDisplay: Sendable, Equatable {
    public let id: CGDirectDisplayID
    public let frame: CGRect
    /// The frame without the menu bar and the Dock.
    public let visibleFrame: CGRect

    public init(id: CGDirectDisplayID, frame: CGRect, visibleFrame: CGRect) {
        self.id = id
        self.frame = frame
        self.visibleFrame = visibleFrame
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
                visibleFrame: flipped(screen.visibleFrame, mainHeight: mainHeight))
        }
    }

    /// `rect` measured from the other corner of the main display: from its top left when AppKit measured it from the
    /// bottom left, and the other way round. `mainHeight` is the main display's height.
    public static func flipped(_ rect: CGRect, mainHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
