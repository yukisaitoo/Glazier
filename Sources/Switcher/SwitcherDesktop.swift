import AppKit
import DesktopModel

/// What the switcher and the Dock previews ask of the desktop around them. `live` asks the real one. A preview or
/// a test stands a made-up one in, so the real panel can be looked at and driven with no real window behind it.
@MainActor
public struct SwitcherDesktop {
    /// False when no list may be shown now: Mission Control or App Exposé is up.
    public var prepareToShow: () -> Bool
    public var windows: () -> [DesktopWindow]
    public var hasFrontmostApp: () -> Bool
    /// Asks for a look at every window there is, once the main thread is idle. What it finds comes through `observe`.
    public var rescan: () -> Void = {}
    /// Brings a window forward. The closure it is given runs once the window's app has been asked to the front.
    public var focus: (CGWindowID, @escaping @MainActor () -> Void) -> Void
    /// Calls the closure after every change to the windows, the focus or a window's picture, until
    /// `stopObserving` is called.
    public var observe: (@escaping @MainActor (DesktopChange) -> Void) -> Void
    public var stopObserving: () -> Void
    /// The bundle ID of the app in front, and whether it is in full screen where the user is.
    public var frontAppBundleID: () -> String? = { nil }
    /// Calls the closure whenever the app in front or its focused window may have changed, until the closure it
    /// returns is called.
    public var observeFocus: (@escaping @MainActor () -> Void) -> () -> Void = { _ in {} }
    /// Calls the closure after every change of any kind, until the closure it returns is called. Unlike
    /// `observe`, any number of these stand at once.
    public var observeAll: (@escaping @MainActor (DesktopChange) -> Void) -> () -> Void = { _ in {} }
    /// The Space each display is showing.
    public var visibleSpaces: () -> [UInt64] = { [] }
    /// Asks the Dock to tell of the pointer coming onto and leaving its icons, or to stop.
    public var watchDockHover: (Bool) -> Void = { _ in }
    /// Asks the Dock which icon the pointer is on. The closure gets nil when it is on none of a running app.
    public var readDockHover: (@escaping @MainActor (DesktopDockHover?) -> Void) -> Void = { $0(nil) }
    /// Reads the Dock's red badges again. `observe` hears of a changed one.
    public var refreshDockBadges: () -> Void = {}
    /// Asks the window's app to close it, to minimise it or bring it back, or to make it full screen or not.
    public var perform: (DesktopWindow.Command, CGWindowID) -> Void = { _, _ in }
    /// Asks the app with this process ID to quit as its own Quit item does, or, with true, ends it without
    /// asking. False when the request could not be sent.
    public var quit: (pid_t, Bool) -> Bool = { _, _ in true }
    /// Whether pictures of windows will come: the app holds Screen Recording.
    public var capturesPictures: () -> Bool = { false }
    /// The window as it was last captured, if it ever was.
    public var picture: (CGWindowID) -> DesktopPicture? = { _ in nil }
    /// Asks for fresh pictures of these windows, in this order, the second argument's first. Returns the windows
    /// a capture was sent for. Each picture is announced through `observe`.
    public var capturePictures: ([CGWindowID], Set<CGWindowID>) -> Set<CGWindowID> = { _, _ in [] }
    /// Tells the desktop whether the feature's panel is up, which is when windows are captured again as they change.
    public var setPictureUiOpen: (PictureDemand.Feature, Bool) -> Void = { _, _ in }
    /// Tells the desktop the largest size, in pixels, the feature shows a picture at, or zero when it is off.
    public var setPictureMaxPixelSize: (PictureDemand.Feature, CGSize) -> Void = { _, _ in }

    public init(
        prepareToShow: @escaping () -> Bool = { true }, windows: @escaping () -> [DesktopWindow],
        hasFrontmostApp: @escaping () -> Bool = { true },
        focus: @escaping (CGWindowID, @escaping @MainActor () -> Void) -> Void = { _, fronted in fronted() },
        observe: @escaping (@escaping @MainActor (DesktopChange) -> Void) -> Void = { _ in },
        stopObserving: @escaping () -> Void = {}
    ) {
        self.prepareToShow = prepareToShow
        self.windows = windows
        self.hasFrontmostApp = hasFrontmostApp
        self.focus = focus
        self.observe = observe
        self.stopObserving = stopObserving
    }

    public static var live: SwitcherDesktop {
        var observation: Desktop.Observation?
        var desktop = SwitcherDesktop(
            prepareToShow: { Desktop.prepareToShow() }, windows: { Desktop.windows }, hasFrontmostApp: { Desktop.hasFrontmostApp },
            focus: { id, fronted in
                // A window cannot be brought forward under Mission Control, which has the screen. Show Desktop can.
                let gesture = MissionControl.gesture()
                guard gesture == .none || gesture == .showDesktop, Desktop.focus(id, onFronted: fronted) else { return fronted() }
            },
            observe: { changed in
                observation.map(Desktop.stopObserving)
                observation = Desktop.observe(changed)
            },
            stopObserving: {
                observation.map(Desktop.stopObserving)
                observation = nil
            })
        desktop.rescan = { Desktop.rescanOnceIdle() }
        desktop.frontAppBundleID = { Desktop.frontAppBundleID }
        desktop.observeFocus = { changed in
            let standing = Desktop.observe { if $0 == .focus { changed() } }
            return { Desktop.stopObserving(standing) }
        }
        desktop.observeAll = { changed in
            let standing = Desktop.observe(changed)
            return { Desktop.stopObserving(standing) }
        }
        desktop.visibleSpaces = { Desktop.spaces.visible }
        desktop.watchDockHover = { Desktop.watchesDockHover = $0 }
        desktop.readDockHover = { Desktop.readDockHover($0) }
        desktop.refreshDockBadges = { Desktop.refreshDockBadges() }
        desktop.perform = { Desktop.perform($0, on: $1) }
        desktop.quit = { processID, kills in
            // This app quits the ordinary way: a kill would skip giving Command Tab back to macOS.
            guard processID != ProcessInfo.processInfo.processIdentifier else {
                NSApp.terminate(nil)
                return true
            }
            guard let app = NSRunningApplication(processIdentifier: processID) else { return false }
            return kills ? app.forceTerminate() : app.terminate()
        }
        desktop.capturesPictures = { Desktop.capturesPictures }
        desktop.picture = { Desktop.picture(of: $0) }
        desktop.capturePictures = { Desktop.capturePictures($0, prioritized: $1) }
        desktop.setPictureUiOpen = { Desktop.pictureDemand.setOpen($1, for: $0) }
        desktop.setPictureMaxPixelSize = { Desktop.pictureDemand.setMaxPixelSize($1, for: $0) }
        return desktop
    }
}
