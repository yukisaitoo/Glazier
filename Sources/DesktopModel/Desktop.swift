import CoreGraphics
import Foundation
import WindowTracking

/// One window, as plain values. An app with no window has none, and neither has a window the tracking holds
/// to be gone or closing though macOS still lists it.
public struct DesktopWindow: Sendable, Equatable {
    public let id: CGWindowID
    public let processID: pid_t
    public let bundleIdentifier: String?
    /// The app's name as the Dock shows it, in the user's language.
    public let appName: String?
    public let title: String
    /// Origin at the top left of the main display, as Accessibility and the window server report it.
    public let frame: CGRect?
    public let spaceIDs: [UInt64]
    public let isMinimized: Bool
    public let isFullscreen: Bool
    public let isOfHiddenApp: Bool
    /// A tab that is not the one its window shows. macOS keeps such a tab as a window of its own.
    public let isInactiveTab: Bool
    /// 0 for the window focused last, counting up.
    public let focusRank: Int
    /// Counts up with each window the tracking comes to know, so the older of two windows has the lower number.
    public let creationOrder: Int
    /// Every window of the tab group this one belongs to, itself included. Empty for a window with no tabs.
    public let tabSiblingIDs: [CGWindowID]

    public init(
        id: CGWindowID, processID: pid_t, bundleIdentifier: String?, appName: String? = nil, title: String, frame: CGRect?,
        spaceIDs: [UInt64], isMinimized: Bool, isFullscreen: Bool, isOfHiddenApp: Bool, isInactiveTab: Bool, focusRank: Int,
        creationOrder: Int = 0, tabSiblingIDs: [CGWindowID] = []
    ) {
        self.id = id
        self.processID = processID
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.title = title
        self.frame = frame
        self.spaceIDs = spaceIDs
        self.isMinimized = isMinimized
        self.isFullscreen = isFullscreen
        self.isOfHiddenApp = isOfHiddenApp
        self.isInactiveTab = isInactiveTab
        self.focusRank = focusRank
        self.creationOrder = creationOrder
        self.tabSiblingIDs = tabSiblingIDs
    }

    init(_ record: TrackingEngine.WindowRecord) {
        self.init(
            id: record.windowID, processID: record.processID, bundleIdentifier: record.bundleIdentifier, appName: record.appName,
            title: record.title, frame: record.frame, spaceIDs: record.spaceIDs, isMinimized: record.isMinimized,
            isFullscreen: record.isFullscreen, isOfHiddenApp: record.isOfHiddenApp, isInactiveTab: record.isInactiveTab,
            focusRank: record.focusRank, creationOrder: record.creationOrder, tabSiblingIDs: record.tabSiblingIDs)
    }
}

public struct DesktopSpaces: Sendable, Equatable {
    /// The Space of the display that has the menu bar focus.
    public let current: UInt64
    /// The Space each display is showing.
    public let visible: [UInt64]
    /// Every Space, in the order Mission Control shows them, display after display.
    public let all: [UInt64]

    public init(current: UInt64, visible: [UInt64], all: [UInt64]) {
        self.current = current
        self.visible = visible
        self.all = all
    }
}

public enum DesktopChange: Sendable, Equatable {
    /// Windows appeared, went, moved, changed Space or changed state.
    case windows
    /// The focused window or the frontmost app changed.
    case focus
}

/// What the app knows about the windows and Spaces on screen. The one place a feature asks.
@MainActor
public enum Desktop {
    /// Names one `observe` call, to end it with `stopObserving`.
    public struct Observation: Sendable, Hashable {
        fileprivate let number: Int
    }

    private static var observers = [Observation: @MainActor (DesktopChange) -> Void]()
    private static var observationCount = 0

    /// Starts tracking windows and Spaces. Call once Accessibility is granted.
    /// False when macOS lacks a private call the tracking needs: then nothing is tracked.
    @discardableResult
    public static func start() -> Bool {
        TrackingEngine.onChange = { change in
            let change: DesktopChange = change == .focus ? .focus : .windows
            for observer in observers.values { observer(change) }
        }
        return TrackingEngine.start()
    }

    /// Calls `handler` on the main thread after every change, many times a second while windows move. It says
    /// what kind of thing changed, not what: read `windows` or `spaces` for that.
    public static func observe(_ handler: @escaping @MainActor (DesktopChange) -> Void) -> Observation {
        observationCount += 1
        let observation = Observation(number: observationCount)
        observers[observation] = handler
        return observation
    }

    public static func stopObserving(_ observation: Observation) {
        observers[observation] = nil
    }

    /// The window the user was in last that a feature can act on now. Never one of this app's own.
    public static func lastFocusedWindow() -> DesktopWindow? {
        LastFocusedWindowResolver.window(
            among: windows, visibleSpaces: spaces.visible, ownProcess: ProcessInfo.processInfo.processIdentifier)
    }

    /// Tells the tracking that this app has just posted a Space switch. Does nothing before `start`.
    public static func spaceSwitchPosted() { TrackingEngine.spaceSwitchPosted() }

    /// Call when a list of windows is about to be shown to the user, then read `windows`.
    /// False while Mission Control or App Exposé is up: they show the windows themselves, and a list over them
    /// would be picked from blind. One round trip to the window server, and a second during a Space change.
    public static func prepareToShow() -> Bool {
        let gesture = MissionControl.gesture()
        guard gesture != .missionControl, gesture != .appExpose else { return false }
        TrackingEngine.prepareToShow()
        return true
    }

    /// Whether some app is in front. Just after login, and when the front app has quit, none is.
    public static var hasFrontmostApp: Bool { TrackingEngine.hasFrontmostApp }

    /// Whether the first inventory of windows after `start` is still under way.
    public static var isDiscovering: Bool { TrackingEngine.isDiscovering }

    /// Asks for a full inventory now. At most one runs per second.
    public static func rescan() { TrackingEngine.rescan() }

    public static var windows: [DesktopWindow] {
        TrackingEngine.windows().map(DesktopWindow.init)
    }

    /// One tracked window, without building the whole list.
    public static func window(_ id: CGWindowID) -> DesktopWindow? {
        TrackingEngine.window(id).map(DesktopWindow.init)
    }

    /// The displays, the main one first.
    public static var displays: [DesktopDisplay] { DesktopDisplay.all }

    /// Runs `body` off the main thread, with the reads and writes it may make on one tracked window. One block
    /// runs at a time per window, and a newer block replaces one that is still waiting, so of several requests
    /// made at once the first and the last run. A block runs once, whatever its calls come back with.
    /// False, with `body` never run, when the window is not tracked or its app has not yet answered for it.
    @discardableResult
    public static func act(on id: CGWindowID, _ body: @escaping @Sendable (WindowAccess) -> Void) -> Bool {
        TrackingEngine.act(on: id) { body(WindowAccess($0)) }
    }

    /// Brings a tracked window forward and gives it the keyboard, going to its Space if it is on another.
    /// `onFronted` runs on the main thread once the window's app has been asked to come forward, and not at all
    /// for a window that could not be focused. False, with nothing done, when the window is not tracked.
    @discardableResult
    public static func focus(_ id: CGWindowID, onFronted: @escaping @MainActor () -> Void = {}) -> Bool {
        TrackingEngine.focus(id, onFronted: onFronted)
    }

    public static var spaces: DesktopSpaces {
        let spaces = TrackingEngine.spaces()
        return DesktopSpaces(current: spaces.current, visible: spaces.visible, all: spaces.all)
    }

    /// The events `handleClickEvent` wants, from a listen-only tap at `.cgAnnotatedSessionEventTap`.
    public nonisolated static var clickEvents: CGEventMask { TrackingEngine.clickEvents }

    /// Takes one event of that tap, on the tap's thread. It names the window a click is about to activate.
    public nonisolated static func handleClickEvent(_ event: CGEvent) { TrackingEngine.handleClickEvent(event) }
}
