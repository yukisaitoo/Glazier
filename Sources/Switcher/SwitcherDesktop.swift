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
    /// Calls the closure after every change to the windows or the focus, until `stopObserving` is called.
    public var observe: (@escaping @MainActor () -> Void) -> Void
    public var stopObserving: () -> Void

    public init(
        prepareToShow: @escaping () -> Bool = { true }, windows: @escaping () -> [DesktopWindow],
        hasFrontmostApp: @escaping () -> Bool = { true },
        focus: @escaping (CGWindowID, @escaping @MainActor () -> Void) -> Void = { _, fronted in fronted() },
        observe: @escaping (@escaping @MainActor () -> Void) -> Void = { _ in }, stopObserving: @escaping () -> Void = {}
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
        return SwitcherDesktop(
            prepareToShow: { Desktop.prepareToShow() }, windows: { Desktop.windows }, hasFrontmostApp: { Desktop.hasFrontmostApp },
            focus: { id, fronted in
                // A window cannot be brought forward under Mission Control, which has the screen. Show Desktop can.
                let gesture = MissionControl.gesture()
                guard gesture == .none || gesture == .showDesktop, Desktop.focus(id, onFronted: fronted) else { return fronted() }
            },
            observe: { changed in
                observation.map(Desktop.stopObserving)
                observation = Desktop.observe { _ in changed() }
            },
            stopObserving: {
                observation.map(Desktop.stopObserving)
                observation = nil
            })
    }
}
