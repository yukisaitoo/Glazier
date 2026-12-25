import CoreGraphics

/// The icon of a running app in the Dock, with the pointer on it.
public struct DesktopDockHover: Sendable, Equatable {
    public let processID: pid_t
    public let bundleIdentifier: String?
    /// Origin at the top left of the main display, as a window's frame.
    public let iconFrame: CGRect
    /// The Dock's whole row of icons, in the same coordinates.
    public let listFrame: CGRect

    public init(processID: pid_t, bundleIdentifier: String?, iconFrame: CGRect, listFrame: CGRect) {
        self.processID = processID
        self.bundleIdentifier = bundleIdentifier
        self.iconFrame = iconFrame
        self.listFrame = listFrame
    }
}
