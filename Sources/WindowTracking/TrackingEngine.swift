import Cocoa
import PrivateAPI

/// The engine's front door, and the only public thing in this module. Everything is on the main thread, where
/// the engine keeps its state, except the two members for the click tap.
@MainActor
public enum TrackingEngine {
    /// One tracked window, as values. An app with no window has no record, and neither has a window the engine
    /// holds to be gone though macOS still lists it.
    public struct WindowRecord: Sendable, Equatable {
        public let windowID: CGWindowID
        public let processID: pid_t
        public let bundleIdentifier: String?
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
    }

    public struct SpacesRecord: Sendable, Equatable {
        /// The Space of the display that has the menu bar focus.
        public let current: UInt64
        /// The Space each display is showing.
        public let visible: [UInt64]
        /// Every Space, in the order Mission Control shows them, display after display.
        public let all: [UInt64]
    }

    public enum Change: Sendable, Equatable {
        /// Windows appeared, went, moved, changed Space or changed state.
        case windows
        /// The focused window or the frontmost app changed.
        case focus
    }

    /// Called on every change, on the main thread. One listener: `DesktopModel` hands changes on to the rest.
    public static var onChange: @MainActor (Change) -> Void = { _ in }

    private static var isStarted = false

    /// Starts tracking. Needs the Accessibility permission, a running `NSApplication` and at least one screen.
    /// False, with nothing started, when macOS lacks one of the private calls the engine makes.
    /// Nothing is undone at quit: the window server and Accessibility drop a process's registrations with it.
    @discardableResult
    public static func start() -> Bool {
        guard !isStarted else { return true }
        guard WindowTrackingCallsAreAvailable(), SpaceCallsAreAvailable() else {
            Logger.error { "window tracking not started: a private call is missing" }
            return false
        }
        isStarted = true
        TrackingHooks.windowsChanged = { _, _ in MainActor.assumeIsolated { onChange(.windows) } }
        TrackingHooks.focusedWindowChanged = { _, _ in MainActor.assumeIsolated { onChange(.focus) } }
        BackgroundWork.start()
        AXUIElement.setGlobalTimeout()
        WindowServerEvents.observe()
        Spaces.refresh()
        Screens.refresh()
        ScreensEvents.observe()
        ScreenLockEvents.observe()
        SleepWakeEvents.observe()
        Applications.initialDiscovery()
        // The one full inventory at launch. It needs the Space list read above, and is put off a beat so that
        // it does not compete with the rest of launch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Applications.manuallyRefreshAllWindows() }
        Logger.info { "window tracking started" }
        return true
    }

    /// The app posted a Space switch. Window events count as part of a Space change from now, not only from the
    /// window server's announcement, which can come 0.4 seconds later. Does nothing before `start`.
    public static func spaceSwitchPosted() {
        guard isStarted else { return }
        WindowServerEvents.spaceSwitchPosted()
    }

    /// Whether the first inventory, or the look at a window it found, is still under way.
    public static var isDiscovering: Bool { WindowSurfaceInventory.isDiscoveryPending }

    /// Asks for a full inventory now. At most one runs per second.
    public static func rescan() { Applications.manuallyRefreshAllWindows() }

    public static func windows() -> [WindowRecord] {
        Windows.list.filter { !$0.isWindowlessApp && !$0.isPhantom }.compactMap { window in
            guard let windowID = window.cgWindowId else { return nil }
            return WindowRecord(
                windowID: windowID, processID: window.application.pid, bundleIdentifier: window.application.bundleIdentifier,
                title: window.title, frame: window.frame, spaceIDs: window.spaceIds, isMinimized: window.isMinimized,
                isFullscreen: window.isFullscreen, isOfHiddenApp: window.isHidden, isInactiveTab: window.isTabbed,
                focusRank: window.lastFocusOrder)
        }
    }

    public static func spaces() -> SpacesRecord {
        SpacesRecord(current: Spaces.currentSpaceId, visible: Spaces.visibleSpaces, all: Spaces.idsAndIndexes.map { $0.0 })
    }

    /// The events `handleClickEvent` wants, from a listen-only tap at `.cgAnnotatedSessionEventTap`.
    public nonisolated static var clickEvents: CGEventMask { WindowAttentionEvents.eventsOfInterest }

    /// Takes one event of the click tap, on the tap's thread. It names the window a click is about to activate.
    public nonisolated static func handleClickEvent(_ event: CGEvent) { WindowAttentionEvents.handle(event) }
}
