import AppKit
import DesktopModel

/// What the switcher asks of the desktop around it. `live` asks the real one. A preview or a test stands a made-up
/// one in, so the real panel can be looked at and driven with no real window behind it.
@MainActor
public struct SwitcherDesktop {
    /// False when no list may be shown now: Mission Control or App Exposé is up.
    public var prepareToShow: () -> Bool
    public var windows: () -> [DesktopWindow]
    public var hasFrontmostApp: () -> Bool
    /// Brings a window forward. The closure it is given runs once the window's app has been asked to the front.
    public var focus: (CGWindowID, @escaping @MainActor () -> Void) -> Void
    /// Calls the closure after every change to the windows, the focus or a window's picture, until
    /// `stopObserving` is called.
    public var observe: (@escaping @MainActor (DesktopChange) -> Void) -> Void
    public var stopObserving: () -> Void
    /// Whether pictures of windows will come: the app holds Screen Recording.
    public var capturesPictures: () -> Bool = { false }
    /// The window as it was last captured, if it ever was.
    public var picture: (CGWindowID) -> DesktopPicture? = { _ in nil }
    /// Asks for fresh pictures of these windows, in this order, the second argument's first. Returns the windows
    /// a capture was sent for. Each picture is announced through `observe`.
    public var capturePictures: ([CGWindowID], Set<CGWindowID>) -> Set<CGWindowID> = { _, _ in [] }
    /// Tells the desktop whether the panel is up, which is when windows are captured again as they change.
    public var setPictureUiOpen: (Bool) -> Void = { _ in }
    /// Tells the desktop the largest size, in pixels, a picture is shown at.
    public var setPictureMaxPixelSize: (CGSize) -> Void = { _ in }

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
        desktop.capturesPictures = { Desktop.capturesPictures }
        desktop.picture = { Desktop.picture(of: $0) }
        desktop.capturePictures = { Desktop.capturePictures($0, prioritized: $1) }
        desktop.setPictureUiOpen = { Desktop.isPictureUiOpen = $0 }
        desktop.setPictureMaxPixelSize = { Desktop.pictureMaxPixelSize = $0 }
        return desktop
    }
}
