import CoreGraphics

/// The engine's calls out to whatever uses it. In AltTab these went straight into the switcher. Here each is a
/// closure that does nothing until `DesktopModel` sets it. Every one is called on the main thread.
enum TrackingHooks {
    /// Windows changed in a way an open UI should repaint for. The windows are the ones whose picture is stale,
    /// which may be none. `immediately` asks for the repaint without the usual coalescing. `TrackingEngine` leaves
    /// it unused: a focus change is also announced through `focusedWindowChanged`, and the switcher repaints
    /// promptly for that.
    static var windowsChanged: (_ stale: [Window], _ immediately: Bool) -> Void = { _, _ in }
    /// The focused window or the frontmost app may have changed. One of the two is given.
    static var focusedWindowChanged: (_ window: Window?, _ application: Application?) -> Void = { _, _ in }
    /// A window that is not ours was created, destroyed, ordered in or ordered out. Mission Control and App
    /// Exposé show as such windows, so this is the moment to look for them again.
    static var surfacesChanged: () -> Void = {}
    /// The pointer went onto an icon of the Dock, or off one.
    static var dockHoverChanged: () -> Void = {}
    /// A capture of this window landed and is now its picture.
    static var pictureArrived: (CGWindowID) -> Void = { _ in }
}
