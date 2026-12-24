import CoreGraphics

/// What the engine's parts report to its front door. `TrackingEngine.start` sets every closure, and each does
/// nothing until then. Every one is called on the main thread.
enum TrackingHooks {
    /// Windows changed in a way an open UI should repaint for. The windows are the ones whose picture is stale,
    /// which may be none. `immediately` asks for the repaint without the usual coalescing. `TrackingEngine` leaves
    /// it unused: a focus change is also announced through `focusedWindowChanged`, and the switcher repaints
    /// promptly for that.
    static var windowsChanged: (_ stale: [Window], _ immediately: Bool) -> Void = { _, _ in }
    /// The focused window or the frontmost app may have changed.
    static var focusedWindowChanged: () -> Void = {}
    /// The pointer went onto an icon of the Dock, or off one.
    static var dockHoverChanged: () -> Void = {}
    /// A capture of this window landed and is now its picture.
    static var pictureArrived: (CGWindowID) -> Void = { _ in }
    /// A capture that was asked for will bring no picture.
    static var pictureFailed: (CGWindowID) -> Void = { _ in }
}
