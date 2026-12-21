import CoreGraphics
import WindowTracking

/// One window, as plain values. An app with no window has none, and neither has a window the tracking holds
/// to be gone though macOS still lists it.
public struct DesktopWindow: Sendable, Equatable {
    public let id: CGWindowID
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

    public init(
        id: CGWindowID, processID: pid_t, bundleIdentifier: String?, title: String, frame: CGRect?, spaceIDs: [UInt64],
        isMinimized: Bool, isFullscreen: Bool, isOfHiddenApp: Bool, isInactiveTab: Bool, focusRank: Int
    ) {
        self.id = id
        self.processID = processID
        self.bundleIdentifier = bundleIdentifier
        self.title = title
        self.frame = frame
        self.spaceIDs = spaceIDs
        self.isMinimized = isMinimized
        self.isFullscreen = isFullscreen
        self.isOfHiddenApp = isOfHiddenApp
        self.isInactiveTab = isInactiveTab
        self.focusRank = focusRank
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

/// What the app knows about the windows and Spaces on screen. The one place a feature asks.
@MainActor
public enum Desktop {
    /// Starts tracking windows and Spaces. Call once Accessibility is granted.
    /// False when macOS lacks a private call the tracking needs: then nothing is tracked.
    @discardableResult
    public static func start() -> Bool { TrackingEngine.start() }

    /// Whether the first inventory of windows after `start` is still under way.
    public static var isDiscovering: Bool { TrackingEngine.isDiscovering }

    /// Asks for a full inventory now. At most one runs per second.
    public static func rescan() { TrackingEngine.rescan() }

    public static var windows: [DesktopWindow] {
        TrackingEngine.windows().map {
            DesktopWindow(
                id: $0.windowID, processID: $0.processID, bundleIdentifier: $0.bundleIdentifier, title: $0.title, frame: $0.frame,
                spaceIDs: $0.spaceIDs, isMinimized: $0.isMinimized, isFullscreen: $0.isFullscreen, isOfHiddenApp: $0.isOfHiddenApp,
                isInactiveTab: $0.isInactiveTab, focusRank: $0.focusRank)
        }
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
